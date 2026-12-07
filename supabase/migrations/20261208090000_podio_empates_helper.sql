-- Read-only building block for server-side podium tie resolution.
-- Does NOT modify match phases, points, or past results.
-- The original ranking uses SQL rank() (1,1,3), so ties crossing
-- the third-place boundary must be detected at rank <= 3.
create function game_private.match_podium_tie_groups(p_game_id uuid)
returns jsonb language sql stable security invoker set search_path = ''
as $$
  with standings as (
    select (x.item->>'rank')::integer as rank,
      x.item->'player_id' as player_id, x.ordinal
    from jsonb_array_elements(game_private.match_ranking(p_game_id, 3::smallint))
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
$$;

-- This helper is strictly internal; host/player-facing views must authenticate
-- and authorize before exposing its sanitized result.
revoke all on function game_private.match_podium_tie_groups(uuid)
  from public, anon, authenticated;
