// Cloudflare entry point. Each repair area is one Durable Object with its own small database.
import { DurableObject } from "cloudflare:workers";
import { Scheduler, sampleSlots } from "./scheduler.js";
import { handle, run } from "./api.js";

export class RepairArea extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.scheduler = new Scheduler({ all: (q, ...v) => ctx.storage.sql.exec(q, ...v).toArray(), atomic: fn => ctx.storage.transactionSync(fn) });
  }
  call(area, action, input) {
    this.scheduler.addSlots(sampleSlots(area, Date.now()));      // keeps a week of made-up times available
    return run(this.scheduler, action, input);
  }
}
export default {
  fetch: (request, env) => handle(request, { key: env.API_KEY, call: (area, action, input) => env.AREAS.get(env.AREAS.idFromName(area)).call(area, action, input) }),
};
