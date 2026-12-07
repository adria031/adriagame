-- Ritmo de concurso. Requiere la migración de presentación secuencial.
-- Solo las partidas nuevas usan el calendario y puntuación nuevos.
alter table public.match_runs
  add column contest boolean not null default false,
  add column visible_lines integer not null default 1 check (visible_lines between 1 and 3),
  alter column contest set default true;
alter table public.questions drop constraint questions_answer_type_check,
  add constraint questions_answer_type_check check (answer_type in ('free_text','final_triple')),
  add column house_lines text[] check (house_lines is null or (answer_type='final_triple' and cardinality(house_lines)=3));
alter table public.duels add column house_lines_snapshot text[];
alter table public.answers add column lines text[] check (lines is null or cardinality(lines)=3);

create function game_private.contest_schedule(p_game_id uuid, p_now timestamptz)
returns boolean language plpgsql set search_path = ''
as $$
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
  ), reserve as (
    (select q.*,row_number() over(order by slug) as nslot from public.questions q
      where published and answer_type='free_text' and house_answer is not null order by slug limit house_ordinary)
    union all
    (select q.*,row_number() over(order by slug) as nslot from public.questions q
      where published and answer_type='final_triple' and house_answer is not null and house_lines is not null order by slug limit house_final)
  ), normal as (
    select q.*,row_number() over(partition by answer_type order by slug) as nslot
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
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '45 seconds'
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$$;

create function game_private.contest_all_answered(p_game_id uuid,p_round smallint,p_turn bigint)
returns boolean language sql stable set search_path = ''
as $$
  select exists(select 1 from public.duels d where d.game_id=p_game_id and d.round_number=p_round and d.answer_turn=p_turn)
    and not exists (
      select 1 from public.duels d cross join lateral (values(d.player_a_id),(d.player_b_id)) author(id)
      where d.game_id=p_game_id and d.round_number=p_round and d.answer_turn=p_turn and author.id is not null
        and not exists(select 1 from public.answers a where a.duel_id=d.id and a.player_id=author.id)
    )
$$;

revoke all on function game_private.contest_schedule(uuid,timestamptz),
  game_private.contest_all_answered(uuid,smallint,bigint) from public,anon,authenticated;

create or replace function game_private.open_match_batch(p_game_id uuid, p_round smallint, p_batch bigint, p_now timestamptz)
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
$$;

create or replace function game_private.reveal_match_batch(p_game_id uuid,p_round smallint,p_batch bigint,p_now timestamptz)
returns void language sql set search_path = ''
as $$
  with tally as (
    select d.id,d.round_number,d.player_b_id,v.swapped,run.sequential,run.contest,
      count(dv.choice) filter(where dv.choice='A') as a,count(dv.choice) filter(where dv.choice='B') as b
    from public.duels d join public.duel_voting v on v.duel_id=d.id
    join public.match_runs run on run.game_id=d.game_id
    left join public.duel_votes dv on dv.duel_id=d.id
    where d.game_id=p_game_id and d.round_number=p_round and d.batch_order=p_batch and v.outcome is null
      and (not run.sequential or d.id=run.active_duel_id)
    group by d.id,v.swapped,run.sequential,run.contest
  ), scored as (
    select t.*,s.outcome,s.winner,s.points_a,s.points_b
    from tally t cross join lateral game_private.match_score(true,true,t.a,t.b,
      not t.swapped or t.player_b_id is not null,t.swapped or t.player_b_id is not null,
      case when t.contest then 1::smallint else t.round_number end) s
  )
  update public.duel_voting v set revealed_at=p_now,outcome=s.outcome,winner=s.winner,
    votes_a=s.a,votes_b=s.b,points_a=s.points_a * (case when s.contest then s.round_number else 1 end),points_b=s.points_b * (case when s.contest then s.round_number else 1 end),
    -- An early close has no outstanding deadline. Keep the legacy constraint
    -- (and the original deadline for votes that ran to completion).
    deadline=case when s.sequential and v.deadline>p_now then null else v.deadline end
  from scored s where v.duel_id=s.id and v.outcome is null
$$;

create or replace function public.match_command(p_game_id uuid, p_action text, p_version integer)
returns jsonb language plpgsql security definer set search_path = ''
as $$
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
    if not game_private.contest_schedule(p_game_id,v_now) then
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
          v_game.phase_deadline := v_now+interval '45 seconds';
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
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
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
          v_game.phase_deadline := case when v_timed then v_now+interval '45 seconds' end;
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
$$;

create or replace function public.match_submit(p_duel_id uuid,p_kind text,p_value text)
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
$$;

create or replace function public.get_match_view(p_code text)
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
    'server_time',statement_timestamp(), 'contest',v_run.contest);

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
      if v_run.contest then
        v_payload := v_payload || jsonb_build_object('all_answered',game_private.contest_all_answered(v_game_id,v_round,v_run.step));
      end if;
    else
      select jsonb_build_object('duel_id',d.id,'question',d.prompt_snapshot,'submitted',a.duel_id is not null,'lines_required',case when v_run.contest and v_round=3 then 3 else 1 end)
        into v_items from public.duels d left join public.answers a on a.duel_id=d.id and a.player_id=v_me
        where d.game_id=v_game_id and d.round_number=v_round and d.answer_turn=v_run.step
          and v_me in (d.player_a_id,d.player_b_id);
      v_payload := v_payload || jsonb_build_object('my_question',v_items);
    end if;
  elsif v_run.sequential and v_run.active_duel_id is not null then
    -- Every participant sees the same presentation. Only an eligible phone
    -- receives its own vote; only the host receives the early-close signal.
    select jsonb_build_object(
      'duel_id',d.id,'question',d.prompt_snapshot,'options',options.items,
      'can_vote',not v_host and v_run.phase='voting' and v.outcome is null
        and v_me is distinct from d.player_a_id and v_me is distinct from d.player_b_id
    ) || case when mine.choice is not null then jsonb_build_object('my_vote',mine.choice)
         else '{}'::jsonb end
      || case when v_run.phase='reveal' then jsonb_build_object('outcome',v.outcome,'winner',v.winner)
         else '{}'::jsonb end
    into strict v_items
    from public.duels d
    left join public.duel_voting v on v.duel_id=d.id
    left join public.duel_votes mine on mine.duel_id=d.id and mine.voter_player_id=v_me
    cross join lateral (
      select coalesce(jsonb_agg(jsonb_build_object('option',o.label) ||
      case when v_run.contest and v_round=3 then jsonb_build_object('lines',
        (case when o.player_id is null then d.house_lines_snapshot else a.lines end)
        [1:case when v_run.phase in ('voting','reveal') or (v_run.phase='option_b' and o.label='A') then 3
          else v_run.visible_lines end])
      else jsonb_build_object('text',case when o.player_id is null then d.house_answer_snapshot else a.answer_text end) end
      || case when v_run.phase='reveal' then jsonb_build_object(
        'author_name',coalesce(gp.display_name,'La casa'),'is_house',o.player_id is null,
        'votes',case o.label when 'A' then v.votes_a else v.votes_b end,
        'points',case o.label when 'A' then v.points_a else v.points_b end
      ) else '{}'::jsonb end order by o.label),'[]'::jsonb) as items
      from (values
        ('A',case when v_run.active_swapped then d.player_b_id else d.player_a_id end),
        ('B',case when v_run.active_swapped then d.player_a_id else d.player_b_id end)
      ) o(label,player_id)
      left join public.game_players gp on gp.game_id=d.game_id and gp.player_id=o.player_id
      left join public.answers a on a.duel_id=d.id and a.player_id=o.player_id
      where v_run.phase in ('option_b','voting','reveal') or (v_run.phase='option_a' and o.label='A')
    ) options
    where d.id=v_run.active_duel_id and d.game_id=v_game_id and d.round_number=v_round;
    v_payload := v_payload || jsonb_build_object('duels',jsonb_build_array(v_items),'sequential',true);
    if v_host and v_run.phase='voting' then
      v_payload := v_payload || jsonb_build_object('all_voted',game_private.match_duel_all_voted(v_run.active_duel_id));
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

-- Catálogo de finales original. Los duelos guardan una copia de la pregunta.
insert into public.questions (slug,prompt,category,published,answer_type,house_answer,house_lines)
values ('final-001','Escribe tres cargos absurdos que aparecen en la factura de tu propio funeral.',
  'funerales',true,'final_triple','Suplemento por último suspiro.',
  array['Suplemento por último suspiro.','Descorche de urna con tapón de rosca.','Seguro contra familiares que sí leen la letra pequeña.']);

insert into public.questions (slug,prompt,category,published,answer_type) values
  ('final-002','Tres nombres de empresas que jamás contratarías para exorcizar tu casa.','sobrenatural',true,'final_triple'),
  ('final-003','Tu fantasma deja tres reseñas de una estrella sobre el piso donde murió. ¿Qué escribe?','sobrenatural',true,'final_triple'),
  ('final-004','Tres cosas que daría miedo encontrar en un testamento leído durante un brunch.','herencias',true,'final_triple'),
  ('final-005','Tres mensajes que un esqueleto dejaría en el buzón de voz de su ex.','sobrenatural',true,'final_triple'),
  ('final-006','Tres motivos por los que el cementerio del barrio ha empezado a cobrar fianza.','funerales',true,'final_triple'),
  ('final-007','El infierno abre un hotel de lujo. Tres servicios por los que cobra aparte.','sobrenatural',true,'final_triple'),
  ('final-008','Tres regalos de despedida que el jefe de una funeraria no debería entregar a un empleado.','funerales',true,'final_triple'),
  ('final-009','Tres asuntos de correo que enviarías desde el más allá para que tu familia los abra.','sobrenatural',true,'final_triple'),
  ('final-010','Tres nombres para un bufete que solo representa a difuntos descontentos.','herencias',true,'final_triple'),
  ('final-011','Tres piezas del equipaje que declararías en la aduana del más allá.','sobrenatural',true,'final_triple'),
  ('final-012','Tres excusas de un vampiro al que han pillado usando la tarjeta de otra persona.','sobrenatural',true,'final_triple'),
  ('final-013','Tres ofertas de un mercadillo que se celebra justo después del apocalipsis.','absurdo',true,'final_triple'),
  ('final-014','Tres recuerdos que tu familia debería repartir en lugar de la herencia.','herencias',true,'final_triple'),
  ('final-015','Tres señales de que tu lápida se diseñó en la fiesta de Navidad de la empresa.','funerales',true,'final_triple'),
  ('final-016','Tres motivos para devolver al fabricante una ouija en garantía.','sobrenatural',true,'final_triple'),
  ('final-017','Tres nombres para un pódcast que presenta alguien que lleva cien años muerto.','sobrenatural',true,'final_triple'),
  ('final-018','Tres frases con las que un notario arruinaría el ambiente de un velatorio.','herencias',true,'final_triple'),
  ('final-019','Tres nuevas normas del ascensor que conecta tu comunidad de vecinos con el inframundo.','sobrenatural',true,'final_triple'),
  ('final-020','Tres cosas que un fantasma debería poner en su currículum para dejar de asustar gratis.','sobrenatural',true,'final_triple'),
  ('final-021','Tres servicios de suscripción que intentarán seguir cobrándote desde el más allá.','absurdo',true,'final_triple'),
  ('final-022','Tres clasificaciones que no querrías ver en la entrega de premios del cementerio municipal.','funerales',true,'final_triple'),
  ('final-023','La muerte te lleva a cenar. Tres temas que evitas durante el postre.','absurdo',true,'final_triple'),
  ('final-024','Tres señales de que la maldición que acabas de heredar venía financiada.','herencias',true,'final_triple');
