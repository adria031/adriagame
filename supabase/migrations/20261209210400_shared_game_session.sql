-- Keep one active Respóndelo game while preserving the previous matches.
alter table public.games add column if not exists is_current boolean not null default true;
alter table public.games drop constraint if exists games_room_id_key;
create unique index if not exists games_one_current_per_room on public.games(room_id) where is_current;
-- Legacy sessions may already have finished Respóndelo before starting a quiz.
update public.games g set is_current=false
from public.rooms r
where r.id=g.room_id and g.is_current and r.active_mode is distinct from 'respondelo'
  and (r.status in ('lobby','closed') or exists (
    select from public.match_runs m where m.game_id=g.id and m.phase='finished'
  ));


CREATE OR REPLACE FUNCTION public.start_game(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_count bigint;
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found or v_room.host_user_id <> v_uid then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  v_now := clock_timestamp();
  if (v_room.status not in ('lobby', 'playing') or v_room.active_mode = 'adivinalo')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_game from public.games where room_id = v_room.id and is_current;
  if found then
    if v_room.status <> 'playing' then
      raise exception 'Inconsistent game and room state';
    end if;
    select count(*) into v_count from public.game_players where game_id = v_game.id;
  else
    if v_room.status <> 'lobby' then
      raise exception 'Playing room has no game';
    end if;

    -- La selección y el recuento usan el mismo instante, bajo el bloqueo de la sala.
    select count(*) into v_count from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';
    if v_count < 1 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'Conecta al menos a un jugador para empezar');
    end if;

    insert into public.games (room_id, started_at, phase_started_at)
      values (v_room.id, v_now, v_now) returning * into v_game;

    insert into public.game_players (game_id, player_id, user_id, seat_number, display_name, avatar_id)
      select v_game.id, p.id, p.user_id, row_number() over (order by p.joined_at, p.id),
        p.display_name, p.avatar_id from public.players p
      where p.room_id = v_room.id and p.user_id <> v_uid
        and p.status = 'active' and p.last_seen_at >= v_now - interval '90 seconds';

    -- El trigger existente emite room_changed al cambiar el estado de la sala.
    update public.rooms set status = 'playing', updated_at = v_now, host_seen_at = v_now
      where id = v_room.id returning * into v_room;
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game),
    'room', jsonb_build_object('id', v_room.id, 'code', v_room.code, 'status', v_room.status),
    'player_count', v_count
  ));
exception when others then
  raise log 'Adria start_game failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo iniciar la partida');
end
$function$;

CREATE OR REPLACE FUNCTION game_private.get_pilot_game_view_to_3c(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  select * into v_game from public.games where room_id = v_room.id and is_current;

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
$function$;

CREATE OR REPLACE FUNCTION public.get_match_view(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_base jsonb;
  v_tie jsonb;
  v_game_id uuid;
begin
  if exists(select from public.rooms where code=p_code and active_mode='adivinalo') then
    return game_private.fail('NOT_AUTHORIZED','Respóndelo no está activo en esta sala');
  end if;
  v_base := game_private.get_match_view_before_tie(p_code);
  if v_base->>'ok' is distinct from 'true'
    or v_base#>>'{data,match,phase}' is distinct from 'finished' then
    return v_base;
  end if;
  v_game_id := (v_base#>>'{data,game,id}')::uuid;
  v_tie := public.podium_tie_view(v_game_id);
  if v_tie->>'ok' is distinct from 'true' then return v_base; end if;
  v_base := jsonb_set(v_base,'{data,podium}',v_tie->'data',true);
  if v_tie#>>'{data,phase}'='resolved' and v_tie#>'{data,ranking}' is not null then
    v_base := jsonb_set(v_base,'{data,match,ranking}',v_tie#>'{data,ranking}',true);
  end if;
  return v_base;
end
$function$;

CREATE OR REPLACE FUNCTION public.match_command(p_game_id uuid, p_action text, p_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game record;
  v_run record;
  v_now timestamptz;
  v_timed boolean;
  v_next public.duels%rowtype;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  select * into v_game from public.games where id=p_game_id and is_current for update;
  v_now := clock_timestamp();
  if v_room.active_mode is distinct from 'respondelo' or v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  select * into v_run from public.match_runs where game_id=p_game_id;
  if p_version is null or p_version>v_game.phase_version then
    return game_private.fail('STALE_PHASE','Actualiza el estado de la partida');
  end if;
  if p_version<v_game.phase_version then
    return game_private.done(jsonb_build_object('phase',v_run.phase,'version',v_game.phase_version,'applied',false));
  end if;

  if p_action='start' then
    if v_game.status<>'starting' or v_run.game_id is not null then
      return game_private.fail('INVALID_PHASE','La partida ya tiene un modo iniciado');
    end if;
    if not game_private.contest_schedule(p_game_id,v_now) then
      return game_private.fail('NO_QUESTIONS_AVAILABLE','El catálogo no alcanza para este grupo');
    end if;
    insert into public.match_runs(game_id,phase,step) values(p_game_id,'answering',1) returning * into v_run;
    v_game.status := 'match_playing';
    v_game.phase_deadline := clock_timestamp()+interval '90 seconds';
  elsif v_run.game_id is null or v_run.phase='finished' then
    return game_private.fail('INVALID_PHASE','La partida no está activa');
  elsif p_action='pause' then
    if v_run.pause_remaining is not null or v_game.phase_deadline is null then
      return game_private.fail('INVALID_PHASE','No hay un plazo activo que pausar');
    end if;
    if v_now>=v_game.phase_deadline then
      return game_private.fail('DEADLINE_REACHED','El plazo ha terminado; avanza la fase');
    end if;
    v_run.pause_remaining := v_game.phase_deadline-v_now;
    v_game.phase_deadline := null;
  elsif p_action='resume' then
    if v_run.pause_remaining is null then return game_private.fail('INVALID_PHASE','La partida no está pausada'); end if;
    v_game.phase_deadline := v_now+v_run.pause_remaining;
    v_run.pause_remaining := null;
    if v_run.phase='voting' then
      update public.duel_voting v set deadline=v_game.phase_deadline from public.duels d
        where d.id=v.duel_id and d.game_id=p_game_id and d.round_number=v_game.round_number
          and d.batch_order=v_run.step and v.outcome is null
          and (not v_run.sequential or d.id=v_run.active_duel_id);
    end if;
  elsif p_action='advance' then
    if v_run.pause_remaining is not null then return game_private.fail('MATCH_PAUSED','Reanuda la partida primero'); end if;
    if v_game.phase_deadline is not null and v_now<v_game.phase_deadline
      and not (v_run.sequential and v_run.phase='voting'
        and game_private.match_duel_all_voted(v_run.active_duel_id))
      and not (v_run.contest and v_run.phase='answering'
        and game_private.contest_all_answered(p_game_id,v_game.round_number,v_run.step)) then
      return game_private.fail('DEADLINE_NOT_REACHED','La fase sigue abierta');
    end if;
    case v_run.phase
      when 'answering' then
        update public.duels set status='closed',closed_at=v_now,
          phase_deadline=case when v_run.contest then least(v_now,phase_deadline) else phase_deadline end
          where game_id=p_game_id and round_number=v_game.round_number and answer_turn=v_run.step;
        if exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and answer_turn=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_game.phase_deadline := v_now+interval '90 seconds';
        elsif v_run.sequential then
          select * into strict v_next from public.duels
          where game_id=p_game_id and round_number=v_game.round_number
          order by answer_turn,duel_order limit 1;
          v_run.step := v_next.batch_order;
          v_run.active_duel_id := v_next.id;
          v_run.active_swapped := random()<0.5;
          v_run.phase := 'question';
          v_run.visible_lines := 1;
          v_game.phase_deadline := v_now+interval '2.5 seconds';
        else
          v_run.step := 1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,1,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' end;
        end if;
      when 'question' then
        v_run.phase := 'option_a';
        v_game.phase_deadline := v_now+interval '2.5 seconds';
      when 'option_a' then
        if v_run.contest and v_game.round_number=3 and v_run.visible_lines<3 then
          v_run.visible_lines := v_run.visible_lines+1;
        else
          v_run.phase := 'option_b';
          v_run.visible_lines := 1;
        end if;
        v_game.phase_deadline := v_now+interval '2.5 seconds';
      when 'option_b' then
        if v_run.contest and v_game.round_number=3 and v_run.visible_lines<3 then
          v_run.visible_lines := v_run.visible_lines+1;
          v_game.phase_deadline := v_now+interval '2.5 seconds';
        else
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' end;
        end if;
      when 'voting' then
        perform game_private.reveal_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
        v_run.phase := 'reveal';
        v_game.phase_deadline := null;
      when 'reveal' then
        if v_run.sequential then
          select next.* into v_next from public.duels next
          join public.duels current on current.id=v_run.active_duel_id
          where next.game_id=p_game_id and next.round_number=v_game.round_number
            and (next.answer_turn,next.duel_order)>(current.answer_turn,current.duel_order)
          order by next.answer_turn,next.duel_order limit 1;
          if found then
            v_run.step := v_next.batch_order;
            v_run.active_duel_id := v_next.id;
            v_run.active_swapped := random()<0.5;
            v_run.phase := 'question';
            v_run.visible_lines := 1;
            v_game.phase_deadline := v_now+interval '2.5 seconds';
          else
            v_run.active_duel_id := null;
            v_run.active_swapped := null;
            v_run.phase := 'round_result';
          end if;
        elsif exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and batch_order=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' end;
        else
          v_run.phase := 'round_result';
        end if;
      when 'round_result' then
        if v_game.round_number=3 then
          v_run.phase := 'finished';
          v_game.finished_at := v_now;
        else
          v_game.round_number := v_game.round_number+1;
          v_run.phase := 'answering';
          v_run.step := 1;
          v_game.phase_deadline := v_now+interval '90 seconds';
        end if;
      else
        return game_private.fail('INVALID_PHASE','Fase desconocida');
    end case;
  else
    return game_private.fail('INVALID_ACTION','Acción desconocida');
  end if;

  if v_run.phase='answering' and v_game.phase_deadline is not null
     and p_action in ('start','advance','resume') then
    update public.duels set phase_deadline=v_game.phase_deadline
      where game_id=p_game_id and round_number=v_game.round_number and answer_turn=v_run.step;
  end if;
  update public.match_runs set phase=v_run.phase,step=v_run.step,pause_remaining=v_run.pause_remaining,
    active_duel_id=v_run.active_duel_id,active_swapped=v_run.active_swapped,visible_lines=v_run.visible_lines
    where game_id=p_game_id;
  update public.games set status=v_game.status,round_number=v_game.round_number,
    phase_deadline=v_game.phase_deadline,phase_started_at=v_now,
    phase_version=phase_version+1,finished_at=v_game.finished_at where id=p_game_id
    returning * into v_game;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object(
    'phase',v_run.phase,'version',v_game.phase_version,'applied',true));
exception when others then
  raise log 'Adria match_command failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo actualizar la partida');
end
$function$;

CREATE OR REPLACE FUNCTION public.match_submit(p_duel_id uuid, p_kind text, p_value text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_run public.match_runs%rowtype;
  v_duel public.duels%rowtype;
  v_ballot public.duel_voting%rowtype;
  v_player uuid;
  v_is_author boolean;
  v_now timestamptz;
  v_prior text;
  v_value text;
  v_lines text[];
  v_final boolean;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    join public.duels d on d.game_id=g.id
    where d.id=p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id=gp.player_id
        where gp.game_id=g.id and gp.user_id=v_uid and p.status='active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  select * into v_game from public.games where room_id=v_room.id and is_current for update;
  select * into v_run from public.match_runs where game_id=v_game.id;
  select * into v_duel from public.duels where id=p_duel_id and game_id=v_game.id;
  select gp.player_id into v_player from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=v_game.id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then return game_private.fail('NOT_AUTHORIZED','Acceso denegado'); end if;
  v_now := clock_timestamp();
  if v_room.active_mode is distinct from 'respondelo' or v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  if v_duel.id is null or v_run.game_id is null then return game_private.fail('INVALID_PHASE','Duelo no disponible'); end if;

  v_is_author := v_player=v_duel.player_a_id or v_player is not distinct from v_duel.player_b_id;
  v_final := v_run.contest and v_duel.round_number=3;
  if p_kind='answer' then
    if not v_is_author then return game_private.fail('NOT_AUTHORIZED','Pregunta ajena'); end if;
    if v_final then
      begin
        if jsonb_typeof(p_value::jsonb) is distinct from 'array' or jsonb_array_length(p_value::jsonb)<>3
          or exists(select 1 from jsonb_array_elements(p_value::jsonb) element where jsonb_typeof(element)<>'string')
        then return game_private.fail('INVALID_ANSWER','Escribe tres remates'); end if;
        select array_agg(regexp_replace(line,'^[[:space:]]+|[[:space:]]+$','','g') order by pos)
          into v_lines from jsonb_array_elements_text(p_value::jsonb) with ordinality item(line,pos);
        if exists(select 1 from unnest(v_lines) line where char_length(line) not between 1 and 200)
        then return game_private.fail('INVALID_ANSWER','Escribe tres remates de 1 a 200 caracteres'); end if;
      exception when invalid_text_representation then
        return game_private.fail('INVALID_ANSWER','Escribe tres remates');
      end;
      v_value := to_jsonb(v_lines)::text;
      select to_jsonb(lines)::text into v_prior from public.answers where duel_id=p_duel_id and player_id=v_player;
    else
      v_value := regexp_replace(p_value,'^[[:space:]]+|[[:space:]]+$','','g');
      if v_value is null or char_length(v_value) not between 1 and 200 then
        return game_private.fail('INVALID_ANSWER','Escribe entre 1 y 200 caracteres');
      end if;
      select answer_text into v_prior from public.answers where duel_id=p_duel_id and player_id=v_player;
    end if;
  elsif p_kind='vote' then
    if v_is_author then return game_private.fail('NOT_ELIGIBLE_TO_VOTE','No puedes votar en tu propio duelo'); end if;
    if p_value is null or p_value not in ('A','B') then return game_private.fail('INVALID_VOTE','Elige A o B'); end if;
    v_value := p_value;
    select choice into v_prior from public.duel_votes where duel_id=p_duel_id and voter_player_id=v_player;
  else
    return game_private.fail('INVALID_ACTION','Tipo de envío desconocido');
  end if;

  if v_prior is not null then
    if v_prior<>v_value then
      return game_private.fail(case when p_kind='answer' then 'ANSWER_ALREADY_SUBMITTED' else 'VOTE_ALREADY_CAST' end,
        'Ya se confirmó un envío y no puede modificarse');
    end if;
    return game_private.done(jsonb_build_object('duel_id',p_duel_id,'accepted',true,'replayed',true));
  end if;
  if v_run.pause_remaining is not null then return game_private.fail('MATCH_PAUSED','La partida está pausada'); end if;
  if v_duel.round_number<>v_game.round_number or v_game.phase_deadline is null then
    return game_private.fail('INVALID_PHASE','El duelo no admite envíos');
  end if;
  if v_now>=v_game.phase_deadline then
    return game_private.fail(case when p_kind='answer' then 'ANSWER_DEADLINE_PASSED' else 'VOTE_DEADLINE_PASSED' end,'Se acabó el tiempo');
  end if;

  if p_kind='answer' and v_run.phase='answering' and v_duel.answer_turn=v_run.step then
    insert into public.answers(duel_id,player_id,answer_text,submitted_at,lines)
      values(p_duel_id,v_player,case when v_final then v_lines[1] else v_value end,v_now,v_lines);
  elsif p_kind='vote' and v_run.phase='voting' and v_duel.batch_order=v_run.step
    and (not v_run.sequential or v_duel.id=v_run.active_duel_id) then
    select * into v_ballot from public.duel_voting where duel_id=p_duel_id;
    if not found or v_ballot.outcome is not null then return game_private.fail('INVALID_PHASE','Este duelo no admite votos'); end if;
    insert into public.duel_votes(duel_id,voter_player_id,choice,submitted_at) values(p_duel_id,v_player,v_value,v_now);
  else
    return game_private.fail('INVALID_PHASE','El duelo no admite envíos');
  end if;
  perform game_private.phase3b_notify(v_room.id);
  return game_private.done(jsonb_build_object('duel_id',p_duel_id,'accepted',true,'replayed',false));
exception when others then
  raise log 'Adria match_submit failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo confirmar el envío');
end
$function$;

CREATE OR REPLACE FUNCTION game_private.heartbeat_player_before_active_mode(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_player public.players%rowtype;
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select * into v_room from public.rooms where id = p_room_id for update;
  if not found then
    return game_private.fail('ROOM_NOT_FOUND', 'Sala no encontrada');
  end if;

  v_now := clock_timestamp();
  if v_room.status not in ('lobby', 'playing', 'finished')
     or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_player from public.players
    where room_id = v_room.id and user_id = v_uid for update;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta sala');
  end if;
  if v_player.status = 'removed' then
    return game_private.fail('PLAYER_REMOVED', 'Has sido expulsado');
  end if;

  if v_room.status = 'lobby' then
    if v_player.last_seen_at < v_now - interval '10 minutes' then
      return game_private.fail('PLAYER_EXPIRED', 'Vuelve a entrar en la sala');
    end if;
  elsif not exists (
    select 1 from public.games g join public.game_players gp on gp.game_id = g.id
      where g.room_id = v_room.id and g.is_current and gp.user_id = v_uid and gp.player_id = v_player.id
  ) and not exists (select 1 from game_private.quiz_matches m join game_private.quiz_participants p on p.match_id=m.id where m.room_id=v_room.id and p.player_id=v_player.id and ((v_room.status='playing' and m.phase<>'finished') or (v_room.status='finished' and m.phase='finished'))) then
    return game_private.fail('NOT_AUTHORIZED', 'No perteneces a esta partida');
  end if;

  update public.players set last_seen_at = v_now where id = v_player.id;
  return game_private.done(jsonb_build_object('player_status', 'active', 'server_time', v_now));
exception when others then
  raise log 'Adria heartbeat_player failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo renovar la conexión');
end
$function$;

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
            )
        ))
  );
end
$function$;

create function public.leave_game_podium(p_room_id uuid, p_game_id uuid, p_close boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.rooms%rowtype;
begin
  select * into r from public.rooms
    where id=p_room_id and host_user_id=auth.uid() and host_seen_at>now()-interval '12 hours'
    for update;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  if r.active_mode='respondelo' and r.status='playing' and exists (
    select from public.games g join public.match_runs m on m.game_id=g.id
    where g.id=p_game_id and g.room_id=r.id and g.is_current and m.phase='finished'
  ) and (jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))=0 or exists (
    select from game_private.podium_tiebreaks where game_id=p_game_id and phase='resolved'
  )) then
    perform game_private.archive_finished_match(p_game_id);
    update public.games set is_current=false where id=p_game_id;
  elsif r.active_mode='adivinalo' and r.status='finished' and exists (
    select from game_private.quiz_matches m where m.room_id=r.id and m.phase='finished' and m.id=p_game_id
    and m.id=(select q.id from game_private.quiz_matches q where q.room_id=r.id order by q.created_at desc,q.id desc limit 1)
  ) then
    null;
  else
    return game_private.fail('INVALID_PHASE','La partida aún no ha terminado');
  end if;
  update public.rooms set status=case when p_close then 'closed' else 'lobby' end,
    closed_at=case when p_close then clock_timestamp() else null end,updated_at=clock_timestamp()
    where id=r.id;
  return game_private.done(jsonb_build_object('closed',p_close));
end $$;

create function public.respondelo_room_championship(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not exists(select from public.rooms where id=p_room_id and host_user_id=auth.uid()) then
    return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión');
  end if;
  return game_private.done(jsonb_build_object('ranking',(
    select coalesce(jsonb_agg(to_jsonb(ranked) order by rank,player_id),'[]') from (
      select player_id,sum(points) as points,rank() over(order by sum(points) desc) as rank
      from game_private.completed_match_scores s
      join game_private.completed_matches m using(game_id)
      where m.room_id=p_room_id group by player_id
    ) ranked
  )));
end $$;

revoke all on function public.leave_game_podium(uuid,uuid,boolean),public.respondelo_room_championship(uuid) from public,anon,authenticated;
grant execute on function public.leave_game_podium(uuid,uuid,boolean),public.respondelo_room_championship(uuid) to authenticated;

CREATE OR REPLACE FUNCTION game_private.quiz_state_before_active_mode(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; host boolean; pid uuid; q public.quiz_questions%rowtype; sol jsonb; shown boolean; result jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select exists(select 1 from public.rooms where id=p_room_id and host_user_id=auth.uid()) into host;
 select id into pid from public.players where room_id=p_room_id and user_id=auth.uid() and status='active' limit 1;
 if not host and pid is null then raise exception 'ROOM_ACCESS_DENIED'; end if;
 select * into m from game_private.quiz_matches where room_id=p_room_id and exists(select 1 from public.rooms r where r.id=p_room_id and ((r.status='playing' and phase<>'finished') or (r.status='finished' and phase='finished'))) order by created_at desc limit 1;
 if not found then return null; end if;
 if not host and not exists(select 1 from game_private.quiz_participants where match_id=m.id and player_id=pid) then return null; end if;
 shown:=m.phase in ('reveal','round_result','finished');
 if m.phase<>'round_intro' then
 select x.* into q from public.quiz_questions x join game_private.quiz_schedule s on s.question_id=x.id where s.match_id=m.id and s.position=m.question_number;
 if shown then select solution into sol from game_private.quiz_answers where question_id=q.id; end if;
 end if;
 select jsonb_build_object('id',m.id,'me',pid,'phase',m.phase,'position',m.question_number,'round',(m.question_number-1)/5+1,'deadline',m.phase_deadline,'server_now',clock_timestamp(),'question',case when q.id is null then null else jsonb_build_object('type',q.type,'category',q.category,'prompt',case when host then q.prompt else null end,'options',case when host then to_jsonb(q.options) else null end,'unit',q.unit,'solution',sol) end,'players',coalesce((select jsonb_agg(jsonb_build_object('id',p.player_id,'name',u.display_name,'character_id',u.character_id,'accessory_id',u.accessory_id,'points',p.points,'streak',p.streak,'answered',a.player_id is not null,'response',case when shown or p.player_id=pid then a.response else null end,'correct',case when shown then a.correct else null end,'awarded_points',case when shown then a.awarded_points else null end) order by p.points desc,p.player_id) from game_private.quiz_participants p join public.players u on u.id=p.player_id left join game_private.quiz_responses a on a.match_id=p.match_id and a.player_id=p.player_id and a.position=m.question_number where p.match_id=m.id and (host or shown or p.player_id=pid)),'[]'::jsonb)) into result;
 if m.phase='finished' then
 result:=result||jsonb_build_object('championship',coalesce((select jsonb_agg(to_jsonb(t) order by t.points desc,t.player_id) from (select p.player_id,u.display_name,u.character_id,sum(p.points) as points,count(*) as matches from game_private.quiz_participants p join game_private.quiz_matches qm on qm.id=p.match_id join public.players u on u.id=p.player_id where qm.room_id=p_room_id and qm.phase='finished' group by p.player_id,u.display_name,u.character_id) t),'[]'::jsonb));
 end if;
 return result;
end; $function$;
