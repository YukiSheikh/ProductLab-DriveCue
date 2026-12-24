// Web layer: checks the key, the area and the size, then calls the booking rules.
import { Refused } from "./scheduler.js";
export const AREAS = ["north", "south"];
const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json", "cache-control": "no-store", "x-content-type-options": "nosniff" } });

async function sameKey(a, b) {      // compares without leaking how much matched
  const h = async t => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(t)));
  const [x, y] = await Promise.all([h(a), h(b)]); let d = 0; x.forEach((v, i) => { d |= v ^ y[i]; }); return d === 0;
}
const ROUTES = { "POST /holds": "hold", "POST /bookings": "book", "PATCH /bookings": "change", "DELETE /bookings": "cancel" };

// call(area, action, input) runs one booking rule and returns { ok } or { refused }.
export async function handle(request, { key, call }) {
  try {
    const url = new URL(request.url), [, version, area, ...rest] = url.pathname.split("/");
    if (request.method === "GET" && url.pathname === "/health") return json({ status: "ok" });
    if (!key) throw new Refused(503, "not_set_up", "The service has no key set.");
    const sent = (request.headers.get("authorization") || "").replace(/^Bearer /, "");
    if (!sent || !await sameKey(sent, key)) throw new Refused(401, "no_access", "A valid key is required.");
    if (version !== "v1" || !AREAS.includes(area)) throw new Refused(404, "not_found", "Use /v1/north or /v1/south.");
    const path = "/" + rest.join("/"); let action, input;
    if (request.method === "GET" && path === "/slots") { action = "open"; input = Object.fromEntries(["place", "limit"].filter(k => url.searchParams.has(k)).map(k => [k, url.searchParams.get(k)])); }
    else {
      action = ROUTES[`${request.method} ${path}`];
      if (!action) throw new Refused(404, "not_found", "There is nothing at that address.");
      const text = await request.text();
      if (text.length > 1000) throw new Refused(413, "too_big", "The request is too big.");
      try { input = JSON.parse(text); } catch { throw new Refused(400, "bad_request", "Send valid JSON."); }
    }
    const r = await call(area, action, input);
    if (r.refused) return json({ error: r.refused.code, message: r.refused.message }, r.refused.status);
    return json(action === "open" ? { slots: r.ok } : r.ok, action === "hold" ? 201 : 200);
  } catch (e) {
    if (e instanceof Refused) return json({ error: e.code, message: e.message }, e.status);
    return json({ error: "server_error", message: "Something went wrong. Nothing was booked." }, 500);   // no inner details
  }
}
export function run(scheduler, action, input) {
  try { return { ok: scheduler[action](input) }; }
  catch (e) { if (e instanceof Refused) return { refused: { status: e.status, code: e.code, message: e.message } }; throw e; }
}
