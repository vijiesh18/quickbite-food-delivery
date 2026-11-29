/**
 * QuickBite AI on Cloudflare Workers.
 *
 *  POST /            the app's assistant: "spicy veg under ₹300 for 2" plus
 *                    the menu that delivers to the customer (and, optionally,
 *                    what the app has learned about their taste) → dish picks.
 *  GET|POST /whatsapp  WhatsApp Business webhook: order by chatting (see whatsapp.ts).
 *
 * The Claude API key is a Worker secret (ANTHROPIC_API_KEY) and never leaves
 * this server.
 */
import Anthropic from "@anthropic-ai/sdk";
import { z } from "zod";
import { MenuItem, pickDishes, Profile } from "./claude";
import { handleWhatsApp, type WhatsAppEnv } from "./whatsapp";

interface Env extends WhatsAppEnv {
  /** Comma-separated origins allowed to call this Worker from a browser. */
  ALLOWED_ORIGINS: string;
}

const AppRequest = z.object({
  message: z.string().min(1).max(400),
  history: z
    .array(z.object({ role: z.enum(["user", "assistant"]), text: z.string().max(1500) }))
    .max(8)
    .default([]),
  menu: z.array(MenuItem).min(1).max(300),
  profile: Profile,
});

function corsHeaders(origin: string | null, env: Env): Record<string, string> {
  const allowed = (env.ALLOWED_ORIGINS ?? "").split(",").map((o) => o.trim()).filter(Boolean);
  const ok = origin !== null && (allowed.includes(origin) || /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin));
  return {
    "Access-Control-Allow-Origin": ok ? origin! : allowed[0] ?? "null",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Max-Age": "86400",
    Vary: "Origin",
  };
}

function json(body: unknown, status: number, headers: Record<string, string>): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...headers, "Content-Type": "application/json" } });
}

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/whatsapp") return handleWhatsApp(request, env, ctx);

    const cors = corsHeaders(request.headers.get("Origin"), env);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
    if (request.method === "GET") return json({ ok: true, service: "quickbite-assistant" }, 200, cors);
    if (request.method !== "POST") return json({ error: "Use POST" }, 405, cors);

    // Basic abuse protection: requests per minute per client IP.
    const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
    const { success } = await env.LIMITER.limit({ key: ip });
    if (!success) return json({ error: "Too many requests, try again in a minute." }, 429, cors);

    if (Number(request.headers.get("Content-Length") ?? 0) > 150_000) {
      return json({ error: "Request too large" }, 413, cors);
    }
    let input: z.infer<typeof AppRequest>;
    try {
      input = AppRequest.parse(await request.json());
    } catch {
      return json({ error: "Invalid request" }, 400, cors);
    }

    try {
      const out = await pickDishes(env, input);
      return json(out, 200, cors);
    } catch (err) {
      if (err instanceof Anthropic.RateLimitError) return json({ error: "Busy, try again shortly." }, 429, cors);
      if (err instanceof Anthropic.AuthenticationError) return json({ error: "Assistant is not configured." }, 503, cors);
      if (err instanceof Anthropic.APIError) return json({ error: `Upstream error ${err.status}` }, 502, cors);
      return json({ error: "Assistant failed" }, 500, cors);
    }
  },
} satisfies ExportedHandler<Env>;
