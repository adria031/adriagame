-- La Gran Fiesta:
-- · Al pulsar Jugar, cuenta atrás de 6 s (3, 2, 1, ¡a jugar!) antes de la bienvenida.
-- · Cuando La Bola elige juego, después del anuncio llega «Cómo se juega» (22 s) con los pasos de ese juego,
--   en la tele y en los móviles, y solo entonces empieza el juego.
alter table game_private.fiesta_matches drop constraint fiesta_matches_phase_check,
  add constraint fiesta_matches_phase_check check (phase in ('countdown','welcome','parade','rules','ball','drop','surprise',
    'announce','howto','playing','standings','final_intro','final_show','final_vote','final_reveal','podium','awards','finished'));

create or replace function game_private.fiesta_duration(p_match uuid, p_phase text)
returns interval language sql stable set search_path to '' as $$
  select make_interval(secs => case p_phase
    when 'countdown' then 6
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
$$;

create or replace function game_private.fiesta_advance(p_match uuid)
returns boolean language plpgsql set search_path to '' as $$
declare m game_private.fiesta_matches%rowtype; next_phase text; dropper uuid; st game_private.fiesta_stages%rowtype;
begin
  select * into m from game_private.fiesta_matches where id = p_match for update;
  case m.phase
  when 'countdown' then next_phase := 'welcome';
  when 'welcome' then next_phase := 'parade';
  when 'parade' then next_phase := 'rules';
  when 'rules', 'standings' then
    if m.phase = 'standings' and m.stage_no >= 3 then
      m.final_categories := game_private.fiesta_build_final(m.id);
      m.final_index := 0;
      next_phase := 'final_intro';
    else
      m.stage_no := m.stage_no + 1;
      m.drop_no := 0;
      if m.stage_no = 1 then
        select fp.player_id into dropper from game_private.fiesta_players fp where fp.match_id = m.id order by random() limit 1;
      else
        select r.player_id into dropper from game_private.fiesta_ranking(m.id, 3) r
          join public.players p on p.id = r.player_id
          order by r.rank desc, (p.status = 'active') desc, random() limit 1;
      end if;
      m.ball := jsonb_build_object('dropper', dropper,
        'character_id', (select character_id from game_private.fiesta_players where match_id = m.id and player_id = dropper),
        'accessory_id', (select accessory_id from game_private.fiesta_players where match_id = m.id and player_id = dropper));
      next_phase := 'ball';
    end if;
  when 'ball', 'surprise' then
    m.ball := game_private.fiesta_draw_ball(m);
    m.drop_no := m.drop_no + 1;
    next_phase := 'drop';
  when 'drop' then
    if m.ball->>'target' in ('doble','rebote') then
      m.surprises := m.surprises || (m.ball->>'target');
      if m.ball->>'target' = 'doble' then m.double_pending := true; end if;
      next_phase := 'surprise';
    else
      insert into game_private.fiesta_stages(match_id, stage_no, mode, doubled)
        values (m.id, m.stage_no, m.ball->>'target', m.double_pending) on conflict do nothing;
      m.double_pending := false;
      next_phase := 'announce';
    end if;
  when 'announce' then next_phase := 'howto';
  when 'howto' then
    update game_private.fiesta_matches set stage_no = m.stage_no where id = m.id;
    if game_private.fiesta_launch(m.id) then
      next_phase := 'playing';
    else
      perform game_private.fiesta_award_stage(m.id, m.stage_no);
      next_phase := 'standings';
    end if;
  when 'playing' then
    select * into st from game_private.fiesta_stages where match_id = m.id and stage_no = m.stage_no;
    if not game_private.fiesta_stage_finished(st.id) then return false; end if;
    perform game_private.fiesta_award_stage(m.id, m.stage_no);
    if st.mode = 'respondelo' then update public.games set is_current = false where id = st.child_id; end if;
    update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = m.room_id;
    next_phase := 'standings';
  when 'final_intro', 'final_reveal' then
    if m.phase = 'final_reveal' then m.final_index := m.final_index + 1; end if;
    next_phase := case when m.final_index < cardinality(m.final_categories) then 'final_show' else 'podium' end;
  when 'final_show' then next_phase := 'final_vote';
  when 'final_vote' then
    perform game_private.fiesta_award_category(m.id, m.final_categories[m.final_index + 1]);
    next_phase := 'final_reveal';
  when 'podium' then
    perform game_private.fiesta_build_awards(m.id);
    next_phase := case when exists(select from game_private.fiesta_awards where match_id = m.id) then 'awards' else 'finished' end;
  when 'awards' then next_phase := 'finished';
  else return false;
  end case;

  update game_private.fiesta_matches set phase = next_phase, version = version + 1, phase_started_at = clock_timestamp(),
    deadline = case when next_phase in ('playing','finished') then null
      else clock_timestamp() + game_private.fiesta_duration(m.id, next_phase) end,
    paused_remaining = null, stage_no = m.stage_no, drop_no = m.drop_no, ball = m.ball, surprises = m.surprises,
    double_pending = m.double_pending, final_categories = m.final_categories, final_index = m.final_index,
    finished_at = case when next_phase = 'finished' then clock_timestamp() end
  where id = m.id;
  return true;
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
  insert into game_private.fiesta_matches(room_id, series_id, series_no, opening_kind, phase, deadline)
    values (room.id,
      case when p_kind = 'championship' and previous.id is not null then previous.series_id else gen_random_uuid() end,
      case when p_kind = 'championship' and previous.id is not null then previous.series_no + 1 else 1 end,
      p_kind, 'countdown', clock_timestamp() + game_private.fiesta_duration(null, 'countdown'))
    returning id into new_id;
  insert into game_private.fiesta_players(match_id, player_id, seat, display_name, character_id, accessory_id)
    select new_id, p.id, r.position, p.display_name, p.character_id, p.accessory_id
    from unnest(roster) with ordinality r(id, position) join public.players p on p.id = r.id;
  update public.games set is_current = false where room_id = room.id and is_current;
  update public.rooms set status = 'playing', active_mode = 'fiesta', updated_at = clock_timestamp() where id = room.id;
  return new_id;
end $$;
