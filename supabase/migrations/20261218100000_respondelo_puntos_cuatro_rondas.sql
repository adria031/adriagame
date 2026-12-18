-- Respóndelo tiene 4 rondas desde el 12/12, pero cinco funciones seguían sumando solo hasta la 3.ª:
-- la puntuación de Respóndelo dentro de la Fiesta, el podio y sus desempates, el archivo de la partida y el campeonato
-- dejaban fuera la final (que vale doble). Ahora suman las 4 rondas.

CREATE OR REPLACE FUNCTION public.podium_tie_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_phase text;
  v_me uuid;
  v_state game_private.podium_tiebreaks%rowtype;
  v_round game_private.podium_tiebreak_rounds%rowtype;
  v_options jsonb := '[]'::jsonb;
  v_contenders jsonb := '[]'::jsonb;
  v_ranking jsonb;
  v_winner_name text;
  v_answered boolean := false;
  v_voted boolean := false;
  v_received integer := 0;
  v_expected integer := 0;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id where g.id=p_game_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  if v_room.host_user_id<>v_uid then
    select gp.player_id into v_me
    from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
    if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then
    return game_private.done(jsonb_build_object('required',false,'available',false));
  end if;
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id;
  if not found then
    return game_private.done(jsonb_build_object(
      'required',jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))>0,
      'available',false));
  end if;

  select * into v_round from game_private.podium_tiebreak_rounds
    where game_id=p_game_id and turn=v_state.turn;
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',gp.player_id,'display_name',gp.display_name
  ) order by gp.seat_number),'[]'::jsonb)
    into v_contenders from public.game_players gp
    where gp.game_id=p_game_id and gp.player_id=any(v_state.contenders);

  if v_state.phase in ('voting','reveal') then
    select coalesce(jsonb_agg(jsonb_build_object(
      'token',a.option_token,'text',a.answer_text,
      'author_name',case when v_state.phase='reveal' then gp.display_name end,
      'votes',case when v_state.phase='reveal' then (
        select count(*) from game_private.podium_tiebreak_votes v
        where v.game_id=a.game_id and v.turn=a.turn and v.chosen_player_id=a.player_id
      ) end
    ) order by a.option_token),'[]'::jsonb)
      into v_options
    from game_private.podium_tiebreak_answers a
    join public.game_players gp on gp.game_id=a.game_id and gp.player_id=a.player_id
    where a.game_id=p_game_id and a.turn=v_state.turn;
  end if;

  if v_me is not null then
    select exists(select 1 from game_private.podium_tiebreak_answers a
      where a.game_id=p_game_id and a.turn=v_state.turn and a.player_id=v_me)
      into v_answered;
    select exists(select 1 from game_private.podium_tiebreak_votes v
      where v.game_id=p_game_id and v.turn=v_state.turn and v.voter_id=v_me)
      into v_voted;
  end if;
  select gp.display_name into v_winner_name from public.game_players gp
    where gp.game_id=p_game_id and gp.player_id=v_round.result_player_id;
  if v_state.phase='answering' then
    select count(*) into v_received from game_private.podium_tiebreak_answers
      where game_id=p_game_id and turn=v_state.turn;
    v_expected := cardinality(v_state.contenders);
  elsif v_state.phase='voting' then
    select count(*) into v_received from game_private.podium_tiebreak_votes
      where game_id=p_game_id and turn=v_state.turn;
    select count(*) into v_expected from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and p.status='active'
        and not gp.player_id=any(v_state.contenders);
  end if;

  if v_state.phase='resolved' then
    select coalesce(jsonb_agg(jsonb_set(
      e.item,'{rank}',coalesce(v_state.positions->(e.item->>'player_id'),e.item->'rank'),true
    ) order by coalesce(
      (v_state.positions->>(e.item->>'player_id'))::integer,(e.item->>'rank')::integer
    ),e.ordinal),'[]'::jsonb)
      into v_ranking
    from jsonb_array_elements(game_private.match_ranking(p_game_id,4::smallint))
      with ordinality as e(item,ordinal);
  end if;
  return game_private.done(jsonb_build_object(
    'required',true,'available',true,'phase',v_state.phase,
    'turn',v_state.turn,'attempt',v_state.attempt,
    'rank',v_state.rank_to_award,'deadline',v_state.deadline,
    'question',case when v_state.phase='resolved' then null else v_round.prompt end,
    'contenders',v_contenders,'options',v_options,
    'is_contender',coalesce(v_me=any(v_state.contenders),false),
    'can_answer',v_state.phase='answering' and coalesce(v_me=any(v_state.contenders),false) and not v_answered,
    'has_answered',v_answered,
    'can_vote',v_state.phase='voting' and v_me is not null and
      not coalesce(v_me=any(v_state.contenders),false) and not v_voted,
    'has_voted',v_voted,'received',v_received,'expected',v_expected,
    'winner_name',case when v_state.phase='reveal' then v_winner_name end,
    'resolution',case when v_state.phase='reveal' then v_round.resolution end,
    'ranking',v_ranking
  ));
exception when others then
  raise log 'Adria podium tie view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar el desempate');
end
$function$;

CREATE OR REPLACE FUNCTION game_private.match_podium_tie_groups(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with standings as (
    select (x.item->>'rank')::integer as rank,
      x.item->'player_id' as player_id, x.ordinal
    from jsonb_array_elements(game_private.match_ranking(p_game_id, 4::smallint))
      with ordinality as x(item, ordinal)
    where (x.item->>'rank')::integer <= 3
  ), tied as (
    select rank, jsonb_agg(player_id order by ordinal) as player_ids
    from standings
    group by rank
    having count(*) > 1
  )
  select coalesce(jsonb_agg(
    jsonb_build_object('rank',rank,'player_ids',player_ids) order by rank
  ), '[]'::jsonb) from tied
$function$;

CREATE OR REPLACE FUNCTION game_private.archive_finished_match(p_game_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_game public.games%rowtype;
  v_phase text;
  v_ranking jsonb;
  v_inserted integer;
begin
  select * into v_game from public.games where id=p_game_id for update;
  if not found or v_game.fiesta_stage is not null then return false; end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then return false; end if;
  insert into game_private.completed_matches(game_id,room_id)
    values(p_game_id,v_game.room_id) on conflict(game_id) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then return false; end if;
  v_ranking := game_private.match_ranking(p_game_id,4::smallint);
  insert into game_private.completed_match_scores(game_id,player_id,points,original_rank)
    select p_game_id, (item->>'player_id')::uuid,
      (item->>'points')::bigint, (item->>'rank')::integer
    from jsonb_array_elements(v_ranking) item;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION public.championship_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    from jsonb_array_elements(game_private.match_ranking(p_game_id,least(v_game.round_number,4)::smallint)) x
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
$function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_stage_scores(p_stage uuid)
 RETURNS TABLE(player_id uuid, points bigint)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare st game_private.fiesta_stages%rowtype;
begin
  select * into st from game_private.fiesta_stages where id = p_stage;
  if st.mode = 'respondelo' then
    return query select (e->>'player_id')::uuid, (e->>'points')::bigint
      from jsonb_array_elements(game_private.match_ranking(st.child_id, 4::smallint)) e;
  elsif st.mode = 'adivinalo' then
    return query select qp.player_id, qp.points::bigint from game_private.quiz_participants qp where qp.match_id = st.child_id;
  else
    return query select dp.player_id, dp.points::bigint from game_private.draw_players dp where dp.match_id = st.child_id;
  end if;
end $function$;
