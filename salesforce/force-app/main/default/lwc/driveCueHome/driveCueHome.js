import { LightningElement, api } from 'lwc';
import board from '@salesforce/apex/DC_Home.board';
const show = (d) => new Date(d).toLocaleString('en-US', { weekday: 'short', hour: 'numeric', minute: '2-digit' });
export default class DriveCueHome extends LightningElement {
    @api team = false; b; note = '';
    timer;
    // The numbers refresh by themselves, so an approved action shows up here too.
    connectedCallback() { this.load(); this.timer = setInterval(() => this.load(), 30000); } disconnectedCallback() { clearInterval(this.timer); }
    get today() { return new Date().toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' }); }
    async load() { try { this.b = await board({ team: this.team }); this.note = ''; } catch (e) { this.note = (e && e.body && e.body.message) || 'The dashboard did not load. Please refresh.'; } }
    get title() { return this.team ? 'Team today' : 'My day'; } get noNext() { return !this.next.length; } get noCars() { return !this.b.cars.length; }
    get nums() { const b = this.b, kept = b.onTime + b.late; return [['Open cases', b.open], ['Need a person now', b.person, b.person], ['Due within the hour', b.soon, b.soon], ['Booked', b.booked], ['First contact on time', kept ? `${b.onTime} of ${kept}` : 'None yet'], ['Cars past due', b.cars.length, b.cars.length]].map(([label, value, hot]) => ({ label, value, css: hot ? 'num hot' : 'num' })); }
    get next() { return [...this.b.next].sort((x, y) => { const at = (r) => (r.next !== 'person' ? r.reachAt || '~' : r.alert ? '' : ' '); return at(x) < at(y) ? -1 : at(x) > at(y) ? 1 : 0; }).slice(0, 6).map((r) => ({ ...r, url: `/lightning/r/Case/${r.id}/view`, title: r.next === 'person' ? 'A person is needed' : r.who ? `${r.next === 'text' ? 'Text' : 'Call'} ${r.who}` : 'Planning…', when: r.next === 'person' ? 'Now' : r.reachAt ? show(r.reachAt) : '' })); }
    get loads() { const top = Math.max(1, ...this.b.team.map((l) => l.open)); return this.b.team.map((l) => ({ ...l, style: `width:${(l.open / top) * 100}%`, note: [l.person ? `${l.person} need a person` : '', l.soon ? `${l.soon} due soon` : ''].filter(Boolean).join(', ') })); }
}
