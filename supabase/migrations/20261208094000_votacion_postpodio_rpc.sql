-- Bloque 4: votacion de continuidad. Funciones RPC separadas del motor.
-- Solo se habilita despues del podio. No se crea todavia una partida nueva.
-- Seguridad: todas las mutaciones bloquean la sala, validan auth.uid y
-- comprueban rol de anfitrion o participacion activa.

create function game_private.close_postgame_ballot(p_game_id uuid, p_now timestamptz)
returns boolean language plpgsql security invoker set search_path = ''
as $$
declare
  v_ballot game_private.postgame_ballots%rowtype;
  v_eligible integer;
  v_received integer;
  v_best integer;
  v_tied text[];
begin
  select * into v_ballot from game_private.postgame_ballots
    where game_id=p_game_id for update;
  if not found or v_ballot.status not in ('open','runoff') then return false; end if;
  select count(*) into v_eligible
  from public.game_players gp join public.players p on p.id=gp.player_id
  where gp.game_id=p_game_id and p.status='active';
  select count(*) into v_received from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round;
  if p_now < v_ballot.deadline and v_received < v_eligible then return false; end if;

  with per_option as (
    select option.choice, count(v.choice)::integer as votes
    from unnest(v_ballot.options) as option(choice)
    left join game_private.postgame_ballot_votes v
      on v.game_id=p_game_id and v.ballot_round=v_ballot.ballot_round
      and v.choice=option.choice
    group by option.choice
  ), best as (
    select max(votes) as maximum from per_option
  )
  select coalesce(array_agg(p.choice order by array_position(v_ballot.options,p.choice)),array[]::text[]),
    coalesce(max(p.votes),0)
    into v_tied, v_best
  from per_option p cross join best b
  where p.votes=b.maximum;

  if cardinality(v_tied)=1 then
    update game_private.postgame_ballots
      set status='resolved',closed_at=p_now,winning_option=v_tied[1]
      where game_id=p_game_id;
  elsif v_ballot.ballot_round=1 then
    update game_private.postgame_ballots
      set status='runoff',ballot_round=2,options=v_tied,
        opened_at=p_now,deadline=p_now+interval '20 seconds'
      where game_id=p_game_id;
  else
    -- Do not silently select a random winner or override a family vote.
    -- The host-facing UI must offer an explicit recovery policy.
    update game_private.postgame_ballots
      set status='unresolved',closed_at=p_now
      where game_id=p_game_id;
  end if;
  return true;
end
$$;

revoke all on function game_private.close_postgame_ballot(uuid,timestamptz)
  from public,anon,authenticated;

create function public.postgame_ballot_open(p_game_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_phase text;
  v_ballot game_private.postgame_ballots%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid
    for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  if v_room.status<>'playing' or v_room.host_seen_at<clock_timestamp()-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then
    return game_private.fail('INVALID_PHASE','La ceremonia no ha terminado');
  end if;
  -- When a podium tie exists, an extra question must be resolved first.
  if jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))>0 then
    return game_private.fail('PODIUM_TIE','Primero hay que resolver el empate del podio');
  end if;
  insert into game_private.postgame_ballots(game_id,room_id,deadline)
    values(p_game_id,v_room.id,clock_timestamp()+interval '30 seconds')
    on conflict(game_id) do nothing;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'game_id',p_game_id,'status',v_ballot.status,'round',v_ballot.ballot_round,'created',v_ballot.status='open'));
exception when others then
  raise log 'Adria postgame ballot open failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo abrir la votación');
end
$$;

create function public.postgame_ballot_cast(p_game_id uuid,p_choice text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_player uuid;
  v_prior text;
  v_now timestamptz := clock_timestamp();
  v_closed boolean;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id
    where g.id=p_game_id for update of r;
  if not found or v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','Sala no disponible'); end if;
  select gp.player_id into v_player from public.game_players gp
    join public.players p on p.id=gp.player_id and p.user_id=gp.user_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then
    return game_private.fail('NOT_AUTHORIZED','No eres participante de esta partida');
  end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id for update;
  if not found or v_ballot.status not in ('open','runoff') then
    return game_private.fail('INVALID_PHASE','La votación no está abierta');
  end if;
  if v_now>=v_ballot.deadline then
    perform game_private.close_postgame_ballot(p_game_id,v_now);
    perform game_private.phase3b_notify(v_room.id);
    return game_private.fail('DEADLINE_REACHED','El tiempo de votación ha terminado');
  end if;
  if p_choice is null or not p_choice=any(v_ballot.options) then
    return game_private.fail('INVALID_CHOICE','Opción no disponible');
  end if;
  select choice into v_prior from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round and player_id=v_player;
  if found then
    if v_prior=p_choice then
      return game_private.done(jsonb_build_object('accepted',true,'replayed',true));
    end if;
    return game_private.fail('VOTE_LOCKED','Ya has votado');
  end if;
  insert into game_private.postgame_ballot_votes(game_id,ballot_round,player_id,choice)
    values(p_game_id,v_ballot.ballot_round,v_player,p_choice);
  v_closed := game_private.close_postgame_ballot(p_game_id,v_now);
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'accepted',true,'replayed',false,'round',v_ballot.ballot_round,'closed',v_closed));
exception when others then
  raise log 'Adria postgame ballot cast failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo registrar el voto');
end
$$;

create function public.postgame_ballot_advance(p_game_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_closed boolean;
  v_ballot game_private.postgame_ballots%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  if not found then return game_private.fail('INVALID_PHASE','No hay votación'); end if;
  v_closed := game_private.close_postgame_ballot(p_game_id,clock_timestamp());
  if v_closed then perform game_private.phase3b_notify(v_room.id); end if;
  return game_private.done(jsonb_build_object('changed',v_closed));
exception when others then
  raise log 'Adria postgame ballot advance failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo avanzar la votación');
end
$$;

create function public.postgame_ballot_view(p_game_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_me uuid;
  v_prior text;
  v_received integer;
  v_eligible integer;
  v_tally jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id where g.id=p_game_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  if v_room.host_user_id<>v_uid then
    select gp.player_id into v_me from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
    if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  if not found then return game_private.done(jsonb_build_object('available',false)); end if;
  select choice into v_prior from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round and player_id=v_me;
  select count(*) into v_received from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round;
  select count(*) into v_eligible from public.game_players gp
    join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and p.status='active';

  if v_ballot.status in ('resolved','unresolved') then
    select coalesce(jsonb_object_agg(o.choice,o.votes),'{}'::jsonb) into v_tally
    from (
      select option.choice,count(v.choice)::integer as votes
      from unnest(v_ballot.options) option(choice)
      left join game_private.postgame_ballot_votes v
        on v.game_id=p_game_id and v.ballot_round=v_ballot.ballot_round
        and v.choice=option.choice
      group by option.choice
    ) o;
  else
    v_tally := null;
  end if;
  return game_private.done(jsonb_build_object(
    'available',true,'status',v_ballot.status,'round',v_ballot.ballot_round,
    'options',v_ballot.options,'deadline',v_ballot.deadline,
    'votes_cast',v_received,'eligible',v_eligible,
    'my_vote',v_prior,'winner',v_ballot.winning_option,
    'tally',v_tally));
exception when others then
  raise log 'Adria postgame ballot view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar la votación');
end
$$;

revoke all on function public.postgame_ballot_open(uuid),
  public.postgame_ballot_cast(uuid,text),
  public.postgame_ballot_advance(uuid),
  public.postgame_ballot_view(uuid) from public, anon, authenticated;

grant execute on function public.postgame_ballot_open(uuid),
  public.postgame_ballot_cast(uuid,text),
  public.postgame_ballot_advance(uuid),
  public.postgame_ballot_view(uuid) to authenticated;
