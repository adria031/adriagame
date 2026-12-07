-- Archivo de historial automático al pasar de cualquier fase a finished.
-- No modifica el contrato público de match_command ni su sistema de puntuación.
-- Su ejecución forma parte de la misma transacción del cierre del motor.
create function game_private.archive_when_match_finishes()
returns trigger language plpgsql security invoker set search_path = ''
as $$
begin
  if new.phase = 'finished' and old.phase is distinct from new.phase then
    perform game_private.archive_finished_match(new.game_id);
  end if;
  return new;
end
$$;

revoke all on function game_private.archive_when_match_finishes()
  from public, anon, authenticated;

create trigger adria_archive_match_finished
  after update of phase on public.match_runs
  for each row
  when (new.phase = 'finished' and old.phase is distinct from new.phase)
  execute function game_private.archive_when_match_finishes();
