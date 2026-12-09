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
  if v_room.status not in ('lobby', 'playing', 'finished')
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
  ) and not exists (select 1 from game_private.quiz_matches m join game_private.quiz_participants p on p.match_id=m.id where m.room_id=v_room.id and p.player_id=v_player.id and ((v_room.status='playing' and m.phase<>'finished') or (v_room.status='finished' and m.phase='finished'))) then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta partida');
  end if;

  update public.players set last_seen_at = v_now where id = v_player.id;
  return game_private.done(jsonb_build_object('player_status', 'active', 'server_time', v_now));
exception when others then
  raise log 'Adria heartbeat_player failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo renovar la conexión');
end
$function$
;
create or replace function public.quiz_recover(p_code text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r public.rooms%rowtype; p public.players%rowtype;
begin
 if auth.uid() is null then return null; end if;
 select rooms.* into r from public.rooms where code=p_code and status in ('playing','finished') and host_seen_at>now()-interval '12 hours';
 if not found then return null; end if;
 select players.* into p from public.players where room_id=r.id and user_id=auth.uid() and status='active';
 if not found then return null; end if;
 if not exists(select 1 from game_private.quiz_matches m join game_private.quiz_participants qp on qp.match_id=m.id where m.room_id=r.id and qp.player_id=p.id and ((r.status='playing' and m.phase<>'finished') or (r.status='finished' and m.phase='finished'))) then return null; end if;
 return jsonb_build_object('room',jsonb_build_object('id',r.id,'code',r.code,'status',r.status,'character_selection',true),'player',jsonb_build_object('id',p.id,'display_name',p.display_name,'avatar_id',p.avatar_id,'character_id',p.character_id,'accessory_id',p.accessory_id,'status','active'));
end; $$;
revoke all on function public.quiz_recover(text) from public,anon,authenticated;
grant execute on function public.quiz_recover(text) to authenticated;