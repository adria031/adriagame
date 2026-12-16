-- Adivínalo, ronda «Dedo rápido»: todo el que acierta puntúa. Antes solo puntuaban los tres primeros
-- (1000, 600, 300) y el cuarto en acertar se quedaba con 0. Ahora el resto de aciertos suma 150.
CREATE OR REPLACE FUNCTION game_private.quiz_base_points(p_round integer, p_correct boolean, p_elapsed_ms integer, p_duration_ms integer, p_correct_rank integer)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE STRICT
 SET search_path TO ''
AS $function$
declare remaining numeric;
begin
  if p_round not between 1 and 3 or p_duration_ms <= 0 or p_elapsed_ms < 0 or p_elapsed_ms > p_duration_ms or p_correct_rank < 1 then
    raise exception 'INVALID_QUIZ_SCORING_INPUT';
  end if;
  if not p_correct then return 0; end if;
  remaining := 1 - p_elapsed_ms::numeric / p_duration_ms;
  return case p_round
    when 1 then round(500 + 500 * remaining)::integer
    when 2 then case p_correct_rank when 1 then 1000 when 2 then 600 when 3 then 300 else 150 end
    when 3 then round(200 + 1800 * remaining)::integer
  end;
end;
$function$;
