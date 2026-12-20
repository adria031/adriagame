-- Vuelta atrás de 20261220090000_arreglos_produccion (definición de producción del 20-12-2026).
-- OJO: la web nueva usa room_mode; si se quita, hay que volver también a la versión anterior de la web.
begin;
CREATE OR REPLACE FUNCTION game_private.fiesta_build_awards(p_match uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare resp uuid; quiz uuid; draw uuid; lie uuid;
begin
  if exists(select from game_private.fiesta_awards where match_id = p_match) then return; end if;
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;
  select child_id into lie from game_private.fiesta_stages where match_id = p_match and mode = 'mentiroso' and not skipped;

  create temporary table if not exists fiesta_award_values(award text, player_id uuid, value numeric) on commit drop;
  delete from fiesta_award_values;

  insert into fiesta_award_values
  select 'picasso', player_id, sum(quantity) from game_private.draw_awards
    where match_id = draw and reason = 'final_artist' group by player_id;
  insert into fiesta_award_values
  select 'engano', player_id, sum(quantity) from game_private.draw_awards
    where match_id = draw and reason = 'fooled' group by player_id;
  -- Mentiroso: quien más gente engañó con sus mentiras.
  insert into fiesta_award_values
  select 'engano', player_id, sum(quantity) from game_private.lie_awards
    where match_id = lie and reason = 'fooled' group by player_id;
  insert into fiesta_award_values
  select 'cerebrito', player_id, points from game_private.quiz_participants where match_id = quiz;
  insert into fiesta_award_values
  select 'payaso', x.player_id, count(*) from public.duels d
    join public.duel_votes dv on dv.duel_id = d.id
    left join public.duel_voting v on v.duel_id = d.id
    cross join lateral (select case when (dv.choice = 'A') <> coalesce(v.swapped, false) then d.player_a_id else d.player_b_id end as player_id) x
    where d.game_id = resp and x.player_id is not null group by x.player_id;
  insert into fiesta_award_values
  select 'remontada', f.player_id, s.rank - f.rank
    from game_private.fiesta_ranking(p_match, 1) s join game_private.fiesta_ranking(p_match, 4) f using (player_id);

  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, v.award, v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.player_id in (select player_id from game_private.fiesta_players where match_id = p_match)
    and v.value = (select max(w.value) from fiesta_award_values w where w.award = v.award)
  on conflict do nothing;

  -- El alma de la fiesta: para quien no tiene premio ni podio, el que más envíos hizo.
  delete from fiesta_award_values;
  insert into fiesta_award_values
  select 'alma', fp.player_id,
    (select count(*) from public.answers a join public.duels d on d.id = a.duel_id where d.game_id = resp and a.player_id = fp.player_id)
    + (select count(*) from game_private.quiz_responses r where r.match_id = quiz and r.player_id = fp.player_id)
    + (select count(*) from game_private.draw_turns t where t.match_id = draw and t.player_id = fp.player_id and t.confirmed_at is not null)
    + (select count(*) from game_private.draw_titles t where t.match_id = draw and t.player_id = fp.player_id and t.body is not null)
    + (select count(*) from game_private.lie_lies l where l.match_id = lie and l.player_id = fp.player_id)
    + (select count(*) from game_private.lie_votes v where v.match_id = lie and v.player_id = fp.player_id)
  from game_private.fiesta_players fp
  join game_private.fiesta_ranking(p_match, 4) rk on rk.player_id = fp.player_id
  where fp.match_id = p_match and rk.rank > 3
    and not exists(select from game_private.fiesta_awards a where a.match_id = p_match and a.player_id = fp.player_id);
  insert into game_private.fiesta_awards(match_id, award, player_id, value)
  select p_match, 'alma', v.player_id, v.value from fiesta_award_values v
  where v.value > 0 and v.value = (select max(value) from fiesta_award_values)
  on conflict do nothing;
end $function$
;

drop function public.room_mode(uuid);
commit;
