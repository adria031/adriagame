-- Bloque 4: esquema aditivo para la decision colectiva posterior al podio.
-- No inicia una votacion ni afecta al motor actual hasta integrarse con RPCs.
create table game_private.postgame_ballots (
  game_id uuid primary key references public.games(id) on delete cascade,
  room_id uuid not null references public.rooms(id) on delete cascade,
  status text not null default 'open'
    check (status in ('open', 'runoff', 'resolved', 'unresolved')),
  ballot_round smallint not null default 1 check (ballot_round between 1 and 2),
  options text[] not null default array['rematch','championship','finish']::text[],
  opened_at timestamptz not null default now(),
  deadline timestamptz not null,
  closed_at timestamptz,
  winning_option text check (winning_option in ('rematch','championship','finish')),
  constraint postgame_ballots_options_valid check (
    array_length(options,1) between 2 and 3
    and options <@ array['rematch','championship','finish']::text[]
    and options[1] <> options[2]
    and (array_length(options,1)=2 or (options[3] <> options[1] and options[3] <> options[2]))
  ),
  constraint postgame_ballots_state_valid check (
    (status in ('open','runoff') and closed_at is null and winning_option is null)
    or (status='resolved' and closed_at is not null and winning_option is not null)
    or (status='unresolved' and closed_at is not null and winning_option is null)
  )
);

create table game_private.postgame_ballot_votes (
  game_id uuid not null references game_private.postgame_ballots(game_id) on delete cascade,
  ballot_round smallint not null check (ballot_round between 1 and 2),
  player_id uuid not null,
  choice text not null check (choice in ('rematch','championship','finish')),
  cast_at timestamptz not null default now(),
  primary key (game_id,ballot_round,player_id),
  foreign key (game_id,player_id) references public.game_players(game_id,player_id) on delete cascade
);
create index postgame_votes_tally
  on game_private.postgame_ballot_votes(game_id,ballot_round,choice);
alter table game_private.postgame_ballots enable row level security;
alter table game_private.postgame_ballot_votes enable row level security;
revoke all on game_private.postgame_ballots, game_private.postgame_ballot_votes
  from public, anon, authenticated;
