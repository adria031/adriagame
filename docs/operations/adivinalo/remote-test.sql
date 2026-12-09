do $test$
declare h uuid := gen_random_uuid(); u uuid; phones uuid[] := array[]::uuid[]; r jsonb; rid uuid; code text; g uuid; first_game uuid; last_quiz uuid; reply jsonb; v jsonb; q jsonb; pos int; attempt int; n int; started boolean;
begin
 begin
  insert into auth.users(id) values(h);
  for n in 1..4 loop
    u:=gen_random_uuid(); insert into auth.users(id) values(u);
    phones:=array_append(phones,u);
  end loop;
  perform set_config('request.jwt.claim.sub',h::text,true);
  set local role authenticated;
  r:=public.ensure_host_room()->'data'->'room';
  rid:=(r->>'id')::uuid; code:=r->>'code';
  assert rid is not null, 'ensure room';
  for n in 1..4 loop
    perform set_config('request.jwt.claim.sub',phones[n]::text,true);
    v:=public.choose_room_character(code,'QA modo '||n,(array['alba','basilio','cecilia','dario'])[n],'none');
    assert (v->>'ok')::boolean, v::text;
  end loop;
  perform set_config('request.jwt.claim.sub',h::text,true);
  for attempt in 1..2 loop
    g:=public.quiz_start(rid);
    if attempt=1 then first_game:=g; end if;
    assert (public.ensure_host_room()->'data'->'room'->>'code')=code, 'host recover';
    for pos in 1..15 loop
      if public.quiz_state(rid)->>'phase'='round_intro' then
        reset role;
        update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=g;
        set local role authenticated;
        assert public.quiz_tick(g)='question', 'intro';
      end if;
      assert public.quiz_state(rid)#>'{question,solution}'='null'::jsonb, 'private solution';
      reset role;
      update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=g;
      select a.solution into q from game_private.quiz_schedule s join game_private.quiz_answers a using(question_id) where s.match_id=g and s.position=pos;
      set local role authenticated;
      assert public.quiz_tick(g)='answering', 'question';
      for n in 1..4 loop
        perform set_config('request.jwt.claim.sub',phones[n]::text,true);
        perform public.quiz_submit_answer(g,pos,q);
        if n=1 and pos=1 then
          assert public.quiz_recover(code)#>>'{player,character_id}'='alba', 'character recovery';
          assert public.quiz_state(rid)#>'{players,0,response}'=q, 'answer recovery';
          assert (public.heartbeat_player(rid)->>'ok')::boolean, 'player heartbeat';
        end if;
      end loop;
      perform set_config('request.jwt.claim.sub',h::text,true);
      assert public.quiz_tick(g)='reveal', 'early reveal';
      assert public.quiz_state(rid)#>'{question,solution}'=q, 'reveal solution';
      reset role;
      update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=g;
      set local role authenticated;
      perform public.quiz_tick(g);
      if pos%5=0 then
        reset role;
        update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=g;
        set local role authenticated;
        perform public.quiz_tick(g);
      end if;
    end loop;
    v:=public.quiz_state(rid);
    assert v->>'phase'='finished', 'podium';
    assert jsonb_array_length(v->'championship')=4, 'championship roster';
    assert (v#>>'{championship,0,matches}')::int=attempt, 'championship accumulation';
    assert (public.heartbeat_host(rid)->>'ok')::boolean, 'host heartbeat';
  end loop;
  reset role;
  assert not exists(select from game_private.quiz_schedule a join game_private.quiz_schedule b using(question_id) where a.match_id=first_game and b.match_id=g), 'no repeated questions';
  set local role authenticated;
  perform public.quiz_return_lobby(rid);
  reply:=public.start_game(rid);
  assert (reply->>'ok')::boolean, reply::text;
  assert public.quiz_state(rid) is null, 'old quiz hidden in Respondelo';
  perform set_config('request.jwt.claim.sub',phones[1]::text,true);
  assert public.quiz_recover(code) is null, 'old quiz recovery hidden';
  v:=public.get_game_view(code);
  assert (v->>'ok')::boolean, v::text;
  perform set_config('request.jwt.claim.sub',h::text,true);
  reset role;
  -- Fixture reaches the existing finished-room entrypoint with Respondelo history intact.
  update public.rooms set status='finished' where id=rid;
  set local role authenticated;
  last_quiz:=public.quiz_start(rid);
  assert last_quiz<>g, 'new quiz after Respondelo';
  assert public.quiz_state(rid)->>'id'=last_quiz::text, 'only latest quiz visible';
  perform set_config('request.jwt.claim.sub',phones[1]::text,true);
  assert public.quiz_recover(code)#>>'{player,character_id}'='alba','QR and character preserved in reverse transition';
  assert public.get_game_view(code)#>>'{error,code}'='NOT_AUTHORIZED','old Respondelo hidden';
  perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
  assert public.quiz_recover(code) is null,'outsider recovery';
  v:=public.heartbeat_player(rid);
  assert v#>>'{error,code}'='NOT_AUTHORIZED',v::text;
  reset role;
  raise sqlstate 'PT999';
 exception when sqlstate 'PT999' then
  perform set_config('adria.qa_result','PASS: 30 questions, 4 players, both directions, rematch/championship, recovery and access. Rolled back.',false);
 end;
end $test$;
select current_setting('adria.qa_result') as result;
