-- Bloque 4: estructura privada de campeonatos.
-- No modifica el juego activo, los puntos de sus duelos ni el unico
-- game_id actual por sala. Solo deja preparado el historial acumulado.
create table game_private.championship_series (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index championship_series_room on game_private.championship_series(room_id, created_at desc);

create table game_private.championship_games (
  series_id uuid not null references game_private.championship_series(id) on delete cascade,
  game_id uuid not null unique references public.games(id) on delete cascade,
  game_number integer not null check (game_number>=1),
  primary key(series_id,game_number)
);
create index championship_games_game on game_private.championship_games(game_id);

alter table game_private.championship_series enable row level security;
alter table game_private.championship_games enable row level security;
revoke all on game_private.championship_series,game_private.championship_games
  from public,anon,authenticated;

-- Solo cuenta resultados archivados una vez por game_id.
-- Las partidas activas entraran en una futura proyeccion separada
-- hasta terminar; no se autorizan escrituras de puntuacion desde cliente.
create function game_private.championship_completed_ranking(p_series_id uuid)
returns jsonb language sql stable security invoker set search_path = ''
as $$
  with roster as (
    select distinct gp.player_id
    from game_private.championship_games cg
    join public.game_players gp on gp.game_id=cg.game_id
    where cg.series_id=p_series_id
  ), totals as (
    select roster.player_id,coalesce(sum(s.points),0)::bigint as points
    from roster
    left join game_private.completed_match_scores s on s.player_id=roster.player_id
      and exists(select 1 from game_private.championship_games cg
        where cg.series_id=p_series_id and cg.game_id=s.game_id)
    group by roster.player_id
  ), positions as (
    select player_id,points,rank() over(order by points desc) as position
    from totals
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id',player_id,'points',points,'rank',position
  ) order by position,player_id),'[]'::jsonb) from positions
$$;
revoke all on function game_private.championship_completed_ranking(uuid)
  from public,anon,authenticated;
