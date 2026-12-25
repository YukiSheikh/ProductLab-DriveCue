import { LightningElement, api } from 'lwc';
import ask from '@salesforce/apex/DC_Torque.ask';
import approveAction from '@salesforce/apex/DC_Torque.approve';
const NAME = 'Torque';
const IDEAS = ['What should I do first?', 'Which cars are past due for maintenance?', 'Get me ready for my next call'];
const ON_RECORD = ['Get me ready for this case', 'What times would fit this customer?', 'Draft a text to the customer'];
export default class DriveCueTorque extends LightningElement {
    @api recordId; items = []; text = ''; busy = false; session = null; count = 0;
    get started() { return this.items.length > 0; } get notReady() { return this.busy || !this.text.trim(); }
    get chips() { return this.recordId ? ON_RECORD : IDEAS; }
    add(who, text, more = {}) { const key = String(this.count++); this.items = [...this.items, { key, css: `say ${who}`, who: who === 'me' ? 'You' : NAME, lines: text.replace(/\*\*/g, '').split('\n').filter((l) => l.trim()).map((l, i) => ({ key: `${key}-${i}`, text: l.trim() })), ...more }]; }
    setText(e) { this.text = e.target.value; }
    onKey(e) { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); this.send(); } }
    pick(e) { this.text = e.currentTarget.dataset.q; this.send(); }
    restart() { this.items = []; this.session = null; }
    renderedCallback() { const log = this.template.querySelector('.log'); if (log && this.seen !== this.items.length + String(this.busy)) { this.seen = this.items.length + String(this.busy); log.scrollTop = log.scrollHeight; } }
    fail(e) { this.add('bot', (e && e.body && e.body.message) || 'Something went wrong. Please try again.'); }
    async send() {
        const message = this.text.trim(); if (!message || this.busy) return; this.text = ''; const box = this.template.querySelector('textarea'); if (box) box.value = ''; this.add('me', message); this.busy = true;
        try { const r = await ask({ message, session: this.session, caseId: this.recordId || null }); this.session = r.session; this.add('bot', r.text, { actions: r.actions.map((a) => ({ ...a, off: false, button: "Approve" })) }); } catch (e) { this.fail(e); } finally { this.busy = false; }
    }
    mark(id, change) { this.items = this.items.map((m) => (m.actions ? { ...m, actions: m.actions.map((a) => (a.id === id ? { ...a, ...change } : a)) } : m)); }
    async approve(e) {
        const id = e.currentTarget.dataset.id; if (this.busy) return; this.busy = true; this.mark(id, { off: true, button: 'Working…' });
        try { const done = await approveAction({ actionId: id }); this.mark(id, { button: 'Approved' }); this.add('bot', done); this.dispatchEvent(new CustomEvent('changed', { bubbles: true, composed: true })); } catch (x) { this.mark(id, { button: 'Not done' }); this.fail(x); } finally { this.busy = false; }
    }
}
