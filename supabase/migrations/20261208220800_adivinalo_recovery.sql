create or replace function public.quiz_tick(p_match_id uuid) returns text language plpgsql security definer set search_path='' as $$
declare rid uuid; phase_now text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select m.room_id into rid from game_private.quiz_matches m join public.rooms r on r.id=m.room_id where m.id=p_match_id and r.host_user_id=auth.uid() and r.status='playing' and m.phase<>'finished' and not exists(select 1 from game_private.quiz_matches newer where newer.room_id=m.room_id and newer.created_at>m.created_at) for update of r;
 if not found then raise exception 'HOST_REQUIRED'; end if;
 phase_now:=game_private.quiz_advance(p_match_id);
 if phase_now='finished' then update public.rooms set status='finished',updated_at=clock_timestamp() where id=rid and status='playing'; end if;
 return phase_now;
end; $$;
create or replace function public.quiz_state(p_room_id uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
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
 select jsonb_build_object('id',m.id,'me',pid,'phase',m.phase,'position',m.question_number,'round',(m.question_number-1)/5+1,'deadline',m.phase_deadline,'server_now',clock_timestamp(),'question',case when q.id is null then null else jsonb_build_object('type',q.type,'category',q.category,'prompt',case when host then q.prompt else null end,'options',case when host then to_jsonb(q.options) else null end,'unit',q.unit,'solution',sol) end,'players',coalesce((select jsonb_agg(jsonb_build_object('id',p.player_id,'name',u.display_name,'character_id',u.character_id,'points',p.points,'streak',p.streak,'answered',a.player_id is not null,'response',case when shown or p.player_id=pid then a.response else null end,'correct',case when shown then a.correct else null end,'awarded_points',case when shown then a.awarded_points else null end) order by p.points desc,p.player_id) from game_private.quiz_participants p join public.players u on u.id=p.player_id left join game_private.quiz_responses a on a.match_id=p.match_id and a.player_id=p.player_id and a.position=m.question_number where p.match_id=m.id and (host or shown or p.player_id=pid)),'[]'::jsonb)) into result;
 return result;
end; $$;
revoke all on function public.quiz_tick(uuid),public.quiz_state(uuid) from public,anon,authenticated;
grant execute on function public.quiz_tick(uuid),public.quiz_state(uuid) to authenticated;
create or replace function public.quiz_return_lobby(p_room_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 perform 1 from public.rooms where id=p_room_id and host_user_id=auth.uid() and status='finished' for update;
 if not found then raise exception 'HOST_REQUIRED'; end if;
 if not exists(select 1 from game_private.quiz_matches where room_id=p_room_id and phase='finished') then raise exception 'QUIZ_NOT_FINISHED'; end if;
 update public.rooms set status='lobby',updated_at=clock_timestamp() where id=p_room_id;
end; $$;
revoke all on function public.quiz_return_lobby(uuid) from public,anon,authenticated;
grant execute on function public.quiz_return_lobby(uuid) to authenticated;
