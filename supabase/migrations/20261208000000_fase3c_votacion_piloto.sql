-- Fase 3C. Requiere la migración de aforo libre de la PR #8.
-- La sala continúa en playing y conserva sus permisos y canal privado.
alter table public.games drop constraint games_status_check,
  add constraint games_status_check check (status in (
    'starting', 'answering', 'answer_demo_closed', 'voting', 'vote_demo_revealed'
  ));

create table public.duel_voting (
  duel_id uuid primary key references public.duels(id) on delete cascade,
  swapped boolean not null,
  opened_at timestamptz not null,
  deadline timestamptz,
  revealed_at timestamptz,
  outcome text check (outcome in ('winner', 'tie', 'no_votes', 'forfeit', 'no_answers')),
  winner text check (winner in ('A', 'B')),
  votes_a bigint not null default 0 check (votes_a >= 0),
  votes_b bigint not null default 0 check (votes_b >= 0),
  points_a integer not null default 0 check (points_a >= 0),
  points_b integer not null default 0 check (points_b >= 0),
  check (deadline is null or deadline > opened_at),
  check ((outcome is null) = (revealed_at is null)),
  check (outcome is not null or deadline is not null),
  check (revealed_at is null or revealed_at >= coalesce(deadline, opened_at)),
  check ((winner is not null) = coalesce(outcome in ('winner', 'forfeit'), false))
);

create table public.duel_votes (
  duel_id uuid not null references public.duel_voting(duel_id) on delete cascade,
  voter_player_id uuid not null references public.players(id) on delete cascade,
  choice text not null check (choice in ('A', 'B')),
  submitted_at timestamptz not null,
  primary key (duel_id, voter_player_id)
);

alter table public.duel_voting enable row level security;
alter table public.duel_votes enable row level security;
revoke all on public.duel_voting, public.duel_votes from public, anon, authenticated;

-- Usa el mismo orden de bloqueo que 3B: sala y después partida.
-- Almacena el resultado y los puntos por opción una sola vez. La casa no tiene fila de jugador.
create function game_private.phase3c_host_action(p_game_id uuid, p_close boolean)
returns jsonb language plpgsql set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_swapped boolean;
  v_has_a boolean;
  v_has_b boolean;
  v_voters bigint;
  v_now timestamptz;
  v_outcome text;
  v_winner text;
  v_points_a integer := 0;
  v_points_b integer := 0;
  v_votes_a bigint := 0;
  v_votes_b bigint := 0;
  v_multiplier integer;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id = r.id
    where g.id = p_game_id and r.host_user_id = v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión'); end if;
  select * into v_game from public.games where id = p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;
  if not found or v_duel.status <> 'closed' then
    return game_private.fail('INVALID_PHASE', 'Cierra primero el turno de respuestas');
  end if;
  select * into v_ballot from public.duel_voting where duel_id = v_duel.id;
  v_multiplier := case when v_duel.round_number = 3 then 2 else 1 end;

  if not p_close and v_ballot.duel_id is null then
    if v_game.status <> 'answer_demo_closed' then
      return game_private.fail('INVALID_PHASE', 'La votación no puede empezar en esta fase');
    end if;
    select exists (select 1 from public.answers where duel_id = v_duel.id and player_id = v_duel.player_a_id),
      v_duel.house_answer_snapshot is not null or exists (
        select 1 from public.answers where duel_id = v_duel.id and player_id = v_duel.player_b_id
      )
      into v_has_a, v_has_b;
    select count(*) into v_voters
      from public.game_players gp
      join public.players p on p.id = gp.player_id and p.status = 'active'
      where gp.game_id = v_game.id and gp.user_id <> v_room.host_user_id
        and gp.player_id <> v_duel.player_a_id and gp.player_id is distinct from v_duel.player_b_id;

    v_swapped := random() < 0.5;
    if not v_has_a and not v_has_b then
      v_outcome := 'no_answers';
    elsif v_has_a <> v_has_b then
      v_outcome := 'forfeit';
      v_winner := case when v_has_a <> v_swapped then 'A' else 'B' end;
      if v_has_a or v_duel.player_b_id is not null then
        if v_winner = 'A' then v_points_a := 1000; else v_points_b := 1000; end if;
      end if;
    elsif v_voters = 0 then
      v_outcome := 'no_votes';
    end if;

    v_now := clock_timestamp();
    insert into public.duel_voting (duel_id, swapped, opened_at, deadline, revealed_at, outcome, winner, points_a, points_b)
      values (v_duel.id, v_swapped, v_now, case when v_outcome is null then v_now + interval '45 seconds' end,
        case when v_outcome is not null then v_now end, v_outcome, v_winner,
        v_points_a * v_multiplier, v_points_b * v_multiplier)
      returning * into v_ballot;

    update public.games set status = case when v_ballot.outcome is null then 'voting' else 'vote_demo_revealed' end,
      phase_version = phase_version + 1, phase_started_at = v_now, phase_deadline = v_ballot.deadline
      where id = v_game.id;
    perform game_private.phase3b_notify(v_room.id);

  elsif p_close and v_ballot.duel_id is null then
    return game_private.fail('INVALID_PHASE', 'La votación aún no se ha iniciado');
  elsif p_close and v_ballot.outcome is null then
    if v_game.status <> 'voting' then return game_private.fail('INVALID_PHASE', 'No hay votación abierta'); end if;
    if v_now < v_ballot.deadline then
      return game_private.fail('DEADLINE_NOT_REACHED', 'La votación sigue abierta');
    end if;
    select count(*) filter (where choice = 'A'), count(*) filter (where choice = 'B')
      into v_votes_a, v_votes_b from public.duel_votes where duel_id = v_duel.id;

    if v_votes_a + v_votes_b = 0 then
      v_outcome := 'no_votes';
    elsif v_votes_a = v_votes_b then
      v_outcome := 'tie';
      v_points_a := 500;
      v_points_b := 500;
    else
      v_outcome := 'winner';
      if v_votes_a > v_votes_b then
        v_winner := 'A';
        v_points_a := 1000;
      else
        v_winner := 'B';
        v_points_b := 1000;
      end if;
    end if;
    if v_duel.player_b_id is null then
      if v_ballot.swapped then v_points_a := 0; else v_points_b := 0; end if;
    end if;

    update public.duel_voting
      set outcome = v_outcome, winner = v_winner, revealed_at = v_now,
        votes_a = v_votes_a, votes_b = v_votes_b,
        points_a = v_points_a * v_multiplier, points_b = v_points_b * v_multiplier
      where duel_id = v_duel.id returning * into v_ballot;
    update public.games set status = 'vote_demo_revealed', phase_version = phase_version + 1,
      phase_started_at = v_now, phase_deadline = null where id = v_game.id;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object('duel_id', v_duel.id,
    'status', case when v_ballot.outcome is null then 'voting' else 'revealed' end,
    'deadline', v_ballot.deadline, 'server_time', v_now));
exception when others then
  raise log 'Adria phase3c_host_action failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo actualizar la votación');
end
$$;

create function public.start_vote_demo(p_game_id uuid)
returns jsonb language sql security definer set search_path = ''
as $$ select game_private.phase3c_host_action(p_game_id, false) $$;

create function public.close_vote_demo(p_game_id uuid)
returns jsonb language sql security definer set search_path = ''
as $$ select game_private.phase3c_host_action(p_game_id, true) $$;

create function public.cast_vote(p_duel_id uuid, p_choice text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_player uuid;
  v_vote public.duel_votes%rowtype;
  v_now timestamptz;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED', 'Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id join public.duels d on d.game_id = g.id
    where d.id = p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id = gp.player_id
        where gp.game_id = g.id and gp.user_id = v_uid and p.status = 'active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED', 'No perteneces a este duelo'); end if;
  select * into v_game from public.games where room_id = v_room.id for update;
  select * into v_duel from public.duels where id = p_duel_id and game_id = v_game.id;
  select gp.player_id into v_player from public.game_players gp join public.players p on p.id = gp.player_id
    where gp.game_id = v_game.id and gp.user_id = v_uid and p.status = 'active';
  if not found or v_room.host_user_id = v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a este duelo');
  end if;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;
  if v_player = v_duel.player_a_id or v_player = v_duel.player_b_id then
    return game_private.fail('NOT_ELIGIBLE_TO_VOTE', 'No puedes votar en tu propio duelo');
  end if;
  if p_choice is null or p_choice not in ('A', 'B') then
    return game_private.fail('INVALID_VOTE', 'Elige una de las dos respuestas');
  end if;

  select * into v_vote from public.duel_votes where duel_id = p_duel_id and voter_player_id = v_player;
  if found then
    if v_vote.choice <> p_choice then
      return game_private.fail('VOTE_ALREADY_CAST', 'Tu voto ya está confirmado');
    end if;
  else
    select * into v_ballot from public.duel_voting where duel_id = p_duel_id;
    if v_ballot.deadline is not null and v_now >= v_ballot.deadline then
      return game_private.fail('VOTE_DEADLINE_PASSED', 'Se acabó el tiempo para votar');
    end if;
    if v_ballot.duel_id is null or v_ballot.outcome is not null or v_game.status <> 'voting' then
      return game_private.fail('INVALID_PHASE', 'La votación no está abierta');
    end if;
    insert into public.duel_votes (duel_id, voter_player_id, choice, submitted_at)
      values (p_duel_id, v_player, p_choice, v_now) returning * into v_vote;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object('duel_id', p_duel_id,
    'choice', v_vote.choice, 'submitted_at', v_vote.submitted_at));
exception when others then
  raise log 'Adria cast_vote failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo confirmar el voto');
end
$$;

create or replace function public.get_game_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_me public.game_players%rowtype;
  v_participants jsonb;
  v_host boolean;
  v_duel public.duels%rowtype;
  v_demo jsonb;
  v_voting jsonb;
  v_ballot public.duel_voting%rowtype;
  v_eligible boolean;
  v_options jsonb;
  v_now timestamptz := statement_timestamp();
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where code = p_code;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No tienes acceso a esta partida');
  end if;

  v_host := v_room.host_user_id = v_uid;
  select * into v_game from public.games where room_id = v_room.id;

  if not v_host then
    select gp.* into v_me
      from public.game_players gp
      join public.players p on p.id = gp.player_id and p.room_id = v_room.id
        and p.user_id = gp.user_id and p.status = 'active'
      where gp.game_id = v_game.id and gp.user_id = v_uid;
    if not found then
      return game_private.fail('NOT_AUTHORIZED', 'No tienes acceso a esta partida');
    end if;
  end if;

  if v_room.status in ('closed', 'finished')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  if v_room.status = 'lobby' and v_game.id is null then
    return game_private.fail('ROOM_NOT_FOUND', 'La partida aún no ha comenzado');
  end if;
  if v_room.status <> 'playing' or v_game.id is null then
    raise exception 'Inconsistent game and room state';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id', gp.player_id, 'display_name', gp.display_name,
    'avatar_id', gp.avatar_id, 'seat_number', gp.seat_number
  ) order by gp.seat_number), '[]'::jsonb)
    into v_participants from public.game_players gp where gp.game_id = v_game.id;

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;
  if found then
    v_demo := jsonb_build_object(
      'duel_id', v_duel.id, 'status', v_duel.status, 'deadline', v_duel.phase_deadline,
      'mode', case when v_duel.player_b_id is null then 'house' else 'pair' end,
      'total', case when v_duel.player_b_id is null then 1 else 2 end,
      'submitted_count', (
        select count(*) from public.answers a where a.duel_id = v_duel.id
      )
    );
    if not v_host and v_me.player_id in (v_duel.player_a_id, v_duel.player_b_id) then
      v_demo := v_demo || jsonb_build_object('submitted', exists (
        select 1 from public.answers a
          where a.duel_id = v_duel.id and a.player_id = v_me.player_id
      ));
      if v_duel.status = 'answering' then
        v_demo := v_demo || jsonb_build_object('my_question', v_duel.prompt_snapshot);
      end if;
    end if;

    select * into v_ballot from public.duel_voting where duel_id = v_duel.id;
    if found then
      v_eligible := not v_host and v_me.player_id is not null
        and v_me.player_id is distinct from v_duel.player_a_id
        and v_me.player_id is distinct from v_duel.player_b_id;
      v_voting := jsonb_build_object(
        'duel_id', v_duel.id, 'deadline', v_ballot.deadline,
        'status', case when v_ballot.outcome is null then 'voting' else 'revealed' end,
        'can_vote', v_eligible and v_ballot.outcome is null,
        'my_vote', (
          select choice from public.duel_votes
            where duel_id = v_duel.id and voter_player_id = v_me.player_id
        )
      );
      if (v_ballot.outcome is null and (v_host or v_eligible))
        or (v_ballot.outcome is not null and v_host) then
        select jsonb_agg(
          jsonb_build_object('option', opt.label, 'text',
            case when opt.player_id is null then v_duel.house_answer_snapshot else a.answer_text end
          ) || case when v_ballot.outcome is null then '{}'::jsonb else jsonb_build_object(
            'author_name', coalesce(gp.display_name, 'La casa'), 'is_house', opt.player_id is null,
            'votes', case opt.label when 'A' then v_ballot.votes_a else v_ballot.votes_b end,
            'points', case opt.label when 'A' then v_ballot.points_a else v_ballot.points_b end
          ) end order by opt.label
        ) into v_options
        from (values
          ('A', case when v_ballot.swapped then v_duel.player_b_id else v_duel.player_a_id end),
          ('B', case when v_ballot.swapped then v_duel.player_a_id else v_duel.player_b_id end)
        ) opt(label, player_id)
        left join public.answers a on a.duel_id = v_duel.id and a.player_id = opt.player_id
        left join public.game_players gp on gp.game_id = v_game.id and gp.player_id = opt.player_id;
        v_voting := v_voting || jsonb_build_object('question', v_duel.prompt_snapshot, 'options', v_options);
      end if;
      if v_ballot.outcome is not null then
        v_voting := v_voting || jsonb_build_object('outcome', v_ballot.outcome, 'winner', v_ballot.winner);
        if not v_host then
          v_voting := v_voting || jsonb_build_object('my_points', case
            when v_me.player_id = v_duel.player_a_id then
              case when v_ballot.swapped then v_ballot.points_b else v_ballot.points_a end
            when v_me.player_id = v_duel.player_b_id then
              case when v_ballot.swapped then v_ballot.points_a else v_ballot.points_b end
            else 0
          end);
        end if;
      end if;
    end if;
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game),
    'room', jsonb_build_object('id', v_room.id, 'code', v_room.code, 'status', v_room.status),
    'role', case when v_host then 'host' else 'player' end,
    'me', case when v_host then null else jsonb_build_object(
      'player_id', v_me.player_id, 'display_name', v_me.display_name, 'avatar_id', v_me.avatar_id
    ) end,
    'participants', v_participants,
    'server_time', v_now,
    'answer_demo', v_demo,
    'voting_demo', v_voting
  ));
exception when others then
  raise log 'Adria get_game_view failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo consultar la partida');
end
$$;

revoke all on function game_private.phase3c_host_action(uuid, boolean)
  from public, anon, authenticated;
revoke all on function public.start_vote_demo(uuid), public.close_vote_demo(uuid),
  public.cast_vote(uuid, text), public.get_game_view(text) from public, anon, authenticated;
grant execute on function public.start_vote_demo(uuid), public.close_vote_demo(uuid),
  public.cast_vote(uuid, text), public.get_game_view(text) to authenticated;
