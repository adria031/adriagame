-- Ejecutar solo tras aplicar la propuesta, en una base de pruebas.
-- Usa identidades sintéticas y termina con ROLLBACK. No requiere Auth externo.
begin;

do $$
declare
  v_size integer;
  v_index integer;
  v_host uuid;
  v_user uuid;
  v_first_user uuid;
  v_first_player uuid;
  v_room uuid;
  v_game uuid;
  v_code text;
  v_result jsonb;
  v_counts jsonb;
  v_duel jsonb;
begin
  foreach v_size in array array[0, 1, 2, 7, 8, 16, 17, 25] loop
    v_host := gen_random_uuid();
    insert into auth.users (id, aud, role, is_anonymous)
      values (v_host, 'authenticated', 'authenticated', true);
    perform set_config('request.jwt.claim.sub', v_host::text, true);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_host)::text, true);
    v_result := public.ensure_host_room();
    if v_result->>'ok' is distinct from 'true' then
      raise exception 'Error al crear sala para % participantes', v_size;
    end if;
    v_room := (v_result#>>'{data,room,id}')::uuid;
    v_code := v_result#>>'{data,room,code}';

    for v_index in 1..v_size loop
      v_user := gen_random_uuid();
      insert into auth.users (id, aud, role, is_anonymous)
        values (v_user, 'authenticated', 'authenticated', true);
      perform set_config('request.jwt.claim.sub', v_user::text, true);
      perform set_config('request.jwt.claims', jsonb_build_object('sub', v_user)::text, true);
      v_result := public.join_room(v_code, 'Prueba ' || v_index, 'nube');
      if v_result->>'ok' is distinct from 'true' then
        raise exception 'Alta % rechazada para grupo de %', v_index, v_size;
      end if;
      if v_index = 1 then
        v_first_user := v_user;
        v_first_player := (v_result#>>'{data,player,id}')::uuid;
        v_result := public.join_room(v_code, 'Prueba 1', 'nube');
        if (v_result#>>'{data,player,id}')::uuid is distinct from v_first_player then
          raise exception 'Alta duplicada';
        end if;
      end if;
    end loop;

    v_result := public.get_joinable_room(v_code);
    if (v_result#>>'{data,room,occupied_count}')::integer is distinct from v_size
       or (v_result#>'{data,room}') ? 'max_players' then
      raise exception 'Contador público incorrecto para % participantes', v_size;
    end if;

    perform set_config('request.jwt.claim.sub', v_host::text, true);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_host)::text, true);
    v_counts := public.list_room_players(v_room)#>'{data,counts}';
    if (v_counts->>'connected')::integer is distinct from v_size or v_counts ? 'max' then
      raise exception 'Contador de TV incorrecto para % participantes', v_size;
    end if;

    v_result := public.start_game(v_room);
    if v_size = 0 then
      if v_result#>>'{error,code}' is distinct from 'NOT_ENOUGH_PLAYERS' then
        raise exception 'El inicio sin jugadores debe rechazarse';
      end if;
      continue;
    end if;
    if (v_result#>>'{data,player_count}')::integer is distinct from v_size then
      raise exception 'Inicio incorrecto con % participantes', v_size;
    end if;
    v_game := (v_result#>>'{data,game,id}')::uuid;
    if (public.start_game(v_room)#>>'{data,game,id}')::uuid is distinct from v_game then
      raise exception 'El reintento debe conservar la partida';
    end if;
    if not exists (
      select 1 from public.game_players where game_id = v_game and seat_number = v_size
    ) then
      raise exception 'No existe el último puesto para % participantes', v_size;
    end if;

    v_result := public.start_answer_demo(v_game);
    if v_result->>'ok' is distinct from 'true' then
      raise exception 'No abrió el piloto con % participantes', v_size;
    end if;
    v_duel := public.get_game_view(v_code)#>'{data,answer_demo}';
    if (v_duel->>'total')::integer is distinct from least(v_size, 2)
       or v_duel->>'mode' is distinct from (case when v_size = 1 then 'house' else 'pair' end)
       or v_duel ?| array['question', 'my_question', 'answers'] then
      raise exception 'Vista TV incorrecta o con filtración para % participantes', v_size;
    end if;

    -- Solo la identidad ya congelada puede recuperar la partida.
    perform set_config('request.jwt.claim.sub', v_first_user::text, true);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_first_user)::text, true);
    v_result := public.get_game_view(v_code);
    if (v_result#>>'{data,me,player_id}')::uuid is distinct from v_first_player then
      raise exception 'No se recuperó la ficha del participante congelado';
    end if;
    -- El primer inscrito no necesariamente es autor: verificar el UID asignado.
    select p.user_id into v_user
      from public.duels d join public.players p on p.id=d.player_a_id
      where d.game_id=v_game limit 1;
    perform set_config('request.jwt.claim.sub', v_user::text, true);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_user)::text, true);
    v_result := public.get_game_view(v_code);
    if v_result#>>'{data,answer_demo,my_question}' is null then
      raise exception 'El autor asignado no recuperó su propia pregunta';
    end if;
    if public.close_answer_demo(v_game)#>>'{error,code}' is distinct from 'NOT_AUTHORIZED' then
      raise exception 'Un jugador pudo solicitar cierre';
    end if;

    v_user := gen_random_uuid();
    perform set_config('request.jwt.claim.sub', v_user::text, true);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_user)::text, true);
    if public.join_room(v_code, 'Entrada tardía', 'nube')#>>'{error,code}' is distinct from 'ROOM_CLOSED'
       or public.get_game_view(v_code)#>>'{error,code}' is distinct from 'NOT_AUTHORIZED' then
      raise exception 'No se rechazó al UID ajeno durante la partida';
    end if;

    raise notice 'Caso de % participantes validado', v_size;
  end loop;
end
$$;

rollback;
