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
