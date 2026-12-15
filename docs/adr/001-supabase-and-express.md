# ADR-001: Supabase for data and login, a small Express server for secret work

**Status:** Accepted · **Date:** 2026-12-14

## Context
Dad Wave started as a single-user app: Express + SQLite, no login, every query
reading "the first user." The goal is now a shipped product: hosted online, then
in the Apple and Google app stores, with many users who must each see only their
own data. The core feature is analysis of training data (trends, seasons, rate
of progress), which needs a database that is good at aggregation queries.

## Options considered
| Option | Why not (or why) |
|---|---|
| Keep Express + SQLite, build login by hand | Great for learning, but we would own password security, backups and recovery ourselves, on a single machine. |
| Firebase | Excellent offline sync, but its document database is poor at analytics queries and costs money per document read. Our core feature is analytics. |
| **Supabase** | Hosted Postgres (real SQL), built-in login (email, Google, Apple), row-level security, automatic backups, a free tier, and open source (we can host it ourselves if we ever leave). |

For server logic: Supabase Edge Functions would remove the server, but they use
an unfamiliar runtime (Deno) and are harder to debug. Having no server at all is
ruled out, because the paid AI key would be exposed in the app.

## Decision
- **Supabase** for the database, login and row-level security.
- **A small Express server** for work that needs secrets or money: AI calls,
  premium checks and heavy statistics.
- **All app data flows through the Express API.** Express queries Supabase *as
  the logged-in user* (by forwarding their token), so row-level security applies
  even if Express has a bug. Two locks on the door.

## Consequences
- ✅ Real accounts and per-user data isolation without hand-built login code
- ✅ SQL skills transfer to any future job or stack
- ✅ The same API can serve the web app and a future mobile app
- ⚠️ Row-level security rules must be correct, and automated tests must prove it
- ⚠️ The Express server must be hosted too (about $5–7 a month), in addition to Supabase
- ⚠️ The free Supabase tier pauses after a week with no activity (fine for dev; prod will need the paid plan, about $25 a month)
- ⚠️ No offline sync built in; this has to be designed in Phase 4
