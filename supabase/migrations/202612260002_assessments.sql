-- Phase 3: mock tests (assessments).
-- Authoring, timed attempts, autosave, server-authoritative scoring, expiry and leaderboard.

create table if not exists public.assessments (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.profiles (id) on delete set null,
  title text not null check (char_length(btrim(title)) between 2 and 140),
  description text not null default '' check (char_length(description) <= 2000),
  instructions text check (instructions is null or char_length(instructions) <= 2000),
  duration_minutes integer not null check (duration_minutes between 1 and 240),
  pass_percent numeric(5, 2) not null default 40 check (pass_percent between 0 and 100),
  max_attempts integer not null default 1 check (max_attempts between 1 and 10),
  starts_at timestamptz,
  ends_at timestamptz,
  status text not null default 'draft' check (status in ('draft', 'published', 'closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint assessments_window check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create table if not exists public.assessment_questions (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.assessments (id) on delete cascade,
  position integer not null default 1 check (position between 1 and 500),
  prompt text not null check (char_length(btrim(prompt)) between 2 and 2000),
  kind text not null default 'single' check (kind in ('single', 'multi')),
  marks numeric(6, 2) not null default 1 check (marks > 0 and marks <= 100),
  options jsonb not null,
  correct_keys text[] not null,
  explanation text check (explanation is null or char_length(explanation) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint assessment_questions_one_correct check (kind <> 'single' or cardinality(correct_keys) = 1)
);
create index if not exists assessment_questions_assessment_idx on public.assessment_questions (assessment_id, position, id);

create table if not exists public.assessment_attempts (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.assessments (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  attempt_number integer not null default 1 check (attempt_number between 1 and 20),
  status text not null default 'in_progress' check (status in ('in_progress', 'submitted')),
  started_at timestamptz not null default now(),
  expires_at timestamptz not null,
  submitted_at timestamptz,
  score numeric(8, 2),
  max_score numeric(8, 2),
  percent numeric(5, 2),
  passed boolean,
  created_at timestamptz not null default now(),
  constraint assessment_attempts_unique unique (assessment_id, student_id, attempt_number)
);
create unique index if not exists assessment_attempts_one_open_idx
  on public.assessment_attempts (assessment_id, student_id) where status = 'in_progress';
create index if not exists assessment_attempts_assessment_idx on public.assessment_attempts (assessment_id, status, percent desc);

create table if not exists public.attempt_answers (
  attempt_id uuid not null references public.assessment_attempts (id) on delete cascade,
  question_id uuid not null references public.assessment_questions (id) on delete cascade,
  selected_keys text[] not null default '{}',
  answered_at timestamptz not null default now(),
  primary key (attempt_id, question_id)
);

alter table public.internships
  add column if not exists assessment_id uuid references public.assessments (id) on delete set null;

create trigger assessments_updated_at before update on public.assessments
  for each row execute function private.set_updated_at();
create trigger assessment_questions_updated_at before update on public.assessment_questions
  for each row execute function private.set_updated_at();

alter table public.assessments enable row level security;
alter table public.assessment_questions enable row level security;
alter table public.assessment_attempts enable row level security;
alter table public.attempt_answers enable row level security;

revoke all on public.assessments, public.assessment_questions, public.assessment_attempts, public.attempt_answers from anon, authenticated;
grant all on public.assessments, public.assessment_questions, public.assessment_attempts, public.attempt_answers to service_role;

-- Internal helpers

create or replace function private.score_attempt(p_attempt_id uuid)
returns public.assessment_attempts
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt public.assessment_attempts%rowtype;
  v_assessment public.assessments%rowtype;
  v_q public.assessment_questions%rowtype;
  v_selected text[];
  v_score numeric := 0;
  v_max numeric := 0;
  v_percent numeric := 0;
begin
  select * into v_attempt from public.assessment_attempts where id = p_attempt_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This attempt does not exist.';
  end if;
  if v_attempt.status = 'submitted' then
    return v_attempt;
  end if;

  select * into v_assessment from public.assessments where id = v_attempt.assessment_id;

  for v_q in
    select * from public.assessment_questions
    where assessment_id = v_attempt.assessment_id
    order by position, id
  loop
    v_max := v_max + v_q.marks;
    select coalesce(array_agg(distinct k), '{}') into v_selected
    from public.attempt_answers a
    cross join lateral unnest(a.selected_keys) as k
    where a.attempt_id = v_attempt.id and a.question_id = v_q.id;

    if cardinality(v_selected) > 0
       and v_selected @> v_q.correct_keys
       and v_q.correct_keys @> v_selected then
      v_score := v_score + v_q.marks;
    end if;
  end loop;

  if v_max > 0 then
    v_percent := round((v_score / v_max) * 100, 2);
  end if;

  update public.assessment_attempts
     set status = 'submitted',
         submitted_at = coalesce(submitted_at, now()),
         score = v_score,
         max_score = v_max,
         percent = v_percent,
         passed = v_percent >= coalesce(v_assessment.pass_percent, 0)
   where id = v_attempt.id
  returning * into v_attempt;

  return v_attempt;
end;
$$;

create or replace function private.expire_student_attempts(p_student_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in
    select id from public.assessment_attempts
    where student_id = p_student_id
      and status = 'in_progress'
      and now() > expires_at + interval '120 seconds'
  loop
    perform private.score_attempt(v_id);
  end loop;
end;
$$;

create or replace function private.validate_question_payload(
  p_kind text,
  p_options jsonb,
  p_correct_keys text[]
)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_option jsonb;
  v_key text;
  v_text text;
  v_keys text[] := '{}';
  v_correct text;
begin
  if p_kind not in ('single', 'multi') then
    raise exception 'invalid_input' using detail = 'Question kind must be single or multi.';
  end if;
  if p_options is null or jsonb_typeof(p_options) <> 'array' or jsonb_array_length(p_options) not between 2 and 6 then
    raise exception 'invalid_input' using detail = 'A question needs 2 to 6 options.';
  end if;
  for v_option in select value from jsonb_array_elements(p_options) loop
    if jsonb_typeof(v_option) <> 'object' then
      raise exception 'invalid_input' using detail = 'Each option must have a key and text.';
    end if;
    v_key := btrim(coalesce(v_option ->> 'key', ''));
    v_text := btrim(coalesce(v_option ->> 'text', ''));
    if v_key !~ '^[a-z0-9_-]{1,8}$' then
      raise exception 'invalid_input' using detail = 'Option keys must be short lowercase identifiers.';
    end if;
    if char_length(v_text) not between 1 and 400 then
      raise exception 'invalid_input' using detail = 'Option text must be 1 to 400 characters.';
    end if;
    if v_key = any(v_keys) then
      raise exception 'invalid_input' using detail = 'Option keys must be unique.';
    end if;
    v_keys := array_append(v_keys, v_key);
  end loop;

  if p_correct_keys is null or cardinality(p_correct_keys) = 0 then
    raise exception 'invalid_input' using detail = 'Mark at least one correct option.';
  end if;
  foreach v_correct in array p_correct_keys loop
    if not (v_correct = any(v_keys)) then
      raise exception 'invalid_input' using detail = format('Correct option %s is not one of the options.', v_correct);
    end if;
  end loop;
  if p_kind = 'single' and cardinality(p_correct_keys) <> 1 then
    raise exception 'invalid_input' using detail = 'A single-choice question has exactly one correct option.';
  end if;
end;
$$;

create or replace function private.assessment_has_attempts(p_assessment_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.assessment_attempts where assessment_id = p_assessment_id);
$$;

revoke all on function private.score_attempt(uuid) from public, anon, authenticated;
revoke all on function private.expire_student_attempts(uuid) from public, anon, authenticated;
revoke all on function private.validate_question_payload(text, jsonb, text[]) from public, anon, authenticated;
revoke all on function private.assessment_has_attempts(uuid) from public, anon, authenticated;

-- Admin authoring

create or replace function public.admin_list_assessments()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_items jsonb;
begin
  select coalesce(jsonb_agg(x order by x ->> 'updated_at' desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(a) || jsonb_build_object(
      'question_count', (select count(*) from public.assessment_questions q where q.assessment_id = a.id),
      'total_marks', (select coalesce(sum(q.marks), 0) from public.assessment_questions q where q.assessment_id = a.id),
      'attempt_count', (select count(*) from public.assessment_attempts t where t.assessment_id = a.id and t.status = 'submitted')
    ) as x
    from public.assessments a
    order by a.updated_at desc
    limit 100
  ) s;
  return jsonb_build_object('items', v_items);
end;
$$;

create or replace function public.admin_save_assessment(
  p_assessment_id uuid default null,
  p_title text default null,
  p_description text default null,
  p_instructions text default null,
  p_duration_minutes integer default null,
  p_pass_percent numeric default null,
  p_max_attempts integer default null,
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null,
  p_status text default 'draft'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_title text := btrim(coalesce(p_title, ''));
  v_description text := btrim(coalesce(p_description, ''));
  v_instructions text := nullif(btrim(coalesce(p_instructions, '')), '');
  v_status text := coalesce(p_status, 'draft');
  v_row public.assessments%rowtype;
  v_question_count integer;
begin
  if char_length(v_title) not between 2 and 140 then
    raise exception 'invalid_input' using detail = 'Title must be 2 to 140 characters.';
  end if;
  if char_length(v_description) > 2000 then
    raise exception 'invalid_input' using detail = 'Description must be 2000 characters or fewer.';
  end if;
  if v_instructions is not null and char_length(v_instructions) > 2000 then
    raise exception 'invalid_input' using detail = 'Instructions must be 2000 characters or fewer.';
  end if;
  if p_duration_minutes is null or p_duration_minutes not between 1 and 240 then
    raise exception 'invalid_input' using detail = 'Duration must be between 1 and 240 minutes.';
  end if;
  if p_pass_percent is null or p_pass_percent not between 0 and 100 then
    raise exception 'invalid_input' using detail = 'Pass percent must be between 0 and 100.';
  end if;
  if p_max_attempts is null or p_max_attempts not between 1 and 10 then
    raise exception 'invalid_input' using detail = 'Max attempts must be between 1 and 10.';
  end if;
  if p_starts_at is not null and p_ends_at is not null and p_ends_at <= p_starts_at then
    raise exception 'invalid_input' using detail = 'End time must be after start time.';
  end if;
  if p_ends_at is not null and p_ends_at <= now() and v_status = 'published' then
    raise exception 'invalid_input' using detail = 'End time is already in the past.';
  end if;
  if v_status not in ('draft', 'published', 'closed') then
    raise exception 'invalid_input' using detail = 'Unknown assessment status.';
  end if;

  if p_assessment_id is null then
    insert into public.assessments (
      created_by, title, description, instructions, duration_minutes,
      pass_percent, max_attempts, starts_at, ends_at, status
    )
    values (
      v_uid, v_title, v_description, v_instructions, p_duration_minutes,
      p_pass_percent, p_max_attempts, p_starts_at, p_ends_at, v_status
    )
    returning * into v_row;
  else
    select * into v_row from public.assessments where id = p_assessment_id for update;
    if not found then
      raise exception 'not_found' using detail = 'This assessment does not exist.';
    end if;
    if private.assessment_has_attempts(v_row.id)
       and (v_row.duration_minutes <> p_duration_minutes
            or v_row.pass_percent <> p_pass_percent
            or v_row.max_attempts <> p_max_attempts) then
      raise exception 'assessment_locked' using detail = 'Students have already attempted this test, so duration, pass mark and attempts cannot change.';
    end if;
    update public.assessments
       set title = v_title,
           description = v_description,
           instructions = v_instructions,
           duration_minutes = p_duration_minutes,
           pass_percent = p_pass_percent,
           max_attempts = p_max_attempts,
           starts_at = p_starts_at,
           ends_at = p_ends_at,
           status = v_status
     where id = v_row.id
    returning * into v_row;
  end if;

  if v_status = 'published' then
    select count(*) into v_question_count from public.assessment_questions where assessment_id = v_row.id;
    if v_question_count = 0 then
      raise exception 'invalid_input' using detail = 'Add at least one question before publishing.';
    end if;
  end if;

  perform private.audit(v_uid, 'assessment_saved', 'assessment', v_row.id::text,
    jsonb_build_object('status', v_row.status));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_get_assessment(p_assessment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_row public.assessments%rowtype;
  v_questions jsonb;
begin
  select * into v_row from public.assessments where id = p_assessment_id;
  if not found then
    raise exception 'not_found' using detail = 'This assessment does not exist.';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) order by q.position, q.id), '[]'::jsonb) into v_questions
  from public.assessment_questions q
  where q.assessment_id = v_row.id;
  return jsonb_build_object(
    'assessment', to_jsonb(v_row),
    'questions', v_questions,
    'has_attempts', private.assessment_has_attempts(v_row.id)
  );
end;
$$;

create or replace function public.admin_save_question(
  p_question_id uuid default null,
  p_assessment_id uuid default null,
  p_position integer default 1,
  p_prompt text default null,
  p_kind text default 'single',
  p_marks numeric default 1,
  p_options jsonb default null,
  p_correct_keys text[] default null,
  p_explanation text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_prompt text := btrim(coalesce(p_prompt, ''));
  v_explanation text := nullif(btrim(coalesce(p_explanation, '')), '');
  v_keys text[];
  v_row public.assessment_questions%rowtype;
  v_assessment_id uuid;
begin
  if char_length(v_prompt) not between 2 and 2000 then
    raise exception 'invalid_input' using detail = 'Question prompt must be 2 to 2000 characters.';
  end if;
  if p_position is null or p_position not between 1 and 500 then
    raise exception 'invalid_input' using detail = 'Position must be between 1 and 500.';
  end if;
  if p_marks is null or p_marks <= 0 or p_marks > 100 then
    raise exception 'invalid_input' using detail = 'Marks must be greater than 0 and at most 100.';
  end if;
  if v_explanation is not null and char_length(v_explanation) > 1000 then
    raise exception 'invalid_input' using detail = 'Explanation must be 1000 characters or fewer.';
  end if;
  perform private.validate_question_payload(p_kind, p_options, p_correct_keys);

  select array_agg(distinct k order by k) into v_keys from unnest(p_correct_keys) as k;

  if p_question_id is null then
    if p_assessment_id is null then
      raise exception 'invalid_input' using detail = 'Choose an assessment for this question.';
    end if;
    perform 1 from public.assessments where id = p_assessment_id for update;
    if not found then
      raise exception 'not_found' using detail = 'This assessment does not exist.';
    end if;
    if private.assessment_has_attempts(p_assessment_id) then
      raise exception 'assessment_locked' using detail = 'Students have already attempted this test, so questions cannot change.';
    end if;
    insert into public.assessment_questions (
      assessment_id, position, prompt, kind, marks, options, correct_keys, explanation
    )
    values (p_assessment_id, p_position, v_prompt, p_kind, p_marks, p_options, v_keys, v_explanation)
    returning * into v_row;
  else
    select * into v_row from public.assessment_questions where id = p_question_id for update;
    if not found then
      raise exception 'not_found' using detail = 'This question does not exist.';
    end if;
    if private.assessment_has_attempts(v_row.assessment_id) then
      raise exception 'assessment_locked' using detail = 'Students have already attempted this test, so questions cannot change.';
    end if;
    update public.assessment_questions
       set position = p_position,
           prompt = v_prompt,
           kind = p_kind,
           marks = p_marks,
           options = p_options,
           correct_keys = v_keys,
           explanation = v_explanation
     where id = v_row.id
    returning * into v_row;
    v_assessment_id := v_row.assessment_id;
  end if;

  perform private.audit(v_uid, 'question_saved', 'assessment_question', v_row.id::text,
    jsonb_build_object('assessment_id', v_row.assessment_id));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_delete_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_row public.assessment_questions%rowtype;
begin
  select * into v_row from public.assessment_questions where id = p_question_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This question does not exist.';
  end if;
  if private.assessment_has_attempts(v_row.assessment_id) then
    raise exception 'assessment_locked' using detail = 'Students have already attempted this test, so questions cannot change.';
  end if;
  delete from public.assessment_questions where id = v_row.id;
  perform private.audit(v_uid, 'question_deleted', 'assessment_question', v_row.id::text,
    jsonb_build_object('assessment_id', v_row.assessment_id));
  return jsonb_build_object('deleted', true);
end;
$$;

create or replace function public.admin_list_assessment_attempts(
  p_assessment_id uuid,
  p_limit integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_limit integer := greatest(1, least(coalesce(p_limit, 50), 100));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_items jsonb;
  v_total integer;
begin
  perform private.expire_student_attempts(t.student_id)
  from public.assessment_attempts t
  where t.assessment_id = p_assessment_id and t.status = 'in_progress' and now() > t.expires_at + interval '120 seconds';
  select count(*) into v_total from public.assessment_attempts
  where assessment_id = p_assessment_id and status = 'submitted';
  select coalesce(jsonb_agg(x order by x ->> 'submitted_at' desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(t) || jsonb_build_object('student_name', p.full_name, 'student_email', p.email) as x
    from public.assessment_attempts t
    join public.profiles p on p.id = t.student_id
    where t.assessment_id = p_assessment_id and t.status = 'submitted'
    order by t.submitted_at desc
    limit v_limit offset v_offset
  ) s;
  return jsonb_build_object('items', v_items, 'total', v_total);
end;
$$;

-- Catalog (any signed-in user) and student test list

create or replace function public.list_assessment_catalog()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  return jsonb_build_object(
    'items', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'title', a.title) order by a.title)
      from public.assessments a
      where a.status = 'published'
    ), '[]'::jsonb)
  );
end;
$$;

create or replace function public.list_assessments()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_items jsonb;
begin
  perform private.expire_student_attempts(v_uid);
  select coalesce(jsonb_agg(x order by x ->> 'title'), '[]'::jsonb) into v_items
  from (
    select jsonb_build_object(
      'id', a.id,
      'title', a.title,
      'description', a.description,
      'instructions', a.instructions,
      'duration_minutes', a.duration_minutes,
      'pass_percent', a.pass_percent,
      'max_attempts', a.max_attempts,
      'starts_at', a.starts_at,
      'ends_at', a.ends_at,
      'status', a.status,
      'question_count', (select count(*) from public.assessment_questions q where q.assessment_id = a.id),
      'total_marks', (select coalesce(sum(q.marks), 0) from public.assessment_questions q where q.assessment_id = a.id),
      'attempts_used', (select count(*) from public.assessment_attempts t where t.assessment_id = a.id and t.student_id = v_uid and t.status = 'submitted'),
      'best_percent', (select max(t.percent) from public.assessment_attempts t where t.assessment_id = a.id and t.student_id = v_uid and t.status = 'submitted'),
      'best_passed', coalesce((select bool_or(t.passed) from public.assessment_attempts t where t.assessment_id = a.id and t.student_id = v_uid and t.status = 'submitted'), false),
      'in_progress_attempt_id', (select t.id from public.assessment_attempts t where t.assessment_id = a.id and t.student_id = v_uid and t.status = 'in_progress' limit 1),
      'availability', case
        when a.status <> 'published' then 'closed'
        when a.starts_at is not null and now() < a.starts_at then 'upcoming'
        when a.ends_at is not null and now() >= a.ends_at then 'closed'
        else 'open'
      end
    ) as x
    from public.assessments a
    where a.status = 'published'
  ) s;
  return jsonb_build_object('items', v_items);
end;
$$;

-- Attempt lifecycle

create or replace function public.start_assessment_attempt(p_assessment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_assessment public.assessments%rowtype;
  v_attempt public.assessment_attempts%rowtype;
  v_used integer;
  v_questions jsonb;
  v_answers jsonb;
begin
  perform private.expire_student_attempts(v_uid);

  select * into v_assessment from public.assessments where id = p_assessment_id;
  if not found or v_assessment.status <> 'published' then
    raise exception 'assessment_not_found' using detail = 'This test is not available.';
  end if;
  if v_assessment.starts_at is not null and now() < v_assessment.starts_at then
    raise exception 'assessment_not_open' using detail = 'This test has not opened yet.';
  end if;
  if v_assessment.ends_at is not null and now() >= v_assessment.ends_at then
    raise exception 'assessment_closed' using detail = 'This test window has closed.';
  end if;

  select * into v_attempt from public.assessment_attempts
  where assessment_id = v_assessment.id and student_id = v_uid and status = 'in_progress'
  limit 1;

  if not found then
    select count(*) into v_used from public.assessment_attempts
    where assessment_id = v_assessment.id and student_id = v_uid and status = 'submitted';
    if v_used >= v_assessment.max_attempts then
      raise exception 'attempts_exhausted' using detail = 'You have used all attempts for this test.';
    end if;
    insert into public.assessment_attempts (assessment_id, student_id, attempt_number, expires_at)
    values (v_assessment.id, v_uid, v_used + 1, now() + make_interval(mins => v_assessment.duration_minutes))
    returning * into v_attempt;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', q.id,
    'position', q.position,
    'prompt', q.prompt,
    'kind', q.kind,
    'marks', q.marks,
    'options', q.options
  ) order by q.position, q.id), '[]'::jsonb) into v_questions
  from public.assessment_questions q
  where q.assessment_id = v_assessment.id;

  select coalesce(jsonb_object_agg(a.question_id::text, a.selected_keys), '{}'::jsonb) into v_answers
  from public.attempt_answers a
  where a.attempt_id = v_attempt.id;

  return jsonb_build_object(
    'attempt', to_jsonb(v_attempt),
    'assessment', jsonb_build_object(
      'id', v_assessment.id,
      'title', v_assessment.title,
      'description', v_assessment.description,
      'instructions', v_assessment.instructions,
      'duration_minutes', v_assessment.duration_minutes,
      'pass_percent', v_assessment.pass_percent
    ),
    'questions', v_questions,
    'answers', v_answers
  );
end;
$$;

create or replace function public.save_attempt_answer(
  p_attempt_id uuid,
  p_question_id uuid,
  p_selected_keys text[] default '{}'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_attempt public.assessment_attempts%rowtype;
  v_question public.assessment_questions%rowtype;
  v_option jsonb;
  v_valid text[] := '{}';
  v_key text;
begin
  select * into v_attempt from public.assessment_attempts where id = p_attempt_id for update;
  if not found or v_attempt.student_id <> v_uid then
    raise exception 'not_found' using detail = 'This attempt does not exist.';
  end if;
  if v_attempt.status <> 'in_progress' then
    raise exception 'attempt_submitted' using detail = 'This attempt has already been submitted.';
  end if;
  if now() > v_attempt.expires_at + interval '120 seconds' then
    perform private.score_attempt(v_attempt.id);
    raise exception 'attempt_expired' using detail = 'Time is up for this test.';
  end if;

  select * into v_question from public.assessment_questions
  where id = p_question_id and assessment_id = v_attempt.assessment_id;
  if not found then
    raise exception 'not_found' using detail = 'This question is not part of the test.';
  end if;

  foreach v_key in array coalesce(p_selected_keys, '{}') loop
    for v_option in select value from jsonb_array_elements(v_question.options) loop
      if (v_option ->> 'key') = v_key and not (v_key = any(v_valid)) then
        v_valid := array_append(v_valid, v_key);
      end if;
    end loop;
  end loop;

  if v_question.kind = 'single' and cardinality(v_valid) > 1 then
    v_valid := array[v_valid[1]];
  end if;

  insert into public.attempt_answers (attempt_id, question_id, selected_keys, answered_at)
  values (v_attempt.id, v_question.id, v_valid, now())
  on conflict (attempt_id, question_id) do update
    set selected_keys = excluded.selected_keys,
        answered_at = now();

  return jsonb_build_object('saved', true, 'selected_keys', v_valid, 'answered_at', now());
end;
$$;

create or replace function private.attempt_result_json(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt public.assessment_attempts%rowtype;
  v_assessment public.assessments%rowtype;
  v_questions jsonb;
begin
  select * into v_attempt from public.assessment_attempts where id = p_attempt_id;
  select * into v_assessment from public.assessments where id = v_attempt.assessment_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', q.id,
    'position', q.position,
    'prompt', q.prompt,
    'kind', q.kind,
    'marks', q.marks,
    'options', q.options,
    'correct_keys', q.correct_keys,
    'selected_keys', coalesce(a.selected_keys, '{}'),
    'is_correct', cardinality(coalesce(a.selected_keys, '{}')) > 0
      and coalesce(a.selected_keys, '{}') @> q.correct_keys
      and q.correct_keys @> coalesce(a.selected_keys, '{}'),
    'earned', case
      when cardinality(coalesce(a.selected_keys, '{}')) > 0
        and coalesce(a.selected_keys, '{}') @> q.correct_keys
        and q.correct_keys @> coalesce(a.selected_keys, '{}') then q.marks
      else 0
    end,
    'explanation', q.explanation
  ) order by q.position, q.id), '[]'::jsonb) into v_questions
  from public.assessment_questions q
  left join public.attempt_answers a on a.question_id = q.id and a.attempt_id = v_attempt.id
  where q.assessment_id = v_attempt.assessment_id;

  return jsonb_build_object(
    'attempt', to_jsonb(v_attempt),
    'assessment', jsonb_build_object(
      'id', v_assessment.id,
      'title', v_assessment.title,
      'pass_percent', v_assessment.pass_percent,
      'duration_minutes', v_assessment.duration_minutes
    ),
    'questions', v_questions
  );
end;
$$;

create or replace function public.submit_assessment_attempt(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_attempt public.assessment_attempts%rowtype;
begin
  select * into v_attempt from public.assessment_attempts where id = p_attempt_id for update;
  if not found or v_attempt.student_id <> v_uid then
    raise exception 'not_found' using detail = 'This attempt does not exist.';
  end if;
  perform private.score_attempt(v_attempt.id);
  return private.attempt_result_json(v_attempt.id);
end;
$$;

create or replace function public.get_attempt_result(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_attempt public.assessment_attempts%rowtype;
begin
  select * into v_attempt from public.assessment_attempts where id = p_attempt_id;
  if not found or v_attempt.student_id <> v_uid then
    raise exception 'not_found' using detail = 'This attempt does not exist.';
  end if;
  if v_attempt.status = 'in_progress' then
    if now() <= v_attempt.expires_at + interval '120 seconds' then
      raise exception 'attempt_in_progress' using detail = 'This attempt is still in progress.';
    end if;
    v_attempt := private.score_attempt(v_attempt.id);
  end if;
  return private.attempt_result_json(v_attempt.id);
end;
$$;

create or replace function public.get_assessment_leaderboard(p_assessment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_assessment public.assessments%rowtype;
  v_items jsonb;
  v_me jsonb;
begin
  perform private.expire_student_attempts(v_uid);
  select * into v_assessment from public.assessments where id = p_assessment_id;
  if not found or v_assessment.status = 'draft' then
    raise exception 'assessment_not_found' using detail = 'This test is not available.';
  end if;
  if v_assessment.ends_at is not null and now() < v_assessment.ends_at then
    return jsonb_build_object('available', false, 'opens_at', v_assessment.ends_at);
  end if;

  with best as (
    select distinct on (t.student_id) t.student_id, t.percent, t.submitted_at, t.attempt_number
    from public.assessment_attempts t
    where t.assessment_id = p_assessment_id and t.status = 'submitted'
    order by t.student_id, t.percent desc, t.submitted_at asc
  ),
  ranked as (
    select b.student_id, b.percent, b.submitted_at,
           row_number() over (order by b.percent desc, b.submitted_at asc, b.student_id) as rank
    from best b
  )
  select
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'rank', r.rank,
        'student_id', r.student_id,
        'student_name', p.full_name,
        'percent', r.percent,
        'submitted_at', r.submitted_at
      ) order by r.rank)
      from (select * from ranked order by rank limit 50) r
      join public.profiles p on p.id = r.student_id
    ), '[]'::jsonb),
    (
      select jsonb_build_object('rank', r.rank, 'percent', r.percent, 'submitted_at', r.submitted_at)
      from ranked r where r.student_id = v_uid
    )
  into v_items, v_me;

  return jsonb_build_object(
    'available', true,
    'assessment_id', p_assessment_id,
    'items', v_items,
    'me', v_me
  );
end;
$$;

-- Recruiter hooks

create or replace function public.set_internship_assessment(
  p_internship_id uuid,
  p_assessment_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.internships%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_row from public.internships where id = p_internship_id for update;
  if not found or not private.owns_internship(v_row.id) then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or is not available.';
  end if;
  if p_assessment_id is not null and not exists (
    select 1 from public.assessments a where a.id = p_assessment_id and a.status = 'published'
  ) then
    raise exception 'assessment_not_found' using detail = 'Choose a published test.';
  end if;
  update public.internships set assessment_id = p_assessment_id where id = v_row.id returning * into v_row;
  return private.recruiter_internship_json(v_row);
end;
$$;

create or replace function public.get_applicant_test_scores(p_application_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_items jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_app from public.applications where id = p_application_id;
  if not found or not (private.owns_internship(v_app.internship_id) or private.is_admin()) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  perform private.expire_student_attempts(v_app.student_id);

  select coalesce(jsonb_agg(jsonb_build_object(
    'assessment_id', x.assessment_id,
    'title', x.title,
    'pass_percent', x.pass_percent,
    'best_percent', x.best_percent,
    'passed', x.best_passed,
    'attempts_used', x.attempts_used,
    'latest_submitted_at', x.latest_submitted_at,
    'attached_to_internship', x.attached_to_internship
  ) order by x.latest_submitted_at desc), '[]'::jsonb) into v_items
  from (
    select t.assessment_id, a.title, a.pass_percent,
           max(t.percent) as best_percent,
           coalesce(bool_or(t.passed), false) as best_passed,
           count(*) as attempts_used,
           max(t.submitted_at) as latest_submitted_at,
           (t.assessment_id = (select i.assessment_id from public.internships i where i.id = v_app.internship_id)) as attached_to_internship
    from public.assessment_attempts t
    join public.assessments a on a.id = t.assessment_id
    where t.student_id = v_app.student_id and t.status = 'submitted'
    group by t.assessment_id, a.title, a.pass_percent
  ) x;

  return jsonb_build_object('items', v_items);
end;
$$;

-- Grants

revoke all on function public.admin_list_assessments() from public, anon;
revoke all on function public.admin_save_assessment(uuid, text, text, text, integer, numeric, integer, timestamptz, timestamptz, text) from public, anon;
revoke all on function public.admin_get_assessment(uuid) from public, anon;
revoke all on function public.admin_save_question(uuid, uuid, integer, text, text, numeric, jsonb, text[], text) from public, anon;
revoke all on function public.admin_delete_question(uuid) from public, anon;
revoke all on function public.admin_list_assessment_attempts(uuid, integer, integer) from public, anon;
revoke all on function public.list_assessment_catalog() from public, anon;
revoke all on function public.list_assessments() from public, anon;
revoke all on function public.start_assessment_attempt(uuid) from public, anon;
revoke all on function public.save_attempt_answer(uuid, uuid, text[]) from public, anon;
revoke all on function public.submit_assessment_attempt(uuid) from public, anon;
revoke all on function public.get_attempt_result(uuid) from public, anon;
revoke all on function public.get_assessment_leaderboard(uuid) from public, anon;
revoke all on function public.set_internship_assessment(uuid, uuid) from public, anon;
revoke all on function public.get_applicant_test_scores(uuid) from public, anon;
revoke all on function private.attempt_result_json(uuid) from public, anon, authenticated;

grant execute on function public.admin_list_assessments() to authenticated, service_role;
grant execute on function public.admin_save_assessment(uuid, text, text, text, integer, numeric, integer, timestamptz, timestamptz, text) to authenticated, service_role;
grant execute on function public.admin_get_assessment(uuid) to authenticated, service_role;
grant execute on function public.admin_save_question(uuid, uuid, integer, text, text, numeric, jsonb, text[], text) to authenticated, service_role;
grant execute on function public.admin_delete_question(uuid) to authenticated, service_role;
grant execute on function public.admin_list_assessment_attempts(uuid, integer, integer) to authenticated, service_role;
grant execute on function public.list_assessment_catalog() to authenticated, service_role;
grant execute on function public.list_assessments() to authenticated, service_role;
grant execute on function public.start_assessment_attempt(uuid) to authenticated, service_role;
grant execute on function public.save_attempt_answer(uuid, uuid, text[]) to authenticated, service_role;
grant execute on function public.submit_assessment_attempt(uuid) to authenticated, service_role;
grant execute on function public.get_attempt_result(uuid) to authenticated, service_role;
grant execute on function public.get_assessment_leaderboard(uuid) to authenticated, service_role;
grant execute on function public.set_internship_assessment(uuid, uuid) to authenticated, service_role;
grant execute on function public.get_applicant_test_scores(uuid) to authenticated, service_role;
