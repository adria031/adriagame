-- Bloque 4: priorizar preguntas no vistas en esta sala sin agotar el catalogo.
-- Si todas se han usado, se redistribuyen según el game_id para variar los duelos.
-- Misma cardinalidad, reparto y seguridad que el programador anterior.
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

  with historical as (
    select distinct d.question_id from public.duels d
    join public.games g on g.id=d.game_id
    where g.room_id=(select current.room_id from public.games current where current.id=p_game_id)
      and d.game_id<>p_game_id
  ), candidates as (
    select q.*,exists(select 1 from historical h where h.question_id=q.id) as used,
      md5(p_game_id::text||q.id::text) as shuffle
    from public.questions q where q.published
  ), ring as (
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
  ), reserve as (
    (select q.*,row_number() over(order by used,shuffle) as nslot from candidates q
      where answer_type='free_text' and house_answer is not null order by used,shuffle limit house_ordinary)
    union all
    (select q.*,row_number() over(order by used,shuffle) as nslot from candidates q
      where answer_type='final_triple' and house_answer is not null and house_lines is not null order by used,shuffle limit house_final)
  ), normal as (
    select q.*,row_number() over(partition by answer_type order by used,shuffle) as nslot
    from candidates q where not exists(select 1 from reserve h where h.id=q.id)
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
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '45 seconds'
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$function$
;
