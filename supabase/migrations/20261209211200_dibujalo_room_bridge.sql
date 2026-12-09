-- Keep the existing RPC and ACL intact under its original owner. Only Dibújalo
-- takes the new path. Other games keep their established recovery behavior.
alter function public.heartbeat_player(uuid) set schema game_private;
alter function game_private.heartbeat_player(uuid) rename to heartbeat_player_before_draw;
revoke all on function game_private.heartbeat_player_before_draw(uuid) from public,anon,authenticated,service_role;

create function public.heartbeat_player(p_room_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
end $$;
revoke all on function public.heartbeat_player(uuid) from public,anon,authenticated,service_role;
grant execute on function public.heartbeat_player(uuid) to authenticated, service_role;

create function game_private.draw_block_quiz_bypass() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select from public.rooms where id=new.room_id and active_mode='dibujalo') then
   raise exception 'DRAW_ACTIVE_MODE';
 end if;
 return new;
end $$;
revoke all on function game_private.draw_block_quiz_bypass() from public,anon,authenticated;
create trigger adria_draw_protect_room before insert on game_private.quiz_matches
 for each row execute function game_private.draw_block_quiz_bypass();
