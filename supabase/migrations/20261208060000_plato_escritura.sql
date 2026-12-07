-- El plató recupera el estado del turno y la clasificación con la misma
-- versión que ya usa para avanzar. El motor y los permisos base se conservan.
alter function public.get_match_view(text) set schema game_private;
alter function game_private.get_match_view(text) rename to get_match_view_before_writing;
revoke all on function game_private.get_match_view_before_writing(text) from public, anon, authenticated;

create function public.get_match_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_view jsonb := game_private.get_match_view_before_writing(p_code);
  v_game_id uuid;
  v_round smallint;
  v_turn bigint;
  v_activity jsonb;
  v_standings jsonb;
begin
  if v_view->>'ok' is distinct from 'true'
    or v_view#>>'{data,role}' is distinct from 'host' then
    return v_view;
  end if;

  v_game_id := (v_view#>>'{data,game,id}')::uuid;
  v_round := (v_view#>>'{data,game,round_number}')::smallint;

  if v_view#>>'{data,match,phase}' = 'answering' then
    v_turn := (v_view#>>'{data,match,step}')::bigint;
    with assigned as (
      select author.player_id, bool_and(a.player_id is not null) as submitted
      from public.duels d
      cross join lateral (values(d.player_a_id), (d.player_b_id)) author(player_id)
      left join public.answers a on a.duel_id=d.id and a.player_id=author.player_id
      where d.game_id=v_game_id and d.round_number=v_round and d.answer_turn=v_turn
        and author.player_id is not null
      group by author.player_id
    )
    select coalesce(jsonb_object_agg(gp.player_id, case
      when assigned.player_id is null then 'neutral'
      when assigned.submitted then 'complete'
      else 'pending' end), '{}'::jsonb)
    into v_activity
    from public.game_players gp
    left join assigned on assigned.player_id=gp.player_id
    where gp.game_id=v_game_id;

    select coalesce(jsonb_agg(jsonb_build_object(
      'player_id', entry.item->'player_id', 'rank', entry.item->'rank', 'points', entry.item->'points'
    ) order by entry.pos), '[]'::jsonb)
    into v_standings
    from jsonb_array_elements(game_private.match_ranking(v_game_id, v_round))
      with ordinality entry(item,pos);

    return jsonb_set(v_view, '{data,match,writing}', jsonb_build_object(
      'activity', v_activity, 'standings', v_standings
    ));
  end if;

  if v_view#>>'{data,match,phase}' = 'round_result' and v_round > 1 then
    select coalesce(jsonb_object_agg(item->>'player_id', item->'rank'), '{}'::jsonb)
    into v_standings
    from jsonb_array_elements(game_private.match_ranking(v_game_id, (v_round-1)::smallint)) item;
    return jsonb_set(v_view, '{data,match,previous_ranks}', v_standings);
  end if;

  return v_view;
end
$$;

revoke all on function public.get_match_view(text) from public, anon, authenticated;
grant execute on function public.get_match_view(text) to authenticated;
