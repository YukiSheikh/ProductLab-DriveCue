import { LightningElement, api } from 'lwc';
/** The dashboard symbol plus words, so the meaning never depends on color alone. */
export default class DriveCueLight extends LightningElement { @api why = ''; get label() { return `Maintenance ${this.why}`; } }
