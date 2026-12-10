-- Vuelta atrás de 20261210200000_fiesta_voice_timing y 20261210210000_dibujalo_cadena_corta.
begin;
create or replace function game_private.fiesta_duration(p_match uuid, p_phase text)
returns interval language sql stable set search_path to '' as $$
  select make_interval(secs => case p_phase
    when 'welcome' then 9
    when 'parade' then 5 * (select count(*) from game_private.fiesta_players where match_id = p_match)
    when 'rules' then 16
    when 'ball' then 10
    when 'drop' then 9
    when 'surprise' then 5
    when 'announce' then 6
    when 'standings' then 25
    when 'final_intro' then 10
    when 'final_show' then 15
    when 'final_vote' then 20
    when 'final_reveal' then 15
    when 'podium' then 18
    when 'awards' then greatest(1, 8 * (select count(distinct award) from game_private.fiesta_awards where match_id = p_match))
    else 0 end)
$$;

create or replace function public.fiesta_state(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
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
  latest := case when m.phase in ('final_intro','final_show','final_vote','final_reveal','podium','awards','finished') then 4
    else (select coalesce(max(stage_no), 0) from game_private.fiesta_stages where match_id = m.id and finished_at is not null) end;

  result := jsonb_build_object('id', m.id, 'phase', m.phase, 'version', m.version, 'deadline', m.deadline,
    'phase_started_at', m.phase_started_at, 'server_now', statement_timestamp(), 'paused', m.paused_remaining is not null,
    'stage_no', m.stage_no, 'series_no', m.series_no, 'me', me, 'host', host, 'double_pending', m.double_pending,
    'surprises', to_jsonb(m.surprises), 'parade_seconds', 5,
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
          and s.player_id = fp.player_id and s.stage_no = latest and latest <= 3),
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
        from unnest(array['respondelo','adivinalo','dibujalo','doble','rebote']) x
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
          'stars', coalesce((select s.stars from game_private.fiesta_stars s where s.match_id = m.id and s.stage_no = 4
            and s.category = c.category and s.player_id = c.author_id), 0)) else '{}'::jsonb end
        order by c.number) from game_private.fiesta_final_candidates c
        where c.match_id = m.id and c.category = v_category), '[]'::jsonb) end));
  end if;

  if m.phase in ('awards','finished') then
    result := result || jsonb_build_object('awards', coalesce((select jsonb_agg(jsonb_build_object('award', a.award,
      'players', a.players, 'value', a.value) order by array_position(array['picasso','engano','cerebrito','payaso','remontada','alma'], a.award))
      from (select award, jsonb_agg(player_id) as players, max(value) as value from game_private.fiesta_awards
        where match_id = m.id group by award) a), '[]'::jsonb));
  end if;
  return result;
end $$;

create or replace function public.fiesta_start(p_room_id uuid, p_kind text default 'new')
returns uuid language plpgsql security definer set search_path to '' as $$
declare room public.rooms%rowtype; roster uuid[]; previous game_private.fiesta_matches%rowtype; new_id uuid;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into room from public.rooms where id = p_room_id and host_user_id = auth.uid()
    and host_seen_at > now() - interval '12 hours' for update;
  if not found then raise exception 'HOST_REQUIRED'; end if;
  if p_kind not in ('new','rematch','championship') then raise exception 'FIESTA_INVALID_KIND'; end if;
  select * into previous from game_private.fiesta_matches where room_id = room.id and closed_at is null for update;
  if found then
    if previous.phase <> 'finished' then raise exception 'FIESTA_ACTIVE'; end if;
    update game_private.fiesta_matches set closed_at = clock_timestamp() where id = previous.id;
  elsif room.status <> 'lobby' then
    raise exception 'FIESTA_ROOM_NOT_READY';
  end if;
  select array_agg(id order by joined_at, id) into roster from public.players
    where room_id = room.id and status = 'active' and user_id <> room.host_user_id
      and last_seen_at > clock_timestamp() - interval '90 seconds';
  if coalesce(cardinality(roster), 0) < 3 then raise exception 'FIESTA_PLAYER_COUNT'; end if;
  insert into game_private.fiesta_matches(room_id, series_id, series_no, deadline)
    values (room.id,
      case when p_kind = 'championship' and previous.id is not null then previous.series_id else gen_random_uuid() end,
      case when p_kind = 'championship' and previous.id is not null then previous.series_no + 1 else 1 end,
      clock_timestamp() + interval '9 seconds')
    returning id into new_id;
  insert into game_private.fiesta_players(match_id, player_id, seat, display_name, character_id, accessory_id)
    select new_id, p.id, r.position, p.display_name, p.character_id, p.accessory_id
    from unnest(roster) with ordinality r(id, position) join public.players p on p.id = r.id;
  update public.games set is_current = false where room_id = room.id and is_current;
  update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = room.id;
  return new_id;
end $$;

create or replace function game_private.draw_launch(p_room uuid, p_roster uuid[], p_stage uuid)
returns uuid language plpgsql set search_path to '' as $function$
declare match_id uuid;
begin
  match_id := game_private.draw_create(p_room, p_roster, greatest(4, 2*(least(cardinality(p_roster),6)/2)),
    cardinality(p_roster), game_private.draw_default_timings());
  update game_private.draw_matches set phase='intro', deadline=clock_timestamp()+interval '4 seconds',
    fiesta_stage=p_stage where id=match_id;
  update public.rooms set active_mode='dibujalo', status='playing', updated_at=clock_timestamp() where id=p_room;
  return match_id;
end $function$;
alter table game_private.fiesta_matches drop column opening_kind;
commit;
