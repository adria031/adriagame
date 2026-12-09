create or replace function game_private.quiz_build_schedule(p_match_id uuid) returns void language plpgsql security invoker set search_path='' as $$
declare m game_private.quiz_matches%rowtype; pos integer; rnd integer; wanted text; chosen uuid; special text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 if exists(select 1 from game_private.quiz_schedule where match_id=m.id) then raise exception 'SCHEDULE_EXISTS'; end if;
 for pos in 1..15 loop
 rnd := (pos-1)/5+1;
 wanted := case pos when 2 then 'truefalse' when 4 then 'number' when 7 then 'truefalse' when 9 then 'truefalse' when 12 then 'order' else 'choice4' end;
 select q.id,q.type into chosen,special from public.quiz_questions q join game_private.quiz_answers a on a.question_id=q.id
 where q.published and q.difficulty between (case when rnd=1 then 1 else 2 end) and (case when rnd=1 then 2 else 3 end)
 and q.type=wanted
 and not exists(select 1 from game_private.quiz_schedule s where s.match_id=m.id and s.question_id=q.id)
 order by exists(select 1 from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where old.room_id=m.room_id and s.question_id=q.id), random() limit 1;
 if chosen is null then raise exception 'INSUFFICIENT_QUESTIONS'; end if;
 insert into game_private.quiz_schedule(match_id,position,question_id) values(m.id,pos,chosen);
 end loop;
end; $$;
revoke all on function game_private.quiz_build_schedule(uuid) from public,anon,authenticated;
