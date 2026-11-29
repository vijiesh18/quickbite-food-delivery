/**
 * QuickBite on WhatsApp: a webhook for the WhatsApp Business Cloud API.
 *
 * A customer chats ("veg dinner for 2 under ₹400", in any language) and
 * shares their location once. Claude picks dishes from restaurants that
 * deliver there, and the bot replies with the picks and a link that opens
 * the QuickBite web app with that cart filled in. The customer signs in,
 * checks the address and pays in the app, so the bot never places orders
 * or handles payment itself.
 *
 * Stored per customer (KV, keyed by a hash of their number, 30 days): the
 * last shared location and the last few messages, for follow-ups like
 * "make it spicier".
 */
import Anthropic from "@anthropic-ai/sdk";
import { pickDishes, type Turn } from "./claude";
import { loadCatalog, menuFor, type MenuEnv, type Point } from "./menu";

export interface WhatsAppEnv extends MenuEnv {
  ANTHROPIC_API_KEY: string;
  ANTHROPIC_BASE_URL?: string;
  /** Secret: the token you choose when adding the webhook in Meta's dashboard. */
  WHATSAPP_VERIFY_TOKEN?: string;
  /** Secret: the Meta app secret (signs every webhook call). */
  WHATSAPP_APP_SECRET?: string;
  /** Secret: a WhatsApp Cloud API access token (system user token). */
  WHATSAPP_TOKEN?: string;
  /** e.g. https://graph.facebook.com/v23.0 */
  GRAPH_API_URL: string;
  /** The QuickBite web app, for cart links. */
  APP_URL: string;
  BOT: KVNamespace;
  LIMITER: RateLimit;
}

type State = { loc?: Point; history: Turn[]; pending?: string };

type Incoming = {
  id: string;
  from: string;
  type: string;
  text?: { body?: string };
  location?: { latitude?: number; longitude?: number };
  interactive?: { button_reply?: { title?: string }; list_reply?: { title?: string } };
  button?: { text?: string };
};

const STATE_TTL = 60 * 60 * 24 * 30;
const enc = new TextEncoder();

async function hex(buf: ArrayBuffer): Promise<string> {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Checks Meta's X-Hub-Signature-256 header (HMAC-SHA256 of the raw body). */
async function validSignature(secret: string, body: string, header: string | null): Promise<boolean> {
  if (!header?.startsWith("sha256=")) return false;
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const expected = enc.encode(await hex(await crypto.subtle.sign("HMAC", key, enc.encode(body))));
  const got = enc.encode(header.slice(7).toLowerCase());
  return expected.byteLength === got.byteLength && crypto.subtle.timingSafeEqual(expected, got);
}

async function userKey(phone: string): Promise<string> {
  return `user:${await hex(await crypto.subtle.digest("SHA-256", enc.encode(`quickbite:${phone}`)))}`;
}

async function send(env: WhatsAppEnv, phoneNumberId: string, to: string, body: string): Promise<void> {
  const res = await fetch(`${env.GRAPH_API_URL}/${phoneNumberId}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.WHATSAPP_TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      messaging_product: "whatsapp",
      to,
      type: "text",
      text: { body: body.slice(0, 4000), preview_url: false },
    }),
  });
  if (!res.ok) console.error(`WhatsApp send failed: HTTP ${res.status} ${(await res.text()).slice(0, 300)}`);
}

const ASK_LOCATION =
  "To find restaurants that deliver to you, please share your location once: tap 📎 (or +) → Location → Send your current location.";

const HELP =
  "Hi! I'm QuickBite AI 🍛 Tell me what you feel like eating, in English, Malayalam or Hindi. For example:\n" +
  '• "Spicy veg dinner under ₹300"\n• "Biryani for 3"\n• "എരിവുള്ള ബിരിയാണി"\n\n' +
  'Send "location" any time to change where you are.';

export async function handleWhatsApp(request: Request, env: WhatsAppEnv, ctx: ExecutionContext): Promise<Response> {
  // Meta checks the webhook URL once when you add it.
  if (request.method === "GET") {
    const url = new URL(request.url);
    const ok =
      env.WHATSAPP_VERIFY_TOKEN &&
      url.searchParams.get("hub.mode") === "subscribe" &&
      url.searchParams.get("hub.verify_token") === env.WHATSAPP_VERIFY_TOKEN;
    return ok ? new Response(url.searchParams.get("hub.challenge") ?? "", { status: 200 }) : new Response("Forbidden", { status: 403 });
  }
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  if (!env.WHATSAPP_APP_SECRET || !env.WHATSAPP_TOKEN) return new Response("WhatsApp is not configured", { status: 503 });

  const raw = await request.text();
  if (raw.length > 200_000) return new Response("Too large", { status: 413 });
  if (!(await validSignature(env.WHATSAPP_APP_SECRET, raw, request.headers.get("X-Hub-Signature-256")))) {
    return new Response("Bad signature", { status: 401 });
  }
  let payload: { entry?: { changes?: { value?: { metadata?: { phone_number_id?: string }; messages?: Incoming[] } }[] }[] };
  try {
    payload = JSON.parse(raw);
  } catch {
    return new Response("Bad JSON", { status: 400 });
  }
  for (const entry of payload.entry ?? []) {
    for (const change of entry.changes ?? []) {
      const phoneNumberId = change.value?.metadata?.phone_number_id;
      if (!phoneNumberId) continue;
      for (const msg of change.value?.messages ?? []) {
        // Answer Meta at once; do the work in the background.
        ctx.waitUntil(
          onMessage(env, phoneNumberId, msg).catch((e) => console.error(`WhatsApp message failed: ${e}`)),
        );
      }
    }
  }
  return new Response("ok", { status: 200 });
}

async function onMessage(env: WhatsAppEnv, phoneNumberId: string, msg: Incoming): Promise<void> {
  if (!msg.id || !msg.from) return;
  // Meta may deliver the same message more than once.
  const seen = `seen:${msg.id}`;
  if (await env.BOT.get(seen)) return;
  await env.BOT.put(seen, "1", { expirationTtl: 60 * 60 * 24 });

  const { success } = await env.LIMITER.limit({ key: `wa:${msg.from}` });
  if (!success) return;

  const key = await userKey(msg.from);
  const state: State = (await env.BOT.get<State>(key, "json")) ?? { history: [] };
  const save = () => env.BOT.put(key, JSON.stringify(state), { expirationTtl: STATE_TTL });
  const reply = (text: string) => send(env, phoneNumberId, msg.from, text);

  if (msg.type === "location" && typeof msg.location?.latitude === "number" && typeof msg.location?.longitude === "number") {
    state.loc = { lat: msg.location.latitude, lng: msg.location.longitude };
    const pending = state.pending;
    state.pending = undefined;
    await save();
    if (pending) return answer(env, state, pending, reply, save);
    return reply("📍 Got it! Now tell me what you feel like eating.");
  }

  const text = (
    msg.text?.body ??
    msg.interactive?.button_reply?.title ??
    msg.interactive?.list_reply?.title ??
    msg.button?.text ??
    ""
  )
    .trim()
    .slice(0, 400);

  if (msg.type === "audio") {
    return reply("I can't listen to voice notes yet. Please type it instead; Malayalam, Hindi or English is fine 🙂");
  }
  if (!text) return reply(HELP);
  if (/^(hi|hello|hey|help|start|menu|hai|namaste|नमस्ते)\W*$/i.test(text)) {
    await reply(HELP);
    if (!state.loc) await reply(ASK_LOCATION);
    return;
  }
  if (/^(location|change location|new location|reset)\W*$/i.test(text)) {
    state.loc = undefined;
    state.history = [];
    await save();
    return reply(ASK_LOCATION);
  }
  if (!state.loc) {
    state.pending = text;
    await save();
    return reply(`Sounds tasty! ${ASK_LOCATION}`);
  }
  return answer(env, state, text, reply, save);
}

async function answer(
  env: WhatsAppEnv,
  state: State,
  text: string,
  reply: (t: string) => Promise<void>,
  save: () => Promise<void>,
): Promise<void> {
  const catalog = await loadCatalog(env);
  const menu = menuFor(catalog, state.loc!);
  if (menu.length === 0) {
    return reply(
      "No QuickBite restaurants deliver to that location yet 😔 Send \"location\" to try another place.",
    );
  }
  let out;
  try {
    out = await pickDishes(env, { message: text, history: state.history.slice(-6), menu });
  } catch (e) {
    console.error(`Claude failed: ${e instanceof Anthropic.APIError ? e.status : e}`);
    return reply(`Sorry, I can't think of something right now. Please try again in a minute, or order in the app: ${env.APP_URL}`);
  }
  const byId = new Map(menu.map((m) => [m.id, m]));
  const lines: string[] = [out.reply];
  if (out.picks.length > 0) {
    const first = byId.get(out.picks[0].foodId)!;
    let total = 0;
    lines.push("", `From *${first.restaurant}* · about ${first.etaMin} min`);
    out.picks.forEach((p, i) => {
      const m = byId.get(p.foodId)!;
      total += m.price * p.qty;
      lines.push(`${i + 1}. ${p.qty} × ${m.name} — ₹${m.price * p.qty}${p.reason ? `\n    _${p.reason}_` : ""}`);
    });
    const cart = `${first.restaurantId}:${out.picks.map((p) => `${p.foodId}x${p.qty}`).join(",")}`;
    lines.push(
      `Food total ₹${total} (plus delivery and taxes)`,
      "",
      `👉 Order in one tap: ${env.APP_URL}/?cart=${encodeURIComponent(cart)}`,
      "Sign in, check your address and pay in the app.",
    );
  }
  if (out.suggestions.length > 0) lines.push("", `Try: ${out.suggestions.map((s) => `"${s}"`).join(" · ")}`);
  const message = lines.join("\n");
  state.history = [...state.history, { role: "user" as const, text }, { role: "assistant" as const, text: message.slice(0, 1500) }].slice(-6);
  await save();
  return reply(message);
}
