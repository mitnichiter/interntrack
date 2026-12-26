-- Phase 4: mock interviews and recruitment interviews.
-- Admin-managed mock slots (row-locked booking), recruiter-scheduled interviews,
-- structured feedback and interview outcome tied to the application lifecycle.

create table if not exists public.interview_slots (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.profiles (id) on delete set null,
  interviewer_name text not null check (char_length(btrim(interviewer_name)) between 2 and 120),
  interviewer_title text check (interviewer_title is null or char_length(interviewer_title) <= 120),
  starts_at timestamptz not null,
  duration_minutes integer not null default 30 check (duration_minutes between 15 and 120),
  notes text check (notes is null or char_length(notes) <= 500),
  meeting_room text not null unique,
  status text not null default 'open' check (status in ('open', 'booked', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists interview_slots_open_idx on public.interview_slots (status, starts_at);

create table if not exists public.interviews (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('mock', 'recruitment')),
  slot_id uuid references public.interview_slots (id) on delete set null,
  application_id uuid references public.applications (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  recruiter_id uuid references public.profiles (id) on delete set null,
  interviewer_name text not null check (char_length(btrim(interviewer_name)) between 2 and 120),
  scheduled_at timestamptz not null,
  duration_minutes integer not null default 30 check (duration_minutes between 15 and 120),
  meeting_room text not null,
  status text not null default 'scheduled' check (status in ('scheduled', 'completed', 'cancelled', 'no_show')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint interviews_mock_has_student check (kind <> 'mock' or student_id is not null)
);
create unique index if not exists interviews_one_scheduled_recruitment_idx
  on public.interviews (application_id) where kind = 'recruitment' and status = 'scheduled';
create index if not exists interviews_student_idx on public.interviews (student_id, scheduled_at desc);
create index if not exists interviews_recruiter_idx on public.interviews (recruiter_id, scheduled_at desc);
create index if not exists interviews_slot_idx on public.interviews (slot_id) where slot_id is not null;

create table if not exists public.interview_feedback (
  id uuid primary key default gen_random_uuid(),
  interview_id uuid not null unique references public.interviews (id) on delete cascade,
  reviewer_id uuid references public.profiles (id) on delete set null,
  rating integer not null check (rating between 1 and 5),
  strengths text check (strengths is null or char_length(strengths) <= 1000),
  improvements text check (improvements is null or char_length(improvements) <= 1000),
  final_score numeric(5, 2) check (final_score is null or final_score between 0 and 100),
  recommendation text check (recommendation is null or recommendation in ('select', 'hold', 'reject')),
  created_at timestamptz not null default now()
);

create trigger interview_slots_updated_at before update on public.interview_slots
  for each row execute function private.set_updated_at();
create trigger interviews_updated_at before update on public.interviews
  for each row execute function private.set_updated_at();

alter table public.interview_slots enable row level security;
alter table public.interviews enable row level security;
alter table public.interview_feedback enable row level security;

revoke all on public.interview_slots, public.interviews, public.interview_feedback from anon, authenticated;
grant all on public.interview_slots, public.interviews, public.interview_feedback to service_role;

-- Internal helpers

create or replace function private.interview_json(p_interview public.interviews)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select to_jsonb(p_interview) || jsonb_build_object(
    'feedback', (
      select to_jsonb(f) from public.interview_feedback f where f.interview_id = p_interview.id
    ),
    'internship_title', (
      select i.title from public.applications a join public.internships i on i.id = a.internship_id
      where a.id = p_interview.application_id
    ),
    'company_name', (
      select c.name from public.applications a
      join public.internships i on i.id = a.internship_id
      join public.companies c on c.id = i.company_id
      where a.id = p_interview.application_id
    ),
    'application_status', (
      select a.status::text from public.applications a where a.id = p_interview.application_id
    )
  );
$$;

create or replace function private.owns_application(p_application_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.applications a
    where a.id = p_application_id and private.owns_internship(a.internship_id)
  );
$$;

revoke all on function private.interview_json(public.interviews) from public, anon, authenticated;
revoke all on function private.owns_application(uuid) from public, anon, authenticated;

-- Admin slot management (mock interviews)

create or replace function public.admin_create_interview_slot(
  p_interviewer_name text,
  p_interviewer_title text default null,
  p_starts_at timestamptz default null,
  p_duration_minutes integer default 30,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_name text := btrim(coalesce(p_interviewer_name, ''));
  v_title text := nullif(btrim(coalesce(p_interviewer_title, '')), '');
  v_notes text := nullif(btrim(coalesce(p_notes, '')), '');
  v_id uuid := gen_random_uuid();
  v_row public.interview_slots%rowtype;
begin
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input' using detail = 'Interviewer name must be 2 to 120 characters.';
  end if;
  if v_title is not null and char_length(v_title) > 120 then
    raise exception 'invalid_input' using detail = 'Interviewer title must be 120 characters or fewer.';
  end if;
  if p_starts_at is null or p_starts_at <= now() then
    raise exception 'invalid_input' using detail = 'Slot start time must be in the future.';
  end if;
  if p_duration_minutes is null or p_duration_minutes not between 15 and 120 then
    raise exception 'invalid_input' using detail = 'Duration must be between 15 and 120 minutes.';
  end if;
  if v_notes is not null and char_length(v_notes) > 500 then
    raise exception 'invalid_input' using detail = 'Notes must be 500 characters or fewer.';
  end if;

  insert into public.interview_slots (id, created_by, interviewer_name, interviewer_title, starts_at, duration_minutes, notes, meeting_room)
  values (v_id, v_uid, v_name, v_title, p_starts_at, p_duration_minutes, v_notes, 'it-' || replace(v_id::text, '-', ''))
  returning * into v_row;

  perform private.audit(v_uid, 'interview_slot_created', 'interview_slot', v_row.id::text, '{}'::jsonb);
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_cancel_interview_slot(p_slot_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_row public.interview_slots%rowtype;
begin
  select * into v_row from public.interview_slots where id = p_slot_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This slot does not exist.';
  end if;
  if v_row.status = 'booked' then
    raise exception 'slot_state_conflict' using detail = 'This slot is booked. Cancel the interview instead.';
  end if;
  update public.interview_slots set status = 'cancelled' where id = v_row.id returning * into v_row;
  perform private.audit(v_uid, 'interview_slot_cancelled', 'interview_slot', v_row.id::text, '{}'::jsonb);
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_list_interview_slots()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_items jsonb;
begin
  select coalesce(jsonb_agg(x order by x ->> 'starts_at' desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(s) || jsonb_build_object(
      'student_id', i.student_id,
      'student_name', p.full_name,
      'interview_id', i.id
    ) as x
    from public.interview_slots s
    left join public.interviews i on i.slot_id = s.id and i.status <> 'cancelled'
    left join public.profiles p on p.id = i.student_id
    order by s.starts_at desc
    limit 150
  ) t;
  return jsonb_build_object('items', v_items);
end;
$$;

-- Student: open slots, booking and cancellation

create or replace function public.list_open_interview_slots()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_items jsonb;
begin
  select coalesce(jsonb_agg(to_jsonb(s) - 'created_by' - 'meeting_room' order by s.starts_at), '[]'::jsonb) into v_items
  from public.interview_slots s
  where s.status = 'open' and s.starts_at > now();
  return jsonb_build_object('items', v_items);
end;
$$;

create or replace function public.book_interview_slot(p_slot_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_slot public.interview_slots%rowtype;
  v_id uuid := gen_random_uuid();
  v_row public.interviews%rowtype;
begin
  select * into v_slot from public.interview_slots where id = p_slot_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This slot does not exist.';
  end if;
  if v_slot.status <> 'open' or v_slot.starts_at <= now() then
    raise exception 'slot_unavailable' using detail = 'This slot is no longer available.';
  end if;

  if exists (
    select 1 from public.interviews i
    where i.student_id = v_uid
      and i.status = 'scheduled'
      and i.scheduled_at < v_slot.starts_at + make_interval(mins => v_slot.duration_minutes)
      and i.scheduled_at + make_interval(mins => i.duration_minutes) > v_slot.starts_at
  ) then
    raise exception 'slot_conflict' using detail = 'You already have an interview at this time.';
  end if;

  update public.interview_slots set status = 'booked' where id = v_slot.id;

  insert into public.interviews (
    id, kind, slot_id, student_id, interviewer_name, scheduled_at, duration_minutes, meeting_room
  )
  values (
    v_id, 'mock', v_slot.id, v_uid, v_slot.interviewer_name, v_slot.starts_at, v_slot.duration_minutes,
    v_slot.meeting_room
  )
  returning * into v_row;

  perform private.notify(
    v_uid,
    'interview',
    'Mock interview booked',
    'Your mock interview with ' || v_slot.interviewer_name || ' is confirmed.',
    jsonb_build_object('interview_id', v_row.id)
  );
  if v_slot.created_by is not null then
    perform private.notify(
      v_slot.created_by,
      'interview',
      'Mock interview booked',
      'A student booked your mock interview slot.',
      jsonb_build_object('interview_id', v_row.id, 'slot_id', v_slot.id)
    );
  end if;

  return private.interview_json(v_row);
end;
$$;

create or replace function public.cancel_interview(p_interview_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.interviews%rowtype;
  v_app public.applications%rowtype;
  v_is_admin boolean := private.is_admin();
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_row from public.interviews where id = p_interview_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This interview does not exist.';
  end if;
  if not (v_row.student_id = v_uid or v_row.recruiter_id = v_uid or v_is_admin) then
    raise exception 'forbidden' using detail = 'You cannot change this interview.';
  end if;
  if v_row.status <> 'scheduled' then
    raise exception 'interview_state_conflict' using detail = 'Only scheduled interviews can be cancelled.';
  end if;
  if v_row.kind = 'mock' and v_row.student_id = v_uid and not v_is_admin
     and v_row.scheduled_at - now() < interval '6 hours' then
    raise exception 'cancel_window_passed' using detail = 'Mock interviews can only be cancelled at least 6 hours in advance.';
  end if;
  if v_row.kind = 'recruitment' and v_row.student_id = v_uid and not v_is_admin then
    raise exception 'forbidden' using detail = 'Contact the recruiter to reschedule a recruitment interview.';
  end if;
  if v_row.status = 'scheduled' and v_row.scheduled_at <= now() then
    raise exception 'interview_state_conflict' using detail = 'This interview time has already passed.';
  end if;

  if v_row.slot_id is not null then
    update public.interview_slots set status = 'open' where id = v_row.slot_id;
  end if;
  update public.interviews
     set status = 'cancelled', slot_id = null
   where id = v_row.id
  returning * into v_row;

  if v_row.kind = 'recruitment' and v_row.application_id is not null then
    select * into v_app from public.applications where id = v_row.application_id for update;
    if v_app.status = 'interview_scheduled' then
      update public.applications set status = 'shortlisted', version = version + 1 where id = v_app.id returning * into v_app;
      insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
      values (v_app.id, 'interview_scheduled', 'shortlisted', v_uid, 'Interview cancelled; back to shortlist.');
    end if;
  end if;

  if v_row.student_id <> v_uid then
    perform private.notify(
      v_row.student_id,
      'interview',
      'Interview cancelled',
      'An interview scheduled for ' || to_char(v_row.scheduled_at, 'DD Mon YYYY HH24:MI') || ' was cancelled.',
      jsonb_build_object('interview_id', v_row.id)
    );
  end if;
  if v_row.kind = 'recruitment' and v_row.recruiter_id is not null and v_row.recruiter_id <> v_uid then
    perform private.notify(
      v_row.recruiter_id,
      'interview',
      'Interview cancelled',
      'The candidate cancelled the interview scheduled for ' || to_char(v_row.scheduled_at, 'DD Mon YYYY HH24:MI') || '.',
      jsonb_build_object('interview_id', v_row.id)
    );
  end if;

  return private.interview_json(v_row);
end;
$$;

-- Recruiter: schedule a recruitment interview

create or replace function public.schedule_recruitment_interview(
  p_application_id uuid,
  p_scheduled_at timestamptz,
  p_duration_minutes integer default 30,
  p_interviewer_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_name text := nullif(btrim(coalesce(p_interviewer_name, '')), '');
  v_id uuid := gen_random_uuid();
  v_row public.interviews%rowtype;
  v_old public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_app from public.applications where id = p_application_id for update;
  if not found or not private.owns_internship(v_app.internship_id) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  if v_app.status not in ('under_review', 'shortlisted') then
    raise exception 'application_state_conflict' using detail = 'Only shortlisted or under-review applications can be scheduled for an interview.';
  end if;
  if p_scheduled_at is null or p_scheduled_at <= now() then
    raise exception 'invalid_input' using detail = 'Pick a future date and time for the interview.';
  end if;
  if p_duration_minutes is null or p_duration_minutes not between 15 and 120 then
    raise exception 'invalid_input' using detail = 'Duration must be between 15 and 120 minutes.';
  end if;
  if exists (
    select 1 from public.interviews i
    where i.application_id = v_app.id and i.kind = 'recruitment' and i.status = 'scheduled'
  ) then
    raise exception 'interview_exists' using detail = 'An interview is already scheduled for this application.';
  end if;
  if v_name is null then
    select p.full_name into v_name from public.profiles p where p.id = v_uid;
  end if;
  v_name := coalesce(nullif(left(v_name, 120), ''), 'Recruiter');

  insert into public.interviews (
    id, kind, application_id, student_id, recruiter_id, interviewer_name,
    scheduled_at, duration_minutes, meeting_room
  )
  values (
    v_id, 'recruitment', v_app.id, v_app.student_id, v_uid, v_name,
    p_scheduled_at, p_duration_minutes, 'it-' || replace(v_id::text, '-', '')
  )
  returning * into v_row;

  v_old := v_app.status;
  update public.applications
     set status = 'interview_scheduled', version = version + 1
   where id = v_app.id
  returning * into v_app;
  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old, 'interview_scheduled', v_uid,
    'Interview scheduled for ' || to_char(p_scheduled_at, 'DD Mon YYYY HH24:MI') || ' UTC.');

  return jsonb_build_object('interview', private.interview_json(v_row), 'application', to_jsonb(v_app) - 'idempotency_key');
end;
$$;

-- Complete an interview with structured feedback

create or replace function public.complete_interview(
  p_interview_id uuid,
  p_status text default 'completed',
  p_rating integer default null,
  p_strengths text default null,
  p_improvements text default null,
  p_final_score numeric default null,
  p_recommendation text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.interviews%rowtype;
  v_app public.applications%rowtype;
  v_strengths text := nullif(btrim(coalesce(p_strengths, '')), '');
  v_improvements text := nullif(btrim(coalesce(p_improvements, '')), '');
  v_old public.application_status;
  v_new public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if p_status not in ('completed', 'no_show', 'cancelled') then
    raise exception 'invalid_input' using detail = 'Unknown interview outcome.';
  end if;
  select * into v_row from public.interviews where id = p_interview_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This interview does not exist.';
  end if;
  if not (private.is_admin()
    or (v_row.kind = 'recruitment' and (v_row.recruiter_id = v_uid or private.owns_application(v_row.application_id)))) then
    raise exception 'forbidden' using detail = 'Only the interviewer can record the outcome.';
  end if;
  if v_row.status <> 'scheduled' then
    raise exception 'interview_state_conflict' using detail = 'This interview is not in progress.';
  end if;

  if v_strengths is not null and char_length(v_strengths) > 1000 then
    raise exception 'invalid_input' using detail = 'Strengths must be 1000 characters or fewer.';
  end if;
  if v_improvements is not null and char_length(v_improvements) > 1000 then
    raise exception 'invalid_input' using detail = 'Improvements must be 1000 characters or fewer.';
  end if;

  if p_status <> 'completed' then
    if v_row.slot_id is not null and p_status = 'cancelled' then
      update public.interview_slots set status = 'open' where id = v_row.slot_id;
      update public.interviews set status = p_status, slot_id = null where id = v_row.id returning * into v_row;
    else
      update public.interviews set status = p_status where id = v_row.id returning * into v_row;
    end if;
    if v_row.kind = 'recruitment' and p_status = 'cancelled' and v_row.application_id is not null then
      select * into v_app from public.applications where id = v_row.application_id for update;
      if v_app.status = 'interview_scheduled' then
        update public.applications set status = 'shortlisted', version = version + 1 where id = v_app.id returning * into v_app;
        insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
        values (v_app.id, 'interview_scheduled', 'shortlisted', v_uid, 'Interview cancelled; back to shortlist.');
      end if;
    end if;
    perform private.notify(
      v_row.student_id,
      'interview',
      case when p_status = 'no_show' then 'Interview marked as no-show' else 'Interview cancelled' end,
      'Your interview on ' || to_char(v_row.scheduled_at, 'DD Mon YYYY HH24:MI') || ' UTC was updated.',
      jsonb_build_object('interview_id', v_row.id)
    );
    return private.interview_json(v_row);
  end if;

  if p_rating is null or p_rating not between 1 and 5 then
    raise exception 'invalid_input' using detail = 'Rating must be between 1 and 5.';
  end if;
  if p_final_score is not null and p_final_score not between 0 and 100 then
    raise exception 'invalid_input' using detail = 'Score must be between 0 and 100.';
  end if;
  if p_recommendation is not null and p_recommendation not in ('select', 'hold', 'reject') then
    raise exception 'invalid_input' using detail = 'Unknown recommendation.';
  end if;
  if v_row.kind = 'recruitment' and (p_recommendation is null or p_recommendation = 'hold') then
    raise exception 'invalid_input' using detail = 'Choose select or reject to finish a recruitment interview.';
  end if;

  insert into public.interview_feedback (
    interview_id, reviewer_id, rating, strengths, improvements, final_score, recommendation
  )
  values (v_row.id, v_uid, p_rating, v_strengths, v_improvements, p_final_score, p_recommendation)
  on conflict (interview_id) do update
    set reviewer_id = excluded.reviewer_id,
        rating = excluded.rating,
        strengths = excluded.strengths,
        improvements = excluded.improvements,
        final_score = excluded.final_score,
        recommendation = excluded.recommendation;

  update public.interviews set status = 'completed' where id = v_row.id returning * into v_row;

  if v_row.kind = 'recruitment' and v_row.application_id is not null then
    select * into v_app from public.applications where id = v_row.application_id for update;
    if v_app.status = 'interview_scheduled' then
      v_old := v_app.status;
      v_new := case when p_recommendation = 'select' then 'selected'::public.application_status else 'rejected'::public.application_status end;
      update public.applications set status = v_new, version = version + 1 where id = v_app.id returning * into v_app;
      insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
      values (v_app.id, v_old, v_new, v_uid, 'Interview completed: recommended ' || p_recommendation || '.');
    end if;
  end if;

  if v_row.student_id <> v_uid then
    perform private.notify(
      v_row.student_id,
      'interview',
      'Interview feedback ready',
      'Feedback for your interview on ' || to_char(v_row.scheduled_at, 'DD Mon YYYY HH24:MI') || ' UTC is available.',
      jsonb_build_object('interview_id', v_row.id)
    );
  end if;

  return private.interview_json(v_row);
end;
$$;

-- Queries

create or replace function public.get_interview(p_interview_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.interviews%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_row from public.interviews where id = p_interview_id;
  if not found or not (v_row.student_id = v_uid or v_row.recruiter_id = v_uid or private.is_admin()) then
    raise exception 'not_found' using detail = 'This interview does not exist.';
  end if;
  return private.interview_json(v_row);
end;
$$;

create or replace function public.list_my_interviews()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select coalesce(jsonb_agg(private.interview_json(i) order by i.scheduled_at desc), '[]'::jsonb) into v_items
  from public.interviews i
  where i.student_id = v_uid or i.recruiter_id = v_uid;
  return jsonb_build_object('items', v_items);
end;
$$;

-- Grants

revoke all on function public.admin_create_interview_slot(text, text, timestamptz, integer, text) from public, anon;
revoke all on function public.admin_cancel_interview_slot(uuid) from public, anon;
revoke all on function public.admin_list_interview_slots() from public, anon;
revoke all on function public.list_open_interview_slots() from public, anon;
revoke all on function public.book_interview_slot(uuid) from public, anon;
revoke all on function public.cancel_interview(uuid) from public, anon;
revoke all on function public.schedule_recruitment_interview(uuid, timestamptz, integer, text) from public, anon;
revoke all on function public.complete_interview(uuid, text, integer, text, text, numeric, text) from public, anon;
revoke all on function public.get_interview(uuid) from public, anon;
revoke all on function public.list_my_interviews() from public, anon;

grant execute on function public.admin_create_interview_slot(text, text, timestamptz, integer, text) to authenticated, service_role;
grant execute on function public.admin_cancel_interview_slot(uuid) to authenticated, service_role;
grant execute on function public.admin_list_interview_slots() to authenticated, service_role;
grant execute on function public.list_open_interview_slots() to authenticated, service_role;
grant execute on function public.book_interview_slot(uuid) to authenticated, service_role;
grant execute on function public.cancel_interview(uuid) to authenticated, service_role;
grant execute on function public.schedule_recruitment_interview(uuid, timestamptz, integer, text) to authenticated, service_role;
grant execute on function public.complete_interview(uuid, text, integer, text, text, numeric, text) to authenticated, service_role;
grant execute on function public.get_interview(uuid) to authenticated, service_role;
grant execute on function public.list_my_interviews() to authenticated, service_role;
