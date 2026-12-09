-- Supabase principal: definiciones y ACL antes de la actualización.
-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.ensure_host_room()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_room public.rooms%rowtype; v_code text; v_attempt int;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_uid::text,701));
  update public.rooms set status='closed',closed_at=clock_timestamp(),updated_at=clock_timestamp()
    where host_user_id=v_uid and status in ('lobby','playing','finished') and host_seen_at < clock_timestamp()-interval '12 hours';
  select * into v_room from public.rooms
    where host_user_id=v_uid and status in ('lobby','playing','finished') order by created_at desc limit 1 for update;
  if not found then
    for v_attempt in 1..12 loop
      v_code := pg_catalog.upper(pg_catalog.encode(extensions.gen_random_bytes(3),'hex'));
      begin
        insert into public.rooms(code,host_user_id) values(v_code,v_uid)
        returning * into v_room;
        exit;
      exception when unique_violation then
        if v_attempt=12 then return game_private.fail('INTERNAL_ERROR','No se pudo crear la sala'); end if;
      end;
    end loop;
  end if;
  return game_private.done(jsonb_build_object('room',jsonb_build_object('id',v_room.id,'code',v_room.code,'status',v_room.status)));
exception when others then
  raise log 'Adria ensure_host_room failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo preparar la sala');
end $function$
;

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.get_game_view(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v jsonb := game_private.get_game_view_before_characters(p_code);
  v_game uuid;
  v_participants jsonb;
  v_me jsonb;
begin
  if v->>'ok' is distinct from 'true' then return v; end if;
  v_game := (v#>>'{data,game,id}')::uuid;
  select coalesce(jsonb_agg(entry.item || jsonb_build_object('character_id',gp.character_id,
    'accessory_id',gp.accessory_id) order by entry.pos),'[]'::jsonb) into v_participants
  from jsonb_array_elements(v#>'{data,participants}') with ordinality entry(item,pos)
  join public.game_players gp on gp.game_id=v_game and gp.player_id=(entry.item->>'player_id')::uuid;
  v := jsonb_set(v,'{data,participants}',v_participants);
  if jsonb_typeof(v#>'{data,me}')='object' then
    select jsonb_build_object('character_id',gp.character_id,'accessory_id',gp.accessory_id)
      into v_me from public.game_players gp where gp.game_id=v_game
      and gp.player_id=(v#>>'{data,me,player_id}')::uuid;
    v := jsonb_set(v,'{data,me}',(v#>'{data,me}') || coalesce(v_me,'{}'::jsonb));
  end if;
  return v;
end
$function$
;

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.heartbeat_host(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_room public.rooms%rowtype; v_now timestamptz;
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>auth.uid() then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
 v_now:=clock_timestamp();
 if v_room.status not in ('lobby','playing','finished') or v_room.host_seen_at<v_now-interval '12 hours' then
  return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
 update public.rooms set host_seen_at=v_now where id=p_room_id;
 return game_private.done(jsonb_build_object('room_status',v_room.status,'server_time',v_now));
exception when others then
 raise log 'Adria heartbeat_host failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo renovar el plató');
end $function$
;

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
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

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.quiz_recover(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.rooms%rowtype; p public.players%rowtype;
begin
 if auth.uid() is null then return null; end if;
 select rooms.* into r from public.rooms where code=p_code and status in ('playing','finished') and host_seen_at>now()-interval '12 hours';
 if not found then return null; end if;
 select players.* into p from public.players where room_id=r.id and user_id=auth.uid() and status='active';
 if not found then return null; end if;
 if not exists(select 1 from game_private.quiz_matches m join game_private.quiz_participants qp on qp.match_id=m.id where m.room_id=r.id and qp.player_id=p.id and ((r.status='playing' and m.phase<>'finished') or (r.status='finished' and m.phase='finished'))) then return null; end if;
 return jsonb_build_object('room',jsonb_build_object('id',r.id,'code',r.code,'status',r.status,'character_selection',true),'player',jsonb_build_object('id',p.id,'display_name',p.display_name,'avatar_id',p.avatar_id,'character_id',p.character_id,'accessory_id',p.accessory_id,'status','active'));
end; $function$
;

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.quiz_return_lobby(p_room_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 perform 1 from public.rooms where id=p_room_id and host_user_id=auth.uid() and status='finished' for update;
 if not found then raise exception 'HOST_REQUIRED'; end if;
 if not exists(select 1 from game_private.quiz_matches where room_id=p_room_id and phase='finished') then raise exception 'QUIZ_NOT_FINISHED'; end if;
 update public.rooms set status='lobby',updated_at=clock_timestamp() where id=p_room_id;
end; $function$
;

-- Owner: postgres. ACL: postgres=X/postgres, service_role=X/postgres, authenticated=X/postgres
CREATE OR REPLACE FUNCTION public.quiz_state(p_room_id uuid)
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
 select jsonb_build_object('id',m.id,'me',pid,'phase',m.phase,'position',m.question_number,'round',(m.question_number-1)/5+1,'deadline',m.phase_deadline,'server_now',clock_timestamp(),'question',case when q.id is null then null else jsonb_build_object('type',q.type,'category',q.category,'prompt',case when host then q.prompt else null end,'options',case when host then to_jsonb(q.options) else null end,'unit',q.unit,'solution',sol) end,'players',coalesce((select jsonb_agg(jsonb_build_object('id',p.player_id,'name',u.display_name,'character_id',u.character_id,'points',p.points,'streak',p.streak,'answered',a.player_id is not null,'response',case when shown or p.player_id=pid then a.response else null end,'correct',case when shown then a.correct else null end,'awarded_points',case when shown then a.awarded_points else null end) order by p.points desc,p.player_id) from game_private.quiz_participants p join public.players u on u.id=p.player_id left join game_private.quiz_responses a on a.match_id=p.match_id and a.player_id=p.player_id and a.position=m.question_number where p.match_id=m.id and (host or shown or p.player_id=pid)),'[]'::jsonb)) into result;
 if m.phase='finished' then
 result:=result||jsonb_build_object('championship',coalesce((select jsonb_agg(to_jsonb(t) order by t.points desc,t.player_id) from (select p.player_id,u.display_name,u.character_id,sum(p.points) as points,count(*) as matches from game_private.quiz_participants p join game_private.quiz_matches qm on qm.id=p.match_id join public.players u on u.id=p.player_id where qm.room_id=p_room_id and qm.phase='finished' group by p.player_id,u.display_name,u.character_id) t),'[]'::jsonb));
 end if;
 return result;
end; $function$
;
-- ACL: {postgres=X/postgres}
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
