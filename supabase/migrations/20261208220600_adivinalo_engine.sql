create or replace function game_private.quiz_build_schedule(p_match_id uuid) returns void language plpgsql security invoker set search_path='' as $$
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
end; $$;
revoke all on function game_private.quiz_build_schedule(uuid) from public,anon,authenticated;
create or replace function game_private.quiz_advance(p_match_id uuid) returns text language plpgsql security invoker set search_path='' as $$
declare m game_private.quiz_matches%rowtype; now_at timestamptz; next_phase text; seconds integer; next_pos integer; kind text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 now_at:=clock_timestamp(); next_pos:=m.question_number;
 if m.phase='finished' then return m.phase; end if;
 if m.phase='answering' then
 if now_at>=m.phase_deadline or (select count(*) from game_private.quiz_responses where match_id=m.id and position=m.question_number)=(select count(*) from game_private.quiz_participants where match_id=m.id) then
 perform game_private.quiz_resolve(m.id); return 'reveal'; end if;
 return m.phase; end if;
 if m.phase_deadline is null or now_at<m.phase_deadline then return m.phase; end if;
 case m.phase
 when 'round_intro' then next_phase:='question'; seconds:=3;
 when 'question' then
 select q.type into strict kind from game_private.quiz_schedule s join public.quiz_questions q on q.id=s.question_id where s.match_id=m.id and s.position=m.question_number;
 next_phase:='answering'; seconds:=case when kind in ('number','order') then 20 else 15 end;
 update game_private.quiz_schedule set opened_at=now_at,deadline=now_at+make_interval(secs=>seconds) where match_id=m.id and position=m.question_number;
 when 'reveal' then
 if m.question_number%5=0 then next_phase:='round_result'; seconds:=10;
 else next_phase:='question'; seconds:=3; next_pos:=next_pos+1; end if;
 when 'round_result' then
 if next_pos=15 then next_phase:='finished'; seconds:=0;
 else next_phase:='round_intro'; seconds:=4; next_pos:=next_pos+1; end if;
 else raise exception 'INVALID_PHASE';
 end case;
 update game_private.quiz_matches set phase=next_phase,question_number=next_pos,phase_started_at=now_at,phase_deadline=case when next_phase='finished' then null else now_at+make_interval(secs=>seconds) end where id=m.id;
 return next_phase;
end; $$;
revoke all on function game_private.quiz_advance(uuid) from public,anon,authenticated;