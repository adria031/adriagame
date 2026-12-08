create or replace function game_private.quiz_resolve(p_match_id uuid)
returns void language plpgsql security invoker set search_path='' as $$
declare m game_private.quiz_matches%rowtype; s game_private.quiz_schedule%rowtype; q public.quiz_questions%rowtype; sol jsonb; duration integer; best numeric;
begin
 select * into m from game_private.quiz_matches where id=p_match_id for update;
 if not found or m.phase <> 'answering' then raise exception 'QUESTION_NOT_OPEN'; end if;
 select * into s from game_private.quiz_schedule where match_id=m.id and position=m.question_number for update;
 if s.revealed_at is not null or s.deadline is null then raise exception 'INVALID_RESOLUTION'; end if;
 if clock_timestamp()<s.deadline and (select count(*) from game_private.quiz_responses where match_id=m.id and position=s.position)<(select count(*) from game_private.quiz_participants where match_id=m.id) then raise exception 'QUESTION_STILL_OPEN'; end if;
 select * into q from public.quiz_questions where id=s.question_id;
 select solution into sol from game_private.quiz_answers where question_id=q.id;
 if sol is null then raise exception 'MISSING_SOLUTION'; end if;
 duration := round(extract(epoch from (s.deadline-s.opened_at))*1000)::integer;
 if q.type='number' then
 select min(abs(response::text::numeric-sol::text::numeric)) into best from game_private.quiz_responses where match_id=m.id and position=s.position;
 end if;
 update game_private.quiz_responses set correct=case when q.type='number' then abs(response::text::numeric-sol::text::numeric)=best else response=sol end where match_id=m.id and position=s.position;
 update game_private.quiz_participants p set streak=game_private.quiz_streak(p.streak,coalesce((select r.correct from game_private.quiz_responses r where r.match_id=m.id and r.position=s.position and r.player_id=p.player_id),false)) where p.match_id=m.id;
 with ranked as (
 select r.player_id,r.correct,r.elapsed_ms,r.response,row_number() over(order by r.correct desc,r.received_at,r.player_id)::integer as rank
 from game_private.quiz_responses r where r.match_id=m.id and r.position=s.position
 )
 update game_private.quiz_responses r set awarded_points=game_private.quiz_base_points((s.position-1)/5+1,k.correct,k.elapsed_ms,duration,k.rank)+game_private.quiz_bonus(p.streak,k.correct,q.type='number' and k.response=sol)
 from ranked k join game_private.quiz_participants p on p.match_id=m.id and p.player_id=k.player_id
 where r.match_id=m.id and r.position=s.position and r.player_id=k.player_id;
 update game_private.quiz_participants p set points=p.points+r.awarded_points from game_private.quiz_responses r where p.match_id=m.id and r.match_id=m.id and r.position=s.position and r.player_id=p.player_id;
 update game_private.quiz_schedule set revealed_at=clock_timestamp() where match_id=m.id and position=s.position;
 update game_private.quiz_matches set phase='reveal',phase_started_at=clock_timestamp(),phase_deadline=clock_timestamp()+interval '5 seconds' where id=m.id;
end;
$$;
revoke all on function game_private.quiz_resolve(uuid) from public,anon,authenticated;
