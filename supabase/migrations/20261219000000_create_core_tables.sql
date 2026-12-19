-- ════════════════════════════════════════════════════════════════
-- Migration 001: core tables
--
-- Creates the six tables Dad Wave needs, with guardrails (CHECK
-- constraints), ownership (user_id on every row), and indexes.
--
-- SECURITY NOTE: every table has row-level security switched ON at
-- the end of this file, with NO policies yet. In Postgres, "RLS on +
-- no policies" means "nobody gets any rows" (except the secret key).
-- The next migration (1.3) adds the policies that let each user see
-- only their own rows. Locked first, then opened carefully.
-- ════════════════════════════════════════════════════════════════


-- ── HELPER: keep updated_at current ───────────────────────────────
-- Every table has an updated_at column. This trigger function stamps
-- it on every UPDATE, so we always know when a row last changed.
-- (Phase 4 offline sync will rely on this: "what changed since X?")

create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;


-- ── PROFILES ──────────────────────────────────────────────────────
-- One row per account. The id IS the Supabase Auth user id, so
-- deleting the account deletes the profile (and, through cascades,
-- everything the user owns).

create table public.profiles (
  id             uuid primary key references auth.users (id) on delete cascade,
  first_name     text check (char_length(first_name) between 1 and 50),
  last_name      text check (char_length(last_name) between 1 and 50),
  birth_year     integer check (birth_year between 1900 and 2100),   -- a fact; age is calculated
  sex            text check (sex in ('male', 'female', 'other', 'prefer_not_to_say')),
  preferred_unit text not null default 'lbs' check (preferred_unit in ('lbs', 'kg')),
  theme          text not null default 'light' check (theme in ('light', 'dark')),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

-- When someone signs up, create their (mostly empty) profile automatically.
-- "security definer" lets this function write to public.profiles even
-- though it is triggered from Supabase's private auth schema.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ── BODYWEIGHT LOG ────────────────────────────────────────────────

create table public.bodyweight_log (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  bodyweight  numeric(6, 2) not null check (bodyweight > 0 and bodyweight < 1500),
  unit        text not null check (unit in ('lbs', 'kg')),
  recorded_at timestamptz not null default now(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);


-- ── EXERCISES (each user's personal library) ──────────────────────

create table public.exercises (
  id                    uuid primary key default gen_random_uuid(),
  user_id               uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name                  text not null check (char_length(trim(name)) between 1 and 100),
  equipment             text not null check (equipment in ('Barbell', 'Dumbbell', 'Machine', 'Cable', 'Bodyweight', 'Other')),
  exercise_type         text not null check (exercise_type in ('Compound', 'Isolation')),
  weight_increment      numeric(6, 2) not null check (weight_increment > 0),
  weight_increment_unit text not null default 'lbs' check (weight_increment_unit in ('lbs', 'kg')),
  rep_range_min         integer not null check (rep_range_min >= 1),
  rep_range_max         integer not null check (rep_range_max <= 100),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),

  check (rep_range_min <= rep_range_max),

  -- Lets child tables use a composite foreign key: (exercise_id, user_id)
  unique (id, user_id)
);

-- No duplicate names per user, ignoring case and spaces: "Squat" = " squat "
create unique index exercises_user_name_unique
  on public.exercises (user_id, lower(trim(name)));


-- ── WORKOUTS ──────────────────────────────────────────────────────

create table public.workouts (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  title        text not null check (char_length(trim(title)) between 1 and 100),
  subtitle     text check (char_length(subtitle) <= 200),
  performed_on date not null,          -- the training day, as the athlete sees it
  started_at   timestamptz,            -- exact moment, stored in UTC (optional for now)
  ended_at     timestamptz,
  timezone     text,                   -- e.g. 'America/New_York', so 6 am stays 6 am in analytics
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),

  check (ended_at is null or started_at is null or ended_at >= started_at),

  unique (id, user_id)
);


-- ── WORKOUT EXERCISES (which exercises, in what order) ────────────

create table public.workout_exercises (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid(),
  workout_id  uuid not null,
  exercise_id uuid not null,
  order_index integer not null default 0 check (order_index >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),

  -- COMPOSITE FOREIGN KEYS: the workout and the exercise must belong
  -- to the SAME user as this row. The database itself refuses to link
  -- your workout to someone else's exercise, whatever the app does.
  foreign key (workout_id, user_id)  references public.workouts (id, user_id)  on delete cascade,
  foreign key (exercise_id, user_id) references public.exercises (id, user_id) on delete restrict,

  unique (id, user_id)
);


-- ── SETS ──────────────────────────────────────────────────────────

create table public.sets (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null default auth.uid(),
  workout_exercise_id uuid not null,
  set_number          integer not null check (set_number >= 1),
  set_type            text not null default 'working' check (set_type in ('warmup', 'working')),
  weight              numeric(7, 2) not null check (weight >= 0 and weight < 10000),
  weight_unit         text not null check (weight_unit in ('lbs', 'kg')),   -- stored exactly as entered
  reps                integer not null check (reps between 0 and 1000),
  notes               text check (char_length(notes) <= 500),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),

  foreign key (workout_exercise_id, user_id)
    references public.workout_exercises (id, user_id) on delete cascade,

  -- No two sets share a number within one exercise. DEFERRABLE means the
  -- check runs at the END of a transaction, so renumbering 1,2,3 after a
  -- delete doesn't trip over itself halfway through.
  constraint sets_unique_number unique (workout_exercise_id, set_number)
    deferrable initially deferred
);


-- ── INDEXES (speed for the queries the app actually runs) ─────────
-- Postgres does NOT index foreign keys automatically.

create index bodyweight_log_user_recorded on public.bodyweight_log (user_id, recorded_at desc);
create index workouts_user_performed      on public.workouts (user_id, performed_on desc);
create index workout_exercises_workout    on public.workout_exercises (workout_id, order_index);
create index workout_exercises_exercise   on public.workout_exercises (exercise_id);
create index sets_workout_exercise        on public.sets (workout_exercise_id);


-- ── updated_at TRIGGERS ───────────────────────────────────────────

create trigger set_updated_at before update on public.profiles          for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.bodyweight_log    for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.exercises         for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.workouts          for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.workout_exercises for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.sets              for each row execute function public.set_updated_at();


-- ── LOCK EVERYTHING (policies come in the next migration) ─────────

alter table public.profiles          enable row level security;
alter table public.bodyweight_log    enable row level security;
alter table public.exercises         enable row level security;
alter table public.workouts          enable row level security;
alter table public.workout_exercises enable row level security;
alter table public.sets              enable row level security;
