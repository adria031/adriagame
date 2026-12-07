-- Bloque 4: historial privado aditivo.
-- Conserva el contrato de la partida unica por sala hasta que el motor
-- de revancha y sus lecturas se migren juntos. No altera salas ni juegos.
create table game_private.completed_matches (
  game_id uuid primary key references public.games(id) on delete cascade,
  room_id uuid not null references public.rooms(id) on delete cascade,
  archived_at timestamptz not null default now()
);
create index completed_matches_by_room
  on game_private.completed_matches(room_id, archived_at desc);

create table game_private.completed_match_scores (
  game_id uuid not null references game_private.completed_matches(game_id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  points bigint not null check (points >= 0),
  original_rank integer not null check (original_rank >= 1),
  primary key (game_id, player_id)
);

alter table game_private.completed_matches enable row level security;
alter table game_private.completed_match_scores enable row level security;
revoke all on game_private.completed_matches, game_private.completed_match_scores
  from public, anon, authenticated;

-- Only an internal trusted caller may archive. The lock and PK enforce
-- exactly one snapshot per completed match. Replay is a no-op.
create function game_private.archive_finished_match(p_game_id uuid)
returns boolean language plpgsql security invoker set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_phase text;
  v_ranking jsonb;
  v_inserted integer;
begin
  select * into v_game from public.games where id=p_game_id for update;
  if not found then return false; end if;
  select phase into v_phase from public.match_runs where game_id=p_game_id;
  if v_phase is distinct from 'finished' then return false; end if;

  insert into game_private.completed_matches(game_id,room_id)
    values(p_game_id,v_game.room_id) on conflict(game_id) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then return false; end if;

  v_ranking := game_private.match_ranking(p_game_id,3::smallint);
  insert into game_private.completed_match_scores(game_id,player_id,points,original_rank)
    select p_game_id, (item->>'player_id')::uuid,
      (item->>'points')::bigint, (item->>'rank')::integer
    from jsonb_array_elements(v_ranking) item;
  return true;
end
$$;

revoke all on function game_private.archive_finished_match(uuid)
  from public, anon, authenticated;
