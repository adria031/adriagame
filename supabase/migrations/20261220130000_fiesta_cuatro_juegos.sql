-- La Gran Fiesta con 4 juegos: Adivínalo, Mentiroso y Dibújalo (duelos) en el orden de La Bola, y Respóndelo
-- cierra la noche. Los juegos ocupan las etapas 1-4 y la votación final pasa a la etapa 5 (las estrellas de la
-- final de las Fiestas antiguas se mueven de la 4 a la 5). La Bola tiene una casilla más: Respóndelo, Doble,
-- Adivínalo, Mentiroso, Rebote y Dibújalo.
alter table game_private.fiesta_stars drop constraint fiesta_stars_stage_no_check;
update game_private.fiesta_stars set stage_no = 5 where stage_no = 4;
alter table game_private.fiesta_stars add constraint fiesta_stars_stage_no_check check (stage_no between 1 and 5);
alter table game_private.fiesta_stages drop constraint fiesta_stages_stage_no_check,
  add constraint fiesta_stages_stage_no_check check (stage_no between 1 and 4);
alter table game_private.fiesta_matches drop constraint fiesta_matches_stage_no_check,
  add constraint fiesta_matches_stage_no_check check (stage_no between 0 and 4);

CREATE OR REPLACE FUNCTION game_private.fiesta_slot(p_kind text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select array_position(array['respondelo','doble','adivinalo','mentiroso','rebote','dibujalo'], p_kind) - 1
$function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_draw_ball(m game_private.fiesta_matches)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare available text[]; spare text[]; target text; covered integer[];
begin
  select coalesce(array_agg(x), '{}') into available from unnest(array['respondelo','adivinalo','mentiroso','dibujalo']) x
    where not exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  -- Respóndelo cierra siempre la noche: la bola no lo saca hasta que es el único juego que queda.
  if cardinality(available) > 1 then available := array_remove(available, 'respondelo'); end if;
  select coalesce(array_agg(x), '{}') into spare from unnest(array['doble','rebote']) x where not x = any(m.surprises);
  if m.drop_no = 0 and cardinality(spare) > 0 and random() < 0.25 then
    target := spare[1 + floor(random() * cardinality(spare))::integer];
  else
    target := available[1 + floor(random() * cardinality(available))::integer];
  end if;
  select coalesce(array_agg(game_private.fiesta_slot(x) order by 1), '{}') into covered
    from unnest(array['respondelo','adivinalo','mentiroso','dibujalo','doble','rebote']) x
    where (x = any(array['doble','rebote']) and not x = any(spare))
      or exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  return m.ball || jsonb_build_object('target', target, 'slot', game_private.fiesta_slot(target),
    'seed', floor(random() * 2147483000)::bigint, 'covered', to_jsonb(covered), 'drop', m.drop_no + 1);
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_ranking(p_match uuid, p_upto integer)
 RETURNS TABLE(player_id uuid, stars integer, wins integer, final_stars integer, rank integer)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with totals as (
    select fp.player_id, fp.seat,
      coalesce(sum(s.stars) filter (where s.stage_no <= p_upto), 0)::integer as stars,
      count(*) filter (where s.stage_no <= least(p_upto, 4) and s.stage_no <= 4 and s.position = 1)::integer as wins,
      coalesce(sum(s.stars) filter (where s.stage_no = 5 and p_upto >= 5), 0)::integer as final_stars
    from game_private.fiesta_players fp
    left join game_private.fiesta_stars s on s.match_id = fp.match_id and s.player_id = fp.player_id
    where fp.match_id = p_match
    group by fp.player_id, fp.seat
  )
  select player_id, stars, wins, final_stars,
    (rank() over (order by stars desc, wins desc, final_stars desc))::integer
  from totals order by 5, seat
$function$;

CREATE OR REPLACE FUNCTION public.fiesta_state(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; m game_private.fiesta_matches%rowtype; host boolean; me uuid; result jsonb;
  v_category text; shown boolean; current_stage game_private.fiesta_stages%rowtype; latest integer;
begin
  if auth.uid() is null then return null; end if;
  select * into room from public.rooms where id = p_room_id and status in ('playing','finished')
    and host_seen_at > now() - interval '12 hours';
  if not found then return null; end if;
  select * into m from game_private.fiesta_matches where room_id = room.id and closed_at is null;
  if not found then return null; end if;
  host := room.host_user_id = auth.uid();
  me := game_private.fiesta_member(m.id);
  if not host and me is null then return null; end if;
  select * into current_stage from game_private.fiesta_stages where match_id = m.id and stage_no = m.stage_no;
  latest := case when m.phase in ('final_intro','final_show','final_vote','final_reveal','podium','awards','finished') then 5
    else (select coalesce(max(stage_no), 0) from game_private.fiesta_stages where match_id = m.id and finished_at is not null) end;

  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'phase_started_at', m.phase_started_at, 'server_now', statement_timestamp(), 'paused', m.paused_remaining is not null,
    'stage_no', m.stage_no, 'series_no', m.series_no, 'opening_kind', m.opening_kind, 'me', me, 'host', host, 'double_pending', m.double_pending,
    'surprises', to_jsonb(m.surprises), 'parade_seconds', 8,
    'stage', case when current_stage.id is null then null else jsonb_build_object('mode', current_stage.mode,
      'doubled', current_stage.doubled, 'child_id', current_stage.child_id, 'skipped', current_stage.skipped,
      'finished', current_stage.finished_at is not null) end,
    'stages', coalesce((select jsonb_agg(jsonb_build_object('stage_no', s.stage_no, 'mode', s.mode, 'doubled', s.doubled,
      'finished', s.finished_at is not null, 'skipped', s.skipped) order by s.stage_no)
      from game_private.fiesta_stages s where s.match_id = m.id), '[]'::jsonb),
    'players', (select jsonb_agg(jsonb_build_object('player_id', fp.player_id, 'display_name', fp.display_name,
        'character_id', fp.character_id, 'accessory_id', fp.accessory_id, 'seat', fp.seat,
        'connected', p.status = 'active' and p.last_seen_at > clock_timestamp() - interval '30 seconds',
        'stars', now_r.stars, 'rank', now_r.rank, 'previous_rank', before_r.rank, 'wins', now_r.wins,
        'gained', coalesce((select sum(s.stars) from game_private.fiesta_stars s where s.match_id = m.id
          and s.player_id = fp.player_id and s.stage_no = latest), 0),
        'gained_position', (select min(s.position) from game_private.fiesta_stars s where s.match_id = m.id
          and s.player_id = fp.player_id and s.stage_no = latest and latest <= 4),
        'series_stars', (select coalesce(sum(s.stars), 0) from game_private.fiesta_stars s
          join game_private.fiesta_matches x on x.id = s.match_id
          where x.series_id = m.series_id and x.series_no <= m.series_no and s.player_id = fp.player_id))
        order by now_r.rank, fp.seat)
      from game_private.fiesta_players fp
      join public.players p on p.id = fp.player_id
      join game_private.fiesta_ranking(m.id, latest) now_r on now_r.player_id = fp.player_id
      join game_private.fiesta_ranking(m.id, greatest(latest - 1, 0)) before_r on before_r.player_id = fp.player_id
      where fp.match_id = m.id));

  if m.phase in ('ball','drop','surprise','announce') then
    result := result || jsonb_build_object('ball', case when m.phase = 'ball'
      then m.ball - 'target' - 'slot' - 'seed' - 'covered' else m.ball end
      || jsonb_build_object('covered_now', (select coalesce(jsonb_agg(game_private.fiesta_slot(x)), '[]'::jsonb)
        from unnest(array['respondelo','adivinalo','mentiroso','dibujalo','doble','rebote']) x
        where exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x and s.stage_no < m.stage_no)
          or (x = any(m.surprises) and not (m.phase = 'surprise' and m.ball->>'target' = x)))));
  end if;

  if m.phase in ('final_intro','final_show','final_vote','final_reveal') then
    v_category := m.final_categories[m.final_index + 1];
    shown := m.phase = 'final_reveal';
    result := result || jsonb_build_object('final', jsonb_build_object('categories', to_jsonb(m.final_categories),
      'index', m.final_index, 'category', v_category,
      'voted', (select candidate_id from game_private.fiesta_final_votes where match_id = m.id and category = v_category and voter_id = me),
      'votes_cast', (select count(*) from game_private.fiesta_final_votes where match_id = m.id and category = v_category),
      'candidates', case when m.phase = 'final_intro' then '[]'::jsonb else coalesce((select jsonb_agg(
        jsonb_build_object('id', c.id, 'number', c.number, 'payload', c.payload, 'mine', c.author_id = me)
        || case when shown then jsonb_build_object('author_id', c.author_id,
          'votes', (select count(*) from game_private.fiesta_final_votes v where v.candidate_id = c.id),
          'stars', coalesce((select s.stars from game_private.fiesta_stars s where s.match_id = m.id and s.stage_no = 5
            and s.category = c.category and s.player_id = c.author_id), 0)) else '{}'::jsonb end
        order by c.number) from game_private.fiesta_final_candidates c
        where c.match_id = m.id and c.category = v_category), '[]'::jsonb) end));
  end if;

  if m.phase in ('awards','finished') then
    result := result || jsonb_build_object('awards', coalesce((select jsonb_agg(jsonb_build_object('award', a.award,
      'players', a.players, 'value', a.value) order by array_position(array['engano','picasso','cerebrito','payaso','remontada','alma'], a.award))
      from (select award, jsonb_agg(player_id) as players, max(value) as value from game_private.fiesta_awards
        where match_id = m.id group by award) a), '[]'::jsonb));
  end if;
  return result;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_advance(p_match uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.fiesta_matches%rowtype; next_phase text; dropper uuid; st game_private.fiesta_stages%rowtype;
begin
  select * into m from game_private.fiesta_matches where id = p_match for update;
  case m.phase
  when 'countdown' then next_phase := 'welcome';
  when 'welcome' then next_phase := 'parade';
  when 'parade' then next_phase := 'rules';
  when 'rules', 'standings' then
    if m.phase = 'standings' and m.stage_no >= 4 then
      m.final_categories := game_private.fiesta_build_final(m.id);
      m.final_index := 0;
      next_phase := 'final_intro';
    else
      m.stage_no := m.stage_no + 1;
      m.drop_no := 0;
      if m.stage_no = 1 then
        select fp.player_id into dropper from game_private.fiesta_players fp where fp.match_id = m.id order by random() limit 1;
      else
        select r.player_id into dropper from game_private.fiesta_ranking(m.id, 4) r
          join public.players p on p.id = r.player_id
          order by r.rank desc, (p.status = 'active') desc, random() limit 1;
      end if;
      m.ball := jsonb_build_object('dropper', dropper,
        'character_id', (select character_id from game_private.fiesta_players where match_id = m.id and player_id = dropper),
        'accessory_id', (select accessory_id from game_private.fiesta_players where match_id = m.id and player_id = dropper));
      next_phase := 'ball';
    end if;
  when 'ball', 'surprise' then
    m.ball := game_private.fiesta_draw_ball(m);
    m.drop_no := m.drop_no + 1;
    next_phase := 'drop';
  when 'drop' then
    if m.ball->>'target' in ('doble','rebote') then
      m.surprises := m.surprises || (m.ball->>'target');
      if m.ball->>'target' = 'doble' then m.double_pending := true; end if;
      next_phase := 'surprise';
    else
      insert into game_private.fiesta_stages(match_id, stage_no, mode, doubled)
        values (m.id, m.stage_no, m.ball->>'target', m.double_pending) on conflict do nothing;
      m.double_pending := false;
      next_phase := 'announce';
    end if;
  when 'announce' then next_phase := 'howto';
  when 'howto' then
    update game_private.fiesta_matches set stage_no = m.stage_no where id = m.id;
    if game_private.fiesta_launch(m.id) then
      next_phase := 'playing';
    else
      perform game_private.fiesta_award_stage(m.id, m.stage_no);
      next_phase := 'standings';
    end if;
  when 'playing' then
    select * into st from game_private.fiesta_stages where match_id = m.id and stage_no = m.stage_no;
    if not game_private.fiesta_stage_finished(st.id) then return false; end if;
    perform game_private.fiesta_award_stage(m.id, m.stage_no);
    if st.mode = 'respondelo' then update public.games set is_current = false where id = st.child_id; end if;
    update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = m.room_id;
    next_phase := 'standings';
  when 'final_intro', 'final_reveal' then
    if m.phase = 'final_reveal' then m.final_index := m.final_index + 1; end if;
    next_phase := case when m.final_index < cardinality(m.final_categories) then 'final_show' else 'podium' end;
  when 'final_show' then next_phase := 'final_vote';
  when 'final_vote' then
    perform game_private.fiesta_award_category(m.id, m.final_categories[m.final_index + 1]);
    next_phase := 'final_reveal';
  when 'podium' then
    perform game_private.fiesta_build_awards(m.id);
    next_phase := case when exists(select from game_private.fiesta_awards where match_id = m.id) then 'awards' else 'finished' end;
  when 'awards' then next_phase := 'finished';
  else return false;
  end case;

  update game_private.fiesta_matches set phase = next_phase, version = version + 1, phase_started_at = clock_timestamp(),
    deadline = case when next_phase in ('playing','finished') then null
      else clock_timestamp() + game_private.fiesta_duration(m.id, next_phase) end,
    paused_remaining = null, stage_no = m.stage_no, drop_no = m.drop_no, ball = m.ball, surprises = m.surprises,
    double_pending = m.double_pending, final_categories = m.final_categories, final_index = m.final_index,
    finished_at = case when next_phase = 'finished' then clock_timestamp() end
  where id = m.id;
  return true;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_award_category(p_match uuid, p_category text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  insert into game_private.fiesta_stars(match_id, stage_no, category, player_id, position, stars)
  select p_match, 5, p_category, author_id, min(pos), max((array[3,2,1])[pos])
  from (
    select c.author_id, (rank() over (order by count(v.voter_id) desc))::integer as pos, count(v.voter_id) as votes
    from game_private.fiesta_final_candidates c
    left join game_private.fiesta_final_votes v on v.candidate_id = c.id
    where c.match_id = p_match and c.category = p_category
    group by c.id, c.author_id
  ) ranked where votes > 0 and pos <= 3
  group by author_id
  on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_build_awards(p_match uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare resp uuid; quiz uuid; draw uuid; lie uuid;
begin
  if exists(select from game_private.fiesta_awards where match_id = p_match) then return; end if;
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;
  select child_id into lie from game_private.fiesta_stages where match_id = p_match and mode = 'mentiroso' and not skipped;

  create temporary table if not exists fiesta_award_values(award text, player_id uuid, value numeric) on commit drop;
  delete from fiesta_award_values where true;

  -- Dibújalo (duelos): el Picasso de la noche es quien más votos se llevó con sus dibujos.
  insert into fiesta_award_values
  select 'picasso', dr.player_id, count(*) from game_private.sketch_votes v
    join game_private.sketch_drawings dr on dr.match_id = v.match_id and dr.number = v.number and dr.side = v.side
    where v.match_id = draw group by dr.player_id;
  -- Mentiroso: quien más gente engañó con sus mentiras.
  insert into fiesta_award_values
  select 'engano', player_id, sum(quantity) from game_private.lie_awards
    where match_id = lie and reason = 'fooled' group by player_id;
  insert into fiesta_award_values
  select 'cerebrito', player_id, points from game_private.quiz_participants where match_id = quiz;
  insert into fiesta_award_values
  select 'payaso', x.player_id, count(*) from public.duels d
    join public.duel_votes dv on dv.duel_id = d.id
    left join public.duel_voting v on v.duel_id = d.id
    cross join lateral (select case when (dv.choice = 'A') <> coalesce(v.swapped, false) then d.player_a_id else d.player_b_id end as player_id) x
    where d.game_id = resp and x.player_id is not null group by x.player_id;
  insert into fiesta_award_values
  select 'remontada', f.player_id, s.rank - f.rank
    from game_private.fiesta_ranking(p_match, 1) s join game_private.fiesta_ranking(p_match, 5) f using (player_id);

  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, v.award, v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.player_id in (select player_id from game_private.fiesta_players where match_id = p_match)
    and v.value = (select max(w.value) from fiesta_award_values w where w.award = v.award)
  on conflict do nothing;

  -- El alma de la fiesta: para quien no tiene premio ni podio, el que más envíos hizo.
  delete from fiesta_award_values where true;
  insert into fiesta_award_values
  select 'alma', fp.player_id,
    (select count(*) from public.answers a join public.duels d on d.id = a.duel_id where d.game_id = resp and a.player_id = fp.player_id)
    + (select count(*) from game_private.quiz_responses r where r.match_id = quiz and r.player_id = fp.player_id)
    + (select count(*) from game_private.sketch_drawings t where t.match_id = draw and t.player_id = fp.player_id and t.confirmed_at is not null)
    + (select count(*) from game_private.sketch_votes t where t.match_id = draw and t.player_id = fp.player_id)
    + (select count(*) from game_private.lie_lies l where l.match_id = lie and l.player_id = fp.player_id)
    + (select count(*) from game_private.lie_votes v where v.match_id = lie and v.player_id = fp.player_id)
  from game_private.fiesta_players fp
  join game_private.fiesta_ranking(p_match, 5) rk on rk.player_id = fp.player_id
  where fp.match_id = p_match and rk.rank > 3
    and not exists(select from game_private.fiesta_awards a where a.match_id = p_match and a.player_id = fp.player_id);
  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, 'alma', v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.value = (select max(value) from fiesta_award_values)
  on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_build_final(p_match uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare resp uuid; quiz uuid; draw uuid; lie uuid; cats text[] := '{}';
begin
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;
  select child_id into lie from game_private.fiesta_stages where match_id = p_match and mode = 'mentiroso' and not skipped;

  if not exists(select from game_private.fiesta_final_candidates where match_id = p_match) then
    -- La respuesta de la noche: las más votadas, una por autor si es posible.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'respuesta', row_number() over (order by k.extra, k.votes desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'text', k.answer_text, 'lines', to_jsonb(k.lines), 'votes', k.votes)
    from (
      select x.*, (row_number() over (partition by x.player_id order by x.votes desc, x.r) > 1) as extra,
        -- Una misma respuesta escrita igual por dos personas solo sale una vez.
        row_number() over (partition by lower(btrim(x.answer_text)) order by x.votes desc, x.r) as same
      from (
        select a.player_id, d.prompt_snapshot as prompt, a.answer_text, a.lines, random() as r,
          (select count(*) from public.duel_votes dv where dv.duel_id = d.id
            and dv.choice = case when (a.player_id = d.player_a_id) <> coalesce(v.swapped, false) then 'A' else 'B' end) as votes
        from public.duels d
        join public.duel_voting v on v.duel_id = d.id
        join public.answers a on a.duel_id = d.id and a.player_id in (d.player_a_id, d.player_b_id)
        where d.game_id = resp
      ) x where x.votes > 0
    ) k where k.same = 1 order by k.extra, k.votes desc, k.r limit 3;

    -- El dibujo de la noche: los dibujos más votados de los duelos (uno por autor si es posible).
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'dibujo', row_number() over (order by k.extra, k.votes desc, k.r), k.player_id,
      jsonb_build_object('drawing', k.body, 'phrase', k.word, 'votes', k.votes)
    from (
      select x.*, (row_number() over (partition by x.player_id order by x.votes desc, x.r) > 1) as extra
      from (
        select dr.player_id, dr.body, d.word, random() as r,
          (select count(*) from game_private.sketch_votes v where v.match_id = dr.match_id and v.number = dr.number and v.side = dr.side) as votes
        from game_private.sketch_drawings dr join game_private.sketch_duels d on d.match_id = dr.match_id and d.number = dr.number
        where dr.match_id = draw and jsonb_array_length(coalesce(dr.body, '[]'::jsonb)) > 0
      ) x where x.votes > 0
    ) k order by k.extra, k.votes desc, k.r limit 3;

    -- La mentira de la noche: las mentiras que más gente se creyó (una por autor si es posible).
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'mentira', row_number() over (order by k.extra, k.victims desc, k.r), k.author,
      jsonb_build_object('prompt', k.prompt, 'lie', k.body, 'truth', k.answer, 'fooled', k.victims)
    from (
      select x.*, (row_number() over (partition by x.author order by x.victims desc, x.r) > 1) as extra
      from (
        select o.authors[1] as author, o.body, r.prompt, r.answer, random() as r,
          (select count(*) from game_private.lie_votes v where v.option_id = o.id) as victims
        from game_private.lie_options o join game_private.lie_rounds r on r.match_id = o.match_id and r.number = o.number
        where o.match_id = lie and not o.truth and not o.house and cardinality(o.authors) > 0
      ) x where x.victims > 0
    ) k order by k.extra, k.victims desc, k.r limit 3;

    -- El patinazo de la noche: las respuestas más alejadas en «¿Cuánto crees?» y las fallidas de las
    -- preguntas que más gente falló. Humor amable: solo se muestra la respuesta.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'patinazo', row_number() over (order by k.extra, k.score desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'wrong', k.wrong, 'correct', k.correct)
    from (
      -- Sin repetidas: la misma respuesta fallida a la misma pregunta sale una vez (autor al azar entre quienes la dieron),
      -- y se prefieren patinazos de preguntas y autores distintos.
      select w.*, (row_number() over (partition by w.player_id order by w.score desc, w.r) > 1
          or row_number() over (partition by w.prompt order by w.score desc, w.r) > 1) as extra,
        row_number() over (partition by w.prompt, lower(btrim(w.wrong)) order by w.r) as same
      from (
        select r.player_id, q.prompt, random() as r,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, r.response) as wrong,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, a.solution) as correct,
          case when q.type = 'number' then
            1000 + abs((trim(both '"' from r.response::text))::numeric - (trim(both '"' from a.solution::text))::numeric)
              / greatest(abs((trim(both '"' from a.solution::text))::numeric), 1)
          else (select count(*) filter (where not coalesce(x.correct, false))::numeric / count(*)
                from game_private.quiz_responses x where x.match_id = r.match_id and x.position = r.position) end as score
        from game_private.quiz_responses r
        join game_private.quiz_schedule s on s.match_id = r.match_id and s.position = r.position
        join public.quiz_questions q on q.id = s.question_id
        join game_private.quiz_answers a on a.question_id = q.id
        where r.match_id = quiz and r.correct is false and q.type in ('number','choice4','truefalse')
          and r.response is not null and r.response <> 'null'::jsonb
      ) w where w.wrong is not null and w.wrong <> w.correct
    ) k where k.same = 1 order by k.extra, k.score desc, k.r limit 3;
  end if;

  select coalesce(array_agg(c order by array_position(array['respuesta','dibujo','mentira','patinazo'], c)), '{}') into cats
  from (select category as c from game_private.fiesta_final_candidates where match_id = p_match
        group by category having count(*) >= 2) x;
  return cats;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_launch(p_match uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.fiesta_matches%rowtype; st game_private.fiesta_stages%rowtype; roster uuid[];
  child uuid; g public.games%rowtype; result jsonb;
begin
  select * into m from game_private.fiesta_matches where id = p_match;
  select * into st from game_private.fiesta_stages where match_id = p_match and stage_no = m.stage_no for update;
  if st.child_id is not null or st.skipped then return st.child_id is not null; end if;
  select array_agg(fp.player_id order by fp.seat) into roster
    from game_private.fiesta_players fp join public.players p on p.id = fp.player_id and p.status = 'active'
    where fp.match_id = p_match;
  begin
    if st.mode = 'respondelo' then
      update public.games set is_current = false where room_id = m.room_id and is_current;
      g := game_private.respondelo_create(m.room_id, roster, st.id, clock_timestamp());
      result := public.match_command(g.id, 'start', g.phase_version);
      if not coalesce((result->>'ok')::boolean, false) then raise exception 'FIESTA_RESPONDELO_START %', result; end if;
      child := g.id;
    elsif st.mode = 'adivinalo' then
      child := game_private.quiz_create(m.room_id, roster, st.id);
    elsif st.mode = 'mentiroso' then
      child := game_private.lie_launch(m.room_id, roster, st.id);
    else
      child := game_private.sketch_launch(m.room_id, roster, st.id);
    end if;
  exception when others then
    raise log 'Adria fiesta_launch % failed: % %', st.mode, SQLSTATE, SQLERRM;
    update game_private.fiesta_stages set skipped = true, finished_at = clock_timestamp() where id = st.id;
    update public.rooms set active_mode = 'fiesta', status = 'playing', updated_at = clock_timestamp() where id = m.room_id;
    return false;
  end;
  update game_private.fiesta_stages set child_id = child, started_at = clock_timestamp() where id = st.id;
  update public.rooms set status = 'playing', updated_at = clock_timestamp() where id = m.room_id;
  return true;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_stage_finished(p_stage uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case st.mode
    when 'respondelo' then exists(select from public.match_runs where game_id = st.child_id and phase = 'finished')
    when 'adivinalo' then exists(select from game_private.quiz_matches where id = st.child_id and phase = 'finished')
    when 'mentiroso' then exists(select from game_private.lie_matches where id = st.child_id and phase = 'finished')
    else exists(select from game_private.sketch_matches where id = st.child_id and phase = 'finished') end
  from game_private.fiesta_stages st where st.id = p_stage
$function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_stage_scores(p_stage uuid)
 RETURNS TABLE(player_id uuid, points bigint)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare st game_private.fiesta_stages%rowtype;
begin
  select * into st from game_private.fiesta_stages where id = p_stage;
  if st.mode = 'respondelo' then
    return query select (e->>'player_id')::uuid, (e->>'points')::bigint
      from jsonb_array_elements(game_private.match_ranking(st.child_id, 3::smallint)) e;
  elsif st.mode = 'adivinalo' then
    return query select qp.player_id, qp.points::bigint from game_private.quiz_participants qp where qp.match_id = st.child_id;
  elsif st.mode = 'mentiroso' then
    return query select lp.player_id, lp.points::bigint from game_private.lie_players lp where lp.match_id = st.child_id;
  else
    return query select sp.player_id, sp.points::bigint from game_private.sketch_players sp where sp.match_id = st.child_id;
  end if;
end $function$;
