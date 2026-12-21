-- Quién ha votado a quién, como en Adivínalo y Mentiroso: al revelar un duelo de Respóndelo (suelto o en la Fiesta)
-- y en la votación final de la Fiesta, cada opción trae la lista de jugadores que la votaron («voters»).
-- Solo en la revelación: mientras se vota sigue sin saberse nada.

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
        'points',case o.label when 'A' then v.points_a else v.points_b end,
        'voters',coalesce((select jsonb_agg(dv.voter_player_id order by dv.submitted_at,dv.voter_player_id)
          from public.duel_votes dv where dv.duel_id=d.id and dv.choice=o.label),'[]'::jsonb)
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
        'points',case o.label when 'A' then v.points_a else v.points_b end,
        'voters',coalesce((select jsonb_agg(dv.voter_player_id order by dv.submitted_at,dv.voter_player_id)
          from public.duel_votes dv where dv.duel_id=d.id and dv.choice=o.label),'[]'::jsonb)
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

CREATE OR REPLACE FUNCTION public.fiesta_state(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare room public.rooms%rowtype; m game_private.fiesta_matches%rowtype; host boolean; me uuid; result jsonb;
  v_category text; shown boolean; current_stage game_private.fiesta_stages%rowtype; latest integer;
begin
  if auth.uid() is null then return null; end if;
  select * into room from public.rooms where id = p_room_id and status in ('playing','finished')
    and host_seen_at > now() - interval '12 hours';
  if not found then return null; end if;
  select * into m from game_private.fiesta_matches where room_id = room.id and closed_at is null;
  if not found then return null; end if;
  host := room.host_user_id = auth.uid();
  me := game_private.fiesta_member(m.id);
  if not host and me is null then return null; end if;
  select * into current_stage from game_private.fiesta_stages where match_id = m.id and stage_no = m.stage_no;
  latest := case when m.phase in ('final_intro','final_show','final_vote','final_reveal','podium','awards','finished') then 5
    else (select coalesce(max(stage_no), 0) from game_private.fiesta_stages where match_id = m.id and finished_at is not null) end;

  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'phase_started_at', m.phase_started_at, 'server_now', statement_timestamp(), 'paused', m.paused_remaining is not null,
    'stage_no', m.stage_no, 'series_no', m.series_no, 'opening_kind', m.opening_kind, 'me', me, 'host', host, 'double_pending', m.double_pending,
    'surprises', to_jsonb(m.surprises), 'parade_seconds', 8,
    'stage', case when current_stage.id is null then null else jsonb_build_object('mode', current_stage.mode,
      'doubled', current_stage.doubled, 'child_id', current_stage.child_id, 'skipped', current_stage.skipped,
      'finished', current_stage.finished_at is not null) end,
    'stages', coalesce((select jsonb_agg(jsonb_build_object('stage_no', s.stage_no, 'mode', s.mode, 'doubled', s.doubled,
      'finished', s.finished_at is not null, 'skipped', s.skipped) order by s.stage_no)
      from game_private.fiesta_stages s where s.match_id = m.id), '[]'::jsonb),
    'players', (select jsonb_agg(jsonb_build_object('player_id', fp.player_id, 'display_name', fp.display_name,
        'character_id', fp.character_id, 'accessory_id', fp.accessory_id, 'seat', fp.seat,
        'connected', p.status = 'active' and p.last_seen_at > clock_timestamp() - interval '30 seconds',
        'stars', now_r.stars, 'rank', now_r.rank, 'previous_rank', before_r.rank, 'wins', now_r.wins,
        'gained', coalesce((select sum(s.stars) from game_private.fiesta_stars s where s.match_id = m.id
          and s.player_id = fp.player_id and s.stage_no = latest), 0),
        'gained_position', (select min(s.position) from game_private.fiesta_stars s where s.match_id = m.id
          and s.player_id = fp.player_id and s.stage_no = latest and latest <= 4),
        'series_stars', (select coalesce(sum(s.stars), 0) from game_private.fiesta_stars s
          join game_private.fiesta_matches x on x.id = s.match_id
          where x.series_id = m.series_id and x.series_no <= m.series_no and s.player_id = fp.player_id))
        order by now_r.rank, fp.seat)
      from game_private.fiesta_players fp
      join public.players p on p.id = fp.player_id
      join game_private.fiesta_ranking(m.id, latest) now_r on now_r.player_id = fp.player_id
      join game_private.fiesta_ranking(m.id, greatest(latest - 1, 0)) before_r on before_r.player_id = fp.player_id
      where fp.match_id = m.id));

  if m.phase in ('ball','drop','surprise','announce') then
    result := result || jsonb_build_object('ball', case when m.phase = 'ball'
      then m.ball - 'target' - 'slot' - 'seed' - 'covered' else m.ball end
      || jsonb_build_object('covered_now', (select coalesce(jsonb_agg(game_private.fiesta_slot(x)), '[]'::jsonb)
        from unnest(array['respondelo','adivinalo','mentiroso','dibujalo','doble','rebote']) x
        where exists(select from game_private.fiesta_stages s where s.match_id = m.id and s.mode = x and s.stage_no < m.stage_no)
          or (x = any(m.surprises) and not (m.phase = 'surprise' and m.ball->>'target' = x)))));
  end if;

  if m.phase in ('final_intro','final_show','final_vote','final_reveal') then
    v_category := m.final_categories[m.final_index + 1];
    shown := m.phase = 'final_reveal';
    result := result || jsonb_build_object('final', jsonb_build_object('categories', to_jsonb(m.final_categories),
      'index', m.final_index, 'category', v_category,
      'voted', (select candidate_id from game_private.fiesta_final_votes where match_id = m.id and category = v_category and voter_id = me),
      'votes_cast', (select count(*) from game_private.fiesta_final_votes where match_id = m.id and category = v_category),
      'candidates', case when m.phase = 'final_intro' then '[]'::jsonb else coalesce((select jsonb_agg(
        jsonb_build_object('id', c.id, 'number', c.number, 'payload', c.payload, 'mine', c.author_id = me)
        || case when shown then jsonb_build_object('author_id', c.author_id,
          'votes', (select count(*) from game_private.fiesta_final_votes v where v.candidate_id = c.id),
          'voters', coalesce((select jsonb_agg(v.voter_id order by v.voter_id) from game_private.fiesta_final_votes v where v.candidate_id = c.id), '[]'::jsonb),
          'stars', coalesce((select s.stars from game_private.fiesta_stars s where s.match_id = m.id and s.stage_no = 5
            and s.category = c.category and s.player_id = c.author_id), 0)) else '{}'::jsonb end
        order by c.number) from game_private.fiesta_final_candidates c
        where c.match_id = m.id and c.category = v_category), '[]'::jsonb) end));
  end if;

  if m.phase in ('awards','finished') then
    result := result || jsonb_build_object('awards', coalesce((select jsonb_agg(jsonb_build_object('award', a.award,
      'players', a.players, 'value', a.value) order by array_position(array['engano','picasso','cerebrito','payaso','remontada','alma'], a.award))
      from (select award, jsonb_agg(player_id) as players, max(value) as value from game_private.fiesta_awards
        where match_id = m.id group by award) a), '[]'::jsonb));
  end if;
  return result;
end $function$;
