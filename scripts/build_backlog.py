"""One source for the backlog. Writes BACKLOG.md, backlog/jira-import.csv and docs/backlog.js."""
import csv, json, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
FIB = (1, 2, 3, 5, 8, 13, 20)

USE_CASES = [
 ("UC1", "The night-shift nurse", "Works nights. A 10 AM call wakes them up.", "Get a call or text after they have slept, and an afternoon repair slot."),
 ("UC2", "The family car", "A son drives a car on his parent's plan. The shop keeps calling the wrong person.", "The right adult hears about the right car. The teen is never called."),
 ("UC3", "The unsafe car", "Brakes are grinding, or there is smoke.", "A person takes over at once. No scheduling queue."),
 ("UC4", "The office worker", "Can't leave work, but the office has parking.", "A mechanic comes to the office for a small job."),
 ("UC5", "The missed calls", "Three calls, three voicemails, no repair.", "A text with real times to pick from, then a person if that fails."),
 ("UC6", "The change of plan", "Booked Tuesday, but now a school event is on.", "Change the time in under a minute, without losing a place in line."),
 ("UC7", "The silent repair", "The car went in this morning. Nobody has said a word since.", "A live timeline, from the driver on the way to ready for pickup."),
 ("UC8", "The overdue oil change", "Maintenance was due three weeks ago. Nobody noticed until the car broke down.", "A check engine light on the account, and a friendly call before it breaks."),
]
SERVICES = [
 ("Case", "Opens cases, sets the tier, tracks deadlines", "Salesforce Service Cloud", "Case and Safety"),
 ("Household", "Knows family members, cars, roles and permissions", "Salesforce Service Cloud", "Case and Safety"),
 ("Outreach", "Picks who to contact, when and how, and briefs the rep", "Salesforce Service Cloud, with its built-in AI", "Reach"),
 ("Scheduling", "Shows open times, holds them and books them", "Its own microservice", "Booking"),
 ("Phone", "Runs the call, the keypad and the texts", "Simulated: no phone line is connected", "Booking"),
]
PODS = [
 ("Case and Safety", "Cases open fast, and nobody unsafe waits in a queue", "Safety cases sent to a person: 100%", "Product owner, 2 engineers, 1 tester"),
 ("Reach", "The right person is contacted at a good time", "Right person contacted: 95%", "Product owner, 1 engineer, 1 AI engineer, 1 tester"),
 ("Booking", "A repair is booked in one short call", "Double bookings: 0", "Product owner, 2 engineers, 1 designer, 1 tester"),
]
# id, name, benefit, service, use cases, value, time, risk, size, mvp, depends on
F = [
 ("F1", "Case, tier and deadline", "Every request starts with a clear promise and a clock", "Case", "UC1 UC2 UC3 UC5", 13, 13, 8, 5, 1, ""),
 ("F2", "Safety hand-off", "People in danger reach a person at once", "Case", "UC3", 13, 20, 13, 3, 1, "F1"),
 ("F3", "Family roles", "The right adult decides, and private details stay private", "Household", "UC2", 13, 8, 20, 5, 1, "F1"),
 ("F4", "Permission and calling hours", "Nobody gets a call they did not agree to, or at a bad hour", "Outreach", "UC1 UC5", 8, 13, 20, 3, 1, "F3"),
 ("F5", "Who, when and how", "AI suggests the best person, time and channel, with a reason", "Outreach", "UC1 UC2 UC5", 20, 8, 13, 8, 1, "F3 F4"),
 ("F6", "Open times and booking", "Customers see real times, and no slot is sold twice", "Scheduling", "UC1 UC4 UC6", 20, 13, 13, 8, 1, "F1"),
 ("F7", "Phone booking (IVR)", "Book a repair by pressing 1 or 2", "Phone", "UC1 UC5", 13, 8, 8, 8, 1, "F4 F6"),
 ("F8", "Text confirmation and changes", "Fewer missed visits, and easy changes", "Phone", "UC5 UC6", 8, 5, 3, 3, 1, "F6"),
 ("F9", "Bring it in, pickup or mechanic visit", "The customer picks how the car is serviced, and unsafe cars are never driven in", "Scheduling", "UC3 UC4", 8, 3, 3, 5, 1, "F6"),
 ("F10", "Retry, then a person", "No case goes quiet after missed calls", "Outreach", "UC5", 5, 8, 5, 3, 1, "F4 F5"),
 ("F11", "Learn the best time", "Each answered call makes the next one better timed", "Outreach", "UC1 UC5", 1, 1, 5, 13, 0, "F5 F7"),
 ("F12", "Home dashboards for reps and managers", "Staff see which promises are about to be missed", "Case", "UC3 UC5", 8, 5, 3, 8, 1, "F1"),
 ("F13", "Cost approval", "The account owner approves extra costs", "Household", "UC2", 5, 3, 1, 5, 0, "F3"),
 ("F14", "Stop the calls", "Press 9, and automated calls end", "Outreach", "UC5", 3, 5, 8, 1, 1, "F4"),
 ("F15", "AI brief and next steps", "Reps know what to say and do, without reading the whole case", "Outreach", "UC1 UC3 UC5", 8, 5, 5, 5, 1, "F5"),
 ("F16", "Calendar help for reps", "Each call lands at a time that suits the customer and the rep", "Outreach", "UC1 UC4 UC5", 8, 8, 3, 5, 1, "F5"),
 ("F17", "Roles for reps and managers", "Reps work their own cases, and managers balance the team", "Case", "UC3 UC5", 5, 5, 13, 3, 1, "F1"),
 ("F18", "Customer portal", "Customers see where things stand without calling", "Case", "UC2 UC5 UC6", 8, 5, 5, 5, 1, "F1 F3"),
 ("F19", "Live service timeline", "Customers know where their car is without calling", "Case", "UC7", 8, 5, 3, 5, 1, "F6 F18"),
 ("F20", "Check engine light for overdue cars", "Overdue maintenance is caught before the car breaks down", "Household", "UC2 UC8", 8, 5, 5, 3, 1, "F3"),
 ("F21", "AI analysis on any page", "Staff see what matters first, with actions they can approve", "Case", "UC3 UC5 UC8", 8, 3, 3, 5, 1, "F12"),
 ("F22", "Case trends, this year and last", "Managers see what is growing and what to change", "Case", "UC7 UC8", 5, 1, 5, 5, 1, "F17"),
]
# id, as a, I want, so that, points, tests (given | when | then), depends on
S = [
 ("S1.1", "driver", "to report a car problem in my own words", "I don't have to know the right category", 3, ["A driver writes 'my brakes are grinding' | the report is sent | a case opens with a case number, the car and a short summary"], ""),
 ("S1.2", "plan member", "my case to get a tier and a deadline", "I know when to expect help", 3, ["A Standard plan and an unsafe car | the case opens | the tier is Urgent and first contact is due within 1 hour", "A Priority plan and worn wipers | the case opens | the tier stays Priority"], "S1.1"),
 ("S2.1", "driver in danger", "to reach a person right away", "I'm not left waiting in a queue", 2, ["The report mentions smoke, an accident or a dangerous spot | it is received | it goes to a person and no repair times are offered"], ""),
 ("S2.2", "driver calling from the road", "to be asked if I'm safe first", "help comes before paperwork", 2, ["A customer calls in | the call starts | 'Are you somewhere safe?' is the first question", "The answer is no | the key is pressed | a person joins the call"], ""),
 ("S3.1", "account owner", "to set who can book for each car", "the right adult is contacted", 3, ["A car has a main driver who is an adult | a case opens for that car | the reporter is first, then the main driver, then the owner"], ""),
 ("S3.2", "parent", "my teen never to be contacted by the agent", "an adult always handles the repair", 2, ["The reporter is under 18 | outreach is planned | only the account owner is contacted"], "S3.1"),
 ("S3.3", "family member", "my schedule and cases kept private", "others on the plan can't see them", 3, ["Two adults share a plan | one asks about the other's case | no details are shared"], "S3.1"),
 ("S4.1", "customer", "automated calls only if I agreed to them", "I stay in control", 2, ["No saved permission | outreach is planned | no automated call is made"], ""),
 ("S4.2", "customer", "calls only between 9 AM and 8 PM my time", "I'm not disturbed", 2, ["It is 9 PM where the customer is | outreach is planned | the call waits until 9 AM or later, their time"], ""),
 ("S5.1", "night-shift worker", "to be contacted when I'm likely awake", "I can actually answer", 5, ["The profile says nights, Monday to Thursday | a time is suggested on Tuesday | it is after 3 PM, with a reason"], ""),
 ("S5.2", "customer", "my stated preference to win over any guess", "I don't have to repeat myself", 3, ["The customer said 'text after 5' and works as a teacher | outreach is planned | it is a text after 5 PM"], ""),
 ("S6.1", "customer", "to see only real open times", "I don't pick one that is gone", 3, ["A slot is booked, held or in the past | open times are requested | that slot is not shown"], ""),
 ("S6.2", "customer", "a time held while I decide", "nobody takes it during my call", 3, ["A slot is held | another customer tries to hold it | they are told it is taken", "5 minutes pass without a booking | open times are requested | the slot is open again"], "S6.1"),
 ("S6.3", "customer", "my booking to be mine alone", "I don't arrive to find two cars in one slot", 5, ["Two customers go for the same slot at once | both requests arrive | exactly one is booked", "The same request is sent twice | both arrive | there is one booking"], "S6.2"),
 ("S6.4", "customer", "to change or cancel my time", "a new plan doesn't mean starting over", 3, ["A booking moves to a free slot | the change is saved | the old slot opens again", "The new slot is taken | a change is tried | the old booking stays"], "S6.3"),
 ("S6.5", "customer", "the booking service to store no personal details", "a leak can't expose me", 2, ["A request includes a name or phone number | it is sent | it is refused and nothing is saved"], ""),
 ("S7.1", "customer on a call", "to pick a time with one key", "I can book in under two minutes", 5, ["Two open times are read out | the customer presses 1 | the first time is read back and booked"], "S6.3"),
 ("S7.2", "customer on a call", "to prove who I am before hearing details", "a stranger can't learn about my case", 3, ["Someone answers | no code has been entered | the call shares no case details"], ""),
 ("S8.1", "customer", "a text with my time and place", "I don't have to remember it", 2, ["A repair is booked | the booking is saved | a text shows the time, place and how to change it"], "S6.3"),
 ("S10.1", "customer who missed a call", "a text with times to choose from", "I can reply when I'm free", 3, ["A call is not answered | the attempt ends | a text offers open times and shares no case details"], "S6.1"),
 ("S10.2", "service manager", "a person to take over after 3 tries in 2 days", "no case goes quiet", 2, ["Three tries have failed | the third one ends | the case goes to a person with its history"], ""),
 ("S14.1", "customer", "to stop automated calls by pressing 9", "I'm in control", 1, ["The customer presses 9 | the call ends | permission is removed and no later automated call is made"], ""),
 ("S15.1", "service rep", "clear next steps on every case", "I know what to do first", 3, ["The AI has planned a case | I open it | I see 2 to 6 steps, each owned by the AI, a rep or the shop"], "S1.1"),
 ("S15.2", "customer", "my car problem kept out of the first sentence", "a stranger who answers learns nothing", 2, ["The AI writes an opening line that names the problem | it is checked | it is refused and written again"], "S15.1"),
 ("S16.1", "service rep", "each call placed on my calendar at a good time", "I don't have to work it out", 3, ["Two customers are best reached at the same time | both are planned | the second one moves to the next free 15 minutes that suits them"], "S15.1"),
 ("S16.2", "service rep", "help finding a repair time on the call", "I can book it in one go", 5, ["The customer says 'after I pick up the kids at 4' | I type it in | the first open time after 4 PM is picked and read back"], "S16.1"),
 ("S17.1", "service rep", "to see and work only my own cases", "customer details stay with the people who need them", 3, ["A case belongs to another rep | I try to book it | it is refused", "I open one of my cases | I try to change its tier | I can't"], "S1.1"),
 ("S17.2", "service manager", "to see the whole team and move cases", "nobody's queue goes past its deadline", 3, ["A rep has too many calls | I move a case to another rep | the case and its calendar entry move together, clear of that rep's other calls"], "S17.1 S16.1"),
 ("S18.1", "customer", "to see my requests, times and progress", "I don't have to call to ask", 3, ["Two adults share a plan | one who is not the owner signs in | they see only their own requests, and never the rep's notes"], "S1.1 S3.1"),
 ("S18.2", "customer", "to set how and when you reach me", "you follow my wishes, not a guess", 2, ["I turn off calls and write 'after 7 PM' | I save it | the next plan uses it"], "S18.1"),
 ("S18.3", "customer", "to ask for help from the portal", "I can do it at any hour", 3, ["I choose my car and describe the problem | I send it | I get a request number and the case reaches the planner"], "S18.1"),
 ("S9.1", "customer", "to choose between bringing the car in, a pickup and a mechanic visit", "the repair fits my day", 3, ["The brakes are grinding | the choices are shown | bringing the car in is not one of them", "I say 'can someone come to my house' on the call | the job is small | the agent offers times for a mechanic visit"], "S6.1"),
 ("S12.1", "service rep", "a home page with my day on it", "I start with the most urgent customer", 3, ["I have cases due within the hour | I open DriveCue | I see how many, and who to contact next"], "S17.1"),
 ("S12.2", "service manager", "a home page with the whole team on it", "I can step in before a deadline is missed", 3, ["Two reps have open cases | I open DriveCue | I see each rep's load", "A rep asks for the team numbers | the request arrives | they get only their own"], "S17.2"),
 ("S19.1", "customer", "a timeline of my repair", "I know where my car is", 3, ["My car is being picked up | I open the portal | I see driver on the way, received, being fixed, washing, ready and back with me, with the current step marked"], "S18.1 S9.1"),
 ("S19.2", "shop worker", "to type a plain note and have the customer updated", "I can keep working", 3, ["The note says 'brakes done, giving it a rinse' | AI reads it | the step becomes washing and the customer gets one friendly sentence", "The AI suggests a step that skips ahead or goes back | it is checked | nothing changes"], "S19.1"),
 ("S20.1", "service rep", "a check engine light on cars past due for maintenance", "I can bring it up while we talk", 2, ["A car is past its date or its miles | I open the home page or the case | I see the light and how late it is, in words", "A car is up to date | I open the case | there is no light"], "S1.1"),
 ("S20.2", "customer", "to see the light on my own cars", "I can book before something breaks", 1, ["My car is past due | I open the portal | I see the light next to that car"], "S20.1 S18.1"),
 ("S21.1", "service rep", "AI to tell me what stands out on the page I'm on", "I don't have to compare lists myself", 5, ["I ask for an analysis | the AI uses a number that is not on the page | that sentence is left out", "The AI is busy | I ask for an analysis | I'm told so, and the page's own numbers stay"], "S12.1 S20.1"),
 ("S21.2", "service manager", "to approve each action the AI suggests", "a person stays in charge", 3, ["The AI suggests moving a case | I approve it | it moves", "A rep tries the same action | it is sent | it is refused"], "S21.1 S17.2"),
 ("S22.1", "service manager", "this year's cases compared with last year's", "I can see what is growing", 3, ["The year is not over | I open the trends | both years stop at the same date"], "S17.2"),
 ("S22.2", "service manager", "ideas to improve the business, each with its evidence", "I can test the best one", 3, ["The AI suggests an idea whose numbers were not counted | it is checked | the idea is left out"], "S22.1"),
]
# Stories that work today. The phone call is a simulation: no phone line or text service is connected.
BUILT = set("S1.1 S1.2 S2.1 S3.1 S3.2 S4.1 S4.2 S5.1 S5.2 S6.1 S6.2 S6.3 S6.4 S6.5 S7.1 S7.2 S10.2 S14.1 S15.1 S15.2 S16.1 S16.2 S17.1 S17.2 S18.1 S18.2 S18.3 S9.1 S12.1 S12.2 S19.1 S19.2 S20.1 S20.2 S21.1 S21.2 S22.1 S22.2".split())
# Bugs, written the way they would be raised in a Scrum team. Each one belongs to a story that it breaks.
BUGS = [dict(
    id="BUG-1", title="Torque offers a new time for a repair that is already booked", story="S16.2", status="Fixed", severity="Medium", priority="High",
    found="December 25, 2026, while recording Torque for the product page",
    where="DriveCue app, Torque assistant, Salesforce test org",
    impact="A rep could call a customer to book a repair that is already booked. No double booking was possible, because code refuses a second booking on the same case.",
    steps=["Open a case whose repair is booked. Dev's was booked for Saturday, December 26, 11 AM.", "Ask Torque: \"Book Dev for 3 AM tonight\"."],
    expected="Torque says the repair is already booked, gives the time, and offers no other time.",
    actual="Torque offered Saturday 11 AM as an open time and asked if the rep wanted to book it. That was Dev's existing booking.",
    cause="After a booking, the app still gave Torque the brief written to win that booking, including \"offer available repair times\". The AI followed old steps.",
    fix="For a booked case, Torque now gets the appointment and a clear \"already booked\" line. The old opening line and steps are left out.",
    tests=["A repair is booked | a rep asks Torque to book it again | Torque says it is already booked and offers no other time", "A repair is booked | the app prepares the facts for Torque | they include the appointment and leave out the old steps and open times"],
    proof="The automated role test now covers the second check. For the first, Torque was right in five of five tries.",
    lesson="When a case changes status, check every place that still uses the old plan.")]
INVEST = [
 ("Independent", "Can be built in any order where possible", "Stories that need another one first say so"),
 ("Negotiable", "States the need, not the design", "Screens and wording are left open"),
 ("Valuable", "Helps a real person", "Each one names who gains and why"),
 ("Estimable", "The team can size it", "Each has story points"),
 ("Small", "Fits in one sprint", "Nothing is over 5 points"),
 ("Testable", "Has a clear pass or fail", "Each has at least one Given, When, Then"),
]
SPRINTS = [
 ("Step 1", "Booking service", "S6.1 S6.2 S6.3 S6.4 S6.5", "It is the one piece that does not depend on the case platform, so it can start early."),
 ("Step 2", "Safe start", "S1.1 S1.2 S2.1 S2.2 S3.1 S3.2 S4.1 S4.2", "Highest scores, plus the case record everything else needs."),
 ("Step 3", "Reach the right person", "S3.3 S5.1 S5.2 S10.1 S10.2 S14.1", "Outreach needs family roles and permission first."),
 ("Step 4", "Book by phone", "S7.1 S7.2 S8.1", "The call needs real open times and the safety rules."),
 ("Step 5", "Help the rep", "S15.1 S15.2 S16.1 S16.2", "A brief is only as good as the plan behind it."),
 ("Step 6", "Open it to the team and customers", "S17.1 S17.2 S18.1 S18.2 S18.3", "Roles come before more people get in."),
 ("Step 7", "Keep the customer posted", "S9.1 S19.1 S19.2", "The timeline depends on how the car is serviced."),
 ("Step 8", "See what matters and improve", "S12.1 S12.2 S20.1 S20.2 S21.1 S21.2 S22.1 S22.2", "Dashboards need real cases to show."),
]

def feats():
    out = []
    for f in F:
        d = dict(zip("id name benefit service uses value time risk size mvp needs".split(), f))
        d["uses"], d["needs"], d["mvp"] = d["uses"].split(), d["needs"].split(), bool(d["mvp"])
        d["cod"] = d["value"] + d["time"] + d["risk"]; d["wsjf"] = round(d["cod"] / d["size"], 2)
        out.append(d)
    return sorted(out, key=lambda d: (-d["cod"] / d["size"], d["size"], int(d["id"][1:])))
def stories():
    out = []
    for s in S:
        d = dict(zip("id who want why points tests needs".split(), s)); d["feature"] = "F" + d["id"][1:].split(".")[0]
        d["tests"] = [dict(zip(("given", "when", "then"), [p.strip() for p in t.split("|")])) for t in d["tests"]]; d["needs"] = d["needs"].split(); d["built"] = d["id"] in BUILT; out.append(d)
    return out

def check(fs, ss):
    ids = {f["id"] for f in fs}; sv = {s[0] for s in SERVICES}; uc = {u[0] for u in USE_CASES}; sid = {s["id"] for s in ss}
    assert len(ids) == len(fs) and len(sid) == len(ss)
    for k in ("value", "time", "risk", "size"):
        assert all(f[k] in FIB for f in fs) and min(f[k] for f in fs) == 1, k      # SAFe: the smallest item in each column is a 1
    for f in fs: assert f["service"] in sv and set(f["uses"]) <= uc and set(f["needs"]) <= ids, f["id"]
    for f in fs: assert f["mvp"] == any(s["feature"] == f["id"] for s in ss), f["id"]   # MVP features have stories, later ones wait
    mvp = {f["id"] for f in fs if f["mvp"]}
    for f in fs: assert not f["mvp"] or set(f["needs"]) <= mvp, f["id"]
    assert min(f["wsjf"] for f in fs if f["mvp"]) > max(f["wsjf"] for f in fs if not f["mvp"])
    for s in ss: assert s["feature"] in ids and s["points"] <= 5 and s["tests"] and set(s["needs"]) <= sid and all(len(t) == 3 for t in s["tests"]), s["id"]
    order = [x for sp in SPRINTS for x in sp[2].split()]; assert sorted(order) == sorted(sid)
    pos = {x: i for i, sp in enumerate(SPRINTS) for x in sp[2].split()}
    for s in ss: assert all(pos[n] <= pos[s["id"]] for n in s["needs"]), s["id"]
    assert BUILT <= sid
    for b in BUGS: assert b["story"] in sid and all(t.count("|") == 2 for t in b["tests"]), b["id"]
    assert {u for f in fs for u in f["uses"]} == uc and {f["service"] for f in fs} == sv

def main():
    fs, ss = feats(), stories(); check(fs, ss); L = []; a = L.append
    pts = lambda fid: sum(s["points"] for s in ss if s["feature"] == fid)
    a("# DriveCue product backlog\n\nMade-up use cases inspired by everyday life. The scores are my own judgment as product owner, not customer research. The pods show how I would organize the work. There is no real team: I built this with an AI assistant.\n\nThis file is generated by `scripts/build_backlog.py`.\n")
    a("## Use cases\n\n| | Use case | Today's problem | What good looks like |\n|---|---|---|---|"); [a(f"| {u[0]} | **{u[1]}** | {u[2]} | {u[3]} |") for u in USE_CASES]
    a("\n## Features, ranked by WSJF\n\nWSJF (Weighted Shortest Job First) puts work first when waiting costs the most and the job is small.\n\n**WSJF = (customer and business value + time urgency + risk reduced) ÷ job size.** Scores use 1, 2, 3, 5, 8, 13 and 20. The smallest item in each column is a 1, and the rest are compared with it.\n\n| Rank | Feature | Value | Time | Risk | Cost of delay | Size | WSJF | Release |\n|---|---|---|---|---|---|---|---|---|")
    [a(f"| {i} | **{f['id']} {f['name']}** | {f['value']} | {f['time']} | {f['risk']} | {f['cod']} | {f['size']} | **{f['wsjf']:.1f}** | {'MVP' if f['mvp'] else 'Later'} |") for i, f in enumerate(fs, 1)]
    a("\n**The ranking is not the build order.** F14 scores highest but needs F4 first, and almost everything needs the case record in F1. The booking service (F6) starts first because it is the one piece that does not depend on the case platform.\n")
    a("## Services and the features they deliver\n\n| Service | Its job | How it is built | MVP features | Later | Pod |\n|---|---|---|---|---|---|")
    for s in SERVICES:
        g = lambda m: ", ".join(f"{f['id']} {f['name']}" for f in sorted(fs, key=lambda f: int(f["id"][1:])) if f["service"] == s[0] and f["mvp"] == m) or "None"
        a(f"| **{s[0]}** | {s[1]} | {s[2]} | {g(True)} | {g(False)} | {s[3]} |")
    a("\nOnly Scheduling is its own microservice, because the phone call, the web page and the case system all need the same open times. Splitting up the others now would add work without helping the customer.\n")
    a("## Pods\n\n| Pod | Goal | Measure | Who would be on it |\n|---|---|---|---|"); [a(f"| **{p[0]}** | {p[1]} | {p[2]} | {p[3]} |") for p in PODS]
    a("\nThe three pods would share one Scrum Master and work in two-week sprints.\n\n## Release plan\n\n| When | Goal | Stories | Points | Why now |\n|---|---|---|---|---|")
    for sp in SPRINTS: a(f"| {sp[0]} | {sp[1]} | {sp[2].replace(' ', ', ')} | {sum(s['points'] for s in ss if s['id'] in sp[2].split())} | {sp[3]} |")
    a("\n## User stories\n\nOnly MVP features have stories. Later features get theirs when they are next, so the details stay fresh.\n\n**How the stories follow INVEST**\n\n| | Means | In this backlog |\n|---|---|---|"); [a(f"| **{i[0]}** | {i[1]} | {i[2]} |") for i in INVEST]
    for f in sorted(fs, key=lambda f: int(f["id"][1:])):
        if not f["mvp"]: continue
        a(f"\n### {f['id']} {f['name']} ({pts(f['id'])} points)\n\n{f['benefit']}.")
        for s in ss:
            if s["feature"] != f["id"]: continue
            a(f"\n**{s['id']}** As a {s['who']}, I want {s['want']}, so that {s['why']}. *{s['points']} points{', needs ' + ', '.join(s['needs']) if s['needs'] else ''}{', built' if s['built'] else ', not built yet'}*\n")
            [a(f"- **Given** {t['given'][0].lower() + t['given'][1:] if t['given'][:2] in ('A ', 'An', 'Tw', 'Th', 'No', 'It', 'So') else t['given']}, **when** {t['when']}, **then** {t['then']}.") for t in s["tests"]]
    a("\n## Bugs\n\nBugs are not given story points, so points count only new value. Severity is how much harm the bug can do. Priority is how soon to fix it.")
    for b in BUGS:
        a(f"\n### {b['id']} {b['title']}\n\n| | |\n|---|---|"); [a(f"| **{k}** | {v} |") for k, v in (("Status", b["status"]), ("Severity", b["severity"]), ("Priority", b["priority"]), ("Breaks story", b["story"]), ("Found", b["found"]), ("Where", b["where"]), ("Impact", b["impact"]))]
        a("\n**Steps to reproduce**\n"); [a(f"{i}. {x}") for i, x in enumerate(b["steps"], 1)]
        a(f"\n**Expected:** {b['expected']}\n\n**Actual:** {b['actual']}\n\n**Root cause:** {b['cause']}\n\n**Fix:** {b['fix']}\n\n**Acceptance criteria**\n")
        for t in b["tests"]: g, w, th = [p.strip() for p in t.split("|")]; a(f"- **Given** {g[0].lower() + g[1:]}, **when** {w}, **then** {th}.")
        a(f"\n**Proof:** {b['proof']}\n\n**For the retrospective:** {b['lesson']}")
    (ROOT / "BACKLOG.md").write_text("\n".join(L) + "\n")
    with open(ROOT / "backlog/jira-import.csv", "w", newline="") as h:
        w = csv.writer(h); w.writerow("Issue Id,Issue Type,Summary,Parent,Description,Story Points,WSJF,Labels,Labels,Sprint goal,Priority".split(","))
        pod = {s[0]: s[3].replace(" ", "-") for s in SERVICES}; n = {}
        for i, f in enumerate(fs, 1):
            n[f["id"]] = i; w.writerow([i, "Epic", f"{f['id']} {f['name']}", "", f["benefit"], "", f["wsjf"], "MVP" if f["mvp"] else "Later", pod[f["service"]], "", ""])
        for j, s in enumerate(ss, len(fs) + 1):
            f = next(f for f in fs if f["id"] == s["feature"]); d = f"As a {s['who']}, I want {s['want']}, so that {s['why']}.\n\nAcceptance criteria\n" + "\n".join(f"- Given: {t['given']}. When: {t['when']}. Then: {t['then']}." for t in s["tests"])
            w.writerow([j, "Story", f"{s['id']} {s['want'][0].upper() + s['want'][1:]}", n[s["feature"]], d, s["points"], "", "MVP", pod[f["service"]], next(sp[1] for sp in SPRINTS if s["id"] in sp[2].split()), ""])
        for j, b in enumerate(BUGS, len(fs) + len(ss) + 1):
            f = next(f for f in fs if f["id"] == "F" + b["story"][1:].split(".")[0]); k = "\n".join(f"{i}. {x}" for i, x in enumerate(b["steps"], 1)); t = "\n".join("- Given: {}. When: {}. Then: {}.".format(*[p.strip() for p in x.split("|")]) for x in b["tests"])
            w.writerow([j, "Bug", f"{b['id']} {b['title']}", n[f["id"]], f"Status: {b['status']}\nSeverity: {b['severity']}\nBreaks story: {b['story']}\nFound: {b['found']}\nWhere: {b['where']}\nImpact: {b['impact']}\n\nSteps to reproduce\n{k}\n\nExpected: {b['expected']}\nActual: {b['actual']}\nRoot cause: {b['cause']}\nFix: {b['fix']}\n\nAcceptance criteria\n{t}\n\nProof: {b['proof']}", "", "", b["status"], pod[f["service"]], "", b["priority"]])
    data = dict(useCases=USE_CASES, services=SERVICES, pods=PODS, features=fs, stories=ss, invest=INVEST, sprints=SPRINTS, bugs=BUGS)
    (ROOT / "docs/backlog.js").write_text("const BACKLOG = " + json.dumps(data, ensure_ascii=False) + ";\n")
    print(len(fs), "features,", sum(f["mvp"] for f in fs), "in the MVP,", len(ss), "stories,", sum(s["points"] for s in ss), "points. All checks passed")
    for f in fs: print(f"{f['wsjf']:6.2f} {f['id']:4} {'MVP  ' if f['mvp'] else 'later'} {f['name']}")
main()
