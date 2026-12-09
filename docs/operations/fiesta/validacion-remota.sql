-- Validación de La Gran Fiesta en el servidor: Fiesta completa con 4 identidades de prueba
-- (QA-FIESTA-*) y anfitrión, jugando los tres motores reales a través de sus RPC públicas.
-- Los plazos se vencen manualmente. Resultado en la tabla temporal qa_log.
-- Limpieza posterior: docs/operations/fiesta/limpieza-validacion.sql
create temp table if not exists qa_log(n serial, step text, ok boolean, detail text);
truncate qa_log;
do $qa$
declare
  v_host uuid := gen_random_uuid();
  v_users uuid[] := array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
  v_room uuid; v_code text; v_fiesta uuid; st jsonb; pv jsonb; r jsonb; chars jsonb;
  i int; k int; guard int; v int; v_child uuid; v_mode text; v_phase text; v_version int;
  run record; d record; q record; answer jsonb; v_text text; done boolean;
  strokes jsonb := '[{"ink":"negro","width":"medio","erase":false,"points":[[100,100],[500,600],[900,200]]}]';
  v_modes text[] := '{}';
  v_acc text[] := array['crown','glasses','hat','bow'];
  v_draw uuid; v_quiz uuid; v_game jsonb; f_draw uuid; f_quiz uuid; f_resp uuid; ok boolean;
begin
  insert into auth.users(id, aud, role, is_anonymous)
    select u, 'authenticated', 'authenticated', true from unnest(array[v_host]||v_users) u;

  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  r := public.ensure_host_room();
  execute 'reset role';
  v_room := (r->'data'->'room'->>'id')::uuid; v_code := r->'data'->'room'->>'code';
  insert into qa_log(step,ok,detail) values('sala creada', v_room is not null, v_code);

  for i in 1..4 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
    execute 'set local role authenticated';
    chars := public.get_room_characters(v_code);
    r := public.choose_room_character(v_code, 'QA-FIESTA-'||i,
      (select c from jsonb_array_elements_text(chars->'data'->'enabled') c
        where not exists (select from jsonb_array_elements(chars->'data'->'reservations') x where x->>'character_id'=c)
        limit 1), v_acc[i]);
    execute 'reset role';
    insert into qa_log(step,ok,detail) values('jugador '||i, coalesce((r->>'ok')::boolean,false), left(r::text,90));
  end loop;

  -- La Gran Fiesta arranca desde la sala de espera
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  v_fiesta := public.fiesta_start(v_room, 'new');
  st := public.fiesta_state(v_room);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('fiesta iniciada', st->>'phase'='welcome', st->>'phase');

  for guard in 1..200 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
    execute 'set local role authenticated';
    st := public.fiesta_state(v_room);
    execute 'reset role';
    v_phase := st->>'phase'; v_version := (st->>'version')::int;
    exit when v_phase = 'finished';

    if v_phase = 'ball' then
      -- Solo quien suelta la bola puede hacerlo; su móvil la suelta
      i := array_position(v_users, (select user_id from public.players where id = (st->'ball'->>'dropper')::uuid));
      perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
      execute 'set local role authenticated';
      done := public.fiesta_send(v_fiesta, v_version, 'drop', null);
      execute 'reset role';
      insert into qa_log(step,ok,detail) values('bola soltada '||(st->>'stage_no'), done, st->'ball'->>'dropper');
      continue;
    end if;

    if v_phase = 'playing' then
      v_mode := st->'stage'->>'mode'; v_child := (st->'stage'->>'child_id')::uuid;
      v_modes := v_modes || v_mode;
      if v_mode = 'respondelo' then
        for k in 1..400 loop
          select r2.phase, r2.step, r2.active_duel_id, g.round_number, g.phase_version into run
            from public.match_runs r2 join public.games g on g.id = r2.game_id where g.id = v_child;
          exit when run.phase = 'finished';
          if run.phase = 'answering' then
            for d in select du.id, du.round_number, p.user_id from public.duels du join public.players p on p.id in (du.player_a_id, du.player_b_id)
              where du.game_id = v_child and du.round_number = run.round_number and du.answer_turn = run.step
                and not exists(select from public.answers a where a.duel_id = du.id and a.player_id = p.id) loop
              v_text := 'Respuesta QA ' || left(d.user_id::text, 4) || ' ' || k;
              perform set_config('request.jwt.claims', jsonb_build_object('sub',d.user_id,'role','authenticated')::text, true);
              execute 'set local role authenticated';
              perform public.match_submit(d.id, 'answer', case when d.round_number = 3
                then jsonb_build_array(v_text, v_text||' bis', v_text||' tris')::text else v_text end);
              execute 'reset role';
            end loop;
          end if;
          if run.phase = 'voting' and run.active_duel_id is not null then
            for i in 1..4 loop
              perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
              execute 'set local role authenticated';
              perform public.match_submit(run.active_duel_id, 'vote', case when i % 2 = 0 then 'A' else 'B' end);
              execute 'reset role';
            end loop;
          end if;
          update public.games set phase_deadline = clock_timestamp() - interval '1 second' where id = v_child and phase_deadline is not null;
          update public.duels set phase_started_at = least(phase_started_at, clock_timestamp() - interval '2 seconds'),
            phase_deadline = clock_timestamp() - interval '1 second' where game_id = v_child and status = 'answering';
          update public.duel_voting dv set opened_at = least(dv.opened_at, clock_timestamp() - interval '2 seconds'),
            deadline = clock_timestamp() - interval '1 second' from public.duels du
            where du.id = dv.duel_id and du.game_id = v_child and dv.outcome is null and dv.deadline is not null;
          select phase_version into v from public.games where id = v_child;
          perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
          execute 'set local role authenticated';
          perform public.match_command(v_child, 'advance', v);
          execute 'reset role';
        end loop;
      elsif v_mode = 'adivinalo' then
        for k in 1..200 loop
          select qm.phase, qm.question_number into q from game_private.quiz_matches qm where qm.id = v_child;
          exit when q.phase = 'finished';
          if q.phase = 'answering' then
            for i in 1..4 loop
              select case when i % 2 = 1 then a.solution
                when qq.type = 'number' then to_jsonb((a.solution::text)::numeric * 3 + 7)
                when qq.type = 'choice4' then to_jsonb(((a.solution::text)::int + 1) % 4)
                when qq.type = 'truefalse' then to_jsonb(not (a.solution::text)::boolean)
                else (select jsonb_agg(e order by o desc) from jsonb_array_elements(a.solution) with ordinality x(e,o)) end
                into answer
                from game_private.quiz_schedule s join public.quiz_questions qq on qq.id = s.question_id
                join game_private.quiz_answers a on a.question_id = qq.id
                where s.match_id = v_child and s.position = q.question_number;
              begin
                perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
                execute 'set local role authenticated';
                perform public.quiz_submit_answer(v_child, q.question_number, answer);
                execute 'reset role';
              exception when others then null;
              end;
            end loop;
          end if;
          update game_private.quiz_matches set phase_deadline = clock_timestamp() - interval '1 second' where id = v_child;
          update game_private.quiz_schedule set opened_at = least(opened_at, clock_timestamp() - interval '2 seconds'),
            deadline = clock_timestamp() - interval '1 second' where match_id = v_child and revealed_at is null and deadline is not null;
          begin
            perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
            execute 'set local role authenticated';
            perform public.quiz_tick(v_child);
            execute 'reset role';
          exception when others then null;
          end;
        end loop;
      else
        for k in 1..400 loop
          perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
          execute 'set local role authenticated';
          r := public.draw_state(v_room);
          execute 'reset role';
          exit when r->>'phase' = 'finished';
          v := (r->>'version')::int;
          for i in 1..4 loop
            begin
              perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
              execute 'set local role authenticated';
              pv := public.draw_state(v_room);
              if r->>'phase' in ('phrase','description') and not coalesce((pv->'assignment'->>'confirmed')::boolean, true) then
                perform public.draw_send(v_child, v, 'confirm', to_jsonb('Frase QA '||i||' '||k), 1);
              elsif r->>'phase' = 'drawing' and not coalesce((pv->'assignment'->>'confirmed')::boolean, true) then
                perform public.draw_send(v_child, v, 'confirm', strokes, 1);
              elsif r->>'phase' = 'titles' and exists(select from jsonb_array_elements(pv->'titles') t where t->>'text' is null) then
                perform public.draw_send(v_child, v, 'titles', (select jsonb_agg(jsonb_build_object('chain', t->'chain', 'text', 'Título QA '||i||'-'||(t->>'chain')))
                  from jsonb_array_elements(pv->'titles') t), 1);
              elsif r->>'phase' = 'vote' and not (pv->>'excluded')::boolean and not (pv->>'voted')::boolean
                and jsonb_array_length(coalesce(pv->'options','[]')) > 0 then
                perform public.draw_send(v_child, v, 'vote', pv->'options'->0->'id', 1);
              end if;
              execute 'reset role';
            exception when others then null;
            end;
          end loop;
          update game_private.draw_matches set deadline = clock_timestamp() - interval '1 second' where id = v_child;
          perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
          execute 'set local role authenticated';
          perform public.draw_tick(v_child, v);
          execute 'reset role';
        end loop;
      end if;
      insert into qa_log(step,ok,detail) values('minijuego '||(st->>'stage_no')||' terminado', true, v_mode);
    end if;

    if v_phase = 'final_vote' then
      for i in 1..4 loop
        perform set_config('request.jwt.claims', jsonb_build_object('sub',v_users[i],'role','authenticated')::text, true);
        execute 'set local role authenticated';
        pv := public.fiesta_state(v_room);
        if exists(select from jsonb_array_elements(pv->'final'->'candidates') c where not (c->>'mine')::boolean) then
          perform public.fiesta_send(v_fiesta, v_version, 'vote',
            (select c->>'id' from jsonb_array_elements(pv->'final'->'candidates') c where not (c->>'mine')::boolean limit 1));
        end if;
        -- Votar el propio candidato debe fallar
        begin
          perform public.fiesta_send(v_fiesta, v_version, 'vote',
            (select c->>'id' from jsonb_array_elements(pv->'final'->'candidates') c where (c->>'mine')::boolean limit 1));
          if exists(select from jsonb_array_elements(pv->'final'->'candidates') c where (c->>'mine')::boolean) then
            insert into qa_log(step,ok,detail) values('voto propio rechazado', false, 'se aceptó');
          end if;
        exception when others then null;
        end;
        execute 'reset role';
      end loop;
      insert into qa_log(step,ok,detail) values('votos de '||(st->'final'->>'category'), true,
        (select count(*) from game_private.fiesta_final_votes where match_id = v_fiesta and category = st->'final'->>'category')::text);
    end if;

    update game_private.fiesta_matches set deadline = clock_timestamp() - interval '1 second' where id = v_fiesta and deadline is not null;
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
    execute 'set local role authenticated';
    perform public.fiesta_tick(v_fiesta, v_version);
    execute 'reset role';
  end loop;

  insert into qa_log(step,ok,detail) values('fiesta terminada', v_phase = 'finished', v_phase);
  insert into qa_log(step,ok,detail) values('tres minijuegos sin repetir',
    (select count(distinct mode) = 3 from game_private.fiesta_stages where match_id = v_fiesta and not skipped), array_to_string(v_modes, ', '));
  insert into qa_log(step,ok,detail) values('estrellas de minijuegos (10 al ganador)',
    (select bool_and(m = 10 * f) from (select s.stage_no, max(s.stars) m, case when bool_or(g.doubled) then 2 else 1 end f
      from game_private.fiesta_stars s join game_private.fiesta_stages g on g.match_id = s.match_id and g.stage_no = s.stage_no
      where s.match_id = v_fiesta and s.stage_no <= 3 group by s.stage_no) x),
    (select string_agg(stage_no||':'||m, ' ') from (select stage_no, max(stars) m from game_private.fiesta_stars where match_id = v_fiesta group by 1 order by 1) y));
  insert into qa_log(step,ok,detail) values('categorías de la final',
    (select cardinality(final_categories) >= 2 from game_private.fiesta_matches where id = v_fiesta),
    (select array_to_string(final_categories, ', ') from game_private.fiesta_matches where id = v_fiesta));
  insert into qa_log(step,ok,detail) values('nadie se vota a sí mismo',
    not exists(select from game_private.fiesta_final_votes v join game_private.fiesta_final_candidates c on c.id = v.candidate_id
      where v.match_id = v_fiesta and v.voter_id = c.author_id), 'ok');
  insert into qa_log(step,ok,detail) values('premios honoríficos',
    exists(select from game_private.fiesta_awards where match_id = v_fiesta),
    (select string_agg(distinct award, ', ') from game_private.fiesta_awards where match_id = v_fiesta));
  insert into qa_log(step,ok,detail) values('Respóndelo de la Fiesta fuera del campeonato de Respóndelo',
    not exists(select from game_private.completed_matches cm join public.games g on g.id = cm.game_id where g.fiesta_stage is not null and g.room_id = v_room), 'ok');

  insert into qa_log(step,ok,detail) values('personajes y accesorios en la Fiesta',
    not exists(select from game_private.fiesta_players fp join public.players p on p.id = fp.player_id
      where fp.match_id = v_fiesta and (fp.character_id is distinct from p.character_id or fp.accessory_id is distinct from p.accessory_id)),
    (select string_agg(character_id||'+'||accessory_id, ' ') from game_private.fiesta_players where match_id = v_fiesta));
  select child_id into f_draw from game_private.fiesta_stages where match_id = v_fiesta and mode = 'dibujalo';
  select child_id into f_quiz from game_private.fiesta_stages where match_id = v_fiesta and mode = 'adivinalo';
  select child_id into f_resp from game_private.fiesta_stages where match_id = v_fiesta and mode = 'respondelo';

  -- Vuelta a la sala de espera: la misma sala (mismo código y QR) con los mismos jugadores
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.fiesta_leave(v_room, v_fiesta, false);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('vuelta a la sala de espera',
    (select status = 'lobby' and active_mode is null and code = v_code from public.rooms where id = v_room)
    and (select count(*) = 4 from public.players where room_id = v_room and status = 'active'), v_code);

  -- Dibújalo suelto desde la misma sala
  update public.players set last_seen_at = clock_timestamp() where room_id = v_room;
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  v_draw := public.draw_start(v_room);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('Dibújalo suelto: mismos jugadores, personajes y accesorios',
    (select count(*) = 4 and bool_and(dp.character_id = p.character_id and dp.accessory_id = p.accessory_id)
      from game_private.draw_players dp join public.players p on p.id = dp.player_id where dp.match_id = v_draw),
    (select string_agg(character_id||'+'||accessory_id, ' ') from game_private.draw_players where match_id = v_draw));
  insert into qa_log(step,ok,detail) values('Dibújalo: mismo motor y configuración que en la Fiesta',
    (select a.timings = b.timings and a.chain_length = b.chain_length and a.chain_count = b.chain_count
      from game_private.draw_matches a, game_private.draw_matches b where a.id = v_draw and b.id = f_draw)
      and (select fiesta_stage is null from game_private.draw_matches where id = v_draw),
    (select timings::text from game_private.draw_matches where id = v_draw));
  update game_private.draw_matches set phase = 'finished', finished_at = clock_timestamp() where id = v_draw;
  update public.rooms set status = 'finished' where id = v_room;
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.draw_leave(v_room, v_draw, false);
  execute 'reset role';

  -- Adivínalo suelto desde la misma sala
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  v_quiz := public.quiz_start(v_room);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('Adivínalo suelto: mismos jugadores',
    (select count(*) = 4 from game_private.quiz_participants where match_id = v_quiz), v_code);
  insert into qa_log(step,ok,detail) values('Adivínalo: mismo motor y calendario que en la Fiesta',
    (select count(*) from game_private.quiz_schedule where match_id = v_quiz) = (select count(*) from game_private.quiz_schedule where match_id = f_quiz)
      and (select fiesta_stage is null from game_private.quiz_matches where id = v_quiz),
    (select count(*) from game_private.quiz_schedule where match_id = v_quiz)::text || ' preguntas');
  update game_private.quiz_matches set phase = 'finished' where id = v_quiz;
  update public.rooms set status = 'finished' where id = v_room;
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.quiz_return_lobby(v_room);
  execute 'reset role';

  -- Respóndelo suelto desde la misma sala
  update public.players set last_seen_at = clock_timestamp() where room_id = v_room;
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  r := public.start_game(v_room);
  v_game := r->'data'->'game';
  r := public.match_command((v_game->>'id')::uuid, 'start', (v_game->>'phase_version')::int);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('Respóndelo suelto: mismos jugadores, personajes y accesorios',
    coalesce((r->>'ok')::boolean, false) and (select count(*) = 4 and bool_and(gp.character_id = p.character_id and gp.accessory_id = p.accessory_id)
      from public.game_players gp join public.players p on p.id = gp.player_id where gp.game_id = (v_game->>'id')::uuid),
    (select string_agg(character_id||'+'||accessory_id, ' ') from public.game_players where game_id = (v_game->>'id')::uuid));
  insert into qa_log(step,ok,detail) values('Respóndelo: mismo motor y concurso que en la Fiesta',
    (select count(*) from public.duels where game_id = (v_game->>'id')::uuid) = (select count(*) from public.duels where game_id = f_resp)
      and (select fiesta_stage is null from public.games where id = (v_game->>'id')::uuid),
    (select count(*) from public.duels where game_id = (v_game->>'id')::uuid)::text || ' duelos');
  insert into qa_log(step,ok,detail) values('misma sala en los cuatro modos',
    (select code = v_code from public.rooms where id = v_room), v_code);

  -- Cierre: la sesión se finaliza
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.close_room(v_room);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('sala cerrada', (select status from public.rooms where id = v_room) = 'closed', v_code);
end $qa$;
select step, ok, detail from qa_log order by n;
