-- Solo se abre la votación familiar tras resolver TODOS los empates del podio.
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
    join public.games g on g.room_id=r.id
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
  if jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))>0
    and not exists (
      select 1 from game_private.podium_tiebreaks t
      where t.game_id=p_game_id and t.phase='resolved'
    ) then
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
$function$
;
