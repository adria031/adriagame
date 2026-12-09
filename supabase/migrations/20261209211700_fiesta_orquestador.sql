-- Fiesta · orquestador en el servidor.
-- La Gran Fiesta encadena Respóndelo, Adivínalo y Dibújalo (una vez cada uno, en el orden de La Bola),
-- reparte estrellas por posición, celebra el Veredicto del público y entrega premios honoríficos.
-- Todo el estado vive aquí: el navegador solo muestra y envía intenciones validadas.

create table game_private.fiesta_matches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  series_id uuid not null default gen_random_uuid(),
  series_no integer not null default 1,
  phase text not null default 'welcome' check (phase in ('welcome','parade','rules','ball','drop','surprise','announce',
    'playing','standings','final_intro','final_show','final_vote','final_reveal','podium','awards','finished')),
  version integer not null default 1,
  phase_started_at timestamptz not null default clock_timestamp(),
  deadline timestamptz,
  paused_remaining interval,
  stage_no integer not null default 0 check (stage_no between 0 and 3),
  drop_no integer not null default 0,
  ball jsonb not null default '{}'::jsonb,
  surprises text[] not null default '{}',
  double_pending boolean not null default false,
  final_categories text[] not null default '{}',
  final_index integer not null default 0,
  created_at timestamptz not null default clock_timestamp(),
  finished_at timestamptz,
  closed_at timestamptz
);
create unique index fiesta_matches_one_open on game_private.fiesta_matches(room_id) where closed_at is null;

create table game_private.fiesta_players (
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  seat integer not null,
  display_name text not null,
  character_id text,
  accessory_id text,
  primary key (match_id, player_id),
  unique (match_id, seat)
);

create table game_private.fiesta_stages (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  stage_no integer not null check (stage_no between 1 and 3),
  mode text not null check (mode in ('respondelo','adivinalo','dibujalo')),
  doubled boolean not null default false,
  child_id uuid,
  started_at timestamptz,
  finished_at timestamptz,
  skipped boolean not null default false,
  unique (match_id, stage_no),
  unique (match_id, mode)
);

-- stage_no 1..3: minijuegos; 4: final (category = respuesta | dibujo | patinazo).
create table game_private.fiesta_stars (
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  stage_no integer not null check (stage_no between 1 and 4),
  category text not null default '',
  player_id uuid not null,
  position integer not null,
  stars integer not null check (stars >= 0),
  primary key (match_id, stage_no, category, player_id)
);

create table game_private.fiesta_final_candidates (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  category text not null check (category in ('respuesta','dibujo','patinazo')),
  number integer not null,
  author_id uuid not null,
  payload jsonb not null,
  unique (match_id, category, number)
);

create table game_private.fiesta_final_votes (
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  category text not null,
  voter_id uuid not null,
  candidate_id uuid not null references game_private.fiesta_final_candidates(id) on delete cascade,
  created_at timestamptz not null default clock_timestamp(),
  primary key (match_id, category, voter_id)
);

create table game_private.fiesta_awards (
  match_id uuid not null references game_private.fiesta_matches(id) on delete cascade,
  award text not null check (award in ('picasso','engano','cerebrito','payaso','remontada','alma')),
  player_id uuid not null,
  value numeric not null,
  primary key (match_id, award, player_id)
);

alter table game_private.fiesta_matches enable row level security;
alter table game_private.fiesta_players enable row level security;
alter table game_private.fiesta_stages enable row level security;
alter table game_private.fiesta_stars enable row level security;
alter table game_private.fiesta_final_candidates enable row level security;
alter table game_private.fiesta_final_votes enable row level security;
alter table game_private.fiesta_awards enable row level security;
revoke all on game_private.fiesta_matches, game_private.fiesta_players, game_private.fiesta_stages,
  game_private.fiesta_stars, game_private.fiesta_final_candidates, game_private.fiesta_final_votes,
  game_private.fiesta_awards from public, anon, authenticated;

alter table public.games add constraint games_fiesta_stage_fkey
  foreign key (fiesta_stage) references game_private.fiesta_stages(id) on delete set null;
alter table game_private.quiz_matches add constraint quiz_matches_fiesta_stage_fkey
  foreign key (fiesta_stage) references game_private.fiesta_stages(id) on delete set null;
alter table game_private.draw_matches add constraint draw_matches_fiesta_stage_fkey
  foreign key (fiesta_stage) references game_private.fiesta_stages(id) on delete set null;

-- ── Utilidades ────────────────────────────────────────────────────────────────

-- Casillas del tablero, de izquierda a derecha.
create or replace function game_private.fiesta_slot(p_kind text)
returns integer language sql immutable set search_path to '' as $$
  select array_position(array['respondelo','doble','adivinalo','rebote','dibujalo'], p_kind) - 1
$$;

create or replace function game_private.fiesta_scale(p_position integer)
returns integer language sql immutable set search_path to '' as $$
  select coalesce((array[10,8,6,5,4,3,2,1])[p_position], 0)
$$;

-- Clasificación de estrellas hasta un paso (1..3 minijuegos, 4 incluye la final).
-- Desempate: más minijuegos ganados y después más estrellas en la final; si persiste, puesto compartido.
create or replace function game_private.fiesta_ranking(p_match uuid, p_upto integer)
returns table(player_id uuid, stars integer, wins integer, final_stars integer, rank integer)
language sql stable set search_path to '' as $$
  with totals as (
    select fp.player_id, fp.seat,
      coalesce(sum(s.stars) filter (where s.stage_no <= p_upto), 0)::integer as stars,
      count(*) filter (where s.stage_no <= least(p_upto, 3) and s.stage_no <= 3 and s.position = 1)::integer as wins,
      coalesce(sum(s.stars) filter (where s.stage_no = 4 and p_upto >= 4), 0)::integer as final_stars
    from game_private.fiesta_players fp
    left join game_private.fiesta_stars s on s.match_id = fp.match_id and s.player_id = fp.player_id
    where fp.match_id = p_match
    group by fp.player_id, fp.seat
  )
  select player_id, stars, wins, final_stars,
    (rank() over (order by stars desc, wins desc, final_stars desc))::integer
  from totals order by 5, seat
$$;

create or replace function game_private.fiesta_duration(p_match uuid, p_phase text)
returns interval language sql stable set search_path to '' as $$
  select make_interval(secs => case p_phase
    when 'welcome' then 9
    when 'parade' then 5 * (select count(*) from game_private.fiesta_players where match_id = p_match)
    when 'rules' then 16
    when 'ball' then 10
    when 'drop' then 9
    when 'surprise' then 5
    when 'announce' then 6
    when 'standings' then 25
    when 'final_intro' then 10
    when 'final_show' then 15
    when 'final_vote' then 20
    when 'final_reveal' then 15
    when 'podium' then 18
    when 'awards' then greatest(1, 8 * (select count(distinct award) from game_private.fiesta_awards where match_id = p_match))
    else 0 end)
$$;

-- Clasificación final del motor de un minijuego: (jugador, puntos).
create or replace function game_private.fiesta_stage_scores(p_stage uuid)
returns table(player_id uuid, points bigint) language plpgsql stable set search_path to '' as $$
declare st game_private.fiesta_stages%rowtype;
begin
  select * into st from game_private.fiesta_stages where id = p_stage;
  if st.mode = 'respondelo' then
    return query select (e->>'player_id')::uuid, (e->>'points')::bigint
      from jsonb_array_elements(game_private.match_ranking(st.child_id, 3::smallint)) e;
  elsif st.mode = 'adivinalo' then
    return query select qp.player_id, qp.points::bigint from game_private.quiz_participants qp where qp.match_id = st.child_id;
  else
    return query select dp.player_id, dp.points::bigint from game_private.draw_players dp where dp.match_id = st.child_id;
  end if;
end $$;

create or replace function game_private.fiesta_stage_finished(p_stage uuid)
returns boolean language sql stable set search_path to '' as $$
  select case st.mode
    when 'respondelo' then exists(select from public.match_runs where game_id = st.child_id and phase = 'finished')
    when 'adivinalo' then exists(select from game_private.quiz_matches where id = st.child_id and phase = 'finished')
    else exists(select from game_private.draw_matches where id = st.child_id and phase = 'finished') end
  from game_private.fiesta_stages st where st.id = p_stage
$$;

-- Reparte las estrellas de un minijuego terminado. Idempotente por clave primaria.
create or replace function game_private.fiesta_award_stage(p_match uuid, p_stage_no integer)
returns void language plpgsql set search_path to '' as $$
declare st game_private.fiesta_stages%rowtype; roster integer;
begin
  select * into st from game_private.fiesta_stages where match_id = p_match and stage_no = p_stage_no;
  select count(*) into roster from game_private.fiesta_players where match_id = p_match;
  if st.child_id is not null and not st.skipped then
    insert into game_private.fiesta_stars(match_id, stage_no, category, player_id, position, stars)
    select p_match, p_stage_no, '', fp.player_id, pos, game_private.fiesta_scale(pos) * case when st.doubled then 2 else 1 end
    from game_private.fiesta_players fp
    left join (
      select s.player_id, (rank() over (order by s.points desc))::integer as r
      from game_private.fiesta_stage_scores(st.id) s
      where s.player_id in (select player_id from game_private.fiesta_players where match_id = p_match)
    ) ranked on ranked.player_id = fp.player_id
    cross join lateral (select coalesce(ranked.r, roster) as pos) p
    where fp.match_id = p_match
    on conflict do nothing;
  end if;
  update game_private.fiesta_stages set finished_at = coalesce(finished_at, clock_timestamp()) where id = st.id;
end $$;

-- Texto legible de una respuesta de Adivínalo.
create or replace function game_private.fiesta_quiz_text(p_type text, p_options text[], p_unit text, p_value jsonb)
returns text language sql immutable set search_path to '' as $$
  select case p_type
    when 'number' then trim(both '"' from p_value::text) || coalesce(' ' || nullif(p_unit, ''), '')
    when 'choice4' then p_options[(trim(both '"' from p_value::text))::integer + 1]
    when 'truefalse' then case when p_value::text = 'true' then 'Verdadero' else 'Falso' end
  end
$$;

-- Candidatos del Veredicto del público. Solo se calculan una vez.
create or replace function game_private.fiesta_build_final(p_match uuid)
returns text[] language plpgsql set search_path to '' as $$
declare resp uuid; quiz uuid; draw uuid; cats text[] := '{}';
begin
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;

  if not exists(select from game_private.fiesta_final_candidates where match_id = p_match) then
    -- La respuesta de la noche: las más votadas, una por autor si es posible.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'respuesta', row_number() over (order by k.extra, k.votes desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'text', k.answer_text, 'lines', to_jsonb(k.lines), 'votes', k.votes)
    from (
      select x.*, (row_number() over (partition by x.player_id order by x.votes desc, x.r) > 1) as extra
      from (
        select a.player_id, d.prompt_snapshot as prompt, a.answer_text, a.lines, random() as r,
          (select count(*) from public.duel_votes dv where dv.duel_id = d.id
            and dv.choice = case when (a.player_id = d.player_a_id) <> coalesce(v.swapped, false) then 'A' else 'B' end) as votes
        from public.duels d
        join public.duel_voting v on v.duel_id = d.id
        join public.answers a on a.duel_id = d.id and a.player_id in (d.player_a_id, d.player_b_id)
        where d.game_id = resp
      ) x where x.votes > 0
    ) k order by k.extra, k.votes desc, k.r limit 3;

    -- El dibujo de la noche: dibujos finales de cadenas con votos, al azar.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'dibujo', row_number() over (order by c.r), c.player_id,
      jsonb_build_object('drawing', c.body, 'phrase', c.phrase)
    from (
      select t.player_id, t.body, o.body as phrase, random() as r
      from game_private.draw_turns t
      join game_private.draw_matches dm on dm.id = t.match_id
      join game_private.draw_options o on o.match_id = t.match_id and o.chain = t.chain and o.original
      where t.match_id = draw and t.step = dm.chain_length - 1 and t.body is not null
        and exists(select from game_private.draw_votes dv where dv.match_id = t.match_id and dv.chain = t.chain)
      order by r limit 3
    ) c;

    -- El patinazo de la noche: las respuestas más alejadas en «¿Cuánto crees?» y las fallidas de las
    -- preguntas que más gente falló. Humor amable: solo se muestra la respuesta.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'patinazo', row_number() over (order by k.extra, k.score desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'wrong', k.wrong, 'correct', k.correct)
    from (
      select w.*, (row_number() over (partition by w.player_id order by w.score desc, w.r) > 1) as extra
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
    ) k order by k.extra, k.score desc, k.r limit 3;
  end if;

  select coalesce(array_agg(c order by array_position(array['respuesta','dibujo','patinazo'], c)), '{}') into cats
  from (select category as c from game_private.fiesta_final_candidates where match_id = p_match
        group by category having count(*) >= 2) x;
  return cats;
end $$;

-- Estrellas de una categoría de la final: 6-4-2 por votos; empates a la posición más alta.
create or replace function game_private.fiesta_award_category(p_match uuid, p_category text)
returns void language plpgsql set search_path to '' as $$
begin
  insert into game_private.fiesta_stars(match_id, stage_no, category, player_id, position, stars)
  select p_match, 4, p_category, author_id, min(pos), max((array[6,4,2])[pos])
  from (
    select c.author_id, (rank() over (order by count(v.voter_id) desc))::integer as pos, count(v.voter_id) as votes
    from game_private.fiesta_final_candidates c
    left join game_private.fiesta_final_votes v on v.candidate_id = c.id
    where c.match_id = p_match and c.category = p_category
    group by c.id, c.author_id
  ) ranked where votes > 0 and pos <= 3
  group by author_id
  on conflict do nothing;
end $$;

-- Premios honoríficos. Un premio sin ganador claro se comparte (empate) o se salta (sin datos).
create or replace function game_private.fiesta_build_awards(p_match uuid)
returns void language plpgsql set search_path to '' as $$
declare resp uuid; quiz uuid; draw uuid;
begin
  if exists(select from game_private.fiesta_awards where match_id = p_match) then return; end if;
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;

  create temporary table if not exists fiesta_award_values(award text, player_id uuid, value numeric) on commit drop;
  delete from fiesta_award_values;

  insert into fiesta_award_values
  select 'picasso', player_id, sum(quantity) from game_private.draw_awards
    where match_id = draw and reason = 'final_artist' group by player_id;
  insert into fiesta_award_values
  select 'engano', player_id, sum(quantity) from game_private.draw_awards
    where match_id = draw and reason = 'fooled' group by player_id;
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
    from game_private.fiesta_ranking(p_match, 1) s join game_private.fiesta_ranking(p_match, 4) f using (player_id);

  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, v.award, v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.player_id in (select player_id from game_private.fiesta_players where match_id = p_match)
    and v.value = (select max(w.value) from fiesta_award_values w where w.award = v.award)
  on conflict do nothing;

  -- El alma de la fiesta: para quien no tiene premio ni podio, el que más envíos hizo.
  delete from fiesta_award_values;
  insert into fiesta_award_values
  select 'alma', fp.player_id,
    (select count(*) from public.answers a join public.duels d on d.id = a.duel_id where d.game_id = resp and a.player_id = fp.player_id)
    + (select count(*) from game_private.quiz_responses r where r.match_id = quiz and r.player_id = fp.player_id)
    + (select count(*) from game_private.draw_turns t where t.match_id = draw and t.player_id = fp.player_id and t.confirmed_at is not null)
    + (select count(*) from game_private.draw_titles t where t.match_id = draw and t.player_id = fp.player_id and t.body is not null)
  from game_private.fiesta_players fp
  join game_private.fiesta_ranking(p_match, 4) rk on rk.player_id = fp.player_id
  where fp.match_id = p_match and rk.rank > 3
    and not exists(select from game_private.fiesta_awards a where a.match_id = p_match and a.player_id = fp.player_id);
  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, 'alma', v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.value = (select max(value) from fiesta_award_values)
  on conflict do nothing;
end $$;

-- Lanza el motor del minijuego sorteado. Si el motor no puede arrancar (por ejemplo, faltan jugadores
-- activos para Dibújalo), el minijuego se salta sin repartir estrellas y la Fiesta sigue.
create or replace function game_private.fiesta_launch(p_match uuid)
returns boolean language plpgsql set search_path to '' as $$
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
    else
      select array_agg(x order by random()) into roster from unnest(roster) x;
      child := game_private.draw_launch(m.room_id, roster, st.id);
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
end $$;

-- Sorteo de una caída: casilla de destino y semilla. La física la simula cada pantalla.
create or replace function game_private.fiesta_draw_ball(m game_private.fiesta_matches)
returns jsonb language plpgsql volatile set search_path to '' as $$
declare available text[]; spare text[]; target text; covered integer[];
begin
  select coalesce(array_agg(x), '{}') into available from unnest(array['respondelo','adivinalo','dibujalo']) x
    where not exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  select coalesce(array_agg(x), '{}') into spare from unnest(array['doble','rebote']) x where not x = any(m.surprises);
  if m.drop_no = 0 and cardinality(spare) > 0 and random() < 0.25 then
    target := spare[1 + floor(random() * cardinality(spare))::integer];
  else
    target := available[1 + floor(random() * cardinality(available))::integer];
  end if;
  select coalesce(array_agg(game_private.fiesta_slot(x) order by 1), '{}') into covered
    from unnest(array['respondelo','adivinalo','dibujalo','doble','rebote']) x
    where not x = any(available) and not (x = any(array['doble','rebote']) and x = any(spare));
  return m.ball || jsonb_build_object('target', target, 'slot', game_private.fiesta_slot(target),
    'seed', floor(random() * 2147483000)::bigint, 'covered', to_jsonb(covered), 'drop', m.drop_no + 1);
end $$;

-- Avanza una fase. La llaman el tic del anfitrión y, para soltar la bola, el móvil de quien la suelta.
create or replace function game_private.fiesta_advance(p_match uuid)
returns boolean language plpgsql set search_path to '' as $$
declare m game_private.fiesta_matches%rowtype; next_phase text; dropper uuid; st game_private.fiesta_stages%rowtype;
begin
  select * into m from game_private.fiesta_matches where id = p_match for update;
  case m.phase
  when 'welcome' then next_phase := 'parade';
  when 'parade' then next_phase := 'rules';
  when 'rules', 'standings' then
    if m.phase = 'standings' and m.stage_no >= 3 then
      m.final_categories := game_private.fiesta_build_final(m.id);
      m.final_index := 0;
      next_phase := 'final_intro';
    else
      m.stage_no := m.stage_no + 1;
      m.drop_no := 0;
      if m.stage_no = 1 then
        select fp.player_id into dropper from game_private.fiesta_players fp where fp.match_id = m.id order by random() limit 1;
      else
        select r.player_id into dropper from game_private.fiesta_ranking(m.id, 3) r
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
  when 'announce' then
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
end $$;

-- Jugadores de la Fiesta con derecho a votar en la categoría actual.
create or replace function game_private.fiesta_voters_pending(p_match uuid, p_category text)
returns boolean language sql stable set search_path to '' as $$
  select exists(
    select from game_private.fiesta_players fp join public.players p on p.id = fp.player_id and p.status = 'active'
    where fp.match_id = p_match
      and exists(select from game_private.fiesta_final_candidates c where c.match_id = p_match and c.category = p_category and c.author_id <> fp.player_id)
      and not exists(select from game_private.fiesta_final_votes v where v.match_id = p_match and v.category = p_category and v.voter_id = fp.player_id))
$$;

create or replace function game_private.fiesta_member(p_match uuid)
returns uuid language sql stable set search_path to '' as $$
  select p.id from game_private.fiesta_players fp join public.players p on p.id = fp.player_id
  where fp.match_id = p_match and p.user_id = auth.uid() and p.status = 'active'
$$;

create or replace function game_private.fiesta_open(p_room uuid)
returns uuid language sql stable set search_path to '' as $$
  select id from game_private.fiesta_matches where room_id = p_room and closed_at is null
$$;

-- ── RPC públicas ──────────────────────────────────────────────────────────────

-- p_kind: 'new' (desde la sala de espera), 'rematch' (otra Fiesta) o 'championship' (acumula estrellas).
create or replace function public.fiesta_start(p_room_id uuid, p_kind text default 'new')
returns uuid language plpgsql security definer set search_path to '' as $$
declare room public.rooms%rowtype; roster uuid[]; previous game_private.fiesta_matches%rowtype; new_id uuid;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into room from public.rooms where id = p_room_id and host_user_id = auth.uid()
    and host_seen_at > now() - interval '12 hours' for update;
  if not found then raise exception 'HOST_REQUIRED'; end if;
  if p_kind not in ('new','rematch','championship') then raise exception 'FIESTA_INVALID_KIND'; end if;
  select * into previous from game_private.fiesta_matches where room_id = room.id and closed_at is null for update;
  if found then
    if previous.phase <> 'finished' then raise exception 'FIESTA_ACTIVE'; end if;
    update game_private.fiesta_matches set closed_at = clock_timestamp() where id = previous.id;
  elsif room.status <> 'lobby' then
    raise exception 'FIESTA_ROOM_NOT_READY';
  end if;
  select array_agg(id order by joined_at, id) into roster from public.players
    where room_id = room.id and status = 'active' and user_id <> room.host_user_id
      and last_seen_at > clock_timestamp() - interval '90 seconds';
  if coalesce(cardinality(roster), 0) not between 4 and 8 then raise exception 'FIESTA_PLAYER_COUNT'; end if;
  insert into game_private.fiesta_matches(room_id, series_id, series_no, deadline)
    values (room.id,
      case when p_kind = 'championship' and previous.id is not null then previous.series_id else gen_random_uuid() end,
      case when p_kind = 'championship' and previous.id is not null then previous.series_no + 1 else 1 end,
      clock_timestamp() + interval '9 seconds')
    returning id into new_id;
  insert into game_private.fiesta_players(match_id, player_id, seat, display_name, character_id, accessory_id)
    select new_id, p.id, r.position, p.display_name, p.character_id, p.accessory_id
    from unnest(roster) with ordinality r(id, position) join public.players p on p.id = r.id;
  update public.games set is_current = false where room_id = room.id and is_current;
  update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = room.id;
  return new_id;
end $$;

create or replace function public.fiesta_tick(p_match uuid, p_version integer)
returns boolean language plpgsql security definer set search_path to '' as $$
declare m game_private.fiesta_matches%rowtype;
begin
  perform 1 from public.rooms r join game_private.fiesta_matches f on f.room_id = r.id
    where f.id = p_match and f.closed_at is null and r.host_user_id = auth.uid()
      and r.host_seen_at > now() - interval '12 hours' for update of r;
  if not found then raise exception 'FIESTA_ACCESS_DENIED'; end if;
  select * into m from game_private.fiesta_matches where id = p_match for update;
  if m.version <> p_version or m.phase = 'finished' or m.paused_remaining is not null then return false; end if;
  if m.phase <> 'playing' and m.deadline > clock_timestamp()
    and not (m.phase = 'final_vote' and not game_private.fiesta_voters_pending(m.id, m.final_categories[m.final_index + 1])) then
    return false;
  end if;
  return game_private.fiesta_advance(m.id);
end $$;

-- Control manual de respaldo del anfitrión: pausar, reanudar y avanzar.
create or replace function public.fiesta_command(p_match uuid, p_version integer, p_action text)
returns boolean language plpgsql security definer set search_path to '' as $$
declare m game_private.fiesta_matches%rowtype;
begin
  perform 1 from public.rooms r join game_private.fiesta_matches f on f.room_id = r.id
    where f.id = p_match and f.closed_at is null and r.host_user_id = auth.uid()
      and r.host_seen_at > now() - interval '12 hours' for update of r;
  if not found then raise exception 'FIESTA_ACCESS_DENIED'; end if;
  select * into m from game_private.fiesta_matches where id = p_match for update;
  if m.version <> p_version or m.phase in ('playing','finished') then return false; end if;
  if p_action = 'pause' and m.paused_remaining is null and m.deadline is not null then
    update game_private.fiesta_matches set paused_remaining = greatest(deadline - clock_timestamp(), interval '1 second'),
      deadline = null where id = m.id;
  elsif p_action = 'resume' and m.paused_remaining is not null then
    update game_private.fiesta_matches set deadline = clock_timestamp() + paused_remaining, paused_remaining = null where id = m.id;
  elsif p_action = 'advance' then
    return game_private.fiesta_advance(m.id);
  else
    return false;
  end if;
  return true;
end $$;

-- Intenciones de los móviles: soltar la bola y votar en la final.
create or replace function public.fiesta_send(p_match uuid, p_version integer, p_kind text, p_value text default null)
returns boolean language plpgsql security definer set search_path to '' as $$
declare m game_private.fiesta_matches%rowtype; me uuid; v_category text; cand game_private.fiesta_final_candidates%rowtype;
  prior uuid;
begin
  perform 1 from public.rooms r join game_private.fiesta_matches f on f.room_id = r.id
    where f.id = p_match and f.closed_at is null and r.host_seen_at > now() - interval '12 hours' for update of r;
  if not found then raise exception 'FIESTA_ACCESS_DENIED'; end if;
  select * into m from game_private.fiesta_matches where id = p_match for update;
  me := game_private.fiesta_member(m.id);
  if me is null then raise exception 'FIESTA_ACCESS_DENIED'; end if;
  if p_kind = 'drop' then
    if m.phase <> 'ball' then return m.version > p_version; end if;
    if (m.ball->>'dropper')::uuid is distinct from me then raise exception 'FIESTA_NOT_DROPPER'; end if;
    if m.version <> p_version then return false; end if;
    return game_private.fiesta_advance(m.id);
  elsif p_kind = 'vote' then
    v_category := m.final_categories[m.final_index + 1];
    select * into cand from game_private.fiesta_final_candidates
      where id = p_value::uuid and match_id = m.id and category = v_category;
    if not found then raise exception 'FIESTA_INVALID_VOTE'; end if;
    select candidate_id into prior from game_private.fiesta_final_votes where match_id = m.id and category = cand.category and voter_id = me;
    if found then
      if prior = cand.id then return true; end if;
      raise exception 'FIESTA_VOTE_LOCKED';
    end if;
    if m.phase <> 'final_vote' or m.deadline <= clock_timestamp() then raise exception 'FIESTA_VOTE_CLOSED'; end if;
    if cand.author_id = me then raise exception 'FIESTA_OWN_CANDIDATE'; end if;
    insert into game_private.fiesta_final_votes(match_id, category, voter_id, candidate_id) values (m.id, cand.category, me, cand.id);
    return true;
  end if;
  raise exception 'FIESTA_INVALID_KIND';
end $$;

-- Estado de la Fiesta abierta en la sala: completo para la TV y personal para cada móvil.
create or replace function public.fiesta_state(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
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
  latest := case when m.phase in ('final_intro','final_show','final_vote','final_reveal','podium','awards','finished') then 4
    else (select coalesce(max(stage_no), 0) from game_private.fiesta_stages where match_id = m.id and finished_at is not null) end;

  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'phase_started_at', m.phase_started_at, 'server_now', statement_timestamp(), 'paused', m.paused_remaining is not null,
    'stage_no', m.stage_no, 'series_no', m.series_no, 'me', me, 'host', host, 'double_pending', m.double_pending,
    'surprises', to_jsonb(m.surprises), 'parade_seconds', 5,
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
          and s.player_id = fp.player_id and s.stage_no = latest and latest <= 3),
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
        from unnest(array['respondelo','adivinalo','dibujalo','doble','rebote']) x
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
          'stars', coalesce((select s.stars from game_private.fiesta_stars s where s.match_id = m.id and s.stage_no = 4
            and s.category = c.category and s.player_id = c.author_id), 0)) else '{}'::jsonb end
        order by c.number) from game_private.fiesta_final_candidates c
        where c.match_id = m.id and c.category = v_category), '[]'::jsonb) end));
  end if;

  if m.phase in ('awards','finished') then
    result := result || jsonb_build_object('awards', coalesce((select jsonb_agg(jsonb_build_object('award', a.award,
      'players', a.players, 'value', a.value) order by array_position(array['picasso','engano','cerebrito','payaso','remontada','alma'], a.award))
      from (select award, jsonb_agg(player_id) as players, max(value) as value from game_private.fiesta_awards
        where match_id = m.id group by award) a), '[]'::jsonb));
  end if;
  return result;
end $$;

-- Conexión de los móviles entre minijuegos.
create or replace function game_private.fiesta_heartbeat(p_room uuid)
returns jsonb language plpgsql set search_path to '' as $$
declare member uuid;
begin
  if exists(select from public.players where room_id = p_room and user_id = auth.uid() and status = 'removed') then
    return game_private.fail('PLAYER_REMOVED', 'Has sido expulsado');
  end if;
  member := game_private.fiesta_member(game_private.fiesta_open(p_room));
  if member is null then return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta partida'); end if;
  update public.players set last_seen_at = clock_timestamp() where id = member;
  return game_private.done(jsonb_build_object('player_status', 'active', 'server_time', clock_timestamp()));
end $$;

CREATE OR REPLACE FUNCTION public.heartbeat_player(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; member uuid;
begin
 select * into room from public.rooms where id=p_room_id for update;
 if room.active_mode = 'fiesta' and room.status = 'playing' and room.host_seen_at >= now()-interval '12 hours' then
   return game_private.fiesta_heartbeat(p_room_id);
 end if;
 if room.active_mode is distinct from 'dibujalo' then
   return game_private.heartbeat_player_before_draw(p_room_id);
 end if;
 if room.status not in ('playing','finished') or room.host_seen_at<now()-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','La sala está cerrada');
 end if;
 if exists(select from public.players where room_id=room.id and user_id=auth.uid() and status='removed') then
   return game_private.fail('PLAYER_REMOVED','Has sido expulsado');
 end if;
 member:=game_private.draw_member((select id from game_private.draw_matches
    where room_id=room.id order by created_at desc,id desc limit 1));
 if member is null then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
 update public.players set last_seen_at=clock_timestamp() where id=member;
 return game_private.done(jsonb_build_object('player_status','active','server_time',clock_timestamp()));
end $function$;

-- Salida al terminar: volver a la sala de espera o cerrar la sesión.
create or replace function public.fiesta_leave(p_room_id uuid, p_match uuid, p_close boolean)
returns boolean language plpgsql security definer set search_path to '' as $$
begin
  update game_private.fiesta_matches f set closed_at = clock_timestamp()
  from public.rooms r
  where f.id = p_match and f.room_id = r.id and r.id = p_room_id and r.host_user_id = auth.uid()
    and f.closed_at is null and f.phase = 'finished' and r.host_seen_at > now() - interval '12 hours';
  if not found then raise exception 'FIESTA_ACCESS_DENIED'; end if;
  update public.rooms set status = case when p_close then 'closed' else 'lobby' end,
    closed_at = case when p_close then clock_timestamp() end, updated_at = clock_timestamp()
  where id = p_room_id;
  return true;
end $$;

revoke all on function game_private.fiesta_slot(text), game_private.fiesta_scale(integer),
  game_private.fiesta_ranking(uuid,integer), game_private.fiesta_duration(uuid,text),
  game_private.fiesta_stage_scores(uuid), game_private.fiesta_stage_finished(uuid),
  game_private.fiesta_award_stage(uuid,integer), game_private.fiesta_quiz_text(text,text[],text,jsonb),
  game_private.fiesta_build_final(uuid), game_private.fiesta_award_category(uuid,text),
  game_private.fiesta_build_awards(uuid), game_private.fiesta_launch(uuid),
  game_private.fiesta_draw_ball(game_private.fiesta_matches), game_private.fiesta_advance(uuid),
  game_private.fiesta_voters_pending(uuid,text), game_private.fiesta_member(uuid), game_private.fiesta_open(uuid),
  game_private.fiesta_heartbeat(uuid) from public, anon, authenticated;
revoke all on function public.fiesta_start(uuid,text), public.fiesta_tick(uuid,integer),
  public.fiesta_command(uuid,integer,text), public.fiesta_send(uuid,integer,text,text),
  public.fiesta_state(uuid), public.fiesta_leave(uuid,uuid,boolean) from public, anon;
grant execute on function public.fiesta_start(uuid,text), public.fiesta_tick(uuid,integer),
  public.fiesta_command(uuid,integer,text), public.fiesta_send(uuid,integer,text,text),
  public.fiesta_state(uuid), public.fiesta_leave(uuid,uuid,boolean) to authenticated;

-- Recuperación del móvil entre minijuegos (durante un minijuego recupera su propio modo).
create or replace function public.fiesta_recover(p_code text)
returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('room', jsonb_build_object('id', r.id, 'code', r.code, 'status', r.status, 'character_selection', true),
    'player', jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_id', p.avatar_id,
      'character_id', p.character_id, 'accessory_id', p.accessory_id, 'status', p.status))
  from public.rooms r
  join public.players p on p.room_id = r.id and p.user_id = auth.uid() and p.status = 'active'
  join game_private.fiesta_matches f on f.room_id = r.id and f.closed_at is null
  join game_private.fiesta_players fp on fp.match_id = f.id and fp.player_id = p.id
  where r.code = p_code and r.active_mode = 'fiesta' and r.status = 'playing' and r.host_seen_at > now() - interval '12 hours'
$$;
revoke all on function public.fiesta_recover(text) from public, anon;
grant execute on function public.fiesta_recover(text) to authenticated;
