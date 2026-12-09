-- Elimina únicamente los datos creados por validacion-remota.sql: salas cuyos jugadores son
-- todos «QA-DIBUJALO-*», sus partidas (en cascada) y las identidades anónimas de prueba.
with qa_rooms as (
  select p.room_id from public.players p group by p.room_id
  having bool_and(p.display_name like 'QA-DIBUJALO-%') and count(*) > 0
), qa_users as (
  select p.user_id as id from public.players p join qa_rooms using(room_id)
  union select r.host_user_id from public.rooms r join qa_rooms q on q.room_id = r.id
), deleted_rooms as (
  delete from public.rooms r using qa_rooms q where r.id = q.room_id returning r.id
), deleted_users as (
  delete from auth.users u using qa_users q where u.id = q.id returning u.id
)
select (select count(*) from deleted_rooms) as salas_borradas, (select count(*) from deleted_users) as identidades_borradas;
