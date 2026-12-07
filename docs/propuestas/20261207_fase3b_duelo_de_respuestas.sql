-- PROPUESTA SIN APLICAR. Revisión y aplicación coordinadas desde ChatGPT.
-- Depende de 20261207_fase3a_inicio_y_recuperacion.sql.
begin;

alter table public.games drop constraint games_status_check,
  add constraint games_status_check
    check (status in ('starting', 'answering', 'answer_demo_closed'));

create table public.questions (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  prompt text not null check (char_length(btrim(prompt)) > 0),
  category text not null,
  tone text not null default 'dark' check (tone = 'dark'),
  intensity smallint not null default 3 check (intensity between 1 and 3),
  answer_type text not null default 'free_text' check (answer_type = 'free_text'),
  published boolean not null default false,
  created_at timestamptz not null default now(),
  house_answer text check (char_length(btrim(house_answer)) between 1 and 200)
);

create table public.duels (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.games(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  round_number smallint not null check (round_number between 1 and 3),
  answer_turn smallint not null check (answer_turn between 1 and 3),
  duel_order smallint not null check (duel_order >= 1),
  batch_order smallint check (batch_order >= 1),
  player_a_id uuid not null,
  player_b_id uuid,
  prompt_snapshot text not null check (char_length(btrim(prompt_snapshot)) > 0),
  house_answer_snapshot text check (char_length(btrim(house_answer_snapshot)) between 1 and 200),
  status text not null check (status in ('answering', 'closed')),
  phase_started_at timestamptz not null,
  phase_deadline timestamptz not null check (phase_deadline > phase_started_at),
  closed_at timestamptz,
  foreign key (game_id, player_a_id) references public.game_players(game_id, player_id) on delete cascade,
  foreign key (game_id, player_b_id) references public.game_players(game_id, player_id) on delete cascade,
  unique (game_id, question_id),
  unique (game_id, round_number, answer_turn, duel_order),
  check (player_b_id is null or player_a_id <> player_b_id),
  check ((player_b_id is null) = (house_answer_snapshot is not null)),
  check ((status = 'closed') = (closed_at is not null)),
  check (closed_at >= phase_deadline)
);

create table public.answers (
  duel_id uuid not null references public.duels(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  answer_text text not null check (char_length(answer_text) between 1 and 200),
  submitted_at timestamptz not null,
  primary key (duel_id, player_id)
);

alter table public.questions enable row level security;
alter table public.duels enable row level security;
alter table public.answers enable row level security;
revoke all on public.questions, public.duels, public.answers from public, anon, authenticated;

-- Catálogo piloto de humor negro original para adultos (tono alto, intensidad 3).
-- Enunciados abiertos: el participante crea el remate.
insert into public.questions (slug, prompt, category, tone, intensity, published) values
  ('3b-lapida', 'La peor frase que podrías grabar en tu propia lápida es…', 'funerales', 'dark', 3, true),
  ('3b-testamento', 'El notario dejó de sonreír cuando leyó esta cláusula del testamento…', 'herencias', 'dark', 3, true),
  ('3b-quirofano', 'Lo último que quieres oír del cirujano antes de que te anestesien es…', 'hospitales', 'dark', 3, true),
  ('3b-funeral', 'El funeral iba sorprendentemente bien hasta que alguien gritó…', 'funerales', 'dark', 3, true),
  ('3b-seguro', 'La aseguradora rechazó mi reclamación porque en el informe ponía…', 'mala suerte', 'dark', 3, true),
  ('3b-cementerio', 'El cartel de ofertas más desafortunado en la puerta del cementerio diría…', 'funerales', 'dark', 3, true),
  ('3b-vacante', 'La oferta de empleo más turbia del mundo empieza con…', 'negocios turbios', 'dark', 3, true),
  ('3b-terapia', 'Mi terapeuta decidió dejar la profesión cuando le conté que…', 'secretos', 'dark', 3, true),
  ('3b-velatorio', 'El peor comentario para romper el hielo en un velatorio es…', 'funerales', 'dark', 3, true),
  ('3b-divorcio', 'La cláusula que convirtió mi divorcio en una película de terror decía…', 'parejas', 'dark', 3, true),
  ('3b-abuela', 'La abuela reunió a toda la familia para confesar que en realidad…', 'secretos familiares', 'dark', 3, true),
  ('3b-obituario', 'El titular de mi obituario que haría reír a mis enemigos sería…', 'funerales', 'dark', 3, true),
  ('3b-medico', 'La nueva campaña publicitaria del hospital tenía el eslogan…', 'hospitales', 'dark', 3, true),
  ('3b-herencia', 'El objeto que nadie quería heredar, pero que todos temían abrir, era…', 'herencias', 'dark', 3, true),
  ('3b-boda', 'La frase que el cura no debería decir jamás en una boda es…', 'parejas', 'dark', 3, true),
  ('3b-inframundo', 'Mi primer día trabajando en el infierno empezó con un correo que decía…', 'situaciones absurdas', 'dark', 3, true);

-- Llamar desde las operaciones de servidor tras un cambio confirmado.
create function game_private.phase3b_notify(p_room_id uuid)
returns void language sql set search_path = ''
as $$
  select realtime.send(
    jsonb_build_object('type', 'room_changed', 'room_id', p_room_id),
    'room_changed', 'room:' || p_room_id::text, true
  )
$$;

-- El orden de bloqueo es sala y después partida. Usa la misma fila de
-- rooms que close_room y los latidos. Los plazos se evalúan tras adquirirla.
create function game_private.phase3b_host_action(p_game_id uuid, p_close boolean)
returns jsonb language plpgsql set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_question public.questions%rowtype;
  v_authors uuid[];
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id
    where g.id = p_game_id and r.host_user_id = v_uid for update of r;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'No eres el anfitrión');
  end if;

  select * into v_game from public.games where id = p_game_id for update;
  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;

  select * into v_duel from public.duels
    where game_id = v_game.id and round_number = 1 and answer_turn = 1 and duel_order = 1;

  if p_close then
    if v_duel.id is null then
      return game_private.fail('INVALID_PHASE', 'No hay un duelo de prueba activo');
    end if;
    if v_duel.status <> 'closed' then
      if v_game.status <> 'answering' then
        return game_private.fail('INVALID_PHASE', 'La partida no está recibiendo respuestas');
      end if;
      if v_now < v_duel.phase_deadline then
        return game_private.fail('DEADLINE_NOT_REACHED', 'Aún queda tiempo para responder');
      end if;
      update public.duels set status = 'closed', closed_at = v_now
        where id = v_duel.id returning * into v_duel;
      update public.games set status = 'answer_demo_closed', phase_version = phase_version + 1,
        phase_started_at = v_now, phase_deadline = null
        where id = v_game.id returning * into v_game;
      perform game_private.phase3b_notify(v_room.id);
    end if;
  elsif v_duel.id is null then
    if v_game.status <> 'starting' or v_game.round_number <> 1 then
      return game_private.fail('INVALID_PHASE', 'La partida no está lista para el duelo de prueba');
    end if;
    select array_agg(chosen.player_id order by chosen.seat_number) into v_authors
      from (
        select gp.player_id, gp.seat_number
          from public.game_players gp
          join public.players p on p.id = gp.player_id and p.status = 'active'
          where gp.game_id = v_game.id
          order by gp.seat_number limit 2
      ) chosen;
    if coalesce(cardinality(v_authors), 0) <> 2 then
      return game_private.fail('NOT_ENOUGH_PLAYERS', 'No hay dos participantes para el duelo');
    end if;
    select q.* into v_question from public.questions q
      where q.published and q.answer_type = 'free_text' and not exists (
        select 1 from public.duels d where d.game_id = v_game.id and d.question_id = q.id
      )
      order by q.created_at, q.slug limit 1;
    if not found then
      return game_private.fail('NO_QUESTIONS_AVAILABLE', 'No hay preguntas publicadas disponibles');
    end if;

    -- Medir los 45 segundos desde la apertura efectiva, tras la selección.
    v_now := clock_timestamp();
    insert into public.duels (game_id, question_id, round_number, answer_turn, duel_order,
      player_a_id, player_b_id, prompt_snapshot, status, phase_started_at, phase_deadline)
      values (v_game.id, v_question.id, 1, 1, 1, v_authors[1], v_authors[2],
        v_question.prompt, 'answering', v_now, v_now + interval '45 seconds')
      returning * into v_duel;
    update public.games set status = 'answering', phase_version = phase_version + 1,
      phase_started_at = v_duel.phase_started_at, phase_deadline = v_duel.phase_deadline
      where id = v_game.id returning * into v_game;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object(
    'game', game_private.phase3a_game_json(v_game), 'duel_id', v_duel.id,
    'duel_status', v_duel.status, 'server_time', clock_timestamp()
  ));
exception when others then
  raise log 'Adria phase3b_host_action failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo actualizar el duelo');
end
$$;

create function public.start_answer_demo(p_game_id uuid)
returns jsonb language sql security definer set search_path = ''
as $$ select game_private.phase3b_host_action(p_game_id, false) $$;

create function public.close_answer_demo(p_game_id uuid)
returns jsonb language sql security definer set search_path = ''
as $$ select game_private.phase3b_host_action(p_game_id, true) $$;

create function public.submit_answer(p_duel_id uuid, p_text text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_game public.games%rowtype;
  v_duel public.duels%rowtype;
  v_player_id uuid;
  v_answer public.answers%rowtype;
  v_text text := regexp_replace(p_text, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  v_now timestamptz;
begin
  if v_uid is null then
    return game_private.fail('SESSION_EXPIRED', 'Sesión no válida');
  end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id = r.id
    join public.duels d on d.game_id = g.id
    join public.game_players gp on gp.game_id = g.id and gp.user_id = v_uid
      and gp.player_id in (d.player_a_id, d.player_b_id)
    join public.players p on p.id = gp.player_id and p.status = 'active'
    where d.id = p_duel_id and r.host_user_id <> v_uid for update of r;
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'Esta pregunta no está asignada a tu identidad');
  end if;

  select * into v_game from public.games where room_id = v_room.id for update;
  select * into v_duel from public.duels where id = p_duel_id and game_id = v_game.id;
  select gp.player_id into v_player_id from public.game_players gp
    join public.players p on p.id = gp.player_id and p.status = 'active'
    where gp.game_id = v_game.id and gp.user_id = v_uid
      and gp.player_id in (v_duel.player_a_id, v_duel.player_b_id);
  if not found then
    return game_private.fail('NOT_AUTHORIZED', 'Esta pregunta no está asignada a tu identidad');
  end if;

  v_now := clock_timestamp();
  if v_room.status <> 'playing' or v_room.host_seen_at < v_now - interval '12 hours' then
    return game_private.fail('ROOM_CLOSED', 'La sala está cerrada');
  end if;
  if v_text is null or char_length(v_text) not between 1 and 200 then
    return game_private.fail('INVALID_ANSWER', 'Escribe entre 1 y 200 caracteres');
  end if;

  select * into v_answer from public.answers
    where duel_id = v_duel.id and player_id = v_player_id;
  if found then
    if v_answer.answer_text <> v_text then
      return game_private.fail('ANSWER_ALREADY_SUBMITTED', 'Tu respuesta ya está confirmada');
    end if;
    -- El reintento idéntico recupera el recibo original, incluso tras el plazo.
  else
    if v_now >= v_duel.phase_deadline then
      return game_private.fail('ANSWER_DEADLINE_PASSED', 'Se acabó el tiempo');
    end if;
    if v_game.status <> 'answering' or v_duel.status <> 'answering' then
      return game_private.fail('INVALID_PHASE', 'El duelo no admite respuestas');
    end if;
    insert into public.answers (duel_id, player_id, answer_text, submitted_at)
      values (v_duel.id, v_player_id, v_text, v_now) returning * into v_answer;
    perform game_private.phase3b_notify(v_room.id);
  end if;

  return game_private.done(jsonb_build_object(
    'duel_id', v_duel.id, 'submitted', true, 'submitted_at', v_answer.submitted_at
  ));
exception when others then
  raise log 'Adria submit_answer failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo confirmar la respuesta');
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
      'total', 2, 'submitted_count', (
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
    elsif v_host and v_duel.status = 'closed' then
      v_demo := v_demo || jsonb_build_object(
        'question', v_duel.prompt_snapshot,
        'answers', (
          select jsonb_agg(jsonb_build_object(
            'player_id', author.id, 'display_name', gp.display_name,
            'answer_text', a.answer_text, 'submitted_at', a.submitted_at
          ) order by author.position)
          from (values (1, v_duel.player_a_id), (2, v_duel.player_b_id)) author(position, id)
          join public.game_players gp on gp.game_id = v_game.id and gp.player_id = author.id
          left join public.answers a on a.duel_id = v_duel.id and a.player_id = author.id
        )
      );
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
    'answer_demo', v_demo
  ));
exception when others then
  raise log 'Adria get_game_view failed SQLSTATE %', SQLSTATE;
  return game_private.fail('INTERNAL_ERROR', 'No se pudo consultar la partida');
end
$$;

revoke all on function game_private.phase3b_notify(uuid),
  game_private.phase3b_host_action(uuid, boolean)
  from public, anon, authenticated;
revoke all on function public.start_answer_demo(uuid), public.close_answer_demo(uuid),
  public.submit_answer(uuid, text), public.get_game_view(text)
  from public, anon, authenticated;
grant execute on function public.start_answer_demo(uuid), public.close_answer_demo(uuid),
  public.submit_answer(uuid, text), public.get_game_view(text)
  to authenticated;

commit;
