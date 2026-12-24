import { LightningElement } from 'lwc';
import view from '@salesforce/apex/DC_Trends.view';
import improve from '@salesforce/apex/DC_Trends.improve';
export default class DriveCueTrends extends LightningElement {
    t; a; note = ''; busy = false;
    async connectedCallback() { try { this.t = await view(); } catch (e) { this.fail(e); } }
    fail(e) { this.note = (e && e.body && e.body.message) || 'The trends did not load. Please refresh.'; }
    get buttonText() { return this.busy ? 'Thinking…' : 'Suggest improvements'; }
    get years() { const y = this.t.period.match(/\d{4}/g); return { last: y[0], now: y[1] }; }
    get headline() { const c = this.t.change; return `${this.t.thisYear} cases, ${c === 0 ? 'the same as' : `${c > 0 ? 'up' : 'down'} ${Math.abs(c)}% from`} ${this.t.lastYear} last year`; }
    get top() { return Math.max(...this.t.months.flatMap((m) => [m.lastYear, m.thisYear])); }
    get months() { return this.t.months.map((m) => ({ ...m, tip: `${m.name}: ${m.lastYear} last year, ${m.thisYear} this year`, lastStyle: `height:${(m.lastYear / this.top) * 100}%`, nowStyle: `height:${(m.thisYear / this.top) * 100}%` })); }
    get chartLabel() { return `Cases by month. ${this.months.map((m) => m.tip).join('. ')}`; }
    get rows() { return this.t.rows.map((r) => { const d = r.thisYear - r.lastYear; return { ...r, diff: d > 0 ? `+${d}` : String(d) }; }); }
    async run() { this.busy = true; this.note = ''; try { this.a = await improve(); } catch (e) { this.fail(e); } finally { this.busy = false; } }
}
