-- Fiesta · enganche común de los tres motores.
-- Cada motor expone su paso de creación («empieza con esta configuración») y su inicio suelto lo usa,
-- de modo que el modo suelto se comporta exactamente igual. Las partidas creadas por Fiesta llevan
-- fiesta_stage; sin esa etiqueta nada cambia.

alter table public.rooms drop constraint rooms_active_mode_check;
alter table public.rooms add constraint rooms_active_mode_check
  check (active_mode = any (array['adivinalo','respondelo','dibujalo','fiesta']));

alter table public.games add column if not exists fiesta_stage uuid;
alter table game_private.quiz_matches add column if not exists fiesta_stage uuid;
alter table game_private.draw_matches add column if not exists fiesta_stage uuid;

-- Respóndelo: crea la partida con una lista de jugadores (orden = asientos).
create or replace function game_private.respondelo_create(p_room uuid, p_players uuid[], p_stage uuid, p_now timestamptz)
returns public.games language plpgsql set search_path to '' as $function$
declare v_game public.games%rowtype;
begin
  insert into public.games (room_id, started_at, phase_started_at, fiesta_stage)
    values (p_room, p_now, p_now, p_stage) returning * into v_game;
  insert into public.game_players (game_id, player_id, user_id, seat_number, display_name, avatar_id)
    select v_game.id, p.id, p.user_id, r.position, p.display_name, p.avatar_id
    from unnest(p_players) with ordinality r(id, position) join public.players p on p.id = r.id;
  return v_game;
end $function$;

CREATE OR REPLACE FUNCTION public.start_game(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_count bigint;
  v_now timestamptz;
  v_roster uuid[];
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found or v_room.host_user_id <> v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  v_now := clock_timestamp();
  if (v_room.status not in ('lobby', 'playing') or v_room.active_mode in ('adivinalo', 'fiesta'))
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_game from public.games where room_id = v_room.id and is_current;
  if found then
    if v_room.status <> 'playing' then
      raise exception 'Inconsistent game and room state';
    end if;
    select count(*) into v_count from public.game_players where game_id = v_game.id;
  else
    if v_room.status <> 'lobby' then
      raise exception 'Playing room has no game';
    end if;

    -- La selección y el recuento usan el mismo instante, bajo el bloqueo de la sala.
    select array_agg(p.id order by p.joined_at, p.id) into v_roster from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';
    v_count := coalesce(cardinality(v_roster), 0);
    if v_count < 1 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'Conecta al menos a un jugador para empezar');
    end if;

    v_game := game_private.respondelo_create(v_room.id, v_roster, null, v_now);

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
$function$;

-- Adivínalo: crea la partida con sus participantes.
create or replace function game_private.quiz_create(p_room uuid, p_players uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare mid uuid;
begin
  insert into game_private.quiz_matches(room_id, phase_deadline, fiesta_stage)
    values (p_room, clock_timestamp() + interval '4 seconds', p_stage) returning id into mid;
  insert into game_private.quiz_participants(match_id, player_id) select mid, unnest(p_players);
  perform game_private.quiz_build_schedule(mid);
  return mid;
end $function$;

CREATE OR REPLACE FUNCTION public.quiz_start(p_room_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.rooms%rowtype; mid uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into r from public.rooms where id=p_room_id and host_user_id=auth.uid() for update;
 if not found then raise exception 'HOST_REQUIRED'; end if;
 if r.status not in ('lobby','finished') or r.active_mode='fiesta' then raise exception 'ROOM_NOT_READY'; end if;
 if (select count(*) from public.players where room_id=r.id and status='active')<2 then raise exception 'NOT_ENOUGH_PLAYERS'; end if;
 mid := game_private.quiz_create(r.id,
   (select array_agg(id) from public.players where room_id=r.id and status='active'), null);
 update public.rooms set status='playing',updated_at=clock_timestamp() where id=r.id;
 return mid;
end; $function$;

-- Dibújalo: configuración por defecto en un único sitio y creación con lista de jugadores.
create or replace function game_private.draw_default_timings()
returns jsonb language sql immutable set search_path to '' as $function$
  select '{"phrase":40,"drawing":75,"description":35,"titles":60,"preview":4,"vote":20,"reveal":2.5,"scores":10}'::jsonb
$function$;

create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, 2*(least(cardinality(p_roster),6)/2),
    cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;

CREATE OR REPLACE FUNCTION public.draw_start(p_room_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; roster uuid[];
begin
 select * into room from public.rooms where id=p_room_id and host_user_id=auth.uid()
  and host_seen_at>now()-interval '12 hours' for update;
 if not found or not (room.status='lobby' or (room.status='finished' and room.active_mode='dibujalo')) then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select array_agg(id order by random()) into roster from public.players
 where room_id=room.id and status='active' and last_seen_at>clock_timestamp()-interval '90 seconds';
 if coalesce(cardinality(roster),0) not between 4 and 8 then raise exception 'DRAW_PLAYER_COUNT'; end if;
 return game_private.draw_launch(room.id, roster, null);
end $function$;

-- Las partidas de Respóndelo jugadas dentro de una Fiesta no cuentan para el campeonato de Respóndelo.
CREATE OR REPLACE FUNCTION game_private.archive_finished_match(p_game_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_game public.games%rowtype;
  v_phase text;
  v_ranking jsonb;
  v_inserted integer;
begin
  select * into v_game from public.games where id=p_game_id for update;
  if not found or v_game.fiesta_stage is not null then return false; end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then return false; end if;
  insert into game_private.completed_matches(game_id,room_id)
    values(p_game_id,v_game.room_id) on conflict(game_id) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then return false; end if;
  v_ranking := game_private.match_ranking(p_game_id,3::smallint);
  insert into game_private.completed_match_scores(game_id,player_id,points,original_rank)
    select p_game_id, (item->>'player_id')::uuid,
      (item->>'points')::bigint, (item->>'rank')::integer
    from jsonb_array_elements(v_ranking) item;
  return true;
end
$function$;

revoke all on function game_private.respondelo_create(uuid,uuid[],uuid,timestamptz), game_private.quiz_create(uuid,uuid[],uuid),
  game_private.draw_default_timings(), game_private.draw_launch(uuid,uuid[],uuid) from public, anon, authenticated;
