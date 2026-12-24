// Booking rules for one repair area. All times are UTC milliseconds inside, ISO text outside.
// `db.all(sql, ...values)` returns rows. `db.atomic(fn)` saves everything in fn, or nothing.
export const HOLD_MS = 5 * 60_000;
export class Refused extends Error { constructor(status, code, message) { super(message); this.status = status; this.code = code; } }

const PLACES = ["shop", "mobile"];
const FIELDS = { hold: ["caseNumber", "slotId"], book: ["holdId"], change: ["caseNumber", "slotId"], cancel: ["caseNumber"] };
const iso = ms => new Date(ms).toISOString();

export class Scheduler {
  constructor(db, now = Date.now, newId = () => crypto.randomUUID()) {
    this.db = db; this.now = now; this.newId = newId;
    db.all("CREATE TABLE IF NOT EXISTS slots (id TEXT PRIMARY KEY, starts INTEGER NOT NULL, place TEXT NOT NULL)");
    // One row per taken slot, so the database itself refuses a second one.
    db.all("CREATE TABLE IF NOT EXISTS claims (id TEXT PRIMARY KEY, slot_id TEXT NOT NULL UNIQUE, case_number TEXT NOT NULL UNIQUE, status TEXT NOT NULL, expires INTEGER)");
  }

  // Privacy (S6.5): only known fields get in, and a case number is the only link to a customer.
  static clean(action, body) {
    if (!body || typeof body !== "object" || Array.isArray(body)) throw new Refused(400, "bad_request", "Send a JSON object.");
    if (Object.keys(body).some(k => !FIELDS[action].includes(k))) throw new Refused(400, "unknown_field", `Only these fields are accepted: ${FIELDS[action].join(", ")}.`);
    for (const k of FIELDS[action]) if (typeof body[k] !== "string" || !body[k]) throw new Refused(400, "missing_field", `${k} is required.`);
    if ("caseNumber" in body && !/^CASE-\d{4,8}$/.test(body.caseNumber)) throw new Refused(400, "bad_case_number", "Use a case number such as CASE-1001.");
    return body;
  }

  addSlots(slots) {
    for (const s of slots) {
      const starts = Date.parse(s.starts);
      if (!s.id || Number.isNaN(starts) || !PLACES.includes(s.place)) throw new Refused(400, "bad_slot", "A slot needs an id, a start time and a place.");
      this.db.all("INSERT OR IGNORE INTO slots (id, starts, place) VALUES (?, ?, ?)", s.id, starts, s.place);
    }
  }

  dropOldHolds() { this.db.all("DELETE FROM claims WHERE status = 'held' AND expires <= ?", this.now()); }
  slot(id) {
    const [s] = this.db.all("SELECT * FROM slots WHERE id = ?", id);
    if (!s) throw new Refused(404, "no_such_slot", "That time does not exist.");
    if (s.starts <= this.now()) throw new Refused(409, "slot_passed", "That time has passed.");
    return s;
  }
  view(c) {
    const [s] = this.db.all("SELECT * FROM slots WHERE id = ?", c.slot_id);
    return { id: c.id, caseNumber: c.case_number, status: c.status, slot: { id: s.id, starts: iso(s.starts), place: s.place }, ...(c.status === "held" ? { expires: iso(c.expires) } : {}) };
  }
  claimFor(caseNumber) { return this.db.all("SELECT * FROM claims WHERE case_number = ?", caseNumber)[0]; }

  // S6.1
  open({ place, limit = 20 } = {}) {
    if (place && !PLACES.includes(place)) throw new Refused(400, "bad_place", "Place must be shop or mobile.");
    this.dropOldHolds();
    return this.db.all(`SELECT * FROM slots WHERE starts > ? AND (? = '' OR place = ?) AND id NOT IN (SELECT slot_id FROM claims) ORDER BY starts, id LIMIT ?`,
      this.now(), place || "", place || "", Math.min(Math.max(Math.trunc(Number(limit)) || 20, 1), 50)).map(s => ({ id: s.id, starts: iso(s.starts), place: s.place }));
  }

  // S6.2. A case holds one slot at a time, so holding another lets go of the first.
  hold(body) {
    const { caseNumber, slotId } = Scheduler.clean("hold", body);
    return this.db.atomic(() => {
      this.dropOldHolds(); this.slot(slotId);
      const mine = this.claimFor(caseNumber), [taken] = this.db.all("SELECT * FROM claims WHERE slot_id = ?", slotId);
      if (mine?.status === "booked") throw new Refused(409, "already_booked", "This case already has a booking. Change it instead.");
      if (taken && taken.case_number !== caseNumber) throw new Refused(409, "slot_taken", "Someone else has that time.");
      if (taken) return this.view(taken);           // the same request again
      if (mine) this.db.all("DELETE FROM claims WHERE id = ?", mine.id);
      const id = this.newId();
      this.db.all("INSERT INTO claims (id, slot_id, case_number, status, expires) VALUES (?, ?, ?, 'held', ?)", id, slotId, caseNumber, this.now() + HOLD_MS);
      return this.view(this.claimFor(caseNumber));
    });
  }

  // S6.3. Booking the same hold twice gives the same booking.
  book(body) {
    const { holdId } = Scheduler.clean("book", body);
    return this.db.atomic(() => {
      this.dropOldHolds();
      const [c] = this.db.all("SELECT * FROM claims WHERE id = ?", holdId);
      if (!c) throw new Refused(410, "hold_ended", "That hold has ended. Pick a time again.");
      if (c.status === "held") { this.slot(c.slot_id); this.db.all("UPDATE claims SET status = 'booked', expires = NULL WHERE id = ?", holdId); }
      return this.view(this.claimFor(c.case_number));
    });
  }

  // S6.4. The old slot is only given up when the new one is saved.
  booking(caseNumber) {
    const c = this.claimFor(caseNumber);
    if (c?.status !== "booked") throw new Refused(404, "no_booking", "This case has no booking.");
    return c;
  }
  change(body) {
    const { caseNumber, slotId } = Scheduler.clean("change", body);
    return this.db.atomic(() => {
      this.dropOldHolds();
      const c = this.booking(caseNumber); this.slot(slotId);
      const [taken] = this.db.all("SELECT * FROM claims WHERE slot_id = ?", slotId);
      if (taken && taken.id !== c.id) throw new Refused(409, "slot_taken", "Someone else has that time. Your booking has not changed.");
      this.db.all("UPDATE claims SET slot_id = ? WHERE id = ?", slotId, c.id);
      return this.view(this.claimFor(caseNumber));
    });
  }
  cancel(body) {
    const { caseNumber } = Scheduler.clean("cancel", body);
    return this.db.atomic(() => { const c = this.booking(caseNumber); this.db.all("DELETE FROM claims WHERE id = ?", c.id); return { caseNumber, status: "cancelled" }; });
  }
}

// Made-up open times: weekdays, seven days ahead, at 14:00, 17:00, 20:00 and 23:00 UTC.
export function sampleSlots(area, from, days = 7) {
  const out = [];
  for (let d = 1; d <= days; d++) {
    const day = new Date(from + d * 86_400_000).toISOString().slice(0, 10);
    if ([0, 6].includes(new Date(day).getUTCDay())) continue;
    for (const h of [14, 17, 20, 23]) for (const place of PLACES) out.push({ id: `${area}-${day}-${h}-${place}`, starts: `${day}T${h}:00:00.000Z`, place });
  }
  return out;
}
