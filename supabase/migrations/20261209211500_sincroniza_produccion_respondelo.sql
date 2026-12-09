-- Sincroniza el repositorio con producción (9 dic 2026). No cambia nada en producción.
-- Producción aplicó cinco migraciones de Respóndelo que no tenían archivo en el repositorio
-- (randomizar_preguntas_por_partida, ritmo_escritura_y_votacion, votacion_25_segundos,
--  aleatoriedad_concurso_y_final, priorizar_preguntas_no_usadas_en_sala) y nunca aplicó
-- 20261208100000_partida_actual_multi / 20261208101000_continuar_partidas_rpc.
-- Este archivo deja en el repositorio las definiciones exactas que hay en producción, verificadas
-- por MD5 del código, para que un entorno creado desde el repositorio reproduzca producción.
-- postgame_continue no existe en producción y ningún componente en uso la llama.

drop function if exists public.postgame_continue(uuid);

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
$function$;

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
$function$;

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
    join public.games g on g.room_id = r.id
    join public.duels d on d.game_id = g.id
    join public.game_players gp on gp.game_id = g.id and gp.user_id = v_uid
      and gp.player_id in (d.player_a_id, d.player_b_id)
    join public.players p on p.id = gp.player_id and p.status = 'active'
    where d.id = p_duel_id and r.host_user_id <> v_uid for update of r;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'Esta pregunta no está asignada a tu identidad');
  end if;

  select * into v_game from public.games where room_id = v_room.id for update;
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
  select r.* into v_room from public.rooms r join public.games g on g.room_id = r.id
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
    join public.games g on g.room_id = r.id join public.duels d on d.game_id = g.id
    where d.id = p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id = gp.player_id
        where gp.game_id = g.id and gp.user_id = v_uid and p.status = 'active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED', 'No perteneces a este duelo'); end if;
  select * into v_game from public.games where room_id = v_room.id for update;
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
    join public.games g on g.room_id=r.id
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
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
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

CREATE OR REPLACE FUNCTION game_private.open_match_batch(p_game_id uuid, p_round smallint, p_batch bigint, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_open boolean;
begin
  with inserted as (
    insert into public.duel_voting (duel_id,swapped,opened_at,deadline,revealed_at,outcome,winner,points_a,points_b)
    select d.id, x.swapped, p_now,
      case when x.can_vote then p_now+interval '25 seconds' end,
      case when not x.can_vote then p_now end,
      case when not x.can_vote then score.outcome end,
      case when not x.can_vote then score.winner end,
      case when not x.can_vote then score.points_a * (case when run.contest then d.round_number else 1 end) else 0 end,
      case when not x.can_vote then score.points_b * (case when run.contest then d.round_number else 1 end) else 0 end
    from public.duels d
    join public.match_runs run on run.game_id=d.game_id
    left join public.answers a on a.duel_id=d.id and a.player_id=d.player_a_id
    left join public.answers b on b.duel_id=d.id and b.player_id=d.player_b_id
    cross join lateral (
      select case when run.sequential then run.active_swapped else random()<0.5 end as swapped,
        a.duel_id is not null and (b.duel_id is not null or d.house_answer_snapshot is not null)
        and exists(select 1 from public.game_players gp join public.players p on p.id=gp.player_id
          where gp.game_id=d.game_id and p.status='active'
            and gp.player_id<>d.player_a_id and gp.player_id is distinct from d.player_b_id) as can_vote
    ) x
    cross join lateral game_private.match_score(
      case when x.swapped then b.duel_id is not null or d.house_answer_snapshot is not null else a.duel_id is not null end,
      case when x.swapped then a.duel_id is not null else b.duel_id is not null or d.house_answer_snapshot is not null end,
      0,0,not x.swapped or d.player_b_id is not null,x.swapped or d.player_b_id is not null,
      case when run.contest then 1::smallint else d.round_number end
    ) score
    where d.game_id=p_game_id and d.round_number=p_round and d.batch_order=p_batch
      and (not run.sequential or d.id=run.active_duel_id)
    returning deadline
  )
  select coalesce(bool_or(deadline is not null),false) into v_open from inserted;
  return v_open;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.contest_schedule(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  n integer;
  ordinary_needed integer;
  final_needed integer;
  house_ordinary integer;
  house_final integer;
begin
  select count(*) into n from public.game_players where game_id=p_game_id;
  if n=0 then return false; end if;
  ordinary_needed := case when n=1 then 4 else 2*n end;
  final_needed := (n+1)/2;
  house_ordinary := case when n=1 then 4 else 0 end;
  house_final := n%2;
  if (select count(*) from public.questions where published and answer_type='free_text')<ordinary_needed
    or (select count(*) from public.questions where published and answer_type='free_text' and house_answer is not null)<house_ordinary
    or (select count(*) from public.questions where published and answer_type='final_triple')<final_needed
    or (select count(*) from public.questions where published and answer_type='final_triple' and house_answer is not null
      and house_lines is not null)<house_final
  then return false; end if;

  with ring as (
    select r as round_no,
      case when n=1 then i when n%2=1 and i=n then 3 else 1+(i-1)%2 end as turn_no,
      i as pair_no,
      case when n=1 then 1 else 1+(i+r-2)%n end as a,
      case when n=1 then null else 1+(i+r-1)%n end as b
      from generate_series(1,2) r cross join generate_series(1,case when n=1 then 2 else n end) i
    union all
    select 3,1,i,null::integer,null::integer
      from generate_series(0,(n-1)/2) i
  ), final_pairs as (
    -- In the final, successive pairs use a single rotation, with one house
    -- opponent if the number of humans is odd.
    select round_no,turn_no,pair_no,
      case when round_no=3 then 1+(2*pair_no+2)%n else a end as a,
      case when round_no=3 then
        case when 2*pair_no+2<=n then 1+(2*pair_no+3)%n end
      else b end as b
    from ring
  ), numbered as (
    select *,row_number() over(partition by round_no order by turn_no,pair_no) as round_slot,
      row_number() over(partition by round_no=3,b is null order by round_no,turn_no,pair_no) as category_slot
    from final_pairs
  ), reserve as materialized (
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='free_text' and house_answer is not null order by nslot limit house_ordinary)
    union all
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='final_triple' and house_answer is not null and house_lines is not null order by nslot limit house_final)
  ), normal as (
    select q.*,row_number() over(partition by answer_type order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot
    from public.questions q where published and not exists(select 1 from reserve h where h.id=q.id)
  ), catalog as (
    select id,prompt,house_answer,house_lines,answer_type,nslot,true as house from reserve
    union all select id,prompt,house_answer,house_lines,answer_type,nslot,false from normal
  ), roster as (
    select player_id,row_number() over(order by seat_number) as pos from public.game_players where game_id=p_game_id
  )
  insert into public.duels(game_id,question_id,round_number,answer_turn,duel_order,batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,house_lines_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,q.id,s.round_no,s.turn_no,s.pair_no+1,(s.round_slot-1)/3+1,
    a.player_id,b.player_id,q.prompt,case when q.house then q.house_answer end,
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '90 seconds'
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.match_schedule(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_size bigint;
  v_house_needed bigint;
  v_total bigint;
  v_rows bigint;
begin
  select count(*) into v_size from public.game_players where game_id=p_game_id;
  if v_size=0 then return false; end if;
  v_house_needed := case when v_size=1 then 9 when v_size%2=1 then 3 else 0 end;
  v_total := (9*v_size+v_house_needed)/2;
  if (select count(*) from public.questions where published and answer_type='free_text') < v_total
    or (select count(*) from public.questions where published and answer_type='free_text' and house_answer is not null) < v_house_needed
  then return false; end if;

  with schedule as (
    select r::smallint as round_no, p.*,
      row_number() over (partition by (p.position_b is null) order by r,p.turn_no,p.position_a) as category_no,
      (row_number() over (partition by r order by p.turn_no,p.position_a)-1)/3+1 as batch_no
    from generate_series(1,3) r
    cross join lateral game_private.match_pairings(v_size,r) p
  ), roster as (
    select player_id,row_number() over(order by seat_number) as position
    from public.game_players where game_id=p_game_id
  ), house as materialized (
    select q.*, row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as n
    from (select * from public.questions q where published and answer_type='free_text' and house_answer is not null
      order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random() limit v_house_needed) q
  ), ordinary as (
    select q.*, row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as n from public.questions q
    where q.published and q.answer_type='free_text' and not exists(select 1 from house where id=q.id)
  )
  insert into public.duels(game_id, question_id, round_number, answer_turn, duel_order, batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,coalesce(h.id,o.id),s.round_no,s.turn_no,s.position_a,s.batch_no,
    a.player_id,b.player_id,coalesce(h.prompt,o.prompt),h.house_answer,'answering',p_now,p_now+interval '90 seconds'
  from schedule s
  join roster a on a.position=s.position_a
  left join roster b on b.position=s.position_b
  left join house h on s.position_b is null and h.n=s.category_no
  left join ordinary o on s.position_b is not null and o.n=s.category_no;
  get diagnostics v_rows = row_count;
  if v_rows <> v_total then raise exception 'Incomplete match schedule'; end if;
  return true;
end
$function$;
