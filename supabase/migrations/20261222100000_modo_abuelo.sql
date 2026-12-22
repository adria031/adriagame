-- Modo abuelo: cada jugador puede activarlo en su móvil (letra grande en su pantalla). Si algún jugador activo de
-- la sala lo tiene puesto, la sala da un 50 % más de tiempo para escribir, responder, dibujar y votar en los cuatro
-- juegos (también dentro de La Gran Fiesta). Las revelaciones, intros y marcadores no cambian.
-- El tiempo extra se decide en el servidor cada vez que se abre una fase; el móvil solo dice si lo quiere.

create table game_private.slow_players (
  player_id uuid primary key references public.players(id) on delete cascade,
  room_id uuid not null references public.rooms(id) on delete cascade,
  created_at timestamptz not null default clock_timestamp()
);
create index slow_players_room on game_private.slow_players(room_id);
alter table game_private.slow_players enable row level security;
revoke all on game_private.slow_players from public, anon, authenticated;

create or replace function game_private.room_time_factor(p_room uuid)
returns float8 language sql stable set search_path to '' as $function$
  select case when exists(select from game_private.slow_players s join public.players p on p.id = s.player_id
    where s.room_id = p_room and p.status = 'active') then 1.5 else 1.0 end::float8
$function$;

create or replace function game_private.scale_timings(p_timings jsonb, p_keys text[], p_factor float8)
returns jsonb language sql immutable set search_path to '' as $function$
  select p_timings || coalesce((select jsonb_object_agg(k, round(((p_timings->>k)::float8 * p_factor)::numeric, 1))
    from unnest(p_keys) k where p_timings ? k), '{}'::jsonb)
$function$;
revoke all on function game_private.room_time_factor(uuid), game_private.scale_timings(jsonb, text[], float8) from public, anon, authenticated;

-- Desde el móvil: activa o quita el modo abuelo de este jugador (en la sala de espera o durante la partida).
create or replace function public.set_slow_mode(p_room_id uuid, p_on boolean)
returns boolean language plpgsql security definer set search_path to '' as $function$
declare player uuid;
begin
  select p.id into player from public.players p join public.rooms r on r.id = p.room_id
  where r.id = p_room_id and p.user_id = auth.uid() and p.status = 'active'
    and r.status in ('lobby', 'playing') and r.host_seen_at > now() - interval '12 hours';
  if player is null then raise exception 'SLOW_MODE_ACCESS_DENIED'; end if;
  if coalesce(p_on, false) then
    insert into game_private.slow_players(player_id, room_id) values (player, p_room_id) on conflict (player_id) do nothing;
  else
    delete from game_private.slow_players where player_id = player;
  end if;
  return coalesce(p_on, false);
end $function$;

-- Para la tele y los móviles de la sala: si hay tiempo extra y quién lo ha pedido.
create or replace function public.room_slow_mode(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
  if not exists(select from public.rooms r where r.id = p_room_id and (r.host_user_id = auth.uid()
      or exists(select from public.players p where p.room_id = r.id and p.user_id = auth.uid() and p.status = 'active'))) then
    raise exception 'SLOW_MODE_ACCESS_DENIED';
  end if;
  return jsonb_build_object('factor', game_private.room_time_factor(p_room_id),
    'players', coalesce((select jsonb_agg(p.display_name order by s.created_at) from game_private.slow_players s
      join public.players p on p.id = s.player_id where s.room_id = p_room_id and p.status = 'active'), '[]'::jsonb));
end $function$;
revoke all on function public.set_slow_mode(uuid, boolean), public.room_slow_mode(uuid) from public, anon;
grant execute on function public.set_slow_mode(uuid, boolean), public.room_slow_mode(uuid) to authenticated;

-- Los motores cogen el factor al abrir cada fase de escribir, responder, dibujar o votar.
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
    v_game.phase_deadline := clock_timestamp()+interval '90 seconds' * game_private.room_time_factor(v_room.id);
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
          v_game.phase_deadline := v_now+interval '90 seconds' * game_private.room_time_factor(v_room.id);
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
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' * game_private.room_time_factor(v_room.id) end;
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
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' * game_private.room_time_factor(v_room.id) end;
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
          v_game.phase_deadline := case when v_timed then v_now+interval '25 seconds' * game_private.room_time_factor(v_room.id) end;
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
          v_game.phase_deadline := v_now+interval '90 seconds' * game_private.room_time_factor(v_room.id);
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

CREATE OR REPLACE FUNCTION game_private.match_schedule(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
  ), house as materialized (
    select q.*, row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as n
    from (select * from public.questions q where published and answer_type='free_text' and house_answer is not null
      order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random() limit v_house_needed) q
  ), ordinary as (
    select q.*, row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as n from public.questions q
    where q.published and q.answer_type='free_text' and not exists(select 1 from house where id=q.id)
  )
  insert into public.duels(game_id, question_id, round_number, answer_turn, duel_order, batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,coalesce(h.id,o.id),s.round_no,s.turn_no,s.position_a,s.batch_no,
    a.player_id,b.player_id,coalesce(h.prompt,o.prompt),h.house_answer,'answering',p_now,p_now+interval '90 seconds' * game_private.room_time_factor((select g.room_id from public.games g where g.id=p_game_id))
  from schedule s
  join roster a on a.position=s.position_a
  left join roster b on b.position=s.position_b
  left join house h on s.position_b is null and h.n=s.category_no
  left join ordinary o on s.position_b is not null and o.n=s.category_no;
  get diagnostics v_rows = row_count;
  if v_rows <> v_total then raise exception 'Incomplete match schedule'; end if;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.contest_schedule(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  n integer;
  ordinary_needed integer;
  final_needed integer;
  house_ordinary integer;
  house_final integer;
begin
  select count(*) into n from public.game_players where game_id=p_game_id;
  if n=0 then return false; end if;
  ordinary_needed := case when n=1 then 4 else 2*n end;
  final_needed := (n+1)/2;
  house_ordinary := case when n=1 then 4 else 0 end;
  house_final := n%2;
  if (select count(*) from public.questions where published and answer_type='free_text')<ordinary_needed
    or (select count(*) from public.questions where published and answer_type='free_text' and house_answer is not null)<house_ordinary
    or (select count(*) from public.questions where published and answer_type='final_triple')<final_needed
    or (select count(*) from public.questions where published and answer_type='final_triple' and house_answer is not null
      and house_lines is not null)<house_final
  then return false; end if;

  with ring as (
    select r as round_no,
      case when n=1 then i when n%2=1 and i=n then 3 else 1+(i-1)%2 end as turn_no,
      i as pair_no,
      case when n=1 then 1 else 1+(i+r-2)%n end as a,
      case when n=1 then null else 1+(i+r-1)%n end as b
      from generate_series(1,2) r cross join generate_series(1,case when n=1 then 2 else n end) i
    union all
    select 3,1,i,null::integer,null::integer
      from generate_series(0,(n-1)/2) i
  ), final_pairs as (
    -- In the final, successive pairs use a single rotation, with one house
    -- opponent if the number of humans is odd.
    select round_no,turn_no,pair_no,
      case when round_no=3 then 1+(2*pair_no+2)%n else a end as a,
      case when round_no=3 then
        case when 2*pair_no+2<=n then 1+(2*pair_no+3)%n end
      else b end as b
    from ring
  ), numbered as (
    select *,row_number() over(partition by round_no order by turn_no,pair_no) as round_slot,
      row_number() over(partition by round_no=3,b is null order by round_no,turn_no,pair_no) as category_slot
    from final_pairs
  ), reserve as materialized (
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='free_text' and house_answer is not null order by nslot limit house_ordinary)
    union all
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='final_triple' and house_answer is not null and house_lines is not null order by nslot limit house_final)
  ), normal as (
    select q.*,row_number() over(partition by answer_type order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot
    from public.questions q where published and not exists(select 1 from reserve h where h.id=q.id)
  ), catalog as (
    select id,prompt,house_answer,house_lines,answer_type,nslot,true as house from reserve
    union all select id,prompt,house_answer,house_lines,answer_type,nslot,false from normal
  ), roster as (
    select player_id,row_number() over(order by seat_number) as pos from public.game_players where game_id=p_game_id
  )
  insert into public.duels(game_id,question_id,round_number,answer_turn,duel_order,batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,house_lines_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,q.id,s.round_no,s.turn_no,s.pair_no+1,(s.round_slot-1)/3+1,
    a.player_id,b.player_id,q.prompt,case when q.house then q.house_answer end,
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '90 seconds' * game_private.room_time_factor((select g.room_id from public.games g where g.id=p_game_id))
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.open_match_batch(p_game_id uuid, p_round smallint, p_batch bigint, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_open boolean;
begin
  with inserted as (
    insert into public.duel_voting (duel_id,swapped,opened_at,deadline,revealed_at,outcome,winner,points_a,points_b)
    select d.id, x.swapped, p_now,
      case when x.can_vote then p_now+interval '25 seconds' * game_private.room_time_factor((select g.room_id from public.games g where g.id=p_game_id)) end,
      case when not x.can_vote then p_now end,
      case when not x.can_vote then score.outcome end,
      case when not x.can_vote then score.winner end,
      case when not x.can_vote then score.points_a * (case when run.contest then d.round_number else 1 end) else 0 end,
      case when not x.can_vote then score.points_b * (case when run.contest then d.round_number else 1 end) else 0 end
    from public.duels d
    join public.match_runs run on run.game_id=d.game_id
    left join public.answers a on a.duel_id=d.id and a.player_id=d.player_a_id
    left join public.answers b on b.duel_id=d.id and b.player_id=d.player_b_id
    cross join lateral (
      select case when run.sequential then run.active_swapped else random()<0.5 end as swapped,
        a.duel_id is not null and (b.duel_id is not null or d.house_answer_snapshot is not null)
        and exists(select 1 from public.game_players gp join public.players p on p.id=gp.player_id
          where gp.game_id=d.game_id and p.status='active'
            and gp.player_id<>d.player_a_id and gp.player_id is distinct from d.player_b_id) as can_vote
    ) x
    cross join lateral game_private.match_score(
      case when x.swapped then b.duel_id is not null or d.house_answer_snapshot is not null else a.duel_id is not null end,
      case when x.swapped then a.duel_id is not null else b.duel_id is not null or d.house_answer_snapshot is not null end,
      0,0,not x.swapped or d.player_b_id is not null,x.swapped or d.player_b_id is not null,
      case when run.contest then 1::smallint else d.round_number end
    ) score
    where d.game_id=p_game_id and d.round_number=p_round and d.batch_order=p_batch
      and (not run.sequential or d.id=run.active_duel_id)
    returning deadline
  )
  select coalesce(bool_or(deadline is not null),false) into v_open from inserted;
  return v_open;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.lie_launch(p_room uuid, p_roster uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare new_match uuid; roster integer := cardinality(p_roster); timings jsonb := game_private.lie_default_timings();
  groups integer; rounds constant integer := 2; total integer;
begin
  if roster < 3 or (select count(distinct id) from unnest(p_roster) id) <> roster
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> roster then
    raise exception 'LIE_INVALID_CONFIGURATION';
  end if;
  groups := game_private.lie_group_count(roster);
  total := groups * rounds;
  timings := game_private.scale_timings(timings, array['write','vote'], game_private.room_time_factor(p_room));
  insert into game_private.lie_matches(room_id, phase, deadline, timings, fiesta_stage, question_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage, total, rounds)
  returning id into new_match;
  insert into game_private.lie_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);
  insert into game_private.lie_rounds(match_id, number, round, authors, question_id, prompt, answer, accepted, house_lies)
  select new_match, chosen.n::smallint, ((chosen.n - 1) / groups + 1)::smallint,
    -- Cada ronda se baraja de nuevo: los grupos cambian de una ronda a otra.
    (select array_agg(g.id order by g.k) from (
      select x.id, row_number() over (order by md5(x.id::text || new_match::text || ((chosen.n - 1) / groups)::text)) as k
      from unnest(p_roster) x(id)) g where (g.k - 1) % groups = (chosen.n - 1) % groups),
    chosen.id, chosen.prompt, chosen.answer, chosen.accepted, chosen.house_lies
  from (
    select q.*, row_number() over (order by used, r) as n from (
      select q.*, random() as r, exists(select from game_private.lie_rounds lr join game_private.lie_matches lm on lm.id = lr.match_id
        where lm.room_id = p_room and lr.question_id = q.id) as used
      from game_private.lie_questions q where q.active
    ) q order by used, r limit total
  ) chosen;
  if (select count(*) from game_private.lie_rounds where match_id = new_match) < total then
    raise exception 'LIE_NOT_ENOUGH_QUESTIONS';
  end if;
  update public.rooms set active_mode = 'mentiroso', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

CREATE OR REPLACE FUNCTION game_private.sketch_launch(p_room uuid, p_roster uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare new_match uuid; n integer := cardinality(p_roster); timings jsonb := game_private.sketch_default_timings();
  per_round integer; rounds constant integer := 2;
begin
  if n < 3 or (select count(distinct id) from unnest(p_roster) id) <> n
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> n then
    raise exception 'SKETCH_INVALID_CONFIGURATION';
  end if;
  per_round := (n + 1) / 2;
  timings := game_private.scale_timings(timings, array['draw','draw_double','vote'], game_private.room_time_factor(p_room));
  insert into game_private.sketch_matches(room_id, phase, deadline, timings, fiesta_stage, duel_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage,
    per_round * rounds, rounds)
  returning id into new_match;
  insert into game_private.sketch_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);

  with shuffled as (
    select r.round, x.id, row_number() over (partition by r.round order by md5(x.id::text || new_match::text || r.round::text)) as k
    from generate_series(1, rounds) r(round) cross join unnest(p_roster) x(id)
  ), pairs as (
    select a.round, (a.k + 1) / 2 as pair, a.id as player_a,
      coalesce(b.id, (select f.id from shuffled f where f.round = a.round and f.k = 1)) as player_b
    from shuffled a left join shuffled b on b.round = a.round and b.k = a.k + 1
    where a.k % 2 = 1
  ), words as (
    select i.*, row_number() over (order by used, rnd) as w from (
      select i.*, random() as rnd, exists(select from game_private.sketch_duels d join game_private.sketch_matches m on m.id = d.match_id
        where m.room_id = p_room and d.item_id = i.id) as used
      from game_private.draw_items i where i.active
    ) i
  )
  insert into game_private.sketch_duels(match_id, number, round, item_id, word, category, player_a, player_b)
  select new_match, ((p.round - 1) * per_round + p.pair)::integer, p.round, w.id, w.answer, w.category, p.player_a, p.player_b
  from pairs p join words w on w.w = (p.round - 1) * per_round + p.pair;

  if (select count(*) from game_private.sketch_duels where match_id = new_match) < per_round * rounds then
    raise exception 'SKETCH_NOT_ENOUGH_WORDS';
  end if;
  insert into game_private.sketch_drawings(match_id, number, side, player_id)
  select match_id, number, 'A', player_a from game_private.sketch_duels where match_id = new_match
  union all select match_id, number, 'B', player_b from game_private.sketch_duels where match_id = new_match;
  update public.rooms set active_mode = 'dibujalo', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

CREATE OR REPLACE FUNCTION game_private.quiz_advance(p_match_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; now_at timestamptz; next_phase text; seconds integer; next_pos integer; kind text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 now_at:=clock_timestamp(); next_pos:=m.question_number;
 if m.phase='finished' then return m.phase; end if;
 if m.phase='answering' then
 if now_at>=m.phase_deadline or (select count(*) from game_private.quiz_responses where match_id=m.id and position=m.question_number)=(select count(*) from game_private.quiz_participants where match_id=m.id) then
 perform game_private.quiz_resolve(m.id); return 'reveal'; end if;
 return m.phase; end if;
 if m.phase_deadline is null or now_at<m.phase_deadline then return m.phase; end if;
 case m.phase
 when 'round_intro' then next_phase:='question'; seconds:=3;
 when 'question' then
 select q.type into strict kind from game_private.quiz_schedule s join public.quiz_questions q on q.id=s.question_id where s.match_id=m.id and s.position=m.question_number;
 next_phase:='answering'; seconds:=round((case when kind in ('number','order') then 20 else 15 end) * game_private.room_time_factor(m.room_id))::integer;
 update game_private.quiz_schedule set opened_at=now_at,deadline=now_at+make_interval(secs=>seconds) where match_id=m.id and position=m.question_number;
 when 'reveal' then
 if m.question_number%6=0 then next_phase:='round_result'; seconds:=10;
 else next_phase:='question'; seconds:=3; next_pos:=next_pos+1; end if;
 when 'round_result' then
 if next_pos=18 then next_phase:='finished'; seconds:=0;
 else next_phase:='round_intro'; seconds:=11; next_pos:=next_pos+1; end if;
 else raise exception 'INVALID_PHASE';
 end case;
 update game_private.quiz_matches set phase=next_phase,question_number=next_pos,phase_started_at=now_at,phase_deadline=case when next_phase='finished' then null else now_at+make_interval(secs=>seconds) end where id=m.id;
 return next_phase;
end; $function$;
