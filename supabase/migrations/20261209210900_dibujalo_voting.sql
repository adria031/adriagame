create table game_private.draw_options (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references game_private.draw_matches on delete cascade,
  chain integer not null,
  number integer not null check(number between 1 and 6),
  body text not null,
  original boolean not null,
  authors uuid[] not null,
  unique(match_id,chain,number)
);
create table game_private.draw_awards (
  match_id uuid not null references game_private.draw_matches on delete cascade,
  chain integer not null,
  player_id uuid not null,
  reason text not null,
  quantity integer not null,
  points integer not null,
  primary key(match_id,chain,player_id,reason)
);
alter table game_private.draw_options enable row level security;
alter table game_private.draw_awards enable row level security;
revoke all on game_private.draw_options,game_private.draw_awards from public,anon,authenticated;

create function game_private.draw_normalize(value text) returns text
language sql immutable set search_path='' as $$
 select btrim(regexp_replace(regexp_replace(lower(regexp_replace(normalize(value,NFD),U&'[\0300-\036f]','','g')),
 '[^[:alnum:][:space:]]','','g'),'[[:space:]]+',' ','g'))
$$;

create function game_private.draw_excluded(p_match uuid,p_chain integer,p_player uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(select from game_private.draw_turns
    where match_id=p_match and chain=p_chain and step in (0,1) and player_id=p_player)
$$;

create function game_private.draw_prepare(p_match uuid,p_chain integer) returns void
language sql set search_path='' as $$
  with candidates as (
    select body#>>'{}' body,player_id,step=0 original,true required
    from game_private.draw_turns where match_id=p_match and chain=p_chain and step%2=0
    union all
    select body,player_id,false,false from game_private.draw_titles
      where match_id=p_match and chain=p_chain and body is not null
  ), groups as (
    select (array_agg(body order by original desc,required desc,body))[1] body,
      bool_or(original) original,bool_or(required) required,array_agg(distinct player_id) authors
    from candidates where body is not null group by game_private.draw_normalize(body)
  ), chosen as (
    select * from groups order by required desc,random() limit 6
  )
  insert into game_private.draw_options(match_id,chain,number,body,original,authors)
  select p_match,p_chain,row_number() over(order by random()),body,original,authors from chosen
$$;

create function game_private.draw_score(p_match uuid,p_chain integer) returns void
language sql set search_path='' as $$
 with choices as (
   select v.player_id,o.original,o.authors
   from game_private.draw_votes v join game_private.draw_options o on o.id=v.option_id
   where v.match_id=p_match and v.chain=p_chain
 ), exact_matches as (
   select t.player_id,t.body#>>'{}' body from game_private.draw_turns t
   where t.match_id=p_match and t.chain=p_chain and t.step>0 and t.step%2=0 and not t.wildcard
   union all select t.player_id,t.body from game_private.draw_titles t
   where t.match_id=p_match and t.chain=p_chain and t.body is not null
 ), events as (
   select player_id,'correct' reason,1000 points from choices where original
   union all select unnest(authors),'fooled',500 from choices where not original
   union all select t.player_id,case when t.step=0 then 'original' else 'final_artist' end,300
     from choices cross join game_private.draw_turns t
     join game_private.draw_matches m on m.id=t.match_id
     where choices.original and t.match_id=p_match and t.chain=p_chain and t.step in (0,m.chain_length-1)
   union all select e.player_id,'exact',500 from exact_matches e join game_private.draw_options o
     on o.match_id=p_match and o.chain=p_chain and o.original
     and game_private.draw_normalize(o.body)=game_private.draw_normalize(e.body)
 )
 insert into game_private.draw_awards(match_id,chain,player_id,reason,quantity,points)
 select p_match,p_chain,player_id,reason,count(*),sum(points) from events group by player_id,reason
 on conflict do nothing
$$;

revoke all on function game_private.draw_normalize(text),game_private.draw_excluded(uuid,integer,uuid),
 game_private.draw_prepare(uuid,integer),game_private.draw_score(uuid,integer) from public,anon,authenticated;
