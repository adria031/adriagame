-- Dibújalo: en vez de inventar títulos falsos, cada uno escribe lo que cree que era la frase original.
-- · Si la acierta, suma 1000 (igual que acertar votando), no aparece como opción y no vota en ese dibujo.
-- · Si no la acierta, su respuesta sale en la votación y gana 500 por cada jugador que la elija.
-- · Acierto: sin artículos, tildes ni mayúsculas, en cualquier orden, plural o singular y con una letra de error por palabra.
-- · Escriben dos jugadores que no conocen la frase (ni el autor ni el primer dibujante); con 3 jugadores, uno.
-- · Las descripciones que coinciden con la original siguen ganando ¡Clavado! y tampoco salen como opción.

-- Palabras comparables de una frase: normalizada, sin artículos y en singular.
create or replace function game_private.draw_words(p_text text) returns text[]
language sql immutable set search_path='' as $$
  select coalesce(array_agg(w order by w), '{}') from (
    select case
      when length(word) > 4 and word ~ 'ces$' then regexp_replace(word, 'ces$', 'z')
      when length(word) > 4 and word ~ '[^aeiou]es$' then regexp_replace(word, 'es$', '')
      when length(word) > 3 and word ~ 's$' then regexp_replace(word, 's$', '')
      else word end w
    from unnest(string_to_array(game_private.draw_normalize(coalesce(p_text, '')), ' ')) word
    where word <> '' and word not in ('el','la','los','las','lo','un','una','unos','unas','al','del')
  ) words
$$;

-- Dos palabras iguales o a una letra de distancia (cambiada, sobrante o que falta), si la más larga tiene 4 letras o más.
create or replace function game_private.draw_one_edit(a text, b text) returns boolean
language plpgsql immutable set search_path='' as $$
declare i integer := 1; la integer := length(a); lb integer := length(b);
begin
  if a = b then return true; end if;
  if greatest(la, lb) < 4 or abs(la - lb) > 1 then return false; end if;
  while i <= least(la, lb) and substr(a, i, 1) = substr(b, i, 1) loop i := i + 1; end loop;
  if la = lb then return substr(a, i + 1) = substr(b, i + 1); end if;
  if la > lb then return substr(a, i + 1) = substr(b, i); end if;
  return substr(a, i) = substr(b, i + 1);
end $$;

-- ¿La respuesta es la frase original? Mismas palabras en cualquier orden, cada una exacta o con una letra de error.
create or replace function game_private.draw_guess_match(p_guess text, p_original text) returns boolean
language plpgsql immutable set search_path='' as $$
declare g text[] := game_private.draw_words(p_guess); o text[] := game_private.draw_words(p_original);
  word text; pos integer; found_at integer;
begin
  if cardinality(g) = 0 or cardinality(g) <> cardinality(o) then return false; end if;
  foreach word in array g loop
    found_at := array_position(o, word);
    if found_at is null then
      for pos in 1..cardinality(o) loop
        if o[pos] is not null and game_private.draw_one_edit(word, o[pos]) then found_at := pos; exit; end if;
      end loop;
    end if;
    if found_at is null then return false; end if;
    o[found_at] := null;
  end loop;
  return true;
end $$;

create or replace function game_private.draw_original(p_match uuid, p_chain integer) returns text
language sql stable set search_path='' as $$
  select body#>>'{}' from game_private.draw_turns where match_id=p_match and chain=p_chain and step=0
$$;

-- ¿Este jugador ya acertó la frase original de esta cadena al escribir su respuesta?
create or replace function game_private.draw_guessed(p_match uuid, p_chain integer, p_player uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(select from game_private.draw_titles t where t.match_id=p_match and t.chain=p_chain and t.player_id=p_player
    and game_private.draw_guess_match(t.body, game_private.draw_original(p_match, p_chain)))
$$;

-- Opciones de la votación: la original, las descripciones y las respuestas que no la aciertan.
create or replace function game_private.draw_prepare(p_match uuid,p_chain integer) returns void
language sql set search_path='' as $$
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
    select * from groups order by required desc,random() limit 6
  )
  insert into game_private.draw_options(match_id,chain,number,body,original,authors)
  select p_match,p_chain,row_number() over(order by random()),body,original,authors from chosen
$$;

create or replace function game_private.draw_score(p_match uuid,p_chain integer) returns void
language sql set search_path='' as $$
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
       and not game_private.draw_excluded(p_match,p_chain,t.player_id)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$$;

revoke all on function game_private.draw_words(text), game_private.draw_one_edit(text,text), game_private.draw_guess_match(text,text),
  game_private.draw_original(uuid,integer), game_private.draw_guessed(uuid,integer,uuid),
  game_private.draw_prepare(uuid,integer), game_private.draw_score(uuid,integer) from public,anon,authenticated;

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
    -- Adivinan la frase dos jugadores que no la conocen: ni el autor (posición 0) ni el primer dibujante (posición 1).
    -- Con 3 jugadores solo queda uno por dibujo.
    select k from generate_series(2,roster-1) k order by k limit 2
  ) offsets(offset_in_chain);
  return new_match;
end $$;
revoke all on function game_private.draw_create(uuid,uuid[],integer,integer,jsonb) from public,anon,authenticated;

create or replace function public.draw_send(p_match uuid,p_version integer,p_kind text,p_value jsonb,p_revision bigint default 1)
returns boolean language plpgsql security definer set search_path='' as $$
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
   if not found or player=any(chosen.authors) or game_private.draw_excluded(m.id,m.active_chain,player)
     or game_private.draw_guessed(m.id,m.active_chain,player) then
     raise exception 'DRAW_VOTE_FORBIDDEN';
   end if;
   insert into game_private.draw_votes values(m.id,m.active_chain,player,chosen.id) on conflict do nothing;
   if not found then raise exception 'DRAW_ALREADY_VOTED'; end if;
 else raise exception 'INVALID_DRAW_REQUEST';
 end if;
 return true;
end $$;

create or replace function public.draw_tick(p_match uuid,p_version integer) returns boolean
language plpgsql security definer set search_path='' as $$
declare m game_private.draw_matches%rowtype; next_phase text; duration float8;
begin
 perform 1 from public.rooms r join game_private.draw_matches d on d.room_id=r.id
 where d.id=p_match and r.host_user_id=auth.uid() and r.status='playing' and r.active_mode='dibujalo'
 and r.host_seen_at>now()-interval '12 hours' for update of r;
 if not found then raise exception 'DRAW_ACCESS_DENIED'; end if;
 select * into m from game_private.draw_matches where id=p_match for update;
 if m.version<>p_version or m.phase='finished' then return false; end if;
 if m.phase in ('phrase','drawing','description') then return game_private.draw_advance_chain(m.id,m.version); end if;
 if m.deadline>clock_timestamp() and not (
   (m.phase='titles' and not exists(select from game_private.draw_titles where match_id=m.id and body is null))
   or (m.phase='vote' and not exists (
     select from game_private.draw_players dp join public.players p on p.id=dp.player_id and p.status='active'
     where dp.match_id=m.id and not game_private.draw_excluded(m.id,m.active_chain,dp.player_id)
     and not game_private.draw_guessed(m.id,m.active_chain,dp.player_id)
     and exists(select from game_private.draw_options o where o.match_id=m.id and o.chain=m.active_chain and not dp.player_id=any(o.authors))
     and not exists(select from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.player_id=dp.player_id)
   ))
 ) then return false; end if;
 case m.phase
 when 'intro' then next_phase:='phrase';
 when 'titles' then
   select array_agg(n order by random()) into m.presentation from generate_series(1,m.chain_count) n;
   m.active_chain:=m.presentation[1];
   perform game_private.draw_prepare(m.id,m.active_chain);
   next_phase:='preview';
 when 'preview' then next_phase:='vote';
 when 'vote' then
   perform game_private.draw_score(m.id,m.active_chain);
   update game_private.draw_players dp set points=coalesce((
     select sum(a.points) from game_private.draw_awards a where a.match_id=dp.match_id and a.player_id=dp.player_id),0)
     where dp.match_id=m.id;
   next_phase:='reveal';
 when 'reveal' then next_phase:='chain'; m.step:=0;
 when 'chain' then
   if m.step<m.chain_length-1 then next_phase:='chain'; m.step:=m.step+1;
   elsif m.active_chain=m.presentation[m.chain_count] then next_phase:='scores';
   else
     m.active_chain:=m.presentation[array_position(m.presentation,m.active_chain)+1];
     perform game_private.draw_prepare(m.id,m.active_chain);
     next_phase:='preview';
   end if;
 when 'scores' then
   next_phase:='finished';
   update public.rooms set status='finished',updated_at=clock_timestamp() where id=m.room_id;
 end case;
 duration:=case next_phase when 'finished' then null when 'chain' then 2.5 when 'reveal' then 4
   else (m.timings->>next_phase)::float8 end;
 update game_private.draw_matches set phase=next_phase,step=m.step,active_chain=m.active_chain,presentation=m.presentation,
 version=version+1,deadline=clock_timestamp()+make_interval(secs=>duration),
 finished_at=case when next_phase='finished' then clock_timestamp() end where id=m.id;
 return true;
end $$;

create or replace function public.draw_state(p_room_id uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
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
   'players',(select jsonb_agg(to_jsonb(d) - 'match_id' - 'seat' || jsonb_build_object('confirmed',
    case when m.phase='titles' then not exists(select from game_private.draw_titles t where t.match_id=m.id and t.player_id=d.player_id and t.body is null)
      when m.phase='vote' then exists(select from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.player_id=d.player_id)
        or game_private.draw_guessed(m.id,m.active_chain,d.player_id)
      else exists(select from game_private.draw_turns t where t.match_id=m.id and t.player_id=d.player_id and t.step=m.step and t.confirmed_at is not null) end)
      order by d.seat) from game_private.draw_players d where d.match_id=m.id));
 if m.phase in ('phrase','drawing','description') and not host then
   result:=result||jsonb_build_object('assignment',game_private.draw_assignment(m.id,player));
 elsif m.phase='titles' and not host then
   result:=result||jsonb_build_object('titles',(select jsonb_agg(jsonb_build_object('chain',t.chain,'text',t.body,'drawing',d.body) order by t.chain)
     from game_private.draw_titles t join game_private.draw_turns d using(match_id,chain)
     where t.match_id=m.id and t.player_id=player and d.step=m.chain_length-1));
 elsif m.phase in ('preview','vote','reveal','chain') then
   shown:=m.phase in ('reveal','chain');
   result:=result||jsonb_build_object('drawing',(select body from game_private.draw_turns where match_id=m.id and chain=m.active_chain and step=m.chain_length-1),
     'excluded',game_private.draw_excluded(m.id,m.active_chain,player),
     'guessed',game_private.draw_guessed(m.id,m.active_chain,player),
     'voted',exists(select from game_private.draw_votes where match_id=m.id and chain=m.active_chain and player_id=player));
   if m.phase in ('vote','reveal') then
     select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'number',o.number,'text',o.body) ||
       case when shown then jsonb_build_object('original',o.original,'authors',o.authors,'voters',
         coalesce((select jsonb_agg(v.player_id) from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.option_id=o.id),'[]'::jsonb))
       else '{}'::jsonb end ||
       case when host then '{}'::jsonb else jsonb_build_object('mine',player=any(o.authors)) end order by o.number),'[]'::jsonb) into choices
     from game_private.draw_options o where o.match_id=m.id and o.chain=m.active_chain;
     result:=result||jsonb_build_object('options',choices);
   end if;
   if shown and not host then
     result:=result||jsonb_build_object('awards',coalesce((select jsonb_agg(to_jsonb(a)-'match_id'-'player_id'-'chain')
       from game_private.draw_awards a where a.match_id=m.id and a.chain=m.active_chain and a.player_id=player),'[]'::jsonb));
   elsif shown and host then
     -- La TV anima los puntos ganados por cada jugador en esta cadena.
     result:=result||jsonb_build_object('awards',coalesce((select jsonb_agg(to_jsonb(a)-'match_id'-'chain')
       from game_private.draw_awards a where a.match_id=m.id and a.chain=m.active_chain),'[]'::jsonb));
   end if;
   if m.phase='chain' and host then
     result:=result||jsonb_build_object('steps',(select jsonb_agg(jsonb_build_object('step',t.step,'player_id',t.player_id,
       'body',t.body,'wildcard',t.wildcard) order by t.step)
       from game_private.draw_turns t where t.match_id=m.id and t.chain=m.active_chain and t.step<=m.step));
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
end $$;
revoke all on function public.draw_send(uuid,integer,text,jsonb,bigint), public.draw_tick(uuid,integer), public.draw_state(uuid) from public,anon,authenticated;
grant execute on function public.draw_send(uuid,integer,text,jsonb,bigint), public.draw_tick(uuid,integer), public.draw_state(uuid) to authenticated;
