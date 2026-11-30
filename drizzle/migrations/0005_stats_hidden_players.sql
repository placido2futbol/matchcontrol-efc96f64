-- Statistics: players the coach removes from the statistics because they no longer play.
-- Nothing is deleted: their matches, goals and minutes stay in the database, they are only
-- hidden from the Estadísticas page and from the club board's portal. They can be shown again.

create table if not exists public.stats_hidden_players (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  season text not null,
  player_name text not null,
  created_at timestamptz not null default now(),
  unique (club_id, season, player_name)
);

grant select, insert, update, delete on public.stats_hidden_players to authenticated;
grant all on public.stats_hidden_players to service_role;

alter table public.stats_hidden_players enable row level security;
drop policy if exists "stats_hidden_players_owner" on public.stats_hidden_players;
create policy "stats_hidden_players_owner" on public.stats_hidden_players for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.portal_get(_token text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  _a public.portal_access;
  _club public.clubs;
  _team_name text;
  _set jsonb;
  _key text;
  _me text;
  _matches jsonb;
  _stats jsonb := '[]'::jsonb;
  _events jsonb := '[]'::jsonb;
  _callups jsonb;
  _plan_settings jsonb;
  _plan_events jsonb := '[]'::jsonb;
  _boards jsonb;
  _sessions jsonb;
  _show_lineup boolean;
  _show_list boolean;
  _show_stats boolean;
  _board boolean;
begin
  if _token is null or length(_token) < 32 then return null; end if;
  select * into _a from public.portal_access where token = _token and active;
  if not found then return null; end if;
  update public.portal_access set last_seen_at = now() where id = _a.id;
  _board := _a.role = 'board';

  select * into _club from public.clubs where id = _a.club_id;
  select name into _team_name from public.teams where id = _a.team_id;
  _key := upper(_club.name_key);
  _me := public.portal_norm(_a.player_name);

  select jsonb_build_object(
    'show_lineup', coalesce(s.show_lineup, false),
    'show_callup_list', coalesce(s.show_callup_list, true),
    'show_stats', coalesce(s.show_stats, true),
    'notice', s.notice, 'notice_at', s.notice_at)
  into _set
  from (select 1) x left join public.portal_settings s on s.club_id = _a.club_id and s.season = _a.season;
  _show_lineup := (_set->>'show_lineup')::boolean;
  -- The club board always sees who is called
  _show_list := (_set->>'show_callup_list')::boolean or _board;
  _show_stats := (_set->>'show_stats')::boolean;

  -- Matches of the season (results, friendlies). No notes or internal data.
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', m.id, 'match_date', m.match_date, 'match_time', m.match_time,
      'home_team_id', m.home_team_id, 'away_team_id', m.away_team_id,
      'home_team_name', m.home_team_name, 'away_team_name', m.away_team_name,
      'home_score', m.home_score, 'away_score', m.away_score, 'status', m.status,
      'total_seconds', m.total_seconds, 'halftime_result', m.halftime_result)
    order by m.match_date), '[]'::jsonb)
  into _matches
  from public.matches m
  where m.user_id = _a.user_id and m.club_id = _a.club_id and m.season = _a.season;

  -- Club board: the whole squad's numbers (same counting as the coach's Estadísticas page)
  if _board then
    select coalesce(jsonb_agg(jsonb_build_object(
        'match_id', mp.match_id, 'player_name', mp.player_name, 'is_starter', mp.is_starter, 'goals', mp.goals,
        'yellow_cards', mp.yellow_cards, 'red_card', mp.red_card, 'team_side', mp.team_side)), '[]'::jsonb)
    into _stats
    from public.match_players mp join public.matches m on m.id = mp.match_id
    where m.user_id = _a.user_id and m.club_id = _a.club_id and m.season = _a.season
      and mp.team_side = case when upper(m.home_team_name) like '%' || _key || '%' then 'home' else 'away' end
      -- Players the coach removed from the statistics (no longer in the team)
      and not exists (
        select 1 from public.stats_hidden_players h
        where h.club_id = _a.club_id and h.season = _a.season
          and public.portal_norm(h.player_name) = public.portal_norm(mp.player_name));

    select coalesce(jsonb_agg(jsonb_build_object(
        'match_id', e.match_id, 'event_type', e.event_type, 'details', e.details,
        'minute', e.minute, 'team_side', e.team_side, 'player_name', e.player_name)
      order by e.minute), '[]'::jsonb)
    into _events
    from public.match_events e join public.matches m on m.id = e.match_id
    where e.event_type in ('substitution', 'sub_in', 'sub_out', 'goal')
      and m.user_id = _a.user_id and m.club_id = _a.club_id and m.season = _a.season
      and e.team_side = case when upper(m.home_team_name) like '%' || _key || '%' then 'home' else 'away' end;

  -- The player's own stats, plus the substitutions and goals of his side needed to count minutes
  elsif _show_stats then
    with mine as (
      select mp.*, m.home_team_name, m.away_team_name, m.total_seconds, m.match_date,
        case when upper(m.home_team_name) like '%' || _key || '%' then 'home' else 'away' end as our_side
      from public.match_players mp
      join public.matches m on m.id = mp.match_id
      where m.user_id = _a.user_id and m.club_id = _a.club_id and m.season = _a.season
        and public.portal_norm(mp.player_name) = _me
    )
    select coalesce(jsonb_agg(jsonb_build_object(
        'match_id', match_id, 'player_name', player_name, 'is_starter', is_starter, 'goals', goals,
        'yellow_cards', yellow_cards, 'red_card', red_card, 'team_side', team_side)), '[]'::jsonb)
    into _stats
    from mine where team_side = our_side;

    select coalesce(jsonb_agg(jsonb_build_object(
        'match_id', e.match_id, 'event_type', e.event_type, 'details', e.details,
        'minute', e.minute, 'team_side', e.team_side, 'player_name', e.player_name)
      order by e.minute), '[]'::jsonb)
    into _events
    from public.match_events e
    where e.event_type in ('substitution', 'sub_in', 'sub_out', 'goal')
      and exists (
        select 1 from public.match_players mp join public.matches m on m.id = mp.match_id
        where mp.match_id = e.match_id and m.user_id = _a.user_id and m.club_id = _a.club_id
          and m.season = _a.season and public.portal_norm(mp.player_name) = _me
          and mp.team_side = e.team_side
          and e.team_side = case when upper(m.home_team_name) like '%' || _key || '%' then 'home' else 'away' end);
  end if;

  -- Upcoming call-ups (and the last one, for a day)
  select coalesce(jsonb_agg(c order by c->>'match_date'), '[]'::jsonb) into _callups
  from (
    select jsonb_build_object(
      'id', cu.id, 'opponent', cu.opponent, 'match_date', cu.match_date, 'match_time', cu.match_time,
      'callup_time', cu.callup_time, 'callup_location', cu.callup_location,
      'my_status', case when _board then null else (select case when cp.status = 'not_called' or _show_lineup then cp.status else 'called' end
                    from public.callup_players cp
                    where cp.callup_id = cu.id and public.portal_norm(cp.player_name) = _me limit 1) end,
      'players', case when _show_list then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'name', cp.player_name, 'dorsal', cp.dorsal,
            'status', case when _show_lineup then cp.status else 'called' end)
          order by cp.position_order), '[]'::jsonb)
        from public.callup_players cp where cp.callup_id = cu.id and cp.status <> 'not_called')
        else '[]'::jsonb end
    ) as c
    from public.callups cu
    where cu.user_id = _a.user_id and cu.club_id = _a.club_id and cu.season = _a.season
      and (cu.team_id is null or _a.team_id is null or cu.team_id = _a.team_id)
      -- Undated call-ups are old drafts: never show them as the next one
      and cu.match_date >= current_date - 1
    order by cu.match_date
    limit 4
  ) x;

  -- Planning (only once the Planificación module is installed): confirmed items only
  if to_regclass('public.plan_settings') is not null then
    execute 'select to_jsonb(s) from (select training_days, training_time, training_duration, category
             from public.plan_settings where club_id = $1 and season = $2) s'
      into _plan_settings using _a.club_id, _a.season;
    execute 'select coalesce(jsonb_agg(to_jsonb(e)), ''[]''::jsonb) from (
               select id, kind, status, source, date, end_date, start_time, duration_min, title,
                      opponent, venue, available_dates, plan_key
               from public.plan_events
               where club_id = $1 and season = $2 and status in (''confirmed'', ''done'', ''cancelled'')) e'
      into _plan_events using _a.club_id, _a.season;
  end if;

  -- Material shared by the coach
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'title', coalesce(ps.title, b.name), 'shared_at', ps.created_at)
    order by ps.created_at desc), '[]'::jsonb)
  into _boards
  from public.portal_shares ps join public.tactical_boards b on b.id = ps.ref_id
  where ps.club_id = _a.club_id and ps.season = _a.season and ps.kind = 'board' and ps.user_id = _a.user_id;

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', s.id, 'title', coalesce(ps.title, s.name), 'date', s.date, 'objective', s.objective,
      'planned_duration', s.planned_duration,
      'exercises', (
        select coalesce(jsonb_agg(jsonb_build_object(
            'name', ex.name, 'explanation', ex.explanation, 'instructions', ex.instructions,
            'objective', ex.objective, 'material', ex.material, 'dimensions', ex.dimensions,
            'players', ex.players, 'design_data', ex.design_data,
            'duration', se.duration, 'series', se.series, 'repetitions', coalesce(se.repetitions, ex.repetitions),
            'rest_time', coalesce(se.rest_time, ex.rest_time))
          order by se.position), '[]'::jsonb)
        from public.ent_session_exercises se join public.ent_exercises ex on ex.id = se.exercise_id
        where se.session_id = s.id))
    order by s.date desc nulls last), '[]'::jsonb)
  into _sessions
  from public.portal_shares ps join public.ent_sessions s on s.id = ps.ref_id
  where ps.club_id = _a.club_id and ps.season = _a.season and ps.kind = 'session' and ps.user_id = _a.user_id;

  return jsonb_build_object(
    'player', jsonb_build_object('name', _a.player_name, 'dorsal', _a.dorsal, 'team', _team_name, 'role', _a.role),
    'club', jsonb_build_object('name', _club.name, 'short_name', _club.short_name, 'name_key', _club.name_key, 'crest_url', _club.crest_url),
    'season', _a.season,
    'settings', _set,
    'matches', _matches,
    'stats', _stats,
    'events', _events,
    'callups', _callups,
    'plan_settings', _plan_settings,
    'plan_events', _plan_events,
    'boards', _boards,
    'sessions', _sessions
  );
end;
$$;

revoke all on function public.portal_get(text) from public;
grant execute on function public.portal_get(text) to anon, authenticated;