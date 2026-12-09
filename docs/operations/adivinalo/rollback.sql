-- Roll back both Adria Game mode migrations. Keeps active_mode as an inert column.
BEGIN;
DROP TRIGGER adria_quiz_room_mode ON game_private.quiz_matches;
DROP TRIGGER adria_respondelo_room_mode ON public.games;
DROP TRIGGER adria_clear_room_mode ON public.rooms;
DROP FUNCTION game_private.set_active_room_mode(), game_private.clear_active_room_mode();
CREATE OR REPLACE FUNCTION game_private.quiz_build_schedule(p_match_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; pos integer; rnd integer; wanted text; chosen uuid; special text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 if exists(select 1 from game_private.quiz_schedule where match_id=m.id) then raise exception 'SCHEDULE_EXISTS'; end if;
 for pos in 1..15 loop
 rnd := (pos-1)/5+1;
 wanted := case when pos in (2,4,7,9,12) then 'special' else 'choice4' end;
 select q.id,q.type into chosen,special from public.quiz_questions q join game_private.quiz_answers a on a.question_id=q.id
 where q.published and q.difficulty between (case when rnd=1 then 1 else 2 end) and (case when rnd=1 then 2 else 3 end)
 and (case when wanted='choice4' then q.type='choice4' when rnd=2 then q.type='truefalse' else q.type in ('truefalse','number','order') end)
 and not exists(select 1 from game_private.quiz_schedule s where s.match_id=m.id and s.question_id=q.id)
 order by exists(select 1 from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where old.room_id=m.room_id and s.question_id=q.id), random() limit 1;
 if chosen is null then raise exception 'INSUFFICIENT_QUESTIONS'; end if;
 insert into game_private.quiz_schedule(match_id,position,question_id) values(m.id,pos,chosen);
 end loop;
end; $function$
;
DROP FUNCTION public.get_game_view(text);
ALTER FUNCTION game_private.get_game_view_before_active_mode(text) RENAME TO get_game_view;
ALTER FUNCTION game_private.get_game_view(text) SET SCHEMA public;
GRANT EXECUTE ON FUNCTION public.get_game_view(text) TO authenticated, service_role;
DROP FUNCTION public.heartbeat_player(uuid);
ALTER FUNCTION game_private.heartbeat_player_before_active_mode(uuid) RENAME TO heartbeat_player;
ALTER FUNCTION game_private.heartbeat_player(uuid) SET SCHEMA public;
GRANT EXECUTE ON FUNCTION public.heartbeat_player(uuid) TO authenticated, service_role;
DROP FUNCTION public.quiz_recover(text);
ALTER FUNCTION game_private.quiz_recover_before_active_mode(text) RENAME TO quiz_recover;
ALTER FUNCTION game_private.quiz_recover(text) SET SCHEMA public;
GRANT EXECUTE ON FUNCTION public.quiz_recover(text) TO authenticated, service_role;
DROP FUNCTION public.quiz_return_lobby(uuid);
ALTER FUNCTION game_private.quiz_return_lobby_before_active_mode(uuid) RENAME TO quiz_return_lobby;
ALTER FUNCTION game_private.quiz_return_lobby(uuid) SET SCHEMA public;
GRANT EXECUTE ON FUNCTION public.quiz_return_lobby(uuid) TO authenticated, service_role;
DROP FUNCTION public.quiz_state(uuid);
ALTER FUNCTION game_private.quiz_state_before_active_mode(uuid) RENAME TO quiz_state;
ALTER FUNCTION game_private.quiz_state(uuid) SET SCHEMA public;
GRANT EXECUTE ON FUNCTION public.quiz_state(uuid) TO authenticated, service_role;
COMMIT;
