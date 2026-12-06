-- Adria Game, family multiplayer foundation, migration 001
create schema if not exists game_private;
revoke all on schema game_private from public, anon, authenticated;
grant usage on schema game_private to authenticated;

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-F0-9]{6}$'),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'lobby' check (status in ('lobby','playing','finished','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  host_seen_at timestamptz not null default now(),
  closed_at timestamptz
);
create unique index rooms_one_active_per_host on public.rooms(host_user_id)
  where status in ('lobby','playing');
create index rooms_code_status on public.rooms(code,status);

create table public.players (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 24),
  avatar_id text not null check (avatar_id in ('chispa','moco','nube','pipo','boba','burbujas','champi','miga')),
  status text not null default 'active' check (status in ('active','removed')),
  joined_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (room_id,user_id)
);
create index players_room_activity on public.players(room_id,status,last_seen_at);

alter table public.rooms enable row level security;
alter table public.players enable row level security;
revoke all on public.rooms from public, anon, authenticated;
revoke all on public.players from public, anon, authenticated;

create function game_private.fail(p_code text, p_message text)
returns jsonb language sql immutable set search_path = ''
as $$ select jsonb_build_object('ok',false,'error',jsonb_build_object('code',p_code,'message',p_message)) $$;
create function game_private.done(p_data jsonb)
returns jsonb language sql immutable set search_path = ''
as $$ select jsonb_build_object('ok',true,'data',p_data) $$;
revoke all on function game_private.fail(text,text), game_private.done(jsonb) from public;

create function public.ensure_host_room()
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_room public.rooms%rowtype; v_code text; v_attempt int;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_uid::text,701));
  update public.rooms set status='closed',closed_at=clock_timestamp(),updated_at=clock_timestamp()
    where host_user_id=v_uid and status in ('lobby','playing') and host_seen_at < clock_timestamp()-interval '12 hours';
  select * into v_room from public.rooms
    where host_user_id=v_uid and status in ('lobby','playing') order by created_at desc limit 1 for update;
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
end $$;

create function public.get_joinable_room(p_code text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype; v_count integer; v_now timestamptz := clock_timestamp();
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 if p_code is null or p_code !~ '^[A-F0-9]{6}$' then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 select * into v_room from public.rooms where code=p_code;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.status <> 'lobby' or v_room.host_seen_at < v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','La sala ya no admite jugadores');
 end if;
 select count(*) into v_count from public.players
 where room_id=v_room.id and status='active' and last_seen_at >= v_now-interval '10 minutes';
 return game_private.done(jsonb_build_object('room',jsonb_build_object('id',v_room.id,'code',v_room.code,
   'status',v_room.status,'occupied_count',v_count,'max_players',16)));
exception when others then
 raise log 'Adria get_joinable_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

create function public.join_room(p_code text,p_name text,p_avatar_id text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_room public.rooms%rowtype; v_player public.players%rowtype;
        v_count integer; v_now timestamptz; v_name text;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 v_name := pg_catalog.btrim(p_name);
 if v_name is null or char_length(v_name) not between 1 and 24 then
   return game_private.fail('INVALID_NAME','El nombre debe tener entre 1 y 24 caracteres');
 end if;
 if p_avatar_id is null or p_avatar_id not in ('chispa','moco','nube','pipo','boba','burbujas','champi','miga') then
   return game_private.fail('INVALID_AVATAR','Avatar no disponible');
 end if;
 if p_code is null or p_code !~ '^[A-F0-9]{6}$' then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 select * into v_room from public.rooms where code=p_code for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 v_now:=clock_timestamp();
 if v_room.status <> 'lobby' or v_room.host_seen_at < v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','Esta sala ya está cerrada');
 end if;
 select * into v_player from public.players where room_id=v_room.id and user_id=v_uid for update;
 if found and v_player.status='removed' then return game_private.fail('PLAYER_REMOVED','El anfitrión te ha expulsado'); end if;
 if not found or v_player.last_seen_at < v_now-interval '10 minutes' then
   select count(*) into v_count from public.players
   where room_id=v_room.id and status='active' and last_seen_at>=v_now-interval '10 minutes';
   if v_count>=16 then return game_private.fail('ROOM_FULL','La sala está llena'); end if;
 end if;
 if v_player.id is not null then
   update public.players set display_name=v_name,avatar_id=p_avatar_id,last_seen_at=v_now,
      updated_at=v_now,status='active'
    where id=v_player.id returning * into v_player;
 else
   insert into public.players(room_id,user_id,display_name,avatar_id,last_seen_at)
    values (v_room.id,v_uid,v_name,p_avatar_id,v_now) returning * into v_player;
 end if;
 return game_private.done(jsonb_build_object('room',jsonb_build_object('id',v_room.id,'code',v_room.code,'status',v_room.status),
   'player',jsonb_build_object('id',v_player.id,'display_name',v_player.display_name,'avatar_id',v_player.avatar_id,'status',v_player.status)));
exception when others then
 raise log 'Adria join_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo entrar en la sala');
end $$;

create function public.get_my_player(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_player public.players%rowtype; v_now timestamptz:=clock_timestamp();
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_player from public.players where room_id=p_room_id and user_id=auth.uid();
 if not found then return game_private.done(jsonb_build_object('player',null)); end if;
 return game_private.done(jsonb_build_object('player',jsonb_build_object('id',v_player.id,
   'display_name',v_player.display_name,'avatar_id',v_player.avatar_id,
   'status',case when v_player.status='removed' then 'removed'
     when v_player.last_seen_at < v_now-interval '10 minutes' then 'expired'
     when v_player.last_seen_at < v_now-interval '90 seconds' then 'disconnected'
     else 'active' end)));
exception when others then
 raise log 'Adria get_my_player failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo recuperar el jugador');
end $$;

create function public.list_room_players(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid:=auth.uid(); v_room public.rooms%rowtype; v_now timestamptz:=clock_timestamp();
 v_players jsonb; v_occupied int; v_connected int;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>v_uid and not exists
    (select 1 from public.players where room_id=p_room_id and user_id=v_uid
       and status='active' and last_seen_at>=v_now-interval '10 minutes')
 then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta sala'); end if;
 if v_room.status='closed' or v_room.host_seen_at<v_now-interval '12 hours' then
   return game_private.fail('ROOM_CLOSED','Esta sala está cerrada'); end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'display_name',display_name,
    'avatar_id',avatar_id,'status',case when last_seen_at>=v_now-interval '90 seconds'
       then 'connected' else 'disconnected' end) order by joined_at),'[]'::jsonb),
    count(*), count(*) filter (where last_seen_at>=v_now-interval '90 seconds')
  into v_players,v_occupied,v_connected
  from public.players
  where room_id=p_room_id and status='active' and last_seen_at>=v_now-interval '10 minutes';
 return game_private.done(jsonb_build_object('players',v_players,'counts',
  jsonb_build_object('occupied',v_occupied,'connected',v_connected,'max',16),
  'room_status',v_room.status,'server_time',v_now));
exception when others then
 raise log 'Adria list_room_players failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

create function public.heartbeat_player(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid:=auth.uid(); v_room public.rooms%rowtype; v_player public.players%rowtype; v_now timestamptz;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 v_now:=clock_timestamp();
 if v_room.status not in ('lobby','playing') or v_room.host_seen_at<v_now-interval '12 hours' then
  return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
 select * into v_player from public.players where room_id=p_room_id and user_id=v_uid for update;
 if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta sala'); end if;
 if v_player.status='removed' then return game_private.fail('PLAYER_REMOVED','Has sido expulsado'); end if;
 if v_player.last_seen_at<v_now-interval '10 minutes' then
   return game_private.fail('PLAYER_EXPIRED','Vuelve a entrar en la sala'); end if;
 update public.players set last_seen_at=v_now where id=v_player.id;
 return game_private.done(jsonb_build_object('player_status','active','server_time',v_now));
exception when others then
 raise log 'Adria heartbeat_player failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo renovar la conexión');
end $$;

create function public.heartbeat_host(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype; v_now timestamptz;
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>auth.uid() then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
 v_now:=clock_timestamp();
 if v_room.status not in ('lobby','playing') or v_room.host_seen_at<v_now-interval '12 hours' then
  return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
 update public.rooms set host_seen_at=v_now where id=p_room_id;
 return game_private.done(jsonb_build_object('room_status',v_room.status,'server_time',v_now));
exception when others then
 raise log 'Adria heartbeat_host failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo renovar el plató');
end $$;

create function public.update_my_profile(p_room_id uuid,p_name text,p_avatar_id text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid:=auth.uid(); v_room public.rooms%rowtype; v_player public.players%rowtype; v_name text;
begin
 if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 v_name:=pg_catalog.btrim(p_name);
 if v_name is null or char_length(v_name) not between 1 and 24 then return game_private.fail('INVALID_NAME','Nombre no válido'); end if;
 if p_avatar_id is null or p_avatar_id not in ('chispa','moco','nube','pipo','boba','burbujas','champi','miga') then
 return game_private.fail('INVALID_AVATAR','Avatar no disponible'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.status <> 'lobby' or v_room.host_seen_at<clock_timestamp()-interval '12 hours' then
  return game_private.fail('ROOM_CLOSED','Ya no puedes editar tu perfil'); end if;
 select * into v_player from public.players where room_id=p_room_id and user_id=v_uid for update;
 if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a la sala'); end if;
 if v_player.status='removed' then return game_private.fail('PLAYER_REMOVED','Has sido expulsado'); end if;
 if v_player.last_seen_at<clock_timestamp()-interval '10 minutes' then
   return game_private.fail('PLAYER_EXPIRED','Vuelve a entrar en la sala'); end if;
 update public.players set display_name=v_name,avatar_id=p_avatar_id,updated_at=clock_timestamp()
  where id=v_player.id returning * into v_player;
 return game_private.done(jsonb_build_object('player',jsonb_build_object('id',v_player.id,
 'display_name',v_player.display_name,'avatar_id',v_player.avatar_id,'status',v_player.status)));
exception when others then
 raise log 'Adria update_my_profile failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo actualizar el perfil');
end $$;

create function public.remove_player(p_room_id uuid,p_player_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype; v_player public.players%rowtype;
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>auth.uid() then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
 if v_room.status<>'lobby' or v_room.host_seen_at<clock_timestamp()-interval '12 hours' then
  return game_private.fail('ROOM_CLOSED','Esta sala ya no está en espera'); end if;
 update public.players set status='removed',updated_at=clock_timestamp() where room_id=p_room_id and id=p_player_id
 returning * into v_player;
 if not found then return game_private.fail('NOT_AUTHORIZED','Jugador no encontrado'); end if;
 return game_private.done(jsonb_build_object('player_id',v_player.id,'status','removed'));
exception when others then
 raise log 'Adria remove_player failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo expulsar al jugador');
end $$;

create function public.close_room(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype;
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_room from public.rooms where id=p_room_id for update;
 if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
 if v_room.host_user_id<>auth.uid() then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
 if v_room.status='closed' then
  return game_private.done(jsonb_build_object('room_id',v_room.id,'status','closed')); end if;
 update public.rooms set status='closed',closed_at=clock_timestamp(),updated_at=clock_timestamp()
  where id=p_room_id;
 return game_private.done(jsonb_build_object('room_id',v_room.id,'status','closed'));
exception when others then
 raise log 'Adria close_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo cerrar la sala');
end $$;

-- Minimal event payload, no names/avatars/host identity. No event on heartbeats.
create function game_private.notify_room_change()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_room_id uuid;
begin
 if TG_TABLE_NAME='rooms' then v_room_id:=new.id; else v_room_id:=new.room_id; end if;
 perform realtime.send(jsonb_build_object('type','room_changed','room_id',v_room_id),
   'room_changed','room:'||v_room_id::text,true);
 return new;
end $$;
create trigger adria_player_join after insert on public.players
 for each row execute function game_private.notify_room_change();
create trigger adria_player_visible_change after update on public.players
 for each row when (old.display_name is distinct from new.display_name
   or old.avatar_id is distinct from new.avatar_id or old.status is distinct from new.status)
 execute function game_private.notify_room_change();
create trigger adria_room_status_change after update on public.rooms
 for each row when (old.status is distinct from new.status)
 execute function game_private.notify_room_change();

-- Channel authorization: room owner or non-expired, non-removed player.
create function game_private.can_receive(p_topic text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare v_room_id uuid; v_uid uuid:=auth.uid();
begin
 if v_uid is null or p_topic is null or p_topic !~ '^room:[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then return false; end if;
 v_room_id:=substr(p_topic,6)::uuid;
 return exists (
   select 1 from public.rooms r
   where r.id=v_room_id and r.status in ('lobby','playing')
     and r.host_seen_at >= clock_timestamp()-interval '12 hours'
     and (r.host_user_id=v_uid or exists (
       select 1 from public.players p where p.room_id=r.id and p.user_id=v_uid
       and p.status='active' and p.last_seen_at>=clock_timestamp()-interval '10 minutes'))
 );
end $$;
revoke all on function game_private.can_receive(text) from public, anon;
grant execute on function game_private.can_receive(text) to authenticated;
create policy adria_private_room_events on realtime.messages for select to authenticated
 using (game_private.can_receive(realtime.topic()));

-- No direct table queries; explicit EXECUTE on the ten RPCs only.
revoke all on all functions in schema public from public, anon, authenticated;
grant execute on function public.ensure_host_room(),
 public.get_joinable_room(text), public.join_room(text,text,text),
 public.get_my_player(uuid),public.list_room_players(uuid),
 public.heartbeat_player(uuid),public.heartbeat_host(uuid),
 public.update_my_profile(uuid,text,text),
 public.remove_player(uuid,uuid),public.close_room(uuid)
 to authenticated;
