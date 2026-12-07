-- Every mobile submission carries the exact tie-question turn.
-- Confirmed requests can be safely replayed after reconnecting.
CREATE OR REPLACE FUNCTION public.podium_tie_submit(p_game_id uuid, p_turn integer, p_answer text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_state game_private.podium_tiebreaks%rowtype;
  v_player uuid;
  v_prior text;
  v_answer text := btrim(coalesce(p_answer,''));
  v_now timestamptz := clock_timestamp();
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id for update of r;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  select gp.player_id into v_player from public.game_players gp
    join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then
    return game_private.fail('NOT_AUTHORIZED','No eres participante');
  end if;
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id for update;
  if not found then return game_private.fail('INVALID_PHASE','No hay desempate activo'); end if;
  -- Replay of a confirmed submission is valid even after the room advances.
  select answer_text into v_prior from game_private.podium_tiebreak_answers
    where game_id=p_game_id and turn=p_turn and player_id=v_player;
  if found then
    if v_prior=v_answer then return game_private.done(jsonb_build_object('accepted',true,'replayed',true)); end if;
    return game_private.fail('ANSWER_LOCKED','Ya has respondido');
  end if;
  if p_turn is distinct from v_state.turn or v_state.phase<>'answering'
    or not v_player=any(v_state.contenders) then
    return game_private.fail('STALE_PHASE','La pregunta ya ha cambiado');
  end if;
  if v_now>=v_state.deadline then
    return game_private.fail('DEADLINE_REACHED','Se agotó el tiempo de respuesta');
  end if;
  if length(v_answer)<1 or length(v_answer)>200 then
    return game_private.fail('INVALID_ANSWER','Escribe una respuesta de 1 a 200 caracteres');
  end if;
  insert into game_private.podium_tiebreak_answers(game_id,turn,player_id,answer_text)
    values(p_game_id,p_turn,v_player,v_answer);
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object('accepted',true,'replayed',false));
exception when others then
  raise log 'Adria podium tie submit failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo registrar la respuesta');
end
$function$
;
CREATE OR REPLACE FUNCTION public.podium_tie_cast(p_game_id uuid, p_turn integer, p_option_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_state game_private.podium_tiebreaks%rowtype;
  v_player uuid;
  v_chosen uuid;
  v_prior uuid;
  v_now timestamptz := clock_timestamp();
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id for update of r;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  select gp.player_id into v_player from public.game_players gp
    join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then
    return game_private.fail('NOT_AUTHORIZED','No eres participante');
  end if;
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id for update;
  if not found then return game_private.fail('INVALID_PHASE','No hay desempate activo'); end if;
  -- Validate old receipts against their own turn, not the current ballot.
  select chosen_player_id into v_prior from game_private.podium_tiebreak_votes
    where game_id=p_game_id and turn=p_turn and voter_id=v_player;
  if v_prior is not null then
    select player_id into v_chosen from game_private.podium_tiebreak_answers
      where game_id=p_game_id and turn=p_turn and option_token=p_option_token;
    if v_prior=v_chosen then return game_private.done(jsonb_build_object('accepted',true,'replayed',true)); end if;
    return game_private.fail('VOTE_LOCKED','Tu voto ya está confirmado');
  end if;
  if p_turn is distinct from v_state.turn or v_state.phase<>'voting'
    or v_player=any(v_state.contenders) then
    return game_private.fail('STALE_PHASE','La votación ya ha cambiado');
  end if;
  if v_now>=v_state.deadline then
    return game_private.fail('DEADLINE_REACHED','La votación ha terminado');
  end if;
  select player_id into v_chosen from game_private.podium_tiebreak_answers
    where game_id=p_game_id and turn=p_turn and option_token=p_option_token;
  if not found then return game_private.fail('INVALID_CHOICE','Respuesta no disponible'); end if;
  insert into game_private.podium_tiebreak_votes(game_id,turn,voter_id,chosen_player_id)
    values(p_game_id,p_turn,v_player,v_chosen);
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object('accepted',true,'replayed',false));
exception when others then
  raise log 'Adria podium tie vote failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo registrar el voto');
end
$function$
;
drop function public.podium_tie_submit(uuid,text);
drop function public.podium_tie_cast(uuid,uuid);
revoke all on function public.podium_tie_submit(uuid,integer,text),
  public.podium_tie_cast(uuid,integer,uuid) from public,anon,authenticated;
grant execute on function public.podium_tie_submit(uuid,integer,text),
  public.podium_tie_cast(uuid,integer,uuid) to authenticated;
