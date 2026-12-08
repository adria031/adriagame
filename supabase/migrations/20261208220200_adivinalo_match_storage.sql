create table game_private.quiz_matches (
 id uuid primary key default gen_random_uuid(),
 room_id uuid not null references public.rooms(id),
 phase text not null default 'round_intro' check (phase in ('round_intro','question','answering','reveal','round_result','finished')),
 question_number integer not null default 1 check (question_number between 1 and 15),
 phase_started_at timestamptz not null default clock_timestamp(),
 phase_deadline timestamptz,
 created_at timestamptz not null default clock_timestamp()
);
create unique index quiz_one_active_match on game_private.quiz_matches(room_id) where phase <> 'finished';
create table game_private.quiz_participants (
 match_id uuid not null references game_private.quiz_matches(id) on delete cascade,
 player_id uuid not null references public.players(id),
 points integer not null default 0 check(points >= 0),
 streak integer not null default 0 check(streak >= 0),
 primary key(match_id,player_id)
);
create table game_private.quiz_schedule (
 match_id uuid not null references game_private.quiz_matches(id) on delete cascade,
 position integer not null check(position between 1 and 15),
 question_id uuid not null references public.quiz_questions(id),
 opened_at timestamptz,
 deadline timestamptz,
 revealed_at timestamptz,
 primary key(match_id,position),
 unique(match_id,question_id),
 check(deadline is null or (opened_at is not null and deadline > opened_at))
);
create table game_private.quiz_responses (
 match_id uuid not null,
 position integer not null,
 player_id uuid not null,
 response jsonb not null,
 received_at timestamptz not null default clock_timestamp(),
 elapsed_ms integer not null check(elapsed_ms >= 0),
 correct boolean,
 awarded_points integer check(awarded_points >= 0),
 primary key(match_id,position,player_id),
 foreign key(match_id,position) references game_private.quiz_schedule(match_id,position) on delete cascade,
 foreign key(match_id,player_id) references game_private.quiz_participants(match_id,player_id) on delete cascade
);
alter table game_private.quiz_matches enable row level security;
alter table game_private.quiz_participants enable row level security;
alter table game_private.quiz_schedule enable row level security;
alter table game_private.quiz_responses enable row level security;
revoke all on game_private.quiz_matches,game_private.quiz_participants,game_private.quiz_schedule,game_private.quiz_responses from public,anon,authenticated;
create index quiz_schedule_history on game_private.quiz_schedule(question_id,match_id);
