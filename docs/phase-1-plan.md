# Phase 1 — Foundation (Supabase + Express)

**Status:** Planned · **Started:** December 2026

## Goal
Real user accounts where each person sees **only their own data** — proven by
automated tests, not by "trust me."

**Out of scope:** new features, hosting, mobile, payments. The app should look
and work the same as today, just behind a login.

## Where this fits
Dad Wave is a personal training lab: log your own custom program, then turn that
data into evidence about what's working and what to do next.

| Phase | Goal |
|---|---|
| ✅ 0. Stabilize | Bug fixes from the first review |
| **1. Foundation** | **Supabase, logins, every row owned by a user, XSS fix** |
| 2. Capture more | Times, RPE, failure, rest, custom programs |
| 3. Insights | PRs, milestones, e1RM trends, plateau alerts, time-of-day and seasonal patterns |
| 4. Go mobile | Installable app, offline logging, store builds, Sign in with Google/Apple |
| 5. Premium | AI coach (paid tier) with spending limits, subscriptions |
| 6. Launch | Privacy policy, data export, account deletion, store listings |

## Decisions
| # | Decision | Choice |
|---|---|---|
| D1 | Backend | Supabase (Postgres + Auth + row-level security) with a small Express server for secret or paid work |
| D2 | Data access | All data goes through the Express API; Express queries Supabase *as the logged-in user*, so row-level security still applies |
| D3 | Login | Email + password now. Sign in with Google in Phase 4, together with Sign in with Apple (Apple requires it when Google login is offered) |
| D4 | Exercise library | Per user. A starter pack of common exercises is copied in at sign-up later |
| D5 | Workout times | Add nullable `started_at` / `ended_at` now, while the tables are being rebuilt |
| D6 | Existing data | Start fresh; the old SQLite data was test data |
| D7 | Frontend (Path A: Capacitor vs Path B: Expo) | **Open.** Decide before Phase 2 |
| D8 | Supabase setup | Done by hand in the dashboard, as a learning exercise |

## Architecture
```
Browser ──login──▶ Supabase Auth ──▶ token (a signed "membership card")
Browser ──/api/... + token──▶ Express ──checks token──▶ Supabase database
                                                     (row-level security: only your own rows)
```
Two locks on the door: Express checks the token, and even if Express has a bug,
the database refuses to return anyone else's rows.

## Steps
Each step is a small commit you can review.

- [x] **1.1 Setup:** create the `dad-wave-dev` project, install the Supabase command-line tool, add `.env.example`, write ADR-001 ("Why Supabase + Express")
- [ ] **1.2 Schema as migrations:** versioned SQL files in `supabase/migrations/`
- [ ] **1.3 Row-level security** on every table
- [ ] **1.4 Seed script** (`npm run seed`): 3 fake athletes, ~2 years of training, plus edge cases
- [ ] **1.5 Isolation tests, written before the app code:** User A cannot read, edit or delete User B's data
- [ ] **1.6 Express move-over:** login-check middleware; swap SQLite for Supabase one route at a time
- [ ] **1.7 Frontend:** sign-up, login and logout pages; send the token with every request; fix XSS (no raw `innerHTML` with user data)
- [ ] **1.8 Lock down AI:** endpoints require login and are off by default (`AI_ENABLED=false`)
- [ ] **1.9 Cleanup:** remove SQLite, write a README, final test run, tag the release `v0.2`

## Schema highlights
- `users` → `profiles`, linked to `auth.users`
- `user_id uuid not null default auth.uid()` on every table; each security rule is `user_id = auth.uid()`
- Exercises belong to a user; exercise names are unique per user (case-insensitive)
- Checks: `weight >= 0`, `reps >= 0`, `rep_range_min <= rep_range_max`
- `workouts.performed_on date` plus nullable `started_at` / `ended_at timestamptz`
- `ON DELETE CASCADE`: workout → workout_exercises → sets, and account → all of that user's data (needed for in-app account deletion)
- An exercise can't be deleted while a workout uses it (`RESTRICT`); the API returns the friendly 409 message

## Seed data: edge cases
- 0-rep sets, 0-weight (bodyweight) sets, absurd weights (2,000 lbs)
- Two workouts on the same day; a workout at 11:58 pm (a date-boundary trap)
- Emoji and Unicode names ("Bench Press 💪", "Développé couché")
- Empty workouts, exercises with no history, a brand-new user with no data
- XSS payloads in names and notes. They must show up as plain text.
- Training patterns for later analytics: steady progress, a plateau, a deload, a December dip, morning vs evening sessions

## Done means
- [ ] Two users can sign up, and neither can see the other's data (proven by tests)
- [ ] Every current feature works after login
- [ ] The XSS test strings display as plain text
- [ ] `npm test` passes, and `npm run seed` rebuilds the test data in one command
- [ ] No secret keys in the frontend or in git
- [ ] README and ADR-001 written
