-- Bloque 4: avance autorizado, plazos y desempates repetidos.
alter table game_private.podium_tiebreak_rounds
  drop constraint podium_tiebreak_rounds_resolution_check;
alter table game_private.podium_tiebreak_rounds
  add constraint podium_tiebreak_rounds_resolution_check
  check (resolution in ('votes','single_answer','no_electors','draw_after_retries','no_answers','retry'));

create function public.podium_tie_advance(p_game_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_state game_private.podium_tiebreaks%rowtype;
  v_now timestamptz := clock_timestamp();
  v_answered integer;
  v_eligible integer;
  v_voted integer;
  v_best integer;
  v_tied uuid[];
  v_winner uuid;
  v_method text;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r join public.games g on g.room_id=r.id
    where g.id=p_game_id and r.host_user_id=v_uid for update of r;
  if not found then return game_private.fail('NOT_AUTHORIZED','No eres el anfitrión'); end if;
  if v_room.status<>'playing' or v_room.host_seen_at<v_now-interval '12 hours'
  then return game_private.fail('ROOM_CLOSED','La sala está cerrada'); end if;
  select * into v_state from game_private.podium_tiebreaks
    where game_id=p_game_id for update;
  if not found then return game_private.fail('INVALID_PHASE','No hay desempate activo'); end if;
  if v_state.phase='resolved' then
    return game_private.done(jsonb_build_object('changed',false,'phase','resolved'));
  end if;

  if v_state.phase='answering' then
    select count(*) into v_answered from game_private.podium_tiebreak_answers
      where game_id=p_game_id and turn=v_state.turn;
    if v_now < v_state.deadline and v_answered < cardinality(v_state.contenders) then
      return game_private.done(jsonb_build_object('changed',false,'phase',v_state.phase));
    end if;
    select count(*) into v_eligible from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and p.status='active'
        and not gp.player_id=any(v_state.contenders);

    if v_answered=0 and v_state.attempt<3 then
      update game_private.podium_tiebreak_rounds set resolution='retry',resolved_at=v_now
        where game_id=p_game_id and turn=v_state.turn;
      perform game_private.podium_tie_schedule(p_game_id,v_now);
    elsif v_answered=0 then
      v_winner := game_private.podium_tie_pick(p_game_id,v_state.turn,v_state.contenders);
      perform game_private.podium_tie_reveal(p_game_id,v_winner,'no_answers',v_now);
    elsif v_eligible=0 then
      select array_agg(player_id) into v_tied
      from game_private.podium_tiebreak_answers where game_id=p_game_id and turn=v_state.turn;
      v_winner := game_private.podium_tie_pick(p_game_id,v_state.turn,v_tied);
      perform game_private.podium_tie_reveal(p_game_id,v_winner,'no_electors',v_now);
    else
      update game_private.podium_tiebreaks
        set phase='voting',deadline=v_now+interval '30 seconds',updated_at=v_now
        where game_id=p_game_id;
    end if;

  elsif v_state.phase='voting' then
    select count(*) into v_eligible from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and p.status='active'
        and not gp.player_id=any(v_state.contenders);
    select count(*) into v_voted from game_private.podium_tiebreak_votes
      where game_id=p_game_id and turn=v_state.turn;
    if v_now<v_state.deadline and v_voted<v_eligible then
      return game_private.done(jsonb_build_object('changed',false,'phase',v_state.phase));
    end if;
    with tallies as (
      select a.player_id,count(v.voter_id)::integer as votes
      from game_private.podium_tiebreak_answers a
      left join game_private.podium_tiebreak_votes v
        on v.game_id=a.game_id and v.turn=a.turn and v.chosen_player_id=a.player_id
      where a.game_id=p_game_id and a.turn=v_state.turn
      group by a.player_id
    ), highest as (
      select max(votes) as total from tallies
    )
    select max(h.total),coalesce(array_agg(t.player_id order by t.player_id),array[]::uuid[])
      into v_best,v_tied
    from highest h join tallies t on t.votes=h.total;

    if v_best>0 and cardinality(v_tied)=1 then
      perform game_private.podium_tie_reveal(p_game_id,v_tied[1],'votes',v_now);
    elsif v_state.attempt<3 then
      update game_private.podium_tiebreak_rounds set resolution='retry',resolved_at=v_now
        where game_id=p_game_id and turn=v_state.turn;
      perform game_private.podium_tie_schedule(p_game_id,v_now);
    else
      if v_best is null or v_best=0 then
        v_tied := v_state.contenders;
      end if;
      v_winner := game_private.podium_tie_pick(p_game_id,v_state.turn,v_tied);
      perform game_private.podium_tie_reveal(p_game_id,v_winner,'draw_after_retries',v_now);
    end if;

  elsif v_state.phase='reveal' then
    if v_now<v_state.deadline then
      return game_private.done(jsonb_build_object('changed',false,'phase','reveal'));
    end if;
    perform game_private.podium_tie_award(p_game_id,v_now);
  else
    return game_private.fail('INVALID_PHASE','Fase desconocida');
  end if;

  perform game_private.phase3b_notify(v_room.id);
  select * into v_state from game_private.podium_tiebreaks where game_id=p_game_id;
  return game_private.done(jsonb_build_object(
    'changed',true,'phase',v_state.phase,'turn',v_state.turn,'deadline',v_state.deadline));
exception when others then
  raise log 'Adria podium tie advance failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo avanzar el desempate');
end
$$;

revoke all on function public.podium_tie_advance(uuid) from public,anon,authenticated;
grant execute on function public.podium_tie_advance(uuid) to authenticated;
