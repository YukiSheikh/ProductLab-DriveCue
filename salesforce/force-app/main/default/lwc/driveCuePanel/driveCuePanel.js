import { LightningElement } from 'lwc';
import { open, close } from 'lightning/accApi';
import agentId from '@salesforce/apex/DC_PanelAgent.agentId';
const SETTLE = 1500; // the panel ignores a chosen agent until it has finished loading
const pause = (ms) => new Promise((done) => setTimeout(done, ms)); // eslint-disable-line @lwc/lwc/no-async-operation
/** Salesforce's Agentforce panel starts on the first agent in the org. This loads with DriveCue and makes it Torque. */
export default class DriveCuePanel extends LightningElement {
    async connectedCallback() { await pause(SETTLE); await this.show(); await this.run(close); }
    /** Switching while a chat is open mixes the agents up, so close first, then open once. */
    async show() {
        await this.run(close); await pause(SETTLE);
        await this.run(async () => { const id = await agentId(); if (id) await open(id); }); await pause(SETTLE);
    }
    /** The panel does not always say when it is done, so never wait on it for long. */
    async run(step) {
        try { await Promise.race([step(), pause(SETTLE * 2)]); } catch (e) { console.warn('DriveCue: the Agentforce panel was not set', e); }
    }
}
