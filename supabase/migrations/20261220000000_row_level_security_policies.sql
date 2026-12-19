-- ════════════════════════════════════════════════════════════════
-- Migration 003: row-level security policies
--
-- Migration 001 locked every table (RLS on, no policies = no rows).
-- This migration hands out the keys: each signed-in user may see and
-- change ONLY the rows where user_id is them.
--
-- HOW A POLICY READS:
--   create policy "<name>" on <table>
--     for <select | insert | update | delete>    -- which action
--     to authenticated                           -- which role (signed-in users only)
--     using (<rule>)        -- which EXISTING rows you may see/touch
--     with check (<rule>);  -- what NEW or CHANGED rows must look like
--
-- WHY "(select auth.uid())" AND NOT JUST "auth.uid()":
-- Wrapped in a select, Postgres works out your id ONCE per query
-- instead of once per row. Same answer, much faster on big tables.
-- (Supabase's performance advisor flags the unwrapped form.)
--
-- WHAT HAPPENS WHEN A RULE SAYS NO:
--   select / update / delete on someone else's rows → they are simply
--     invisible: 0 rows, no error. You can't touch what you can't see.
--   insert / update that breaks "with check" → an error.
-- ════════════════════════════════════════════════════════════════


-- ── ANONYMOUS VISITORS GET NOTHING ────────────────────────────────
-- Supabase grants table access to the "anon" role (not signed in) by
-- default. No policy below lets anon in anyway, but removing the
-- grant is a second lock: anon is refused before RLS is even asked.

revoke all on public.profiles, public.bodyweight_log, public.exercises,
              public.workouts, public.workout_exercises, public.sets
  from anon;


-- ── PROFILES ──────────────────────────────────────────────────────
-- Read and edit your own profile only.
-- No INSERT policy: the sign-up trigger creates profiles.
-- No DELETE policy: deleting the ACCOUNT (auth.users) is the only way
-- to remove a profile, and it cascades to all of the user's data.

create policy "profiles: read own"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

create policy "profiles: update own"
  on public.profiles for update to authenticated
  using      (id = (select auth.uid()))
  with check (id = (select auth.uid()));


-- ── EVERY OTHER TABLE: full control of your own rows ──────────────
-- Same four rules on each table. "with check" on insert and update
-- stops anyone creating a row in someone else's name, or handing an
-- existing row over to another user.

-- bodyweight_log
create policy "bodyweight_log: read own"   on public.bodyweight_log for select to authenticated
  using (user_id = (select auth.uid()));
create policy "bodyweight_log: add own"    on public.bodyweight_log for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "bodyweight_log: update own" on public.bodyweight_log for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "bodyweight_log: delete own" on public.bodyweight_log for delete to authenticated
  using (user_id = (select auth.uid()));

-- exercises
create policy "exercises: read own"   on public.exercises for select to authenticated
  using (user_id = (select auth.uid()));
create policy "exercises: add own"    on public.exercises for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "exercises: update own" on public.exercises for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "exercises: delete own" on public.exercises for delete to authenticated
  using (user_id = (select auth.uid()));

-- workouts
create policy "workouts: read own"   on public.workouts for select to authenticated
  using (user_id = (select auth.uid()));
create policy "workouts: add own"    on public.workouts for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "workouts: update own" on public.workouts for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "workouts: delete own" on public.workouts for delete to authenticated
  using (user_id = (select auth.uid()));

-- workout_exercises
create policy "workout_exercises: read own"   on public.workout_exercises for select to authenticated
  using (user_id = (select auth.uid()));
create policy "workout_exercises: add own"    on public.workout_exercises for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "workout_exercises: update own" on public.workout_exercises for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "workout_exercises: delete own" on public.workout_exercises for delete to authenticated
  using (user_id = (select auth.uid()));

-- sets
create policy "sets: read own"   on public.sets for select to authenticated
  using (user_id = (select auth.uid()));
create policy "sets: add own"    on public.sets for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "sets: update own" on public.sets for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "sets: delete own" on public.sets for delete to authenticated
  using (user_id = (select auth.uid()));
