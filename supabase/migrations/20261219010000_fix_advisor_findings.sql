-- ════════════════════════════════════════════════════════════════
-- Migration 002: fixes from Supabase's security and performance advisors
--
-- Applied migrations are never edited (other databases may already
-- have run them). Corrections go in a new migration, like this one.
-- ════════════════════════════════════════════════════════════════


-- ── SECURITY: helper functions are for triggers only ──────────────
-- Postgres lets everyone ("public") run new functions by default, and
-- Supabase exposes functions in the public schema as API endpoints
-- (/rest/v1/rpc/...). handle_new_user runs with elevated rights
-- (security definer), so no one but the database itself should be
-- able to call it. Triggers still work after this: they don't need
-- EXECUTE permission.

revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.set_updated_at()  from public, anon, authenticated;


-- ── PERFORMANCE: index the full composite foreign keys ────────────
-- Migration 001 indexed only the first column of each two-column
-- foreign key. Replace those with indexes that cover both columns,
-- so cascade deletes and ownership checks never scan a whole table.

drop index public.sets_workout_exercise;
drop index public.workout_exercises_workout;
drop index public.workout_exercises_exercise;

create index sets_workout_exercise_user       on public.sets (workout_exercise_id, user_id);
create index workout_exercises_workout_user   on public.workout_exercises (workout_id, user_id, order_index);
create index workout_exercises_exercise_user  on public.workout_exercises (exercise_id, user_id);
