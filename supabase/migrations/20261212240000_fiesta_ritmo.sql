-- Ritmo de La Gran Fiesta: cada pantalla dura lo que dura lo que dice el presentador, sin huecos en silencio.
-- (Antes, por ejemplo, el anuncio del juego duraba 11 s para una frase de 4 s.)
create or replace function game_private.fiesta_duration(p_match uuid, p_phase text)
returns interval language sql stable set search_path to '' as $$
  select make_interval(secs => case p_phase
    when 'countdown' then 7
    when 'welcome' then 12
    when 'parade' then 4 + 7.5 * (select count(*) from game_private.fiesta_players where match_id = p_match)
    when 'rules' then 25
    when 'ball' then 11
    when 'drop' then 8
    when 'surprise' then 6
    -- El recordatorio de «vale doble» necesita unos segundos más.
    when 'announce' then case when exists(select from game_private.fiesta_matches m join game_private.fiesta_stages s
      on s.match_id = m.id and s.stage_no = m.stage_no where m.id = p_match and s.doubled) then 10.5 else 6.5 end
    when 'howto' then 18.5
    when 'standings' then 20
    -- Si no hay patinazos, el presentador lo comenta: unos segundos más.
    when 'final_intro' then case when exists(select from game_private.fiesta_final_candidates
      where match_id = p_match and category = 'patinazo') then 13 else 16.7 end
    when 'final_show' then 12
    when 'final_vote' then 20
    when 'final_reveal' then 10
    when 'podium' then 22
    when 'awards' then (6 + 7.5 * (select count(distinct award) from game_private.fiesta_awards where match_id = p_match))
    else 0 end)
$$;
