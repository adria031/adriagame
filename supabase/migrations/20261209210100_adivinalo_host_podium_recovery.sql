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