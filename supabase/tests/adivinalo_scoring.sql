-- Run after installing the scoring migration. No persistent test data.
begin;
do $$
begin
  if game_private.quiz_base_points(1, true, 0, 15000, 1) <> 1000 then raise exception 'round 1 start'; end if;
  if game_private.quiz_base_points(1, true, 7500, 15000, 1) <> 750 then raise exception 'round 1 midpoint'; end if;
  if game_private.quiz_base_points(1, true, 15000, 15000, 1) <> 500 then raise exception 'round 1 end'; end if;
  if game_private.quiz_base_points(2, true, 100, 15000, 1) <> 1000 or
     game_private.quiz_base_points(2, true, 200, 15000, 2) <> 600 or
     game_private.quiz_base_points(2, true, 300, 15000, 3) <> 300 or
     game_private.quiz_base_points(2, true, 400, 15000, 4) <> 150 then raise exception 'round 2 ranking'; end if;
  if game_private.quiz_base_points(3, true, 0, 15000, 1) <> 2000 or
     game_private.quiz_base_points(3, true, 7500, 15000, 1) <> 1100 or
     game_private.quiz_base_points(3, true, 15000, 15000, 1) <> 200 then raise exception 'round 3 decay'; end if;
  if game_private.quiz_base_points(1, false, 0, 15000, 1) <> 0 then raise exception 'wrong answer'; end if;
end $$;
rollback;
