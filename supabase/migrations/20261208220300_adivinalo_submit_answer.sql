create or replace function public.quiz_submit_answer(p_match_id uuid,p_position integer,p_response jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
 m game_private.quiz_matches%rowtype;
 s game_private.quiz_schedule%rowtype;
 v_player uuid;
 v_received timestamptz := clock_timestamp();
 v_type text;
begin
 if auth.uid() is null then raise exception 'UNAUTHENTICATED'; end if;
 select * into m from game_private.quiz_matches where id=p_match_id for update;
 if not found then raise exception 'MATCH_NOT_FOUND'; end if;
 select p.id into v_player from public.players p join game_private.quiz_participants pp on pp.player_id=p.id
 where pp.match_id=m.id and p.room_id=m.room_id and p.user_id=auth.uid() and p.status='active';
 if v_player is null then raise exception 'NOT_PARTICIPANT'; end if;
 if m.phase <> 'answering' or m.question_number <> p_position then raise exception 'QUESTION_NOT_OPEN'; end if;
 select * into s from game_private.quiz_schedule where match_id=m.id and position=p_position;
 if s.opened_at is null or s.deadline is null or v_received < s.opened_at or v_received >= s.deadline then raise exception 'ANSWER_OUTSIDE_WINDOW'; end if;
 select type into v_type from public.quiz_questions where id=s.question_id;
 if p_response is null or pg_column_size(p_response)>256 then raise exception 'INVALID_RESPONSE'; end if;
 case v_type
 when 'choice4' then
 if jsonb_typeof(p_response)<>'number' or p_response::text not in ('0','1','2','3') then raise exception 'INVALID_RESPONSE'; end if;
 when 'truefalse' then
 if jsonb_typeof(p_response)<>'boolean' then raise exception 'INVALID_RESPONSE'; end if;
 when 'number' then
 if jsonb_typeof(p_response)<>'number' then raise exception 'INVALID_RESPONSE'; end if;
 when 'order' then
 if jsonb_typeof(p_response)<>'array' then raise exception 'INVALID_RESPONSE'; end if;
 if jsonb_array_length(p_response)<>4 or not (p_response @> '[0,1,2,3]'::jsonb) then raise exception 'INVALID_RESPONSE'; end if;
 else raise exception 'INVALID_TYPE';
 end case;
 insert into game_private.quiz_responses(match_id,position,player_id,response,received_at,elapsed_ms)
 values(m.id,p_position,v_player,p_response,v_received,floor(extract(epoch from (v_received-s.opened_at))*1000)::integer)
 on conflict do nothing;
 if not found then raise exception 'ALREADY_ANSWERED'; end if;
 return jsonb_build_object('accepted',true,'position',p_position);
end;
$$;
revoke all on function public.quiz_submit_answer(uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function public.quiz_submit_answer(uuid,integer,jsonb) to authenticated;
