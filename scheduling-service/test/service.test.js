// Each test names the user story it proves. The database is real SQLite, held in memory.
import test from "node:test"; import assert from "node:assert/strict"; import { DatabaseSync } from "node:sqlite"; import { readFileSync } from "node:fs";
import { Scheduler, sampleSlots, HOLD_MS } from "../src/scheduler.js"; import { handle, run } from "../src/api.js";
const START = Date.parse("2027-01-11T12:00:00Z");
function setup() {
  const d = new DatabaseSync(":memory:"), clock = { t: START }; let n = 0;
  const db = { all: (q, ...v) => d.prepare(q).all(...v), atomic: fn => { d.exec("BEGIN"); try { const r = fn(); d.exec("COMMIT"); return r; } catch (e) { d.exec("ROLLBACK"); throw e; } } };
  const s = new Scheduler(db, () => clock.t, () => `id-${++n}`);
  s.addSlots([{ id: "past", starts: "2027-01-11T11:00:00Z", place: "shop" }, { id: "a", starts: "2027-01-12T14:00:00Z", place: "shop" }, { id: "b", starts: "2027-01-12T17:00:00Z", place: "mobile" }, { id: "c", starts: "2027-01-13T14:00:00Z", place: "shop" }]);
  const api = (method, path, body, key = "test-key") => handle(new Request("https://x.test" + path, { method, headers: key ? { authorization: `Bearer ${key}` } : {}, body: body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body) }), { key: "test-key", call: async (area, action, input) => run(s, action, input) });
  return { s, db, clock, api, ids: () => s.open().map(x => x.id) };
}
const refused = code => e => e.code === code;
const hold = (s, n, slotId) => s.hold({ caseNumber: `CASE-${n}`, slotId });

test("S6.1 past, held and booked times are not shown", () => {
  const { s, ids } = setup(); assert.deepEqual(ids(), ["a", "b", "c"]);
  hold(s, 1001, "a"); assert.deepEqual(ids(), ["b", "c"]);
  s.book({ holdId: hold(s, 1002, "b").id }); assert.deepEqual(ids(), ["c"]);
});
test("S6.1 times can be filtered by place and limited", () => {
  const { s } = setup(); assert.deepEqual(s.open({ place: "mobile" }).map(x => x.id), ["b"]); assert.equal(s.open({ limit: "1" }).length, 1);
  assert.throws(() => s.open({ place: "moon" }), refused("bad_place"));
});
test("S6.2 a held time is refused to someone else", () => { const { s } = setup(); hold(s, 1001, "a"); assert.throws(() => hold(s, 1002, "a"), refused("slot_taken")); });
test("S6.2 a hold ends after 5 minutes, and not before", () => {
  const { s, clock, ids } = setup(), h = hold(s, 1001, "a");
  clock.t += HOLD_MS - 1; assert.ok(!ids().includes("a")); clock.t += 1; assert.ok(ids().includes("a"));
  assert.throws(() => s.book({ holdId: h.id }), refused("hold_ended"));
});
test("S6.2 holding another time lets go of the first", () => { const { s, ids } = setup(); hold(s, 1001, "a"); hold(s, 1001, "b"); assert.deepEqual(ids(), ["a", "c"]); });
test("S6.2 if a second hold fails, the first is kept", () => { const { s, ids } = setup(); hold(s, 1001, "a"); hold(s, 1002, "b"); assert.throws(() => hold(s, 1001, "b"), refused("slot_taken")); assert.deepEqual(ids(), ["c"]); });
test("S6.3 100 customers try one time and exactly one gets it", async () => {
  const { api, db } = setup();
  const r = await Promise.all(Array.from({ length: 100 }, (_, i) => api("POST", "/v1/north/holds", { caseNumber: `CASE-${2000 + i}`, slotId: "a" })));
  assert.equal(r.filter(x => x.status === 201).length, 1); assert.equal(r.filter(x => x.status === 409).length, 99);
  const h = await r.find(x => x.status === 201).json(); assert.equal((await api("POST", "/v1/north/bookings", { holdId: h.id })).status, 200);
  assert.equal(db.all("SELECT * FROM claims").length, 1);
});
test("S6.3 the database itself refuses a second claim on a time", () => { const { s, db } = setup(); hold(s, 1001, "a"); assert.throws(() => db.all("INSERT INTO claims VALUES ('x','a','CASE-9999','booked',NULL)"), /UNIQUE/); });
test("S6.3 sending the same request twice gives one booking", () => {
  const { s, db } = setup(), h = hold(s, 1001, "a"); assert.equal(hold(s, 1001, "a").id, h.id);
  assert.deepEqual(s.book({ holdId: h.id }), s.book({ holdId: h.id })); assert.equal(db.all("SELECT * FROM claims").length, 1);
});
test("S6.3 a case with a booking cannot hold a second time", () => { const { s } = setup(); s.book({ holdId: hold(s, 1001, "a").id }); assert.throws(() => hold(s, 1001, "b"), refused("already_booked")); });
test("S6.4 changing a booking opens the old time again", () => { const { s, ids } = setup(); s.book({ holdId: hold(s, 1001, "a").id }); assert.equal(s.change({ caseNumber: "CASE-1001", slotId: "c" }).slot.id, "c"); assert.deepEqual(ids(), ["a", "b"]); });
test("S6.4 if the new time is taken or past, the old booking stays", () => {
  const { s } = setup(); s.book({ holdId: hold(s, 1001, "a").id }); hold(s, 1002, "b");
  for (const [slotId, code] of [["b", "slot_taken"], ["past", "slot_passed"], ["zzz", "no_such_slot"]]) assert.throws(() => s.change({ caseNumber: "CASE-1001", slotId }), refused(code));
  assert.equal(s.booking("CASE-1001").slot_id, "a");
});
test("S6.4 cancelling opens the time, and only works on a booking", () => { const { s, ids } = setup(); assert.throws(() => s.cancel({ caseNumber: "CASE-1001" }), refused("no_booking")); s.book({ holdId: hold(s, 1001, "a").id }); s.cancel({ caseNumber: "CASE-1001" }); assert.ok(ids().includes("a")); });
test("S6.5 a name or phone number is refused and nothing is saved", async () => {
  const { api, db } = setup();
  for (const extra of [{ name: "Sam" }, { phone: "555-0100" }]) { const r = await api("POST", "/v1/north/holds", { caseNumber: "CASE-1001", slotId: "a", ...extra }); assert.equal(r.status, 400); assert.doesNotMatch(await r.text(), /Sam|0100/); }
  assert.equal((await api("POST", "/v1/north/holds", { caseNumber: "Sam 555-0100", slotId: "a" })).status, 400);
  assert.equal(db.all("SELECT * FROM claims").length, 0);
});
test("Web: no key or a wrong key gets nothing", async () => { const { api } = setup(); for (const k of [null, "wrong"]) assert.equal((await api("GET", "/v1/north/slots", undefined, k)).status, 401); assert.equal((await api("GET", "/health", undefined, null)).status, 200); });
test("Web: bad input is refused cleanly", async () => {
  const { api } = setup();
  for (const [m, p, b, want] of [["POST", "/v1/north/holds", "{oops", 400], ["POST", "/v1/north/holds", "[]", 400], ["POST", "/v1/north/holds", "x".repeat(1001), 413], ["GET", "/v1/mars/slots", undefined, 404], ["GET", "/v1/north/secrets", undefined, 404], ["POST", "/v1/north/bookings", { holdId: "nope" }, 410], ["POST", "/v1/north/holds", { caseNumber: "CASE-1001", slotId: "a' OR '1'='1" }, 404]]) assert.equal((await api(m, p, b)).status, want, `${m} ${p}`);
});
test("Web: an unexpected failure shows no inner details", async () => { const r = await handle(new Request("https://x.test/v1/north/slots", { headers: { authorization: "Bearer k" } }), { key: "k", call: async () => { throw new Error("secret table name"); } }); assert.equal(r.status, 500); assert.doesNotMatch(await r.text(), /secret/); });
test("Web: the full path, from open times to a cancelled booking", async () => {
  const { api } = setup(), j = async (...a) => (await api(...a)).json();
  const [first] = (await j("GET", "/v1/north/slots")).slots, h = await j("POST", "/v1/north/holds", { caseNumber: "CASE-1001", slotId: first.id });
  assert.equal(h.status, "held"); assert.equal((await j("POST", "/v1/north/bookings", { holdId: h.id })).status, "booked");
  assert.equal((await j("PATCH", "/v1/north/bookings", { caseNumber: "CASE-1001", slotId: "c" })).slot.id, "c"); assert.equal((await j("DELETE", "/v1/north/bookings", { caseNumber: "CASE-1001" })).status, "cancelled");
});
test("Sample times skip weekends and are always in the future", () => { const x = sampleSlots("north", START); assert.equal(x.length, 40); assert.ok(x.every(s => Date.parse(s.starts) > START && ![0, 6].includes(new Date(s.starts).getUTCDay()))); });
test("Every story for this service has a test", () => {
  const me = readFileSync(new URL(import.meta.url), "utf8"), b = readFileSync(new URL("../../BACKLOG.md", import.meta.url), "utf8");
  const ids = [...b.matchAll(/^\*\*(S6\.\d)\*\*/gm)].map(m => m[1]); assert.equal(ids.length, 5); for (const id of ids) assert.ok(me.includes(`test("${id} `), id);
});
