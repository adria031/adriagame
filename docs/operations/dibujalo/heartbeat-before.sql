-- Owner postgres; ACL {postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}; rooms CHECK ((active_mode = ANY (ARRAY['adivinalo'::text, 'respondelo'::text])))
CREATE OR REPLACE FUNCTION public.heartbeat_player(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  mode text;
  latest uuid;
begin
  select active_mode into mode from public.rooms where id=p_room_id for update;
  if mode='adivinalo' and auth.uid() is not null then
    select id into latest from game_private.quiz_matches
      where room_id=p_room_id order by created_at desc,id desc limit 1;
    if not exists(select from public.players where room_id=p_room_id and user_id=auth.uid() and status='removed')
      and not exists(select from game_private.quiz_participants qp join public.players p on p.id=qp.player_id
        where qp.match_id=latest and p.room_id=p_room_id and p.user_id=auth.uid() and p.status='active') then
      return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida');
    end if;
  end if;
  return game_private.heartbeat_player_before_active_mode(p_room_id);
end $function$;
