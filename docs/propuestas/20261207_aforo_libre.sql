-- PROPUESTA SIN APLICAR. Revisión y ejecución coordinadas desde ChatGPT.
-- Depende de las migraciones de lobby, inicio 3A y duelo 3B.
begin;

alter table public.game_players
  drop constraint game_players_seat_number_check,
  alter column seat_number type bigint,
  add constraint game_players_seat_number_positive check (seat_number >= 1);

-- Preparar el piloto individual sin crear una identidad ficticia para La casa.
insert into public.questions (slug, prompt, category, tone, intensity, published, house_answer)
values (
  'aforo-libre-testamento-casa',
  'El notario abrió el último sobre del testamento y encontró instrucciones para…',
  'herencias', 'dark', 3, true,
  'Repartir la herencia por orden de llegada al velatorio. La familia llevaba tres días acampada.'
)
on conflict (slug) do nothing;


create or replace function public.get_joinable_room(p_code text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype; v_count bigint; v_now timestamptz := clock_timestamp();
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 if p_code is null or p_code !~ '^[A-F0-9]{6}$' then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 select * into v_room from public.rooms where code=p_code;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.status <> 'lobby' or v_room.host_seen_at < v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','La sala ya no admite jugadores');
 end if;
 select count(*) into v_count from public.players
 where room_id=v_room.id and status='active' and last_seen_at >= v_now-interval '10 minutes';
 return game_private.done(jsonb_build_object('room',jsonb_build_object('id',v_room.id,'code',v_room.code,
   'status',v_room.status,'occupied_count',v_count)));
exception when others then
 raise log 'Adria get_joinable_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

create or replace function public.join_room(p_code text,p_name text,p_avatar_id text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_room public.rooms%rowtype; v_player public.players%rowtype;
        v_now timestamptz; v_name text;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 v_name := pg_catalog.btrim(p_name);
 if v_name is null or char_length(v_name) not between 1 and 24 then
   return game_private.fail('INVALID_NAME','El nombre debe tener entre 1 y 24 caracteres');
 end if;
 if p_avatar_id is null or p_avatar_id not in ('chispa','moco','nube','pipo','boba','burbujas','champi','miga') then
   return game_private.fail('INVALID_AVATAR','Avatar no disponible');
 end if;
 if p_code is null or p_code !~ '^[A-F0-9]{6}$' then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 select * into v_room from public.rooms where code=p_code for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 v_now:=clock_timestamp();
 if v_room.status <> 'lobby' or v_room.host_seen_at < v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','Esta sala ya está cerrada');
 end if;
 select * into v_player from public.players where room_id=v_room.id and user_id=v_uid for update;
 if found and v_player.status='removed' then return game_private.fail('PLAYER_REMOVED','El anfitrión te ha expulsado'); end if;
 if v_player.id is not null then
   update public.players set display_name=v_name,avatar_id=p_avatar_id,last_seen_at=v_now,
      updated_at=v_now,status='active'
    where id=v_player.id returning * into v_player;
 else
   insert into public.players(room_id,user_id,display_name,avatar_id,last_seen_at)
    values (v_room.id,v_uid,v_name,p_avatar_id,v_now) returning * into v_player;
 end if;
 return game_private.done(jsonb_build_object('room',jsonb_build_object('id',v_room.id,'code',v_room.code,'status',v_room.status),
   'player',jsonb_build_object('id',v_player.id,'display_name',v_player.display_name,'avatar_id',v_player.avatar_id,'status',v_player.status)));
exception when others then
 raise log 'Adria join_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo entrar en la sala');
end $$;

create or replace function public.list_room_players(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid:=auth.uid(); v_room public.rooms%rowtype; v_now timestamptz:=clock_timestamp();
 v_players jsonb; v_occupied bigint; v_connected bigint;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>v_uid and not exists
    (select 1 from public.players where room_id=p_room_id and user_id=v_uid
       and status='active' and last_seen_at>=v_now-interval '10 minutes')
 then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta sala'); end if;
 if v_room.status='closed' or v_room.host_seen_at<v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','Esta sala está cerrada'); end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'display_name',display_name,
    'avatar_id',avatar_id,'status',case when last_seen_at>=v_now-interval '90 seconds'
       then 'connected' else 'disconnected' end) order by joined_at),'[]'::jsonb),
    count(*), count(*) filter (where last_seen_at>=v_now-interval '90 seconds')
  into v_players,v_occupied,v_connected
  from public.players
  where room_id=p_room_id and status='active' and last_seen_at>=v_now-interval '10 minutes';
 return game_private.done(jsonb_build_object('players',v_players,'counts',
  jsonb_build_object('occupied',v_occupied,'connected',v_connected),
  'room_status',v_room.status,'server_time',v_now));
exception when others then
 raise log 'Adria list_room_players failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

create or replace function public.start_game(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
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
$$;

create or replace function game_private.phase3b_host_action(p_game_id uuid, p_close boolean)
returns jsonb language plpgsql set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_question public.questions%rowtype;
  v_authors uuid[];
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id
    where g.id = p_game_id and r.host_user_id = v_uid for update of r;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  select * into v_game from public.games where id = p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;

  if p_close then
    if v_duel.id is null then
      return game_private.fail('INVALID_PHASE', 'No hay un duelo de prueba activo');
    end if;
    if v_duel.status <> 'closed' then
      if v_game.status <> 'answering' then
        return game_private.fail('INVALID_PHASE', 'La partida no está recibiendo respuestas');
      end if;
      if v_now < v_duel.phase_deadline then
        return game_private.fail('DEADLINE_NOT_REACHED', 'Aún queda tiempo para responder');
      end if;
      update public.duels set status = 'closed', closed_at = v_now
        where id = v_duel.id returning * into v_duel;
      update public.games set status = 'answer_demo_closed', phase_version = phase_version + 1,
        phase_started_at = v_now, phase_deadline = null
        where id = v_game.id returning * into v_game;
      perform game_private.phase3b_notify(v_room.id);
    end if;
  elsif v_duel.id is null then
    if v_game.status <> 'starting' or v_game.round_number <> 1 then
      return game_private.fail('INVALID_PHASE', 'La partida no está lista para el duelo de prueba');
    end if;
    select array_agg(chosen.player_id order by chosen.seat_number) into v_authors
      from (
        select gp.player_id, gp.seat_number
          from public.game_players gp
          join public.players p on p.id = gp.player_id and p.status = 'active'
          where gp.game_id = v_game.id
          order by gp.seat_number limit 2
      ) chosen;
    if coalesce(cardinality(v_authors), 0) < 1 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'No hay participantes para el duelo');
    end if;
    select q.* into v_question from public.questions q
      where q.published and q.answer_type = 'free_text'
        and (cardinality(v_authors) = 2 or q.house_answer is not null) and not exists (
        select 1 from public.duels d where d.game_id = v_game.id and d.question_id = q.id
      )
      order by q.created_at, q.slug limit 1;
    if not found then
      return game_private.fail('NO_QUESTIONS_AVAILABLE', 'No hay preguntas publicadas disponibles');
    end if;

    -- Medir los 45 segundos desde la apertura efectiva, tras la selección.
    v_now := clock_timestamp();
    insert into public.duels (game_id, question_id, round_number, answer_turn, duel_order,
      player_a_id, player_b_id, prompt_snapshot, house_answer_snapshot, status, phase_started_at, phase_deadline)
      values (v_game.id, v_question.id, 1, 1, 1, v_authors[1], v_authors[2],
        v_question.prompt, case when cardinality(v_authors) = 1 then v_question.house_answer end,
        'answering', v_now, v_now + interval '45 seconds')
      returning * into v_duel;
    update public.games set status = 'answering', phase_version = phase_version + 1,
      phase_started_at = v_duel.phase_started_at, phase_deadline = v_duel.phase_deadline
      where id = v_game.id returning * into v_game;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game), 'duel_id', v_duel.id,
    'duel_status', v_duel.status, 'server_time', clock_timestamp()
  ));
exception when others then
  raise log 'Adria phase3b_host_action failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo actualizar el duelo');
end
$$;

create or replace function public.get_game_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_me public.game_players%rowtype;
  v_participants jsonb;
  v_host boolean;
  v_duel public.duels%rowtype;
  v_demo jsonb;
  v_now timestamptz := statement_timestamp();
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
     or v_room.host_seen_at < v_now - interval '12 hours' then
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

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;
  if found then
    v_demo := jsonb_build_object(
      'duel_id', v_duel.id, 'status', v_duel.status, 'deadline', v_duel.phase_deadline,
      'mode', case when v_duel.player_b_id is null then 'house' else 'pair' end,
      'total', case when v_duel.player_b_id is null then 1 else 2 end,
      'submitted_count', (
        select count(*) from public.answers a where a.duel_id = v_duel.id
      )
    );
    if not v_host and v_me.player_id in (v_duel.player_a_id, v_duel.player_b_id) then
      v_demo := v_demo || jsonb_build_object('submitted', exists (
        select 1 from public.answers a
          where a.duel_id = v_duel.id and a.player_id = v_me.player_id
      ));
      if v_duel.status = 'answering' then
        v_demo := v_demo || jsonb_build_object('my_question', v_duel.prompt_snapshot);
      end if;
    elsif v_host and v_duel.status = 'closed' then
      v_demo := v_demo || jsonb_build_object(
        'question', v_duel.prompt_snapshot,
        'answers', (
          select jsonb_agg(jsonb_build_object(
            'player_id', author.id, 'display_name', gp.display_name,
            'answer_text', a.answer_text, 'submitted_at', a.submitted_at, 'is_house', false
          ) order by author.position)
          from (values (1, v_duel.player_a_id), (2, v_duel.player_b_id)) author(position, id)
          join public.game_players gp on gp.game_id = v_game.id and gp.player_id = author.id
          left join public.answers a on a.duel_id = v_duel.id and a.player_id = author.id
        ) || case when v_duel.player_b_id is null then jsonb_build_array(jsonb_build_object(
          'player_id', null, 'display_name', 'La casa',
          'answer_text', v_duel.house_answer_snapshot, 'submitted_at', null, 'is_house', true
        )) else '[]'::jsonb end
      );
    end if;
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game),
    'room', jsonb_build_object('id', v_room.id, 'code', v_room.code, 'status', v_room.status),
    'role', case when v_host then 'host' else 'player' end,
    'me', case when v_host then null else jsonb_build_object(
      'player_id', v_me.player_id, 'display_name', v_me.display_name, 'avatar_id', v_me.avatar_id
    ) end,
    'participants', v_participants,
    'server_time', v_now,
    'answer_demo', v_demo
  ));
exception when others then
  raise log 'Adria get_game_view failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo consultar la partida');
end
$$;

revoke all on function public.get_joinable_room(text), public.join_room(text, text, text),
  public.list_room_players(uuid), public.start_game(uuid), public.get_game_view(text)
  from public, anon, authenticated;
grant execute on function public.get_joinable_room(text), public.join_room(text, text, text),
  public.list_room_players(uuid), public.start_game(uuid), public.get_game_view(text)
  to authenticated;
revoke all on function game_private.phase3b_host_action(uuid, boolean)
  from public, anon, authenticated;

commit;
