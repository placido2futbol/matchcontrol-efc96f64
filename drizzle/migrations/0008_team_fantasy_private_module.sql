-- ════════════════════════════════════════════════════════════════════════════
-- TEAM FANTASY · La liga de tu equipo
-- ════════════════════════════════════════════════════════════════════════════
-- A private Fantasy league inside each club and season. Players have no account: they take part
-- from their personal Portal link (public.portal_access.token), always through the security
-- definer functions below. The coach (club owner) manages rounds and settings with his account.
--
-- Privacy by design:
--  · fantasy_votes and fantasy_nominations have RLS on and NO policies: nobody can read or write
--    them through the API, not even the coach. Only the functions below touch them.
--  · The coach only gets aggregates (median per criterion, nomination counts) and only when a
--    player has at least the minimum number of votes (fantasy_vote_summary). Each call is audited.
--  · Anomalies are reported with pseudonyms, never with the voter's identity.
--  · Recomputing a round deletes and rewrites its results in one transaction: points never double.
-- Reuses: clubs, matches, match_players, callups, callup_players, players, portal_access, portal_norm.

-- ─── Helpers ────────────────────────────────────────────────────────────────

create or replace function public.fantasy_owns(_club uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.clubs c where c.id = _club and c.user_id = auth.uid())
$$;

-- ─── Tables ─────────────────────────────────────────────────────────────────

create table if not exists public.fantasy_settings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  enabled boolean not null default false,
  -- Temporarily paused by the coach (nothing can be saved by players)
  suspended boolean not null default false,
  -- Every tunable: mode, criteria, minimum votes, lineup size, scoring, visibility, privacy…
  config jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  unique (club_id, season)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_settings TO authenticated;
GRANT ALL ON public.fantasy_settings TO service_role;

create table if not exists public.fantasy_rounds (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  match_id uuid not null references public.matches(id) on delete cascade,
  number integer,
  status text not null default 'pending_callup' check (status in
    ('pending_callup', 'lineups_open', 'in_play', 'pending_confirmation', 'voting', 'scoring', 'finished')),
  lineup_deadline timestamptz,
  vote_opens_at timestamptz,
  vote_closes_at timestamptz,
  -- Official data confirmed by the coach: result and, per player, played / goals / assists / position
  confirmed jsonb,
  -- Normalised names allowed to vote (players called for the match)
  eligible_voters text[] not null default '{}',
  -- Team-level aggregates only (never per voter): used for collective challenges
  team_summary jsonb,
  computed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (match_id)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_rounds TO authenticated;
GRANT ALL ON public.fantasy_rounds TO service_role;
create index if not exists fantasy_rounds_club_idx on public.fantasy_rounds (club_id, season);

create table if not exists public.fantasy_lineups (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  access_id uuid not null references public.portal_access(id) on delete cascade,
  captain text,
  updated_at timestamptz not null default now(),
  unique (round_id, access_id)
);
GRANT SELECT ON public.fantasy_lineups TO authenticated;
GRANT ALL ON public.fantasy_lineups TO service_role;

create table if not exists public.fantasy_lineup_players (
  id uuid primary key default gen_random_uuid(),
  lineup_id uuid not null references public.fantasy_lineups(id) on delete cascade,
  player_name text not null,
  slot integer not null,
  is_bench boolean not null default false,
  unique (lineup_id, player_name)
);
GRANT SELECT ON public.fantasy_lineup_players TO authenticated;
GRANT ALL ON public.fantasy_lineup_players TO service_role;

create table if not exists public.fantasy_votes (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  voter_id uuid not null references public.portal_access(id) on delete cascade,
  target_name text not null,
  -- { criterion: 1..5 }
  ratings jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (round_id, voter_id, target_name)
);
GRANT ALL ON public.fantasy_votes TO service_role;

create table if not exists public.fantasy_nominations (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  voter_id uuid not null references public.portal_access(id) on delete cascade,
  award text not null,
  target_name text not null,
  created_at timestamptz not null default now(),
  unique (round_id, voter_id, award)
);
GRANT ALL ON public.fantasy_nominations TO service_role;

create table if not exists public.fantasy_player_scores (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  player_name text not null,
  points numeric not null default 0,
  -- { sport, recognition, rating, collective } and the detail of each concept
  breakdown jsonb not null default '{}'::jsonb,
  unique (round_id, player_name)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_player_scores TO authenticated;
GRANT ALL ON public.fantasy_player_scores TO service_role;

create table if not exists public.fantasy_manager_scores (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  access_id uuid not null references public.portal_access(id) on delete cascade,
  manager_name text not null,
  points numeric not null default 0,
  breakdown jsonb not null default '{}'::jsonb,
  unique (round_id, access_id)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_manager_scores TO authenticated;
GRANT ALL ON public.fantasy_manager_scores TO service_role;

create table if not exists public.fantasy_awards (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.fantasy_rounds(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  award text not null,
  player_name text not null,
  reason text,
  unique (round_id, award, player_name)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_awards TO authenticated;
GRANT ALL ON public.fantasy_awards TO service_role;

create table if not exists public.fantasy_badges (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  key text not null,
  title text not null,
  description text,
  icon text,
  unique (club_id, season, key)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_badges TO authenticated;
GRANT ALL ON public.fantasy_badges TO service_role;

create table if not exists public.fantasy_player_badges (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  player_name text not null,
  badge_key text not null,
  round_id uuid references public.fantasy_rounds(id) on delete set null,
  earned_at timestamptz not null default now(),
  unique (club_id, season, player_name, badge_key)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_player_badges TO authenticated;
GRANT ALL ON public.fantasy_player_badges TO service_role;

create table if not exists public.fantasy_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  key text not null,
  title text not null,
  description text,
  -- How progress is measured (computed by the app from the season data), or 'manual'
  metric text not null,
  target numeric not null check (target > 0),
  reward_points numeric not null default 3,
  badge_key text,
  deadline date,
  active boolean not null default true,
  -- Progress set by hand for 'manual' challenges (e.g. a team activity)
  manual_progress numeric not null default 0,
  created_at timestamptz not null default now(),
  unique (club_id, season, key)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_challenges TO authenticated;
GRANT ALL ON public.fantasy_challenges TO service_role;

create table if not exists public.fantasy_challenge_progress (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.fantasy_challenges(id) on delete cascade,
  value numeric not null default 0,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (challenge_id)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_challenge_progress TO authenticated;
GRANT ALL ON public.fantasy_challenge_progress TO service_role;

create table if not exists public.fantasy_notifications (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  round_id uuid references public.fantasy_rounds(id) on delete cascade,
  kind text not null,
  title text not null,
  body text,
  -- null: for everybody; otherwise only for that player
  target_name text,
  created_at timestamptz not null default now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_notifications TO authenticated;
GRANT ALL ON public.fantasy_notifications TO service_role;
create index if not exists fantasy_notifications_club_idx on public.fantasy_notifications (club_id, season, created_at desc);

-- Positive wall: only predefined messages, always signed (no anonymous free text)
create table if not exists public.fantasy_posts (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  -- null when the coach posts
  author_access_id uuid references public.portal_access(id) on delete cascade,
  author_name text not null,
  kind text not null check (kind in ('kudos', 'thanks', 'celebrate', 'cheer', 'photo')),
  template_key text not null,
  target_name text,
  photo_url text,
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_posts TO authenticated;
GRANT ALL ON public.fantasy_posts TO service_role;
create index if not exists fantasy_posts_club_idx on public.fantasy_posts (club_id, season, created_at desc);

create table if not exists public.fantasy_reactions (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.fantasy_posts(id) on delete cascade,
  access_id uuid not null references public.portal_access(id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default now(),
  unique (post_id, access_id, emoji)
);
GRANT SELECT ON public.fantasy_reactions TO authenticated;
GRANT ALL ON public.fantasy_reactions TO service_role;

create table if not exists public.fantasy_reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.fantasy_posts(id) on delete cascade,
  access_id uuid not null references public.portal_access(id) on delete cascade,
  reason text not null,
  resolved boolean not null default false,
  created_at timestamptz not null default now(),
  unique (post_id, access_id)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fantasy_reports TO authenticated;
GRANT ALL ON public.fantasy_reports TO service_role;

create table if not exists public.fantasy_audit_logs (
  id uuid primary key default gen_random_uuid(),
  club_id uuid references public.clubs(id) on delete cascade,
  actor uuid,
  action text not null,
  details jsonb,
  created_at timestamptz not null default now()
);
GRANT SELECT ON public.fantasy_audit_logs TO authenticated;
GRANT ALL ON public.fantasy_audit_logs TO service_role;

-- ─── Row level security ─────────────────────────────────────────────────────

do $$
declare t text;
begin
  foreach t in array array['fantasy_settings', 'fantasy_rounds', 'fantasy_lineups', 'fantasy_lineup_players', 'fantasy_votes',
    'fantasy_nominations', 'fantasy_player_scores', 'fantasy_manager_scores', 'fantasy_awards', 'fantasy_badges',
    'fantasy_player_badges', 'fantasy_challenges', 'fantasy_challenge_progress', 'fantasy_notifications', 'fantasy_posts',
    'fantasy_reactions', 'fantasy_reports', 'fantasy_audit_logs'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- The coach manages his own club's data
do $$
declare t text;
begin
  foreach t in array array['fantasy_settings', 'fantasy_rounds', 'fantasy_player_scores', 'fantasy_manager_scores', 'fantasy_awards',
    'fantasy_badges', 'fantasy_player_badges', 'fantasy_challenges', 'fantasy_notifications', 'fantasy_posts'] loop
    execute format('drop policy if exists "%s_owner" on public.%I', t, t);
    execute format('create policy "%s_owner" on public.%I for all to authenticated using (public.fantasy_owns(club_id)) with check (public.fantasy_owns(club_id))', t, t);
  end loop;
end $$;

drop policy if exists "fantasy_challenge_progress_owner" on public.fantasy_challenge_progress;
create policy "fantasy_challenge_progress_owner" on public.fantasy_challenge_progress for all to authenticated
  using (exists (select 1 from public.fantasy_challenges c where c.id = challenge_id and public.fantasy_owns(c.club_id)))
  with check (exists (select 1 from public.fantasy_challenges c where c.id = challenge_id and public.fantasy_owns(c.club_id)));

-- Lineups are not sensitive: the coach can read them (to compute the managers' points), never write them
drop policy if exists "fantasy_lineups_owner_read" on public.fantasy_lineups;
create policy "fantasy_lineups_owner_read" on public.fantasy_lineups for select to authenticated
  using (exists (select 1 from public.fantasy_rounds r where r.id = round_id and public.fantasy_owns(r.club_id)));
drop policy if exists "fantasy_lineup_players_owner_read" on public.fantasy_lineup_players;
create policy "fantasy_lineup_players_owner_read" on public.fantasy_lineup_players for select to authenticated
  using (exists (select 1 from public.fantasy_lineups l join public.fantasy_rounds r on r.id = l.round_id
                 where l.id = lineup_id and public.fantasy_owns(r.club_id)));

-- Reactions and reports: the coach reads them to moderate
drop policy if exists "fantasy_reactions_owner_read" on public.fantasy_reactions;
create policy "fantasy_reactions_owner_read" on public.fantasy_reactions for select to authenticated
  using (exists (select 1 from public.fantasy_posts p where p.id = post_id and public.fantasy_owns(p.club_id)));
drop policy if exists "fantasy_reports_owner" on public.fantasy_reports;
create policy "fantasy_reports_owner" on public.fantasy_reports for all to authenticated
  using (exists (select 1 from public.fantasy_posts p where p.id = post_id and public.fantasy_owns(p.club_id)))
  with check (exists (select 1 from public.fantasy_posts p where p.id = post_id and public.fantasy_owns(p.club_id)));

-- Audit log: the coach can read his club's entries; nobody can change them through the API
drop policy if exists "fantasy_audit_owner_read" on public.fantasy_audit_logs;
create policy "fantasy_audit_owner_read" on public.fantasy_audit_logs for select to authenticated using (public.fantasy_owns(club_id));

-- fantasy_votes, fantasy_nominations: no policies at all (private; only the functions below).

-- ─── Player side (Portal link) ──────────────────────────────────────────────

-- The active player link for a code, or nothing
create or replace function public.fantasy_access(_token text) returns public.portal_access
language plpgsql stable security definer set search_path = public as $$
declare _a public.portal_access; _s public.fantasy_settings;
begin
  if _token is null or length(_token) < 32 then return null; end if;
  select * into _a from public.portal_access where token = _token and active;
  return _a;
end $$;

-- Settings of the link's club, only when the module is on and not suspended
create or replace function public.fantasy_live_settings(_a public.portal_access) returns public.fantasy_settings
language sql stable security definer set search_path = public as $$
  select s.* from public.fantasy_settings s
  where s.club_id = _a.club_id and s.season = _a.season and s.enabled and not s.suspended
$$;

-- Players called for the round's match (starters, substitutes or simply called)
create or replace function public.fantasy_round_callup(_round uuid) returns table (name text, dorsal text, status text)
language sql stable security definer set search_path = public as $$
  select cp.player_name, cp.dorsal, cp.status
  from public.fantasy_rounds r
  join public.callups c on c.match_id = r.match_id and c.club_id = r.club_id and c.season = r.season and c.user_id = r.user_id
  join public.callup_players cp on cp.callup_id = c.id
  where r.id = _round and cp.status <> 'not_called'
  order by cp.position_order
$$;

-- Everything the player's Fantasy screens need, in one call
create or replace function public.fantasy_portal_get(_token text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _me text;
  _min int;
  _rounds jsonb;
  _res jsonb;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then return null; end if;
  select * into _s from public.fantasy_settings where club_id = _a.club_id and season = _a.season;
  if _s.id is null or not _s.enabled then return jsonb_build_object('enabled', false); end if;
  _me := public.portal_norm(_a.player_name);
  _min := greatest(1, coalesce((_s.config->>'min_votes')::int, 3));

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id, 'number', r.number, 'status', r.status, 'match_id', r.match_id,
      'lineup_deadline', r.lineup_deadline, 'vote_opens_at', r.vote_opens_at, 'vote_closes_at', r.vote_closes_at,
      'match', jsonb_build_object('date', m.match_date, 'time', m.match_time, 'home', m.home_team_name, 'away', m.away_team_name,
                                  'home_score', m.home_score, 'away_score', m.away_score, 'status', m.status),
      'result', r.confirmed->'result',
      'participants', (select coalesce(jsonb_agg(p->>'name'), '[]'::jsonb) from jsonb_array_elements(coalesce(r.confirmed->'players', '[]'::jsonb)) p
                        where coalesce((p->>'played')::boolean, false)),
      'can_vote', _me = any(r.eligible_voters))
    order by m.match_date nulls last, r.number), '[]'::jsonb)
  into _rounds
  from public.fantasy_rounds r join public.matches m on m.id = r.match_id
  where r.club_id = _a.club_id and r.season = _a.season;

  _res := jsonb_build_object(
    'enabled', true,
    'suspended', _s.suspended,
    'me', jsonb_build_object('access_id', _a.id, 'name', _a.player_name, 'dorsal', _a.dorsal, 'role', _a.role),
    'config', _s.config,
    'rounds', _rounds,
    -- Callups of rounds where lineups can be built
    'callups', (select coalesce(jsonb_object_agg(r.id, (select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'dorsal', c.dorsal, 'status', c.status)), '[]'::jsonb)
                                                       from public.fantasy_round_callup(r.id) c)), '{}'::jsonb)
                from public.fantasy_rounds r where r.club_id = _a.club_id and r.season = _a.season and r.status in ('lineups_open', 'in_play', 'pending_confirmation')),
    -- My own lineups
    'my_lineups', (select coalesce(jsonb_agg(jsonb_build_object('round_id', l.round_id, 'captain', l.captain, 'updated_at', l.updated_at,
                      'players', (select coalesce(jsonb_agg(jsonb_build_object('name', lp.player_name, 'slot', lp.slot, 'bench', lp.is_bench) order by lp.is_bench, lp.slot), '[]'::jsonb)
                                  from public.fantasy_lineup_players lp where lp.lineup_id = l.id))), '[]'::jsonb)
                   from public.fantasy_lineups l join public.fantasy_rounds r on r.id = l.round_id
                   where l.access_id = _a.id and r.club_id = _a.club_id and r.season = _a.season),
    -- My own votes (only mine; nobody else's) for rounds still in voting
    'my_votes', (select coalesce(jsonb_agg(jsonb_build_object('round_id', v.round_id, 'target', v.target_name, 'ratings', v.ratings)), '[]'::jsonb)
                 from public.fantasy_votes v join public.fantasy_rounds r on r.id = v.round_id
                 where v.voter_id = _a.id and r.club_id = _a.club_id and r.season = _a.season and r.status = 'voting'),
    'my_nominations', (select coalesce(jsonb_agg(jsonb_build_object('round_id', n.round_id, 'award', n.award, 'target', n.target_name)), '[]'::jsonb)
                       from public.fantasy_nominations n join public.fantasy_rounds r on r.id = n.round_id
                       where n.voter_id = _a.id and r.club_id = _a.club_id and r.season = _a.season and r.status = 'voting'),
    -- Managers' league (public by default)
    'managers', (select coalesce(jsonb_agg(jsonb_build_object('round_id', ms.round_id, 'access_id', ms.access_id, 'name', ms.manager_name, 'points', ms.points)), '[]'::jsonb)
                 from public.fantasy_manager_scores ms where ms.club_id = _a.club_id and ms.season = _a.season and exists (select 1 from public.fantasy_rounds published where published.id = ms.round_id and published.status = 'finished')),
    -- Real players' points: only my own unless the coach made them public
    'player_scores', (select coalesce(jsonb_agg(jsonb_build_object('round_id', ps.round_id, 'name', ps.player_name, 'points', ps.points, 'breakdown', ps.breakdown)), '[]'::jsonb)
                      from public.fantasy_player_scores ps
                      where ps.club_id = _a.club_id and ps.season = _a.season and exists (select 1 from public.fantasy_rounds published where published.id = ps.round_id and published.status = 'finished')
                        and (public.portal_norm(ps.player_name) = _me or coalesce((_s.config->'visible'->>'player_points')::boolean, false))),
    'awards', (select coalesce(jsonb_agg(jsonb_build_object('round_id', aw.round_id, 'award', aw.award, 'name', aw.player_name, 'reason', aw.reason)), '[]'::jsonb)
               from public.fantasy_awards aw where aw.club_id = _a.club_id and aw.season = _a.season and exists (select 1 from public.fantasy_rounds published where published.id = aw.round_id and published.status = 'finished')
                 -- Constructive mode: each player only sees his own recognitions
                 and (coalesce(_s.config->>'mode', 'constructive') = 'recognition' or public.portal_norm(aw.player_name) = _me)),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object('name', b.player_name, 'badge', b.badge_key, 'earned_at', b.earned_at)), '[]'::jsonb)
               from public.fantasy_player_badges b where b.club_id = _a.club_id and b.season = _a.season
                 and (coalesce(_s.config->>'mode', 'constructive') = 'recognition' or public.portal_norm(b.player_name) = _me)),
    'challenges', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'key', c.key, 'title', c.title, 'description', c.description, 'metric', c.metric,
                     'target', c.target, 'reward_points', c.reward_points, 'badge_key', c.badge_key, 'deadline', c.deadline,
                     'value', coalesce(p.value, 0), 'completed_at', p.completed_at) order by c.created_at), '[]'::jsonb)
                   from public.fantasy_challenges c left join public.fantasy_challenge_progress p on p.challenge_id = c.id
                   where c.club_id = _a.club_id and c.season = _a.season and c.active),
    -- My private evolution: my own averages per round, only when enough team-mates rated me
    'my_ratings', (select coalesce(jsonb_agg(x order by x->>'round_id'), '[]'::jsonb) from (
                     select jsonb_build_object('round_id', v.round_id, 'votes', count(*),
                       'avg', (select jsonb_object_agg(k, round(avgv, 2)) from (
                                 select e.key k, avg((e.value)::numeric) avgv
                                 from public.fantasy_votes v2, jsonb_each_text(v2.ratings) e
                                 where v2.round_id = v.round_id and public.portal_norm(v2.target_name) = _me group by e.key having count(*) >= _min) q)) x
                     from public.fantasy_votes v join public.fantasy_rounds r on r.id = v.round_id
                     where r.club_id = _a.club_id and r.season = _a.season and r.status = 'finished'
                       and public.portal_norm(v.target_name) = _me
                     group by v.round_id having count(*) >= _min) t),
    'squad', (select coalesce(jsonb_agg(distinct jsonb_build_object('name', pl.name, 'dorsal', pl.dorsal,
                'photo_url', case when coalesce((_s.config->>'photos')::boolean, true) and not coalesce((_s.config->>'minors')::boolean, false) then pl.photo_url end)), '[]'::jsonb)
              from public.players pl where pl.team_id = _a.team_id),
    'wall', (select coalesce(jsonb_agg(w order by w->>'created_at' desc), '[]'::jsonb) from (
               select jsonb_build_object('id', p.id, 'author', p.author_name, 'mine', p.author_access_id = _a.id, 'kind', p.kind,
                 'template', p.template_key, 'target', p.target_name, 'photo_url', p.photo_url, 'created_at', p.created_at,
                 'reactions', (select coalesce(jsonb_object_agg(emoji, n), '{}'::jsonb) from (select emoji, count(*) n from public.fantasy_reactions where post_id = p.id group by emoji) q),
                 'my_reactions', (select coalesce(jsonb_agg(emoji), '[]'::jsonb) from public.fantasy_reactions where post_id = p.id and access_id = _a.id)) w
               from public.fantasy_posts p
               where p.club_id = _a.club_id and p.season = _a.season and not p.hidden
                 and coalesce((_s.config->>'wall')::boolean, true)
               order by p.created_at desc limit 60) t),
    'notifications', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'kind', n.kind, 'title', n.title, 'body', n.body, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
                      from (select * from public.fantasy_notifications n
                            where n.club_id = _a.club_id and n.season = _a.season
                              and (n.target_name is null or public.portal_norm(n.target_name) = _me)
                            order by n.created_at desc limit 30) n)
  );
  return _res;
end $$;

-- Save (or change) my lineup for a round, until the deadline
create or replace function public.fantasy_save_lineup(_token text, _round uuid, _players jsonb, _captain text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _r public.fantasy_rounds;
  _size int;
  _bench int;
  _starters int;
  _benchers int;
  _lineup uuid;
  _p jsonb;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enlace no válido' using errcode = '28000'; end if;
  if _a.role <> 'player' then raise exception 'Solo los jugadores pueden hacer alineación' using errcode = '42501'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null then raise exception 'Team Fantasy no está activo' using errcode = '42501'; end if;
  select * into _r from public.fantasy_rounds where id = _round and club_id = _a.club_id and season = _a.season for update;
  if _r.id is null then raise exception 'Jornada no encontrada' using errcode = 'P0002'; end if;
  if _r.status <> 'lineups_open' or (_r.lineup_deadline is not null and now() >= _r.lineup_deadline) then
    raise exception 'El plazo para hacer la alineación está cerrado' using errcode = '42501';
  end if;
  if jsonb_typeof(_players) is distinct from 'array' then raise exception 'Alineación no válida' using errcode = '22023'; end if;

  _size := coalesce((_s.config->>'lineup_size')::int, 5);
  _bench := coalesce((_s.config->>'bench_size')::int, 2);
  select count(*) filter (where not coalesce((p->>'bench')::boolean, false)), count(*) filter (where coalesce((p->>'bench')::boolean, false))
    into _starters, _benchers from jsonb_array_elements(_players) p;
  if _starters <> _size then raise exception 'La alineación debe tener % jugadores', _size using errcode = '22023'; end if;
  if _benchers > _bench then raise exception 'Como máximo % suplentes', _bench using errcode = '22023'; end if;
  if (select count(distinct public.portal_norm(p->>'name')) from jsonb_array_elements(_players) p) <> jsonb_array_length(_players) then
    raise exception 'Un jugador no puede estar dos veces' using errcode = '22023';
  end if;
  -- Only team-mates called for this match
  if exists (select 1 from jsonb_array_elements(_players) p
             where not exists (select 1 from public.fantasy_round_callup(_round) c where public.portal_norm(c.name) = public.portal_norm(p->>'name'))) then
    raise exception 'Solo puedes elegir jugadores convocados' using errcode = '22023';
  end if;
  if _captain is null or not exists (select 1 from jsonb_array_elements(_players) p
      where not coalesce((p->>'bench')::boolean, false) and public.portal_norm(p->>'name') = public.portal_norm(_captain)) then
    raise exception 'Elige un capitán entre los titulares' using errcode = '22023';
  end if;

  insert into public.fantasy_lineups (round_id, access_id, captain, updated_at) values (_round, _a.id, _captain, now())
  on conflict (round_id, access_id) do update set captain = excluded.captain, updated_at = now()
  returning id into _lineup;
  delete from public.fantasy_lineup_players where lineup_id = _lineup;
  for _p in select * from jsonb_array_elements(_players) loop
    insert into public.fantasy_lineup_players (lineup_id, player_name, slot, is_bench)
    values (_lineup, _p->>'name', coalesce((_p->>'slot')::int, 0), coalesce((_p->>'bench')::boolean, false));
  end loop;
  return jsonb_build_object('ok', true, 'lineup_id', _lineup);
end $$;

-- Save (or change) my ratings and nominations for a round, while voting is open
create or replace function public.fantasy_save_votes(_token text, _round uuid, _ratings jsonb, _nominations jsonb) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _r public.fantasy_rounds;
  _me text;
  _criteria text[];
  _awards text[];
  _participants text[];
  _t record;
  _c record;
  _n record;
  _count int := 0;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enlace no válido' using errcode = '28000'; end if;
  if _a.role <> 'player' then raise exception 'Solo los jugadores pueden votar' using errcode = '42501'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null then raise exception 'Team Fantasy no está activo' using errcode = '42501'; end if;
  select * into _r from public.fantasy_rounds where id = _round and club_id = _a.club_id and season = _a.season for update;
  if _r.id is null then raise exception 'Jornada no encontrada' using errcode = 'P0002'; end if;
  if _r.status <> 'voting' or (_r.vote_opens_at is not null and now() < _r.vote_opens_at) or (_r.vote_closes_at is not null and now() >= _r.vote_closes_at) then
    raise exception 'La votación no está abierta' using errcode = '42501';
  end if;
  _me := public.portal_norm(_a.player_name);
  -- Only players called for the match (they saw it)
  if not (_me = any(_r.eligible_voters)) then raise exception 'Solo votan los convocados de este partido' using errcode = '42501'; end if;

  select array_agg(public.portal_norm(p->>'name')) into _participants
  from jsonb_array_elements(coalesce(_r.confirmed->'players', '[]'::jsonb)) p where coalesce((p->>'played')::boolean, false);
  select array(select jsonb_array_elements_text(coalesce(_s.config->'criteria', '["performance","effort","teamwork","attitude","collective"]'::jsonb))) into _criteria;
  select array(select jsonb_array_elements_text(coalesce(_s.config->'awards', '["mvp","heart","warrior","brain","wall","assist","impact","attitude","guardian","spirit"]'::jsonb))) into _awards;

  -- Replace my previous votes for this round (one vote per team-mate and round)
  delete from public.fantasy_votes where round_id = _round and voter_id = _a.id;
  delete from public.fantasy_nominations where round_id = _round and voter_id = _a.id;

  if coalesce((_s.config->>'ratings_enabled')::boolean, true) and _ratings is not null and jsonb_typeof(_ratings) = 'object' then
    for _t in select key, value from jsonb_each(_ratings) loop
      if public.portal_norm(_t.key) = _me then raise exception 'No puedes valorarte a ti mismo' using errcode = '22023'; end if;
      if not (public.portal_norm(_t.key) = any(coalesce(_participants, '{}'))) then
        raise exception 'Solo se puede valorar a jugadores que han participado' using errcode = '22023';
      end if;
      if jsonb_typeof(_t.value) <> 'object' then raise exception 'Valoración no válida' using errcode = '22023'; end if;
      for _c in select key, value from jsonb_each_text(_t.value) loop
        if not (_c.key = any(_criteria)) then raise exception 'Criterio no válido: %', _c.key using errcode = '22023'; end if;
        if _c.value !~ '^[1-5]$' then raise exception 'Las valoraciones van de 1 a 5' using errcode = '22023'; end if;
      end loop;
      -- Skipping a team-mate (empty object) is fine: not observed is never a low rating
      if (select count(*) from jsonb_object_keys(_t.value)) > 0 then
        insert into public.fantasy_votes (round_id, voter_id, target_name, ratings) values (_round, _a.id, _t.key, _t.value);
        _count := _count + 1;
      end if;
    end loop;
  end if;

  if _nominations is not null and jsonb_typeof(_nominations) = 'object' then
    for _n in select key, value #>> '{}' as target from jsonb_each(_nominations) loop
      if _n.target is null or _n.target = '' then continue; end if;
      if not (_n.key = any(_awards)) then raise exception 'Reconocimiento no válido: %', _n.key using errcode = '22023'; end if;
      if public.portal_norm(_n.target) = _me then raise exception 'No puedes proponerte a ti mismo' using errcode = '22023'; end if;
      if not (public.portal_norm(_n.target) = any(coalesce(_participants, '{}'))) then
        raise exception 'Solo se puede proponer a jugadores que han participado' using errcode = '22023';
      end if;
      insert into public.fantasy_nominations (round_id, voter_id, award, target_name) values (_round, _a.id, _n.key, _n.target);
    end loop;
    -- Spread recognition: the same team-mate at most twice per round
    if exists (select 1 from public.fantasy_nominations where round_id = _round and voter_id = _a.id
               group by public.portal_norm(target_name) having count(*) > 2) then
      raise exception 'Puedes proponer al mismo compañero como máximo en 2 reconocimientos' using errcode = '22023';
    end if;
  end if;
  return jsonb_build_object('ok', true, 'ratings', _count);
end $$;

-- Wall: predefined messages only, always signed
create or replace function public.fantasy_post(_token text, _kind text, _template text, _target text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _recent int;
  _id uuid;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enlace no válido' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El muro no está activo' using errcode = '42501'; end if;
  if _kind not in ('kudos', 'thanks', 'celebrate', 'cheer') then raise exception 'Tipo de mensaje no válido' using errcode = '22023'; end if;
  if _template !~ '^[a-z_]{2,32}$' then raise exception 'Mensaje no válido' using errcode = '22023'; end if;
  if _target is not null and public.portal_norm(_target) = public.portal_norm(_a.player_name) then
    raise exception 'Felicita a un compañero, no a ti mismo' using errcode = '22023';
  end if;
  if _target is not null and not exists (select 1 from public.players pl where pl.team_id = _a.team_id and public.portal_norm(pl.name) = public.portal_norm(_target)) then
    raise exception 'Ese jugador no está en la plantilla' using errcode = '22023';
  end if;
  -- Calm pace: at most 10 messages an hour per player
  select count(*) into _recent from public.fantasy_posts where author_access_id = _a.id and created_at > now() - interval '1 hour';
  if _recent >= 10 then raise exception 'Has enviado muchos mensajes seguidos; prueba más tarde' using errcode = '54000'; end if;
  insert into public.fantasy_posts (club_id, season, author_access_id, author_name, kind, template_key, target_name)
  values (_a.club_id, _a.season, _a.id, _a.player_name, _kind, _template, _target) returning id into _id;
  return jsonb_build_object('ok', true, 'id', _id);
end $$;

create or replace function public.fantasy_react(_token text, _post uuid, _emoji text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare _a public.portal_access; _s public.fantasy_settings;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enlace no válido' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El muro no está activo' using errcode = '42501'; end if;
  if _emoji not in ('👏', '💪', '❤️', '🔥', '⚽', '🙌') then raise exception 'Reacción no válida' using errcode = '22023'; end if;
  if not exists (select 1 from public.fantasy_posts p where p.id = _post and p.club_id = _a.club_id and p.season = _a.season and not p.hidden) then
    raise exception 'Mensaje no encontrado' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.fantasy_reactions where post_id = _post and access_id = _a.id and emoji = _emoji) then
    delete from public.fantasy_reactions where post_id = _post and access_id = _a.id and emoji = _emoji;
    return jsonb_build_object('ok', true, 'on', false);
  end if;
  insert into public.fantasy_reactions (post_id, access_id, emoji) values (_post, _a.id, _emoji);
  return jsonb_build_object('ok', true, 'on', true);
end $$;

-- Report a message: two reports hide it until the coach reviews it
create or replace function public.fantasy_report(_token text, _post uuid, _reason text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare _a public.portal_access; _s public.fantasy_settings; _club uuid;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enlace no válido' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El muro no está activo' using errcode = '42501'; end if;
  select club_id into _club from public.fantasy_posts where id = _post and season = _a.season;
  if _club is null or _club <> _a.club_id then raise exception 'Mensaje no encontrado' using errcode = 'P0002'; end if;
  insert into public.fantasy_reports (post_id, access_id, reason) values (_post, _a.id, left(coalesce(_reason, 'otro'), 40))
  on conflict (post_id, access_id) do nothing;
  if (select count(*) from public.fantasy_reports where post_id = _post and not resolved) >= 2 then
    update public.fantasy_posts set hidden = true where id = _post and season = _a.season;
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- ─── Coach side ─────────────────────────────────────────────────────────────

-- Aggregated votes of a round: robust (median and trimmed mean), only players with enough votes,
-- nomination counts, how many voted, and anomalies with pseudonyms. Each call is audited.
create or replace function public.fantasy_vote_summary(_round uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _r public.fantasy_rounds;
  _s public.fantasy_settings;
  _min int;
  _res jsonb;
begin
  select * into _r from public.fantasy_rounds where id = _round;
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  select * into _s from public.fantasy_settings where club_id = _r.club_id and season = _r.season;
  if _r.status not in ('scoring', 'finished') or (_r.vote_closes_at is not null and now() < _r.vote_closes_at) then
    raise exception 'Los resultados no están disponibles hasta cerrar la votación' using errcode = '42501';
  end if;
  _min := greatest(1, coalesce((_s.config->>'min_votes')::int, 3));

  with cells as (
    select public.portal_norm(v.target_name) tkey, min(v.target_name) over (partition by public.portal_norm(v.target_name)) target,
           v.voter_id, e.key crit, (e.value)::numeric val
    from public.fantasy_votes v, jsonb_each_text(v.ratings) e
    where v.round_id = _round
  ),
  per_target as (
    select tkey, count(distinct voter_id) n from cells group by tkey
  ),
  ranked as (
    select c.*, row_number() over (partition by tkey, crit order by val) rn, count(*) over (partition by tkey, crit) cnt from cells c
  ),
  agg as (
    select r.tkey, min(r.target) target, r.crit,
           percentile_cont(0.5) within group (order by r.val) med,
           -- Trimmed mean: drop the lowest and highest 10% (at least one each side from 5 votes)
           avg(r.val) filter (where r.cnt < 5 or (r.rn > greatest(1, floor(r.cnt * 0.1)) and r.rn <= r.cnt - greatest(1, floor(r.cnt * 0.1)))) tmean,
           count(*) n
    from ranked r group by r.tkey, r.crit
  ),
  -- Consensus per target (median of medians) to spot outliers
  consensus as (
    select tkey, avg(med) cons from agg group by tkey
  ),
  voter_dev as (
    select c.voter_id, c.tkey, avg(c.val) v_avg, max(co.cons) cons
    from cells c join consensus co on co.tkey = c.tkey group by c.voter_id, c.tkey
  ),
  pseudo as (
    select voter_id, 'Votante ' || upper(substr(md5(voter_id::text || _round::text), 1, 4)) alias from (select distinct voter_id from cells) d
  )
  select jsonb_build_object(
    'round_id', _round,
    'min_votes', _min,
    'eligible', coalesce(array_length(_r.eligible_voters, 1), 0),
    'voters', (select count(distinct voter_id) from (select voter_id from public.fantasy_votes where round_id = _round
                                                    union select voter_id from public.fantasy_nominations where round_id = _round) u),
    'ratings', (select coalesce(jsonb_agg(jsonb_build_object('name', t.target, 'votes', pt.n,
                   'median', (select jsonb_object_agg(a.crit, round(a.med::numeric, 2)) from agg a where a.tkey = t.tkey and a.n >= _min),
                   'mean', (select jsonb_object_agg(a.crit, round(a.tmean, 2)) from agg a where a.tkey = t.tkey and a.n >= _min))), '[]'::jsonb)
                from (select distinct tkey, min(target) target from agg group by tkey) t join per_target pt on pt.tkey = t.tkey
                where pt.n >= _min and exists (select 1 from agg a where a.tkey = t.tkey and a.n >= _min)),
    'below_min', (select count(*) from per_target where n < _min),
    'nominations', (select coalesce(jsonb_agg(jsonb_build_object('award', award, 'name', target, 'count', n)), '[]'::jsonb)
                    from (select award, min(target_name) target, count(*) n from public.fantasy_nominations where round_id = _round
                          group by award, public.portal_norm(target_name) having count(*) >= _min) q),
    -- Anomalies, never with names of voters
    'anomalies', (select coalesce(jsonb_agg(x), '[]'::jsonb) from (
        -- A voter far below the consensus for several team-mates
        select jsonb_build_object('kind', 'outlier_voter', 'who', p.alias, 'count', count(*)) x
        from voter_dev d join pseudo p on p.voter_id = d.voter_id join per_target pt on pt.tkey = d.tkey and pt.n >= _min
        where d.v_avg <= d.cons - 2 group by p.alias having count(*) >= 2
        union all
        -- Several voters very low on the same player while the rest rate him well
        select jsonb_build_object('kind', 'coordinated_low', 'target', min(c.target), 'count', count(distinct c.voter_id)) x
        from (select voter_id, tkey, min(target) target, avg(val) a from cells group by voter_id, tkey) c
        join consensus co on co.tkey = c.tkey join per_target pt on pt.tkey = c.tkey and pt.n >= _min
        where c.a <= 1.5 and co.cons >= 3 group by c.tkey having count(distinct c.voter_id) >= 3
        union all
        -- Always the top mark for the same team-mate across the last rounds, above what the rest see
        select jsonb_build_object('kind', 'favoritism', 'who', p.alias, 'target', min(d.tkey)) x
        from voter_dev d join pseudo p on p.voter_id = d.voter_id join per_target pt on pt.tkey = d.tkey and pt.n >= _min
        where d.v_avg >= 5 and d.cons <= 3
          and (select count(*) from public.fantasy_votes v2 join public.fantasy_rounds r2 on r2.id = v2.round_id
               where v2.voter_id = d.voter_id and public.portal_norm(v2.target_name) = d.tkey and r2.club_id = _r.club_id
                 and (select avg((e.value)::numeric) from jsonb_each_text(v2.ratings) e) >= 5) >= 3
        group by p.alias, d.tkey
      ) a),
    -- Team-level averages (for collective challenges)
    'team', (select jsonb_object_agg(crit, round(av, 2)) from (select crit, avg(val) av from cells group by crit having count(distinct voter_id) >= _min) q)
  ) into _res;

  insert into public.fantasy_audit_logs (club_id, actor, action, details)
  values (_r.club_id, auth.uid(), 'vote_summary', jsonb_build_object('round_id', _round));
  return _res;
end $$;

-- How many have voted (no results): safe to show while voting is open
create or replace function public.fantasy_vote_count(_round uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare _r public.fantasy_rounds;
begin
  select * into _r from public.fantasy_rounds where id = _round;
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return jsonb_build_object('eligible', coalesce(array_length(_r.eligible_voters, 1), 0),
    'voters', (select count(distinct voter_id) from (select voter_id from public.fantasy_votes where round_id = _round
                                                    union select voter_id from public.fantasy_nominations where round_id = _round) u),
    'lineups', (select count(*) from public.fantasy_lineups where round_id = _round));
end $$;

-- Publish a round's results computed by the app. Idempotent: replaces what was there.
create or replace function public.fantasy_publish_round(_round uuid, _payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _r public.fantasy_rounds;
  _x jsonb;
begin
  select * into _r from public.fantasy_rounds where id = _round for update;
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if _r.status not in ('scoring', 'finished') or (_r.vote_closes_at is not null and now() < _r.vote_closes_at) then
    raise exception 'Cierra la votación antes de publicar resultados' using errcode = '42501';
  end if;

  delete from public.fantasy_player_scores where round_id = _round;
  delete from public.fantasy_manager_scores where round_id = _round;
  delete from public.fantasy_awards where round_id = _round;

  for _x in select * from jsonb_array_elements(coalesce(_payload->'player_scores', '[]')) loop
    insert into public.fantasy_player_scores (round_id, club_id, season, player_name, points, breakdown)
    values (_round, _r.club_id, _r.season, _x->>'name', (_x->>'points')::numeric, coalesce(_x->'breakdown', '{}'));
  end loop;
  for _x in select * from jsonb_array_elements(coalesce(_payload->'manager_scores', '[]')) loop
    insert into public.fantasy_manager_scores (round_id, club_id, season, access_id, manager_name, points, breakdown)
    select _round, _r.club_id, _r.season, pa.id, pa.player_name, (_x->>'points')::numeric, coalesce(_x->'breakdown', '{}')
    from public.portal_access pa where pa.id = (_x->>'access_id')::uuid and pa.club_id = _r.club_id and pa.season = _r.season;
  end loop;
  for _x in select * from jsonb_array_elements(coalesce(_payload->'awards', '[]')) loop
    insert into public.fantasy_awards (round_id, club_id, season, award, player_name, reason)
    values (_round, _r.club_id, _r.season, _x->>'award', _x->>'name', _x->>'reason')
    on conflict (round_id, award, player_name) do nothing;
  end loop;
  for _x in select * from jsonb_array_elements(coalesce(_payload->'badges', '[]')) loop
    insert into public.fantasy_player_badges (club_id, season, player_name, badge_key, round_id)
    values (_r.club_id, _r.season, _x->>'name', _x->>'badge', _round)
    on conflict (club_id, season, player_name, badge_key) do nothing;
  end loop;
  for _x in select * from jsonb_array_elements(coalesce(_payload->'challenges', '[]')) loop
    insert into public.fantasy_challenge_progress (challenge_id, value, completed_at, updated_at)
    select c.id, (_x->>'value')::numeric, nullif(_x->>'completed_at', '')::timestamptz, now()
    from public.fantasy_challenges c where c.id = (_x->>'id')::uuid and c.club_id = _r.club_id and c.season = _r.season
    on conflict (challenge_id) do update set value = excluded.value,
      completed_at = coalesce(public.fantasy_challenge_progress.completed_at, excluded.completed_at), updated_at = now();
  end loop;
  -- Notifications of this round are replaced too
  delete from public.fantasy_notifications where round_id = _round and kind in ('results', 'award', 'badge', 'challenge');
  for _x in select * from jsonb_array_elements(coalesce(_payload->'notifications', '[]')) loop
    insert into public.fantasy_notifications (club_id, season, round_id, kind, title, body, target_name)
    values (_r.club_id, _r.season, _round, _x->>'kind', _x->>'title', _x->>'body', _x->>'target');
  end loop;

  update public.fantasy_rounds set status = 'finished', computed_at = now(), team_summary = _payload->'team_summary', updated_at = now()
  where id = _round;
  insert into public.fantasy_audit_logs (club_id, actor, action, details)
  values (_r.club_id, auth.uid(), 'publish_round', jsonb_build_object('round_id', _round));
  return jsonb_build_object('ok', true);
end $$;

-- Data retention: individual votes of finished rounds older than the configured days are deleted
-- (aggregated results stay). Returns how many were removed.
create or replace function public.fantasy_purge_votes(_club uuid, _season text) returns integer
language plpgsql volatile security definer set search_path = public as $$
declare _days int; _n int := 0; _m int := 0;
begin
  if not public.fantasy_owns(_club) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  select coalesce((config->>'retention_days')::int, 120) into _days from public.fantasy_settings where club_id = _club and season = _season;
  delete from public.fantasy_votes v using public.fantasy_rounds r
  where r.id = v.round_id and r.club_id = _club and r.season = _season and r.status = 'finished' and r.computed_at < now() - make_interval(days => coalesce(_days, 120));
  get diagnostics _n = row_count;
  delete from public.fantasy_nominations v using public.fantasy_rounds r
  where r.id = v.round_id and r.club_id = _club and r.season = _season and r.status = 'finished' and r.computed_at < now() - make_interval(days => coalesce(_days, 120));
  get diagnostics _m = row_count;
  insert into public.fantasy_audit_logs (club_id, actor, action, details) values (_club, auth.uid(), 'purge_votes', jsonb_build_object('votes', _n, 'nominations', _m));
  return _n + _m;
end $$;

-- ─── Grants ─────────────────────────────────────────────────────────────────

revoke all on function public.fantasy_access(text) from public, anon, authenticated;
revoke all on function public.fantasy_live_settings(public.portal_access) from public, anon, authenticated;
revoke all on function public.fantasy_round_callup(uuid) from public, anon, authenticated;
revoke all on function public.fantasy_portal_get(text) from public;
revoke all on function public.fantasy_save_lineup(text, uuid, jsonb, text) from public;
revoke all on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) from public;
revoke all on function public.fantasy_post(text, text, text, text) from public;
revoke all on function public.fantasy_react(text, uuid, text) from public;
revoke all on function public.fantasy_report(text, uuid, text) from public;
revoke all on function public.fantasy_vote_summary(uuid) from public, anon;
revoke all on function public.fantasy_vote_count(uuid) from public, anon;
revoke all on function public.fantasy_publish_round(uuid, jsonb) from public, anon;
revoke all on function public.fantasy_purge_votes(uuid, text) from public, anon;

grant execute on function public.fantasy_portal_get(text) to anon, authenticated;
grant execute on function public.fantasy_save_lineup(text, uuid, jsonb, text) to anon, authenticated;
grant execute on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) to anon, authenticated;
grant execute on function public.fantasy_post(text, text, text, text) to anon, authenticated;
grant execute on function public.fantasy_react(text, uuid, text) to anon, authenticated;
grant execute on function public.fantasy_report(text, uuid, text) to anon, authenticated;
grant execute on function public.fantasy_vote_summary(uuid) to authenticated;
grant execute on function public.fantasy_vote_count(uuid) to authenticated;
grant execute on function public.fantasy_publish_round(uuid, jsonb) to authenticated;
grant execute on function public.fantasy_purge_votes(uuid, text) to authenticated;
grant execute on function public.fantasy_owns(uuid) to authenticated;

-- Protected helper, private ballots and supporting indexes.
revoke execute on function public.fantasy_owns(uuid) from public, anon;
grant execute on function public.fantasy_owns(uuid) to authenticated, service_role;
revoke all on public.fantasy_votes, public.fantasy_nominations from anon, authenticated;
create index if not exists fantasy_settings_club_id_idx on public.fantasy_settings (club_id);
create index if not exists fantasy_settings_user_id_idx on public.fantasy_settings (user_id);
create index if not exists fantasy_rounds_club_id_idx on public.fantasy_rounds (club_id);
create index if not exists fantasy_rounds_match_id_idx on public.fantasy_rounds (match_id);
create index if not exists fantasy_rounds_user_id_idx on public.fantasy_rounds (user_id);
create index if not exists fantasy_lineups_access_id_idx on public.fantasy_lineups (access_id);
create index if not exists fantasy_lineups_round_id_idx on public.fantasy_lineups (round_id);
create index if not exists fantasy_lineup_players_lineup_id_idx on public.fantasy_lineup_players (lineup_id);
create index if not exists fantasy_votes_round_id_idx on public.fantasy_votes (round_id);
create index if not exists fantasy_votes_voter_id_idx on public.fantasy_votes (voter_id);
create index if not exists fantasy_nominations_round_id_idx on public.fantasy_nominations (round_id);
create index if not exists fantasy_nominations_voter_id_idx on public.fantasy_nominations (voter_id);
create index if not exists fantasy_player_scores_club_id_idx on public.fantasy_player_scores (club_id);
create index if not exists fantasy_player_scores_round_id_idx on public.fantasy_player_scores (round_id);
create index if not exists fantasy_manager_scores_access_id_idx on public.fantasy_manager_scores (access_id);
create index if not exists fantasy_manager_scores_club_id_idx on public.fantasy_manager_scores (club_id);
create index if not exists fantasy_manager_scores_round_id_idx on public.fantasy_manager_scores (round_id);
create index if not exists fantasy_awards_club_id_idx on public.fantasy_awards (club_id);
create index if not exists fantasy_awards_round_id_idx on public.fantasy_awards (round_id);
create index if not exists fantasy_badges_club_id_idx on public.fantasy_badges (club_id);
create index if not exists fantasy_player_badges_club_id_idx on public.fantasy_player_badges (club_id);
create index if not exists fantasy_player_badges_round_id_idx on public.fantasy_player_badges (round_id);
create index if not exists fantasy_challenges_club_id_idx on public.fantasy_challenges (club_id);
create index if not exists fantasy_challenges_user_id_idx on public.fantasy_challenges (user_id);
create index if not exists fantasy_challenge_progress_challenge_id_idx on public.fantasy_challenge_progress (challenge_id);
create index if not exists fantasy_notifications_club_id_idx on public.fantasy_notifications (club_id);
create index if not exists fantasy_notifications_round_id_idx on public.fantasy_notifications (round_id);
create index if not exists fantasy_posts_author_access_id_idx on public.fantasy_posts (author_access_id);
create index if not exists fantasy_posts_club_id_idx on public.fantasy_posts (club_id);
create index if not exists fantasy_reactions_access_id_idx on public.fantasy_reactions (access_id);
create index if not exists fantasy_reactions_post_id_idx on public.fantasy_reactions (post_id);
create index if not exists fantasy_reports_access_id_idx on public.fantasy_reports (access_id);
create index if not exists fantasy_reports_post_id_idx on public.fantasy_reports (post_id);
create index if not exists fantasy_audit_logs_club_id_idx on public.fantasy_audit_logs (club_id);
create unique index if not exists fantasy_votes_normalized_target_idx on public.fantasy_votes (round_id, voter_id, public.portal_norm(target_name));
-- Executed transactionally with the Fantasy migration; test records are rolled back.
do $$
declare
  owner_id uuid;
  club uuid := gen_random_uuid();
  other_club uuid := gen_random_uuid();
  match uuid := gen_random_uuid();
  other_match uuid := gen_random_uuid();
  round uuid := gen_random_uuid();
  other_round uuid := gen_random_uuid();
  access uuid := gen_random_uuid();
  token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  result jsonb;
  failed boolean;
begin
  if exists (select 1 from pg_policies where schemaname = 'public' and tablename in ('fantasy_votes', 'fantasy_nominations')) then
    raise exception 'Private votes must have no API policies';
  end if;
  if has_table_privilege('authenticated', 'public.fantasy_votes', 'SELECT') or has_table_privilege('anon', 'public.fantasy_votes', 'SELECT') then
    raise exception 'Private votes must not have direct read grants';
  end if;
  if has_function_privilege('anon', 'public.fantasy_round_callup(uuid)', 'EXECUTE') or has_function_privilege('authenticated', 'public.fantasy_access(text)', 'EXECUTE') then
    raise exception 'Private helpers must not be directly callable';
  end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname like 'fantasy_%' and c.relkind = 'r' and not c.relrowsecurity) then
    raise exception 'Every Fantasy table needs RLS';
  end if;
  select user_id into owner_id from public.clubs limit 1;
  if owner_id is null then raise exception 'Security tests need an existing owner'; end if;
  begin
    perform set_config('request.jwt.claim.sub', owner_id::text, true);
    insert into public.clubs (id, user_id, name, name_key) values (club, owner_id, 'Fantasy test', club::text), (other_club, owner_id, 'Fantasy isolation test', other_club::text);
    insert into public.matches (id, user_id, club_id, season) values (match, owner_id, club, '__fantasy_test__'), (other_match, owner_id, other_club, '__fantasy_test__');
    insert into public.portal_access (id, user_id, club_id, season, player_name, token) values (access, owner_id, club, '__fantasy_test__', 'Ana', token);
    insert into public.fantasy_settings (user_id, club_id, season, enabled, config) values (owner_id, club, '__fantasy_test__', true, '{"lineup_size":1,"bench_size":0,"min_votes":3}');
    insert into public.fantasy_rounds (id, user_id, club_id, season, match_id, status, lineup_deadline, vote_opens_at, vote_closes_at, eligible_voters, confirmed)
      values (round, owner_id, club, '__fantasy_test__', match, 'lineups_open', now()+interval '1 hour', now()-interval '1 hour', now()+interval '1 hour', array['ANA'], '{"players":[{"name":"Ana","played":true},{"name":"Bea","played":true}]}'),
             (other_round, owner_id, other_club, '__fantasy_test__', other_match, 'lineups_open', now()+interval '1 hour', null, null, '{}', null);
    with cu as (insert into public.callups (user_id, club_id, season, match_id) values (owner_id, club, '__fantasy_test__', match) returning id)
    insert into public.callup_players (callup_id, player_name, status) select id, 'Bea', 'called' from cu;
    -- A repeated save replaces the lineup, rather than duplicating it.
    perform public.fantasy_save_lineup(token, round, '[{"name":"Bea","slot":0}]', 'Bea');
    perform public.fantasy_save_lineup(token, round, '[{"name":"Bea","slot":0}]', 'Bea');
    if (select count(*) from public.fantasy_lineups where round_id = round and access_id = access) <> 1 then raise exception 'Repeated lineups duplicated'; end if;
    -- A link from another club cannot submit a lineup.
    failed := false;
    begin perform public.fantasy_save_lineup(token, other_round, '[{"name":"Bea"}]', 'Bea'); exception when no_data_found then failed := true; end;
    if not failed then raise exception 'Cross-club lineup allowed'; end if;
    update public.fantasy_rounds set lineup_deadline = now()-interval '1 minute' where id = round;
    failed := false;
    begin perform public.fantasy_save_lineup(token, round, '[{"name":"Bea"}]', 'Bea'); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Late lineup allowed'; end if;
    update public.fantasy_rounds set status = 'voting' where id = round;
    -- No self votes.
    failed := false;
    begin perform public.fantasy_save_votes(token, round, '{"Ana":{"effort":5}}', '{}'); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Self vote allowed'; end if;
    -- Only participants may be rated.
    failed := false;
    begin perform public.fantasy_save_votes(token, round, '{"Clara":{"effort":5}}', '{}'); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Nonparticipant rated'; end if;
    -- Repeated ratings replace prior values and never duplicate.
    perform public.fantasy_save_votes(token, round, '{"Bea":{"effort":4}}', '{"heart":"Bea"}');
    perform public.fantasy_save_votes(token, round, '{"Bea":{"effort":5}}', '{"heart":"Bea"}');
    if (select count(*) from public.fantasy_votes where round_id = round) <> 1 then raise exception 'Duplicate votes'; end if;
    if (select ratings->>'effort' from public.fantasy_votes where round_id = round) <> '5' then raise exception 'Vote update failed'; end if;
    -- Even the coach cannot see partial results.
    failed := false;
    begin perform public.fantasy_vote_summary(round); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Partial results exposed'; end if;
    failed := false;
    begin perform public.fantasy_publish_round(round, '{}'); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Premature publishing allowed'; end if;
    update public.fantasy_rounds set status = 'scoring', vote_closes_at = now()-interval '1 minute' where id = round;
    result := public.fantasy_vote_summary(round);
    if result->'ratings' <> '[]'::jsonb or result->'nominations' <> '[]'::jsonb or result->'team' <> 'null'::jsonb then raise exception 'Insufficient votes published: %', result; end if;
    -- Publishing twice does not add points twice.
    perform public.fantasy_publish_round(round, '{"player_scores":[{"name":"Bea","points":7}]}');
    perform public.fantasy_publish_round(round, '{"player_scores":[{"name":"Bea","points":7}]}');
    if (select sum(points) from public.fantasy_player_scores where round_id = round) <> 7 then raise exception 'Points duplicated'; end if;
    -- An unrelated signed-in account does not own either club.
    perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
    if public.fantasy_owns(club) then raise exception 'Other user owns the club'; end if;
    failed := false;
    begin perform public.fantasy_vote_summary(round); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Other user read the summary'; end if;
    raise exception using errcode = 'ZX001', message = 'Fantasy security tests passed; discard test data';
  exception when sqlstate 'ZX001' then
    raise notice 'Fantasy security tests passed; all test records rolled back';
  end;
end $$;
