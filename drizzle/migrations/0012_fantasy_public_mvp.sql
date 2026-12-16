-- Sant Pau Fantasy: l'MVP de cada jornada el veu tothom (17/12/2026)
-- Només canvia una línia (els reconeixements): en mode constructiu cada jugador
-- continua veient només els seus, excepte l'MVP, que ara surt a tothom.
-- No crea taules ni esborra res.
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
      'can_vote', public.fantasy_voter_kind(_a, r, _s) is not null, 'voter_kind', public.fantasy_voter_kind(_a, r, _s))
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
    'my_lineups', (select coalesce(jsonb_agg(jsonb_build_object('round_id', l.round_id, 'captain', l.captain, 'updated_at', l.updated_at, 'pred_home', l.pred_home, 'pred_away', l.pred_away,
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
                 -- Constructive mode: each player only sees his own recognitions, except the MVP, which everyone sees
                 and (coalesce(_s.config->>'mode', 'constructive') = 'recognition' or aw.award = 'mvp' or public.portal_norm(aw.player_name) = _me)),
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


-- Security fixtures: all inserted test records are rolled back.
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
  board_access uuid := gen_random_uuid();
  squad_access uuid := gen_random_uuid();
  visit uuid := gen_random_uuid();
  phone1 text := repeat('a', 32);
  phone2 text := repeat('b', 32);
  phone3 text := repeat('c', 32);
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
  if has_function_privilege('anon', 'public.fantasy_round_voters(uuid)', 'EXECUTE') or not has_function_privilege('authenticated', 'public.fantasy_round_voters(uuid)', 'EXECUTE') then
    raise exception 'Voter list has incorrect API grants';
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
    -- Predictions persist the home/away orientation and replace scorers atomically.
    perform public.fantasy_save_prediction(token, round, 2, 1, '["Bea"]', 'Bea');
    perform public.fantasy_save_prediction(token, round, 3, 0, '["Bea"]', 'Bea');
    if not exists (select 1 from public.fantasy_lineups where round_id = round and access_id = access and pred_home = 3 and pred_away = 0 and captain = 'Bea') then raise exception 'Prediction not saved'; end if;
    if (select count(*) from public.fantasy_lineup_players lp join public.fantasy_lineups l on l.id = lp.lineup_id where l.round_id = round) <> 1 then raise exception 'Prediction scorers duplicated'; end if;
    failed := false;
    begin perform public.fantasy_save_prediction(token, round, -1, 0, '[]', null); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Negative prediction accepted'; end if;
    failed := false;
    begin perform public.fantasy_save_prediction(token, other_round, 1, 0, '[]', null); exception when no_data_found then failed := true; end;
    if not failed then raise exception 'Cross-club prediction accepted'; end if;
    failed := false;
    begin perform public.fantasy_save_prediction(token, round, 1, 0, '["Clara"]', null); exception when invalid_parameter_value then failed := true; end;
    if not failed then raise exception 'Non-called scorer accepted'; end if;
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
    failed := false;
    begin perform public.fantasy_save_prediction(token, round, 1, 0, '[]', null); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Late prediction allowed'; end if;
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
    -- Expanded voters are controlled by settings; only called players count as participation.
    update public.fantasy_rounds set status = 'voting', vote_closes_at = now()+interval '1 hour' where id = round;
    -- Awards remain hidden until their round is published.
    insert into public.fantasy_awards (round_id, club_id, season, award, player_name, reason) values
      (round, club, '__fantasy_test__', 'mvp', 'Bea', 'MVP de la jornada'),
      (round, club, '__fantasy_test__', 'heart', 'Bea', 'Reconeixement privat');
    result := public.fantasy_portal_get(token);
    if result->'awards' <> '[]'::jsonb then raise exception 'Unpublished MVP exposed'; end if;
    insert into public.portal_access (id,user_id,club_id,season,player_name,token,role) values
      (board_access,owner_id,club,'__fantasy_test__','Junta',repeat('d',64),'board'),
      (squad_access,owner_id,club,'__fantasy_test__','Clara',repeat('e',64),'player');
    perform public.fantasy_save_votes(repeat('d',64), round, '{"Bea":{"overall":4}}', '{}');
    perform public.fantasy_save_votes(repeat('e',64), round, '{"Bea":{"overall":3}}', '{}');
    result := public.fantasy_vote_count(round);
    if (result->>'voters')::int <> 1 or (result->>'others')::int <> 2 then raise exception 'Participation counts expanded voters'; end if;
    if cardinality(public.fantasy_round_voters(round)) <> 2 or not public.fantasy_round_voters(round) @> array['Ana','Clara']::text[] then
      raise exception 'Voter list includes the wrong people';
    end if;
    update public.fantasy_settings set config = config || '{"vote_squad":false,"vote_board":false}' where club_id = club;
    failed := false;
    begin perform public.fantasy_save_votes(repeat('d',64), round, '{"Bea":{"overall":5}}', '{}'); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Disabled board voting accepted'; end if;
    failed := false;
    begin perform public.fantasy_save_votes(repeat('e',64), round, '{"Bea":{"overall":5}}', '{}'); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Disabled squad voting accepted'; end if;
    -- A sparse criterion is never revealed merely because another criterion has enough votes.
    update public.fantasy_votes set ratings = ratings || '{"effort":1}' where voter_id = access and round_id = round;
    update public.fantasy_rounds set status = 'finished', vote_closes_at = now()-interval '1 minute' where id = round;
    result := public.fantasy_vote_summary(round);
    if (result->'ratings'->0->'median') ? 'effort' then raise exception 'Sparse criterion exposed'; end if;
    if not ((result->'ratings'->0->'median') ? 'overall') then raise exception 'Valid aggregate missing'; end if;
    -- Once published, everyone sees the MVP but not another player's private recognition.
    result := public.fantasy_portal_get(token);
    if not exists (select 1 from jsonb_array_elements(result->'awards') a where a->>'award' = 'mvp' and a->>'name' = 'Bea') then
      raise exception 'Published MVP not shared';
    end if;
    if exists (select 1 from jsonb_array_elements(result->'awards') a where a->>'award' = 'heart') then
      raise exception 'Private recognition exposed';
    end if;
    -- Coach preview never takes a phone or counts a visit.
    perform public.portal_open(token);
    if exists (select 1 from public.portal_devices where access_id = access) then raise exception 'Coach claimed phone'; end if;
    perform public.portal_ping(token, visit, '{"home":30}', '{"home":1}');
    if exists (select 1 from public.portal_visits where id = visit) then raise exception 'Coach visit counted'; end if;
    -- Anonymous clients require the claimed phone key, not just the link code.
    perform set_config('request.jwt.claim.sub', '', true);
    if public.fantasy_portal_get(token) is not null then raise exception 'Plain token opened Fantasy'; end if;
    result := public.portal_open(token || '.' || phone1);
    if result is null or result ? 'error' then raise exception 'First phone denied'; end if;
    perform public.portal_open(token || '.' || phone2);
    if (select count(*) from public.portal_devices where access_id = access) <> 2 then raise exception 'Second phone grace failed'; end if;
    result := public.portal_open(token || '.' || phone3);
    if result->>'error' is distinct from 'other_device' then raise exception 'Third phone accepted'; end if;
    if public.fantasy_portal_get(token || '.' || phone3) is not null then raise exception 'Unclaimed phone opened Fantasy'; end if;
    perform public.portal_ping(token || '.' || phone1, visit, '{"home":30,"agenda":20,"secret":99}', '{"home":1}');
    perform public.portal_ping(token || '.' || phone1, visit, '{"home":10}', '{"home":1}');
    if not exists (select 1 from public.portal_visits where id = visit and seconds = 60 and tab_seconds->>'home' = '40' and tab_opens->>'home' = '2' and not (tab_seconds ? 'secret')) then raise exception 'Visit accumulation failed'; end if;
    perform public.portal_ping(token || '.' || phone3, visit, '{"home":30}', '{}');
    if (select seconds from public.portal_visits where id = visit) <> 60 then raise exception 'Unclaimed phone counted'; end if;
    delete from public.portal_devices where access_id = access and device_hash = public.portal_device_hash(phone2);
    update public.portal_devices set created_at = now()-interval '31 minutes' where access_id = access;
    result := public.portal_open(token || '.' || phone2);
    if result->>'error' is distinct from 'other_device' then raise exception 'Expired second phone grace ignored'; end if;
    if has_function_privilege('anon','public.portal_get(text)','EXECUTE') or has_table_privilege('anon','public.portal_visits','SELECT') then raise exception 'Private portal internals exposed'; end if;
    -- An unrelated signed-in account does not own either club.
    perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
    if public.fantasy_owns(club) then raise exception 'Other user owns the club'; end if;
    failed := false;
    begin perform public.fantasy_vote_summary(round); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Other user read the summary'; end if;
    failed := false;
    begin perform public.fantasy_round_voters(round); exception when insufficient_privilege then failed := true; end;
    if not failed then raise exception 'Other user read the voter list'; end if;
    raise exception using errcode = 'ZX001', message = 'Fantasy security tests passed; discard test data';
  exception when sqlstate 'ZX001' then
    raise notice 'Fantasy security tests passed; all test records rolled back';
  end;
end $$;
