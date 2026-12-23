-- Avisos instantáneos tele → móviles (23 dic 2026).
-- 1) La tele (anfitrión de la sala) puede enviar avisos «ping» por el canal privado de su sala: cambio de fase y
--    cuenta atrás. Solo son avisos para que los móviles vuelvan a leer el estado: no llevan datos de la partida.
-- 2) Los jugadores activos de la sala pueden escuchar el canal en todos los juegos (antes solo en la sala de
--    espera, Respóndelo y Adivínalo), para que una reconexión a mitad de Mentiroso, Dibújalo o la Fiesta siga oyendo.
create or replace function game_private.can_send(p_topic text)
 returns boolean
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v_room_id uuid; v_uid uuid := auth.uid();
begin
  if v_uid is null or p_topic is null
     or p_topic !~ '^room:[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then
    return false;
  end if;
  v_room_id := substr(p_topic, 6)::uuid;
  return exists (select 1 from public.rooms r where r.id = v_room_id and r.host_user_id = v_uid
    and r.status in ('lobby', 'playing', 'finished'));
end
$function$;
revoke all on function game_private.can_send(text) from public, anon;
grant execute on function game_private.can_send(text) to authenticated;

drop policy if exists adria_host_room_ping on realtime.messages;
create policy adria_host_room_ping on realtime.messages for insert to authenticated
  with check (realtime.messages.extension = 'broadcast' and game_private.can_send(realtime.topic()));

CREATE OR REPLACE FUNCTION game_private.can_receive(p_topic text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_room_id uuid;
  v_uid uuid := auth.uid();
  v_now timestamptz := clock_timestamp();
begin
  if v_uid is null or p_topic is null
     or p_topic !~ '^room:[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then
    return false;
  end if;
  v_room_id := substr(p_topic, 6)::uuid;

  return exists (
    select 1 from public.rooms r
      where r.id = v_room_id and r.status in ('lobby', 'playing', 'finished')
        and r.host_seen_at >= v_now - interval '12 hours'
        and (r.host_user_id = v_uid or exists (
          select 1 from public.players p
            where p.room_id = r.id and p.user_id = v_uid and p.status = 'active'
            and (
              (r.status = 'lobby' and p.last_seen_at >= v_now - interval '10 minutes')
              or (r.active_mode = 'respondelo' and r.status = 'playing' and exists (
                select 1 from public.games g join public.game_players gp on gp.game_id = g.id
                  where g.room_id = r.id and g.is_current and gp.user_id = v_uid and gp.player_id = p.id
              ))
              or (r.active_mode = 'adivinalo' and exists (
                select from game_private.quiz_matches q join game_private.quiz_participants qp on qp.match_id=q.id
                where qp.player_id=p.id and q.id=(select id from game_private.quiz_matches where room_id=r.id order by created_at desc,id desc limit 1)
              ))
              or (r.status in ('playing', 'finished') and p.last_seen_at >= v_now - interval '10 minutes')
            )
        ))
  );
end
$function$;
