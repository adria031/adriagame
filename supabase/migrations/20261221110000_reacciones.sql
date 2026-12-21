-- Reacciones: durante la partida, cada jugador puede mandar desde el móvil una reacción (risa, corazón, fuego o
-- tomate) que sale flotando en la tele. Son efímeras: se guardan como mucho un minuto y no dan puntos.
-- Límite: 3 reacciones cada 2 segundos por jugador; las que pasan del límite se ignoran sin error.
create table game_private.reactions (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  kind text not null check (kind in ('risa','corazon','fuego','tomate')),
  created_at timestamptz not null default clock_timestamp()
);
create index reactions_room on game_private.reactions(room_id, id);
create index reactions_player on game_private.reactions(player_id, created_at);
alter table game_private.reactions enable row level security;
revoke all on game_private.reactions from public, anon, authenticated;

create or replace function public.react(p_room_id uuid, p_kind text)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare player uuid;
begin
  if p_kind is null or p_kind not in ('risa','corazon','fuego','tomate') then raise exception 'REACTION_INVALID'; end if;
  select p.id into player from public.players p join public.rooms r on r.id = p.room_id
  where r.id = p_room_id and p.user_id = auth.uid() and p.status = 'active'
    and r.status = 'playing' and r.host_seen_at > now() - interval '12 hours';
  if player is null then raise exception 'REACTION_ACCESS_DENIED'; end if;
  perform pg_advisory_xact_lock(hashtext(player::text));
  if (select count(*) from game_private.reactions where player_id = player
      and created_at > clock_timestamp() - interval '2 seconds') >= 3 then
    return false;
  end if;
  delete from game_private.reactions where room_id = p_room_id and created_at < clock_timestamp() - interval '1 minute';
  insert into game_private.reactions(room_id, player_id, kind) values (p_room_id, player, p_kind);
  return true;
end $function$;

-- Para la tele: las reacciones nuevas desde «p_after». Sin «p_after» solo devuelve por dónde va (para no soltar
-- de golpe las de antes de abrir la pantalla). Solo las de los últimos 6 segundos, como mucho 40.
create or replace function public.reactions_since(p_room_id uuid, p_after bigint)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare last_id bigint;
begin
  if not exists(select from public.rooms where id = p_room_id and host_user_id = auth.uid()) then
    raise exception 'REACTION_ACCESS_DENIED';
  end if;
  select coalesce(max(id), 0) into last_id from game_private.reactions where room_id = p_room_id;
  if p_after is null then return jsonb_build_object('last', last_id, 'items', '[]'::jsonb); end if;
  return jsonb_build_object('last', greatest(last_id, p_after), 'items', coalesce((select jsonb_agg(jsonb_build_object(
      'id', x.id, 'kind', x.kind, 'player_id', x.player_id, 'display_name', p.display_name,
      'character_id', p.character_id, 'accessory_id', p.accessory_id) order by x.id)
    from (select * from game_private.reactions where room_id = p_room_id and id > p_after
      and created_at > clock_timestamp() - interval '6 seconds' order by id limit 40) x
    join public.players p on p.id = x.player_id), '[]'::jsonb));
end $function$;

revoke all on function public.react(uuid, text), public.reactions_since(uuid, bigint) from public, anon;
grant execute on function public.react(uuid, text), public.reactions_since(uuid, bigint) to authenticated;
