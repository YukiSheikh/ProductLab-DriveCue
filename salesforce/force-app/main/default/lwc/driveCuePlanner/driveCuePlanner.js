import { LightningElement } from 'lwc';
import day from '@salesforce/apex/DC_Planner.dayFor';
import meInfo from '@salesforce/apex/DC_Planner.me';
import moveCase from '@salesforce/apex/DC_Planner.reassign';
import waysFor from '@salesforce/apex/DC_Service.ways';
import chooseWay from '@salesforce/apex/DC_Service.choose';
import customerWants from '@salesforce/apex/DC_Service.customerWants';
import progress from '@salesforce/apex/DC_Service.progress';
import shopNote from '@salesforce/apex/DC_Service.shopNote';
import nextStep from '@salesforce/apex/DC_Service.next';
import startWaiting from '@salesforce/apex/DC_Planner.startWaiting';
import carsList from '@salesforce/apex/DC_Planner.cars';
import report from '@salesforce/apex/DC_Planner.report';
import suggestTimes from '@salesforce/apex/DC_Planner.suggest';
import customerSaid from '@salesforce/apex/DC_Planner.customerSaid';
import bookTime from '@salesforce/apex/DC_Planner.book';
import tryLater from '@salesforce/apex/DC_Calendar.noAnswer';
const PLACE = { shop: 'the shop', mobile_home: 'their home', mobile_work: 'their workplace' };
const HEARD = { other_times: 'None of these work for them. Find other times, or ask what suits them.', later: 'They can\'t talk now. Choose No answer to move the call.', person: 'They want a person. Take over from here.', stop: 'They asked us to stop calling. That is saved.', unclear: 'That wasn\'t clear. Ask which time works for them.' };
const show = (d) => (d ? new Date(d).toLocaleString('en-US', { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : 'Now');
export default class DriveCuePlanner extends LightningElement {
    rows = []; cars = []; selId; note = ''; busy = false; showNew = false; newWho; newText = ''; times = []; chosen; words = ''; manager = false; reps = []; team = false; newRep; role = ''; waysRaw = []; wayWords = ''; stagesRaw = []; shop = '';
    async connectedCallback() { try { const m = await meInfo(); this.manager = m.manager; this.reps = m.reps; this.role = `${m.name}, ${m.manager ? 'manager' : 'service rep'}`; if (await startWaiting()) this.note = 'New requests came in from the portal. The AI is planning them now.'; } catch (e) { this.fail(e); } this.load(); carsList().then((c) => { this.cars = c; }).catch((e) => this.fail(e)); }
    fail(e) { this.note = (e && e.body && e.body.message) || 'Something went wrong. Please try again.'; }
    async run(work) { this.busy = true; this.note = ''; try { await work(); } catch (e) { this.fail(e); } finally { this.busy = false; } }
    refresh() { this.clear(); this.load(); }
    async load() {
        try { this.rows = (await day({ team: this.team })).map((r) => this.dress(r)); } catch (e) { this.fail(e); return; }
        if (!this.rows.some((r) => r.id === this.selId)) this.selId = this.groups.length ? this.groups[0].rows[0].id : undefined;
        await this.extra();
    }
    async extra() {
        const s = this.sel; this.waysRaw = []; this.stagesRaw = []; if (!s) return;
        try { if (s.canBook) this.waysRaw = await waysFor({ caseId: s.id }); if (s.stage) this.stagesRaw = await progress({ caseId: s.id }); } catch (e) { this.fail(e); }
    }
    get ways() { return this.waysRaw.map((w) => ({ ...w, on: String(w.value === this.sel.way), css: w.value === this.sel.way ? 'chip on' : 'chip' })); }
    get stages() { return this.stagesRaw.map((s) => ({ ...s, at: s.moment ? show(s.moment) : '', css: s.done ? 'done' : '', mark: s.now ? 'step' : 'false' })); } get moving() { return this.sel.stage !== 'done'; }
    setWayWords(e) { this.wayWords = e.detail.value; } setShop(e) { this.shop = e.detail.value; }
    setWay(e) { const way = e.currentTarget.dataset.w; return this.run(async () => { await chooseWay({ caseId: this.selId, way }); this.clear(); await this.load(); }); }
    hearWay() { return this.run(async () => { const w = await customerWants({ caseId: this.selId, said: this.wayWords }); this.wayWords = ''; this.clear(); await this.load(); if (!w) this.note = "That wasn't clear. Read them the choices."; }); }
    tell() { return this.run(async () => { const u = await shopNote({ caseId: this.selId, note: this.shop }); this.shop = ''; await this.load(); this.note = `The customer now sees: ${u.message}`; }); }
    nextStage() { return this.run(async () => { const n = await nextStep({ caseId: this.selId }); await this.load(); this.note = `Moved to: ${n}`; }); }
    dress(r) {
        const planning = r.next === 'agent is planning' || r.next === 'sent from the portal', person = r.next === 'person', booked = r.next === 'booked';
        const group = person ? 'Needs a person now' : planning ? 'AI is planning' : booked ? 'Booked' : 'Coming up';
        return { ...r, reason: r.reason === 'danger' ? 'The message describes danger, so it skips scheduling and goes straight to a person.' : r.reason, group, when: planning ? '…' : booked ? 'Booked' : person ? 'Now' : show(r.reachAt), due: r.deadline ? show(r.deadline) : 'being worked out', title: planning ? 'Planning…' : person ? 'A person is needed' : booked ? `Booked with ${r.who}` : `${r.next === 'text' ? 'Text' : 'Call'} ${r.who}`,
            placeText: PLACE[r.place] || 'decide on the call', triesText: `${r.tries || 0} of 3 tries used`, phoneOk: r.phoneOk || 'see the case', canBook: !planning && !person && !booked, url: `/lightning/r/Case/${r.id}/view`,
            hasSteps: r.steps.length > 0, steps: r.steps.map((s, i) => ({ ...s, key: `${r.id}${i}`, css: `who ${s.owner.toLowerCase()}` })), tierCss: `tier ${(r.tier || '').toLowerCase()}` };
    }
    get groups() {
        return ['Needs a person now', 'AI is planning', 'Coming up', 'Booked'].map((name) => ({ name, rows: this.rows.filter((r) => r.group === name).sort((a, b) => (a.reachAt || '').localeCompare(b.reachAt || '')).map((r) => ({ ...r, on: String(r.id === this.selId), css: r.id === this.selId ? 'row on' : 'row' })) })).filter((g) => g.rows.length);
    }
    get minePressed() { return String(!this.team); } get teamPressed() { return String(this.team); } get mineCss() { return this.team ? 'chip' : 'chip on'; } get teamCss() { return this.team ? 'chip on' : 'chip'; }
    get warning() { return this.sel.next === 'person' ? 'A person should call this customer now.' : 'No ideal time before the deadline. A person should watch this one.'; }
    get teamLoad() { const soon = Date.now() + 3600000, all = {}; this.rows.filter((r) => r.group !== 'Booked').forEach((r) => { const w = all[r.owner] || (all[r.owner] = { name: r.owner, open: 0, late: 0 }); w.open += 1; if (r.alert || (r.deadline && Date.parse(r.deadline) < soon)) w.late += 1; }); return Object.values(all); }
    showMine() { this.team = false; this.clear(); this.load(); } showTeam() { this.team = true; this.clear(); this.load(); }
    setRep(e) { this.newRep = e.detail.value; }
    move() { if (!this.newRep || this.newRep === this.sel.ownerId) { this.note = 'Choose a different rep first.'; return undefined; } return this.run(async () => { const m = await moveCase({ caseId: this.selId, repId: this.newRep }); this.newRep = undefined; await this.load(); this.note = m; }); }
    get empty() { return !this.rows.length; }
    get sel() { return this.rows.find((r) => r.id === this.selId); }
    get hasTimes() { return this.times.length > 0; }
    clear() { this.times = []; this.chosen = undefined; this.words = ''; }
    mark(v) { this.times = this.times.map((t) => ({ ...t, on: String(t.value === v), css: t.value === v ? 'chip on' : 'chip' })); }
    pick(e) { this.selId = e.currentTarget.dataset.id; this.clear(); this.note = ''; this.extra(); }
    toggleNew() { this.showNew = !this.showNew; }
    setWho(e) { this.newWho = e.detail.value; } setText(e) { this.newText = e.detail.value; } setWords(e) { this.words = e.detail.value; }
    choose(e) { const v = e.currentTarget.dataset.v; this.chosen = this.times.find((t) => t.value === v); this.mark(v); }
    sendNew() {
        if (!this.newWho) { this.note = 'Choose who is reporting it first.'; return undefined; }
        return this.run(async () => {
            const id = await report({ who: this.newWho, message: this.newText }); this.selId = id; this.showNew = false; this.newText = ''; this.clear(); this.note = 'Case opened. The AI is planning the outreach.';
            for (let i = 0; i < 15; i++) { await this.load(); if (this.sel && this.sel.group !== 'AI is planning') { this.note = 'Planned, and added to your calendar.'; return; } await new Promise((r) => { setTimeout(r, 3000); }); } // eslint-disable-line
            this.note = 'Still planning. Refresh the page in a minute.';
        });
    }
    suggest() { return this.run(async () => { this.clear(); this.times = await suggestTimes({ caseId: this.selId }); this.mark(); if (!this.times.length) this.note = 'No open time is left in this tier\'s limit. Ask the shop for help.'; }); }
    hear() { return this.run(async () => { const h = await customerSaid({ caseId: this.selId, words: this.words, offered: this.times.map((t) => t.value) }); if (h.kind === 'pick') { this.chosen = h.picked; this.mark(h.picked.value); } else { this.chosen = undefined; this.note = HEARD[h.kind]; } }); }
    book() { return this.run(async () => { const m = await bookTime({ caseId: this.selId, t: this.chosen.value }); this.clear(); await this.load(); this.note = m; }); }
    noAnswer() { return this.run(async () => { const m = await tryLater({ caseId: this.selId }); this.clear(); await this.load(); this.note = m; }); }
}
