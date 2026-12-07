-- Extend the game view only in the podium phase.
-- The old game-view wrapper stays private and retains all its existing logic.
alter function public.get_match_view(text) set schema game_private;
alter function game_private.get_match_view(text) rename to get_match_view_before_tie;
revoke all on function game_private.get_match_view_before_tie(text)
  from public,anon,authenticated;

create function public.get_match_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_base jsonb := game_private.get_match_view_before_tie(p_code);
  v_tie jsonb;
  v_game_id uuid;
begin
  if v_base->>'ok' is distinct from 'true'
    or v_base#>>'{data,match,phase}' is distinct from 'finished' then
    return v_base;
  end if;
  v_game_id := (v_base#>>'{data,game,id}')::uuid;
  v_tie := public.podium_tie_view(v_game_id);
  if v_tie->>'ok' is distinct from 'true' then return v_base; end if;
  v_base := jsonb_set(v_base,'{data,podium}',v_tie->'data',true);
  if v_tie#>>'{data,phase}'='resolved' and v_tie#>'{data,ranking}' is not null then
    v_base := jsonb_set(v_base,'{data,match,ranking}',v_tie#>'{data,ranking}',true);
  end if;
  return v_base;
end
$$;

revoke all on function public.get_match_view(text) from public,anon,authenticated;
grant execute on function public.get_match_view(text) to authenticated;
