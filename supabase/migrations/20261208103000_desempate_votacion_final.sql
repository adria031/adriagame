-- After TWO tied votes, choose deterministically among the remaining tied options.
-- The result is displayed to everyone as a draw; never mutate points.
alter table game_private.postgame_ballots
  add column resolution_method text
  check(resolution_method in ('majority','draw_after_second_tie'));
CREATE OR REPLACE FUNCTION game_private.close_postgame_ballot(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_ballot game_private.postgame_ballots%rowtype;
  v_eligible integer;
  v_received integer;
  v_best integer;
  v_tied text[];
begin
  select * into v_ballot from game_private.postgame_ballots
    where game_id=p_game_id for update;
  if not found or v_ballot.status not in ('open','runoff') then return false; end if;
  select count(*) into v_eligible
  from public.game_players gp join public.players p on p.id=gp.player_id
  where gp.game_id=p_game_id and p.status='active';
  select count(*) into v_received from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round;
  if p_now < v_ballot.deadline and v_received < v_eligible then return false; end if;

  with per_option as (
    select option.choice, count(v.choice)::integer as votes
    from unnest(v_ballot.options) as option(choice)
    left join game_private.postgame_ballot_votes v
      on v.game_id=p_game_id and v.ballot_round=v_ballot.ballot_round
      and v.choice=option.choice
    group by option.choice
  ), best as (
    select max(votes) as maximum from per_option
  )
  select coalesce(array_agg(p.choice order by array_position(v_ballot.options,p.choice)),array[]::text[]),
    coalesce(max(p.votes),0)
    into v_tied, v_best
  from per_option p cross join best b
  where p.votes=b.maximum;

  if cardinality(v_tied)=1 then
    update game_private.postgame_ballots
      set status='resolved',closed_at=p_now,winning_option=v_tied[1], resolution_method='majority'
      where game_id=p_game_id;
  elsif v_ballot.ballot_round=1 then
    update game_private.postgame_ballots
      set status='runoff',ballot_round=2,options=v_tied,
        opened_at=p_now,deadline=p_now+interval '20 seconds'
      where game_id=p_game_id;
  else
    -- Both democratic ballots tied: deterministic, auditable tiebreak
    -- ONLY among the choices tied for first, with no bias toward finish.
    -- A reproducible SHA-derived draw prevents a deadlocked room.
    update game_private.postgame_ballots
      set status='resolved',closed_at=p_now,
        winning_option=v_tied[1 + (('x'||substring(md5(p_game_id::text || ':postgame:' || array_to_string(v_tied, ',')),1,8))::bit(32)::bigint % cardinality(v_tied))::integer],
        resolution_method='draw_after_second_tie'
      where game_id=p_game_id;
  end if;
  return true;
end
$function$
;
CREATE OR REPLACE FUNCTION public.postgame_ballot_view(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_ballot game_private.postgame_ballots%rowtype;
  v_me uuid;
  v_prior text;
  v_received integer;
  v_eligible integer;
  v_tally jsonb;
begin
  if v_uid is null then return game_private.fail('SESSION_EXPIRED','Sesión no válida'); end if;
  select r.* into v_room from public.rooms r
    join public.games g on g.room_id=r.id where g.id=p_game_id;
  if not found or v_room.status<>'playing' then
    return game_private.fail('ROOM_CLOSED','Sala no disponible');
  end if;
  if v_room.host_user_id<>v_uid then
    select gp.player_id into v_me from public.game_players gp
      join public.players p on p.id=gp.player_id
      where gp.game_id=p_game_id and gp.user_id=v_uid and p.status='active';
    if not found then return game_private.fail('NOT_AUTHORIZED','No perteneces a esta partida'); end if;
  end if;
  select * into v_ballot from game_private.postgame_ballots where game_id=p_game_id;
  if not found then return game_private.done(jsonb_build_object('available',false)); end if;
  select choice into v_prior from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round and player_id=v_me;
  select count(*) into v_received from game_private.postgame_ballot_votes
    where game_id=p_game_id and ballot_round=v_ballot.ballot_round;
  select count(*) into v_eligible from public.game_players gp
    join public.players p on p.id=gp.player_id
    where gp.game_id=p_game_id and p.status='active';

  if v_ballot.status in ('resolved','unresolved') then
    select coalesce(jsonb_object_agg(o.choice,o.votes),'{}'::jsonb) into v_tally
    from (
      select option.choice,count(v.choice)::integer as votes
      from unnest(v_ballot.options) option(choice)
      left join game_private.postgame_ballot_votes v
        on v.game_id=p_game_id and v.ballot_round=v_ballot.ballot_round
        and v.choice=option.choice
      group by option.choice
    ) o;
  else
    v_tally := null;
  end if;
  return game_private.done(jsonb_build_object(
    'available',true,'status',v_ballot.status,'round',v_ballot.ballot_round,
    'options',v_ballot.options,'deadline',v_ballot.deadline,
    'votes_cast',v_received,'eligible',v_eligible,
    'my_vote',v_prior,'winner',v_ballot.winning_option,
    'tally',v_tally,'resolution_method',v_ballot.resolution_method));
exception when others then
  raise log 'Adria postgame ballot view failed SQLSTATE %',SQLSTATE;
  return game_private.fail('INTERNAL_ERROR','No se pudo consultar la votación');
end
$function$
;
