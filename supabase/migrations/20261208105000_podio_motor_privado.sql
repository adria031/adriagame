-- Motor privado de desempates. Nunca concede puntos.
-- Todas las funciones quedan fuera del esquema expuesto.
create function game_private.podium_tie_pick(p_game_id uuid, p_turn integer, p_candidates uuid[])
returns uuid language sql immutable set search_path = ''
as $$
  select x.player_id from unnest(p_candidates) as x(player_id)
  order by md5(p_game_id::text || ':' || p_turn::text || ':' || x.player_id::text), x.player_id
  limit 1
$$;

create function game_private.podium_tie_schedule(p_game_id uuid, p_now timestamptz)
returns void language plpgsql security invoker set search_path = ''
as $$
declare
  v_state game_private.podium_tiebreaks%rowtype;
  v_question_id uuid;
  v_prompt text;
  v_turn integer;
begin
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id for update;
  if not found or cardinality(v_state.contenders)<2 then
    raise exception 'Cannot schedule a completed or missing podium tie';
  end if;
  v_turn := v_state.turn+1;

  -- Prefer unused questions in the whole room, then recycle deterministically
  -- when the question pool is exhausted.
  select q.id,q.prompt into v_question_id,v_prompt
  from public.questions q
  where q.published and q.answer_type='free_text'
  order by
    case when exists (
      select 1 from public.duels d join public.games g on g.id=d.game_id
      where g.room_id=v_state.room_id and d.question_id=q.id
    ) or exists (
      select 1 from game_private.podium_tiebreak_rounds t
      where t.game_id=p_game_id and t.question_id=q.id
    ) then 1 else 0 end,
    md5(p_game_id::text || ':' || v_turn::text || ':' || q.id::text)
  limit 1;

  if v_prompt is null then
    v_prompt := '¿Cuál es la excusa más absurda para llegar tarde a tu propia boda?';
  end if;
  update game_private.podium_tiebreaks
    set turn=v_turn,attempt=attempt+1,phase='answering',
      deadline=p_now+interval '45 seconds',updated_at=p_now
    where game_id=p_game_id;
  insert into game_private.podium_tiebreak_rounds
    (game_id,turn,question_id,prompt,contenders,opened_at)
  values(p_game_id,v_turn,v_question_id,v_prompt,v_state.contenders,p_now);
end
$$;

create function game_private.podium_tie_reveal(
  p_game_id uuid,p_chosen uuid,p_method text,p_now timestamptz)
returns void language plpgsql security invoker set search_path = ''
as $$
declare v_turn integer;
begin
  select turn into v_turn from game_private.podium_tiebreaks
    where game_id=p_game_id for update;
  update game_private.podium_tiebreak_rounds
    set result_player_id=p_chosen,resolution=p_method,resolved_at=p_now
    where game_id=p_game_id and turn=v_turn and resolved_at is null;
  if not found then raise exception 'Podium tie result has already been resolved'; end if;
  update game_private.podium_tiebreaks
    set phase='reveal',deadline=p_now+interval '4 seconds',updated_at=p_now
    where game_id=p_game_id;
end
$$;

create function game_private.podium_tie_award(p_game_id uuid,p_now timestamptz)
returns void language plpgsql security invoker set search_path = ''
as $$
declare
  v_state game_private.podium_tiebreaks%rowtype;
  v_winner uuid;
  v_remaining uuid[];
  v_rank integer;
  v_positions jsonb;
  v_index integer;
  v_group jsonb;
begin
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id for update;
  if not found or v_state.phase<>'reveal' then raise exception 'Not in tie reveal phase'; end if;
  select result_player_id into v_winner from game_private.podium_tiebreak_rounds
    where game_id=p_game_id and turn=v_state.turn;
  if v_winner is null or not v_winner=any(v_state.contenders) then
    raise exception 'Invalid podium tie winner';
  end if;

  v_rank := v_state.rank_to_award;
  v_positions := jsonb_set(v_state.positions,array[v_winner::text],to_jsonb(v_rank),true);
  v_remaining := array_remove(v_state.contenders,v_winner);
  v_rank := v_rank+1;
  if cardinality(v_remaining)=1 then
    v_positions := jsonb_set(v_positions,array[v_remaining[1]::text],to_jsonb(v_rank),true);
    v_remaining := array[]::uuid[];
    v_rank := v_rank+1;
  end if;

  if cardinality(v_remaining)=0 then
    v_index := v_state.group_index+1;
    if v_index >= jsonb_array_length(v_state.tie_groups) then
      update game_private.podium_tiebreaks
        set positions=v_positions,contenders=v_remaining,
          phase='resolved',deadline=null,attempt=0,updated_at=p_now
        where game_id=p_game_id;
      return;
    end if;
    v_group := v_state.tie_groups->v_index;
    select coalesce(array_agg(value::uuid),array[]::uuid[]) into v_remaining
      from jsonb_array_elements_text(v_group->'player_ids') as entry(value);
    v_rank := (v_group->>'rank')::integer;
    update game_private.podium_tiebreaks
      set positions=v_positions,contenders=v_remaining,
        rank_to_award=v_rank,group_index=v_index,attempt=0,updated_at=p_now
      where game_id=p_game_id;
  else
    update game_private.podium_tiebreaks
      set positions=v_positions,contenders=v_remaining,
        rank_to_award=v_rank,attempt=0,updated_at=p_now
      where game_id=p_game_id;
  end if;
  perform game_private.podium_tie_schedule(p_game_id,p_now);
end
$$;

revoke all on function game_private.podium_tie_pick(uuid,integer,uuid[]),
  game_private.podium_tie_schedule(uuid,timestamptz),
  game_private.podium_tie_reveal(uuid,uuid,text,timestamptz),
  game_private.podium_tie_award(uuid,timestamptz)
  from public,anon,authenticated;
