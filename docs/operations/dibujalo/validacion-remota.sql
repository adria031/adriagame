-- Validación de Dibújalo en el servidor (partida completa simulada con 4 identidades + anfitrión).
-- Usa exclusivamente las RPC públicas con identidades anónimas de prueba (QA-DIBUJALO-*),
-- avanza los plazos manualmente y deja el resultado en la tabla temporal qa_log.
-- Limpieza posterior: docs/operations/dibujalo/limpieza-validacion.sql
create temp table if not exists qa_log(n serial, step text, ok boolean, detail text);
truncate qa_log;
do $qa$
declare
  host uuid := gen_random_uuid();
  users uuid[] := array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
  room_id uuid; room_code text; match uuid; st jsonb; pv jsonb; r jsonb; chars jsonb; v int;
  i int; k int; chain_round int; opts jsonb; voted int; excluded int; total int;
  strokes jsonb := '[{"ink":"negro","width":"medio","erase":false,"points":[[100,100],[500,600],[900,200]]}]';
  procedure_ok boolean;
begin
  insert into auth.users(id, aud, role, is_anonymous) select u, 'authenticated', 'authenticated', true from unnest(array[host]||users) u;

  -- Anfitrión crea la sala
  perform set_config('request.jwt.claims', jsonb_build_object('sub',host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  r := public.ensure_host_room();
  execute 'reset role';
  room_id := (r->'data'->'room'->>'id')::uuid; room_code := r->'data'->'room'->>'code';
  insert into qa_log(step,ok,detail) values('sala creada', room_id is not null, room_code);

  -- Cuatro jugadores eligen personaje
  for i in 1..4 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub',users[i],'role','authenticated')::text, true);
    execute 'set local role authenticated';
    chars := public.get_room_characters(room_code);
    r := public.choose_room_character(room_code, 'QA-DIBUJALO-'||i,
      (select c from jsonb_array_elements_text(chars->'data'->'enabled') c
        where not exists (select from jsonb_array_elements(chars->'data'->'reservations') x where x->>'character_id'=c)
        limit 1), 'none');
    execute 'reset role';
    insert into qa_log(step,ok,detail) values('jugador '||i, coalesce((r->>'ok')::boolean,false), left(r::text,120));
  end loop;

  -- Inicio
  perform set_config('request.jwt.claims', jsonb_build_object('sub',host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    match := public.draw_start(room_id);
  exception when others then
    execute 'reset role';
    insert into qa_log(step,ok,detail) values('draw_start', false, sqlerrm);
    return;
  end;
  st := public.draw_state(room_id);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('draw_start', st->>'phase'='intro', st->>'phase');

  -- Recorre la partida
  for k in 1..400 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub',host,'role','authenticated')::text, true);
    execute 'set local role authenticated';
    st := public.draw_state(room_id);
    execute 'reset role';
    exit when st->>'phase'='finished';
    v := (st->>'version')::int;
    if st->>'phase' in ('phrase','drawing','description','titles','vote') then
      for i in 1..4 loop
        perform set_config('request.jwt.claims', jsonb_build_object('sub',users[i],'role','authenticated')::text, true);
        execute 'set local role authenticated';
        pv := public.draw_state(room_id);
        if st->>'phase' in ('phrase','description') and not (pv->'assignment'->>'confirmed')::boolean then
          perform public.draw_send(match, v, 'confirm', to_jsonb('Frase QA '||i||' paso '||(st->>'step')), 1);
        elsif st->>'phase'='drawing' and not (pv->'assignment'->>'confirmed')::boolean then
          perform public.draw_send(match, v, 'draft', strokes, 1);
          perform public.draw_send(match, v, 'confirm', strokes, 2);
        elsif st->>'phase'='titles' and (pv->'titles'->0->>'text') is null then
          perform public.draw_send(match, v, 'titles',
            (select jsonb_agg(jsonb_build_object('chain',t->'chain','text','Título QA '||i||'-'||(t->>'chain'))) from jsonb_array_elements(pv->'titles') t), 1);
        elsif st->>'phase'='vote' and not (pv->>'excluded')::boolean and not (pv->>'voted')::boolean
          and jsonb_array_length(coalesce(pv->'options','[]'))>0 then
          perform public.draw_send(match, v, 'vote', pv->'options'->0->'id', 1);
        end if;
        execute 'reset role';
      end loop;
      if st->>'phase'='vote' then
        select count(*) into voted from game_private.draw_votes where match_id=match and chain=(st->>'chain')::int;
        insert into qa_log(step,ok,detail) values('votos cadena '||(st->>'chain'), voted between 1 and 2, voted||' votos (2 excluidos)');
      end if;
    end if;
    -- Plazo vencido para no esperar en tiempo real
    update game_private.draw_matches set deadline=clock_timestamp()-interval '1 second' where id=match;
    perform set_config('request.jwt.claims', jsonb_build_object('sub',host,'role','authenticated')::text, true);
    execute 'set local role authenticated';
    perform public.draw_tick(match, v);
    execute 'reset role';
  end loop;

  insert into qa_log(step,ok,detail) values('partida terminada', st->>'phase'='finished', st->>'phase');
  select count(*) into total from game_private.draw_turns where match_id=match and confirmed_at is not null;
  insert into qa_log(step,ok,detail) values('turnos completados', total=16, total||' de 16');
  select coalesce(sum(points),0) into total from game_private.draw_players where match_id=match;
  insert into qa_log(step,ok,detail) values('puntos repartidos', total>0, total::text);
  insert into qa_log(step,ok,detail) values('ranking', jsonb_array_length(st->'ranking')=4, (st->'ranking')::text);
  insert into qa_log(step,ok,detail) values('campeonato en podio', jsonb_array_length(st->'championship')=4, 'ok');

  -- Volver a la sala y cerrar
  perform set_config('request.jwt.claims', jsonb_build_object('sub',host,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.draw_leave(room_id, match, true);
  execute 'reset role';
  insert into qa_log(step,ok,detail) values('sala cerrada', (select status from public.rooms where id=room_id)='closed', room_code);
end $qa$;
select step, ok, detail from qa_log order by n;
