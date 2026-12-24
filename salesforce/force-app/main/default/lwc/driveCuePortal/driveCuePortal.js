import { LightningElement } from 'lwc';
import view from '@salesforce/apex/DC_Portal.view';
import savePreferences from '@salesforce/apex/DC_Portal.savePreferences';
import chooseWay from '@salesforce/apex/DC_Portal.chooseWay';
import report from '@salesforce/apex/DC_Portal.report';
const STEPS = ['Request received', 'Person assigned', 'We reach out', 'Repair booked'];
export default class DriveCuePortal extends LightningElement {
    d; note = ''; busy = false; car; text = ''; calls = false; texts = false; best = '';
    connectedCallback() { this.load(); }
    async load() { try { this.d = await view(); this.calls = this.d.okCalls; this.texts = this.d.okTexts; } catch (e) { this.fail(e); } }
    fail(e) { this.note = (e && e.body && e.body.message) || 'Something went wrong. Please try again.'; }
    get canEdit() { return !this.d.demo; } get noVisits() { return !this.d.visits.length; } get callsText() { return this.d.okCalls ? 'yes' : 'no'; } get textsText() { return this.d.okTexts ? 'yes' : 'no'; }
    get carList() { return this.d.cars.map((c) => ({ value: c.id, label: c.name })); }
    get visits() { return this.d.visits.map((v) => ({ ...v, live: v.timeline.length > 0, at: `--at:${(v.timeline.filter((s) => s.done).length / Math.max(1, v.timeline.length)) * 100}%`, ask: v.ways.length > 0, locked: this.busy || !this.canEdit, ways: v.ways.map((w) => ({ ...w, css: w.label === v.way ? 'way on' : 'way' })), stages: v.timeline.map((s) => ({ ...s, css: s.now ? 'done now' : s.done ? 'done' : '', mark: s.now ? 'step' : 'false' })), steps: STEPS.filter((s, i) => i !== 1 || v.step === 1).map((name) => { const i = STEPS.indexOf(name); return { name, now: i === v.step ? 'step' : 'false', css: i <= v.step ? 'done' : '' }; }) })); }
    setCar(e) { this.car = e.detail.value; } setText(e) { this.text = e.detail.value; } setBest(e) { this.best = e.detail.value; } setCalls(e) { this.calls = e.target.checked; } setTexts(e) { this.texts = e.target.checked; }
    async run(work) { this.busy = true; this.note = ''; try { await work(); } catch (e) { this.fail(e); } finally { this.busy = false; } }
    pickWay(e) { const { n, w } = e.currentTarget.dataset; return this.run(async () => { await chooseWay({ caseNumber: n, way: w }); await this.load(); this.note = 'Saved. We will plan around that.'; }); }
    send() { if (!this.car) { this.note = 'Choose a car first.'; return undefined; } return this.run(async () => { const n = await report({ carId: this.car, message: this.text }); this.text = ''; await this.load(); this.note = `We got it. Your request number is ${n}.`; }); }
    save() { return this.run(async () => { await savePreferences({ okCalls: this.calls, okTexts: this.texts, bestTime: this.best }); this.note = 'Saved. We will follow this from now on.'; }); }
}
