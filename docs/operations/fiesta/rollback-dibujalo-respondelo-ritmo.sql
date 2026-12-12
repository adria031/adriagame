-- Vuelta atrás de las migraciones del 12/12/2026:
--   20261212200000_dibujalo_segun_jugadores, 20261212210000_fiesta_final_sin_repetidas,
--   20261212220000_respondelo_cuatro_rondas, 20261212230000_fiesta_respondelo_ultimo, 20261212240000_fiesta_ritmo.
-- Devuelve las funciones exactamente a como estaban (copiadas de la base de datos antes del cambio).
-- Las restricciones solo se pueden restaurar si no hay partidas con cadena de 2 pasos ni con ronda 4.
begin;

CREATE OR REPLACE FUNCTION game_private.draw_excluded(p_match uuid, p_chain integer, p_player uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select exists(select from game_private.draw_turns
    where match_id=p_match and chain=p_chain and step in (0,1) and player_id=p_player)
$function$;

CREATE OR REPLACE FUNCTION game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster < 3 or p_length not in (4,6)
    or p_chains not between 1 and roster
    or (select count(distinct id) from unnest(p_players) id)<>roster
    or (select count(*) from public.players where room_id=p_room and id=any(p_players) and status='active')<>roster
    or exists (
      select from unnest(array['phrase','drawing','description','titles','preview','vote','reveal','scores']) phase
      where coalesce((p_timings->>phase)::numeric,0) not between 1 and 300
    ) then
    raise exception 'INVALID_DRAW_CONFIGURATION';
  end if;
  insert into game_private.draw_matches(room_id, phase, chain_length, chain_count, timings, deadline)
  values(p_room,'phrase',p_length,p_chains,p_timings,clock_timestamp()+make_interval(secs=>(p_timings->>'phrase')::float8))
  returning id into new_match;

  insert into game_private.draw_players(match_id,player_id,seat,display_name,character_id,accessory_id)
  select new_match,p.id,roster_row.position-1,p.display_name,p.character_id,p.accessory_id
  from unnest(p_players) with ordinality roster_row(id,position) join public.players p using(id);

  insert into game_private.draw_turns(match_id,chain,step,player_id)
  select new_match,chain,step,p_players[1+(chain-1+step)%roster]
  from generate_series(1,p_chains) chain cross join generate_series(0,p_length-1) step;

  with cues as (
    select body,row_number() over () as chain from (
      select body from game_private.draw_prompts p where kind='phrase' and active
      order by exists(select from game_private.draw_turns t join game_private.draw_matches dm on dm.id=t.match_id
        where dm.room_id=p_room and t.step=0 and t.cue=p.body), random() limit p_chains
    ) chosen
  )
  update game_private.draw_turns t set cue=cues.body from cues
  where t.match_id=new_match and t.step=0 and t.chain=cues.chain;

  insert into game_private.draw_titles(match_id,chain,player_id)
  select new_match,chain,p_players[1+(chain-1+offset_in_chain)%roster]
  from generate_series(1,p_chains) chain cross join (
    -- Adivinan la frase dos jugadores que no la conocen: ni el autor (posición 0) ni el primer dibujante (posición 1).
    -- Con 3 jugadores solo queda uno por dibujo.
    select k from generate_series(2,roster-1) k order by k limit 2
  ) offsets(offset_in_chain);
  return new_match;
end $function$;

CREATE OR REPLACE FUNCTION game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, 4, cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;

CREATE OR REPLACE FUNCTION game_private.draw_prepare(p_match uuid, p_chain integer)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  with candidates as (
    select body#>>'{}' body,player_id,step=0 original,true required
    from game_private.draw_turns where match_id=p_match and chain=p_chain and step%2=0
      and (step=0 or not game_private.draw_guess_match(body#>>'{}', game_private.draw_original(p_match,p_chain)))
    union all
    select body,player_id,false,false from game_private.draw_titles
      where match_id=p_match and chain=p_chain and body is not null
        and not game_private.draw_guess_match(body, game_private.draw_original(p_match,p_chain))
  ), groups as (
    select (array_agg(body order by original desc,required desc,body))[1] body,
      bool_or(original) original,bool_or(required) required,array_agg(distinct player_id) authors
    from candidates where body is not null group by game_private.draw_normalize(body)
  ), chosen as (
    select * from groups order by required desc,random() limit 6
  )
  insert into game_private.draw_options(match_id,chain,number,body,original,authors)
  select p_match,p_chain,row_number() over(order by random()),body,original,authors from chosen
$function$;

CREATE OR REPLACE FUNCTION game_private.draw_score(p_match uuid, p_chain integer)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 with choices as (
   select v.player_id,o.original,o.authors
   from game_private.draw_votes v join game_private.draw_options o on o.id=v.option_id
   where v.match_id=p_match and v.chain=p_chain
 ), guesses as (
   select t.player_id from game_private.draw_titles t
   where t.match_id=p_match and t.chain=p_chain
     and game_private.draw_guess_match(t.body, game_private.draw_original(p_match,p_chain))
     and not game_private.draw_excluded(p_match,p_chain,t.player_id)
 ), hits as (
   select player_id from choices where original union all select player_id from guesses
 ), events as (
   select player_id,'correct' reason,1000 points from choices where original
   union all select player_id,'guessed',1000 from guesses
   union all select unnest(authors),'fooled',500 from choices where not original
   union all select t.player_id,case when t.step=0 then 'original' else 'final_artist' end,300
     from hits cross join game_private.draw_turns t
     join game_private.draw_matches m on m.id=t.match_id
     where t.match_id=p_match and t.chain=p_chain and t.step in (0,m.chain_length-1)
   union all select t.player_id,'exact',500 from game_private.draw_turns t
     where t.match_id=p_match and t.chain=p_chain and t.step>0 and t.step%2=0 and not t.wildcard
       and game_private.draw_guess_match(t.body#>>'{}', game_private.draw_original(p_match,p_chain))
       -- Quien ya vio la frase original (autor y primer dibujante) no puede ganar ¡Clavado! copiándola.
       and not game_private.draw_excluded(p_match,p_chain,t.player_id)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_build_final(p_match uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare resp uuid; quiz uuid; draw uuid; cats text[] := '{}';
begin
  select child_id into resp from game_private.fiesta_stages where match_id = p_match and mode = 'respondelo' and not skipped;
  select child_id into quiz from game_private.fiesta_stages where match_id = p_match and mode = 'adivinalo' and not skipped;
  select child_id into draw from game_private.fiesta_stages where match_id = p_match and mode = 'dibujalo' and not skipped;

  if not exists(select from game_private.fiesta_final_candidates where match_id = p_match) then
    -- La respuesta de la noche: las más votadas, una por autor si es posible.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'respuesta', row_number() over (order by k.extra, k.votes desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'text', k.answer_text, 'lines', to_jsonb(k.lines), 'votes', k.votes)
    from (
      select x.*, (row_number() over (partition by x.player_id order by x.votes desc, x.r) > 1) as extra
      from (
        select a.player_id, d.prompt_snapshot as prompt, a.answer_text, a.lines, random() as r,
          (select count(*) from public.duel_votes dv where dv.duel_id = d.id
            and dv.choice = case when (a.player_id = d.player_a_id) <> coalesce(v.swapped, false) then 'A' else 'B' end) as votes
        from public.duels d
        join public.duel_voting v on v.duel_id = d.id
        join public.answers a on a.duel_id = d.id and a.player_id in (d.player_a_id, d.player_b_id)
        where d.game_id = resp
      ) x where x.votes > 0
    ) k order by k.extra, k.votes desc, k.r limit 3;

    -- El dibujo de la noche: dibujos finales de cadenas con votos, al azar.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'dibujo', row_number() over (order by c.r), c.player_id,
      jsonb_build_object('drawing', c.body, 'phrase', c.phrase)
    from (
      select t.player_id, t.body, o.body as phrase, random() as r
      from game_private.draw_turns t
      join game_private.draw_matches dm on dm.id = t.match_id
      join game_private.draw_options o on o.match_id = t.match_id and o.chain = t.chain and o.original
      where t.match_id = draw and t.step = dm.chain_length - 1 and t.body is not null
        and exists(select from game_private.draw_votes dv where dv.match_id = t.match_id and dv.chain = t.chain)
      order by r limit 3
    ) c;

    -- El patinazo de la noche: las respuestas más alejadas en «¿Cuánto crees?» y las fallidas de las
    -- preguntas que más gente falló. Humor amable: solo se muestra la respuesta.
    insert into game_private.fiesta_final_candidates(match_id, category, number, author_id, payload)
    select p_match, 'patinazo', row_number() over (order by k.extra, k.score desc, k.r), k.player_id,
      jsonb_build_object('prompt', k.prompt, 'wrong', k.wrong, 'correct', k.correct)
    from (
      select w.*, (row_number() over (partition by w.player_id order by w.score desc, w.r) > 1) as extra
      from (
        select r.player_id, q.prompt, random() as r,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, r.response) as wrong,
          game_private.fiesta_quiz_text(q.type, q.options, q.unit, a.solution) as correct,
          case when q.type = 'number' then
            1000 + abs((trim(both '"' from r.response::text))::numeric - (trim(both '"' from a.solution::text))::numeric)
              / greatest(abs((trim(both '"' from a.solution::text))::numeric), 1)
          else (select count(*) filter (where not coalesce(x.correct, false))::numeric / count(*)
                from game_private.quiz_responses x where x.match_id = r.match_id and x.position = r.position) end as score
        from game_private.quiz_responses r
        join game_private.quiz_schedule s on s.match_id = r.match_id and s.position = r.position
        join public.quiz_questions q on q.id = s.question_id
        join game_private.quiz_answers a on a.question_id = q.id
        where r.match_id = quiz and r.correct is false and q.type in ('number','choice4','truefalse')
          and r.response is not null and r.response <> 'null'::jsonb
      ) w where w.wrong is not null and w.wrong <> w.correct
    ) k order by k.extra, k.score desc, k.r limit 3;
  end if;

  select coalesce(array_agg(c order by array_position(array['respuesta','dibujo','patinazo'], c)), '{}') into cats
  from (select category as c from game_private.fiesta_final_candidates where match_id = p_match
        group by category having count(*) >= 2) x;
  return cats;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_award_category(p_match uuid, p_category text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  insert into game_private.fiesta_stars(match_id, stage_no, category, player_id, position, stars)
  select p_match, 4, p_category, author_id, min(pos), max((array[6,4,2])[pos])
  from (
    select c.author_id, (rank() over (order by count(v.voter_id) desc))::integer as pos, count(v.voter_id) as votes
    from game_private.fiesta_final_candidates c
    left join game_private.fiesta_final_votes v on v.candidate_id = c.id
    where c.match_id = p_match and c.category = p_category
    group by c.id, c.author_id
  ) ranked where votes > 0 and pos <= 3
  group by author_id
  on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_draw_ball(m game_private.fiesta_matches)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare available text[]; spare text[]; target text; covered integer[];
begin
  select coalesce(array_agg(x), '{}') into available from unnest(array['respondelo','adivinalo','dibujalo']) x
    where not exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x);
  select coalesce(array_agg(x), '{}') into spare from unnest(array['doble','rebote']) x where not x = any(m.surprises);
  if m.drop_no = 0 and cardinality(spare) > 0 and random() < 0.25 then
    target := spare[1 + floor(random() * cardinality(spare))::integer];
  else
    target := available[1 + floor(random() * cardinality(available))::integer];
  end if;
  select coalesce(array_agg(game_private.fiesta_slot(x) order by 1), '{}') into covered
    from unnest(array['respondelo','adivinalo','dibujalo','doble','rebote']) x
    where not x = any(available) and not (x = any(array['doble','rebote']) and x = any(spare));
  return m.ball || jsonb_build_object('target', target, 'slot', game_private.fiesta_slot(target),
    'seed', floor(random() * 2147483000)::bigint, 'covered', to_jsonb(covered), 'drop', m.drop_no + 1);
end $function$;

CREATE OR REPLACE FUNCTION game_private.fiesta_duration(p_match uuid, p_phase text)
 RETURNS interval
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select make_interval(secs => case p_phase
    when 'countdown' then 7
    when 'welcome' then 13
    when 'parade' then 4 + 8 * (select count(*) from game_private.fiesta_players where match_id = p_match)
    when 'rules' then 26
    when 'ball' then 11
    when 'drop' then 9
    when 'surprise' then 6
    when 'announce' then 11
    when 'howto' then 22
    when 'standings' then 25
    when 'final_intro' then 18
    when 'final_show' then 15
    when 'final_vote' then 20
    when 'final_reveal' then 15
    when 'podium' then 22
    when 'awards' then (6 + 9 * (select count(distinct award) from game_private.fiesta_awards where match_id = p_match))
    else 0 end)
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

alter table game_private.draw_matches drop constraint draw_matches_chain_length_check,
  add constraint draw_matches_chain_length_check check (chain_length in (4,6));
alter table public.games drop constraint games_round_number_check,
  add constraint games_round_number_check check (round_number between 1 and 3);
alter table public.duels drop constraint duels_round_number_check,
  add constraint duels_round_number_check check (round_number between 1 and 3);
commit;
