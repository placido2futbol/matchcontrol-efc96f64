-- Sant Pau Fantasy · pronòstic en lloc d'alineació i missatges en català (14/12/2026).
-- Inclou també el canvi del 12/12 (voten els no convocats, la junta i el cos tècnic).
-- Afegeix dues columnes (pred_home, pred_away) i canvia funcions: no esborra dades. Es pot executar diverses vegades.

-- The forecast: score as shown (home – away). Scorers go in fantasy_lineup_players, the MVP pick in captain.
alter table public.fantasy_lineups add column if not exists pred_home smallint;
alter table public.fantasy_lineups add column if not exists pred_away smallint;

-- Who may vote in a round: 'called' (called-up player), 'squad' (team player not called, if allowed),
-- 'board' (club board or coaching staff, if allowed) or null. Only called players count for participation.
create or replace function public.fantasy_voter_kind(_a public.portal_access, _r public.fantasy_rounds, _s public.fantasy_settings) returns text
language sql stable security definer set search_path = public as $$
  select case
    when _a.id is null or _r.id is null or _s.id is null or _a.club_id <> _r.club_id or _a.season <> _r.season or _s.club_id <> _r.club_id or _s.season <> _r.season then null
    when _a.role = 'player' and public.portal_norm(_a.player_name) = any(_r.eligible_voters) then 'called'
    when _a.role = 'player' and coalesce((_s.config->>'vote_squad')::boolean, true) then 'squad'
    when _a.role = 'board' and coalesce((_s.config->>'vote_board')::boolean, true) then 'board'
    else null end
$$;

-- Votes of a round cast by called-up players (the ones that count for participation)
create or replace function public.fantasy_called_voters(_r public.fantasy_rounds) returns bigint
language sql stable security definer set search_path = public as $$
  select count(distinct u.voter_id) from (
    select voter_id from public.fantasy_votes where round_id = _r.id
    union select voter_id from public.fantasy_nominations where round_id = _r.id) u
  join public.portal_access a on a.id = u.voter_id
  where a.club_id = _r.club_id and a.season = _r.season and a.role = 'player' and public.portal_norm(a.player_name) = any(_r.eligible_voters)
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
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null then raise exception 'Team Fantasy no està actiu' using errcode = '42501'; end if;
  select * into _r from public.fantasy_rounds where id = _round and club_id = _a.club_id and season = _a.season for update;
  if _r.id is null then raise exception 'Jornada no trobada' using errcode = 'P0002'; end if;
  if _r.status <> 'voting' or (_r.vote_opens_at is not null and now() < _r.vote_opens_at) or (_r.vote_closes_at is not null and now() >= _r.vote_closes_at) then
    raise exception 'La votació no està oberta' using errcode = '42501';
  end if;
  _me := public.portal_norm(_a.player_name);
  -- Called players; and, if the coach allows it, the rest of the squad and the board / coaching staff
  if public.fantasy_voter_kind(_a, _r, _s) is null then raise exception 'En aquesta jornada només voten els convocats' using errcode = '42501'; end if;

  select array_agg(public.portal_norm(p->>'name')) into _participants
  from jsonb_array_elements(coalesce(_r.confirmed->'players', '[]'::jsonb)) p where coalesce((p->>'played')::boolean, false);
  select array(select jsonb_array_elements_text(coalesce(_s.config->'criteria', '["overall"]'::jsonb))) into _criteria;
  select array(select jsonb_array_elements_text(coalesce(_s.config->'awards', '["mvp","heart","warrior","brain","wall","impact","attitude","guardian","spirit"]'::jsonb))) into _awards;

  -- Replace my previous votes for this round (one vote per team-mate and round)
  delete from public.fantasy_votes where round_id = _round and voter_id = _a.id;
  delete from public.fantasy_nominations where round_id = _round and voter_id = _a.id;

  if coalesce((_s.config->>'ratings_enabled')::boolean, true) and _ratings is not null and jsonb_typeof(_ratings) = 'object' then
    for _t in select key, value from jsonb_each(_ratings) loop
      if public.portal_norm(_t.key) = _me then raise exception 'No et pots valorar a tu mateix' using errcode = '22023'; end if;
      if not (public.portal_norm(_t.key) = any(coalesce(_participants, '{}'))) then
        raise exception 'Només es poden valorar jugadors que hi han participat' using errcode = '22023';
      end if;
      if jsonb_typeof(_t.value) <> 'object' then raise exception 'Valoració no vàlida' using errcode = '22023'; end if;
      for _c in select key, value from jsonb_each_text(_t.value) loop
        if not (_c.key = any(_criteria)) then raise exception 'Criteri no vàlid: %', _c.key using errcode = '22023'; end if;
        if _c.value !~ '^[1-5]$' then raise exception 'Les valoracions van d''1 a 5' using errcode = '22023'; end if;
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
      if not (_n.key = any(_awards)) then raise exception 'Reconeixement no vàlid: %', _n.key using errcode = '22023'; end if;
      if public.portal_norm(_n.target) = _me then raise exception 'No et pots proposar a tu mateix' using errcode = '22023'; end if;
      if not (public.portal_norm(_n.target) = any(coalesce(_participants, '{}'))) then
        raise exception 'Només es poden proposar jugadors que hi han participat' using errcode = '22023';
      end if;
      insert into public.fantasy_nominations (round_id, voter_id, award, target_name) values (_round, _a.id, _n.key, _n.target);
    end loop;
    -- Spread recognition: the same team-mate at most twice per round
    if exists (select 1 from public.fantasy_nominations where round_id = _round and voter_id = _a.id
               group by public.portal_norm(target_name) having count(*) > 2) then
      raise exception 'Pots proposar el mateix company com a màxim en 2 reconeixements' using errcode = '22023';
    end if;
  end if;
  return jsonb_build_object('ok', true, 'ratings', _count);
end $$;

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
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sense permís' using errcode = '42501'; end if;
  select * into _s from public.fantasy_settings where club_id = _r.club_id and season = _r.season;
  if _r.status not in ('scoring', 'finished') or (_r.vote_closes_at is not null and now() < _r.vote_closes_at) then
    raise exception 'Els resultats no estan disponibles fins que es tanqui la votació' using errcode = '42501';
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
    select voter_id, 'Votant ' || upper(substr(md5(voter_id::text || _round::text), 1, 4)) alias from (select distinct voter_id from cells) d
  )
  select jsonb_build_object(
    'round_id', _round,
    'min_votes', _min,
    'eligible', coalesce(array_length(_r.eligible_voters, 1), 0),
    'voters', public.fantasy_called_voters(_r), 'others', (select count(distinct voter_id) from (select voter_id from public.fantasy_votes where round_id = _round union select voter_id from public.fantasy_nominations where round_id = _round) u) - public.fantasy_called_voters(_r),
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
  if _r.id is null or not public.fantasy_owns(_r.club_id) then raise exception 'Sense permís' using errcode = '42501'; end if;
  return jsonb_build_object('eligible', coalesce(array_length(_r.eligible_voters, 1), 0),
    'voters', public.fantasy_called_voters(_r),
    'others', (select count(distinct voter_id) from (select voter_id from public.fantasy_votes where round_id = _round
                                                    union select voter_id from public.fantasy_nominations where round_id = _round) u)
              - public.fantasy_called_voters(_r),
    'lineups', (select count(*) from public.fantasy_lineups where round_id = _round));
end $$;

revoke all on function public.fantasy_voter_kind(public.portal_access, public.fantasy_rounds, public.fantasy_settings) from public, anon, authenticated;
revoke all on function public.fantasy_called_voters(public.fantasy_rounds) from public, anon, authenticated;
revoke all on function public.fantasy_portal_get(text) from public;
revoke all on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) from public;
revoke all on function public.fantasy_vote_summary(uuid) from public, anon;
revoke all on function public.fantasy_vote_count(uuid) from public, anon;
grant execute on function public.fantasy_portal_get(text) to anon, authenticated;
grant execute on function public.fantasy_save_votes(text, uuid, jsonb, jsonb) to anon, authenticated;
grant execute on function public.fantasy_vote_summary(uuid) to authenticated;
grant execute on function public.fantasy_vote_count(uuid) to authenticated;

-- Alineació, mur, reaccions i denúncies (només canvien els missatges)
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
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  if _a.role <> 'player' then raise exception 'Només els jugadors poden fer alineació' using errcode = '42501'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null then raise exception 'Team Fantasy no està actiu' using errcode = '42501'; end if;
  select * into _r from public.fantasy_rounds where id = _round and club_id = _a.club_id and season = _a.season for update;
  if _r.id is null then raise exception 'Jornada no trobada' using errcode = 'P0002'; end if;
  if _r.status <> 'lineups_open' or (_r.lineup_deadline is not null and now() >= _r.lineup_deadline) then
    raise exception 'El termini per fer l''alineació està tancat' using errcode = '42501';
  end if;
  if jsonb_typeof(_players) is distinct from 'array' then raise exception 'Alineació no vàlida' using errcode = '22023'; end if;

  _size := coalesce((_s.config->>'lineup_size')::int, 5);
  _bench := coalesce((_s.config->>'bench_size')::int, 2);
  select count(*) filter (where not coalesce((p->>'bench')::boolean, false)), count(*) filter (where coalesce((p->>'bench')::boolean, false))
    into _starters, _benchers from jsonb_array_elements(_players) p;
  if _starters <> _size then raise exception 'L''alineació ha de tenir % jugadors', _size using errcode = '22023'; end if;
  if _benchers > _bench then raise exception 'Com a màxim % suplents', _bench using errcode = '22023'; end if;
  if (select count(distinct public.portal_norm(p->>'name')) from jsonb_array_elements(_players) p) <> jsonb_array_length(_players) then
    raise exception 'Un jugador no hi pot ser dues vegades' using errcode = '22023';
  end if;
  -- Only team-mates called for this match
  if exists (select 1 from jsonb_array_elements(_players) p
             where not exists (select 1 from public.fantasy_round_callup(_round) c where public.portal_norm(c.name) = public.portal_norm(p->>'name'))) then
    raise exception 'Només pots triar jugadors convocats' using errcode = '22023';
  end if;
  if _captain is null or not exists (select 1 from jsonb_array_elements(_players) p
      where not coalesce((p->>'bench')::boolean, false) and public.portal_norm(p->>'name') = public.portal_norm(_captain)) then
    raise exception 'Tria un capità entre els titulars' using errcode = '22023';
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


create or replace function public.fantasy_post(_token text, _kind text, _template text, _target text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _recent int;
  _id uuid;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El mur no està actiu' using errcode = '42501'; end if;
  if _kind not in ('kudos', 'thanks', 'celebrate', 'cheer') then raise exception 'Tipus de missatge no vàlid' using errcode = '22023'; end if;
  if _template !~ '^[a-z_]{2,32}$' then raise exception 'Missatge no vàlid' using errcode = '22023'; end if;
  if _target is not null and public.portal_norm(_target) = public.portal_norm(_a.player_name) then
    raise exception 'Felicita un company, no a tu mateix' using errcode = '22023';
  end if;
  if _target is not null and not exists (select 1 from public.players pl where pl.team_id = _a.team_id and public.portal_norm(pl.name) = public.portal_norm(_target)) then
    raise exception 'Aquest jugador no és a la plantilla' using errcode = '22023';
  end if;
  -- Calm pace: at most 10 messages an hour per player
  select count(*) into _recent from public.fantasy_posts where author_access_id = _a.id and created_at > now() - interval '1 hour';
  if _recent >= 10 then raise exception 'Has enviat molts missatges seguits; prova-ho més tard' using errcode = '54000'; end if;
  insert into public.fantasy_posts (club_id, season, author_access_id, author_name, kind, template_key, target_name)
  values (_a.club_id, _a.season, _a.id, _a.player_name, _kind, _template, _target) returning id into _id;
  return jsonb_build_object('ok', true, 'id', _id);
end $$;

create or replace function public.fantasy_react(_token text, _post uuid, _emoji text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare _a public.portal_access; _s public.fantasy_settings;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El mur no està actiu' using errcode = '42501'; end if;
  if _emoji not in ('👏', '💪', '❤️', '🔥', '⚽', '🙌') then raise exception 'Reacció no vàlida' using errcode = '22023'; end if;
  if not exists (select 1 from public.fantasy_posts p where p.id = _post and p.club_id = _a.club_id and p.season = _a.season and not p.hidden) then
    raise exception 'Missatge no trobat' using errcode = 'P0002';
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
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null or not coalesce((_s.config->>'wall')::boolean, true) then raise exception 'El mur no està actiu' using errcode = '42501'; end if;
  select club_id into _club from public.fantasy_posts where id = _post and season = _a.season;
  if _club is null or _club <> _a.club_id then raise exception 'Missatge no trobat' using errcode = 'P0002'; end if;
  insert into public.fantasy_reports (post_id, access_id, reason) values (_post, _a.id, left(coalesce(_reason, 'otro'), 40))
  on conflict (post_id, access_id) do nothing;
  if (select count(*) from public.fantasy_reports where post_id = _post and not resolved) >= 2 then
    update public.fantasy_posts set hidden = true where id = _post and season = _a.season;
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- Save (or change) my forecast for a round while it is open: the score, up to N scorers and the MVP pick
create or replace function public.fantasy_save_prediction(_token text, _round uuid, _home int, _away int, _scorers jsonb, _mvp text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _s public.fantasy_settings;
  _r public.fantasy_rounds;
  _max int;
  _lineup uuid;
  _i int := 0;
  _n text;
begin
  _a := public.fantasy_access(_token);
  if _a.id is null then raise exception 'Enllaç no vàlid' using errcode = '28000'; end if;
  if _a.role <> 'player' then raise exception 'Només els jugadors poden fer pronòstic' using errcode = '42501'; end if;
  _s := public.fantasy_live_settings(_a);
  if _s.id is null then raise exception 'Team Fantasy no està actiu' using errcode = '42501'; end if;
  select * into _r from public.fantasy_rounds where id = _round and club_id = _a.club_id and season = _a.season for update;
  if _r.id is null then raise exception 'Jornada no trobada' using errcode = 'P0002'; end if;
  if _r.status <> 'lineups_open' or (_r.lineup_deadline is not null and now() >= _r.lineup_deadline) then
    raise exception 'El termini per fer el pronòstic està tancat' using errcode = '42501';
  end if;
  if _home is null or _away is null or _home < 0 or _away < 0 or _home > 30 or _away > 30 then
    raise exception 'Posa el resultat del partit' using errcode = '22023';
  end if;
  if _scorers is null then _scorers := '[]'::jsonb; end if;
  if jsonb_typeof(_scorers) <> 'array' then raise exception 'Pronòstic no vàlid' using errcode = '22023'; end if;
  _max := coalesce((_s.config->'prediction'->>'max_scorers')::int, 3);
  if jsonb_array_length(_scorers) > _max then raise exception 'Com a màxim % golejadors', _max using errcode = '22023'; end if;
  if (select count(distinct public.portal_norm(x)) from jsonb_array_elements_text(_scorers) x) <> jsonb_array_length(_scorers) then
    raise exception 'Un jugador no hi pot ser dues vegades' using errcode = '22023';
  end if;
  -- Only team-mates called for this match
  if exists (select 1 from jsonb_array_elements_text(_scorers) x
             where not exists (select 1 from public.fantasy_round_callup(_round) c where public.portal_norm(c.name) = public.portal_norm(x)))
     or (_mvp is not null and not exists (select 1 from public.fantasy_round_callup(_round) c where public.portal_norm(c.name) = public.portal_norm(_mvp))) then
    raise exception 'Només pots triar jugadors convocats' using errcode = '22023';
  end if;

  insert into public.fantasy_lineups (round_id, access_id, captain, pred_home, pred_away, updated_at)
  values (_round, _a.id, _mvp, _home, _away, now())
  on conflict (round_id, access_id) do update
    set captain = excluded.captain, pred_home = excluded.pred_home, pred_away = excluded.pred_away, updated_at = now()
  returning id into _lineup;
  delete from public.fantasy_lineup_players where lineup_id = _lineup;
  for _n in select x from jsonb_array_elements_text(_scorers) x loop
    insert into public.fantasy_lineup_players (lineup_id, player_name, slot, is_bench) values (_lineup, _n, _i, false);
    _i := _i + 1;
  end loop;
  return jsonb_build_object('ok', true, 'lineup_id', _lineup);
end $$;

revoke all on function public.fantasy_save_prediction(text, uuid, int, int, jsonb, text) from public;
grant execute on function public.fantasy_save_prediction(text, uuid, int, int, jsonb, text) to anon, authenticated;


-- ═══════════════════════════════════════════════════════════════════════════════════════════════
-- Portal: cada enllaç lligat al seu mòbil + visites, temps i pestanyes (15/12/2026).
-- Afegeix dues taules noves i funcions; no esborra dades. Es pot executar diverses vegades.
-- The phone sends "<code>.<phone key>": the first phone that opens a link keeps it (a second one
-- only in the 30 minutes after, so an iPhone can install it to the home screen). The coach can
-- release the phone from the app. The coach's own preview (logged in) never takes the phone.
-- ═══════════════════════════════════════════════════════════════════════════════════════════════

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.portal_devices (
  id uuid primary key default gen_random_uuid(),
  access_id uuid not null references public.portal_access(id) on delete cascade,
  device_hash text not null,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  unique (access_id, device_hash)
);
grant select, insert, update, delete on public.portal_devices to authenticated;
grant all on public.portal_devices to service_role;
revoke all on public.portal_devices from anon;
create index if not exists portal_devices_access_idx on public.portal_devices (access_id);

-- One row per visit (id made by the phone); seconds on screen, per tab, and how many times each tab was opened
create table if not exists public.portal_visits (
  id uuid primary key,
  access_id uuid not null references public.portal_access(id) on delete cascade,
  started_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  seconds int not null default 0,
  tab_seconds jsonb not null default '{}'::jsonb,
  tab_opens jsonb not null default '{}'::jsonb
);
grant select, insert, update, delete on public.portal_visits to authenticated;
grant all on public.portal_visits to service_role;
revoke all on public.portal_visits from anon;
create index if not exists portal_visits_access_idx on public.portal_visits (access_id, started_at);

alter table public.portal_devices enable row level security;
alter table public.portal_visits enable row level security;
-- The coach sees (and can release) the phones and visits of their own links; players only through the functions
drop policy if exists "portal_devices_owner" on public.portal_devices;
create policy "portal_devices_owner" on public.portal_devices for all to authenticated
  using (exists (select 1 from public.portal_access a where a.id = access_id and a.user_id = (select auth.uid())))
  with check (exists (select 1 from public.portal_access a where a.id = access_id and a.user_id = (select auth.uid())));
drop policy if exists "portal_visits_owner" on public.portal_visits;
create policy "portal_visits_owner" on public.portal_visits for all to authenticated
  using (exists (select 1 from public.portal_access a where a.id = access_id and a.user_id = (select auth.uid())))
  with check (exists (select 1 from public.portal_access a where a.id = access_id and a.user_id = (select auth.uid())));

create or replace function public.portal_device_hash(_dev text) returns text
language sql immutable set search_path = public as $$
  select encode(extensions.digest(_dev, 'sha256'), 'hex')
$$;

-- The active link and the phone key of "<code>.<phone key>"
create or replace function public.portal_split(_token text, out _a public.portal_access, out _dev text)
language plpgsql stable security definer set search_path = public as $$
begin
  if _token is null or length(_token) < 32 or length(_token) > 1024 or array_length(string_to_array(_token, '.'), 1) > 2 then return; end if;
  _dev := nullif(split_part(_token, '.', 2), '');
  select * into _a from public.portal_access where token = split_part(_token, '.', 1) and active;
end $$;

-- Is this phone the link's phone? (no changes: for every call after opening)
create or replace function public.portal_resolve(_token text) returns public.portal_access
language plpgsql stable security definer set search_path = public as $$
declare _s record;
begin
  select * into _s from public.portal_split(_token);
  if (_s._a).id is null then return null; end if;
  if auth.uid() is not null and auth.uid() = (_s._a).user_id then return _s._a; end if; -- coach preview
  if _s._dev is null or length(_s._dev) < 32 then return null; end if;
  if exists (select 1 from public.portal_devices d where d.access_id = (_s._a).id and d.device_hash = public.portal_device_hash(_s._dev)) then
    return _s._a;
  end if;
  return null;
end $$;

-- Fantasy: from now on only from the link's phone
create or replace function public.fantasy_access(_token text) returns public.portal_access
language plpgsql stable security definer set search_path = public as $$
begin
  return public.portal_resolve(_token);
end $$;

-- Opens the portal: the first phone takes the link; another phone gets {"error":"other_device"}
create or replace function public.portal_open(_token text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare _s record; _h text; _n int; _first timestamptz;
begin
  select * into _s from public.portal_split(_token);
  if (_s._a).id is null then return null; end if;
  perform 1 from public.portal_access where id = (_s._a).id and active for update;
  if not found then return null; end if;
  if not (auth.uid() is not null and auth.uid() = (_s._a).user_id) then
    if _s._dev is null or length(_s._dev) < 32 then return jsonb_build_object('error', 'other_device'); end if;
    _h := public.portal_device_hash(_s._dev);
    update public.portal_devices set last_seen_at = now() where access_id = (_s._a).id and device_hash = _h;
    if not found then
      select count(*), min(created_at) into _n, _first from public.portal_devices where access_id = (_s._a).id;
      if _n = 0 or (_n = 1 and _first > now() - interval '30 minutes') then
        insert into public.portal_devices (access_id, device_hash) values ((_s._a).id, _h) on conflict do nothing;
      else
        return jsonb_build_object('error', 'other_device');
      end if;
    end if;
  end if;
  return public.portal_get((_s._a).token);
end $$;

-- Adds two {"tab": number} objects
create or replace function public.portal_jsonb_add(a jsonb, b jsonb) returns jsonb
language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from (
    select k, sum(v::int) as v from (
      select key as k, value as v from jsonb_each_text(coalesce(a, '{}'::jsonb))
      union all
      select key, value from jsonb_each_text(coalesce(b, '{}'::jsonb))
    ) x group by k
  ) y
$$;

-- Every ~30 s while the portal is on screen: seconds per tab and tabs opened since the last call
create or replace function public.portal_ping(_token text, _visit uuid, _tabs jsonb, _opens jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  _a public.portal_access;
  _allowed text[] := array['home', 'agenda', 'callup', 'league', 'material', 'squad', 'fantasy'];
  _t jsonb; _o jsonb; _secs int;
begin
  _a := public.portal_resolve(_token);
  if _a.id is null or _visit is null then return; end if;
  if auth.uid() is not null and auth.uid() = _a.user_id then return; end if; -- the coach's preview is not counted
  select coalesce(jsonb_object_agg(key, least(value::int, 120)), '{}'::jsonb) into _t
    from jsonb_each_text(case when jsonb_typeof(_tabs) = 'object' then _tabs else '{}'::jsonb end)
    where key = any(_allowed) and value ~ '^[0-9]{1,4}$';
  select coalesce(jsonb_object_agg(key, least(value::int, 20)), '{}'::jsonb) into _o
    from jsonb_each_text(case when jsonb_typeof(_opens) = 'object' then _opens else '{}'::jsonb end)
    where key = any(_allowed) and value ~ '^[0-9]{1,3}$';
  select coalesce(sum(value::int), 0) into _secs from jsonb_each_text(_t);
  if _secs > 120 then return; end if;
  insert into public.portal_visits as v (id, access_id, seconds, tab_seconds, tab_opens)
  values (_visit, _a.id, _secs, _t, _o)
  on conflict (id) do update
    set seconds = v.seconds + excluded.seconds,
        tab_seconds = public.portal_jsonb_add(v.tab_seconds, excluded.tab_seconds),
        tab_opens = public.portal_jsonb_add(v.tab_opens, excluded.tab_opens),
        last_seen_at = now()
    where v.access_id = _a.id;
end $$;

revoke all on function public.portal_device_hash(text) from public, anon, authenticated;
revoke all on function public.portal_split(text) from public, anon, authenticated;
revoke all on function public.portal_resolve(text) from public, anon, authenticated;
revoke all on function public.portal_jsonb_add(jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.fantasy_access(text) from public, anon, authenticated;
revoke all on function public.portal_open(text) from public;
grant execute on function public.portal_open(text) to anon, authenticated;
revoke all on function public.portal_ping(text, uuid, jsonb, jsonb) from public;
grant execute on function public.portal_ping(text, uuid, jsonb, jsonb) to anon, authenticated;
-- The plain code alone no longer opens the portal: only through portal_open (with the phone key)
revoke all on function public.portal_get(text) from public, anon, authenticated;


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
    raise exception using errcode = 'ZX001', message = 'Fantasy security tests passed; discard test data';
  exception when sqlstate 'ZX001' then
    raise notice 'Fantasy security tests passed; all test records rolled back';
  end;
end $$;
