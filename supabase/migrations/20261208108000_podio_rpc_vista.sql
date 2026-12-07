-- Vista segura de desempate: sin identidad del autor antes del resultado
-- y sin votos individuales de otros participantes.
create function public.podium_tie_view(p_game_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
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
    from jsonb_array_elements(game_private.match_ranking(p_game_id,3::smallint))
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
$$;

revoke all on function public.podium_tie_view(uuid) from public,anon,authenticated;
grant execute on function public.podium_tie_view(uuid) to authenticated;
