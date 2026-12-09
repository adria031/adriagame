-- Private data. Clients can access their assignments only through explicit RPC projections.
create table game_private.draw_prompts (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('phrase','wildcard')),
  body text not null check (char_length(body) between 1 and 200),
  unique (kind,body)
);

create table game_private.draw_matches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms on delete cascade,
  created_at timestamptz not null default clock_timestamp(),
  finished_at timestamptz,
  phase text not null check (phase in ('phrase','drawing','description','titles','preview','vote','reveal','scores','finished')),
  step integer not null default 0,
  presentation integer[] not null default '{}',
  chain_length integer not null check (chain_length in (4,6)),
  chain_count integer not null check (chain_count between 1 and 8),
  active_chain integer not null default 1,
  version integer not null default 1,
  deadline timestamptz,
  timings jsonb not null
);
create unique index draw_one_running_match on game_private.draw_matches(room_id) where finished_at is null;
create index draw_matches_history on game_private.draw_matches(room_id, created_at desc);

create table game_private.draw_players (
  match_id uuid not null references game_private.draw_matches on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  seat integer not null check (seat between 0 and 7),
  display_name text not null,
  character_id text,
  accessory_id text,
  points integer not null default 0 check (points>=0),
  primary key (match_id, player_id),
  unique (match_id, seat)
);

create table game_private.draw_turns (
  match_id uuid not null,
  chain integer not null check (chain between 1 and 8),
  step integer not null check (step between 0 and 5),
  player_id uuid not null,
  cue text,
  wildcard boolean not null default false,
  body jsonb,
  draft jsonb,
  draft_revision bigint not null default 0,
  confirmed_at timestamptz,
  primary key (match_id, chain, step),
  unique (match_id, step, player_id),
  foreign key (match_id,player_id) references game_private.draw_players on delete cascade
);

create table game_private.draw_titles (
  id uuid unique default gen_random_uuid(),
  match_id uuid not null,
  chain integer not null check (chain between 1 and 8),
  player_id uuid not null,
  body text check (char_length(body) between 1 and 60),
  primary key (match_id,chain,player_id),
  foreign key (match_id,player_id) references game_private.draw_players on delete cascade
);

create table game_private.draw_votes (
  match_id uuid not null,
  chain integer not null check (chain between 1 and 8),
  player_id uuid not null,
  option_id uuid not null,
  primary key (match_id,chain,player_id),
  foreign key (match_id,player_id) references game_private.draw_players on delete cascade
);

alter table game_private.draw_prompts enable row level security;
alter table game_private.draw_matches enable row level security;
alter table game_private.draw_players enable row level security;
alter table game_private.draw_turns enable row level security;
alter table game_private.draw_titles enable row level security;
alter table game_private.draw_votes enable row level security;

revoke all on game_private.draw_prompts, game_private.draw_matches, game_private.draw_players,
  game_private.draw_turns, game_private.draw_titles, game_private.draw_votes from public, anon, authenticated;
