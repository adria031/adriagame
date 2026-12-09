-- Restaura draw_score y draw_state tal como estaban antes de 20261209211300_dibujalo_ajustes.
begin;
create or replace function game_private.draw_score(p_match uuid,p_chain integer) returns void
language sql set search_path='' as $$
 with choices as (
   select v.player_id,o.original,o.authors
   from game_private.draw_votes v join game_private.draw_options o on o.id=v.option_id
   where v.match_id=p_match and v.chain=p_chain
 ), exact_matches as (
   select t.player_id,t.body#>>'{}' body from game_private.draw_turns t
   where t.match_id=p_match and t.chain=p_chain and t.step>0 and t.step%2=0 and not t.wildcard
   union all select t.player_id,t.body from game_private.draw_titles t
   where t.match_id=p_match and t.chain=p_chain and t.body is not null
 ), events as (
   select player_id,'correct' reason,1000 points from choices where original
   union all select unnest(authors),'fooled',500 from choices where not original
   union all select t.player_id,case when t.step=0 then 'original' else 'final_artist' end,300
     from choices cross join game_private.draw_turns t
     join game_private.draw_matches m on m.id=t.match_id
     where choices.original and t.match_id=p_match and t.chain=p_chain and t.step in (0,m.chain_length-1)
   union all select e.player_id,'exact',500 from exact_matches e join game_private.draw_options o
     on o.match_id=p_match and o.chain=p_chain and o.original
     and game_private.draw_normalize(o.body)=game_private.draw_normalize(e.body)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$$;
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
     'voted',exists(select from game_private.draw_votes where match_id=m.id and chain=m.active_chain and player_id=player));
   if m.phase in ('vote','reveal') then
     select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'number',o.number,'text',o.body) ||
       case when shown then jsonb_build_object('original',o.original,'authors',o.authors,'voters',
         coalesce((select jsonb_agg(v.player_id) from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.option_id=o.id),'[]'::jsonb))
       else '{}'::jsonb end order by o.number),'[]'::jsonb) into choices
     from game_private.draw_options o where o.match_id=m.id and o.chain=m.active_chain and
       (shown or host or (not game_private.draw_excluded(m.id,m.active_chain,player) and not player=any(o.authors)));
     result:=result||jsonb_build_object('options',choices);
   end if;
   if shown and not host then
     result:=result||jsonb_build_object('awards',coalesce((select jsonb_agg(to_jsonb(a)-'match_id'-'player_id'-'chain')
       from game_private.draw_awards a where a.match_id=m.id and a.chain=m.active_chain and a.player_id=player),'[]'::jsonb));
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
revoke all on function game_private.draw_score(uuid,integer) from public,anon,authenticated;
revoke all on function public.draw_state(uuid) from public,anon,authenticated;
grant execute on function public.draw_state(uuid) to authenticated;
-- Banco de frases: reactivar el banco inicial y restaurar draw_create original.
create or replace function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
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
update game_private.draw_prompts set active = true;
commit;
