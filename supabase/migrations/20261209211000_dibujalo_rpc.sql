alter table public.rooms drop constraint rooms_active_mode_check;
alter table public.rooms add constraint rooms_active_mode_check check(active_mode in ('adivinalo','respondelo','dibujalo'));
alter table game_private.draw_matches drop constraint draw_matches_phase_check;
alter table game_private.draw_matches add constraint draw_matches_phase_check
 check (phase in ('intro','phrase','drawing','description','titles','preview','vote','reveal','chain','scores','finished'));

create function public.draw_start(p_room_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare room public.rooms%rowtype; roster uuid[]; match_id uuid;
begin
 select * into room from public.rooms where id=p_room_id and host_user_id=auth.uid()
  and host_seen_at>now()-interval '12 hours' for update;
 if not found or not (room.status='lobby' or (room.status='finished' and room.active_mode='dibujalo')) then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select array_agg(id order by random()) into roster from public.players
 where room_id=room.id and status='active' and last_seen_at>clock_timestamp()-interval '90 seconds';
 if coalesce(cardinality(roster),0) not between 4 and 8 then raise exception 'DRAW_PLAYER_COUNT'; end if;
 match_id:=game_private.draw_create(room.id,roster,2*(least(cardinality(roster),6)/2),cardinality(roster),
 '{"phrase":40,"drawing":75,"description":35,"titles":60,"preview":4,"vote":20,"reveal":2.5,"scores":10}');
 update game_private.draw_matches set phase='intro',deadline=clock_timestamp()+interval '4 seconds' where id=match_id;
 update public.rooms set active_mode='dibujalo',status='playing',updated_at=clock_timestamp() where id=room.id;
 return match_id;
end $$;

create function game_private.draw_member(p_match uuid) returns uuid language sql stable set search_path='' as $$
 select p.id from game_private.draw_players d join public.players p on p.id=d.player_id
 where d.match_id=p_match and p.user_id=auth.uid() and p.status='active'
$$;

create function public.draw_send(p_match uuid,p_version integer,p_kind text,p_value jsonb,p_revision bigint default 1)
returns boolean language plpgsql security definer set search_path='' as $$
declare m game_private.draw_matches%rowtype; player uuid; chosen game_private.draw_options%rowtype; title jsonb;
begin
 perform 1 from public.rooms r join game_private.draw_matches d on d.room_id=r.id
 where d.id=p_match and r.active_mode='dibujalo' and r.status='playing' and r.host_seen_at>now()-interval '12 hours' for update of r;
 if not found then raise exception 'DRAW_ROOM_NOT_READY'; end if;
 select * into m from game_private.draw_matches where id=p_match for update;
 player:=game_private.draw_member(p_match);
 if player is null then raise exception 'DRAW_ACCESS_DENIED'; end if;
 if m.version<>p_version or m.deadline<=clock_timestamp() then raise exception 'DRAW_OUTSIDE_WINDOW'; end if;
 if p_kind in ('draft','confirm') and m.phase in ('phrase','drawing','description') then
   if p_revision is null or p_revision not between 1 and 9007199254740991
     or (p_kind='draft' and m.phase<>'drawing') then raise exception 'INVALID_DRAW_REQUEST'; end if;
   if not game_private.draw_write_turn(m.id,player,m.version,p_value,p_revision,p_kind='confirm') then
     raise exception 'DRAW_ALREADY_SENT'; end if;
 elsif p_kind='titles' and m.phase='titles' then
   if jsonb_typeof(p_value) is distinct from 'array' then raise exception 'INVALID_DRAW_TITLES'; end if;
   if jsonb_array_length(p_value)<>2 then raise exception 'INVALID_DRAW_TITLES'; end if;
   for title in select value from jsonb_array_elements(p_value) loop
     if jsonb_typeof(title->'text') is distinct from 'string' or char_length(btrim(title->>'text')) not between 1 and 60 then
       raise exception 'INVALID_DRAW_TITLES';
     end if;
     update game_private.draw_titles set body=btrim(title->>'text')
       where match_id=m.id and player_id=player and chain=(title->>'chain')::int and body is null;
     if not found then raise exception 'INVALID_DRAW_TITLES'; end if;
   end loop;
 elsif p_kind='vote' and m.phase='vote' then
   select * into chosen from game_private.draw_options
     where id=(p_value#>>'{}')::uuid and match_id=m.id and chain=m.active_chain;
   if not found or player=any(chosen.authors) or game_private.draw_excluded(m.id,m.active_chain,player) then
     raise exception 'DRAW_VOTE_FORBIDDEN';
   end if;
   insert into game_private.draw_votes values(m.id,m.active_chain,player,chosen.id) on conflict do nothing;
   if not found then raise exception 'DRAW_ALREADY_VOTED'; end if;
 else raise exception 'INVALID_DRAW_REQUEST';
 end if;
 return true;
end $$;

create function public.draw_tick(p_match uuid,p_version integer) returns boolean
language plpgsql security definer set search_path='' as $$
declare m game_private.draw_matches%rowtype; next_phase text; duration float8;
begin
 perform 1 from public.rooms r join game_private.draw_matches d on d.room_id=r.id
 where d.id=p_match and r.host_user_id=auth.uid() and r.status='playing' and r.active_mode='dibujalo'
 and r.host_seen_at>now()-interval '12 hours' for update of r;
 if not found then raise exception 'DRAW_ACCESS_DENIED'; end if;
 select * into m from game_private.draw_matches where id=p_match for update;
 if m.version<>p_version or m.phase='finished' then return false; end if;
 if m.phase in ('phrase','drawing','description') then return game_private.draw_advance_chain(m.id,m.version); end if;
 if m.deadline>clock_timestamp() and not (
   (m.phase='titles' and not exists(select from game_private.draw_titles where match_id=m.id and body is null))
   or (m.phase='vote' and not exists (
     select from game_private.draw_players dp join public.players p on p.id=dp.player_id and p.status='active'
     where dp.match_id=m.id and not game_private.draw_excluded(m.id,m.active_chain,dp.player_id)
     and exists(select from game_private.draw_options o where o.match_id=m.id and o.chain=m.active_chain and not dp.player_id=any(o.authors))
     and not exists(select from game_private.draw_votes v where v.match_id=m.id and v.chain=m.active_chain and v.player_id=dp.player_id)
   ))
 ) then return false; end if;
 case m.phase
 when 'intro' then next_phase:='phrase';
 when 'titles' then
   select array_agg(n order by random()) into m.presentation from generate_series(1,m.chain_count) n;
   m.active_chain:=m.presentation[1];
   perform game_private.draw_prepare(m.id,m.active_chain);
   next_phase:='preview';
 when 'preview' then next_phase:='vote';
 when 'vote' then
   perform game_private.draw_score(m.id,m.active_chain);
   update game_private.draw_players dp set points=coalesce((
     select sum(a.points) from game_private.draw_awards a where a.match_id=dp.match_id and a.player_id=dp.player_id),0)
     where dp.match_id=m.id;
   next_phase:='reveal';
 when 'reveal' then next_phase:='chain'; m.step:=0;
 when 'chain' then
   if m.step<m.chain_length-1 then next_phase:='chain'; m.step:=m.step+1;
   elsif m.active_chain=m.presentation[m.chain_count] then next_phase:='scores';
   else
     m.active_chain:=m.presentation[array_position(m.presentation,m.active_chain)+1];
     perform game_private.draw_prepare(m.id,m.active_chain);
     next_phase:='preview';
   end if;
 when 'scores' then
   next_phase:='finished';
   update public.rooms set status='finished',updated_at=clock_timestamp() where id=m.room_id;
 end case;
 duration:=case next_phase when 'finished' then null when 'chain' then 2.5 when 'reveal' then 4
   else (m.timings->>next_phase)::float8 end;
 update game_private.draw_matches set phase=next_phase,step=m.step,active_chain=m.active_chain,presentation=m.presentation,
 version=version+1,deadline=clock_timestamp()+make_interval(secs=>duration),
 finished_at=case when next_phase='finished' then clock_timestamp() end where id=m.id;
 return true;
end $$;

create function public.draw_leave(p_room_id uuid,p_match uuid,p_close boolean)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 update public.rooms r set status=case when p_close then 'closed' else 'lobby' end,
   closed_at=case when p_close then clock_timestamp() end,updated_at=clock_timestamp()
 where r.id=p_room_id and r.host_user_id=auth.uid() and r.active_mode='dibujalo' and r.status='finished'
 and r.host_seen_at>now()-interval '12 hours'
 and p_match=(select id from game_private.draw_matches where room_id=r.id order by created_at desc,id desc limit 1);
 if not found then raise exception 'DRAW_ACCESS_DENIED'; end if;
 return true;
end $$;

revoke all on function game_private.draw_member(uuid) from public,anon,authenticated;
revoke all on function public.draw_start(uuid),public.draw_tick(uuid,integer),public.draw_send(uuid,integer,text,jsonb,bigint),
 public.draw_leave(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function public.draw_start(uuid),public.draw_tick(uuid,integer),public.draw_send(uuid,integer,text,jsonb,bigint),
 public.draw_leave(uuid,uuid,boolean) to authenticated;
