-- Ajustes de Dibújalo tras la revisión funcional (9 dic 2026).
-- 1. ¡Clavado! no se concede a quien ya conocía la frase original (autor y primer dibujante),
--    que también reciben títulos falsos de esa cadena.
-- 2. draw_state entrega a la TV los premios de todos los jugadores durante la revelación
--    para animar los puntos (sin cambiar lo que ve cada móvil).
-- Reversión: docs/operations/dibujalo/rollback-ajustes.sql restaura las definiciones anteriores.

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
     -- Quien ya vio la frase original (autor y primer dibujante) no puede ganar ¡Clavado! copiándola.
     where not game_private.draw_excluded(p_match,p_chain,e.player_id)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$$;
revoke all on function game_private.draw_score(uuid,integer) from public,anon,authenticated;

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
revoke all on function public.draw_state(uuid) from public,anon,authenticated;
grant execute on function public.draw_state(uuid) to authenticated;
