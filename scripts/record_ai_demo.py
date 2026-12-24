"""Opens made-up cases in Service Cloud, lets the AI plan them, runs simulated calls, and saves what happened to docs/agent.js.
Steps: open | calls | notes | analysis | save. Nothing in the saved file is typed by hand except what customers say and press."""
import json, os, pathlib, re, subprocess, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parent.parent; ORG = os.environ.get("DRIVECUE_ORG", "drivecue")
q = lambda s: "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
# reporter, car, message, and what the customer says or presses on the call (None = no call recorded)
CASES = [("Grace", "Red SUV", "My brakes are grinding every time I stop.", ["1", "4821", "I work tonight, so early Saturday afternoon is best for me.", "1"]),
 ("Leo", "Gray hatchback", "I've got a flat tire at school.", None),
 ("Rosa", "Blue sedan", "It's due for an oil change.", ["1", "1111", "4821", "1", "3", "Actually, can I talk to a real person?"]),
 ("Dev", "Silver compact", "The AC only blows warm air. Please text me, I don't like calls.", None),
 ("Iris", "White wagon", "There's smoke coming from under the hood!", None),
 ("Sami", "Red SUV", "The SUV needs new wipers. Grace drives it, so please contact Grace instead of me.", None)]
def apex(code):
    with tempfile.NamedTemporaryFile("w", suffix=".apex", delete=False) as f: f.write(code)
    r = json.loads(subprocess.run(["sf", "apex", "run", "-o", ORG, "-f", f.name, "--json"], capture_output=True, text=True).stdout or "{}"); os.unlink(f.name); x = r.get("result") or r.get("data") or {}
    if not x.get("success"): sys.exit(f"Salesforce said: {x.get('compileProblem') or x.get('exceptionMessage')}")
    return [json.loads(y.replace("&quot;", '"').replace("&amp;", "&")) for y in re.findall(r"DEBUG\|DCD (.*)", x.get("logs") or "")]
store = ROOT / "results/live_cases.json"; step = sys.argv[1]
if step == "open":
    ids = []
    for who, car, msg, _ in CASES:
        ids += apex(f"Contact c = [SELECT Id, AccountId FROM Contact WHERE FirstName = {q(who)} AND Account.DC_Plan__c != null LIMIT 1]; Asset a = [SELECT Id FROM Asset WHERE Name = {q(car)} AND AccountId = :c.AccountId LIMIT 1];\nDC_CaseService.Report r = new DC_CaseService.Report(); r.contactId = c.Id; r.assetId = a.Id; r.message = {q(msg)}; System.debug('DCD ' + JSON.serialize(DC_CaseService.report(new List<DC_CaseService.Report>{{ r }})[0]));")
    store.write_text(json.dumps(dict(ids=ids, calls={}), indent=1)); print("opened", len(ids))
elif step == "calls":
    d = json.loads(store.read_text())
    for i, (who, car, msg, words) in zip(d["ids"], CASES):
        if not words or i in d["calls"]: continue
        lines = "\n".join(f"if (call.step != 'done') {{ log.add(new List<String>{{ 'customer', {q(w)} }}); log.add(new List<String>{{ 'assistant', call.hear({q(w)}) }}); }}" for w in words)
        d["calls"][i] = apex(f"""Case c = [SELECT AccountId, DC_Tier__c, DC_Place__c, DC_Reach_Who__c, DC_AI_Data__c FROM Case WHERE Id = {q(i)}]; Contact k = [SELECT Description, DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1];
DC_Booking b = new DC_Booking(); b.today = Datetime.now().format('EEEE yyyy-MM-dd HH:mm', k.DC_Time_Zone__c); List<String> openTimes = DC_Booking.openTimes(Datetime.now(), k.DC_Time_Zone__c, c.DC_Tier__c, DC_CaseService.taken('shop')); List<String> best = b.offer(k.Description, 'shop', openTimes);
DC_Call call = new DC_Call(b, '4821', openTimes, best, k.DC_Time_Zone__c); call.ways = DC_Service.allowed(c); if (c.DC_Place__c != 'shop') {{ call.openMobile = DC_Booking.openTimes(Datetime.now(), k.DC_Time_Zone__c, c.DC_Tier__c, DC_CaseService.taken(c.DC_Place__c)); call.bestMobile = b.offer(k.Description, c.DC_Place__c, call.openMobile); }} List<List<String>> log = new List<List<String>>{{ new List<String>{{ 'assistant', call.hello() }} }};
{lines}
Boolean saved = DC_CaseService.finishCall({q(i)}, call); System.debug('DCD ' + JSON.serialize(new Map<String, Object>{{ 'open' => openTimes, 'offered' => best, 'log' => log, 'outcome' => call.outcome, 'saved' => saved }}));""")[0]
        store.write_text(json.dumps(d, indent=1)); print(who, d["calls"][i]["outcome"], d["calls"][i]["saved"])
elif step == "notes":   # the shop types plain notes, AI moves the timeline
    d = json.loads(store.read_text()); i = d["ids"][0]; d["notes"] = []
    for n in ("Sam is heading over to get the SUV", "Got it, keys are on the board", "Starting on the front brakes now", "Brakes are done, giving it a quick rinse"):
        d["notes"].append(dict(note=n, **apex(f"System.debug('DCD ' + JSON.serialize(DC_Service.shopNote({q(i)}, {q(n)})));")[0])); store.write_text(json.dumps(d, indent=1)); print(d["notes"][-1])
elif step == "analysis":
    d = json.loads(store.read_text()); d["team"] = apex("System.debug('DCD ' + JSON.serialize(DC_Insight.analyze('team', null)));")[0]; d["trends"] = apex("System.debug('DCD ' + JSON.serialize(DC_Trends.view()));")[0]
    store.write_text(json.dumps(d, indent=1)); d["ideas"] = apex("System.debug('DCD ' + JSON.serialize(DC_Trends.improve()));")[0]; store.write_text(json.dumps(d, indent=1)); print(d["team"], d["ideas"])
elif step == "save":
    d = json.loads(store.read_text()); rows = {r["id"]: r for r in apex("for (DC_Planner.Row r : DC_Planner.day()) System.debug('DCD ' + JSON.serialize(r));")}
    ev = {}
    for x in apex("for (Event e : [SELECT WhatId, Subject, StartDateTime, EndDateTime FROM Event WHERE Subject LIKE 'DriveCue%' ORDER BY StartDateTime]) System.debug('DCD ' + JSON.serialize(e));"): ev[x["WhatId"]] = x
    people = {x["FirstName"]: x for x in apex("for (Contact k : [SELECT FirstName, DC_Role__c, DC_Age__c, DC_Time_Zone__c, Description, Account.Name, Account.DC_Plan__c FROM Contact WHERE Account.DC_Plan__c != null]) System.debug('DCD ' + JSON.serialize(k));")}
    out = []
    for i, (who, car, msg, _) in zip(d["ids"], CASES):
        r = rows[i]; fam = people[who]["Account"]; members = [dict(name=n, role=p["DC_Role__c"], age=p["DC_Age__c"], notes=p.get("Description"), zone=p["DC_Time_Zone__c"]) for n, p in people.items() if p["Account"]["Name"] == fam["Name"]]
        before = d.get("planned", {}).get(i) or {k: r.get(k) for k in ("tier", "next", "who", "theirTime", "place", "reason", "alert", "opening", "avoid", "handoff", "steps", "reachAt", "deadline", "summary", "caseNumber")}
        d.setdefault("planned", {})[i] = before; out.append(dict(reporter=who, car=car, message=msg, family=fam["Name"].replace(" (made up)", ""), plan=fam["DC_Plan__c"], people=members, planned=before, call=d["calls"].get(i)))
    store.write_text(json.dumps(d, indent=1)); load = lambda n: json.load(open(ROOT / f"results/{n}.json"))["metrics"] if (ROOT / f"results/{n}.json").exists() else None
    res = dict(versions=[[v, load(v)["fully_right"]] for v in ("v1", "v2", "v3", "v4")], ai_alone_v1=load("v1")["ai_alone_right"], final=load("final"), scheduling=load("scheduling_final"))
    for c in out: c["planned"].pop("steps") if False else None
    # case numbers and times are from the test org; record ids stay out of the public file
    (ROOT / "docs/agent.js").write_text("const AGENT = " + json.dumps(dict(cases=out, results=res, notes=d.get("notes"), team=d.get("team"), trends=d.get("trends"), ideas=d.get("ideas")), ensure_ascii=False) + ";\n"); print("saved", len(out), [(c["reporter"], c["planned"]["next"], c["planned"]["who"], c["planned"]["theirTime"]) for c in out])
