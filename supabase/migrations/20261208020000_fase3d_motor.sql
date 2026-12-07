-- Motor 3D. Aplicar después de aforo libre, 3C y la ampliación de catálogo 3D.
alter table public.games drop constraint games_status_check,
  add constraint games_status_check check (status in (
    'starting','answering','answer_demo_closed','voting','vote_demo_revealed','match_playing'
  ));
alter table public.duels drop constraint duels_answer_turn_check,
  add constraint duels_answer_turn_check check (answer_turn between 1 and 4),
  alter column duel_order type bigint,
  alter column batch_order type bigint;

create table public.match_runs (
  game_id uuid primary key references public.games(id) on delete cascade,
  phase text not null check (phase in ('answering','voting','reveal','round_result','finished')),
  step bigint not null check (step >= 1),
  pause_remaining interval check (pause_remaining >= interval '0 seconds')
);
alter table public.match_runs enable row level security;
revoke all on public.match_runs from public, anon, authenticated;

-- Entrada: posiciones de 1 a n en el orden de partida. En grupos impares,
-- dos turnos dejan un descanso a dos jugadores distintos. Se enfrentan
-- en el cuarto turno; solo el tercer descanso juega contra La casa.
create function game_private.match_pairings(p_size bigint, p_round integer)
returns table (turn_no smallint, position_a bigint, position_b bigint)
language plpgsql immutable set search_path = ''
as $$
declare
  v_turn integer;
  v_order bigint[];
  v_index bigint;
  v_bye bigint;
  v_house bigint := p_round;
  v_rest_a bigint := p_round % p_size + 1;
  v_rest_b bigint := (p_round + 1) % p_size + 1;
begin
  if p_size = 1 then
    for v_turn in 1..3 loop
      return query select v_turn::smallint, 1::bigint, null::bigint;
    end loop;
    return;
  end if;

  for v_turn in 1..3 loop
    v_bye := case when p_size % 2 = 0 then null
      when v_turn = 1 then v_rest_a when v_turn = 2 then v_rest_b else v_house end;
    select array_agg(i order by (i + p_round + v_turn - 3) % p_size)
      into v_order from generate_series(1::bigint,p_size) i where i is distinct from v_bye;
    v_index := 1;
    while v_index <= cardinality(v_order) loop
      return query select v_turn::smallint, v_order[v_index], v_order[v_index+1];
      v_index := v_index + 2;
    end loop;
    if v_turn = 3 and v_bye is not null then
      return query select 3::smallint, v_bye, null::bigint;
    end if;
  end loop;
  if p_size % 2 = 1 then
    return query select 4::smallint, v_rest_a, v_rest_b;
  end if;
end
$$;

-- Resultado puro. «La casa» se representa por la opción sin identidad humana.
create function game_private.match_score(
  p_present_a boolean, p_present_b boolean, p_votes_a bigint, p_votes_b bigint,
  p_human_a boolean, p_human_b boolean, p_round smallint
) returns table (outcome text, winner text, points_a integer, points_b integer)
language sql immutable set search_path = ''
as $$
  with result as (
    select case
      when not p_present_a and not p_present_b then 'no_answers'
      when p_present_a <> p_present_b then 'forfeit'
      when p_votes_a + p_votes_b = 0 then 'no_votes'
      when p_votes_a = p_votes_b then 'tie'
      else 'winner'
    end as outcome,
    case
      when p_present_a <> p_present_b then case when p_present_a then 'A' else 'B' end
      when p_present_a and p_present_b and p_votes_a <> p_votes_b then case when p_votes_a > p_votes_b then 'A' else 'B' end
    end as winner
  )
  select outcome, winner,
    (case when not p_human_a then 0 when winner='A' then 1000 when outcome='tie' then 500 else 0 end)
      * case when p_round=3 then 2 else 1 end,
    (case when not p_human_b then 0 when winner='B' then 1000 when outcome='tie' then 500 else 0 end)
      * case when p_round=3 then 2 else 1 end
  from result
$$;

-- Carga todo el calendario dentro del mismo bloqueo de sala utilizado por las RPC.
-- Las marcas iniciales de duels son privadas. La RPC de entrada solo acepta
-- la ronda y ventana activas del motor, con games.phase_deadline como reloj.
create function game_private.match_schedule(p_game_id uuid, p_now timestamptz)
returns boolean language plpgsql set search_path = ''
as $$
declare
  v_size bigint;
  v_house_needed bigint;
  v_total bigint;
  v_rows bigint;
begin
  select count(*) into v_size from public.game_players where game_id=p_game_id;
  if v_size=0 then return false; end if;
  v_house_needed := case when v_size=1 then 9 when v_size%2=1 then 3 else 0 end;
  v_total := (9*v_size+v_house_needed)/2;
  if (select count(*) from public.questions where published and answer_type='free_text') < v_total
    or (select count(*) from public.questions where published and answer_type='free_text' and house_answer is not null) < v_house_needed
  then return false; end if;

  with schedule as (
    select r::smallint as round_no, p.*,
      row_number() over (partition by (p.position_b is null) order by r,p.turn_no,p.position_a) as category_no,
      (row_number() over (partition by r order by p.turn_no,p.position_a)-1)/3+1 as batch_no
    from generate_series(1,3) r
    cross join lateral game_private.match_pairings(v_size,r) p
  ), roster as (
    select player_id,row_number() over(order by seat_number) as position
    from public.game_players where game_id=p_game_id
  ), house as (
    select q.*, row_number() over(order by slug) as n
    from (select * from public.questions where published and answer_type='free_text' and house_answer is not null
      order by slug limit v_house_needed) q
  ), ordinary as (
    select q.*, row_number() over(order by slug) as n from public.questions q
    where q.published and q.answer_type='free_text' and not exists(select 1 from house where id=q.id)
  )
  insert into public.duels(game_id, question_id, round_number, answer_turn, duel_order, batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,coalesce(h.id,o.id),s.round_no,s.turn_no,s.position_a,s.batch_no,
    a.player_id,b.player_id,coalesce(h.prompt,o.prompt),h.house_answer,'answering',p_now,p_now+interval '45 seconds'
  from schedule s
  join roster a on a.position=s.position_a
  left join roster b on b.position=s.position_b
  left join house h on s.position_b is null and h.n=s.category_no
  left join ordinary o on s.position_b is not null and o.n=s.category_no;
  get diagnostics v_rows = row_count;
  if v_rows <> v_total then raise exception 'Incomplete match schedule'; end if;
  return true;
end
$$;

create function game_private.open_match_batch(p_game_id uuid, p_round smallint, p_batch bigint, p_now timestamptz)
returns boolean language plpgsql set search_path = ''
as $$
declare v_open boolean;
begin
  with inserted as (
    insert into public.duel_voting (duel_id,swapped,opened_at,deadline,revealed_at,outcome,winner,points_a,points_b)
    select d.id, x.swapped, p_now,
      case when x.can_vote then p_now+interval '45 seconds' end,
      case when not x.can_vote then p_now end,
      case when not x.can_vote then score.outcome end,
      case when not x.can_vote then score.winner end,
      case when not x.can_vote then score.points_a else 0 end,
      case when not x.can_vote then score.points_b else 0 end
    from public.duels d
    left join public.answers a on a.duel_id=d.id and a.player_id=d.player_a_id
    left join public.answers b on b.duel_id=d.id and b.player_id=d.player_b_id
    cross join lateral (
      select random()<0.5 as swapped,
        a.duel_id is not null and (b.duel_id is not null or d.house_answer_snapshot is not null)
        and exists(select 1 from public.game_players gp join public.players p on p.id=gp.player_id
          where gp.game_id=d.game_id and p.status='active'
            and gp.player_id<>d.player_a_id and gp.player_id is distinct from d.player_b_id) as can_vote
    ) x
    cross join lateral game_private.match_score(
      case when x.swapped then b.duel_id is not null or d.house_answer_snapshot is not null else a.duel_id is not null end,
      case when x.swapped then a.duel_id is not null else b.duel_id is not null or d.house_answer_snapshot is not null end,
      0,0,not x.swapped or d.player_b_id is not null,x.swapped or d.player_b_id is not null,d.round_number
    ) score
    where d.game_id=p_game_id and d.round_number=p_round and d.batch_order=p_batch
    returning deadline
  )
  select coalesce(bool_or(deadline is not null),false) into v_open from inserted;
  return v_open;
end
$$;

create function game_private.reveal_match_batch(p_game_id uuid,p_round smallint,p_batch bigint,p_now timestamptz)
returns void language sql set search_path = ''
as $$
  with tally as (
    select d.id,d.round_number,d.player_b_id,v.swapped,
      count(dv.choice) filter(where dv.choice='A') as a,count(dv.choice) filter(where dv.choice='B') as b
    from public.duels d join public.duel_voting v on v.duel_id=d.id
    left join public.duel_votes dv on dv.duel_id=d.id
    where d.game_id=p_game_id and d.round_number=p_round and d.batch_order=p_batch and v.outcome is null
    group by d.id,v.swapped
  ), scored as (
    select t.*,s.outcome,s.winner,s.points_a,s.points_b
    from tally t cross join lateral game_private.match_score(true,true,t.a,t.b,
      not t.swapped or t.player_b_id is not null,t.swapped or t.player_b_id is not null,t.round_number) s
  )
  update public.duel_voting v set revealed_at=p_now,outcome=s.outcome,winner=s.winner,
    votes_a=s.a,votes_b=s.b,points_a=s.points_a,points_b=s.points_b
  from scored s where v.duel_id=s.id and v.outcome is null
$$;

-- Solo el anfitrión manda. Cada cambio incrementa la versión; una solicitud
-- repetida con la misma versión devuelve el estado actual sin repetir efectos.
create function public.match_command(p_game_id uuid, p_action text, p_version integer)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game record;
  v_run record;
  v_now timestamptz;
  v_timed boolean;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  select * into v_game from public.games where id=p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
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
    if not game_private.match_schedule(p_game_id,v_now) then
      return game_private.fail('NO_QUESTIONS_AVAILABLE','El catálogo no alcanza para este grupo');
    end if;
    insert into public.match_runs(game_id,phase,step) values(p_game_id,'answering',1) returning * into v_run;
    v_game.status := 'match_playing';
    v_game.phase_deadline := clock_timestamp()+interval '45 seconds';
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
          and d.batch_order=v_run.step and v.outcome is null;
    end if;
  elsif p_action='advance' then
    if v_run.pause_remaining is not null then return game_private.fail('MATCH_PAUSED','Reanuda la partida primero'); end if;
    if v_game.phase_deadline is not null and v_now<v_game.phase_deadline then
      return game_private.fail('DEADLINE_NOT_REACHED','La fase sigue abierta');
    end if;
    case v_run.phase
      when 'answering' then
        update public.duels set status='closed',closed_at=v_now
          where game_id=p_game_id and round_number=v_game.round_number and answer_turn=v_run.step;
        if exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and answer_turn=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_game.phase_deadline := v_now+interval '45 seconds';
        else
          v_run.step := 1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,1,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
        end if;
      when 'voting' then
        perform game_private.reveal_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
        v_run.phase := 'reveal';
        v_game.phase_deadline := null;
      when 'reveal' then
        if exists(select 1 from public.duels where game_id=p_game_id
          and round_number=v_game.round_number and batch_order=v_run.step+1) then
          v_run.step := v_run.step+1;
          v_timed := game_private.open_match_batch(p_game_id,v_game.round_number,v_run.step,v_now);
          v_run.phase := case when v_timed then 'voting' else 'reveal' end;
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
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
          v_game.phase_deadline := v_now+interval '45 seconds';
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
  update public.match_runs set phase=v_run.phase,step=v_run.step,pause_remaining=v_run.pause_remaining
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
$$;

-- Entradas del motor. El UID se deriva de la sesión y nunca del cliente.
create function public.match_submit(p_duel_id uuid,p_kind text,p_value text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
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
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    join public.duels d on d.game_id=g.id
    where d.id=p_duel_id and exists (
      select 1 from public.game_players gp join public.players p on p.id=gp.player_id
        where gp.game_id=g.id and gp.user_id=v_uid and p.status='active'
    ) for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  select * into v_game from public.games where room_id=v_room.id for update;
  select * into v_run from public.match_runs where game_id=v_game.id;
  select * into v_duel from public.duels where id=p_duel_id and game_id=v_game.id;
  select gp.player_id into v_player from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=v_game.id and gp.user_id=v_uid and p.status='active';
  if not found or v_room.host_user_id=v_uid then return game_private.fail('NOT_AUTHORIZED','Acceso denegado'); end if;
  v_now := clock_timestamp();
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  if v_duel.id is null or v_run.game_id is null then return game_private.fail('INVALID_PHASE','Duelo no disponible'); end if;

  v_is_author := v_player=v_duel.player_a_id or v_player is not distinct from v_duel.player_b_id;
  if p_kind='answer' then
    if not v_is_author then return game_private.fail('NOT_AUTHORIZED','Pregunta ajena'); end if;
    v_value := regexp_replace(p_value,'^[[:space:]]+|[[:space:]]+$','','g');
    if v_value is null or char_length(v_value) not between 1 and 200 then
      return game_private.fail('INVALID_ANSWER','Escribe entre 1 y 200 caracteres');
    end if;
    select answer_text into v_prior from public.answers where duel_id=p_duel_id and player_id=v_player;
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
    insert into public.answers(duel_id,player_id,answer_text,submitted_at) values(p_duel_id,v_player,v_value,v_now);
  elsif p_kind='vote' and v_run.phase='voting' and v_duel.batch_order=v_run.step then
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
$$;

-- Conserva el contrato del piloto para clientes actuales y elimina su
-- proyección de respuestas/votos cuando se eligió el motor completo.
alter function public.get_game_view(text) set schema game_private;
alter function game_private.get_game_view(text) rename to get_pilot_game_view_to_3c;
revoke all on function game_private.get_pilot_game_view_to_3c(text) from public, anon, authenticated;

create function public.get_game_view(p_code text)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select case when v#>>'{data,game,status}'='match_playing' then
    jsonb_set(v,'{data}',(v->'data')-'answer_demo'-'voting_demo')
    else v end
  from (select game_private.get_pilot_game_view_to_3c(p_code) as v) snapshot
$$;

create function game_private.match_ranking(p_game_id uuid,p_round smallint)
returns jsonb language sql stable set search_path = ''
as $$
  with scores as (
    select d.player_a_id as player_id,case when v.swapped then v.points_b else v.points_a end as points
    from public.duels d join public.duel_voting v on v.duel_id=d.id
    where d.game_id=p_game_id and d.round_number<=p_round and v.outcome is not null
    union all
    select d.player_b_id,case when v.swapped then v.points_a else v.points_b end
    from public.duels d join public.duel_voting v on v.duel_id=d.id
    where d.game_id=p_game_id and d.round_number<=p_round and d.player_b_id is not null and v.outcome is not null
  ), aggregated as (
    select player_id,sum(points) as points from scores group by player_id
  ), totals as (
    select gp.player_id,gp.display_name,gp.avatar_id,gp.seat_number,coalesce(a.points,0) as points
    from public.game_players gp left join aggregated a on a.player_id=gp.player_id
    where gp.game_id=p_game_id
  ), ranked as (
    select *,rank() over(order by points desc) as position from totals
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',player_id,'display_name',display_name,'avatar_id',avatar_id,'points',points,'rank',position
  ) order by position,seat_number),'[]'::jsonb) from ranked
$$;

-- Proyección de lectura para TV y mandos. Hasta tres duelos, ningún voto
-- individual ajeno y ninguna autoría mientras haya votación en la tanda.
create function public.get_match_view(p_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_base jsonb := public.get_game_view(p_code);
  v_game_id uuid;
  v_round smallint;
  v_run public.match_runs%rowtype;
  v_me uuid;
  v_host boolean;
  v_payload jsonb;
  v_items jsonb;
begin
  if v_base->>'ok' is distinct from 'true' then return v_base; end if;
  v_game_id := (v_base#>>'{data,game,id}')::uuid;
  v_round := (v_base#>>'{data,game,round_number}')::smallint;
  v_me := (v_base#>>'{data,me,player_id}')::uuid;
  v_host := v_base#>>'{data,role}'='host';
  select * into v_run from public.match_runs where game_id=v_game_id;
  if not found then return game_private.fail('INVALID_PHASE','El motor de partida no está iniciado'); end if;

  v_payload := jsonb_build_object('phase',v_run.phase,'step',v_run.step,
    'paused',v_run.pause_remaining is not null,
    'remaining_ms',extract(epoch from v_run.pause_remaining)*1000,
    'server_time',statement_timestamp());

  if v_run.phase='answering' then
    if v_host then
      select jsonb_build_object('submitted',(
        select count(*) from public.answers a join public.duels d on d.id=a.duel_id
        where d.game_id=v_game_id and d.round_number=v_round and d.answer_turn=v_run.step
      ),'expected',(
        select coalesce(sum(case when player_b_id is null then 1 else 2 end),0)
        from public.duels where game_id=v_game_id and round_number=v_round and answer_turn=v_run.step
      )) into v_items;
      v_payload := v_payload || jsonb_build_object('progress',v_items);
    else
      select jsonb_build_object('duel_id',d.id,'question',d.prompt_snapshot,'submitted',a.duel_id is not null)
        into v_items from public.duels d left join public.answers a on a.duel_id=d.id and a.player_id=v_me
        where d.game_id=v_game_id and d.round_number=v_round and d.answer_turn=v_run.step
          and v_me in (d.player_a_id,d.player_b_id);
      v_payload := v_payload || jsonb_build_object('my_question',v_items);
    end if;
  elsif v_run.phase in ('voting','reveal') then
    select coalesce(jsonb_agg(jsonb_build_object(
      'duel_id',d.id,'question',d.prompt_snapshot,'options',options.items,
      'can_vote',not v_host and v_run.phase='voting' and v.outcome is null
        and v_me is distinct from d.player_a_id and v_me is distinct from d.player_b_id,
      'my_vote',mine.choice
    ) || case when v_run.phase='reveal' then jsonb_build_object('outcome',v.outcome,'winner',v.winner)
      else '{}'::jsonb end order by d.answer_turn,d.duel_order),'[]'::jsonb)
    into v_items
    from public.duels d join public.duel_voting v on v.duel_id=d.id
    left join public.duel_votes mine on mine.duel_id=d.id and mine.voter_player_id=v_me
    cross join lateral (
      select jsonb_agg(jsonb_build_object('option',o.label,'text',
        case when o.player_id is null then d.house_answer_snapshot else a.answer_text end
      ) || case when v_run.phase='reveal' then jsonb_build_object(
        'author_name',coalesce(gp.display_name,'La casa'),'is_house',o.player_id is null,
        'votes',case o.label when 'A' then v.votes_a else v.votes_b end,
        'points',case o.label when 'A' then v.points_a else v.points_b end
      ) else '{}'::jsonb end order by o.label) as items
      from (values
        ('A',case when v.swapped then d.player_b_id else d.player_a_id end),
        ('B',case when v.swapped then d.player_a_id else d.player_b_id end)
      ) o(label,player_id)
      left join public.game_players gp on gp.game_id=d.game_id and gp.player_id=o.player_id
      left join public.answers a on a.duel_id=d.id and a.player_id=o.player_id
    ) options
    where d.game_id=v_game_id and d.round_number=v_round and d.batch_order=v_run.step
      and (v_host or v_run.phase='reveal' or
        (v.outcome is null and v_me is distinct from d.player_a_id and v_me is distinct from d.player_b_id))
      and (v_run.phase='reveal' or v.outcome is null);
    v_payload := v_payload || jsonb_build_object('duels',v_items);
  elsif v_run.phase in ('round_result','finished') then
    v_payload := v_payload || jsonb_build_object('ranking',game_private.match_ranking(v_game_id,v_round));
  end if;
  return game_private.done((v_base->'data') || jsonb_build_object('match',v_payload));
exception when others then
  raise log 'Adria get_match_view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar la partida');
end
$$;

revoke all on function game_private.match_pairings(bigint,integer),
  game_private.match_score(boolean,boolean,bigint,bigint,boolean,boolean,smallint),
  game_private.match_schedule(uuid,timestamptz), game_private.open_match_batch(uuid,smallint,bigint,timestamptz),
  game_private.reveal_match_batch(uuid,smallint,bigint,timestamptz),game_private.match_ranking(uuid,smallint)
  from public, anon, authenticated;
revoke all on function public.match_command(uuid,text,integer),public.match_submit(uuid,text,text),
  public.get_game_view(text),public.get_match_view(text) from public, anon, authenticated;
grant execute on function public.match_command(uuid,text,integer),public.match_submit(uuid,text,text),
  public.get_game_view(text),public.get_match_view(text) to authenticated;
