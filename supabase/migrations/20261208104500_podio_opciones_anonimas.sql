-- Cada respuesta extra se vota mediante un token aleatorio. Ningún móvil
-- recibe el player_id del autor antes del resultado.
alter table game_private.podium_tiebreak_answers
  add column option_token uuid not null default gen_random_uuid() unique;
