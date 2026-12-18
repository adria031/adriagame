-- Mentiroso (sustituye a Dibújalo): datos curiosos verdaderos con un hueco. Cada jugador inventa en el móvil una
-- mentira creíble para rellenar el hueco de SU pregunta, y luego en la tele se votan las preguntas una a una.
-- · 2 rondas; la segunda vale doble. En cada ronda los jugadores se reparten en grupos (unos 4 grupos, ~25 % cada uno,
--   como mucho 3 personas por grupo; con muchos jugadores, más grupos). Cada grupo tiene su propia pregunta.
-- · Quien escribe una pregunta ve la respuesta verdadera (para no escribirla) y no vota esa pregunta.
-- · En la tele, siempre 4 opciones: la verdad, las mentiras del grupo y mentiras de la casa hasta completar.
-- · Al salir las opciones hay 2 s para leer (no se puede votar); después, 20 s de cuenta atrás.
-- · Encontrar la verdad: de 1000 (al empezar la cuenta atrás) a 500 (al acabar).
-- · Cada persona que cae en tu mentira: +500.
-- · Si alguien escribe la verdad sin querer, se le avisa para que invente otra cosa.

alter table public.rooms drop constraint rooms_active_mode_check,
  add constraint rooms_active_mode_check check (active_mode in ('adivinalo','respondelo','dibujalo','mentiroso','fiesta'));

create table game_private.lie_matches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  phase text not null check (phase in ('intro','write','vote','reveal','scores','finished')),
  version integer not null default 1,
  question_number smallint not null default 1 check (question_number between 1 and 60),
  question_count smallint not null check (question_count between 1 and 60),
  round_number smallint not null default 1 check (round_number between 1 and 3),
  round_count smallint not null default 2 check (round_count between 1 and 3),
  deadline timestamptz,
  timings jsonb not null,
  fiesta_stage uuid,
  created_at timestamptz not null default clock_timestamp(),
  finished_at timestamptz
);
create index lie_matches_room on game_private.lie_matches(room_id, created_at desc);

create table game_private.lie_players (
  match_id uuid not null references game_private.lie_matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  seat integer not null,
  display_name text not null,
  character_id text,
  accessory_id text,
  points integer not null default 0,
  primary key (match_id, player_id)
);

create table game_private.lie_rounds (
  match_id uuid not null references game_private.lie_matches(id) on delete cascade,
  number smallint not null,
  round smallint not null,
  authors uuid[] not null,
  question_id bigint not null references game_private.lie_questions(id),
  prompt text not null,
  answer text not null,
  accepted text[] not null,
  house_lies text[] not null,
  primary key (match_id, number)
);

create table game_private.lie_lies (
  match_id uuid not null,
  number smallint not null,
  player_id uuid not null,
  body text not null check (char_length(body) between 1 and 40),
  sent_at timestamptz not null default clock_timestamp(),
  primary key (match_id, number, player_id),
  foreign key (match_id, number) references game_private.lie_rounds(match_id, number) on delete cascade
);

create table game_private.lie_options (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null,
  number smallint not null,
  slot smallint not null,
  body text not null,
  truth boolean not null default false,
  house boolean not null default false,
  authors uuid[] not null default '{}',
  unique (match_id, number, slot),
  foreign key (match_id, number) references game_private.lie_rounds(match_id, number) on delete cascade
);

create table game_private.lie_votes (
  match_id uuid not null,
  number smallint not null,
  player_id uuid not null,
  option_id uuid not null references game_private.lie_options(id) on delete cascade,
  voted_at timestamptz not null default clock_timestamp(),
  primary key (match_id, number, player_id),
  foreign key (match_id, number) references game_private.lie_rounds(match_id, number) on delete cascade
);

create table game_private.lie_awards (
  match_id uuid not null,
  number smallint not null,
  player_id uuid not null,
  reason text not null check (reason in ('truth','fooled')),
  quantity integer not null default 1,
  points integer not null,
  primary key (match_id, number, player_id, reason),
  foreign key (match_id, number) references game_private.lie_rounds(match_id, number) on delete cascade
);

alter table game_private.lie_matches enable row level security;
alter table game_private.lie_players enable row level security;
alter table game_private.lie_rounds enable row level security;
alter table game_private.lie_lies enable row level security;
alter table game_private.lie_options enable row level security;
alter table game_private.lie_votes enable row level security;
alter table game_private.lie_awards enable row level security;
revoke all on game_private.lie_matches, game_private.lie_players, game_private.lie_rounds, game_private.lie_lies,
  game_private.lie_options, game_private.lie_votes, game_private.lie_awards from public, anon, authenticated;

create or replace function game_private.lie_default_timings()
returns jsonb language sql immutable set search_path to '' as $$
  select '{"intro":4,"write":45,"read":2,"vote":20,"reveal":8,"scores":10}'::jsonb
$$;

-- ¿El texto dice la verdad? Se compara con la respuesta y sus otras formas, perdonando tildes y una errata por palabra.
create or replace function game_private.lie_is_truth(p_match uuid, p_number smallint, p_text text)
returns boolean language sql stable set search_path to '' as $$
  select exists(select from game_private.lie_rounds r cross join lateral unnest(array[r.answer] || r.accepted) a
    where r.match_id = p_match and r.number = p_number
      and (game_private.draw_normalize(a) = game_private.draw_normalize(p_text) or game_private.draw_guess_match(p_text, a)))
$$;

create or replace function game_private.lie_member(p_match uuid)
returns uuid language sql stable set search_path to '' as $$
  select p.id from game_private.lie_players l join public.players p on p.id = l.player_id
  where l.match_id = p_match and p.user_id = auth.uid() and p.status = 'active'
$$;

-- Reparto en grupos: unos 4 grupos (~25 % de los jugadores cada uno) y como mucho 3 personas por grupo.
create or replace function game_private.lie_group_count(p_players integer)
returns integer language sql immutable set search_path to '' as $$
  select greatest(least(4, p_players), ceil(p_players / 3.0)::integer)
$$;

-- Crea la partida: 2 rondas; en cada una, una pregunta por grupo (primero las que esta sala aún no ha jugado).
create or replace function game_private.lie_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare new_match uuid; roster integer := cardinality(p_roster); timings jsonb := game_private.lie_default_timings();
  groups integer; rounds constant integer := 2; total integer;
begin
  if roster < 3 or (select count(distinct id) from unnest(p_roster) id) <> roster
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> roster then
    raise exception 'LIE_INVALID_CONFIGURATION';
  end if;
  groups := game_private.lie_group_count(roster);
  total := groups * rounds;
  insert into game_private.lie_matches(room_id, phase, deadline, timings, fiesta_stage, question_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage, total, rounds)
  returning id into new_match;
  insert into game_private.lie_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);
  insert into game_private.lie_rounds(match_id, number, round, authors, question_id, prompt, answer, accepted, house_lies)
  select new_match, chosen.n::smallint, ((chosen.n - 1) / groups + 1)::smallint,
    -- Cada ronda se baraja de nuevo: los grupos cambian de una ronda a otra.
    (select array_agg(g.id order by g.k) from (
      select x.id, row_number() over (order by md5(x.id::text || new_match::text || ((chosen.n - 1) / groups)::text)) as k
      from unnest(p_roster) x(id)) g where (g.k - 1) % groups = (chosen.n - 1) % groups),
    chosen.id, chosen.prompt, chosen.answer, chosen.accepted, chosen.house_lies
  from (
    select q.*, row_number() over (order by used, r) as n from (
      select q.*, random() as r, exists(select from game_private.lie_rounds lr join game_private.lie_matches lm on lm.id = lr.match_id
        where lm.room_id = p_room and lr.question_id = q.id) as used
      from game_private.lie_questions q where q.active
    ) q order by used, r limit total
  ) chosen;
  if (select count(*) from game_private.lie_rounds where match_id = new_match) < total then
    raise exception 'LIE_NOT_ENOUGH_QUESTIONS';
  end if;
  update public.rooms set active_mode = 'mentiroso', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

-- Opciones de una pregunta: siempre 4. La verdad, las mentiras de su grupo (las iguales se juntan; como mucho 3)
-- y mentiras de la casa hasta completar.
create or replace function game_private.lie_prepare(p_match uuid, p_number smallint)
returns void language sql set search_path to '' as $function$
  with players as (
    select (array_agg(l.body order by l.sent_at))[1] as body, array_agg(l.player_id order by l.sent_at) as authors, min(l.sent_at) as first
    from game_private.lie_lies l
    where l.match_id = p_match and l.number = p_number
      and not game_private.lie_is_truth(p_match, p_number, l.body)
    group by game_private.draw_normalize(l.body)
  ), chosen as (
    select body, authors from players order by first limit 3
  ), house as (
    select h.body from game_private.lie_rounds r cross join lateral unnest(r.house_lies) h(body)
    where r.match_id = p_match and r.number = p_number
      and not exists(select from chosen c where game_private.draw_normalize(c.body) = game_private.draw_normalize(h.body))
    order by random()
    limit greatest(0, 3 - (select count(*) from chosen))
  ), options as (
    select r.answer as body, true as truth, false as house, '{}'::uuid[] as authors
      from game_private.lie_rounds r where r.match_id = p_match and r.number = p_number
    union all select body, false, false, authors from chosen
    union all select body, false, true, '{}'::uuid[] from house
  )
  insert into game_private.lie_options(match_id, number, slot, body, truth, house, authors)
  select p_match, p_number, row_number() over (order by random()), body, truth, house, authors from options
  where not exists(select from game_private.lie_options x where x.match_id = p_match and x.number = p_number)
$function$;

-- Puntos de una pregunta (la última ronda vale doble). Se llama al cerrar la votación, con el plazo aún de la votación.
create or replace function game_private.lie_score(p_match uuid, p_number smallint)
returns void language sql set search_path to '' as $function$
  with game as (
    select deadline, (timings->>'vote')::numeric as seconds,
      case when round_number = round_count then 2 else 1 end as factor
    from game_private.lie_matches where id = p_match
  ), truth as (
    select v.player_id,
      (500 + round(500 * greatest(0, least(1, extract(epoch from (g.deadline - v.voted_at)) / g.seconds))))::integer * g.factor as points
    from game_private.lie_votes v join game_private.lie_options o on o.id = v.option_id cross join game g
    where v.match_id = p_match and v.number = p_number and o.truth
  ), fooled as (
    select a.author, count(*)::integer as victims
    from game_private.lie_votes v join game_private.lie_options o on o.id = v.option_id
    cross join lateral unnest(o.authors) a(author)
    where v.match_id = p_match and v.number = p_number and not o.truth and a.author <> v.player_id
    group by a.author
  ), events as (
    select player_id, 'truth' as reason, 1 as quantity, points from truth
    union all select f.author, 'fooled', f.victims, f.victims * 500 * g.factor from fooled f cross join game g
  )
  insert into game_private.lie_awards(match_id, number, player_id, reason, quantity, points)
  select p_match, p_number, player_id, reason, quantity, points from events
  on conflict do nothing
$function$;

-- Los que pueden votar (todos los jugadores activos menos el grupo de la pregunta) ya han votado.
create or replace function game_private.lie_all_voted(p_match uuid, p_number smallint)
returns boolean language sql stable set search_path to '' as $$
  select not exists(select from game_private.lie_players lp join public.players p on p.id = lp.player_id and p.status = 'active'
    join game_private.lie_rounds r on r.match_id = lp.match_id and r.number = p_number
    where lp.match_id = p_match and not lp.player_id = any(r.authors)
      and not exists(select from game_private.lie_votes v where v.match_id = p_match and v.number = p_number and v.player_id = lp.player_id))
$$;

-- Todos los jugadores activos de la ronda han escrito la mentira de su pregunta.
create or replace function game_private.lie_all_written(p_match uuid, p_round smallint)
returns boolean language sql stable set search_path to '' as $$
  select not exists(select from game_private.lie_rounds r cross join lateral unnest(r.authors) a(player_id)
    join public.players p on p.id = a.player_id and p.status = 'active'
    where r.match_id = p_match and r.round = p_round
      and not exists(select from game_private.lie_lies l where l.match_id = p_match and l.number = r.number and l.player_id = a.player_id))
$$;

-- La tele hace avanzar la partida cuando vence el plazo (o antes, si ya han escrito o votado todos).
create or replace function public.lie_tick(p_match uuid, p_version integer)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare m game_private.lie_matches%rowtype; next_phase text; seconds float8; fooled integer; round_last smallint; q smallint;
begin
  perform 1 from public.rooms r join game_private.lie_matches d on d.room_id = r.id
  where d.id = p_match and r.host_user_id = auth.uid() and r.status = 'playing' and r.active_mode = 'mentiroso'
    and r.host_seen_at > now() - interval '12 hours' for update of r;
  if not found then raise exception 'LIE_ACCESS_DENIED'; end if;
  select * into m from game_private.lie_matches where id = p_match for update;
  if m.version <> p_version or m.phase = 'finished' then return false; end if;
  if m.deadline > clock_timestamp()
    and not (m.phase = 'write' and game_private.lie_all_written(m.id, m.round_number))
    and not (m.phase = 'vote' and game_private.lie_all_voted(m.id, m.question_number)) then
    return false;
  end if;
  select max(number) into round_last from game_private.lie_rounds where match_id = m.id and round = m.round_number;
  case m.phase
  when 'intro' then next_phase := 'write';
  when 'write' then
    for q in select number from game_private.lie_rounds where match_id = m.id and round = m.round_number order by number loop
      perform game_private.lie_prepare(m.id, q);
    end loop;
    next_phase := 'vote';
  when 'vote' then
    perform game_private.lie_score(m.id, m.question_number);
    update game_private.lie_players lp set points = coalesce((select sum(a.points) from game_private.lie_awards a
      where a.match_id = lp.match_id and a.player_id = lp.player_id), 0) where lp.match_id = m.id;
    next_phase := 'reveal';
  when 'reveal' then
    if m.question_number >= round_last then next_phase := 'scores';
    else m.question_number := m.question_number + 1; next_phase := 'vote';
    end if;
  when 'scores' then
    if m.round_number < m.round_count then
      m.round_number := m.round_number + 1; m.question_number := m.question_number + 1; next_phase := 'write';
    else
      next_phase := 'finished';
      update public.rooms set status = 'finished', updated_at = clock_timestamp() where id = m.room_id;
    end if;
  else return false;
  end case;
  -- La revelación dura más cuanto más mentiras han engañado a alguien (se van destapando una a una).
  select count(*) into fooled from game_private.lie_options o where o.match_id = m.id and o.number = m.question_number
    and not o.truth and exists(select from game_private.lie_votes v where v.option_id = o.id);
  seconds := case next_phase
    when 'finished' then null
    when 'vote' then (m.timings->>'read')::float8 + (m.timings->>'vote')::float8
    when 'reveal' then (m.timings->>'reveal')::float8 + least(fooled, 3) * 2.5
    else (m.timings->>next_phase)::float8 end;
  update game_private.lie_matches set phase = next_phase, question_number = m.question_number, round_number = m.round_number,
    version = version + 1,
    deadline = case when seconds is null then null else clock_timestamp() + make_interval(secs => seconds) end,
    finished_at = case when next_phase = 'finished' then clock_timestamp() end
  where id = m.id;
  return true;
end $function$;

-- Envíos desde el móvil: la mentira para su pregunta (fase de escribir) y el voto (fase de votar, pasados los 2 s
-- de lectura y solo en las preguntas de otros grupos).
create or replace function public.lie_send(p_match uuid, p_version integer, p_kind text, p_value jsonb)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare m game_private.lie_matches%rowtype; player uuid; chosen game_private.lie_options%rowtype; text_value text; mine smallint;
begin
  perform 1 from public.rooms r join game_private.lie_matches d on d.room_id = r.id
  where d.id = p_match and r.active_mode = 'mentiroso' and r.status = 'playing' and r.host_seen_at > now() - interval '12 hours'
  for update of r;
  if not found then raise exception 'LIE_ROOM_NOT_READY'; end if;
  select * into m from game_private.lie_matches where id = p_match for update;
  player := game_private.lie_member(p_match);
  if player is null then raise exception 'LIE_ACCESS_DENIED'; end if;
  if m.version <> p_version or m.deadline <= clock_timestamp() then raise exception 'LIE_OUTSIDE_WINDOW'; end if;
  if p_kind = 'lie' and m.phase = 'write' then
    text_value := btrim(regexp_replace(coalesce(p_value #>> '{}', ''), '\s+', ' ', 'g'));
    if char_length(text_value) not between 1 and 40 then raise exception 'LIE_INVALID_TEXT'; end if;
    select number into mine from game_private.lie_rounds where match_id = m.id and round = m.round_number and player = any(authors);
    if mine is null then raise exception 'LIE_NO_QUESTION'; end if;
    if game_private.lie_is_truth(m.id, mine, text_value) then raise exception 'LIE_IS_TRUTH'; end if;
    insert into game_private.lie_lies(match_id, number, player_id, body) values (m.id, mine, player, text_value)
    on conflict (match_id, number, player_id) do update set body = excluded.body, sent_at = clock_timestamp();
  elsif p_kind = 'vote' and m.phase = 'vote' then
    if clock_timestamp() < m.deadline - make_interval(secs => (m.timings->>'vote')::float8 + 0.3) then
      raise exception 'LIE_VOTE_NOT_OPEN';
    end if;
    if exists(select from game_private.lie_rounds where match_id = m.id and number = m.question_number and player = any(authors)) then
      raise exception 'LIE_OWN_QUESTION';
    end if;
    select * into chosen from game_private.lie_options
      where id = (p_value #>> '{}')::uuid and match_id = m.id and number = m.question_number;
    if not found then raise exception 'LIE_INVALID_OPTION'; end if;
    if player = any(chosen.authors) then raise exception 'LIE_OWN_VOTE'; end if;
    insert into game_private.lie_votes(match_id, number, player_id, option_id) values (m.id, m.question_number, player, chosen.id)
    on conflict do nothing;
    if not found then raise exception 'LIE_ALREADY_VOTED'; end if;
  else raise exception 'LIE_INVALID_REQUEST';
  end if;
  return true;
end $function$;

-- Estado para la tele y los móviles. La verdad y los autores no se envían hasta la revelación; solo el grupo
-- que escribe una pregunta ve su respuesta verdadera, para no escribirla.
create or replace function public.lie_state(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare room public.rooms%rowtype; m game_private.lie_matches%rowtype; r game_private.lie_rounds%rowtype; own game_private.lie_rounds%rowtype;
  player uuid; host boolean; result jsonb; shown boolean;
begin
  select * into room from public.rooms where id = p_room_id and active_mode = 'mentiroso' and status in ('playing','finished')
    and host_seen_at > now() - interval '12 hours';
  if not found or auth.uid() is null then return null; end if;
  select * into m from game_private.lie_matches where room_id = room.id order by created_at desc, id desc limit 1;
  if not found then return null; end if;
  host := room.host_user_id = auth.uid();
  player := game_private.lie_member(m.id);
  if not host and player is null then return null; end if;
  select * into r from game_private.lie_rounds where match_id = m.id and number = m.question_number;
  shown := m.phase = 'reveal';
  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'server_now', statement_timestamp(), 'me', player,
    'number', m.question_number, 'count', m.question_count, 'round', m.round_number, 'rounds', m.round_count,
    'round_first', (select min(number) from game_private.lie_rounds where match_id = m.id and round = m.round_number),
    'round_last', (select max(number) from game_private.lie_rounds where match_id = m.id and round = m.round_number),
    'last', m.round_number = m.round_count,
    'vote_seconds', (m.timings->>'vote')::numeric, 'read_seconds', (m.timings->>'read')::numeric,
    'players', (select jsonb_agg(jsonb_build_object('player_id', lp.player_id, 'display_name', lp.display_name,
        'character_id', lp.character_id, 'accessory_id', lp.accessory_id, 'points', lp.points,
        'author', m.phase in ('vote','reveal') and lp.player_id = any(r.authors),
        'sent', case when m.phase = 'write' then exists(select from game_private.lie_lies l join game_private.lie_rounds x
                       on x.match_id = l.match_id and x.number = l.number and x.round = m.round_number
                       where l.match_id = m.id and l.player_id = lp.player_id)
                     when m.phase = 'vote' then exists(select from game_private.lie_votes v where v.match_id = m.id and v.number = m.question_number and v.player_id = lp.player_id)
                     else false end) order by lp.seat)
      from game_private.lie_players lp where lp.match_id = m.id));
  if m.phase = 'write' and player is not null then
    select * into own from game_private.lie_rounds where match_id = m.id and round = m.round_number and player = any(authors);
    if found then
      result := result || jsonb_build_object('prompt', own.prompt, 'answer', own.answer, 'my_lie', (select body from game_private.lie_lies
        where match_id = m.id and number = own.number and player_id = player));
    end if;
  end if;
  if m.phase in ('vote','reveal') then
    result := result || jsonb_build_object('prompt', r.prompt,
      'excluded', player = any(r.authors),
      'voted', exists(select from game_private.lie_votes where match_id = m.id and number = m.question_number and player_id = player),
      'options', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'slot', o.slot, 'text', o.body,
          'mine', coalesce(player = any(o.authors), false)) ||
        case when shown then jsonb_build_object('truth', o.truth, 'house', o.house, 'authors', to_jsonb(o.authors),
          'voters', coalesce((select jsonb_agg(v.player_id order by v.voted_at) from game_private.lie_votes v where v.option_id = o.id), '[]'::jsonb))
        else '{}'::jsonb end order by o.slot), '[]'::jsonb)
        from game_private.lie_options o where o.match_id = m.id and o.number = m.question_number));
  end if;
  if shown then
    result := result || jsonb_build_object('answer', r.answer, 'awards', coalesce((select jsonb_agg(jsonb_build_object(
        'player_id', a.player_id, 'reason', a.reason, 'quantity', a.quantity, 'points', a.points))
      from game_private.lie_awards a where a.match_id = m.id and a.number = m.question_number
        and (host or a.player_id = player)), '[]'::jsonb));
  end if;
  if m.phase in ('scores','finished') then
    result := result || jsonb_build_object('ranking', (select jsonb_agg(to_jsonb(d) order by rank, player_id) from (
      select player_id, display_name, character_id, accessory_id, points, rank() over (order by points desc) as rank
      from game_private.lie_players where match_id = m.id) d));
    if host and m.phase = 'finished' then
      result := result || jsonb_build_object('championship', (select jsonb_agg(to_jsonb(d) order by rank, player_id) from (
        select player_id, max(display_name) as display_name, sum(points) as points, rank() over (order by sum(points) desc) as rank
        from game_private.lie_players lp join game_private.lie_matches g on g.id = lp.match_id
        where g.room_id = room.id and g.finished_at is not null group by player_id) d));
    end if;
  end if;
  return result;
end $function$;

-- Empezar Mentiroso suelto desde la sala (o la revancha al terminar).
create or replace function public.lie_start(p_room_id uuid)
returns uuid language plpgsql security definer set search_path to '' as $function$
declare room public.rooms%rowtype; roster uuid[];
begin
  select * into room from public.rooms where id = p_room_id and host_user_id = auth.uid()
    and host_seen_at > now() - interval '12 hours' for update;
  if not found or not (room.status = 'lobby' or (room.status = 'finished' and room.active_mode = 'mentiroso')) then
    raise exception 'LIE_ROOM_NOT_READY';
  end if;
  select array_agg(id order by random()) into roster from public.players
  where room_id = room.id and status = 'active' and last_seen_at > clock_timestamp() - interval '90 seconds';
  if coalesce(cardinality(roster), 0) < 3 then raise exception 'LIE_PLAYER_COUNT'; end if;
  return game_private.lie_launch(room.id, roster, null);
end $function$;

-- Volver a la sala (o cerrarla) al terminar.
create or replace function public.lie_leave(p_room_id uuid, p_match uuid, p_close boolean)
returns boolean language plpgsql security definer set search_path to '' as $function$
begin
  update public.rooms r set status = case when p_close then 'closed' else 'lobby' end,
    closed_at = case when p_close then clock_timestamp() end, updated_at = clock_timestamp()
  where r.id = p_room_id and r.host_user_id = auth.uid() and r.active_mode = 'mentiroso' and r.status = 'finished'
    and r.host_seen_at > now() - interval '12 hours'
    and p_match = (select id from game_private.lie_matches where room_id = r.id order by created_at desc, id desc limit 1);
  if not found then raise exception 'LIE_ACCESS_DENIED'; end if;
  return true;
end $function$;

-- Recuperar el móvil (recarga de la página) durante una partida de Mentiroso.
create or replace function public.lie_recover(p_code text)
returns jsonb language sql stable security definer set search_path to '' as $function$
  select jsonb_build_object('room', jsonb_build_object('id', r.id, 'code', r.code, 'status', r.status, 'character_selection', true),
    'player', jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_id', p.avatar_id, 'character_id', p.character_id,
      'accessory_id', p.accessory_id, 'status', p.status))
  from public.rooms r join public.players p on p.room_id = r.id and p.user_id = auth.uid() and p.status = 'active'
  where r.code = p_code and r.active_mode = 'mentiroso' and r.status in ('playing','finished')
    and r.host_seen_at > now() - interval '12 hours'
    and exists(select from game_private.lie_players lp where lp.player_id = p.id
      and lp.match_id = (select id from game_private.lie_matches where room_id = r.id order by created_at desc, id desc limit 1))
$function$;

revoke all on function game_private.lie_default_timings(), game_private.lie_group_count(integer), game_private.lie_is_truth(uuid,smallint,text),
  game_private.lie_member(uuid), game_private.lie_launch(uuid,uuid[],uuid), game_private.lie_prepare(uuid,smallint),
  game_private.lie_score(uuid,smallint), game_private.lie_all_voted(uuid,smallint), game_private.lie_all_written(uuid,smallint)
  from public, anon, authenticated;
revoke all on function public.lie_tick(uuid,integer), public.lie_send(uuid,integer,text,jsonb), public.lie_state(uuid),
  public.lie_start(uuid), public.lie_leave(uuid,uuid,boolean), public.lie_recover(text) from public, anon;
grant execute on function public.lie_tick(uuid,integer), public.lie_send(uuid,integer,text,jsonb), public.lie_state(uuid),
  public.lie_start(uuid), public.lie_leave(uuid,uuid,boolean), public.lie_recover(text) to authenticated;
