-- Nuevo Dibújalo: cada jugador recibe en secreto algo del banco (una persona, un animal, un objeto…) y todos dibujan
-- a la vez. Después, en la tele, sale cada dibujo con 4 respuestas (la buena y tres parecidas) y los demás adivinan.
-- · Al salir las respuestas hay 2 s para leer (no se puede votar); después empieza la cuenta atrás de 15 s.
-- · Acertar: de 1000 (al empezar la cuenta atrás) a 500 (al acabar) según lo rápido que se responde.
-- · El dibujante: 300 puntos por cada persona que acierta su dibujo.
-- Se reutilizan las tablas del modo anterior: cada dibujo es una «cadena» de un solo paso (paso 1, el dibujo),
-- cue guarda la respuesta secreta y draw_options las cuatro opciones.

alter table game_private.draw_votes add column if not exists voted_at timestamptz not null default clock_timestamp();

create or replace function game_private.draw_default_timings()
returns jsonb language sql immutable set search_path to '' as $$
  select '{"phrase":40,"drawing":80,"description":35,"titles":60,"preview":3,"read":2,"vote":15,"reveal":5,"scores":10}'::jsonb
$$;

-- p_length se mantiene por compatibilidad: siempre es un dibujo por jugador (cadena de 2 = paso 1 el dibujo).
create or replace function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
returns uuid language plpgsql set search_path to '' as $function$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster < 3 or p_chains <> roster
    or (select count(distinct id) from unnest(p_players) id)<>roster
    or (select count(*) from public.players where room_id=p_room and id=any(p_players) and status='active')<>roster
    or exists (
      select from unnest(array['phrase','drawing','description','titles','preview','vote','reveal','scores']) phase
      where coalesce((p_timings->>phase)::numeric,0) not between 1 and 300
    ) then
    raise exception 'INVALID_DRAW_CONFIGURATION';
  end if;
  insert into game_private.draw_matches(room_id, phase, step, chain_length, chain_count, timings, deadline)
  values(p_room,'drawing',1,2,roster,p_timings,clock_timestamp()+make_interval(secs=>(p_timings->>'drawing')::float8))
  returning id into new_match;

  insert into game_private.draw_players(match_id,player_id,seat,display_name,character_id,accessory_id)
  select new_match,p.id,roster_row.position-1,p.display_name,p.character_id,p.accessory_id
  from unnest(p_players) with ordinality roster_row(id,position) join public.players p using(id);

  -- Cada jugador dibuja una cosa distinta del banco; primero las que esta sala no ha dibujado aún.
  insert into game_private.draw_turns(match_id,chain,step,player_id,cue)
  select new_match,chosen.n,1,p_players[chosen.n],chosen.answer
  from (
    select answer,row_number() over (order by used, r) as n from (
      select i.answer, random() as r,
        exists(select from game_private.draw_turns t join game_private.draw_matches dm on dm.id=t.match_id
          where dm.room_id=p_room and t.cue=i.answer) as used
      from game_private.draw_items i where i.active
    ) pool
  ) chosen where chosen.n <= roster;
  if (select count(*) from game_private.draw_turns where match_id=new_match) <> roster then
    raise exception 'INVALID_DRAW_CONFIGURATION';
  end if;
  return new_match;
end $function$;

create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, 2, cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;

-- Lo que el móvil necesita para dibujar: la palabra secreta y su categoría.
create or replace function game_private.draw_assignment(p_match uuid, p_player uuid)
returns jsonb language sql stable set search_path to '' as $function$
  select jsonb_build_object(
    'chain',t.chain,
    'input',to_jsonb(t.cue),
    'category',(select category from game_private.draw_items where answer=t.cue),
    'confirmed',t.confirmed_at is not null,
    'draft',case when t.draft is not null then
      jsonb_build_object('revision',t.draft_revision,'strokes',t.draft) else null end
  )
  from game_private.draw_matches m
  join game_private.draw_turns t on t.match_id=m.id and t.step=m.step and t.player_id=p_player
  where m.id=p_match and m.phase='drawing'
$function$;

-- Las cuatro opciones de un dibujo: la buena y sus tres parecidas, en orden al azar.
create or replace function game_private.draw_prepare(p_match uuid,p_chain integer) returns void
language sql set search_path to '' as $function$
  insert into game_private.draw_options(match_id,chain,number,body,original,authors)
  select p_match,p_chain,row_number() over(order by random()),o.body,o.original,'{}'::uuid[]
  from game_private.draw_turns t
  join game_private.draw_items i on i.answer=t.cue
  cross join lateral (select t.cue as body,true as original union all select unnest(i.decoys),false) o
  where t.match_id=p_match and t.chain=p_chain and t.step=1
    and not exists(select from game_private.draw_options x where x.match_id=p_match and x.chain=p_chain)
$function$;

-- Fin del tiempo de dibujar: se guardan los borradores, se preparan las opciones de todos los dibujos y empieza el desfile.
create or replace function game_private.draw_advance_chain(p_match uuid, p_version integer)
returns boolean language plpgsql set search_path to '' as $function$
declare game game_private.draw_matches%rowtype; chain_order integer[];
begin
  select * into game from game_private.draw_matches where id=p_match for update;
  if not found or game.version<>p_version or game.phase<>'drawing' then return false; end if;
  if game.deadline>clock_timestamp() and exists (
    select from game_private.draw_turns where match_id=p_match and step=game.step and confirmed_at is null
  ) then return false; end if;
  update game_private.draw_turns set body=coalesce(draft,'[]'::jsonb),draft=null,confirmed_at=clock_timestamp()
    where match_id=p_match and step=game.step and confirmed_at is null;
  select array_agg(n order by random()) into chain_order from generate_series(1,game.chain_count) n;
  perform game_private.draw_prepare(p_match,n) from unnest(chain_order) n;
  update game_private.draw_matches set phase='preview',presentation=chain_order,active_chain=chain_order[1],
    version=version+1,deadline=clock_timestamp()+make_interval(secs=>(game.timings->>'preview')::float8)
    where id=p_match;
  return true;
end $function$;

-- Puntos de un dibujo: quien acierta gana de 500 a 1000 según la rapidez; el dibujante, 300 por cada acierto.
-- Se llama al cerrar la votación, cuando el plazo de la partida aún es el de la votación.
create or replace function game_private.draw_score(p_match uuid,p_chain integer) returns void
language sql set search_path to '' as $function$
 with game as (
   select deadline,(timings->>'vote')::numeric as seconds from game_private.draw_matches where id=p_match
 ), hits as (
   select v.player_id,
     500+round(500*greatest(0,least(1,extract(epoch from (g.deadline-v.voted_at))/g.seconds)))::integer as points
   from game_private.draw_votes v join game_private.draw_options o on o.id=v.option_id cross join game g
   where v.match_id=p_match and v.chain=p_chain and o.original
 ), events as (
   select player_id,'correct' reason,1 quantity,points from hits
   union all select t.player_id,'final_artist',(select count(*) from hits)::integer,300*(select count(*) from hits)::integer
     from game_private.draw_turns t where t.match_id=p_match and t.chain=p_chain and t.step=1
       and exists(select from hits)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,quantity,points from events
 on conflict do nothing
$function$;

create or replace function public.draw_tick(p_match uuid, p_version integer)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare m game_private.draw_matches%rowtype; next_phase text; duration float8;
begin
 perform 1 from public.rooms r join game_private.draw_matches d on d.room_id=r.id
 where d.id=p_match and r.host_user_id=auth.uid() and r.status='playing' and r.active_mode='dibujalo'
 and r.host_seen_at>now()-interval '12 hours' for update of r;
 if not found then raise exception 'DRAW_ACCESS_DENIED'; end if;
 select * into m from game_private.draw_matches where id=p_match for update;
 if m.version<>p_version or m.phase='finished' then return false; end if;
 if m.phase='drawing' then return game_private.draw_advance_chain(m.id,m.version); end if;
 -- La votación se cierra antes si ya han votado todos los que pueden (todos menos el dibujante).
 if m.deadline>clock_timestamp() and not (m.phase='vote' and not exists (
     select from game_private.draw_players dp join public.players p on p.id=dp.player_id and p.status='active'
     where dp.match_id=m.id and not game_private.draw_excluded(m.id,m.active_chain,dp.player_id)
     and not exists(select from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.player_id=dp.player_id)
   )) then return false; end if;
 case m.phase
 when 'intro' then next_phase:='drawing'; m.step:=1;
 when 'preview' then next_phase:='vote';
 when 'vote' then
   perform game_private.draw_score(m.id,m.active_chain);
   update game_private.draw_players dp set points=coalesce((
     select sum(a.points) from game_private.draw_awards a where a.match_id=dp.match_id and a.player_id=dp.player_id),0)
     where dp.match_id=m.id;
   next_phase:='reveal';
 when 'reveal' then
   if m.active_chain=m.presentation[m.chain_count] then next_phase:='scores';
   else
     m.active_chain:=m.presentation[array_position(m.presentation,m.active_chain)+1];
     next_phase:='preview';
   end if;
 when 'scores' then
   next_phase:='finished';
   update public.rooms set status='finished',updated_at=clock_timestamp() where id=m.room_id;
 else return false;
 end case;
 -- La votación dura la lectura (2 s) más la cuenta atrás.
 duration:=case next_phase when 'finished' then null
   when 'vote' then (m.timings->>'vote')::float8+coalesce((m.timings->>'read')::float8,0)
   else (m.timings->>next_phase)::float8 end;
 update game_private.draw_matches set phase=next_phase,step=m.step,active_chain=m.active_chain,
 version=version+1,deadline=clock_timestamp()+make_interval(secs=>duration),
 finished_at=case when next_phase='finished' then clock_timestamp() end where id=m.id;
 return true;
end $function$;

-- Estado para la tele y los móviles. La respuesta buena no se envía hasta la revelación.
create or replace function public.draw_state(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare room public.rooms%rowtype; m game_private.draw_matches%rowtype; player uuid; host boolean; result jsonb;
 shown boolean; choices jsonb;
begin
 select * into room from public.rooms where id=p_room_id and active_mode='dibujalo' and status in ('playing','finished')
 and host_seen_at>now()-interval '12 hours';
 if not found or auth.uid() is null then return null; end if;
 select * into m from game_private.draw_matches where room_id=room.id order by created_at desc,id desc limit 1;
 host:=room.host_user_id=auth.uid(); player:=game_private.draw_member(m.id);
 if not host and player is null then return null; end if;
 result:=jsonb_build_object('id',m.id,'phase',m.phase,'version',m.version,'step',m.step,'length',m.chain_length,
   'chain',m.active_chain,'deadline',m.deadline,'server_now',statement_timestamp(),'me',player,
   'artist',(select player_id from game_private.draw_turns where match_id=m.id and chain=m.active_chain and step=1),
   'turn',array_position(m.presentation,m.active_chain),'turns',m.chain_count,
   'vote_seconds',(m.timings->>'vote')::numeric,'read_seconds',coalesce((m.timings->>'read')::numeric,0),
   'players',(select jsonb_agg(to_jsonb(d) - 'match_id' - 'seat' || jsonb_build_object('confirmed',
    case when m.phase='vote' then exists(select from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.player_id=d.player_id)
      else exists(select from game_private.draw_turns t where t.match_id=m.id and t.player_id=d.player_id and t.step=1 and t.confirmed_at is not null) end)
      order by d.seat) from game_private.draw_players d where d.match_id=m.id));
 if m.phase='drawing' and not host then
   result:=result||jsonb_build_object('assignment',game_private.draw_assignment(m.id,player));
 elsif m.phase in ('preview','vote','reveal') then
   shown:=m.phase='reveal';
   result:=result||jsonb_build_object('drawing',(select body from game_private.draw_turns where match_id=m.id and chain=m.active_chain and step=1),
     'excluded',game_private.draw_excluded(m.id,m.active_chain,player),
     'guessed',false,
     'voted',exists(select from game_private.draw_votes where match_id=m.id and chain=m.active_chain and player_id=player));
   if m.phase in ('vote','reveal') then
     select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'number',o.number,'text',o.body,'mine',false) ||
       case when shown then jsonb_build_object('original',o.original,'authors','[]'::jsonb,'voters',
         coalesce((select jsonb_agg(v.player_id order by v.voted_at) from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.option_id=o.id),'[]'::jsonb))
       else '{}'::jsonb end order by o.number),'[]'::jsonb) into choices
     from game_private.draw_options o where o.match_id=m.id and o.chain=m.active_chain;
     result:=result||jsonb_build_object('options',choices);
   end if;
   if shown and not host then
     result:=result||jsonb_build_object('awards',coalesce((select jsonb_agg(to_jsonb(a)-'match_id'-'player_id'-'chain')
       from game_private.draw_awards a where a.match_id=m.id and a.chain=m.active_chain and a.player_id=player),'[]'::jsonb));
   elsif shown and host then
     result:=result||jsonb_build_object('awards',coalesce((select jsonb_agg(to_jsonb(a)-'match_id'-'chain')
       from game_private.draw_awards a where a.match_id=m.id and a.chain=m.active_chain),'[]'::jsonb));
   end if;
 elsif m.phase in ('scores','finished') then
   result:=result||jsonb_build_object('ranking',(select jsonb_agg(to_jsonb(d) order by rank,player_id) from (
     select player_id,display_name,character_id,accessory_id,points,rank() over(order by points desc) rank
     from game_private.draw_players where match_id=m.id) d));
   if host and m.phase='finished' then
     result:=result||jsonb_build_object('championship',(select jsonb_agg(to_jsonb(d) order by rank,player_id) from (
       select player_id,max(display_name) display_name,sum(points) points,rank() over(order by sum(points) desc) rank
       from game_private.draw_players d join game_private.draw_matches g on g.id=d.match_id
       where g.room_id=room.id and g.finished_at is not null group by player_id) d));
   end if;
 end if;
 return result;
end $function$;

-- Votar: igual que antes, pero no se admite durante los segundos de lectura.
CREATE OR REPLACE FUNCTION public.draw_send(p_match uuid, p_version integer, p_kind text, p_value jsonb, p_revision bigint DEFAULT 1)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m game_private.draw_matches%rowtype; player uuid; chosen game_private.draw_options%rowtype; title jsonb;
begin
 perform 1 from public.rooms r join game_private.draw_matches d on d.room_id=r.id
 where d.id=p_match and r.active_mode='dibujalo' and r.status='playing' and r.host_seen_at>now()-interval '12 hours' for update of r;
 if not found then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select * into m from game_private.draw_matches where id=p_match for update;
 player:=game_private.draw_member(p_match);
 if player is null then raise exception 'DRAW_ACCESS_DENIED'; end if;
 if m.version<>p_version or m.deadline<=clock_timestamp() then raise exception 'DRAW_OUTSIDE_WINDOW'; end if;
 if p_kind in ('draft','confirm') and m.phase in ('phrase','drawing','description') then
   if p_revision is null or p_revision not between 1 and 9007199254740991
     or (p_kind='draft' and m.phase<>'drawing') then raise exception 'INVALID_DRAW_REQUEST'; end if;
   if not game_private.draw_write_turn(m.id,player,m.version,p_value,p_revision,p_kind='confirm') then
     raise exception 'DRAW_ALREADY_SENT'; end if;
 elsif p_kind='titles' and m.phase='titles' then
   if jsonb_typeof(p_value) is distinct from 'array' then raise exception 'INVALID_DRAW_TITLES'; end if;
   if jsonb_array_length(p_value)<>(select count(*) from game_private.draw_titles where match_id=m.id and player_id=player)
     then raise exception 'INVALID_DRAW_TITLES'; end if;
   for title in select value from jsonb_array_elements(p_value) loop
     if jsonb_typeof(title->'text') is distinct from 'string' or char_length(btrim(title->>'text')) not between 1 and 60 then
       raise exception 'INVALID_DRAW_TITLES';
     end if;
     update game_private.draw_titles set body=btrim(title->>'text')
       where match_id=m.id and player_id=player and chain=(title->>'chain')::int and body is null;
     if not found then raise exception 'INVALID_DRAW_TITLES'; end if;
   end loop;
 elsif p_kind='vote' and m.phase='vote' then
   select * into chosen from game_private.draw_options
     where id=(p_value#>>'{}')::uuid and match_id=m.id and chain=m.active_chain;
   -- Los primeros segundos son para leer las respuestas: la cuenta atrás (y el voto) empieza después.
   -- (300 ms de margen por si el reloj del móvil va un pelín adelantado.)
   if clock_timestamp()<m.deadline-make_interval(secs=>(m.timings->>'vote')::float8+0.3) then raise exception 'DRAW_VOTE_NOT_OPEN'; end if;
   if not found or player=any(chosen.authors) or game_private.draw_excluded(m.id,m.active_chain,player)
     or game_private.draw_guessed(m.id,m.active_chain,player) then
     raise exception 'DRAW_VOTE_FORBIDDEN';
   end if;
   insert into game_private.draw_votes values(m.id,m.active_chain,player,chosen.id) on conflict do nothing;
   if not found then raise exception 'DRAW_ALREADY_VOTED'; end if;
 else raise exception 'INVALID_DRAW_REQUEST';
 end if;
 return true;
end $function$;

revoke all on function game_private.draw_default_timings(), game_private.draw_create(uuid,uuid[],integer,integer,jsonb),
  game_private.draw_launch(uuid,uuid[],uuid), game_private.draw_assignment(uuid,uuid), game_private.draw_prepare(uuid,integer),
  game_private.draw_advance_chain(uuid,integer), game_private.draw_score(uuid,integer)
  from public, anon, authenticated;
