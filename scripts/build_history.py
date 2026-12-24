"""Two years of made-up case history for the trends view: one short line per case. Kept as a file so it uses no record storage.
Line: date, problem, tier, how it was serviced, minutes to first contact, was maintenance past due, did the same car come back within 30 days."""
import collections, datetime as dt, json, pathlib, random
r = random.Random(11); out = []
# problem: cases a month in 2025, change in 2026, busy months, share with overdue maintenance
P = {"oil_change": (9, 1.05, (), .55), "brakes": (6, 1.45, (), .6), "weak_battery": (4, 1.1, (12, 1, 2), .25), "will_not_start": (3, 1.35, (12, 1, 2), .5), "flat_tire": (5, 1.0, (3, 4), .1), "air_conditioning": (3, 1.1, (6, 7, 8), .3), "check_engine": (5, 1.2, (), .65), "wipers": (3, .9, (4, 10), .15), "light_bulb": (2, 1.0, (), .1), "overheating": (2, 1.15, (7, 8), .7), "steering": (1.5, 1.0, (), .3)}
UNSAFE = {"brakes", "will_not_start", "steering", "overheating", "flat_tire"}
for year in (2025, 2026):
    for month in range(1, 13):
        for p, (n, grow, busy, late) in P.items():
            k = n * (grow if year == 2026 else 1) * (2.1 if month in busy else 1); k = int(k) + (r.random() < k % 1)
            for _ in range(max(0, k + r.choice((-1, 0, 0, 1)))):
                d = dt.date(year, month, r.randint(1, 28)); tier = "Urgent" if p in UNSAFE else r.choice(("Standard", "Standard", "Priority"))
                if d > dt.date(2026, 12, 24): continue
                way = r.choices(("bring_in", "pick_up", "mobile"), (70, 20, 10) if year == 2025 else (52, 27, 21))[0]
                if tier == "Urgent" and way == "bring_in": way = "pick_up"
                mins = int(r.lognormvariate({"Urgent": 3.6, "Priority": 4.9, "Standard": 6.2}[tier] - (.35 if year == 2026 else 0), .7)); out.append((d, p, tier, way, mins, int(r.random() < late), int(r.random() < (.17 if p in ("brakes", "check_engine") else .06))))
out.sort(); f = pathlib.Path(__file__).resolve().parent.parent / "salesforce/force-app/main/default/staticresources"
(f / "DC_History.csv").write_text("\n".join(",".join(map(str, x)) for x in out)); (f / "DC_History.resource-meta.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<StaticResource xmlns="http://soap.sforce.com/2006/04/metadata"><cacheControl>Private</cacheControl><contentType>text/csv</contentType><description>DriveCue: two years of made-up case history</description></StaticResource>\n')
print(len(out), "cases", sum(x[0].year == 2025 for x in out), sum(x[0].year == 2026 for x in out), out[0][0], out[-1][0])
# the same counts for the product page: cases per month for each problem, last year then this year
c = collections.Counter((x[1], x[0].year, x[0].month) for x in out if x[0].replace(year=2026) <= dt.date(2026, 12, 24)); t = {p: [[c[p, y, m] for m in range(1, 13)] for y in (2025, 2026)] for p in P}
(f.parents[4] / "docs/trends.js").write_text("const TRENDS = " + json.dumps(t) + ";\n"); print({y: sum(sum(v[i]) for v in t.values()) for i, y in enumerate((2025, 2026))})
