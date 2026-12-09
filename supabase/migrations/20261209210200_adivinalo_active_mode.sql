-- Separate the two engines without changing room codes, players, or old scores.
alter table public.rooms add column active_mode text
  check (active_mode in ('adivinalo','respondelo'));

update public.rooms r set active_mode = case
  when exists (select from game_private.quiz_matches q where q.room_id=r.id
    and ((r.status='finished' and q.phase='finished') or (r.status='playing' and q.phase<>'finished'))
    and not exists (select from public.games g where g.room_id=r.id and g.started_at>q.created_at))
    then 'adivinalo'
  when exists (select from public.games g where g.room_id=r.id) then 'respondelo' end
where r.status in ('playing','finished');

create function game_private.set_active_room_mode() returns trigger
language plpgsql set search_path='' as $$
begin
  update public.rooms set active_mode=TG_ARGV[0] where id=new.room_id;
  return new;
end $$;
create trigger adria_quiz_room_mode after insert on game_private.quiz_matches
  for each row execute function game_private.set_active_room_mode('adivinalo');
create trigger adria_respondelo_room_mode after insert on public.games
  for each row execute function game_private.set_active_room_mode('respondelo');

create function game_private.clear_active_room_mode() returns trigger
language plpgsql set search_path='' as $$
begin
  new.active_mode:=null;
  return new;
end $$;
create trigger adria_clear_room_mode before update of status on public.rooms
  for each row when (new.status in ('lobby','closed') and old.status is distinct from new.status)
  execute function game_private.clear_active_room_mode();

alter function public.quiz_state(uuid) set schema game_private;
alter function game_private.quiz_state(uuid) rename to quiz_state_before_active_mode;
create function public.quiz_state(p_room_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select from public.rooms where id=p_room_id and (host_user_id=auth.uid()
    or exists(select from public.players p where p.room_id=p_room_id and p.user_id=auth.uid() and p.status='active')))
  then raise exception 'ROOM_ACCESS_DENIED'; end if;
  if not exists(select from public.rooms where id=p_room_id and active_mode='adivinalo'
    and status in ('playing','finished') and host_seen_at>now()-interval '12 hours') then return null; end if;
  return game_private.quiz_state_before_active_mode(p_room_id);
end $$;

alter function public.quiz_recover(text) set schema game_private;
alter function game_private.quiz_recover(text) rename to quiz_recover_before_active_mode;
create function public.quiz_recover(p_code text) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when exists(select from public.rooms where code=p_code and active_mode='adivinalo')
    then game_private.quiz_recover_before_active_mode(p_code) end
$$;

alter function public.get_game_view(text) set schema game_private;
alter function game_private.get_game_view(text) rename to get_game_view_before_active_mode;
create function public.get_game_view(p_code text) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when exists(select from public.rooms where code=p_code and active_mode='adivinalo')
    then game_private.fail('NOT_AUTHORIZED','Respóndelo no está activo en esta sala')
    else game_private.get_game_view_before_active_mode(p_code) end
$$;

alter function public.heartbeat_player(uuid) set schema game_private;
alter function game_private.heartbeat_player(uuid) rename to heartbeat_player_before_active_mode;
create function public.heartbeat_player(p_room_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
end $$;

-- Pending quiz RPC calls must not cross a switch to Respóndelo.
alter function public.quiz_return_lobby(uuid) set schema game_private;
alter function game_private.quiz_return_lobby(uuid) rename to quiz_return_lobby_before_active_mode;
create function public.quiz_return_lobby(p_room_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.rooms where id=p_room_id and host_user_id=auth.uid()
    and active_mode='adivinalo' and host_seen_at>now()-interval '12 hours' for update;
  if not found then raise exception 'HOST_REQUIRED'; end if;
  perform game_private.quiz_return_lobby_before_active_mode(p_room_id);
end $$;

revoke all on function game_private.set_active_room_mode(),game_private.clear_active_room_mode(),
  game_private.quiz_state_before_active_mode(uuid),game_private.quiz_recover_before_active_mode(text),
  game_private.get_game_view_before_active_mode(text),game_private.heartbeat_player_before_active_mode(uuid),
  game_private.quiz_return_lobby_before_active_mode(uuid)
  from public,anon,authenticated;
revoke all on function public.quiz_state(uuid),public.quiz_recover(text),public.get_game_view(text),
  public.heartbeat_player(uuid),public.quiz_return_lobby(uuid) from public,anon,authenticated;
grant execute on function public.quiz_state(uuid),public.quiz_recover(text),public.get_game_view(text),
  public.heartbeat_player(uuid),public.quiz_return_lobby(uuid) to authenticated;
