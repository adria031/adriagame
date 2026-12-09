-- These helpers run behind the public match endpoint. Configuration is trusted server input.
create function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
returns uuid language plpgsql set search_path='' as $$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster not between 4 and 8 or p_length not in (4,6) or p_length > roster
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
      select body from game_private.draw_prompts where kind='phrase' order by random() limit p_chains
    ) chosen
  )
  update game_private.draw_turns t set cue=cues.body from cues
  where t.match_id=new_match and t.step=0 and t.chain=cues.chain;

  insert into game_private.draw_titles(match_id,chain,player_id)
  select new_match,chain,p_players[1+(chain-1+offset_in_chain)%roster]
  from generate_series(1,p_chains) chain cross join (values (1),(2)) offsets(offset_in_chain);
  return new_match;
end $$;

create function game_private.draw_valid_strokes(drawing jsonb)
returns boolean language plpgsql immutable set search_path='' as $$
declare stroke jsonb; point jsonb; total integer := 0;
begin
  if jsonb_typeof(drawing) is distinct from 'array' or octet_length(drawing::text)>250000 then return false; end if;
  if jsonb_array_length(drawing)>150 then return false; end if;
  for stroke in select value from jsonb_array_elements(drawing) loop
    if jsonb_typeof(stroke) is distinct from 'object'
      or coalesce(stroke->>'ink','') not in ('negro','blanco','rojo','rosa','naranja','amarillo','menta','verde','cian','azul','morado','marron')
      or coalesce(stroke->>'width','') not in ('fino','medio','grueso')
      or jsonb_typeof(stroke->'erase') is distinct from 'boolean'
      or jsonb_typeof(stroke->'points') is distinct from 'array' then return false; end if;
    if jsonb_array_length(stroke->'points') not between 1 and 240 then return false; end if;
    total := total+jsonb_array_length(stroke->'points');
    if total>6000 then return false; end if;
    for point in select value from jsonb_array_elements(stroke->'points') loop
      if jsonb_typeof(point) is distinct from 'array' then return false; end if;
      if jsonb_array_length(point)<>2 or jsonb_typeof(point->0) is distinct from 'number'
        or jsonb_typeof(point->1) is distinct from 'number' then return false; end if;
      if (point->>0)::numeric not between 0 and 1000 or (point->>1)::numeric not between 0 and 1000
        then return false; end if;
    end loop;
  end loop;
  return true;
end $$;

create function game_private.draw_write_turn(p_match uuid, p_player uuid, p_version integer, p_body jsonb,
  p_revision bigint, p_confirm boolean)
returns boolean language plpgsql set search_path='' as $$
declare game game_private.draw_matches%rowtype;
begin
  select * into game from game_private.draw_matches where id=p_match for update;
  if not found or game.version<>p_version or game.phase not in ('phrase','drawing','description')
    or game.deadline<=clock_timestamp() then raise exception 'DRAW_OUTSIDE_WINDOW'; end if;
  if game.phase='drawing' then
    if not game_private.draw_valid_strokes(p_body) then raise exception 'INVALID_DRAWING'; end if;
  elsif jsonb_typeof(p_body) is distinct from 'string' or char_length(btrim(p_body#>>'{}')) not between 1 and 60
    or p_confirm is not true then
    raise exception 'INVALID_DRAW_TEXT';
  end if;

  update game_private.draw_turns set
    draft=case when p_confirm then null else p_body end,
    draft_revision=p_revision,
    body=case when p_confirm then p_body else null end,
    confirmed_at=case when p_confirm then clock_timestamp() else null end
  where match_id=p_match and step=game.step and player_id=p_player and confirmed_at is null
    and draft_revision<p_revision;
  return found;
end $$;

revoke all on function game_private.draw_create(uuid,uuid[],integer,integer,jsonb),
  game_private.draw_valid_strokes(jsonb),game_private.draw_write_turn(uuid,uuid,integer,jsonb,bigint,boolean)
  from public,anon,authenticated;
