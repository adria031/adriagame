-- Bloque 4: permitir varias partidas por sala preservando una única activa.
-- MIGRACIÓN COORDINADA PENDIENTE DE VALIDACIÓN. NO APLICAR SIN TESTS.
-- Los identificadores y restricciones historicos permanecen intactos.
alter table public.games add column is_current boolean not null default true;
alter table public.games drop constraint games_room_id_key;
create unique index games_one_current_per_room on public.games(room_id) where is_current;

-- Adaptación de game_private.can_receive
CREATE OR REPLACE FUNCTION game_private.can_receive(p_topic text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
                  where g.room_id = r.id and g.is_current=true and gp.user_id = v_uid and gp.player_id = p.id
              ))
            )
        ))
  );
end
$function$;


-- Adaptación de game_private.get_pilot_game_view_to_3c
CREATE OR REPLACE FUNCTION game_private.get_pilot_game_view_to_3c(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_me public.game_players%rowtype;
  v_participants jsonb;
  v_host boolean;
  v_duel public.duels%rowtype;
  v_demo jsonb;
  v_voting jsonb;
  v_ballot public.duel_voting%rowtype;
  v_eligible boolean;
  v_options jsonb;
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
  select * into v_game from public.games where room_id = v_room.id and is_current=true;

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
    end if;

    select * into v_ballot from public.duel_voting where duel_id = v_duel.id;
    if found then
      v_eligible := not v_host and v_me.player_id is not null
        and v_me.player_id is distinct from v_duel.player_a_id
        and v_me.player_id is distinct from v_duel.player_b_id;
      v_voting := jsonb_build_object(
        'duel_id', v_duel.id, 'deadline', v_ballot.deadline,
        'status', case when v_ballot.outcome is null then 'voting' else 'revealed' end,
        'can_vote', v_eligible and v_ballot.outcome is null,
        'my_vote', (
          select choice from public.duel_votes
            where duel_id = v_duel.id and voter_player_id = v_me.player_id
        )
      );
      if (v_ballot.outcome is null and (v_host or v_eligible))
        or (v_ballot.outcome is not null and v_host) then
        select jsonb_agg(
          jsonb_build_object('option', opt.label, 'text',
            case when opt.player_id is null then v_duel.house_answer_snapshot else a.answer_text end
          ) || case when v_ballot.outcome is null then '{}'::jsonb else jsonb_build_object(
            'author_name', coalesce(gp.display_name, 'La casa'), 'is_house', opt.player_id is null,
            'votes', case opt.label when 'A' then v_ballot.votes_a else v_ballot.votes_b end,
            'points', case opt.label when 'A' then v_ballot.points_a else v_ballot.points_b end
          ) end order by opt.label
        ) into v_options
        from (values
          ('A', case when v_ballot.swapped then v_duel.player_b_id else v_duel.player_a_id end),
          ('B', case when v_ballot.swapped then v_duel.player_a_id else v_duel.player_b_id end)
        ) opt(label, player_id)
        left join public.answers a on a.duel_id = v_duel.id and a.player_id = opt.player_id
        left join public.game_players gp on gp.game_id = v_game.id and gp.player_id = opt.player_id;
        v_voting := v_voting || jsonb_build_object('question', v_duel.prompt_snapshot, 'options', v_options);
      end if;
      if v_ballot.outcome is not null then
        v_voting := v_voting || jsonb_build_object('outcome', v_ballot.outcome, 'winner', v_ballot.winner);
        if not v_host then
          v_voting := v_voting || jsonb_build_object('my_points', case
            when v_me.player_id = v_duel.player_a_id then
              case when v_ballot.swapped then v_ballot.points_b else v_ballot.points_a end
            when v_me.player_id = v_duel.player_b_id then
              case when v_ballot.swapped then v_ballot.points_a else v_ballot.points_b end
            else 0
          end);
        end if;
      end if;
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
    'answer_demo', v_demo,
    'voting_demo', v_voting
  ));
exception when others then
  raise log 'Adria get_game_view failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo consultar la partida');
end
$function$;


-- Adaptación de game_private.phase3b_host_action
CREATE OR REPLACE FUNCTION game_private.phase3b_host_action(p_game_id uuid, p_close boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
    join public.games g on g.room_id = r.id and g.is_current=true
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
$function$;


-- Adaptación de game_private.phase3c_host_action
CREATE OR REPLACE FUNCTION game_private.phase3c_host_action(p_game_id uuid, p_close boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_swapped boolean;
  v_has_a boolean;
  v_has_b boolean;
  v_voters bigint;
  v_now timestamptz;
  v_outcome text;
  v_winner text;
  v_points_a integer := 0;
  v_points_b integer := 0;
  v_votes_a bigint := 0;
  v_votes_b bigint := 0;
  v_multiplier integer;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id = r.id and g.is_current=true
    where g.id = p_game_id and r.host_user_id = v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión'); end if;
  select * into v_game from public.games where id = p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;
  if not found or v_duel.status <> 'closed' then
    return game_private.fail('INVALID_PHASE', 'Cierra primero el turno de respuestas');
  end if;
  select * into v_ballot from public.duel_voting where duel_id = v_duel.id;
  v_multiplier := case when v_duel.round_number = 3 then 2 else 1 end;

  if not p_close and v_ballot.duel_id is null then
    if v_game.status <> 'answer_demo_closed' then
      return game_private.fail('INVALID_PHASE', 'La votación no puede empezar en esta fase');
    end if;
    select exists (select 1 from public.answers where duel_id = v_duel.id and player_id = v_duel.player_a_id),
      v_duel.house_answer_snapshot is not null or exists (
        select 1 from public.answers where duel_id = v_duel.id and player_id = v_duel.player_b_id
      )
      into v_has_a, v_has_b;
    select count(*) into v_voters
      from public.game_players gp
      join public.players p on p.id = gp.player_id and p.status = 'active'
      where gp.game_id = v_game.id and gp.user_id <> v_room.host_user_id
        and gp.player_id <> v_duel.player_a_id and gp.player_id is distinct from v_duel.player_b_id;

    v_swapped := random() < 0.5;
    if not v_has_a and not v_has_b then
      v_outcome := 'no_answers';
    elsif v_has_a <> v_has_b then
      v_outcome := 'forfeit';
      v_winner := case when v_has_a <> v_swapped then 'A' else 'B' end;
      if v_has_a or v_duel.player_b_id is not null then
        if v_winner = 'A' then v_points_a := 1000; else v_points_b := 1000; end if;
      end if;
    elsif v_voters = 0 then
      v_outcome := 'no_votes';
    end if;

    v_now := clock_timestamp();
    insert into public.duel_voting (duel_id, swapped, opened_at, deadline, revealed_at, outcome, winner, points_a, points_b)
      values (v_duel.id, v_swapped, v_now, case when v_outcome is null then v_now + interval '45 seconds' end,
        case when v_outcome is not null then v_now end, v_outcome, v_winner,
        v_points_a * v_multiplier, v_points_b * v_multiplier)
      returning * into v_ballot;

    update public.games set status = case when v_ballot.outcome is null then 'voting' else 'vote_demo_revealed' end,
      phase_version = phase_version + 1, phase_started_at = v_now, phase_deadline = v_ballot.deadline
      where id = v_game.id;
    perform game_private.phase3b_notify(v_room.id);

  elsif p_close and v_ballot.duel_id is null then
    return game_private.fail('INVALID_PHASE', 'La votación aún no se ha iniciado');
  elsif p_close and v_ballot.outcome is null then
    if v_game.status <> 'voting' then return game_private.fail('INVALID_PHASE', 'No hay votación abierta'); end if;
    if v_now < v_ballot.deadline then
      return game_private.fail('DEADLINE_NOT_REACHED', 'La votación sigue abierta');
    end if;
    select count(*) filter (where choice = 'A'), count(*) filter (where choice = 'B')
      into v_votes_a, v_votes_b from public.duel_votes where duel_id = v_duel.id;

    if v_votes_a + v_votes_b = 0 then
      v_outcome := 'no_votes';
    elsif v_votes_a = v_votes_b then
      v_outcome := 'tie';
      v_points_a := 500;
      v_points_b := 500;
    else
      v_outcome := 'winner';
      if v_votes_a > v_votes_b then
        v_winner := 'A';
        v_points_a := 1000;
      else
        v_winner := 'B';
        v_points_b := 1000;
      end if;
    end if;
    if v_duel.player_b_id is null then
      if v_ballot.swapped then v_points_a := 0; else v_points_b := 0; end if;
    end if;

    update public.duel_voting
      set outcome = v_outcome, winner = v_winner, revealed_at = v_now,
        votes_a = v_votes_a, votes_b = v_votes_b,
        points_a = v_points_a * v_multiplier, points_b = v_points_b * v_multiplier
      where duel_id = v_duel.id returning * into v_ballot;
    update public.games set status = 'vote_demo_revealed', phase_version = phase_version + 1,
      phase_started_at = v_now, phase_deadline = null where id = v_game.id;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object('duel_id', v_duel.id,
    'status', case when v_ballot.outcome is null then 'voting' else 'revealed' end,
    'deadline', v_ballot.deadline, 'server_time', v_now));
exception when others then
  raise log 'Adria phase3c_host_action failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo actualizar la votación');
end
$function$;


-- Adaptación de public.cast_vote
CREATE OR REPLACE FUNCTION public.cast_vote(p_duel_id uuid, p_choice text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_player uuid;
  v_vote public.duel_votes%rowtype;
  v_now timestamptz;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED', 'Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id and g.is_current=true join public.duels d on d.game_id = g.id
    where d.id = p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id = gp.player_id
        where gp.game_id = g.id and gp.user_id = v_uid and p.status = 'active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED', 'No perteneces a este duelo'); end if;
  select * into v_game from public.games where room_id = v_room.id and is_current=true for update;
  select * into v_duel from public.duels where id = p_duel_id and game_id = v_game.id;
  select gp.player_id into v_player from public.game_players gp join public.players p on p.id = gp.player_id
    where gp.game_id = v_game.id and gp.user_id = v_uid and p.status = 'active';
  if not found or v_room.host_user_id = v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a este duelo');
  end if;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;
  if v_player = v_duel.player_a_id or v_player = v_duel.player_b_id then
    return game_private.fail('NOT_ELIGIBLE_TO_VOTE', 'No puedes votar en tu propio duelo');
  end if;
  if p_choice is null or p_choice not in ('A', 'B') then
    return game_private.fail('INVALID_VOTE', 'Elige una de las dos respuestas');
  end if;

  select * into v_vote from public.duel_votes where duel_id = p_duel_id and voter_player_id = v_player;
  if found then
    if v_vote.choice <> p_choice then
      return game_private.fail('VOTE_ALREADY_CAST', 'Tu voto ya está confirmado');
    end if;
  else
    select * into v_ballot from public.duel_voting where duel_id = p_duel_id;
    if v_ballot.deadline is not null and v_now >= v_ballot.deadline then
      return game_private.fail('VOTE_DEADLINE_PASSED', 'Se acabó el tiempo para votar');
    end if;
    if v_ballot.duel_id is null or v_ballot.outcome is not null or v_game.status <> 'voting' then
      return game_private.fail('INVALID_PHASE', 'La votación no está abierta');
    end if;
    insert into public.duel_votes (duel_id, voter_player_id, choice, submitted_at)
      values (p_duel_id, v_player, p_choice, v_now) returning * into v_vote;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object('duel_id', p_duel_id,
    'choice', v_vote.choice, 'submitted_at', v_vote.submitted_at));
exception when others then
  raise log 'Adria cast_vote failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo confirmar el voto');
end
$function$;


-- Adaptación de public.heartbeat_player
CREATE OR REPLACE FUNCTION public.heartbeat_player(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
      where g.room_id = v_room.id and g.is_current=true and gp.user_id = v_uid and gp.player_id = v_player.id
  ) then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta partida');
  end if;

  update public.players set last_seen_at = v_now where id = v_player.id;
  return game_private.done(jsonb_build_object('player_status', 'active', 'server_time', v_now));
exception when others then
  raise log 'Adria heartbeat_player failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo renovar la conexión');
end
$function$;


-- Adaptación de public.match_command
CREATE OR REPLACE FUNCTION public.match_command(p_game_id uuid, p_action text, p_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game record;
  v_run record;
  v_now timestamptz;
  v_timed boolean;
  v_next public.duels%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id and g.is_current=true
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  select * into v_game from public.games where id=p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  select * into v_run from public.match_runs where game_id=p_game_id;
  if p_version is null or p_version>v_game.phase_version then
    return game_private.fail('STALE_PHASE','Actualiza el estado de la partida');
  end if;
  if p_version<v_game.phase_version then
    return game_private.done(jsonb_build_object('phase',v_run.phase,'version',v_game.phase_version,'applied',false));
  end if;

  if p_action='start' then
    if v_game.status<>'starting' or v_run.game_id is not null then
      return game_private.fail('INVALID_PHASE','La partida ya tiene un modo iniciado');
    end if;
    if not game_private.contest_schedule(p_game_id,v_now) then
      return game_private.fail('NO_QUESTIONS_AVAILABLE','El catálogo no alcanza para este grupo');
    end if;
    insert into public.match_runs(game_id,phase,step) values(p_game_id,'answering',1) returning * into v_run;
    v_game.status := 'match_playing';
    v_game.phase_deadline := clock_timestamp()+interval '45 seconds';
  elsif v_run.game_id is null or v_run.phase='finished' then
    return game_private.fail('INVALID_PHASE','La partida no está activa');
  elsif p_action='pause' then
    if v_run.pause_remaining is not null or v_game.phase_deadline is null then
      return game_private.fail('INVALID_PHASE','No hay un plazo activo que pausar');
    end if;
    if v_now>=v_game.phase_deadline then
      return game_private.fail('DEADLINE_REACHED','El plazo ha terminado; avanza la fase');
    end if;
    v_run.pause_remaining := v_game.phase_deadline-v_now;
    v_game.phase_deadline := null;
  elsif p_action='resume' then
    if v_run.pause_remaining is null then return game_private.fail('INVALID_PHASE','La partida no está pausada'); end if;
    v_game.phase_deadline := v_now+v_run.pause_remaining;
    v_run.pause_remaining := null;
    if v_run.phase='voting' then
      update public.duel_voting v set deadline=v_game.phase_deadline from public.duels d
        where d.id=v.duel_id and d.game_id=p_game_id and d.round_number=v_game.round_number
          and d.batch_order=v_run.step and v.outcome is null
          and (not v_run.sequential or d.id=v_run.active_duel_id);
    end if;
  elsif p_action='advance' then
    if v_run.pause_remaining is not null then return game_private.fail('MATCH_PAUSED','Reanuda la partida primero'); end if;
    if v_game.phase_deadline is not null and v_now<v_game.phase_deadline
      and not (v_run.sequential and v_run.phase='voting'
        and game_private.match_duel_all_voted(v_run.active_duel_id))
      and not (v_run.contest and v_run.phase='answering'
        and game_private.contest_all_answered(p_game_id,v_game.round_number,v_run.step)) then
      return game_private.fail('DEADLINE_NOT_REACHED','La fase sigue abierta');
    end if;
    case v_run.phase
      when 'answering' then
        update public.duels set status='closed',closed_at=v_now,
          phase_deadline=case when v_run.contest then least(v_now,phase_deadline) else phase_deadline end
          where game_id=p_game_id and round_number=v_game.round_number and answer_turn=v_run.step;
        if exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and answer_turn=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_game.phase_deadline := v_now+interval '45 seconds';
        elsif v_run.sequential then
          select * into strict v_next from public.duels
          where game_id=p_game_id and round_number=v_game.round_number
          order by answer_turn,duel_order limit 1;
          v_run.step := v_next.batch_order;
          v_run.active_duel_id := v_next.id;
          v_run.active_swapped := random()<0.5;
          v_run.phase := 'question';
          v_run.visible_lines := 1;
          v_game.phase_deadline := v_now+interval '2.5 seconds';
        else
          v_run.step := 1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,1,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
        end if;
      when 'question' then
        v_run.phase := 'option_a';
        v_game.phase_deadline := v_now+interval '2.5 seconds';
      when 'option_a' then
        if v_run.contest and v_game.round_number=3 and v_run.visible_lines<3 then
          v_run.visible_lines := v_run.visible_lines+1;
        else
          v_run.phase := 'option_b';
          v_run.visible_lines := 1;
        end if;
        v_game.phase_deadline := v_now+interval '2.5 seconds';
      when 'option_b' then
        if v_run.contest and v_game.round_number=3 and v_run.visible_lines<3 then
          v_run.visible_lines := v_run.visible_lines+1;
          v_game.phase_deadline := v_now+interval '2.5 seconds';
        else
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
        end if;
      when 'voting' then
        perform game_private.reveal_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
        v_run.phase := 'reveal';
        v_game.phase_deadline := null;
      when 'reveal' then
        if v_run.sequential then
          select next.* into v_next from public.duels next
          join public.duels current on current.id=v_run.active_duel_id
          where next.game_id=p_game_id and next.round_number=v_game.round_number
            and (next.answer_turn,next.duel_order)>(current.answer_turn,current.duel_order)
          order by next.answer_turn,next.duel_order limit 1;
          if found then
            v_run.step := v_next.batch_order;
            v_run.active_duel_id := v_next.id;
            v_run.active_swapped := random()<0.5;
            v_run.phase := 'question';
            v_run.visible_lines := 1;
            v_game.phase_deadline := v_now+interval '2.5 seconds';
          else
            v_run.active_duel_id := null;
            v_run.active_swapped := null;
            v_run.phase := 'round_result';
          end if;
        elsif exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and batch_order=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
        else
          v_run.phase := 'round_result';
        end if;
      when 'round_result' then
        if v_game.round_number=3 then
          v_run.phase := 'finished';
          v_game.finished_at := v_now;
        else
          v_game.round_number := v_game.round_number+1;
          v_run.phase := 'answering';
          v_run.step := 1;
          v_game.phase_deadline := v_now+interval '45 seconds';
        end if;
      else
        return game_private.fail('INVALID_PHASE','Fase desconocida');
    end case;
  else
    return game_private.fail('INVALID_ACTION','Acción desconocida');
  end if;

  if v_run.phase='answering' and v_game.phase_deadline is not null
     and p_action in ('start','advance','resume') then
    update public.duels set phase_deadline=v_game.phase_deadline
      where game_id=p_game_id and round_number=v_game.round_number and answer_turn=v_run.step;
  end if;
  update public.match_runs set phase=v_run.phase,step=v_run.step,pause_remaining=v_run.pause_remaining,
    active_duel_id=v_run.active_duel_id,active_swapped=v_run.active_swapped,visible_lines=v_run.visible_lines
    where game_id=p_game_id;
  update public.games set status=v_game.status,round_number=v_game.round_number,
    phase_deadline=v_game.phase_deadline,phase_started_at=v_now,
    phase_version=phase_version+1,finished_at=v_game.finished_at where id=p_game_id
    returning * into v_game;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'phase',v_run.phase,'version',v_game.phase_version,'applied',true));
exception when others then
  raise log 'Adria match_command failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo actualizar la partida');
end
$function$;


-- Adaptación de public.match_submit
CREATE OR REPLACE FUNCTION public.match_submit(p_duel_id uuid, p_kind text, p_value text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_run public.match_runs%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_player uuid;
  v_is_author boolean;
  v_now timestamptz;
  v_prior text;
  v_value text;
  v_lines text[];
  v_final boolean;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id and g.is_current=true
    join public.duels d on d.game_id=g.id
    where d.id=p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id=gp.player_id
        where gp.game_id=g.id and gp.user_id=v_uid and p.status='active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  select * into v_game from public.games where room_id=v_room.id and is_current=true for update;
  select * into v_run from public.match_runs where game_id=v_game.id;
  select * into v_duel from public.duels where id=p_duel_id and game_id=v_game.id;
  select gp.player_id into v_player from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=v_game.id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then return game_private.fail('NOT_AUTHORIZED','Acceso denegado'); end if;
  v_now := clock_timestamp();
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  if v_duel.id is null or v_run.game_id is null then return game_private.fail('INVALID_PHASE','Duelo no disponible'); end if;

  v_is_author := v_player=v_duel.player_a_id or v_player is not distinct from v_duel.player_b_id;
  v_final := v_run.contest and v_duel.round_number=3;
  if p_kind='answer' then
    if not v_is_author then return game_private.fail('NOT_AUTHORIZED','Pregunta ajena'); end if;
    if v_final then
      begin
        if jsonb_typeof(p_value::jsonb) is distinct from 'array' or jsonb_array_length(p_value::jsonb)<>3
          or exists(select 1 from jsonb_array_elements(p_value::jsonb) element where jsonb_typeof(element)<>'string')
        then return game_private.fail('INVALID_ANSWER','Escribe tres remates'); end if;
        select array_agg(regexp_replace(line,'^[[:space:]]+|[[:space:]]+$','','g') order by pos)
          into v_lines from jsonb_array_elements_text(p_value::jsonb) with ordinality item(line,pos);
        if exists(select 1 from unnest(v_lines) line where char_length(line) not between 1 and 200)
        then return game_private.fail('INVALID_ANSWER','Escribe tres remates de 1 a 200 caracteres'); end if;
      exception when invalid_text_representation then
        return game_private.fail('INVALID_ANSWER','Escribe tres remates');
      end;
      v_value := to_jsonb(v_lines)::text;
      select to_jsonb(lines)::text into v_prior from public.answers where duel_id=p_duel_id and player_id=v_player;
    else
      v_value := regexp_replace(p_value,'^[[:space:]]+|[[:space:]]+$','','g');
      if v_value is null or char_length(v_value) not between 1 and 200 then
        return game_private.fail('INVALID_ANSWER','Escribe entre 1 y 200 caracteres');
      end if;
      select answer_text into v_prior from public.answers where duel_id=p_duel_id and player_id=v_player;
    end if;
  elsif p_kind='vote' then
    if v_is_author then return game_private.fail('NOT_ELIGIBLE_TO_VOTE','No puedes votar en tu propio duelo'); end if;
    if p_value is null or p_value not in ('A','B') then return game_private.fail('INVALID_VOTE','Elige A o B'); end if;
    v_value := p_value;
    select choice into v_prior from public.duel_votes where duel_id=p_duel_id and voter_player_id=v_player;
  else
    return game_private.fail('INVALID_ACTION','Tipo de envío desconocido');
  end if;

  if v_prior is not null then
    if v_prior<>v_value then
      return game_private.fail(case when p_kind='answer' then 'ANSWER_ALREADY_SUBMITTED' else 'VOTE_ALREADY_CAST' end,
        'Ya se confirmó un envío y no puede modificarse');
    end if;
    return game_private.done(jsonb_build_object('duel_id',p_duel_id,'accepted',true,'replayed',true));
  end if;
  if v_run.pause_remaining is not null then return game_private.fail('MATCH_PAUSED','La partida está pausada'); end if;
  if v_duel.round_number<>v_game.round_number or v_game.phase_deadline is null then
    return game_private.fail('INVALID_PHASE','El duelo no admite envíos');
  end if;
  if v_now>=v_game.phase_deadline then
    return game_private.fail(case when p_kind='answer' then 'ANSWER_DEADLINE_PASSED' else 'VOTE_DEADLINE_PASSED' end,'Se acabó el tiempo');
  end if;

  if p_kind='answer' and v_run.phase='answering' and v_duel.answer_turn=v_run.step then
    insert into public.answers(duel_id,player_id,answer_text,submitted_at,lines)
      values(p_duel_id,v_player,case when v_final then v_lines[1] else v_value end,v_now,v_lines);
  elsif p_kind='vote' and v_run.phase='voting' and v_duel.batch_order=v_run.step
    and (not v_run.sequential or v_duel.id=v_run.active_duel_id) then
    select * into v_ballot from public.duel_voting where duel_id=p_duel_id;
    if not found or v_ballot.outcome is not null then return game_private.fail('INVALID_PHASE','Este duelo no admite votos'); end if;
    insert into public.duel_votes(duel_id,voter_player_id,choice,submitted_at) values(p_duel_id,v_player,v_value,v_now);
  else
    return game_private.fail('INVALID_PHASE','El duelo no admite envíos');
  end if;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object('duel_id',p_duel_id,'accepted',true,'replayed',false));
exception when others then
  raise log 'Adria match_submit failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo confirmar el envío');
end
$function$;


-- Adaptación de public.postgame_ballot_advance
CREATE OR REPLACE FUNCTION public.postgame_ballot_advance(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_closed boolean;
  v_ballot game_private.postgame_ballots%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id and g.is_current=true
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  if not found then return game_private.fail('INVALID_PHASE','No hay votación'); end if;
  v_closed := game_private.close_postgame_ballot(p_game_id,clock_timestamp());
  if v_closed then perform game_private.phase3b_notify(v_room.id); end if;
  return game_private.done(jsonb_build_object('changed',v_closed));
exception when others then
  raise log 'Adria postgame ballot advance failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo avanzar la votación');
end
$function$;


-- Adaptación de public.postgame_ballot_cast
CREATE OR REPLACE FUNCTION public.postgame_ballot_cast(p_game_id uuid, p_choice text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_player uuid;
  v_prior text;
  v_now timestamptz := clock_timestamp();
  v_closed boolean;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id and g.is_current=true
    where g.id=p_game_id for update of r;
  if not found or v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','Sala no disponible'); end if;
  select gp.player_id into v_player from public.game_players gp
    join public.players p on p.id=gp.player_id and p.user_id=gp.user_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then
    return game_private.fail('NOT_AUTHORIZED','No eres participante de esta partida');
  end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id for update;
  if not found or v_ballot.status not in ('open','runoff') then
    return game_private.fail('INVALID_PHASE','La votación no está abierta');
  end if;
  if v_now>=v_ballot.deadline then
    perform game_private.close_postgame_ballot(p_game_id,v_now);
    perform game_private.phase3b_notify(v_room.id);
    return game_private.fail('DEADLINE_REACHED','El tiempo de votación ha terminado');
  end if;
  if p_choice is null or not p_choice=any(v_ballot.options) then
    return game_private.fail('INVALID_CHOICE','Opción no disponible');
  end if;
  select choice into v_prior from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round and player_id=v_player;
  if found then
    if v_prior=p_choice then
      return game_private.done(jsonb_build_object('accepted',true,'replayed',true));
    end if;
    return game_private.fail('VOTE_LOCKED','Ya has votado');
  end if;
  insert into game_private.postgame_ballot_votes(game_id,ballot_round,player_id,choice)
    values(p_game_id,v_ballot.ballot_round,v_player,p_choice);
  v_closed := game_private.close_postgame_ballot(p_game_id,v_now);
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'accepted',true,'replayed',false,'round',v_ballot.ballot_round,'closed',v_closed));
exception when others then
  raise log 'Adria postgame ballot cast failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo registrar el voto');
end
$function$;


-- Adaptación de public.postgame_ballot_open
CREATE OR REPLACE FUNCTION public.postgame_ballot_open(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_phase text;
  v_ballot game_private.postgame_ballots%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id and g.is_current=true
    where g.id=p_game_id and r.host_user_id=v_uid
    for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  if v_room.status<>'playing' or v_room.host_seen_at<clock_timestamp()-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then
    return game_private.fail('INVALID_PHASE','La ceremonia no ha terminado');
  end if;
  -- When a podium tie exists, an extra question must be resolved first.
  if jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))>0 then
    return game_private.fail('PODIUM_TIE','Primero hay que resolver el empate del podio');
  end if;
  insert into game_private.postgame_ballots(game_id,room_id,deadline)
    values(p_game_id,v_room.id,clock_timestamp()+interval '30 seconds')
    on conflict(game_id) do nothing;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'game_id',p_game_id,'status',v_ballot.status,'round',v_ballot.ballot_round,'created',v_ballot.status='open'));
exception when others then
  raise log 'Adria postgame ballot open failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo abrir la votación');
end
$function$;


-- Adaptación de public.postgame_ballot_view
CREATE OR REPLACE FUNCTION public.postgame_ballot_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_me uuid;
  v_prior text;
  v_received integer;
  v_eligible integer;
  v_tally jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id and g.is_current=true where g.id=p_game_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  if v_room.host_user_id<>v_uid then
    select gp.player_id into v_me from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
    if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  if not found then return game_private.done(jsonb_build_object('available',false)); end if;
  select choice into v_prior from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round and player_id=v_me;
  select count(*) into v_received from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round;
  select count(*) into v_eligible from public.game_players gp
    join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and p.status='active';

  if v_ballot.status in ('resolved','unresolved') then
    select coalesce(jsonb_object_agg(o.choice,o.votes),'{}'::jsonb) into v_tally
    from (
      select option.choice,count(v.choice)::integer as votes
      from unnest(v_ballot.options) option(choice)
      left join game_private.postgame_ballot_votes v
        on v.game_id=p_game_id and v.ballot_round=v_ballot.ballot_round
        and v.choice=option.choice
      group by option.choice
    ) o;
  else
    v_tally := null;
  end if;
  return game_private.done(jsonb_build_object(
    'available',true,'status',v_ballot.status,'round',v_ballot.ballot_round,
    'options',v_ballot.options,'deadline',v_ballot.deadline,
    'votes_cast',v_received,'eligible',v_eligible,
    'my_vote',v_prior,'winner',v_ballot.winning_option,
    'tally',v_tally));
exception when others then
  raise log 'Adria postgame ballot view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar la votación');
end
$function$;


-- Adaptación de public.start_game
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
  if v_room.status not in ('lobby', 'playing')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_game from public.games where room_id = v_room.id and is_current=true;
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
$function$;


-- Adaptación de public.submit_answer
CREATE OR REPLACE FUNCTION public.submit_answer(p_duel_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_player_id uuid;
  v_answer public.answers%rowtype;
  v_text text := regexp_replace(p_text, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id and g.is_current=true
    join public.duels d on d.game_id = g.id
    join public.game_players gp on gp.game_id = g.id and gp.user_id = v_uid
      and gp.player_id in (d.player_a_id, d.player_b_id)
    join public.players p on p.id = gp.player_id and p.status = 'active'
    where d.id = p_duel_id and r.host_user_id <> v_uid for update of r;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'Esta pregunta no está asignada a tu identidad');
  end if;

  select * into v_game from public.games where room_id = v_room.id and is_current=true for update;
  select * into v_duel from public.duels where id = p_duel_id and game_id = v_game.id;
  select gp.player_id into v_player_id from public.game_players gp
    join public.players p on p.id = gp.player_id and p.status = 'active'
    where gp.game_id = v_game.id and gp.user_id = v_uid
      and gp.player_id in (v_duel.player_a_id, v_duel.player_b_id);
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'Esta pregunta no está asignada a tu identidad');
  end if;

  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;
  if v_text is null or char_length(v_text) not between 1 and 200 then
    return game_private.fail('INVALID_ANSWER', 'Escribe entre 1 y 200 caracteres');
  end if;

  select * into v_answer from public.answers
    where duel_id = v_duel.id and player_id = v_player_id;
  if found then
    if v_answer.answer_text <> v_text then
      return game_private.fail('ANSWER_ALREADY_SUBMITTED', 'Tu respuesta ya está confirmada');
    end if;
    -- El reintento idéntico recupera el recibo original, incluso tras el plazo.
  else
    if v_now >= v_duel.phase_deadline then
      return game_private.fail('ANSWER_DEADLINE_PASSED', 'Se acabó el tiempo');
    end if;
    if v_game.status <> 'answering' or v_duel.status <> 'answering' then
      return game_private.fail('INVALID_PHASE', 'El duelo no admite respuestas');
    end if;
    insert into public.answers (duel_id, player_id, answer_text, submitted_at)
      values (v_duel.id, v_player_id, v_text, v_now) returning * into v_answer;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object(
    'duel_id', v_duel.id, 'submitted', true, 'submitted_at', v_answer.submitted_at
  ));
exception when others then
  raise log 'Adria submit_answer failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo confirmar la respuesta');
end
$function$;

