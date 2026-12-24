# DriveCue

> **A made-up use case, inspired by everyday life.** Torkit QuenchIt, its customers and their cars are fictional. Nothing here is based on any employer's or client's work.

**The problem:** your car breaks down. The shop calls while you are at work, and you call back after they close. A two-hour repair takes a week, because nobody reached the right person at the right time.

**The solution:** an AI agent that opens the case, works out who to contact and when, and books the repair by phone.

## What is built

| Part | Status |
|---|---|
| Use cases, 14 ranked features and 22 user stories | Done: [BACKLOG.md](BACKLOG.md) |
| Product page with live WSJF ranking | Done: [docs/index.html](docs/index.html) |
| Booking microservice | Built, 20 automated tests pass, not deployed yet |
| AI agent, case system and phone line | Planned |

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

## Credits

Built by Yuki Sheikh with help from an AI assistant. WSJF comes from the Scaled Agile Framework (SAFe).
