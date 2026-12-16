create or replace function public.fantasy_round_voters(_round uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare _r public.fantasy_rounds; _res text[];
begin
  select * into _r from public.fantasy_rounds where id = _round;
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sense permís' using errcode = '42501'; end if;
  select coalesce(array_agg(distinct pa.player_name), '{}') into _res
  from public.portal_access pa
  where pa.club_id = _r.club_id and pa.role = 'player'
    and (exists (select 1 from public.fantasy_votes v where v.round_id = _round and v.voter_id = pa.id)
      or exists (select 1 from public.fantasy_nominations n where n.round_id = _round and n.voter_id = pa.id));
  return _res;
end $$;
revoke all on function public.fantasy_round_voters(uuid) from public, anon;
grant execute on function public.fantasy_round_voters(uuid) to authenticated;

-- Security fixtures: all inserted records are rolled back.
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
