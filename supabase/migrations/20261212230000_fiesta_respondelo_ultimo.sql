-- La Gran Fiesta: Respóndelo siempre es el último juego. La bola elige el orden de Adivínalo y Dibújalo
-- y deja Respóndelo para cerrar la noche. Las casillas tapadas siguen siendo solo las de juegos ya jugados.
CREATE OR REPLACE FUNCTION game_private.fiesta_draw_ball(m game_private.fiesta_matches)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare available text[]; spare text[]; target text; covered integer[];
begin
  select coalesce(array_agg(x), '{}') into available from unnest(array['respondelo','adivinalo','dibujalo']) x
    where not exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  -- Respóndelo cierra siempre la noche: la bola no lo saca hasta que es el único juego que queda.
  if cardinality(available) > 1 then available := array_remove(available, 'respondelo'); end if;
  select coalesce(array_agg(x), '{}') into spare from unnest(array['doble','rebote']) x where not x = any(m.surprises);
  if m.drop_no = 0 and cardinality(spare) > 0 and random() < 0.25 then
    target := spare[1 + floor(random() * cardinality(spare))::integer];
  else
    target := available[1 + floor(random() * cardinality(available))::integer];
  end if;
  select coalesce(array_agg(game_private.fiesta_slot(x) order by 1), '{}') into covered
    from unnest(array['respondelo','adivinalo','dibujalo','doble','rebote']) x
    where (x = any(array['doble','rebote']) and not x = any(spare))
      or exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  return m.ball || jsonb_build_object('target', target, 'slot', game_private.fiesta_slot(target),
    'seed', floor(random() * 2147483000)::bigint, 'covered', to_jsonb(covered), 'drop', m.drop_no + 1);
end $function$;
