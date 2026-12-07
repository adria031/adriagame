-- Bloque 4: crear una nueva partida en la misma sala tras un voto resuelto.
-- DEPENDE de 20261208100000_partida_actual_multi.sql.
-- Si la operación falla, las mutaciones se revierten al entrar al EXCEPTION.
-- La app no debe llamar esta RPC antes de que termine el podio.

create function public.postgame_continue(p_game_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_old public.games%rowtype;
  v_new public.games%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_run_phase text;
  v_series uuid;
  v_game_number integer;
  v_active uuid;
  v_count integer;
  v_result jsonb;
  v_now timestamptz;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid
    for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  v_now := clock_timestamp();
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;

  select * into v_old from public.games where id=p_game_id for update;
  if not found then return game_private.fail('NOT_AUTHORIZED','Partida inexistente'); end if;
  if not v_old.is_current then
    select id into v_active from public.games where room_id=v_room.id and is_current=true;
    if v_active is not null then
      return game_private.done(jsonb_build_object('applied',false,'game_id',v_active));
    end if;
    return game_private.fail('STALE_PHASE','No hay partida actual');
  end if;

  select * into v_ballot from game_private.postgame_ballots
    where game_id=p_game_id for update;
  if not found or v_ballot.status<>'resolved'
    or v_ballot.winning_option not in ('rematch','championship') then
    return game_private.fail('INVALID_PHASE','No se ha votado continuar');
  end if;
  select phase into v_run_phase from public.match_runs where game_id=p_game_id;
  if v_run_phase is distinct from 'finished' then
    return game_private.fail('INVALID_PHASE','La partida aún no ha terminado');
  end if;
  perform game_private.archive_finished_match(p_game_id);

  if v_ballot.winning_option='championship' then
    select cg.series_id into v_series from game_private.championship_games cg
      where cg.game_id=p_game_id;
    if v_series is null then
      insert into game_private.championship_series(room_id)
        values(v_room.id) returning id into v_series;
      insert into game_private.championship_games(series_id,game_id,game_number)
        values(v_series,p_game_id,1);
    end if;
    select coalesce(max(game_number),0)+1 into v_game_number
      from game_private.championship_games where series_id=v_series;
  end if;

  update public.games set is_current=false where id=p_game_id;
  insert into public.games(room_id,phase_started_at,started_at)
    values(v_room.id,v_now,v_now) returning * into v_new;

  insert into public.game_players(game_id,player_id,user_id,seat_number,
    display_name,avatar_id,character_id,accessory_id)
  select v_new.id,gp.player_id,gp.user_id,gp.seat_number,
    gp.display_name,gp.avatar_id,gp.character_id,gp.accessory_id
  from public.game_players gp join public.players p on p.id=gp.player_id
  where gp.game_id=p_game_id and p.status='active';
  get diagnostics v_count = row_count;
  if v_count < 1 then
    raise exception 'No active players to continue the match';
  end if;

  if v_series is not null then
    insert into game_private.championship_games(series_id,game_id,game_number)
      values(v_series,v_new.id,v_game_number);
  end if;
  v_result := public.match_command(v_new.id,'start',v_new.phase_version);
  if v_result->>'ok' is distinct from 'true' then
    raise exception 'New game schedule could not start: %',v_result;
  end if;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'applied',true,'game_id',v_new.id,'mode',v_ballot.winning_option,
    'championship_id',v_series,'game_number',coalesce(v_game_number,1)));
exception when others then
  raise log 'Adria postgame continuation failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo iniciar la siguiente partida');
end
$$;

revoke all on function public.postgame_continue(uuid)
  from public,anon,authenticated;
grant execute on function public.postgame_continue(uuid) to authenticated;
