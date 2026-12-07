-- Bloque 4: estructuras privadas de preguntas extra de podio.
-- No cambia el motor ni publica el desempate hasta instalar las RPC.
create table game_private.podium_tiebreaks (
  game_id uuid primary key references public.games(id) on delete cascade,
  room_id uuid not null references public.rooms(id) on delete cascade,
  tie_groups jsonb not null check (jsonb_typeof(tie_groups)='array'),
  group_index integer not null default 0 check (group_index >= 0),
  rank_to_award integer not null check (rank_to_award >= 1),
  contenders uuid[] not null,
  positions jsonb not null default '{}'::jsonb,
  phase text not null check (phase in ('answering','voting','reveal','resolved')),
  turn integer not null default 0 check (turn >= 0),
  attempt integer not null default 0 check (attempt >= 0),
  deadline timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table game_private.podium_tiebreak_rounds (
  game_id uuid not null references game_private.podium_tiebreaks(game_id) on delete cascade,
  turn integer not null check(turn >= 1),
  question_id uuid references public.questions(id) on delete set null,
  prompt text not null,
  contenders uuid[] not null,
  opened_at timestamptz not null,
  result_player_id uuid references public.players(id) on delete set null,
  resolution text check (resolution in ('votes','single_answer','no_electors','draw_after_retries','no_answers')),
  resolved_at timestamptz,
  primary key(game_id,turn)
);
create table game_private.podium_tiebreak_answers (
  game_id uuid not null,
  turn integer not null,
  player_id uuid not null references public.players(id) on delete cascade,
  answer_text text not null check (length(btrim(answer_text)) between 1 and 200),
  submitted_at timestamptz not null default now(),
  primary key(game_id,turn,player_id),
  foreign key(game_id,turn) references game_private.podium_tiebreak_rounds(game_id,turn) on delete cascade
);
create table game_private.podium_tiebreak_votes (
  game_id uuid not null,
  turn integer not null,
  voter_id uuid not null references public.players(id) on delete cascade,
  chosen_player_id uuid not null references public.players(id) on delete cascade,
  cast_at timestamptz not null default now(),
  primary key(game_id,turn,voter_id),
  foreign key(game_id,turn) references game_private.podium_tiebreak_rounds(game_id,turn) on delete cascade,
  foreign key(game_id,turn,chosen_player_id) references game_private.podium_tiebreak_answers(game_id,turn,player_id)
);
create index podium_tiebreak_rounds_questions on game_private.podium_tiebreak_rounds(question_id);
alter table game_private.podium_tiebreaks enable row level security;
alter table game_private.podium_tiebreak_rounds enable row level security;
alter table game_private.podium_tiebreak_answers enable row level security;
alter table game_private.podium_tiebreak_votes enable row level security;
revoke all on game_private.podium_tiebreaks,game_private.podium_tiebreak_rounds,
  game_private.podium_tiebreak_answers,game_private.podium_tiebreak_votes
  from public,anon,authenticated;
