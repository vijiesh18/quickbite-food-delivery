/**
 * Reads QuickBite's public catalog (restaurants and dishes) from Firestore's
 * REST API and works out what can be delivered to a given point, using the
 * same distance and delivery-time model as the app (lib/core/geo.dart).
 */
import type { MenuItem } from "./claude";

export interface MenuEnv {
  /** e.g. https://firestore.googleapis.com/v1/projects/<id>/databases/(default)/documents */
  FIRESTORE_URL: string;
}

export type Point = { lat: number; lng: number };

type Value = Record<string, unknown>;
type Doc = { id: string; data: Record<string, unknown> };

export interface Restaurant {
  id: string;
  name: string;
  isOpen: boolean;
  lat?: number;
  lng?: number;
  deliveryMinutes: number;
  prepMinutes: number;
}

export interface Food {
  id: string;
  restaurantId: string;
  name: string;
  description: string;
  price: number;
  category: string;
  isVeg: boolean;
  isAvailable: boolean;
  isPopular: boolean;
  rating: number;
  calories: number;
  protein: number;
}

const ROAD_FACTOR = 1.3;
const KM_PER_HOUR = 20;
const HANDOVER_MIN = 2;
export const MAX_DELIVERY_KM = 12;

/** Firestore REST value → plain JS. */
function decode(v: Value): unknown {
  if ("stringValue" in v) return v.stringValue;
  if ("integerValue" in v) return Number(v.integerValue);
  if ("doubleValue" in v) return Number(v.doubleValue);
  if ("booleanValue" in v) return v.booleanValue;
  if ("nullValue" in v) return null;
  if ("arrayValue" in v) return (((v.arrayValue as Value).values as Value[]) ?? []).map(decode);
  if ("mapValue" in v) return decodeFields(((v.mapValue as Value).fields as Record<string, Value>) ?? {});
  return undefined;
}

function decodeFields(fields: Record<string, Value>): Record<string, unknown> {
  return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, decode(v)]));
}

async function listAll(env: MenuEnv, collection: string): Promise<Doc[]> {
  const out: Doc[] = [];
  let pageToken = "";
  for (let page = 0; page < 10; page++) {
    const url = `${env.FIRESTORE_URL}/${collection}?pageSize=300${pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : ""}`;
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Firestore ${collection}: HTTP ${res.status}`);
    const body = (await res.json()) as { documents?: { name: string; fields?: Record<string, Value> }[]; nextPageToken?: string };
    for (const d of body.documents ?? []) {
      out.push({ id: d.name.split("/").pop()!, data: decodeFields(d.fields ?? {}) });
    }
    if (!body.nextPageToken) break;
    pageToken = body.nextPageToken;
  }
  return out;
}

const num = (v: unknown, d = 0) => (typeof v === "number" && Number.isFinite(v) ? v : d);
const str = (v: unknown, d = "") => (typeof v === "string" ? v : d);
const bool = (v: unknown, d = false) => (typeof v === "boolean" ? v : d);

let cache: { at: number; restaurants: Restaurant[]; foods: Food[] } | null = null;

/** The catalog, cached for two minutes per Worker instance. */
export async function loadCatalog(env: MenuEnv): Promise<{ restaurants: Restaurant[]; foods: Food[] }> {
  if (cache && Date.now() - cache.at < 120_000) return cache;
  const [r, f] = await Promise.all([listAll(env, "restaurants"), listAll(env, "foods")]);
  const restaurants = r.map(({ id, data }) => ({
    id,
    name: str(data.name, "Restaurant"),
    isOpen: bool(data.isOpen, true),
    lat: typeof data.lat === "number" ? data.lat : undefined,
    lng: typeof data.lng === "number" ? data.lng : undefined,
    deliveryMinutes: num(data.deliveryMinutes, 30),
    prepMinutes: num(data.prepMinutes),
  }));
  const foods = f.map(({ id, data }) => ({
    id,
    restaurantId: str(data.restaurantId),
    name: str(data.name, "Dish"),
    description: str(data.description),
    price: num(data.price),
    category: str(data.category),
    isVeg: bool(data.isVeg, true),
    isAvailable: bool(data.isAvailable, true),
    isPopular: bool(data.isPopular),
    rating: num(data.rating, 4.3),
    calories: num(data.calories),
    protein: num(data.protein),
  }));
  cache = { at: Date.now(), restaurants, foods };
  return cache;
}

export function roadKm(a: Point, b: Point): number {
  const R = 6371.0088;
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h))) * ROAD_FACTOR;
}

function prepOf(r: Restaurant): number {
  return r.prepMinutes > 0 ? r.prepMinutes : Math.min(25, Math.max(10, Math.round(r.deliveryMinutes * 0.55)));
}

/** Dishes that can be delivered to [at] right now, nearest restaurants first. */
export function menuFor(catalog: { restaurants: Restaurant[]; foods: Food[] }, at: Point, limit = 160): MenuItem[] {
  const near = new Map<string, { r: Restaurant; km: number; eta: number }>();
  for (const r of catalog.restaurants) {
    if (!r.isOpen || r.lat === undefined || r.lng === undefined) continue;
    const km = roadKm({ lat: r.lat, lng: r.lng }, at);
    if (km > MAX_DELIVERY_KM) continue;
    const eta = prepOf(r) + Math.max(1, Math.ceil((km / KM_PER_HOUR) * 60)) + HANDOVER_MIN;
    near.set(r.id, { r, km: Math.round(km * 10) / 10, eta });
  }
  const items: MenuItem[] = [];
  for (const f of catalog.foods) {
    const n = near.get(f.restaurantId);
    if (!n || !f.isAvailable) continue;
    items.push({
      id: f.id,
      name: f.name,
      restaurantId: n.r.id,
      restaurant: n.r.name,
      price: Math.round(f.price),
      veg: f.isVeg,
      category: f.category,
      rating: f.rating,
      popular: f.isPopular,
      calories: f.calories,
      protein: f.protein,
      about: f.description.length > 90 ? `${f.description.slice(0, 90)}…` : f.description,
      etaMin: n.eta,
      km: n.km,
    });
  }
  items.sort((a, b) => a.km - b.km);
  return items.slice(0, limit);
}
