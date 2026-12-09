-- Dibújalo y La Gran Fiesta sin tope de jugadores: juegan todos los de la sala (la sala ya admite hasta 16).
-- El mínimo pasa a 3, el menor número con el que cada cadena tiene alguien que vote.
-- Con 4 a 8 jugadores nada cambia: misma longitud de cadena, mismas cadenas y mismos autores de títulos.

alter table game_private.draw_matches drop constraint draw_matches_chain_count_check,
  add constraint draw_matches_chain_count_check check (chain_count >= 1);
alter table game_private.draw_players drop constraint draw_players_seat_check,
  add constraint draw_players_seat_check check (seat >= 0);
alter table game_private.draw_turns drop constraint draw_turns_chain_check,
  add constraint draw_turns_chain_check check (chain >= 1);
alter table game_private.draw_titles drop constraint draw_titles_chain_check,
  add constraint draw_titles_chain_check check (chain >= 1);
alter table game_private.draw_votes drop constraint draw_votes_chain_check,
  add constraint draw_votes_chain_check check (chain >= 1);

create or replace function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
returns uuid language plpgsql set search_path='' as $$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster < 3 or p_length not in (4,6)
    or p_chains not between 1 and roster
    or (select count(distinct id) from unnest(p_players) id)<>roster
    or (select count(*) from public.players where room_id=p_room and id=any(p_players) and status='active')<>roster
    or exists (
      select from unnest(array['phrase','drawing','description','titles','preview','vote','reveal','scores']) phase
      where coalesce((p_timings->>phase)::numeric,0) not between 1 and 300
    ) then
    raise exception 'INVALID_DRAW_CONFIGURATION';
  end if;
  insert into game_private.draw_matches(room_id, phase, chain_length, chain_count, timings, deadline)
  values(p_room,'phrase',p_length,p_chains,p_timings,clock_timestamp()+make_interval(secs=>(p_timings->>'phrase')::float8))
  returning id into new_match;

  insert into game_private.draw_players(match_id,player_id,seat,display_name,character_id,accessory_id)
  select new_match,p.id,roster_row.position-1,p.display_name,p.character_id,p.accessory_id
  from unnest(p_players) with ordinality roster_row(id,position) join public.players p using(id);

  insert into game_private.draw_turns(match_id,chain,step,player_id)
  select new_match,chain,step,p_players[1+(chain-1+step)%roster]
  from generate_series(1,p_chains) chain cross join generate_series(0,p_length-1) step;

  with cues as (
    select body,row_number() over () as chain from (
      select body from game_private.draw_prompts p where kind='phrase' and active
      order by exists(select from game_private.draw_turns t join game_private.draw_matches dm on dm.id=t.match_id
        where dm.room_id=p_room and t.step=0 and t.cue=p.body), random() limit p_chains
    ) chosen
  )
  update game_private.draw_turns t set cue=cues.body from cues
  where t.match_id=new_match and t.step=0 and t.chain=cues.chain;

  insert into game_private.draw_titles(match_id,chain,player_id)
  select new_match,chain,p_players[1+(chain-1+offset_in_chain)%roster]
  from generate_series(1,p_chains) chain cross join (
    -- Dos jugadores que ni empezaron la cadena ni hicieron el último dibujo (con 3 jugadores el último dibujo vuelve al autor).
    select k from generate_series(1,roster-1) k where k <> (p_length-1)%roster order by k limit 2
  ) offsets(offset_in_chain);
  return new_match;
end $$;
revoke all on function game_private.draw_create(uuid,uuid[],integer,integer,jsonb) from public,anon,authenticated;

create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, greatest(4, 2*(least(cardinality(p_roster),6)/2)),
    cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;

CREATE OR REPLACE FUNCTION public.draw_start(p_room_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; roster uuid[];
begin
 select * into room from public.rooms where id=p_room_id and host_user_id=auth.uid()
  and host_seen_at>now()-interval '12 hours' for update;
 if not found or not (room.status='lobby' or (room.status='finished' and room.active_mode='dibujalo')) then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select array_agg(id order by random()) into roster from public.players
 where room_id=room.id and status='active' and last_seen_at>clock_timestamp()-interval '90 seconds';
 if coalesce(cardinality(roster),0) < 3 then raise exception 'DRAW_PLAYER_COUNT'; end if;
 return game_private.draw_launch(room.id, roster, null);
end $function$;

create or replace function public.fiesta_start(p_room_id uuid, p_kind text default 'new')
returns uuid language plpgsql security definer set search_path to '' as $$
declare room public.rooms%rowtype; roster uuid[]; previous game_private.fiesta_matches%rowtype; new_id uuid;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into room from public.rooms where id = p_room_id and host_user_id = auth.uid()
    and host_seen_at > now() - interval '12 hours' for update;
  if not found then raise exception 'HOST_REQUIRED'; end if;
  if p_kind not in ('new','rematch','championship') then raise exception 'FIESTA_INVALID_KIND'; end if;
  select * into previous from game_private.fiesta_matches where room_id = room.id and closed_at is null for update;
  if found then
    if previous.phase <> 'finished' then raise exception 'FIESTA_ACTIVE'; end if;
    update game_private.fiesta_matches set closed_at = clock_timestamp() where id = previous.id;
  elsif room.status <> 'lobby' then
    raise exception 'FIESTA_ROOM_NOT_READY';
  end if;
  select array_agg(id order by joined_at, id) into roster from public.players
    where room_id = room.id and status = 'active' and user_id <> room.host_user_id
      and last_seen_at > clock_timestamp() - interval '90 seconds';
  if coalesce(cardinality(roster), 0) < 3 then raise exception 'FIESTA_PLAYER_COUNT'; end if;
  insert into game_private.fiesta_matches(room_id, series_id, series_no, deadline)
    values (room.id,
      case when p_kind = 'championship' and previous.id is not null then previous.series_id else gen_random_uuid() end,
      case when p_kind = 'championship' and previous.id is not null then previous.series_no + 1 else 1 end,
      clock_timestamp() + interval '9 seconds')
    returning id into new_id;
  insert into game_private.fiesta_players(match_id, player_id, seat, display_name, character_id, accessory_id)
    select new_id, p.id, r.position, p.display_name, p.character_id, p.accessory_id
    from unnest(roster) with ordinality r(id, position) join public.players p on p.id = r.id;
  update public.games set is_current = false where room_id = room.id and is_current;
  update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = room.id;
  return new_id;
end $$;

-- Escala de estrellas por puesto: del 9.º en adelante también se suma 1 estrella, como el 8.º.
create or replace function game_private.fiesta_scale(p_position integer)
returns integer language sql immutable set search_path to '' as $$
  select coalesce((array[10,8,6,5,4,3,2,1])[p_position], 1)
$$;
