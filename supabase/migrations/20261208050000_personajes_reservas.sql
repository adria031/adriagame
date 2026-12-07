-- Catálogo y reservas, después de ritmo_concurso. Los perfiles antiguos
-- conservan su avatar; el perfil de sala sigue siendo la identidad del mando.
create table game_private.characters (
  id text primary key check (id ~ '^[a-z][a-z0-9-]{0,47}$'),
  enabled boolean not null default true
);
create table game_private.character_accessories (
  id text primary key
);
revoke all on game_private.characters, game_private.character_accessories from public, anon, authenticated;

insert into game_private.characters(id) values
  ('alba'), ('basilio'), ('cecilia'), ('dario'), ('elvira'), ('fede'), ('gala'), ('hugo'), ('ines'), ('jano'), ('kira'), ('lolo'), ('mara'), ('nico'), ('olga'), ('paco'), ('quime'), ('rita'), ('siro'), ('tina'), ('ulises'), ('vera'), ('wanda'), ('ximena'), ('yago');
insert into game_private.character_accessories(id) values
  ('none'),('glasses'),('hat'),('crown'),('bow');

alter table public.players
  add column character_id text references game_private.characters(id),
  add column accessory_id text references game_private.character_accessories(id),
  add constraint players_character_accessory_pair check ((character_id is null)=(accessory_id is null));
create unique index players_unique_room_character on public.players(room_id,character_id)
  where status='active' and character_id is not null;

alter table public.game_players
  add column character_id text references game_private.characters(id),
  add column accessory_id text references game_private.character_accessories(id);

create function game_private.snapshot_character()
returns trigger language plpgsql set search_path = ''
as $$
begin
  select p.character_id,p.accessory_id into new.character_id,new.accessory_id
  from public.players p where p.id=new.player_id;
  return new;
end
$$;
revoke all on function game_private.snapshot_character() from public,anon,authenticated;
create trigger adria_snapshot_character before insert on public.game_players
  for each row execute function game_private.snapshot_character();

create trigger adria_character_change after update on public.players
  for each row when (old.character_id is distinct from new.character_id
    or old.accessory_id is distinct from new.accessory_id)
  execute function game_private.notify_room_change();

-- Room code is required, just as for entry. Return display names but no
-- identities, session data or match information to unaffiliated visitors.
create function public.get_room_characters(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_lobby jsonb; v_room uuid; v_uid uuid := auth.uid();
begin
  v_lobby := public.get_joinable_room(p_code);
  if v_lobby->>'ok' is distinct from 'true' then return v_lobby; end if;
  v_room := (v_lobby#>>'{data,room,id}')::uuid;
  return game_private.done(jsonb_build_object(
    'enabled', coalesce((select jsonb_agg(id order by id) from game_private.characters where enabled),'[]'::jsonb),
    'reservations', coalesce((
      select jsonb_agg(jsonb_build_object('character_id',character_id,'display_name',display_name,'mine',user_id=v_uid))
      from public.players where room_id=v_room and status='active'
        and character_id is not null and last_seen_at>=statement_timestamp()-interval '10 minutes'
    ),'[]'::jsonb)
  ));
end
$$;

create function public.choose_room_character(p_code text,p_name text,p_character_id text,p_accessory_id text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_now timestamptz;
  v_player uuid;
  v_legacy_avatar text;
  v_result jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select * into v_room from public.rooms where code=p_code for update;
  if not found then return game_private.fail('ROOM_NOT_FOUND','Sala no encontrada'); end if;
  v_now := clock_timestamp();
  if v_room.status<>'lobby' or v_room.host_seen_at<v_now-interval '12 hours'
    then return game_private.fail('ROOM_CLOSED','La sala ya no admite cambios'); end if;
  if v_room.host_user_id=v_uid then return game_private.fail('NOT_AUTHORIZED','El presentador no ocupa plaza'); end if;
  if exists(select 1 from public.players where room_id=v_room.id and user_id=v_uid and status='removed')
    then return game_private.fail('PLAYER_REMOVED','El anfitrión te ha expulsado'); end if;
  if not exists(select 1 from game_private.characters where id=p_character_id and enabled)
    then return game_private.fail('INVALID_CHARACTER','Personaje no disponible'); end if;
  if not exists(select 1 from game_private.character_accessories where id=p_accessory_id)
    then return game_private.fail('INVALID_ACCESSORY','Accesorio no disponible'); end if;
  if exists(select 1 from public.players where room_id=v_room.id and user_id<>v_uid
    and character_id=p_character_id and status='active' and last_seen_at>=v_now-interval '10 minutes')
    then return game_private.fail('CHARACTER_TAKEN','Ese personaje ya está reservado'); end if;

  select avatar_id into v_legacy_avatar from public.players
    where room_id=v_room.id and user_id=v_uid;
  v_result := public.join_room(p_code,p_name,coalesce(v_legacy_avatar,'nube'));
  if v_result->>'ok' is distinct from 'true' then return v_result; end if;
  v_player := (v_result#>>'{data,player,id}')::uuid;
  update public.players set character_id=null,accessory_id=null
    where room_id=v_room.id and id<>v_player and status='active'
      and character_id=p_character_id and last_seen_at<v_now-interval '10 minutes';
  update public.players set character_id=p_character_id,accessory_id=p_accessory_id where id=v_player;
  return jsonb_set(v_result,'{data,player}',(v_result#>'{data,player}') ||
    jsonb_build_object('character_id',p_character_id,'accessory_id',p_accessory_id));
exception when unique_violation then
  return game_private.fail('CHARACTER_TAKEN','Ese personaje ya está reservado');
end
$$;

revoke all on function public.get_room_characters(text),
  public.choose_room_character(text,text,text,text) from public,anon,authenticated;
grant execute on function public.get_room_characters(text),
  public.choose_room_character(text,text,text,text) to authenticated;

create or replace function public.get_joinable_room(p_code text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_room public.rooms%rowtype; v_count bigint; v_now timestamptz := clock_timestamp();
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
   'status',v_room.status,'occupied_count',v_count,'character_selection',true)));
exception when others then
 raise log 'Adria get_joinable_room failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

create or replace function public.get_my_player(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_player public.players%rowtype; v_now timestamptz:=clock_timestamp();
begin
 if auth.uid() is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
 select * into v_player from public.players where room_id=p_room_id and user_id=auth.uid();
 if not found then return game_private.done(jsonb_build_object('player',null)); end if;
 return game_private.done(jsonb_build_object('player',jsonb_build_object('id',v_player.id,
   'display_name',v_player.display_name,'avatar_id',v_player.avatar_id,
   'character_id',v_player.character_id,'accessory_id',v_player.accessory_id,
   'status',case when v_player.status='removed' then 'removed'
     when v_player.last_seen_at < v_now-interval '10 minutes' then 'expired'
     when v_player.last_seen_at < v_now-interval '90 seconds' then 'disconnected'
     else 'active' end)));
exception when others then
 raise log 'Adria get_my_player failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo recuperar el jugador');
end $$;

create or replace function public.list_room_players(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid:=auth.uid(); v_room public.rooms%rowtype; v_now timestamptz:=clock_timestamp();
 v_players jsonb; v_occupied bigint; v_connected bigint;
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
    'avatar_id',avatar_id,'character_id',character_id,'accessory_id',accessory_id,'status',case when last_seen_at>=v_now-interval '90 seconds'
       then 'connected' else 'disconnected' end) order by joined_at),'[]'::jsonb),
    count(*), count(*) filter (where last_seen_at>=v_now-interval '90 seconds')
  into v_players,v_occupied,v_connected
  from public.players
  where room_id=p_room_id and status='active' and last_seen_at>=v_now-interval '10 minutes';
 return game_private.done(jsonb_build_object('players',v_players,'counts',
  jsonb_build_object('occupied',v_occupied,'connected',v_connected),
  'room_status',v_room.status,'server_time',v_now));
exception when others then
 raise log 'Adria list_room_players failed SQLSTATE %',SQLSTATE;
 return game_private.fail('INTERNAL_ERROR','No se pudo consultar la sala');
end $$;

-- Keep the original authorization and private answer/vote projection.
alter function public.get_game_view(text) set schema game_private;
alter function game_private.get_game_view(text) rename to get_game_view_before_characters;
revoke all on function game_private.get_game_view_before_characters(text) from public,anon,authenticated;

create function public.get_game_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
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
$$;
revoke all on function public.get_game_view(text) from public,anon,authenticated;
grant execute on function public.get_game_view(text) to authenticated;
