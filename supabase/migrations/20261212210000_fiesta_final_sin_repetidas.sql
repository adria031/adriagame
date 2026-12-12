-- Votación final de la Fiesta:
-- · Sin candidatos repetidos: si dos personas dieron la misma respuesta (p. ej. «Noruega» a la misma pregunta), sale una vez.
-- · Menos peso: 3-2-1 estrellas por categoría (antes 6-4-2, que pesaba tanto como un juego entero).
CREATE OR REPLACE FUNCTION game_private.fiesta_build_final(p_match uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare resp uuid; quiz uuid; draw uuid; cats text[] := '{}';
begin
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;

  if not exists(select from game_private.fiesta_final_candidates where match_id = p_match) then
    -- La respuesta de la noche: las más votadas, una por autor si es posible.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'respuesta', row_number() over (order by k.extra, k.votes desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'text', k.answer_text, 'lines', to_jsonb(k.lines), 'votes', k.votes)
    from (
      select x.*, (row_number() over (partition by x.player_id order by x.votes desc, x.r) > 1) as extra,
        -- Una misma respuesta escrita igual por dos personas solo sale una vez.
        row_number() over (partition by lower(btrim(x.answer_text)) order by x.votes desc, x.r) as same
      from (
        select a.player_id, d.prompt_snapshot as prompt, a.answer_text, a.lines, random() as r,
          (select count(*) from public.duel_votes dv where dv.duel_id = d.id
            and dv.choice = case when (a.player_id = d.player_a_id) <> coalesce(v.swapped, false) then 'A' else 'B' end) as votes
        from public.duels d
        join public.duel_voting v on v.duel_id = d.id
        join public.answers a on a.duel_id = d.id and a.player_id in (d.player_a_id, d.player_b_id)
        where d.game_id = resp
      ) x where x.votes > 0
    ) k where k.same = 1 order by k.extra, k.votes desc, k.r limit 3;

    -- El dibujo de la noche: dibujos finales de cadenas con votos, al azar.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'dibujo', row_number() over (order by c.r), c.player_id,
      jsonb_build_object('drawing', c.body, 'phrase', c.phrase)
    from (
      select t.player_id, t.body, o.body as phrase, random() as r
      from game_private.draw_turns t
      join game_private.draw_matches dm on dm.id = t.match_id
      join game_private.draw_options o on o.match_id = t.match_id and o.chain = t.chain and o.original
      where t.match_id = draw and t.step = dm.chain_length - 1 and t.body is not null
        and exists(select from game_private.draw_votes dv where dv.match_id = t.match_id and dv.chain = t.chain)
      order by r limit 3
    ) c;

    -- El patinazo de la noche: las respuestas más alejadas en «¿Cuánto crees?» y las fallidas de las
    -- preguntas que más gente falló. Humor amable: solo se muestra la respuesta.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'patinazo', row_number() over (order by k.extra, k.score desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'wrong', k.wrong, 'correct', k.correct)
    from (
      -- Sin repetidas: la misma respuesta fallida a la misma pregunta sale una vez (autor al azar entre quienes la dieron),
      -- y se prefieren patinazos de preguntas y autores distintos.
      select w.*, (row_number() over (partition by w.player_id order by w.score desc, w.r) > 1
          or row_number() over (partition by w.prompt order by w.score desc, w.r) > 1) as extra,
        row_number() over (partition by w.prompt, lower(btrim(w.wrong)) order by w.r) as same
      from (
        select r.player_id, q.prompt, random() as r,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, r.response) as wrong,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, a.solution) as correct,
          case when q.type = 'number' then
            1000 + abs((trim(both '"' from r.response::text))::numeric - (trim(both '"' from a.solution::text))::numeric)
              / greatest(abs((trim(both '"' from a.solution::text))::numeric), 1)
          else (select count(*) filter (where not coalesce(x.correct, false))::numeric / count(*)
                from game_private.quiz_responses x where x.match_id = r.match_id and x.position = r.position) end as score
        from game_private.quiz_responses r
        join game_private.quiz_schedule s on s.match_id = r.match_id and s.position = r.position
        join public.quiz_questions q on q.id = s.question_id
        join game_private.quiz_answers a on a.question_id = q.id
        where r.match_id = quiz and r.correct is false and q.type in ('number','choice4','truefalse')
          and r.response is not null and r.response <> 'null'::jsonb
      ) w where w.wrong is not null and w.wrong <> w.correct
    ) k where k.same = 1 order by k.extra, k.score desc, k.r limit 3;
  end if;

  select coalesce(array_agg(c order by array_position(array['respuesta','dibujo','patinazo'], c)), '{}') into cats
  from (select category as c from game_private.fiesta_final_candidates where match_id = p_match
        group by category having count(*) >= 2) x;
  return cats;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_award_category(p_match uuid, p_category text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  insert into game_private.fiesta_stars(match_id, stage_no, category, player_id, position, stars)
  select p_match, 4, p_category, author_id, min(pos), max((array[3,2,1])[pos])
  from (
    select c.author_id, (rank() over (order by count(v.voter_id) desc))::integer as pos, count(v.voter_id) as votes
    from game_private.fiesta_final_candidates c
    left join game_private.fiesta_final_votes v on v.candidate_id = c.id
    where c.match_id = p_match and c.category = p_category
    group by c.id, c.author_id
  ) ranked where votes > 0 and pos <= 3
  group by author_id
  on conflict do nothing;
end $function$;
