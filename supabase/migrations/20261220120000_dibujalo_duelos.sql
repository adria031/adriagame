-- Nuevo Dibújalo: duelos de dibujo 1 contra 1 (sustituye al de «adivina el dibujo»; el motor anterior se queda
-- en la base de datos sin usar, con sus partidas antiguas).
-- · Por parejas, los dos dibujan lo mismo (una palabra del banco: personas, animales, objetos…), 60 s.
-- · En la tele se enfrentan los dos dibujos y votan los demás el que más les gusta. Los autores no votan.
-- · Siempre 1 contra 1: con número impar de jugadores, uno (distinto en cada ronda) dibuja dos veces y ese
--   reparto tiene 90 s para dibujar.
-- · Puntos por porcentaje de votos, como en Respóndelo: 1000 × votos propios / votos del duelo, +250 si te
--   llevas todos los votos (con al menos 2 votantes). 2 rondas; la segunda vale doble.
-- · Sin máximo de jugadores (mínimo 3, para que siempre haya quien vote).

create table game_private.sketch_matches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  phase text not null check (phase in ('intro','draw','vote','reveal','scores','finished')),
  version integer not null default 1,
  round_number smallint not null default 1 check (round_number between 1 and 2),
  round_count smallint not null default 2 check (round_count between 1 and 2),
  duel_number integer not null default 1 check (duel_number >= 1),
  duel_count integer not null check (duel_count >= 1),
  deadline timestamptz,
  timings jsonb not null,
  fiesta_stage uuid,
  created_at timestamptz not null default clock_timestamp(),
  finished_at timestamptz
);
create index sketch_matches_room on game_private.sketch_matches(room_id, created_at desc);

create table game_private.sketch_players (
  match_id uuid not null references game_private.sketch_matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  seat integer not null,
  display_name text not null,
  character_id text,
  accessory_id text,
  points integer not null default 0,
  primary key (match_id, player_id)
);

create table game_private.sketch_duels (
  match_id uuid not null references game_private.sketch_matches(id) on delete cascade,
  number integer not null,
  round smallint not null,
  item_id bigint not null references game_private.draw_items(id),
  word text not null,
  category text not null,
  player_a uuid not null,
  player_b uuid not null check (player_b <> player_a),
  primary key (match_id, number)
);

create table game_private.sketch_drawings (
  match_id uuid not null,
  number integer not null,
  side text not null check (side in ('A','B')),
  player_id uuid not null,
  draft jsonb,
  draft_revision bigint not null default 0,
  body jsonb,
  confirmed_at timestamptz,
  primary key (match_id, number, side),
  foreign key (match_id, number) references game_private.sketch_duels(match_id, number) on delete cascade
);

create table game_private.sketch_votes (
  match_id uuid not null,
  number integer not null,
  player_id uuid not null,
  side text not null check (side in ('A','B')),
  voted_at timestamptz not null default clock_timestamp(),
  primary key (match_id, number, player_id),
  foreign key (match_id, number) references game_private.sketch_duels(match_id, number) on delete cascade
);

create table game_private.sketch_awards (
  match_id uuid not null,
  number integer not null,
  player_id uuid not null,
  reason text not null check (reason in ('votes','sweep')),
  quantity integer not null default 0,
  points integer not null,
  primary key (match_id, number, player_id, reason),
  foreign key (match_id, number) references game_private.sketch_duels(match_id, number) on delete cascade
);

alter table game_private.sketch_matches enable row level security;
alter table game_private.sketch_players enable row level security;
alter table game_private.sketch_duels enable row level security;
alter table game_private.sketch_drawings enable row level security;
alter table game_private.sketch_votes enable row level security;
alter table game_private.sketch_awards enable row level security;
revoke all on game_private.sketch_matches, game_private.sketch_players, game_private.sketch_duels,
  game_private.sketch_drawings, game_private.sketch_votes, game_private.sketch_awards from public, anon, authenticated;

create or replace function game_private.sketch_default_timings()
returns jsonb language sql immutable set search_path to '' as $$
  select '{"intro":4,"draw":60,"draw_double":90,"vote":15,"reveal":7,"scores":10}'::jsonb
$$;

create or replace function game_private.sketch_member(p_match uuid)
returns uuid language sql stable set search_path to '' as $$
  select p.id from game_private.sketch_players s join public.players p on p.id = s.player_id
  where s.match_id = p_match and p.user_id = auth.uid() and p.status = 'active'
$$;

-- Crea la partida: en cada ronda los jugadores se barajan y se emparejan; con número impar, el último dibuja
-- contra el primero de la lista (que dibuja dos veces). Las palabras, primero las que esta sala no ha dibujado.
create or replace function game_private.sketch_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare new_match uuid; n integer := cardinality(p_roster); timings jsonb := game_private.sketch_default_timings();
  per_round integer; rounds constant integer := 2;
begin
  if n < 3 or (select count(distinct id) from unnest(p_roster) id) <> n
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> n then
    raise exception 'SKETCH_INVALID_CONFIGURATION';
  end if;
  per_round := (n + 1) / 2;
  insert into game_private.sketch_matches(room_id, phase, deadline, timings, fiesta_stage, duel_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage,
    per_round * rounds, rounds)
  returning id into new_match;
  insert into game_private.sketch_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);

  with shuffled as (
    select r.round, x.id, row_number() over (partition by r.round order by md5(x.id::text || new_match::text || r.round::text)) as k
    from generate_series(1, rounds) r(round) cross join unnest(p_roster) x(id)
  ), pairs as (
    select a.round, (a.k + 1) / 2 as pair, a.id as player_a,
      coalesce(b.id, (select f.id from shuffled f where f.round = a.round and f.k = 1)) as player_b
    from shuffled a left join shuffled b on b.round = a.round and b.k = a.k + 1
    where a.k % 2 = 1
  ), words as (
    select i.*, row_number() over (order by used, rnd) as w from (
      select i.*, random() as rnd, exists(select from game_private.sketch_duels d join game_private.sketch_matches m on m.id = d.match_id
        where m.room_id = p_room and d.item_id = i.id) as used
      from game_private.draw_items i where i.active
    ) i
  )
  insert into game_private.sketch_duels(match_id, number, round, item_id, word, category, player_a, player_b)
  select new_match, ((p.round - 1) * per_round + p.pair)::integer, p.round, w.id, w.answer, w.category, p.player_a, p.player_b
  from pairs p join words w on w.w = (p.round - 1) * per_round + p.pair;

  if (select count(*) from game_private.sketch_duels where match_id = new_match) < per_round * rounds then
    raise exception 'SKETCH_NOT_ENOUGH_WORDS';
  end if;
  insert into game_private.sketch_drawings(match_id, number, side, player_id)
  select match_id, number, 'A', player_a from game_private.sketch_duels where match_id = new_match
  union all select match_id, number, 'B', player_b from game_private.sketch_duels where match_id = new_match;
  update public.rooms set active_mode = 'dibujalo', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

-- Puntos de un duelo: por porcentaje de votos (la segunda ronda vale doble).
create or replace function game_private.sketch_score(p_match uuid, p_number integer)
returns void language sql set search_path to '' as $function$
  with game as (
    select case when round_number = round_count then 2 else 1 end as factor from game_private.sketch_matches where id = p_match
  ), totals as (
    select count(*)::integer as total from game_private.sketch_votes where match_id = p_match and number = p_number
  ), sides as (
    select dr.side, dr.player_id,
      (select count(*)::integer from game_private.sketch_votes v where v.match_id = p_match and v.number = p_number and v.side = dr.side) as votes
    from game_private.sketch_drawings dr where dr.match_id = p_match and dr.number = p_number
  ), events as (
    select s.player_id, 'votes' as reason, s.votes as quantity, round(1000.0 * s.votes / t.total)::integer * g.factor as points
      from sides s cross join totals t cross join game g where t.total > 0
    union all
    select s.player_id, 'sweep', s.votes, 250 * g.factor
      from sides s cross join totals t cross join game g where t.total >= 2 and s.votes = t.total
  )
  insert into game_private.sketch_awards(match_id, number, player_id, reason, quantity, points)
  select p_match, p_number, player_id, reason, quantity, points from events
  on conflict do nothing
$function$;

-- Todos los jugadores activos de la ronda han entregado sus dibujos.
create or replace function game_private.sketch_all_drawn(p_match uuid, p_round smallint)
returns boolean language sql stable set search_path to '' as $$
  select not exists(select from game_private.sketch_drawings dr
    join game_private.sketch_duels d on d.match_id = dr.match_id and d.number = dr.number and d.round = p_round
    join public.players p on p.id = dr.player_id and p.status = 'active'
    where dr.match_id = p_match and dr.confirmed_at is null)
$$;

-- Los que pueden votar (todos los jugadores activos menos los dos autores) ya han votado.
create or replace function game_private.sketch_all_voted(p_match uuid, p_number integer)
returns boolean language sql stable set search_path to '' as $$
  select not exists(select from game_private.sketch_players sp join public.players p on p.id = sp.player_id and p.status = 'active'
    join game_private.sketch_duels d on d.match_id = sp.match_id and d.number = p_number
    where sp.match_id = p_match and sp.player_id not in (d.player_a, d.player_b)
      and not exists(select from game_private.sketch_votes v where v.match_id = p_match and v.number = p_number and v.player_id = sp.player_id))
$$;

-- La tele hace avanzar la partida cuando vence el plazo (o antes, si ya han dibujado o votado todos).
create or replace function public.sketch_tick(p_match uuid, p_version integer)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare m game_private.sketch_matches%rowtype; next_phase text; seconds float8; round_first integer; round_last integer;
begin
  perform 1 from public.rooms r join game_private.sketch_matches s on s.room_id = r.id
  where s.id = p_match and r.host_user_id = auth.uid() and r.status = 'playing' and r.active_mode = 'dibujalo'
    and r.host_seen_at > now() - interval '12 hours' for update of r;
  if not found then raise exception 'SKETCH_ACCESS_DENIED'; end if;
  select * into m from game_private.sketch_matches where id = p_match for update;
  if m.version <> p_version or m.phase = 'finished' then return false; end if;
  if m.deadline > clock_timestamp()
    and not (m.phase = 'draw' and game_private.sketch_all_drawn(m.id, m.round_number))
    and not (m.phase = 'vote' and game_private.sketch_all_voted(m.id, m.duel_number)) then
    return false;
  end if;
  select min(number), max(number) into round_first, round_last
    from game_private.sketch_duels where match_id = m.id and round = m.round_number;
  case m.phase
  when 'intro' then next_phase := 'draw';
  when 'draw' then
    -- Lo que no se entregó a tiempo cuenta con el borrador guardado.
    update game_private.sketch_drawings dr set body = coalesce(dr.body, dr.draft, '[]'::jsonb)
    from game_private.sketch_duels d
    where d.match_id = dr.match_id and d.number = dr.number and d.round = m.round_number and dr.match_id = m.id;
    m.duel_number := round_first;
    next_phase := 'vote';
  when 'vote' then
    perform game_private.sketch_score(m.id, m.duel_number);
    update game_private.sketch_players sp set points = coalesce((select sum(a.points) from game_private.sketch_awards a
      where a.match_id = sp.match_id and a.player_id = sp.player_id), 0) where sp.match_id = m.id;
    next_phase := 'reveal';
  when 'reveal' then
    if m.duel_number >= round_last then next_phase := 'scores';
    else m.duel_number := m.duel_number + 1; next_phase := 'vote';
    end if;
  when 'scores' then
    if m.round_number < m.round_count then
      m.round_number := m.round_number + 1; next_phase := 'draw';
    else
      next_phase := 'finished';
      update public.rooms set status = 'finished', updated_at = clock_timestamp() where id = m.room_id;
    end if;
  else return false;
  end case;
  seconds := case next_phase
    when 'finished' then null
    -- 90 s si en este reparto alguien dibuja dos veces.
    when 'draw' then case when exists(select from game_private.sketch_drawings dr join game_private.sketch_duels d
        on d.match_id = dr.match_id and d.number = dr.number and d.round = m.round_number
        where dr.match_id = m.id group by dr.player_id having count(*) > 1)
      then (m.timings->>'draw_double')::float8 else (m.timings->>'draw')::float8 end
    else (m.timings->>next_phase)::float8 end;
  update game_private.sketch_matches set phase = next_phase, duel_number = m.duel_number, round_number = m.round_number,
    version = version + 1,
    deadline = case when seconds is null then null else clock_timestamp() + make_interval(secs => seconds) end,
    finished_at = case when next_phase = 'finished' then clock_timestamp() end
  where id = m.id;
  return true;
end $function$;

-- Envíos desde el móvil: borrador y entrega de cada dibujo propio, y el voto (A o B) del duelo en pantalla.
create or replace function public.sketch_send(p_match uuid, p_version integer, p_kind text, p_value jsonb, p_revision bigint default 1)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare m game_private.sketch_matches%rowtype; player uuid; duel game_private.sketch_duels%rowtype; strokes jsonb; target integer;
begin
  perform 1 from public.rooms r join game_private.sketch_matches s on s.room_id = r.id
  where s.id = p_match and r.active_mode = 'dibujalo' and r.status = 'playing' and r.host_seen_at > now() - interval '12 hours'
  for update of r;
  if not found then raise exception 'SKETCH_ROOM_NOT_READY'; end if;
  select * into m from game_private.sketch_matches where id = p_match for update;
  player := game_private.sketch_member(p_match);
  if player is null then raise exception 'SKETCH_ACCESS_DENIED'; end if;
  if m.version <> p_version or m.deadline <= clock_timestamp() then raise exception 'SKETCH_OUTSIDE_WINDOW'; end if;
  if p_kind in ('draft','confirm') and m.phase = 'draw' then
    target := (p_value->>'number')::integer;
    strokes := p_value->'strokes';
    if p_revision is null or p_revision not between 1 and 9007199254740991 or not game_private.draw_valid_strokes(strokes) then
      raise exception 'SKETCH_INVALID_DRAWING';
    end if;
    update game_private.sketch_drawings dr set
      draft = strokes, draft_revision = p_revision,
      body = case when p_kind = 'confirm' then strokes end,
      confirmed_at = case when p_kind = 'confirm' then clock_timestamp() end
    from game_private.sketch_duels d
    where d.match_id = dr.match_id and d.number = dr.number and d.round = m.round_number
      and dr.match_id = m.id and dr.number = target and dr.player_id = player
      and dr.confirmed_at is null and dr.draft_revision < p_revision;
    if not found then raise exception 'SKETCH_ALREADY_SENT'; end if;
  elsif p_kind = 'vote' and m.phase = 'vote' then
    select * into duel from game_private.sketch_duels where match_id = m.id and number = m.duel_number;
    if player in (duel.player_a, duel.player_b) then raise exception 'SKETCH_OWN_DUEL'; end if;
    if coalesce(p_value #>> '{}', '') not in ('A','B') then raise exception 'SKETCH_INVALID_VOTE'; end if;
    insert into game_private.sketch_votes(match_id, number, player_id, side) values (m.id, m.duel_number, player, p_value #>> '{}')
    on conflict do nothing;
    if not found then raise exception 'SKETCH_ALREADY_VOTED'; end if;
  else raise exception 'SKETCH_INVALID_REQUEST';
  end if;
  return true;
end $function$;

-- Estado para la tele y los móviles. Mientras se vota no se sabe de quién es cada dibujo.
create or replace function public.sketch_state(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare room public.rooms%rowtype; m game_private.sketch_matches%rowtype; d game_private.sketch_duels%rowtype;
  player uuid; host boolean; result jsonb; shown boolean;
begin
  select * into room from public.rooms where id = p_room_id and active_mode = 'dibujalo' and status in ('playing','finished')
    and host_seen_at > now() - interval '12 hours';
  if not found or auth.uid() is null then return null; end if;
  select * into m from game_private.sketch_matches where room_id = room.id order by created_at desc, id desc limit 1;
  if not found then return null; end if;
  host := room.host_user_id = auth.uid();
  player := game_private.sketch_member(m.id);
  if not host and player is null then return null; end if;
  select * into d from game_private.sketch_duels where match_id = m.id and number = m.duel_number;
  shown := m.phase = 'reveal';
  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'server_now', statement_timestamp(), 'me', player,
    'number', m.duel_number, 'count', m.duel_count, 'round', m.round_number, 'rounds', m.round_count,
    'round_first', (select min(number) from game_private.sketch_duels where match_id = m.id and round = m.round_number),
    'round_last', (select max(number) from game_private.sketch_duels where match_id = m.id and round = m.round_number),
    'last', m.round_number = m.round_count,
    'players', (select jsonb_agg(jsonb_build_object('player_id', sp.player_id, 'display_name', sp.display_name,
        'character_id', sp.character_id, 'accessory_id', sp.accessory_id, 'points', sp.points,
        'author', m.phase in ('vote','reveal') and sp.player_id in (d.player_a, d.player_b),
        'sent', case when m.phase = 'draw' then not exists(select from game_private.sketch_drawings dr
                       join game_private.sketch_duels x on x.match_id = dr.match_id and x.number = dr.number and x.round = m.round_number
                       where dr.match_id = m.id and dr.player_id = sp.player_id and dr.confirmed_at is null)
                     when m.phase = 'vote' then exists(select from game_private.sketch_votes v
                       where v.match_id = m.id and v.number = m.duel_number and v.player_id = sp.player_id)
                     else false end) order by sp.seat)
      from game_private.sketch_players sp where sp.match_id = m.id));
  if m.phase = 'draw' and player is not null then
    result := result || jsonb_build_object('tasks', coalesce((select jsonb_agg(jsonb_build_object('number', x.number, 'word', x.word,
        'category', x.category, 'confirmed', dr.confirmed_at is not null,
        'draft', case when dr.draft is null then null else jsonb_build_object('strokes', dr.draft, 'revision', dr.draft_revision) end)
        order by x.number)
      from game_private.sketch_drawings dr join game_private.sketch_duels x on x.match_id = dr.match_id and x.number = dr.number
      where dr.match_id = m.id and x.round = m.round_number and dr.player_id = player), '[]'::jsonb));
  end if;
  if m.phase in ('vote','reveal') then
    result := result || jsonb_build_object('word', d.word, 'category', d.category,
      'excluded', player in (d.player_a, d.player_b),
      'voted', (select side from game_private.sketch_votes where match_id = m.id and number = m.duel_number and player_id = player),
      'drawings', (select jsonb_agg(jsonb_build_object('side', dr.side, 'strokes', coalesce(dr.body, '[]'::jsonb),
          'mine', dr.player_id = player) ||
        case when shown then jsonb_build_object('player_id', dr.player_id,
          'voters', coalesce((select jsonb_agg(v.player_id order by v.voted_at) from game_private.sketch_votes v
            where v.match_id = m.id and v.number = m.duel_number and v.side = dr.side), '[]'::jsonb)) else '{}'::jsonb end
        order by dr.side) from game_private.sketch_drawings dr where dr.match_id = m.id and dr.number = m.duel_number));
  end if;
  if shown then
    result := result || jsonb_build_object('awards', coalesce((select jsonb_agg(jsonb_build_object(
        'player_id', a.player_id, 'reason', a.reason, 'quantity', a.quantity, 'points', a.points))
      from game_private.sketch_awards a where a.match_id = m.id and a.number = m.duel_number
        and (host or a.player_id = player)), '[]'::jsonb));
  end if;
  if m.phase in ('scores','finished') then
    result := result || jsonb_build_object('ranking', (select jsonb_agg(to_jsonb(x) order by rank, player_id) from (
      select player_id, display_name, character_id, accessory_id, points, rank() over (order by points desc) as rank
      from game_private.sketch_players where match_id = m.id) x));
    if host and m.phase = 'finished' then
      result := result || jsonb_build_object('championship', (select jsonb_agg(to_jsonb(x) order by rank, player_id) from (
        select player_id, max(display_name) as display_name, sum(points) as points, rank() over (order by sum(points) desc) as rank
        from game_private.sketch_players sp join game_private.sketch_matches g on g.id = sp.match_id
        where g.room_id = room.id and g.finished_at is not null group by player_id) x));
    end if;
  end if;
  return result;
end $function$;

-- Empezar Dibújalo suelto desde la sala (o la revancha al terminar).
create or replace function public.sketch_start(p_room_id uuid)
returns uuid language plpgsql security definer set search_path to '' as $function$
declare room public.rooms%rowtype; roster uuid[];
begin
  select * into room from public.rooms where id = p_room_id and host_user_id = auth.uid()
    and host_seen_at > now() - interval '12 hours' for update;
  if not found or not (room.status = 'lobby' or (room.status = 'finished' and room.active_mode = 'dibujalo')) then
    raise exception 'SKETCH_ROOM_NOT_READY';
  end if;
  select array_agg(id order by random()) into roster from public.players
  where room_id = room.id and status = 'active' and last_seen_at > clock_timestamp() - interval '90 seconds';
  if coalesce(cardinality(roster), 0) < 3 then raise exception 'SKETCH_PLAYER_COUNT'; end if;
  return game_private.sketch_launch(room.id, roster, null);
end $function$;

-- Volver a la sala (o cerrarla) al terminar.
create or replace function public.sketch_leave(p_room_id uuid, p_match uuid, p_close boolean)
returns boolean language plpgsql security definer set search_path to '' as $function$
begin
  update public.rooms r set status = case when p_close then 'closed' else 'lobby' end,
    closed_at = case when p_close then clock_timestamp() end, updated_at = clock_timestamp()
  where r.id = p_room_id and r.host_user_id = auth.uid() and r.active_mode = 'dibujalo' and r.status = 'finished'
    and r.host_seen_at > now() - interval '12 hours'
    and p_match = (select id from game_private.sketch_matches where room_id = r.id order by created_at desc, id desc limit 1);
  if not found then raise exception 'SKETCH_ACCESS_DENIED'; end if;
  return true;
end $function$;

-- Recuperar el móvil (recarga de la página) durante una partida de Dibújalo.
create or replace function public.sketch_recover(p_code text)
returns jsonb language sql stable security definer set search_path to '' as $function$
  select jsonb_build_object('room', jsonb_build_object('id', r.id, 'code', r.code, 'status', r.status, 'character_selection', true),
    'player', jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_id', p.avatar_id, 'character_id', p.character_id,
      'accessory_id', p.accessory_id, 'status', p.status))
  from public.rooms r join public.players p on p.room_id = r.id and p.user_id = auth.uid() and p.status = 'active'
  where r.code = p_code and r.active_mode = 'dibujalo' and r.status in ('playing','finished')
    and r.host_seen_at > now() - interval '12 hours'
    and exists(select from game_private.sketch_players sp where sp.player_id = p.id
      and sp.match_id = (select id from game_private.sketch_matches where room_id = r.id order by created_at desc, id desc limit 1))
$function$;

-- El latido del móvil durante Dibújalo: ahora con el motor de duelos.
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
 if room.active_mode is null or room.active_mode not in ('dibujalo','mentiroso') then
   return game_private.heartbeat_player_before_draw(p_room_id);
 end if;
 if room.status not in ('playing','finished') or room.host_seen_at<now()-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','La sala está cerrada');
 end if;
 if exists(select from public.players where room_id=room.id and user_id=auth.uid() and status='removed') then
   return game_private.fail('PLAYER_REMOVED','Has sido expulsado');
 end if;
 member:=case when room.active_mode='mentiroso'
   then game_private.lie_member((select id from game_private.lie_matches where room_id=room.id order by created_at desc,id desc limit 1))
   else game_private.sketch_member((select id from game_private.sketch_matches where room_id=room.id order by created_at desc,id desc limit 1)) end;
 if member is null then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
 update public.players set last_seen_at=clock_timestamp() where id=member;
 return game_private.done(jsonb_build_object('player_status','active','server_time',clock_timestamp()));
end $function$;

revoke all on function game_private.sketch_default_timings(), game_private.sketch_member(uuid),
  game_private.sketch_launch(uuid,uuid[],uuid), game_private.sketch_score(uuid,integer),
  game_private.sketch_all_drawn(uuid,smallint), game_private.sketch_all_voted(uuid,integer)
  from public, anon, authenticated;
revoke all on function public.sketch_tick(uuid,integer), public.sketch_send(uuid,integer,text,jsonb,bigint), public.sketch_state(uuid),
  public.sketch_start(uuid), public.sketch_leave(uuid,uuid,boolean), public.sketch_recover(text) from public, anon;
grant execute on function public.sketch_tick(uuid,integer), public.sketch_send(uuid,integer,text,jsonb,bigint), public.sketch_state(uuid),
  public.sketch_start(uuid), public.sketch_leave(uuid,uuid,boolean), public.sketch_recover(text) to authenticated;
