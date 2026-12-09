-- Assignment projection for a trusted caller that has resolved the player from Auth.
create function game_private.draw_assignment(p_match uuid, p_player uuid)
returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object(
    'chain',t.chain,
    'input',case when t.step=0 then to_jsonb(t.cue) else prev.body end,
    'confirmed',t.confirmed_at is not null,
    'draft',case when t.draft is not null then
      jsonb_build_object('revision',t.draft_revision,'strokes',t.draft) else null end
  )
  from game_private.draw_matches m
  join game_private.draw_turns t on t.match_id=m.id and t.step=m.step and t.player_id=p_player
  left join game_private.draw_turns prev on prev.match_id=m.id and prev.chain=t.chain and prev.step=t.step-1
  where m.id=p_match and m.phase in ('phrase','drawing','description')
$$;

-- Advance only the simultaneous writing/drawing portion of the match.
create function game_private.draw_advance_chain(p_match uuid,p_version integer)
returns boolean language plpgsql set search_path='' as $$
declare game game_private.draw_matches%rowtype; next_phase text; next_step integer;
begin
  select * into game from game_private.draw_matches where id=p_match for update;
  if not found or game.version<>p_version or game.phase not in ('phrase','drawing','description') then return false; end if;
  if game.deadline>clock_timestamp() and exists (
    select from game_private.draw_turns where match_id=p_match and step=game.step and confirmed_at is null
  ) then return false; end if;

  update game_private.draw_turns set
    body=case game.phase
      when 'drawing' then coalesce(draft,'[]'::jsonb)
      else (select to_jsonb(body) from game_private.draw_prompts where kind='wildcard'
        order by md5(id::text || draw_turns.chain::text || p_match::text || game.step::text) limit 1) end,
    wildcard=game.phase<>'drawing',
    draft=null,confirmed_at=clock_timestamp()
  where match_id=p_match and step=game.step and confirmed_at is null;

  next_step:=game.step+1;
  next_phase:=case when next_step=game.chain_length then 'titles'
    when next_step%2=1 then 'drawing' else 'description' end;
  update game_private.draw_matches set step=next_step,phase=next_phase,version=version+1,
    deadline=clock_timestamp()+make_interval(secs=>(game.timings->>next_phase)::float8)
    where id=p_match;
  return true;
end $$;

revoke all on function game_private.draw_assignment(uuid,uuid),game_private.draw_advance_chain(uuid,integer)
  from public,anon,authenticated;
