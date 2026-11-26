-- Planificación deportiva: season planning per club (trainings, friendlies, holidays, rest days)
-- and the assistant's provisional proposals. Official matches are NOT stored here: they are read
-- from the FCF calendar and from public.matches, so nothing is duplicated.

create table if not exists public.plan_settings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  -- ISO weekdays of the usual trainings (1 = Monday … 7 = Sunday)
  training_days smallint[] not null default '{}',
  training_time text,
  training_duration integer not null default 90,
  -- 'senior' | 'juvenil' | 'cadete' | 'infantil' | 'alevin' | 'benjamin'
  category text,
  -- 'conservadora' | 'equilibrada' | 'competitiva'
  strategy text not null default 'equilibrada',
  -- alert thresholds, e.g. {"maxDaysWithoutTraining":5,"maxDaysWithoutMatch":14,...}
  thresholds jsonb not null default '{}'::jsonb,
  squad_size integer,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (club_id, season)
);

create table if not exists public.plan_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  -- 'training' | 'friendly' | 'internal' | 'vacation' | 'holiday' | 'no_competition' | 'rest'
  kind text not null,
  -- 'proposed' (assistant, provisional) | 'pending' | 'confirmed' | 'done' | 'cancelled' | 'rejected'
  status text not null default 'confirmed',
  -- 'manual' | 'routine' (an edited usual training) | 'assistant'
  source text not null default 'manual',
  date date not null,
  end_date date,
  start_time text,
  duration_min integer,
  title text,
  objective text,
  intensity text,            -- 'low' | 'medium' | 'high'
  session_type text,         -- 'tecnica' | 'tactica' | 'fisica' | 'partido_interno' | 'recuperacion' | 'activacion' | 'mixta'
  technical text,
  tactical text,
  physical text,
  match_situations text,
  recovery text,
  notes text,
  attendance_expected integer,
  attendance_actual integer,
  -- holiday / vacation periods: days inside the period when the team can train
  available_dates date[] not null default '{}',
  -- friendlies
  opponent text,
  opponent_level text,       -- 'inferior' | 'similar' | 'superior'
  venue text,
  priority text,             -- 'alta' | 'media' | 'baja'
  reason text,               -- why the assistant proposed it
  ent_session_id uuid references public.ent_sessions(id) on delete set null,
  -- de-duplication key for assistant proposals and edited usual trainings
  plan_key text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

grant select, insert, update, delete on public.plan_settings to authenticated;
grant all on public.plan_settings to service_role;
grant select, insert, update, delete on public.plan_events to authenticated;
grant all on public.plan_events to service_role;

create unique index if not exists plan_events_key_uidx on public.plan_events (club_id, season, plan_key) where plan_key is not null;
create index if not exists plan_events_club_date_idx on public.plan_events (club_id, season, date);

alter table public.plan_settings enable row level security;
alter table public.plan_events enable row level security;

create policy "plan_settings_own" on public.plan_settings for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "plan_events_own" on public.plan_events for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
