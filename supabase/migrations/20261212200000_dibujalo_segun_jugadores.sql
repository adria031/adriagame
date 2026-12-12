-- Dibújalo según el número de jugadores.
-- Con la cadena de 4 pasos y menos de 6 jugadores, todos tocaban todos los dibujos: adivinaba quien había hecho
-- el último dibujo y apenas quedaba nadie para votar. Ahora:
-- · Menos de 6 jugadores: cada dibujo es frase → dibujo. Desde 6: la cadena de 4 pasos.
-- · Quien ha tocado un dibujo (cualquier paso) no adivina ni vota en él; adivinan hasta dos de los demás y votan todos los demás.
-- · Si hay pocas respuestas, la votación se completa con frases del banco (señuelos sin autor) hasta 4 opciones.
alter table game_private.draw_matches drop constraint draw_matches_chain_length_check,
  add constraint draw_matches_chain_length_check check (chain_length in (2,4,6));

-- ¿Este jugador ha hecho algún paso de esta cadena? Entonces no adivina ni vota en ella.
create or replace function game_private.draw_excluded(p_match uuid, p_chain integer, p_player uuid)
returns boolean language sql stable set search_path to '' as $$
  select exists(select from game_private.draw_turns
    where match_id=p_match and chain=p_chain and player_id=p_player)
$$;

create or replace function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
returns uuid language plpgsql set search_path to '' as $function$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster < 3 or p_length not in (2,4,6) or p_length > roster - 1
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
    -- Adivinan la frase hasta dos jugadores que no han tocado este dibujo (las posiciones de la cadena van de 0 a p_length-1).
    select k from generate_series(p_length,roster-1) k order by k limit 2
  ) offsets(offset_in_chain);
  return new_match;
end $function$;

create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, case when cardinality(p_roster) >= 6 then 4 else 2 end,
    cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;

-- Opciones de la votación: la original, las descripciones, las respuestas que no la aciertan y, si hacen falta,
-- frases del banco que no han salido en la partida, hasta tener 4.
create or replace function game_private.draw_prepare(p_match uuid,p_chain integer) returns void
language sql set search_path to '' as $function$
  with candidates as (
    select body#>>'{}' body,player_id,step=0 original,true required
    from game_private.draw_turns where match_id=p_match and chain=p_chain and step%2=0
      and (step=0 or not game_private.draw_guess_match(body#>>'{}', game_private.draw_original(p_match,p_chain)))
    union all
    select body,player_id,false,false from game_private.draw_titles
      where match_id=p_match and chain=p_chain and body is not null
        and not game_private.draw_guess_match(body, game_private.draw_original(p_match,p_chain))
  ), groups as (
    select (array_agg(body order by original desc,required desc,body))[1] body,
      bool_or(original) original,bool_or(required) required,array_agg(distinct player_id) authors
    from candidates where body is not null group by game_private.draw_normalize(body)
  ), chosen as (
    select body,original,authors from groups order by required desc,random() limit 6
  ), decoys as (
    select p.body,false original,'{}'::uuid[] authors from game_private.draw_prompts p
    where p.kind='phrase' and p.active
      and not exists(select from game_private.draw_turns t where t.match_id=p_match and t.step=0
        and (t.cue=p.body or game_private.draw_normalize(t.body#>>'{}')=game_private.draw_normalize(p.body)))
      and not exists(select from chosen c where game_private.draw_normalize(c.body)=game_private.draw_normalize(p.body))
    order by random() limit greatest(0, 4-(select count(*) from chosen))
  ), options as (
    select * from chosen union all select * from decoys
  )
  insert into game_private.draw_options(match_id,chain,number,body,original,authors)
  select p_match,p_chain,row_number() over(order by random()),body,original,authors from options
$function$;

create or replace function game_private.draw_score(p_match uuid,p_chain integer) returns void
language sql set search_path to '' as $function$
 with choices as (
   select v.player_id,o.original,o.authors
   from game_private.draw_votes v join game_private.draw_options o on o.id=v.option_id
   where v.match_id=p_match and v.chain=p_chain
 ), guesses as (
   select t.player_id from game_private.draw_titles t
   where t.match_id=p_match and t.chain=p_chain
     and game_private.draw_guess_match(t.body, game_private.draw_original(p_match,p_chain))
     and not game_private.draw_excluded(p_match,p_chain,t.player_id)
 ), hits as (
   select player_id from choices where original union all select player_id from guesses
 ), events as (
   select player_id,'correct' reason,1000 points from choices where original
   union all select player_id,'guessed',1000 from guesses
   union all select unnest(authors),'fooled',500 from choices where not original
   union all select t.player_id,case when t.step=0 then 'original' else 'final_artist' end,300
     from hits cross join game_private.draw_turns t
     join game_private.draw_matches m on m.id=t.match_id
     where t.match_id=p_match and t.chain=p_chain and t.step in (0,m.chain_length-1)
   union all select t.player_id,'exact',500 from game_private.draw_turns t
     where t.match_id=p_match and t.chain=p_chain and t.step>0 and t.step%2=0 and not t.wildcard
       and game_private.draw_guess_match(t.body#>>'{}', game_private.draw_original(p_match,p_chain))
       -- Quien ya vio la frase original (autor y primer dibujante) no puede ganar ¡Clavado! copiándola.
       and not exists(select from game_private.draw_turns s where s.match_id=p_match and s.chain=p_chain
         and s.step in (0,1) and s.player_id=t.player_id)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$function$;

revoke all on function game_private.draw_excluded(uuid,integer,uuid), game_private.draw_create(uuid,uuid[],integer,integer,jsonb),
  game_private.draw_launch(uuid,uuid[],uuid), game_private.draw_prepare(uuid,integer), game_private.draw_score(uuid,integer)
  from public, anon, authenticated;
