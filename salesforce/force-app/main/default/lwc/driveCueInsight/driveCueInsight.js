import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import analyze from '@salesforce/apex/DC_Insight.analyze';
import approveAction from '@salesforce/apex/DC_Insight.approve';
const TITLES = { queue: 'AI analysis of my work', team: 'AI analysis of the team', maintenance: 'AI analysis of maintenance', record: 'AI analysis of this case' };
export default class DriveCueInsight extends NavigationMixin(LightningElement) {
    @api focus = 'queue'; @api recordId; busy = false; note = ''; result; done = {};
    get title() { return TITLES[this.focus] || TITLES.queue; } get buttonText() { return this.busy ? 'Analyzing…' : this.result ? 'Analyze again' : 'Analyze'; } get intro() { return !this.result && !this.note; }
    get actions() { return this.result.actions.map((a, i) => ({ ...a, key: String(i), off: this.busy || !!this.done[i], button: this.done[i] ? 'Done' : a.kind === 'open_case' ? 'Open' : 'Approve' })); }
    get refusedText() { return `${this.result.refused} ${this.result.refused === 1 ? 'suggestion was' : 'suggestions were'} left out because the facts did not support ${this.result.refused === 1 ? 'it' : 'them'}.`; }
    fail(e) { this.note = (e && e.body && e.body.message) || 'Something went wrong. Please try again.'; }
    async run() { this.busy = true; this.note = ''; try { this.result = await analyze({ focus: this.focus, recordId: this.recordId || null }); this.done = {}; } catch (e) { this.fail(e); } finally { this.busy = false; } }
    async approve(ev) {
        const k = ev.currentTarget.dataset.k, a = this.result.actions[k]; this.busy = true; this.note = '';
        try { const m = await approveAction({ kind: a.kind, ref: a.ref, rep: a.rep }); if (a.kind === 'open_case') this[NavigationMixin.Navigate]({ type: 'standard__webPage', attributes: { url: m } }); else { this.done = { ...this.done, [k]: true }; this.note = m; this.dispatchEvent(new CustomEvent('changed', { bubbles: true, composed: true })); } } catch (e) { this.fail(e); } finally { this.busy = false; }
    }
}
