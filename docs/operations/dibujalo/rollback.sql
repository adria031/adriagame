-- Revert room integration without deleting any matches. First disable the
-- launcher in the frontend and allow current Dibújalo sessions to finish.
begin;
do $$ begin
  if exists(select from public.rooms where active_mode='dibujalo' and status='playing') then
    raise exception 'Finish active Dibújalo sessions before rollback';
  end if;
end $$;
revoke execute on function public.draw_start(uuid) from authenticated;
drop trigger adria_draw_protect_room on game_private.quiz_matches;
drop function public.heartbeat_player(uuid);
alter function game_private.heartbeat_player_before_draw(uuid) rename to heartbeat_player;
alter function game_private.heartbeat_player(uuid) set schema public;
grant execute on function public.heartbeat_player(uuid) to authenticated, service_role;
-- Keep the expanded room check, private tables and completed history.
commit;
