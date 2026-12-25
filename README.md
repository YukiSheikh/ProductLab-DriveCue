# DriveCue

> **A made-up use case, inspired by everyday life.** Torkit QuenchIt, its customers and their cars are fictional. Nothing here is based on any employer's or client's work.

**The problem:** your car breaks down. The shop calls while you are at work, and you call back after they close. A two-hour repair takes a week, because nobody reached the right person at the right time.

**The solution:** an AI agent that opens the case, works out who to contact and when, and books the repair by phone.

## What is built

| Part | Status |
|---|---|
| Use cases, 22 ranked features, 42 user stories and a bug log | Done: [BACKLOG.md](BACKLOG.md) |
| Product page with live WSJF ranking | Done: [docs/index.html](docs/index.html) |
| AI agent on Salesforce Service Cloud | Built: cases, AI plan, brief, next steps and rep calendar, with 26 automated tests |
| Torque, the assistant in the app | Built on Agentforce. It answers questions and prepares work for a person to approve |
| Rep and manager roles | Built. Salesforce sharing and the app's own code both enforce them |
| Home dashboards for reps and managers | Built, with AI analysis and check engine lights for overdue cars |
| Service choice and live timeline | Built. Customers pick how the car is serviced and follow each step |
| Case trends, this year and last | Built on made-up history, with AI suggestions for managers |
| Customer portal on Experience Cloud | Built, not published yet |
| Phone call | Simulated. No phone line or text service is connected |
| Booking microservice | Built, 20 automated tests pass. Not deployed, and not connected to Salesforce yet |

## The AI agent

1. **AI reads the message**: what is wrong, and whether anyone is in danger.
2. **Code sets the tier and deadline.** Danger goes straight to a person.
3. **AI reads people's lives**: who to contact, when they are likely free, how, and where the car is.
4. **Code checks and decides**: permission, age, role, 9 AM to 8 PM local time, deadline, and a gap in the rep's calendar. A refused plan gets one more try, then a person.
5. **AI writes the brief**: opening line, next steps, what to avoid and a handoff note. Code refuses a brief that names the car problem before the person is verified, quotes a price, or skips safety.
6. **AI helps with scheduling**: it offers open times that fit the customer's day and understands replies such as "after I pick up the kids at 4". Only open times can be booked, and each only once.

7. **AI asks how to service the car**: bring it in, have it picked up, or have a mechanic visit. Code hides any choice that is unsafe or impossible.
8. **AI keeps the timeline moving**: the shop types "brakes done, giving it a rinse", and AI picks the step and writes the customer's update. Code allows one step forward at a time and refuses prices, times and promises.
9. **AI analyzes any page**: a rep's day, the team, or one case. Code drops any sentence with a number that is not on the page. A person approves every action.
10. **AI suggests business improvements** from this year's and last year's case counts. Each idea must cite a counted number, with a small first test.

## Torque, the assistant in the app

Torque is an Agentforce agent that helps reps and managers inside the DriveCue app. Ask it what to do first, which cars are past due, or how to get ready for a call.

- **It prepares, a person approves.** Torque can prepare a booking, a shop update, a "no answer" note or a case move. Nothing changes until someone presses **Approve**, and code checks every rule again at that moment.
- **Danger comes first.** While testing, I saw Torque list an oil change above a car with smoke under the hood. Code now puts cases with danger at the top, and an automated test covers it.
- **It is the only agent this app opens.** Salesforce's Agentforce panel starts on the first agent in the org. A small component in the app's bottom bar switches it to Torque when the app loads.

The [product page](https://yukisheikh.github.io/ProductLab-DriveCue/#torque) shows three recorded conversations, word for word. `scripts/record_torque.py` records them.

**One answer in the recording is wrong.** Torque said a car had no open case when it had one. The app had given it the right facts, and it was right in all six repeat tries. Code refuses to open a second maintenance case for a car that already has one, so the slip could not have created a duplicate.

Recording also exposed a bug in my code. For a repair that was already booked, Torque was still given the old steps and offered another time. I fixed that, added a test, and it was then right in five of five tries. It is written up as [BUG-1 in the backlog](BACKLOG.md#bugs).

I tried Torque by hand on made-up cases. Its answers have not been scored.

## How well the AI did

**Test of steps 1 to 4:** 100 made-up cases with answers written first. 70 for practice, 30 held back until the agent was finished. On the held-back cases, 29 of 30 were fully right and all 4 dangerous ones went to a person. The first try at that final test did not run, because my test script passed a wrong model name (`results/final_failed_to_start.json`). The agent was not changed in between. I wrote the rules, cases and answers, so real customers would be harder.

**Test of steps 5 and 6:** on held-back examples, 7 of 8 spoken replies were understood, 4 of 4 customers were offered times that fit, and all 8 briefs passed the checks. While practicing, I found briefs that greeted the person who reported the problem instead of the person being called. Code now refuses those. After the final test I changed two rules in code, not the AI: holiday closures, and telling the customer when a car is not safe to drive.

**Known limits**

- Steps 7 to 10 have automated tests and ran on real AI for the recorded cases, but they have not been scored.
- The AI sometimes misjudges a night shift that runs into a day off. In one live try it offered morning times to a nurse who would be asleep. The customer can ask for another time.
- The shop is closed on December 25 and January 1. Outreach does not know about holidays yet.
- The case history behind the trends is generated by `scripts/build_history.py`. Its patterns are ones I put in, so the ideas show how the tool works, not what a real shop would find.
- A person moves the timeline. There is no driver tracking or shop system behind it.
- The free Salesforce org caps AI calls per hour. When the AI does not answer, the case goes to a person.
- Torque's rules and approvals have automated tests, but I have not chatted with it while signed in as a rep. A rep may need an Agentforce license that this free org has only one of.
- The Agentforce panel opens and closes by itself in the first seconds after the app loads, while it switches to Torque.
- Requests sent from the portal are planned when the team's planner is next opened.

| Role | Can | Cannot |
|---|---|---|
| Rep | Work their own cases, book, log no answer, update the timeline | Change a tier, deadline or permission, or open another rep's case in the planner |
| Manager | See the team and the trends, and move cases | Change a tier or deadline by hand |
| Customer | See their own requests and timeline, choose how the car is serviced, set contact wishes, ask for help | See notes, AI reasons or another adult's requests |

**How the roles are enforced**

- Accounts and cases are private. DriveCue has its own record types, so its records stay apart from anything else in the org.
- Reps see their own cases. A sharing rule opens the team's cases to managers only. Both roles can read the customer families.
- Each permission set opens the DriveCue app and Torque, and no other app or agent.

## How the work was planned

1. **Use cases** name a person and what goes wrong today.
2. **Features** are ranked with WSJF: (value + time urgency + risk reduced) ÷ job size.
3. **Services** each deliver one or more features. Only scheduling is a separate microservice, because three channels need the same open times.
4. **User stories** follow INVEST, and each has a clear pass or fail check.
5. **Tests** carry the story number they prove.

`backlog/jira-import.csv` holds the same epics and stories for a free Jira site. I have not test-imported it yet.

## The booking service

| Request | What it does | Story |
|---|---|---|
| `GET /v1/{area}/slots` | Shows open times | S6.1 |
| `POST /v1/{area}/holds` | Holds a time for 5 minutes | S6.2 |
| `POST /v1/{area}/bookings` | Books the held time | S6.3 |
| `PATCH /v1/{area}/bookings` | Moves a booking | S6.4 |
| `DELETE /v1/{area}/bookings` | Cancels a booking | S6.4 |

- **No double booking:** requests for an area share one database, and a rule in it allows one claim per time.
- **No personal details:** it accepts a case number and a time. A name or phone number is refused.
- **Private by default:** every request except the health check needs a key.

It is written for Cloudflare Workers and Durable Objects. The tests run the same booking rules on SQLite in Node. They do not run Cloudflare itself.

## Run it

Needs Node 22.13 or newer and Python 3. There is nothing to install.

```bash
cd scheduling-service && npm test
```

To rebuild the backlog and the recorded demo, from the main folder:

```bash
python3 scripts/build_backlog.py && node scripts/record_demo.mjs
```

The Salesforce part is in `salesforce/`. It needs an org with Entitlements, Work Orders, Digital Experiences and Einstein generative AI turned on. `scripts/run_ai_test.py` and `scripts/run_scheduling_test.py` run the AI tests in that org. They use the org alias `drivecue`, or the one in `DRIVECUE_ORG`.

To keep the roles apart in your own org, set Account and Case to **Private** in Setup > Sharing Settings. Do this after the roles are in and before you deploy `sharingRules/`. I have not tested a full install in a new org.

## Credits

Built by Yuki Sheikh with help from an AI assistant. WSJF comes from the Scaled Agile Framework (SAFe).
