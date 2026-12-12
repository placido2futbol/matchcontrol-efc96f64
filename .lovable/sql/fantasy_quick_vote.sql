-- Pendiente para Lovable (12/12/2026). Se puede ejecutar varias veces sin riesgo: no borra datos.
-- 1) Team Fantasy: el voto rápido (una sola valoración) pasa a ser el modo por defecto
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
  select array(select jsonb_array_elements_text(coalesce(_s.config->'criteria', '["overall"]'::jsonb))) into _criteria;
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
revoke all on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) from public;
grant execute on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) to anon, authenticated;

-- 2) Partidos amistosos en el portal de jugadores (por si no se aplicó esta parte)
-- Friendly matches: the coach marks a match (from its call-up) as a friendly so it never counts
-- as a league fixture: it is not paired with an FCF round, nor counted in the league summary.
-- Nothing else changes: its lineup, goals and minutes are still recorded.

alter table public.matches add column if not exists is_friendly boolean not null default false;

-- Player portal: same function, now telling which matches are friendlies and which usual
-- trainings the coach removed from the calendar (so they do not show up as usual ones)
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
      'total_seconds', m.total_seconds, 'halftime_result', m.halftime_result,
      'is_friendly', m.is_friendly)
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
               where club_id = $1 and season = $2
                 and (status in (''confirmed'', ''done'', ''cancelled'') or (status = ''rejected'' and source = ''removed''))) e'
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
    -- Voting cannot start before its configured opening time.
    update public.fantasy_rounds set vote_opens_at = now()+interval '1 hour' where id = round;
    failed := false;
    begin perform public.fantasy_save_votes(token, round, '{"Bea":{"overall":5}}', '{}'); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Early vote allowed'; end if;
    update public.fantasy_rounds set vote_opens_at = now()-interval '1 hour' where id = round;
    -- No self votes.
    failed := false;
    begin perform public.fantasy_save_votes(token, round, '{"Ana":{"effort":5}}', '{}'); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Self vote allowed'; end if;
    -- Only participants may be rated.
    failed := false;
    begin perform public.fantasy_save_votes(token, round, '{"Clara":{"effort":5}}', '{}'); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Nonparticipant rated'; end if;
    -- Quick ratings default to one overall score; repeated saves replace it without duplicating.
    perform public.fantasy_save_votes(token, round, '{"Bea":{"overall":4}}', '{"heart":"Bea"}');
    perform public.fantasy_save_votes(token, round, '{"Bea":{"overall":5}}', '{"heart":"Bea"}');
    if (select count(*) from public.fantasy_votes where round_id = round) <> 1 then raise exception 'Duplicate votes'; end if;
    if (select ratings->>'overall' from public.fantasy_votes where round_id = round) <> '5' then raise exception 'Quick vote update failed'; end if;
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
