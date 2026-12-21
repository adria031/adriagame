-- Adivínalo un poco más largo: 6 preguntas por ronda (18 en total) en vez de 5 (15). Las preguntas nuevas
-- son una de 4 opciones en la 1.ª ronda y en la 2.ª, y una de número en la 3.ª. La presentación de cada ronda
-- pasa de 4 a 10 segundos para que el presentador explique la ronda (Calentamiento, Dedo rápido, Cuenta atrás).
alter table game_private.quiz_matches drop constraint quiz_matches_question_number_check,
  add constraint quiz_matches_question_number_check check (question_number between 1 and 18);
alter table game_private.quiz_schedule drop constraint quiz_schedule_position_check,
  add constraint quiz_schedule_position_check check (position between 1 and 18);

CREATE OR REPLACE FUNCTION game_private.quiz_build_schedule(p_match_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; pos integer; rnd integer; wanted text; chosen uuid; special text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 if exists(select 1 from game_private.quiz_schedule where match_id=m.id) then raise exception 'SCHEDULE_EXISTS'; end if;
 for pos in 1..18 loop
 rnd := (pos-1)/6+1;
 wanted := case pos when 2 then 'truefalse' when 4 then 'number' when 8 then 'truefalse' when 10 then 'truefalse' when 14 then 'order' when 16 then 'number' else 'choice4' end;
 select q.id,q.type into chosen,special from public.quiz_questions q join game_private.quiz_answers a on a.question_id=q.id
 where q.published and q.difficulty between (case when rnd=1 then 1 else 2 end) and (case when rnd=1 then 2 else 3 end)
 and q.type=wanted
 and not exists(select 1 from game_private.quiz_schedule s where s.match_id=m.id and s.question_id=q.id)
 order by exists(select 1 from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where old.room_id=m.room_id and s.question_id=q.id), random() limit 1;
 if chosen is null then raise exception 'INSUFFICIENT_QUESTIONS'; end if;
 insert into game_private.quiz_schedule(match_id,position,question_id) values(m.id,pos,chosen);
 end loop;
end; $function$;

CREATE OR REPLACE FUNCTION game_private.quiz_advance(p_match_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
 if m.question_number%6=0 then next_phase:='round_result'; seconds:=10;
 else next_phase:='question'; seconds:=3; next_pos:=next_pos+1; end if;
 when 'round_result' then
 if next_pos=18 then next_phase:='finished'; seconds:=0;
 else next_phase:='round_intro'; seconds:=10; next_pos:=next_pos+1; end if;
 else raise exception 'INVALID_PHASE';
 end case;
 update game_private.quiz_matches set phase=next_phase,question_number=next_pos,phase_started_at=now_at,phase_deadline=case when next_phase='finished' then null else now_at+make_interval(secs=>seconds) end where id=m.id;
 return next_phase;
end; $function$;

CREATE OR REPLACE FUNCTION game_private.quiz_create(p_room uuid, p_players uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare mid uuid;
begin
  insert into game_private.quiz_matches(room_id, phase_deadline, fiesta_stage)
    values (p_room, clock_timestamp() + interval '10 seconds', p_stage) returning id into mid;
  insert into game_private.quiz_participants(match_id, player_id) select mid, unnest(p_players);
  perform game_private.quiz_build_schedule(mid);
  return mid;
end $function$;

CREATE OR REPLACE FUNCTION game_private.quiz_resolve(p_match_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
 update game_private.quiz_responses r set awarded_points=game_private.quiz_base_points((s.position-1)/6+1,k.correct,k.elapsed_ms,duration,k.rank)+game_private.quiz_bonus(p.streak,k.correct,q.type='number' and k.response=sol)
 from ranked k join game_private.quiz_participants p on p.match_id=m.id and p.player_id=k.player_id
 where r.match_id=m.id and r.position=s.position and r.player_id=k.player_id;
 update game_private.quiz_participants p set points=p.points+r.awarded_points from game_private.quiz_responses r where p.match_id=m.id and r.match_id=m.id and r.position=s.position and r.player_id=p.player_id;
 update game_private.quiz_schedule set revealed_at=clock_timestamp() where match_id=m.id and position=s.position;
 update game_private.quiz_matches set phase='reveal',phase_started_at=clock_timestamp(),phase_deadline=clock_timestamp()+interval '5 seconds' where id=m.id;
end;
$function$;

CREATE OR REPLACE FUNCTION game_private.quiz_state_before_active_mode(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; host boolean; pid uuid; q public.quiz_questions%rowtype; sol jsonb; shown boolean; result jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select exists(select 1 from public.rooms where id=p_room_id and host_user_id=auth.uid()) into host;
 select id into pid from public.players where room_id=p_room_id and user_id=auth.uid() and status='active' limit 1;
 if not host and pid is null then raise exception 'ROOM_ACCESS_DENIED'; end if;
 select * into m from game_private.quiz_matches where room_id=p_room_id and exists(select 1 from public.rooms r where r.id=p_room_id and ((r.status='playing' and phase<>'finished') or (r.status='finished' and phase='finished'))) order by created_at desc limit 1;
 if not found then return null; end if;
 if not host and not exists(select 1 from game_private.quiz_participants where match_id=m.id and player_id=pid) then return null; end if;
 shown:=m.phase in ('reveal','round_result','finished');
 if m.phase<>'round_intro' then
 select x.* into q from public.quiz_questions x join game_private.quiz_schedule s on s.question_id=x.id where s.match_id=m.id and s.position=m.question_number;
 if shown then select solution into sol from game_private.quiz_answers where question_id=q.id; end if;
 end if;
 select jsonb_build_object('id',m.id,'me',pid,'phase',m.phase,'position',m.question_number,'round',(m.question_number-1)/6+1,'deadline',m.phase_deadline,'server_now',clock_timestamp(),'question',case when q.id is null then null else jsonb_build_object('type',q.type,'category',q.category,'prompt',case when host then q.prompt else null end,'options',case when host then to_jsonb(q.options) else null end,'unit',q.unit,'solution',sol) end,'players',coalesce((select jsonb_agg(jsonb_build_object('id',p.player_id,'name',u.display_name,'character_id',u.character_id,'accessory_id',u.accessory_id,'points',p.points,'streak',p.streak,'answered',a.player_id is not null,'response',case when shown or p.player_id=pid then a.response else null end,'correct',case when shown then a.correct else null end,'awarded_points',case when shown then a.awarded_points else null end) order by p.points desc,p.player_id) from game_private.quiz_participants p join public.players u on u.id=p.player_id left join game_private.quiz_responses a on a.match_id=p.match_id and a.player_id=p.player_id and a.position=m.question_number where p.match_id=m.id and (host or shown or p.player_id=pid)),'[]'::jsonb)) into result;
 if m.phase='finished' then
 result:=result||jsonb_build_object('championship',coalesce((select jsonb_agg(to_jsonb(t) order by t.points desc,t.player_id) from (select p.player_id,u.display_name,u.character_id,sum(p.points) as points,count(*) as matches from game_private.quiz_participants p join game_private.quiz_matches qm on qm.id=p.match_id join public.players u on u.id=p.player_id where qm.room_id=p_room_id and qm.phase='finished' group by p.player_id,u.display_name,u.character_id) t),'[]'::jsonb));
 end if;
 return result;
end; $function$;
