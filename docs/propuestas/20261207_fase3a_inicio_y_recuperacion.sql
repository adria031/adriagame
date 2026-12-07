-- PROPUESTA SIN APLICAR. Revisión y ejecución coordinadas desde ChatGPT.
-- Depende de 20261207_adria_multiplayer_foundation.sql.
begin;

create table public.games (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null unique references public.rooms(id) on delete cascade,
  status text not null default 'starting' check (status = 'starting'),
  round_number smallint not null default 1 check (round_number between 1 and 3),
  phase_version integer not null default 1 check (phase_version >= 1),
  phase_started_at timestamptz not null,
  phase_deadline timestamptz,
  started_at timestamptz not null default now(),
  finished_at timestamptz
);

create table public.game_players (
  game_id uuid not null references public.games(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  seat_number smallint not null check (seat_number between 1 and 16),
  display_name text not null,
  avatar_id text not null,
  primary key (game_id, player_id),
  unique (game_id, user_id),
  unique (game_id, seat_number)
);

alter table public.games enable row level security;
alter table public.game_players enable row level security;
revoke all on public.games, public.game_players from public, anon, authenticated;

-- Proyección compartida, sin datos de identidad Auth.
create function game_private.phase3a_game_json(p_game public.games)
returns jsonb language sql immutable set search_path = ''
as $$
  select jsonb_build_object(
    'id', p_game.id, 'status', p_game.status, 'round_number', p_game.round_number,
    'phase_version', p_game.phase_version, 'phase_started_at', p_game.phase_started_at,
    'phase_deadline', p_game.phase_deadline
  )
$$;

create function public.start_game(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_players uuid[];
  v_count integer;
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found or v_room.host_user_id <> v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  v_now := clock_timestamp();
  if v_room.status not in ('lobby', 'playing')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_game from public.games where room_id = v_room.id;
  if found then
    if v_room.status <> 'playing' then
      raise exception 'Inconsistent game and room state';
    end if;
    select count(*) into v_count from public.game_players where game_id = v_game.id;
  else
    if v_room.status <> 'lobby' then
      raise exception 'Playing room has no game';
    end if;

    -- El mismo bloqueo de sala ya lo usan join_room, remove_player y los latidos.
    select array_agg(p.id order by p.joined_at, p.id)
      into v_players
      from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';

    v_count := coalesce(cardinality(v_players), 0);
    if v_count < 8 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'Se necesitan al menos 8 jugadores conectados');
    elsif v_count > 16 then
      raise exception 'Connected players exceed room capacity';
    end if;

    insert into public.games (room_id, started_at, phase_started_at)
      values (v_room.id, v_now, v_now) returning * into v_game;

    insert into public.game_players (game_id, player_id, user_id, seat_number, display_name, avatar_id)
      select v_game.id, p.id, p.user_id, selected.seat::smallint, p.display_name, p.avatar_id
      from unnest(v_players) with ordinality as selected(id, seat)
      join public.players p on p.id = selected.id;

    -- El trigger existente emite room_changed al cambiar el estado de la sala.
    update public.rooms set status = 'playing', updated_at = v_now, host_seen_at = v_now
      where id = v_room.id returning * into v_room;
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game),
    'room', jsonb_build_object('id', v_room.id, 'code', v_room.code, 'status', v_room.status),
    'player_count', v_count
  ));
exception when others then
  raise log 'Adria start_game failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo iniciar la partida');
end
$$;

create function public.get_game_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_me public.game_players%rowtype;
  v_participants jsonb;
  v_host boolean;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where code = p_code;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No tienes acceso a esta partida');
  end if;

  v_host := v_room.host_user_id = v_uid;
  select * into v_game from public.games where room_id = v_room.id;

  if not v_host then
    select gp.* into v_me
      from public.game_players gp
      join public.players p on p.id = gp.player_id and p.room_id = v_room.id
        and p.user_id = gp.user_id and p.status = 'active'
      where gp.game_id = v_game.id and gp.user_id = v_uid;
    if not found then
      return game_private.fail('NOT_AUTHORIZED', 'No tienes acceso a esta partida');
    end if;
  end if;

  if v_room.status in ('closed', 'finished')
     or v_room.host_seen_at < statement_timestamp() - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  if v_room.status = 'lobby' and v_game.id is null then
    return game_private.fail('ROOM_NOT_FOUND', 'La partida aún no ha comenzado');
  end if;
  if v_room.status <> 'playing' or v_game.id is null then
    raise exception 'Inconsistent game and room state';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id', gp.player_id, 'display_name', gp.display_name,
    'avatar_id', gp.avatar_id, 'seat_number', gp.seat_number
  ) order by gp.seat_number), '[]'::jsonb)
    into v_participants from public.game_players gp where gp.game_id = v_game.id;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game),
    'room', jsonb_build_object('id', v_room.id, 'code', v_room.code, 'status', v_room.status),
    'role', case when v_host then 'host' else 'player' end,
    'me', case when v_host then null else jsonb_build_object(
      'player_id', v_me.player_id, 'display_name', v_me.display_name, 'avatar_id', v_me.avatar_id
    ) end,
    'participants', v_participants
  ));
exception when others then
  raise log 'Adria get_game_view failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo consultar la partida');
end
$$;

-- En lobby se conserva el límite de diez minutos. En playing manda la
-- pertenencia congelada y el latido solo actualiza la presencia.
create or replace function public.heartbeat_player(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_player public.players%rowtype;
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select * into v_room from public.rooms where id = p_room_id for update;
  if not found then
    return game_private.fail('ROOM_NOT_FOUND', 'Sala no encontrada');
  end if;

  v_now := clock_timestamp();
  if v_room.status not in ('lobby', 'playing')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_player from public.players
    where room_id = v_room.id and user_id = v_uid for update;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta sala');
  end if;
  if v_player.status = 'removed' then
    return game_private.fail('PLAYER_REMOVED', 'Has sido expulsado');
  end if;

  if v_room.status = 'lobby' then
    if v_player.last_seen_at < v_now - interval '10 minutes' then
      return game_private.fail('PLAYER_EXPIRED', 'Vuelve a entrar en la sala');
    end if;
  elsif not exists (
    select 1 from public.games g join public.game_players gp on gp.game_id = g.id
      where g.room_id = v_room.id and gp.user_id = v_uid and gp.player_id = v_player.id
  ) then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta partida');
  end if;

  update public.players set last_seen_at = v_now where id = v_player.id;
  return game_private.done(jsonb_build_object('player_status', 'active', 'server_time', v_now));
exception when others then
  raise log 'Adria heartbeat_player failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo renovar la conexión');
end
$$;

-- La política existente de realtime.messages invoca esta función.
create or replace function game_private.can_receive(p_topic text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  v_room_id uuid;
  v_uid uuid := auth.uid();
  v_now timestamptz := clock_timestamp();
begin
  if v_uid is null or p_topic is null
     or p_topic !~ '^room:[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then
    return false;
  end if;
  v_room_id := substr(p_topic, 6)::uuid;

  return exists (
    select 1 from public.rooms r
      where r.id = v_room_id and r.status in ('lobby', 'playing')
        and r.host_seen_at >= v_now - interval '12 hours'
        and (r.host_user_id = v_uid or exists (
          select 1 from public.players p
            where p.room_id = r.id and p.user_id = v_uid and p.status = 'active'
            and (
              (r.status = 'lobby' and p.last_seen_at >= v_now - interval '10 minutes')
              or (r.status = 'playing' and exists (
                select 1 from public.games g join public.game_players gp on gp.game_id = g.id
                  where g.room_id = r.id and gp.user_id = v_uid and gp.player_id = p.id
              ))
            )
        ))
  );
end
$$;

revoke all on function game_private.phase3a_game_json(public.games) from public, anon, authenticated;
revoke all on function public.start_game(uuid), public.get_game_view(text),
  public.heartbeat_player(uuid), game_private.can_receive(text) from public, anon, authenticated;
grant execute on function public.start_game(uuid), public.get_game_view(text),
  public.heartbeat_player(uuid), game_private.can_receive(text) to authenticated;

commit;
