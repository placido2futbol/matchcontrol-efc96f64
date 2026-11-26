-- Clubs can be disabled (hidden from the app) without touching their data.

-- A disabled club keeps its teams, matches, callups and boards; enabling it again shows everything back.

alter table public.clubs add column if not exists archived_at timestamptz;
