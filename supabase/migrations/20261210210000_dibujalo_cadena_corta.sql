-- Dibújalo: la cadena siempre tiene 4 pasos (frase → dibujo → descripción → dibujo), juegue quien juegue.
-- Con cadenas de 6 el último dibujo ya no se parece a la frase y adivinarla era casi lotería; además la ronda era más larga.
create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, 4, cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;
