-- Elimina únicamente los datos creados por validacion-remota.sql de Fiesta: salas cuyos jugadores
-- son todos «QA-FIESTA-*», sus partidas (Adivínalo primero, porque no se borra en cascada) y las
-- identidades anónimas de prueba.
create temp table qa_fiesta_rooms on commit drop as
  select p.room_id from public.players p group by p.room_id
  having bool_and(p.display_name like 'QA-FIESTA-%') and count(*) > 0;
create temp table qa_fiesta_users on commit drop as
  select p.user_id as id from public.players p join qa_fiesta_rooms using(room_id)
  union select r.host_user_id from public.rooms r join qa_fiesta_rooms q on q.room_id = r.id;
delete from game_private.quiz_matches m using qa_fiesta_rooms q where m.room_id = q.room_id;
delete from public.rooms r using qa_fiesta_rooms q where r.id = q.room_id;
delete from auth.users u using qa_fiesta_users q where u.id = q.id;
select (select count(*) from qa_fiesta_rooms) as salas_borradas, (select count(*) from qa_fiesta_users) as identidades_borradas;
