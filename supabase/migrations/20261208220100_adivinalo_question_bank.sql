create table public.quiz_questions (
 id uuid primary key default gen_random_uuid(),
 slug text not null unique,
 category text not null check (category in ('cultura_general','cine_y_series','musica','deportes','ciencia','geografia','historia','espana')),
 type text not null check (type in ('choice4','truefalse','number','order')),
 difficulty smallint not null check (difficulty between 1 and 3),
 prompt text not null check (char_length(btrim(prompt)) between 1 and 110),
 options text[] not null default '{}',
 unit text,
 published boolean not null default false,
 check (array_position(options,null) is null),
 check (case type when 'choice4' then cardinality(options)=4 when 'order' then cardinality(options)=4 when 'truefalse' then options=array['Verdadero','Falso'] else cardinality(options)=0 end),
 check (type <> 'number' or nullif(btrim(unit),'') is not null)
);
create table game_private.quiz_answers (
 question_id uuid primary key references public.quiz_questions(id) on delete cascade,
 solution jsonb not null
);
alter table public.quiz_questions enable row level security;
alter table game_private.quiz_answers enable row level security;
-- All reads go through future phase-aware RPCs; no direct client access.
revoke all on public.quiz_questions from public, anon, authenticated;
revoke all on game_private.quiz_answers from public, anon, authenticated;
create index quiz_questions_selection_idx on public.quiz_questions(category,type,difficulty) where published;

create function game_private.quiz_validate_question()
returns trigger language plpgsql set search_path = '' as $$
begin
 if exists(select 1 from unnest(new.options) as o(value) where char_length(btrim(value)) not between 1 and 32) then
   raise exception 'INVALID_QUIZ_OPTION_LENGTH';
 end if;
 if (select count(distinct lower(btrim(value))) from unnest(new.options) as o(value)) <> cardinality(new.options) then
   raise exception 'DUPLICATE_QUIZ_OPTION';
 end if;
 return new;
end;
$$;
create trigger quiz_validate_question before insert or update on public.quiz_questions
for each row execute function game_private.quiz_validate_question();
revoke all on function game_private.quiz_validate_question() from public, anon, authenticated;
