-- Reversión de La Gran Fiesta (migraciones 20261209211600 y 20261209211700).
-- Devuelve los cinco puntos de enganche a su definición anterior (verificada por MD5 contra
-- producción el 9 dic 2026) y elimina las tablas, funciones y columnas de Fiesta.
-- Antes de ejecutarla: cerrar las Fiestas abiertas (las tablas de Fiesta se borran).
begin;
drop function if exists public.fiesta_start(uuid,text), public.fiesta_tick(uuid,integer),
  public.fiesta_command(uuid,integer,text), public.fiesta_send(uuid,integer,text,text),
  public.fiesta_state(uuid), public.fiesta_leave(uuid,uuid,boolean), public.fiesta_recover(text),
  game_private.fiesta_heartbeat(uuid), game_private.fiesta_open(uuid), game_private.fiesta_member(uuid),
  game_private.fiesta_voters_pending(uuid,text), game_private.fiesta_advance(uuid),
  game_private.fiesta_draw_ball(game_private.fiesta_matches), game_private.fiesta_launch(uuid),
  game_private.fiesta_build_awards(uuid), game_private.fiesta_award_category(uuid,text),
  game_private.fiesta_build_final(uuid), game_private.fiesta_quiz_text(text,text[],text,jsonb),
  game_private.fiesta_award_stage(uuid,integer), game_private.fiesta_stage_finished(uuid),
  game_private.fiesta_stage_scores(uuid), game_private.fiesta_duration(uuid,text),
  game_private.fiesta_ranking(uuid,integer), game_private.fiesta_scale(integer), game_private.fiesta_slot(text);
alter table public.games drop column if exists fiesta_stage;
alter table game_private.quiz_matches drop column if exists fiesta_stage;
alter table game_private.draw_matches drop column if exists fiesta_stage;
drop table if exists game_private.fiesta_awards, game_private.fiesta_final_votes, game_private.fiesta_final_candidates,
  game_private.fiesta_stars, game_private.fiesta_stages, game_private.fiesta_players, game_private.fiesta_matches;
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
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found or v_room.host_user_id <> v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  v_now := clock_timestamp();
  if (v_room.status not in ('lobby', 'playing') or v_room.active_mode = 'adivinalo')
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
    select count(*) into v_count from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';
    if v_count < 1 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'Conecta al menos a un jugador para empezar');
    end if;

    insert into public.games (room_id, started_at, phase_started_at)
      values (v_room.id, v_now, v_now) returning * into v_game;

    insert into public.game_players (game_id, player_id, user_id, seat_number, display_name, avatar_id)
      select v_game.id, p.id, p.user_id, row_number() over (order by p.joined_at, p.id),
        p.display_name, p.avatar_id from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';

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
$function$

;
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
 if r.status not in ('lobby','finished') then raise exception 'ROOM_NOT_READY'; end if;
 if (select count(*) from public.players where room_id=r.id and status='active')<2 then raise exception 'NOT_ENOUGH_PLAYERS'; end if;
 insert into game_private.quiz_matches(room_id,phase_deadline) values(r.id,clock_timestamp()+interval '4 seconds') returning id into mid;
 insert into game_private.quiz_participants(match_id,player_id) select mid,id from public.players where room_id=r.id and status='active';
 perform game_private.quiz_build_schedule(mid);
 update public.rooms set status='playing',updated_at=clock_timestamp() where id=r.id;
 return mid;
end; $function$

;
CREATE OR REPLACE FUNCTION public.draw_start(p_room_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; roster uuid[]; match_id uuid;
begin
 select * into room from public.rooms where id=p_room_id and host_user_id=auth.uid()
  and host_seen_at>now()-interval '12 hours' for update;
 if not found or not (room.status='lobby' or (room.status='finished' and room.active_mode='dibujalo')) then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select array_agg(id order by random()) into roster from public.players
 where room_id=room.id and status='active' and last_seen_at>clock_timestamp()-interval '90 seconds';
 if coalesce(cardinality(roster),0) not between 4 and 8 then raise exception 'DRAW_PLAYER_COUNT'; end if;
 match_id:=game_private.draw_create(room.id,roster,2*(least(cardinality(roster),6)/2),cardinality(roster),
 '{"phrase":40,"drawing":75,"description":35,"titles":60,"preview":4,"vote":20,"reveal":2.5,"scores":10}');
 update game_private.draw_matches set phase='intro',deadline=clock_timestamp()+interval '4 seconds' where id=match_id;
 update public.rooms set active_mode='dibujalo',status='playing',updated_at=clock_timestamp() where id=room.id;
 return match_id;
end $function$

;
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
  if not found then return false; end if;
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
$function$

;
CREATE OR REPLACE FUNCTION public.heartbeat_player(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; member uuid;
begin
 select * into room from public.rooms where id=p_room_id for update;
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
end $function$

;
drop function if exists game_private.respondelo_create(uuid,uuid[],uuid,timestamptz), game_private.quiz_create(uuid,uuid[],uuid),
  game_private.draw_launch(uuid,uuid[],uuid), game_private.draw_default_timings();
update public.rooms set active_mode = null, status = 'lobby' where active_mode = 'fiesta';
alter table public.rooms drop constraint rooms_active_mode_check;
alter table public.rooms add constraint rooms_active_mode_check
  check (active_mode = any (array['adivinalo','respondelo','dibujalo']));
commit;
