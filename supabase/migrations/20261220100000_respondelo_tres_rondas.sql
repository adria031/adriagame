-- Respóndelo vuelve a 3 rondas (2 rondas de duelos y la final de tres líneas, que vale doble, en la 3.ª), como antes
-- del 12-12-2026. Se recuperan tal cual las funciones anteriores a 20261212220000_respondelo_cuatro_rondas y a
-- 20261218100000_respondelo_puntos_cuatro_rondas (copiadas entonces de producción), y los puntos de Respóndelo
-- en la Fiesta vuelven a sumar 3 rondas. Las restricciones de round_number se dejan en 1..4 para no tocar
-- partidas antiguas de 4 rondas.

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
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '90 seconds'
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.get_match_view_before_writing(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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

CREATE OR REPLACE FUNCTION game_private.match_score(p_present_a boolean, p_present_b boolean, p_votes_a bigint, p_votes_b bigint, p_human_a boolean, p_human_b boolean, p_round smallint)
 RETURNS TABLE(outcome text, winner text, points_a integer, points_b integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION game_private.phase3c_host_action(p_game_id uuid, p_close boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.podium_tie_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_phase text;
  v_me uuid;
  v_state game_private.podium_tiebreaks%rowtype;
  v_round game_private.podium_tiebreak_rounds%rowtype;
  v_options jsonb := '[]'::jsonb;
  v_contenders jsonb := '[]'::jsonb;
  v_ranking jsonb;
  v_winner_name text;
  v_answered boolean := false;
  v_voted boolean := false;
  v_received integer := 0;
  v_expected integer := 0;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id where g.id=p_game_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  if v_room.host_user_id<>v_uid then
    select gp.player_id into v_me
    from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
    if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then
    return game_private.done(jsonb_build_object('required',false,'available',false));
  end if;
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id;
  if not found then
    return game_private.done(jsonb_build_object(
      'required',jsonb_array_length(game_private.match_podium_tie_groups(p_game_id))>0,
      'available',false));
  end if;

  select * into v_round from game_private.podium_tiebreak_rounds
    where game_id=p_game_id and turn=v_state.turn;
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',gp.player_id,'display_name',gp.display_name
  ) order by gp.seat_number),'[]'::jsonb)
    into v_contenders from public.game_players gp
    where gp.game_id=p_game_id and gp.player_id=any(v_state.contenders);

  if v_state.phase in ('voting','reveal') then
    select coalesce(jsonb_agg(jsonb_build_object(
      'token',a.option_token,'text',a.answer_text,
      'author_name',case when v_state.phase='reveal' then gp.display_name end,
      'votes',case when v_state.phase='reveal' then (
        select count(*) from game_private.podium_tiebreak_votes v
        where v.game_id=a.game_id and v.turn=a.turn and v.chosen_player_id=a.player_id
      ) end
    ) order by a.option_token),'[]'::jsonb)
      into v_options
    from game_private.podium_tiebreak_answers a
    join public.game_players gp on gp.game_id=a.game_id and gp.player_id=a.player_id
    where a.game_id=p_game_id and a.turn=v_state.turn;
  end if;

  if v_me is not null then
    select exists(select 1 from game_private.podium_tiebreak_answers a
      where a.game_id=p_game_id and a.turn=v_state.turn and a.player_id=v_me)
      into v_answered;
    select exists(select 1 from game_private.podium_tiebreak_votes v
      where v.game_id=p_game_id and v.turn=v_state.turn and v.voter_id=v_me)
      into v_voted;
  end if;
  select gp.display_name into v_winner_name from public.game_players gp
    where gp.game_id=p_game_id and gp.player_id=v_round.result_player_id;
  if v_state.phase='answering' then
    select count(*) into v_received from game_private.podium_tiebreak_answers
      where game_id=p_game_id and turn=v_state.turn;
    v_expected := cardinality(v_state.contenders);
  elsif v_state.phase='voting' then
    select count(*) into v_received from game_private.podium_tiebreak_votes
      where game_id=p_game_id and turn=v_state.turn;
    select count(*) into v_expected from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and p.status='active'
        and not gp.player_id=any(v_state.contenders);
  end if;

  if v_state.phase='resolved' then
    select coalesce(jsonb_agg(jsonb_set(
      e.item,'{rank}',coalesce(v_state.positions->(e.item->>'player_id'),e.item->'rank'),true
    ) order by coalesce(
      (v_state.positions->>(e.item->>'player_id'))::integer,(e.item->>'rank')::integer
    ),e.ordinal),'[]'::jsonb)
      into v_ranking
    from jsonb_array_elements(game_private.match_ranking(p_game_id,3::smallint))
      with ordinality as e(item,ordinal);
  end if;
  return game_private.done(jsonb_build_object(
    'required',true,'available',true,'phase',v_state.phase,
    'turn',v_state.turn,'attempt',v_state.attempt,
    'rank',v_state.rank_to_award,'deadline',v_state.deadline,
    'question',case when v_state.phase='resolved' then null else v_round.prompt end,
    'contenders',v_contenders,'options',v_options,
    'is_contender',coalesce(v_me=any(v_state.contenders),false),
    'can_answer',v_state.phase='answering' and coalesce(v_me=any(v_state.contenders),false) and not v_answered,
    'has_answered',v_answered,
    'can_vote',v_state.phase='voting' and v_me is not null and
      not coalesce(v_me=any(v_state.contenders),false) and not v_voted,
    'has_voted',v_voted,'received',v_received,'expected',v_expected,
    'winner_name',case when v_state.phase='reveal' then v_winner_name end,
    'resolution',case when v_state.phase='reveal' then v_round.resolution end,
    'ranking',v_ranking
  ));
exception when others then
  raise log 'Adria podium tie view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar el desempate');
end
$function$;

CREATE OR REPLACE FUNCTION game_private.match_podium_tie_groups(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with standings as (
    select (x.item->>'rank')::integer as rank,
      x.item->'player_id' as player_id, x.ordinal
    from jsonb_array_elements(game_private.match_ranking(p_game_id, 3::smallint))
      with ordinality as x(item, ordinal)
    where (x.item->>'rank')::integer <= 3
  ), tied as (
    select rank, jsonb_agg(player_id order by ordinal) as player_ids
    from standings
    group by rank
    having count(*) > 1
  )
  select coalesce(jsonb_agg(
    jsonb_build_object('rank',rank,'player_ids',player_ids) order by rank
  ), '[]'::jsonb) from tied
$function$;

CREATE OR REPLACE FUNCTION game_private.archive_finished_match(p_game_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_game public.games%rowtype;
  v_phase text;
  v_ranking jsonb;
  v_inserted integer;
begin
  select * into v_game from public.games where id=p_game_id for update;
  if not found or v_game.fiesta_stage is not null then return false; end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then return false; end if;
  insert into game_private.completed_matches(game_id,room_id)
    values(p_game_id,v_game.room_id) on conflict(game_id) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then return false; end if;
  v_ranking := game_private.match_ranking(p_game_id,3::smallint);
  insert into game_private.completed_match_scores(game_id,player_id,points,original_rank)
    select p_game_id, (item->>'player_id')::uuid,
      (item->>'points')::bigint, (item->>'rank')::integer
    from jsonb_array_elements(v_ranking) item;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION public.championship_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_series uuid;
  v_number integer;
  v_ranking jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select g.* into v_game from public.games g where g.id=p_game_id;
  if not found then return game_private.fail('NOT_AUTHORIZED','No tienes acceso a esta partida'); end if;
  select * into v_room from public.rooms where id=v_game.room_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','La sala está cerrada');
  end if;
  if v_room.host_user_id<>v_uid and not exists(
    select 1 from public.game_players gp join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active'
  ) then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  select series_id,game_number into v_series,v_number
    from game_private.championship_games where game_id=p_game_id;
  if v_series is null then
    return game_private.done(jsonb_build_object('available',false));
  end if;

  with roster as (
    select distinct on(gp.player_id) gp.player_id,gp.display_name,gp.avatar_id,
      gp.character_id,gp.accessory_id
    from game_private.championship_games cg
    join public.game_players gp on gp.game_id=cg.game_id
    where cg.series_id=v_series
    order by gp.player_id,cg.game_number desc
  ), recorded as (
    select s.player_id,s.points
    from game_private.championship_games cg
    join game_private.completed_match_scores s on s.game_id=cg.game_id
    where cg.series_id=v_series
  ), current_scores as (
    select (x->>'player_id')::uuid as player_id,(x->>'points')::bigint as points
    from jsonb_array_elements(game_private.match_ranking(p_game_id,least(v_game.round_number,3)::smallint)) x
    where not exists(select 1 from game_private.completed_matches
      where game_id=p_game_id)
  ), summed as (
    select player_id,sum(points)::bigint as points from (
      select * from recorded union all select * from current_scores
    ) scores group by player_id
  ), positions as (
    select r.*,coalesce(s.points,0)::bigint as points,
      rank() over(order by coalesce(s.points,0) desc) as position
    from roster r left join summed s on s.player_id=r.player_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',player_id,'display_name',display_name,'avatar_id',avatar_id,
    'character_id',character_id,'accessory_id',accessory_id,
    'points',points,'rank',position
  ) order by position,display_name,player_id),'[]'::jsonb) into v_ranking
  from positions;

  return game_private.done(jsonb_build_object(
    'available',true,'series_id',v_series,'game_number',v_number,
    'ranking',v_ranking
  ));
exception when others then
  raise log 'Adria championship view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar el campeonato');
end
$function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_stage_scores(p_stage uuid)
 RETURNS TABLE(player_id uuid, points bigint)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare st game_private.fiesta_stages%rowtype;
begin
  select * into st from game_private.fiesta_stages where id = p_stage;
  if st.mode = 'respondelo' then
    return query select (e->>'player_id')::uuid, (e->>'points')::bigint
      from jsonb_array_elements(game_private.match_ranking(st.child_id, 3::smallint)) e;
  elsif st.mode = 'adivinalo' then
    return query select qp.player_id, qp.points::bigint from game_private.quiz_participants qp where qp.match_id = st.child_id;
  elsif st.mode = 'mentiroso' then
    return query select lp.player_id, lp.points::bigint from game_private.lie_players lp where lp.match_id = st.child_id;
  else
    return query select dp.player_id, dp.points::bigint from game_private.draw_players dp where dp.match_id = st.child_id;
  end if;
end $function$;
