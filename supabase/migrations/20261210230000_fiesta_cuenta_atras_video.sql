-- La cuenta atrás de La Gran Fiesta pasa a ser un vídeo de 7 s: «Adria Game presenta…», 3, 2, 1 con un juego cada número
-- y el golpe del logo con «¡A jugar!». Sustituye a la cuenta atrás de 6 s.
create or replace function game_private.fiesta_duration(p_match uuid, p_phase text)
returns interval language sql stable set search_path to '' as $$
  select make_interval(secs => case p_phase
    when 'countdown' then 7
    when 'welcome' then 13
    when 'parade' then 4 + 8 * (select count(*) from game_private.fiesta_players where match_id = p_match)
    when 'rules' then 26
    when 'ball' then 11
    when 'drop' then 9
    when 'surprise' then 6
    when 'announce' then 11
    when 'howto' then 22
    when 'standings' then 25
    when 'final_intro' then 18
    when 'final_show' then 15
    when 'final_vote' then 20
    when 'final_reveal' then 15
    when 'podium' then 22
    when 'awards' then (6 + 9 * (select count(distinct award) from game_private.fiesta_awards where match_id = p_match))
    else 0 end)
$$;
