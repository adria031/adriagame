-- Bloque 4: lectura autorizada de la clasificación acumulada de un campeonato.
-- Solo se habilita cuando la partida esta asociada a una serie.
-- Los puntos del encuentro actual no se duplican al archivarse.
create function public.championship_view(p_game_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_series uuid;
  v_number integer;
  v_ranking jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select g.* into v_game from public.games g where g.id=p_game_id;
  if not found then return game_private.fail('NOT_AUTHORIZED','No tienes acceso a esta partida'); end if;
  select * into v_room from public.rooms where id=v_game.room_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  if v_room.host_user_id<>v_uid and not exists(
    select 1 from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active'
  ) then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  select series_id,game_number into v_series,v_number
    from game_private.championship_games where game_id=p_game_id;
  if v_series is null then
    return game_private.done(jsonb_build_object('available',false));
  end if;

  with roster as (
    select distinct on(gp.player_id) gp.player_id,gp.display_name,gp.avatar_id,
      gp.character_id,gp.accessory_id
    from game_private.championship_games cg
    join public.game_players gp on gp.game_id=cg.game_id
    where cg.series_id=v_series
    order by gp.player_id,cg.game_number desc
  ), recorded as (
    select s.player_id,s.points
    from game_private.championship_games cg
    join game_private.completed_match_scores s on s.game_id=cg.game_id
    where cg.series_id=v_series
  ), current_scores as (
    select (x->>'player_id')::uuid as player_id,(x->>'points')::bigint as points
    from jsonb_array_elements(game_private.match_ranking(p_game_id,least(v_game.round_number,3)::smallint)) x
    where not exists(select 1 from game_private.completed_matches
      where game_id=p_game_id)
  ), summed as (
    select player_id,sum(points)::bigint as points from (
      select * from recorded union all select * from current_scores
    ) scores group by player_id
  ), positions as (
    select r.*,coalesce(s.points,0)::bigint as points,
      rank() over(order by coalesce(s.points,0) desc) as position
    from roster r left join summed s on s.player_id=r.player_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',player_id,'display_name',display_name,'avatar_id',avatar_id,
    'character_id',character_id,'accessory_id',accessory_id,
    'points',points,'rank',position
  ) order by position,display_name,player_id),'[]'::jsonb) into v_ranking
  from positions;

  return game_private.done(jsonb_build_object(
    'available',true,'series_id',v_series,'game_number',v_number,
    'ranking',v_ranking
  ));
exception when others then
  raise log 'Adria championship view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar el campeonato');
end
$$;
revoke all on function public.championship_view(uuid) from public,anon,authenticated;
grant execute on function public.championship_view(uuid) to authenticated;
