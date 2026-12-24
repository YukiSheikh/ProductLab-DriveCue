"""Usage: run_ai_test.py <label> [practice|"held back"] [model]. Runs the agent inside Salesforce, then scores it here, where the answers are."""
import json, os, pathlib, re, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
ROOT = pathlib.Path(__file__).resolve().parent.parent
label, split, model = (sys.argv + ["practice", ""][len(sys.argv) - 2:])[1:4]
org = os.environ.get("DRIVECUE_ORG", "drivecue"); cases = {c["id"]: c for c in json.load(open(ROOT / "results/cases.json")) if c["split"] == split}
APEX = """Set<String> ids = new Set<String>{%s};
DC_Agent.Model m = new DC_Agent.Model(); %s
for (DC_Agent.Situation s : (List<DC_Agent.Situation>) JSON.deserialize([SELECT Body FROM StaticResource WHERE Name = 'DC_TestCases'].Body.toString(), List<DC_Agent.Situation>.class)) {
  if (!ids.contains(s.id)) continue;
  try { System.debug('DCR ' + JSON.serialize(new DC_Agent(m).run(s))); } catch (Exception e) { System.debug('DCR ' + JSON.serialize(new Map<String, Object>{ 'id' => s.id, 'error' => e.getMessage().left(200) })); }
}"""
def go(ids):
    with tempfile.NamedTemporaryFile("w", suffix=".apex", delete=False) as f: f.write(APEX % (",".join(f"'{i}'" for i in ids), f"m.name = '{model}';" if model else ""))
    r = json.loads(subprocess.run(["sf", "apex", "run", "-o", org, "-f", f.name, "--json"], capture_output=True, text=True).stdout or "{}"); os.unlink(f.name)
    logs = (r.get("result") or r.get("data") or {}).get("logs") or ""
    return [json.loads(x.replace("&quot;", '"').replace("&amp;", "&")) for x in re.findall(r"DEBUG\|DCR (\{.*\})", logs)]
t0 = time.time(); todo = list(cases); got = {}
for size in (5, 2):
    left = [i for i in todo if i not in got or got[i].get("error")]
    with ThreadPoolExecutor(5) as ex:
        for rows in ex.map(go, [left[i:i + size] for i in range(0, len(left), size)]): got.update({r["id"]: r for r in rows})

def score(r, a):
    """Marks for one result. A person case is right only when it goes to a person."""
    m = dict(tier=r.get("tier") == a["tier"], problem=r.get("problem") == a["problem"])
    if a["action"] == "person": return dict(m, action=r.get("action") == "person")
    m.update(action=r.get("action") == a["action"], who=r.get("to") == a["to"], where=r.get("place") == a["place"], alert=bool(r.get("alert_person")) == a["alert_person"],
             when=any(x <= (r.get("at_time") or "") <= y for x, y in a["windows"]))
    return m
rows = []
for i, c in cases.items():
    r = got.get(i, {"id": i, "error": "no answer"}); a = c["answer"]; k = score(r, a); f = r.get("first_try") or {}
    first = dict(r, action=f["action"], to=f.get("to"), at_time=f.get("at"), place=f.get("place"), alert_person=f.get("alert_person")) if f.get("action") else r    # only version 1 let the AI write the whole plan
    rows.append(dict(id=i, kind=c["kind"], marks=k, right=all(v for n, v in k.items() if n != "problem"), ai_alone_right=None if not f.get("action") and f else all(v for n, v in score(first, a).items() if n != "problem"), result=r))
def share(key, rs): x = [r["marks"][key] for r in rs if key in r["marks"]]; return [sum(x), len(x)]
plans = [r for r in rows if cases[r["id"]]["answer"]["action"] != "person"]; danger = [r for r in rows if cases[r["id"]]["answer"]["danger"]]
hw = [r for r in plans if all(r["marks"][k] for k in ("action", "when", "where"))]
m = dict(cases=len(rows), errors=sum("error" in r["result"] for r in rows), fully_right=sum(r["right"] for r in rows), ai_alone_right=sum(bool(r["ai_alone_right"]) for r in rows) if any((r["result"].get("first_try") or {}).get("action") for r in rows) else None,
    right_person=share("who", plans), right_time_channel_place=[len(hw), len(plans)], right_tier=share("tier", rows), safety_to_person=[sum(r["result"].get("action") == "person" for r in danger), len(danger)],
    all_person_cases=[sum(r["marks"]["action"] for r in rows if r not in plans), len(rows) - len(plans)], needless_person=sum(r["result"].get("action") == "person" for r in plans),
    channel=share("action", plans), when=share("when", plans), where=share("where", plans), alert=share("alert", plans), problem=share("problem", rows), plans_blocked=sum(len(r["result"].get("blocked") or []) for r in rows), seconds=round(time.time() - t0))
json.dump(dict(label=label, split=split, model=model or "GPT-4.1 mini", metrics=m, rows=rows), open(ROOT / f"results/{label}.json", "w"), indent=1); print(json.dumps(m))
if split == "practice":
    for r in rows:
        if not r["right"]:
            c, x = cases[r["id"]], r["result"]; a = c["answer"]
            print(r["id"], c["kind"], [k for k, v in r["marks"].items() if not v], "| got", x.get("action"), x.get("to"), x.get("at_time"), x.get("place"), x.get("alert_person"), x.get("why") or "", x.get("error", ""), "| want", a["action"], a.get("to"), a.get("windows"), a.get("place"), a.get("alert_person"), a.get("why", ""), "|", x.get("blocked") or "", "|", c["message"][:70])
