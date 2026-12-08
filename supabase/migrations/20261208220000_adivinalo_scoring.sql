create schema if not exists game_private;
create or replace function game_private.quiz_base_points(
  p_round integer, p_correct boolean, p_elapsed_ms integer,
  p_duration_ms integer, p_correct_rank integer
) returns integer
language plpgsql immutable strict security invoker
set search_path = ''
as $$
declare remaining numeric;
begin
  if p_round not between 1 and 3 or p_duration_ms <= 0 or p_elapsed_ms < 0 or p_elapsed_ms > p_duration_ms or p_correct_rank < 1 then
    raise exception 'INVALID_QUIZ_SCORING_INPUT';
  end if;
  if not p_correct then return 0; end if;
  remaining := 1 - p_elapsed_ms::numeric / p_duration_ms;
  return case p_round
    when 1 then round(500 + 500 * remaining)::integer
    when 2 then case p_correct_rank when 1 then 1000 when 2 then 600 when 3 then 300 else 0 end
    when 3 then round(200 + 1800 * remaining)::integer
  end;
end;
$$;
revoke all on function game_private.quiz_base_points(integer,boolean,integer,integer,integer) from public, anon, authenticated;

create or replace function game_private.quiz_streak(p_previous integer, p_correct boolean)
returns integer language sql immutable strict security invoker set search_path = ''
as $$ select case when p_correct then greatest(0,p_previous)+1 else 0 end $$;
revoke all on function game_private.quiz_streak(integer,boolean) from public, anon, authenticated;

create or replace function game_private.quiz_bonus(p_streak integer,p_correct boolean,p_exact boolean)
returns integer language sql immutable strict security invoker set search_path = ''
as $$ select case when p_correct then (case when p_streak >= 3 then 100 else 0 end) + (case when p_exact then 200 else 0 end) else 0 end $$;
revoke all on function game_private.quiz_bonus(integer,boolean,boolean) from public, anon, authenticated;
