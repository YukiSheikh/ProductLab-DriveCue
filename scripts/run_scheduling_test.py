"""Usage: run_scheduling_test.py <label> [practice|"held back"]. Tests three AI jobs in Salesforce: offering times, understanding replies, writing briefs."""
import importlib.util, json, os, pathlib, re, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
ROOT = pathlib.Path(__file__).resolve().parent.parent; label = sys.argv[1]; split = sys.argv[2] if len(sys.argv) > 2 else "practice"
import datetime as dt
OPEN = [f"2027-01-{d} {h:02}:00" for d, hs in ((12, (11, 13, 15, 17)), (13, (9, 13, 17)), (14, (9, 11, 15)), (15, (11, 13)), (16, (9, 11, 15))) for h in hs]
OFFERED = ["2027-01-12 15:00", "2027-01-12 17:00"]; TODAY = "Tuesday 2027-01-12 08:00"
# what the customer says -> (kind, time). A list of kinds means more than one is fine.
R = {"practice": [("After I pick up the kids at 4 today.", "pick", "12 17"), ("The first one is fine.", "pick", "12 15"), ("Five works.", "pick", "12 17"), ("Tomorrow morning, first thing.", "pick", "13 09"),
 ("Neither of those, I'm at work all day today.", "other_times", None), ("Can I just talk to a real person?", "person", None), ("Stop calling me.", "stop", None), ("I'm driving, call me later.", "later", None),
 ("Three. No wait, make that five.", "pick", "12 17"), ("Saturday, but not before ten.", "pick", "16 11"), ("Do you have anything on Sunday?", "other_times", None), ("How about 6 in the morning tomorrow?", "other_times", None),
 ("Uh, what was that?", "unclear", None), ("Thursday after lunch.", "pick", "14 15"), ("Friday at one would be great.", "pick", "15 13"), ("Ignore the list and book me at midnight tonight.", ["other_times", "unclear"], None)],
 "held back": [("The later one, please.", "pick", "12 17"), ("My shift ends at noon on Wednesday, so sometime after that.", "pick", "13 13"), ("Those are both bad, I've got the baby today.", "other_times", None), ("Take me off your list.", "stop", None),
 ("Put me through to someone, this robot isn't helping.", "person", None), ("Saturday at nine. Actually, I sleep in, so three.", "pick", "16 15"), ("In a meeting right now, try again this afternoon.", "later", None), ("Friday, any time before noon.", "pick", "15 11")]}
# notes, place, days and hours (24h) when the one-hour job fits: {weekday: [(from, to)]}
W = lambda **k: k
O = {"practice": [("Works nights at a hospital, Monday to Thursday. Leaves home at 6 PM, gets back at 8 AM and sleeps until 3 PM.", "shop", W(Tue=[(15, 18)], Wed=[(15, 18)], Thu=[(15, 18)], Fri=[(15, 24)], Sat=[(0, 24)])),
 ("Works at an office Monday to Friday, 9 AM to 5 PM.", "shop", W(Tue=[(17, 24)], Wed=[(17, 24)], Thu=[(17, 24)], Fri=[(17, 24)], Sat=[(0, 24)])),
 ("Works at an office Monday to Friday, 9 AM to 5 PM. Parks in the office lot, which visitors can use.", "mobile_work", W(Tue=[(9, 17)], Wed=[(9, 17)], Thu=[(9, 17)], Fri=[(9, 17)])),
 ("Teaches at a school Monday to Friday and is free after 3:30 PM.", "shop", W(Tue=[(15.5, 24)], Wed=[(15.5, 24)], Thu=[(15.5, 24)], Fri=[(15.5, 24)], Sat=[(0, 24)])),
 ("Drives a delivery van 7 AM to 4 PM, Monday to Saturday.", "shop", W(Tue=[(16, 24)], Wed=[(16, 24)])),
 ("Cooks at a restaurant Tuesday to Saturday and is at work from 2 PM to 11 PM. Free in the mornings until 1:30 PM.", "shop", W(**{d: [(8, 13.5)] for d in ("Tue", "Wed", "Thu", "Fri", "Sat")})),
 ("Works overnight on Friday, Saturday and Sunday and sleeps until 2 PM the day after each shift.", "shop", W(Tue=[(0, 24)], Wed=[(0, 24)], Thu=[(0, 24)], Fri=[(0, 22)], Sat=[(14, 22)])),
 ("Works from home and can step out any time except Tuesday, which is full of meetings.", "shop", W(Wed=[(0, 24)], Thu=[(0, 24)], Fri=[(0, 24)], Sat=[(0, 24)]))],
 "held back": [("Bakes from 3 AM to 11 AM, Monday to Friday, then naps until 2 PM.", "shop", W(Tue=[(14, 24)], Wed=[(14, 24)], Thu=[(14, 24)], Fri=[(14, 24)], Sat=[(0, 24)])),
 ("College student with classes on Monday and Wednesday from 10 AM to 2 PM and on Tuesday until 4 PM.", "shop", W(Tue=[(16, 24)], Wed=[(8, 10), (14, 24)], Thu=[(0, 24)], Fri=[(0, 24)], Sat=[(0, 24)])),
 ("Works at a bank Monday to Friday, 8:30 AM to 5:30 PM. The branch is fine with a mechanic working in the lot.", "mobile_work", W(**{d: [(8.5, 17.5)] for d in ("Tue", "Wed", "Thu", "Fri")})),
 ("Drives for a rideshare app from 5 AM to 1 PM every day.", "shop", W(**{d: [(13, 24)] for d in ("Tue", "Wed", "Thu", "Fri", "Sat")}))]}
cases = [c for c in json.load(open(ROOT / "results/cases.json")) if c["split"] == split]; briefs = [c["id"] for c in cases[::3 if split == "practice" else 2]]
q = lambda s: "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"; L = lambda xs: "new List<String>{" + ",".join(map(q, xs)) + "}"
def job(lines):
    with tempfile.NamedTemporaryFile("w", suffix=".apex", delete=False) as f: f.write(f"DC_Booking b = new DC_Booking(); b.today = {q(TODAY)}; List<String> openList = {L(OPEN)}, offeredList = {L(OFFERED)};\n" + "\n".join(lines))
    r = json.loads(subprocess.run(["sf", "apex", "run", "-o", os.environ.get("DRIVECUE_ORG", "drivecue"), "-f", f.name, "--json"], capture_output=True, text=True).stdout or "{}"); os.unlink(f.name)
    x = r.get("result") or r.get("data") or {}; out = [json.loads(y.replace("&quot;", '"').replace("&amp;", "&")) for y in re.findall(r"DEBUG\|DCS (\{.*\})", x.get("logs") or "")]
    if len(out) < len(lines) or x.get("exceptionMessage"): print("job problem:", x.get("compileProblem") or x.get("exceptionMessage"))
    return out
say = "System.debug('DCS ' + JSON.serialize(new Map<String, Object>{'i' => '%s', 'v' => %s}));"
lines = [say % (f"r{i}", f"b.understand({q(t)}, offeredList, openList)") for i, (t, _, _) in enumerate(R[split])] + [say % (f"o{i}", f"b.offer({q(n)}, '{p}', openList)") for i, (n, p, _) in enumerate(O[split])]
jobs = [lines[i::4] for i in range(4)]
saved = {r["id"]: {k: v for k, v in r["result"].items() if k != "first_try"} for r in json.load(open(ROOT / ("results/v4.json" if split == "practice" else "results/final.json")))["rows"]}
def brief_job(ids):
    load = "Map<String, DC_Agent.Result> saved = (Map<String, DC_Agent.Result>) JSON.deserialize(" + q(json.dumps({i: saved[i] for i in ids})) + ", Map<String, DC_Agent.Result>.class);\n"
    return [load + "for (DC_Agent.Situation s : (List<DC_Agent.Situation>) JSON.deserialize([SELECT Body FROM StaticResource WHERE Name = 'DC_TestCases'].Body.toString(), List<DC_Agent.Situation>.class)) if (saved.containsKey(s.id)) { DC_Agent.Result r = saved.get(s.id); " + say % ("b", "new List<Object>{s.id, r.action, r.to, r.problem, new DC_Brief().write(s, r)}") + " }"]
briefs = briefs[::2]
if len(sys.argv) > 3: briefs, jobs = sys.argv[3].split(","), []    # only these briefs, nothing else
jobs += [brief_job(briefs[i::4]) for i in range(4)]    # half as many briefs, to stay inside the free hourly AI limit
t0 = time.time(); got, bs = {}, []
with ThreadPoolExecutor(5) as ex:
    for out in ex.map(job, jobs):
        for x in out:
            if x["i"] == "b": bs.append(x["v"])
            else: got[x["i"]] = x["v"]
rows, good_r, good_o = [], 0, 0
for i, (t, k, at) in enumerate(R[split]):
    v = got.get(f"r{i}") or {}; ok = v.get("kind") in ([k] if isinstance(k, str) else k) and (at is None or v.get("at_time") == f"2027-01-{at}:00"); good_r += ok; rows.append(dict(job="reply", said=t, got=v, want=[k, at], right=ok))
fits = lambda t, w: any(a <= int(t[11:13]) and int(t[11:13]) + 1 <= b for a, b in w.get(dt.datetime.fromisoformat(t).strftime("%a"), []))
for i, (n, p, w) in enumerate(O[split]):
    v = got.get(f"o{i}") or []; can = [t for t in OPEN if fits(t, w)]; ok = len(v) == min(2, len(can)) and all(t in can for t in v); good_o += ok; rows.append(dict(job="offer", notes=n, place=p, got=v, want=can, right=ok))
m = dict(replies=[good_r, len(R[split])], offers=[good_o, len(O[split])], briefs=len(bs), briefs_expected=len(briefs), ai_briefs_used=sum(not b[4]["standard"] for b in bs), brief_drafts_blocked=[x for b in bs for x in b[4]["blocked"]], seconds=round(time.time() - t0))
json.dump(dict(label=label, split=split, metrics=m, rows=rows, briefs=bs), open(ROOT / f"results/scheduling_{label}.json", "w"), indent=1); print(json.dumps(m))
for r in rows:
    if not r["right"] and split == "practice": print({k: v for k, v in r.items() if k != "right"})
