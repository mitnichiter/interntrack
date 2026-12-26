-- Phase 2: trust and moderation.
-- Education proof verification, company verification review, internship moderation,
-- reports, audit log, notifications (+ email outbox) and account deletion.

-- 1. Columns

alter table public.educations
  add column if not exists proof_path text,
  add column if not exists proof_filename text,
  add column if not exists proof_size_bytes integer check (proof_size_bytes is null or proof_size_bytes between 0 and 5242880),
  add column if not exists verification_status public.verification_status not null default 'unverified',
  add column if not exists verification_note text check (verification_note is null or char_length(verification_note) <= 300),
  add column if not exists verified_by uuid references public.profiles (id) on delete set null,
  add column if not exists verified_at timestamptz;

alter table public.educations
  drop constraint if exists educations_proof_pair;
alter table public.educations
  add constraint educations_proof_pair check ((proof_path is null) = (proof_filename is null));
alter table public.educations
  drop constraint if exists educations_proof_owner;
alter table public.educations
  add constraint educations_proof_owner check (
    proof_path is null or split_part(proof_path, '/', 1) = user_id::text
  );

-- Verification columns are written only by security definer RPCs.
revoke insert, update on public.educations from authenticated, anon;

alter table public.companies
  add column if not exists verification_note text check (verification_note is null or char_length(verification_note) <= 300);

alter table public.internships
  add column if not exists moderation_state text not null default 'active'
    check (moderation_state in ('active', 'paused', 'removed')),
  add column if not exists moderation_note text check (moderation_note is null or char_length(moderation_note) <= 300),
  add column if not exists moderated_by uuid references public.profiles (id) on delete set null,
  add column if not exists moderated_at timestamptz;

-- 2. New tables

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('application', 'verification', 'moderation', 'assessment', 'interview', 'offer', 'certificate', 'system')),
  title text not null check (char_length(btrim(title)) between 1 and 140),
  body text not null check (char_length(btrim(body)) between 1 and 600),
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);

create table if not exists public.outbox_events (
  id bigserial primary key,
  event_type text not null check (event_type in ('email', 'push')),
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (status in ('pending', 'sent', 'failed')),
  attempts integer not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz
);
create index if not exists outbox_events_pending_idx on public.outbox_events (status, created_at) where status = 'pending';

create table if not exists public.audit_logs (
  id bigserial primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  action text not null check (char_length(action) between 1 and 80),
  entity_type text not null check (char_length(entity_type) between 1 and 40),
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_created_idx on public.audit_logs (created_at desc, id desc);

create table if not exists public.internship_reports (
  id uuid primary key default gen_random_uuid(),
  internship_id uuid not null references public.internships (id) on delete cascade,
  reporter_id uuid references public.profiles (id) on delete set null,
  reason text not null check (reason in ('fraud', 'misleading', 'discriminatory', 'spam', 'other')),
  details text check (details is null or char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open', 'resolved', 'dismissed')),
  resolved_by uuid references public.profiles (id) on delete set null,
  resolved_at timestamptz,
  resolution_note text check (resolution_note is null or char_length(resolution_note) <= 300),
  created_at timestamptz not null default now(),
  constraint internship_reports_one_per_reporter unique (internship_id, reporter_id)
);
create index if not exists internship_reports_status_idx on public.internship_reports (status, created_at);

alter table public.notifications enable row level security;
alter table public.outbox_events enable row level security;
alter table public.audit_logs enable row level security;
alter table public.internship_reports enable row level security;

revoke all on public.notifications, public.outbox_events, public.audit_logs, public.internship_reports from anon, authenticated;
revoke all on sequence public.outbox_events_id_seq, public.audit_logs_id_seq from anon, authenticated;

grant select on public.notifications to authenticated;
grant all on public.notifications, public.outbox_events, public.audit_logs, public.internship_reports to service_role;
grant all on sequence public.outbox_events_id_seq, public.audit_logs_id_seq to service_role;

create policy notifications_select_own on public.notifications
  for select to authenticated using (user_id = (select auth.uid()));

-- 3. Storage bucket for education proofs

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('proofs', 'proofs', false, 5242880, array['application/pdf', 'image/png', 'image/jpeg'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy proofs_insert_own on storage.objects
  for insert to authenticated
  with check (bucket_id = 'proofs' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy proofs_select_own_or_admin on storage.objects
  for select to authenticated
  using (bucket_id = 'proofs' and ((storage.foldername(name))[1] = (select auth.uid())::text or private.is_admin()));
create policy proofs_delete_own on storage.objects
  for delete to authenticated
  using (bucket_id = 'proofs' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- 4. Internal helpers

create or replace function private.notify(
  p_user uuid,
  p_kind text,
  p_title text,
  p_body text,
  p_data jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
begin
  if p_user is null then
    return;
  end if;
  insert into public.notifications (user_id, kind, title, body, data)
  values (p_user, coalesce(p_kind, 'system'), left(p_title, 140), left(p_body, 600), coalesce(p_data, '{}'::jsonb));

  select p.email into v_email from public.profiles p where p.id = p_user;
  if v_email is not null then
    insert into public.outbox_events (event_type, payload)
    values (
      'email',
      jsonb_build_object('to', v_email, 'subject', p_title, 'body', p_body, 'data', coalesce(p_data, '{}'::jsonb))
    );
  end if;
end;
$$;

create or replace function private.audit(
  p_actor uuid,
  p_action text,
  p_entity_type text,
  p_entity_id text,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.audit_logs (actor_id, action, entity_type, entity_id, details)
  values (p_actor, p_action, p_entity_type, p_entity_id, coalesce(p_details, '{}'::jsonb));
end;
$$;

create or replace function private.require_admin()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if not private.is_admin() then
    raise exception 'forbidden' using detail = 'This action is only available to administrators.';
  end if;
  return v_uid;
end;
$$;

revoke all on function private.notify(uuid, text, text, text, jsonb) from public, anon, authenticated;
revoke all on function private.audit(uuid, text, text, text, jsonb) from public, anon, authenticated;
revoke all on function private.require_admin() from public, anon;
grant execute on function private.require_admin() to authenticated, service_role;

-- Notify the student whenever their application status changes (skips self actions).
create or replace function private.on_application_status_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_student uuid;
  v_title text;
  v_body text;
  v_internship text;
  v_company text;
  v_note text;
begin
  select a.student_id, i.title, c.name
    into v_student, v_internship, v_company
  from public.applications a
  join public.internships i on i.id = a.internship_id
  join public.companies c on c.id = i.company_id
  where a.id = new.application_id;

  if v_student is null or new.actor_id = v_student then
    return new;
  end if;

  select h.note into v_note
  from public.application_status_history h
  where h.application_id = new.application_id
  order by h.id desc
  limit 1;

  v_title := case new.to_status
    when 'under_review' then 'Application under review'
    when 'shortlisted' then 'You are shortlisted'
    when 'interview_scheduled' then 'Interview scheduled'
    when 'selected' then 'You are selected'
    when 'offer_sent' then 'Offer received'
    when 'offer_accepted' then 'Offer accepted'
    when 'offer_declined' then 'Offer declined'
    when 'offer_expired' then 'Offer expired'
    when 'internship_active' then 'Internship started'
    when 'completed' then 'Internship completed'
    when 'rejected' then 'Application not selected'
    else 'Application update'
  end;

  v_body := coalesce(v_internship, 'Internship') || ' at ' || coalesce(v_company, 'company')
    || ': status changed to ' || replace(new.to_status::text, '_', ' ')
    || case when v_note is not null then '. Note: ' || v_note else '.' end;

  perform private.notify(
    v_student,
    'application',
    v_title,
    v_body,
    jsonb_build_object('application_id', new.application_id, 'status', new.to_status::text)
  );
  return new;
end;
$$;

drop trigger if exists on_application_status_history_notify on public.application_status_history;
create trigger on_application_status_history_notify
  after insert on public.application_status_history
  for each row execute function private.on_application_status_change();

-- 5. Eligibility: add education.verified fact

create or replace function private.validate_rule_leaf(p_leaf jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_fact text;
  v_op text;
  v_value jsonb;
  v_label text;
  v_requirement text;
  v_key text;
  v_elem jsonb;
  v_num numeric;
begin
  if p_leaf is null or jsonb_typeof(p_leaf) <> 'object' then
    raise exception 'invalid_rules' using detail = 'Each criterion must be an object.';
  end if;

  for v_key in select jsonb_object_keys(p_leaf) loop
    if v_key not in ('fact', 'op', 'value', 'label', 'requirement') then
      raise exception 'invalid_rules' using detail = format('Unknown criterion field: %s.', v_key);
    end if;
  end loop;

  v_fact := p_leaf ->> 'fact';
  v_op := p_leaf ->> 'op';
  v_value := p_leaf -> 'value';
  v_label := btrim(coalesce(p_leaf ->> 'label', ''));
  v_requirement := btrim(coalesce(p_leaf ->> 'requirement', ''));

  if char_length(v_label) not between 1 and 80 then
    raise exception 'invalid_rules' using detail = 'Every criterion needs a label of 1 to 80 characters.';
  end if;
  if char_length(v_requirement) not between 1 and 160 then
    raise exception 'invalid_rules' using detail = 'Every criterion needs a requirement of 1 to 160 characters.';
  end if;
  if v_fact is null or v_op is null then
    raise exception 'invalid_rules' using detail = 'Every criterion needs a fact and an operator.';
  end if;

  if v_fact not in (
    'education.degrees', 'education.fields', 'education.graduation_year',
    'education.cgpa_max', 'education.verified', 'skills', 'profile.has_resume'
  ) then
    raise exception 'invalid_rules' using detail = format('Unknown fact: %s.', v_fact);
  end if;

  if v_fact in ('education.degrees', 'education.fields', 'skills') then
    if v_op not in ('contains_any', 'contains_all', 'not_in', 'exists') then
      raise exception 'invalid_rules' using detail = format('Operator %s is not allowed for %s.', v_op, v_fact);
    end if;
    if v_op = 'exists' then
      if v_value is not null and jsonb_typeof(v_value) <> 'null' and jsonb_typeof(v_value) <> 'boolean' then
        raise exception 'invalid_rules' using detail = 'The exists operator takes true or false.';
      end if;
    else
      if v_value is null or jsonb_typeof(v_value) <> 'array' or jsonb_array_length(v_value) = 0 then
        raise exception 'invalid_rules' using detail = format('Operator %s needs a non-empty list of text values.', v_op);
      end if;
      for v_elem in select value from jsonb_array_elements(v_value) loop
        if jsonb_typeof(v_elem) <> 'string' or char_length(btrim(v_elem #>> '{}')) = 0 then
          raise exception 'invalid_rules' using detail = 'Rule value lists must contain non-empty text values.';
        end if;
      end loop;
    end if;
  elsif v_fact = 'education.graduation_year' then
    if v_op not in ('gte', 'lte', 'eq', 'neq', 'in', 'not_in', 'exists') then
      raise exception 'invalid_rules' using detail = format('Operator %s is not allowed for education.graduation_year.', v_op);
    end if;
    if v_op = 'exists' then
      if v_value is not null and jsonb_typeof(v_value) <> 'null' and jsonb_typeof(v_value) <> 'boolean' then
        raise exception 'invalid_rules' using detail = 'The exists operator takes true or false.';
      end if;
    elsif v_op in ('in', 'not_in') then
      if v_value is null or jsonb_typeof(v_value) <> 'array' or jsonb_array_length(v_value) = 0 then
        raise exception 'invalid_rules' using detail = format('Operator %s needs a non-empty list of years.', v_op);
      end if;
      for v_elem in select value from jsonb_array_elements(v_value) loop
        if jsonb_typeof(v_elem) <> 'number' or (v_elem #>> '{}')::numeric <> trunc((v_elem #>> '{}')::numeric) then
          raise exception 'invalid_rules' using detail = 'Graduation years must be whole numbers.';
        end if;
        v_num := (v_elem #>> '{}')::numeric;
        if v_num not between 1980 and 2100 then
          raise exception 'invalid_rules' using detail = 'Graduation years must be between 1980 and 2100.';
        end if;
      end loop;
    else
      if v_value is null or jsonb_typeof(v_value) <> 'number' or (v_value #>> '{}')::numeric <> trunc((v_value #>> '{}')::numeric) then
        raise exception 'invalid_rules' using detail = format('Operator %s needs a whole-number year.', v_op);
      end if;
      if (v_value #>> '{}')::numeric not between 1980 and 2100 then
        raise exception 'invalid_rules' using detail = 'Graduation years must be between 1980 and 2100.';
      end if;
    end if;
  elsif v_fact = 'education.cgpa_max' then
    if v_op not in ('gte', 'lte', 'eq', 'neq', 'exists') then
      raise exception 'invalid_rules' using detail = format('Operator %s is not allowed for education.cgpa_max.', v_op);
    end if;
    if v_op = 'exists' then
      if v_value is not null and jsonb_typeof(v_value) <> 'null' and jsonb_typeof(v_value) <> 'boolean' then
        raise exception 'invalid_rules' using detail = 'The exists operator takes true or false.';
      end if;
    else
      if v_value is null or jsonb_typeof(v_value) <> 'number' then
        raise exception 'invalid_rules' using detail = format('Operator %s needs a numeric CGPA.', v_op);
      end if;
      if (v_value #>> '{}')::numeric not between 0 and 10 then
        raise exception 'invalid_rules' using detail = 'CGPA thresholds must be between 0 and 10.';
      end if;
    end if;
  elsif v_fact in ('profile.has_resume', 'education.verified') then
    if v_op not in ('eq', 'neq', 'exists') then
      raise exception 'invalid_rules' using detail = format('Operator %s is not allowed for %s.', v_op, v_fact);
    end if;
    if v_op = 'exists' then
      if v_value is not null and jsonb_typeof(v_value) <> 'null' and jsonb_typeof(v_value) <> 'boolean' then
        raise exception 'invalid_rules' using detail = 'The exists operator takes true or false.';
      end if;
    elsif v_value is null or jsonb_typeof(v_value) <> 'boolean' then
      raise exception 'invalid_rules' using detail = format('Operator %s for %s takes true or false.', v_op, v_fact);
    end if;
  end if;
end;
$$;

create or replace function private.student_facts(p_student_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'education.degrees', coalesce((
      select jsonb_agg(d order by d)
      from (
        select distinct lower(btrim(e.degree)) as d
        from public.educations e
        where e.user_id = p_student_id
      ) x
    ), '[]'::jsonb),
    'education.fields', coalesce((
      select jsonb_agg(f order by f)
      from (
        select distinct lower(btrim(e.field_of_study)) as f
        from public.educations e
        where e.user_id = p_student_id
      ) x
    ), '[]'::jsonb),
    'education.graduation_year', (
      select min(e.end_year) from public.educations e where e.user_id = p_student_id
    ),
    'education.cgpa_max', (
      select max(e.cgpa) from public.educations e where e.user_id = p_student_id
    ),
    'education.verified', to_jsonb(exists (
      select 1 from public.educations e
      where e.user_id = p_student_id and e.verification_status = 'verified'
    )),
    'skills', coalesce((
      select jsonb_agg(s.slug order by s.slug)
      from public.student_skills ss
      join public.skills s on s.id = ss.skill_id
      where ss.user_id = p_student_id
    ), '[]'::jsonb),
    'profile.has_resume', (
      select to_jsonb(sp.resume_path is not null)
      from public.student_profiles sp
      where sp.user_id = p_student_id
    )
  );
$$;

create or replace function private.evaluate_rule_leaf(p_leaf jsonb, p_facts jsonb, p_index integer)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_fact text := p_leaf ->> 'fact';
  v_op text := p_leaf ->> 'op';
  v_target jsonb := p_leaf -> 'value';
  v_actual jsonb := p_facts -> v_fact;
  v_present boolean;
  v_passed boolean := false;
  v_reason text;
  v_missing text;
  v_hits text[];
  v_num numeric;
  v_bool boolean;
  v_expected boolean;
begin
  v_present := v_actual is not null
    and jsonb_typeof(v_actual) <> 'null'
    and (jsonb_typeof(v_actual) <> 'array' or jsonb_array_length(v_actual) > 0);

  v_missing := case v_fact
    when 'education.degrees' then 'Add your education in Profile.'
    when 'education.fields' then 'Add your field of study in Profile.'
    when 'education.graduation_year' then 'Add your graduation year in Profile.'
    when 'education.cgpa_max' then 'Add your CGPA in Profile.'
    when 'education.verified' then 'Verify your education in Profile.'
    when 'skills' then 'Add your skills in Profile.'
    when 'profile.has_resume' then 'Upload your resume in Profile.'
    else 'Add this detail in Profile.'
  end;

  if v_op = 'exists' then
    if v_target is null or jsonb_typeof(v_target) = 'null' then
      v_expected := true;
    else
      v_expected := (v_target #>> '{}')::boolean;
    end if;
    v_passed := v_present = v_expected;
    if not v_passed then
      v_reason := case when v_expected then v_missing else 'This detail is present in your profile.' end;
    end if;
  elsif not v_present then
    v_passed := false;
    v_reason := v_missing;
  elsif v_fact in ('education.degrees', 'education.fields', 'skills') then
    if v_op = 'contains_all' then
      select coalesce(array_agg(t order by t), '{}') into v_hits
      from jsonb_array_elements_text(v_target) as t
      where not (v_actual ? t);
      v_passed := cardinality(v_hits) = 0;
      if not v_passed then
        v_reason := 'Missing: ' || array_to_string(v_hits, ', ') || '.';
      end if;
    elsif v_op = 'contains_any' then
      v_passed := exists (
        select 1 from jsonb_array_elements_text(v_target) as t where v_actual ? t
      );
      if not v_passed then
        v_reason := 'Needs at least one of: ' || array_to_string(
          array(select jsonb_array_elements_text(v_target)), ', '
        ) || '.';
      end if;
    elsif v_op = 'not_in' then
      select coalesce(array_agg(t order by t), '{}') into v_hits
      from jsonb_array_elements_text(v_target) as t
      where v_actual ? t;
      v_passed := cardinality(v_hits) = 0;
      if not v_passed then
        v_reason := 'Must not include: ' || array_to_string(v_hits, ', ') || '.';
      end if;
    end if;
  elsif v_fact in ('education.graduation_year', 'education.cgpa_max') then
    v_num := (v_actual #>> '{}')::numeric;
    if v_op = 'gte' then
      v_passed := v_num >= (v_target #>> '{}')::numeric;
      if not v_passed then v_reason := 'Needs at least ' || (v_target #>> '{}') || '.'; end if;
    elsif v_op = 'lte' then
      v_passed := v_num <= (v_target #>> '{}')::numeric;
      if not v_passed then v_reason := 'Needs to be at most ' || (v_target #>> '{}') || '.'; end if;
    elsif v_op = 'eq' then
      v_passed := v_num = (v_target #>> '{}')::numeric;
      if not v_passed then v_reason := 'Does not match ' || (v_target #>> '{}') || '.'; end if;
    elsif v_op = 'neq' then
      v_passed := v_num <> (v_target #>> '{}')::numeric;
      if not v_passed then v_reason := 'Must not equal ' || (v_target #>> '{}') || '.'; end if;
    elsif v_op = 'in' then
      v_passed := exists (
        select 1 from jsonb_array_elements(v_target) as e
        where (e #>> '{}')::numeric = v_num
      );
      if not v_passed then
        v_reason := 'Not one of: ' || array_to_string(
          array(select e #>> '{}' from jsonb_array_elements(v_target) as e), ', '
        ) || '.';
      end if;
    elsif v_op = 'not_in' then
      v_passed := not exists (
        select 1 from jsonb_array_elements(v_target) as e
        where (e #>> '{}')::numeric = v_num
      );
      if not v_passed then
        v_reason := 'One of the excluded values: ' || array_to_string(
          array(select e #>> '{}' from jsonb_array_elements(v_target) as e), ', '
        ) || '.';
      end if;
    end if;
  elsif v_fact in ('profile.has_resume', 'education.verified') then
    v_bool := (v_actual #>> '{}')::boolean;
    if v_op = 'eq' then
      v_passed := v_bool = (v_target #>> '{}')::boolean;
      if not v_passed then
        v_reason := case
          when v_fact = 'education.verified' then
            case when (v_target #>> '{}')::boolean then 'Verify your education in Profile.' else 'A verified education is already on file.' end
          else
            case when (v_target #>> '{}')::boolean then 'Upload your resume in Profile.' else 'A resume is already on file.' end
        end;
      end if;
    elsif v_op = 'neq' then
      v_passed := v_bool <> (v_target #>> '{}')::boolean;
      if not v_passed then
        v_reason := case
          when v_fact = 'education.verified' then
            case when (v_target #>> '{}')::boolean then 'A verified education is already on file.' else 'Verify your education in Profile.' end
          else
            case when (v_target #>> '{}')::boolean then 'A resume is already on file.' else 'Upload your resume in Profile.' end
        end;
      end if;
    end if;
  end if;

  return jsonb_build_object(
    'key', 'criterion_' || p_index,
    'fact', v_fact,
    'op', v_op,
    'label', p_leaf ->> 'label',
    'requirement', p_leaf ->> 'requirement',
    'actual', v_actual,
    'passed', coalesce(v_passed, false),
    'reason', case when coalesce(v_passed, false) then null else coalesce(v_reason, 'Criterion not met.') end
  );
end;
$$;

-- 6. Student proof submission

create or replace function public.submit_education_proof(
  p_education_id uuid,
  p_path text,
  p_filename text,
  p_size_bytes integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.educations%rowtype;
  v_path text := btrim(coalesce(p_path, ''));
  v_filename text := btrim(coalesce(p_filename, ''));
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if v_filename = '' or char_length(v_filename) > 160 then
    raise exception 'invalid_input' using detail = 'Choose a file to upload.';
  end if;
  if p_size_bytes is null or p_size_bytes <= 0 or p_size_bytes > 5242880 then
    raise exception 'invalid_input' using detail = 'Proof must be 5 MB or smaller.';
  end if;
  if split_part(v_path, '/', 1) <> v_uid::text then
    raise exception 'invalid_input' using detail = 'Proof path is not valid.';
  end if;

  select * into v_row from public.educations where id = p_education_id and user_id = v_uid for update;
  if not found then
    raise exception 'not_found' using detail = 'This education entry does not exist.';
  end if;

  update public.educations
     set proof_path = v_path,
         proof_filename = v_filename,
         proof_size_bytes = p_size_bytes,
         verification_status = 'pending',
         verification_note = null,
         verified_by = null,
         verified_at = null
   where id = v_row.id
  returning * into v_row;

  perform private.audit(v_uid, 'education_proof_submitted', 'education', v_row.id::text, jsonb_build_object('filename', v_filename));
  return to_jsonb(v_row);
end;
$$;

-- 7. Company verification request

create or replace function public.request_company_verification()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_company_id uuid;
  v_company public.companies%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = v_uid;
  if v_company_id is null then
    raise exception 'not_found' using detail = 'Create a company profile first.';
  end if;
  select * into v_company from public.companies where id = v_company_id for update;
  if v_company.verification_status = 'verified' then
    raise exception 'already_verified' using detail = 'This company is already verified.';
  end if;
  if v_company.verification_status = 'pending' then
    return to_jsonb(v_company);
  end if;
  if v_company.website is null or char_length(btrim(v_company.website)) = 0 then
    raise exception 'invalid_input' using detail = 'Add a website and company profile before requesting verification.';
  end if;

  update public.companies
     set verification_status = 'pending',
         verification_note = null,
         verified_by = null,
         verified_at = null
   where id = v_company.id
  returning * into v_company;

  perform private.audit(v_uid, 'company_verification_requested', 'company', v_company.id::text, '{}'::jsonb);
  return to_jsonb(v_company);
end;
$$;

-- 8. Admin review queue

create or replace function public.list_pending_verifications()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_educations jsonb;
  v_companies jsonb;
  v_reports jsonb;
begin
  select coalesce(jsonb_agg(x order by x ->> 'updated_at' desc), '[]'::jsonb) into v_educations
  from (
    select to_jsonb(e) || jsonb_build_object(
      'student_name', p.full_name,
      'student_email', p.email
    ) as x
    from public.educations e
    join public.profiles p on p.id = e.user_id
    where e.verification_status = 'pending'
    order by e.updated_at asc
    limit 100
  ) s;

  select coalesce(jsonb_agg(x order by x ->> 'created_at' asc), '[]'::jsonb) into v_companies
  from (
    select to_jsonb(c) || jsonb_build_object(
      'owner_name', p.full_name,
      'owner_email', p.email
    ) as x
    from public.companies c
    left join public.profiles p on p.id = c.created_by
    where c.verification_status = 'pending'
    order by c.updated_at asc
    limit 100
  ) s;

  select coalesce(jsonb_agg(x order by x ->> 'created_at' asc), '[]'::jsonb) into v_reports
  from (
    select to_jsonb(r) || jsonb_build_object(
      'internship_title', i.title,
      'company_name', c.name,
      'internship_status', i.status::text,
      'reporter_name', p.full_name,
      'reporter_email', p.email
    ) as x
    from public.internship_reports r
    join public.internships i on i.id = r.internship_id
    join public.companies c on c.id = i.company_id
    left join public.profiles p on p.id = r.reporter_id
    where r.status = 'open'
    order by r.created_at asc
    limit 100
  ) s;

  return jsonb_build_object(
    'educations', v_educations,
    'companies', v_companies,
    'reports', v_reports,
    'reviewer_id', v_uid
  );
end;
$$;

create or replace function public.review_education_proof(
  p_education_id uuid,
  p_approve boolean,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.educations%rowtype;
  v_new public.verification_status := case when p_approve then 'verified'::public.verification_status else 'rejected'::public.verification_status end;
begin
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'invalid_input' using detail = 'Note must be 300 characters or fewer.';
  end if;
  if not coalesce(p_approve, false) and v_note is null then
    raise exception 'note_required' using detail = 'Add a short reason when rejecting a proof.';
  end if;

  select * into v_row from public.educations where id = p_education_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This education entry does not exist.';
  end if;
  if v_row.verification_status <> 'pending' then
    raise exception 'verification_state_conflict' using detail = 'This proof is not waiting for review.';
  end if;

  update public.educations
     set verification_status = v_new,
         verification_note = v_note,
         verified_by = v_uid,
         verified_at = now()
   where id = v_row.id
  returning * into v_row;

  perform private.audit(v_uid, case when p_approve then 'education_proof_approved' else 'education_proof_rejected' end,
    'education', v_row.id::text, jsonb_build_object('student_id', v_row.user_id, 'note', v_note));
  perform private.notify(
    v_row.user_id,
    'verification',
    case when p_approve then 'Education verified' else 'Education proof needs attention' end,
    case when p_approve
      then v_row.institution || ' — ' || v_row.degree || ' is now verified.'
      else 'Your proof for ' || v_row.institution || ' was not accepted.' || coalesce(' ' || v_note, '')
    end,
    jsonb_build_object('education_id', v_row.id, 'status', v_row.verification_status::text)
  );
  return to_jsonb(v_row);
end;
$$;

create or replace function public.review_company_verification(
  p_company_id uuid,
  p_approve boolean,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.companies%rowtype;
  v_new public.verification_status := case when p_approve then 'verified'::public.verification_status else 'rejected'::public.verification_status end;
  v_member uuid;
begin
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'invalid_input' using detail = 'Note must be 300 characters or fewer.';
  end if;
  if not coalesce(p_approve, false) and v_note is null then
    raise exception 'note_required' using detail = 'Add a short reason when rejecting a company.';
  end if;

  select * into v_row from public.companies where id = p_company_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This company does not exist.';
  end if;
  if v_row.verification_status <> 'pending' then
    raise exception 'verification_state_conflict' using detail = 'This company is not waiting for verification.';
  end if;

  update public.companies
     set verification_status = v_new,
         verification_note = v_note,
         verified_by = v_uid,
         verified_at = now()
   where id = v_row.id
  returning * into v_row;

  perform private.audit(v_uid, case when p_approve then 'company_verified' else 'company_verification_rejected' end,
    'company', v_row.id::text, jsonb_build_object('note', v_note));
  for v_member in select cm.user_id from public.company_members cm where cm.company_id = v_row.id loop
    perform private.notify(
      v_member,
      'verification',
      case when p_approve then 'Company verified' else 'Company verification needs attention' end,
      case when p_approve
        then v_row.name || ' now has a verified employer badge.'
        else 'Verification for ' || v_row.name || ' was not approved.' || coalesce(' ' || v_note, '')
      end,
      jsonb_build_object('company_id', v_row.id, 'status', v_row.verification_status::text)
    );
  end loop;
  return to_jsonb(v_row);
end;
$$;

create or replace function public.moderate_internship(
  p_internship_id uuid,
  p_action text,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_row public.internships%rowtype;
  v_member uuid;
  v_title text;
begin
  if p_action not in ('pause', 'remove', 'restore') then
    raise exception 'invalid_input' using detail = 'Choose pause, remove or restore.';
  end if;
  if v_reason is not null and char_length(v_reason) > 300 then
    raise exception 'invalid_input' using detail = 'Reason must be 300 characters or fewer.';
  end if;
  if p_action = 'remove' and v_reason is null then
    raise exception 'note_required' using detail = 'Add a short reason when removing a posting.';
  end if;

  select * into v_row from public.internships where id = p_internship_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This internship does not exist.';
  end if;

  if p_action = 'pause' then
    if v_row.moderation_state = 'removed' then
      raise exception 'moderation_state_conflict' using detail = 'Restore the posting before pausing it.';
    end if;
    update public.internships
       set moderation_state = 'paused', status = 'archived', moderation_note = v_reason,
           moderated_by = v_uid, moderated_at = now()
     where id = v_row.id returning * into v_row;
    v_title := 'Posting paused by moderation';
  elsif p_action = 'remove' then
    update public.internships
       set moderation_state = 'removed', status = 'archived', moderation_note = v_reason,
           moderated_by = v_uid, moderated_at = now()
     where id = v_row.id returning * into v_row;
    v_title := 'Posting removed by moderation';
  else
    update public.internships
       set moderation_state = 'active',
           status = case when application_deadline > now() then 'published'::public.internship_status else 'closed'::public.internship_status end,
           moderation_note = v_reason,
           moderated_by = v_uid, moderated_at = now()
     where id = v_row.id returning * into v_row;
    v_title := 'Posting restored';
  end if;

  perform private.audit(v_uid, 'internship_' || p_action, 'internship', v_row.id::text,
    jsonb_build_object('reason', v_reason, 'moderation_state', v_row.moderation_state));
  for v_member in
    select cm.user_id from public.company_members cm where cm.company_id = v_row.company_id
  loop
    perform private.notify(
      v_member,
      'moderation',
      v_title,
      v_row.title || ': ' || coalesce(v_reason, 'See the posting for details.'),
      jsonb_build_object('internship_id', v_row.id, 'moderation_state', v_row.moderation_state)
    );
  end loop;
  return to_jsonb(v_row);
end;
$$;

-- 9. Reports

create or replace function public.report_internship(
  p_internship_id uuid,
  p_reason text,
  p_details text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_details text := nullif(btrim(coalesce(p_details, '')), '');
  v_report public.internship_reports%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if p_reason not in ('fraud', 'misleading', 'discriminatory', 'spam', 'other') then
    raise exception 'invalid_input' using detail = 'Choose a reason for the report.';
  end if;
  if v_details is not null and char_length(v_details) > 1000 then
    raise exception 'invalid_input' using detail = 'Details must be 1000 characters or fewer.';
  end if;
  if not exists (
    select 1 from public.internships i
    where i.id = p_internship_id and i.moderation_state = 'active' and i.status in ('published', 'closed')
  ) then
    raise exception 'internship_not_found' using detail = 'This internship does not exist.';
  end if;

  insert into public.internship_reports (internship_id, reporter_id, reason, details)
  values (p_internship_id, v_uid, p_reason, v_details)
  on conflict (internship_id, reporter_id) do update
    set reason = excluded.reason,
        details = excluded.details,
        status = 'open',
        resolved_by = null,
        resolved_at = null,
        resolution_note = null,
        created_at = now()
  returning * into v_report;

  return jsonb_build_object('report_id', v_report.id, 'status', v_report.status);
end;
$$;

create or replace function public.resolve_report(
  p_report_id uuid,
  p_status text,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.internship_reports%rowtype;
begin
  if p_status not in ('resolved', 'dismissed') then
    raise exception 'invalid_input' using detail = 'Choose resolved or dismissed.';
  end if;
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'invalid_input' using detail = 'Note must be 300 characters or fewer.';
  end if;
  select * into v_row from public.internship_reports where id = p_report_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This report does not exist.';
  end if;

  update public.internship_reports
     set status = p_status, resolved_by = v_uid, resolved_at = now(), resolution_note = v_note
   where id = v_row.id
  returning * into v_row;

  perform private.audit(v_uid, 'report_' || p_status, 'report', v_row.id::text,
    jsonb_build_object('internship_id', v_row.internship_id, 'note', v_note));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.list_audit_logs(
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
  select count(*) into v_total from public.audit_logs;
  select coalesce(jsonb_agg(x order by x ->> 'created_at' desc, (x ->> 'id')::bigint desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(a) || jsonb_build_object('actor_name', p.full_name, 'actor_email', p.email) as x
    from public.audit_logs a
    left join public.profiles p on p.id = a.actor_id
    order by a.created_at desc, a.id desc
    limit v_limit offset v_offset
  ) s;
  return jsonb_build_object('items', v_items, 'total', v_total);
end;
$$;

-- 10. Notifications RPCs

create or replace function public.list_my_notifications(
  p_limit integer default 30,
  p_offset integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_limit integer := greatest(1, least(coalesce(p_limit, 30), 100));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_items jsonb;
  v_unread integer;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc, n.id desc), '[]'::jsonb) into v_items
  from (
    select * from public.notifications
    where user_id = v_uid
    order by created_at desc, id desc
    limit v_limit offset v_offset
  ) n;
  select count(*) into v_unread from public.notifications where user_id = v_uid and read_at is null;
  return jsonb_build_object('items', v_items, 'unread', v_unread);
end;
$$;

create or replace function public.get_unread_notification_count()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return jsonb_build_object('count', 0);
  end if;
  return jsonb_build_object(
    'count', (select count(*) from public.notifications where user_id = v_uid and read_at is null)
  );
end;
$$;

create or replace function public.mark_notifications_read(p_ids uuid[] default null)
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
  update public.notifications
     set read_at = now()
   where user_id = v_uid
     and read_at is null
     and (p_ids is null or id = any(p_ids));
  return jsonb_build_object(
    'unread', (select count(*) from public.notifications where user_id = v_uid and read_at is null)
  );
end;
$$;

-- 11. Internship reopen (recruiter)

create or replace function public.reopen_internship(p_internship_id uuid)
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
  if v_row.moderation_state <> 'active' then
    raise exception 'moderation_state_conflict' using detail = 'This posting was moderated and cannot be reopened.';
  end if;
  if v_row.status <> 'closed' then
    raise exception 'internship_state_conflict' using detail = 'Only closed internships can be reopened.';
  end if;
  if v_row.application_deadline <= now() then
    raise exception 'deadline_in_past' using detail = 'Extend the application deadline before reopening.';
  end if;
  update public.internships set status = 'published' where id = v_row.id returning * into v_row;
  return private.recruiter_internship_json(v_row);
end;
$$;

-- 12. Account deletion

create or replace function public.delete_my_account()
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
  if private.is_admin() then
    raise exception 'forbidden' using detail = 'Admin accounts cannot be deleted from the app.';
  end if;
  delete from auth.users where id = v_uid;
  return jsonb_build_object('deleted', true);
end;
$$;

-- 13. Grants

revoke all on function public.submit_education_proof(uuid, text, text, integer) from public, anon;
revoke all on function public.request_company_verification() from public, anon;
revoke all on function public.list_pending_verifications() from public, anon;
revoke all on function public.review_education_proof(uuid, boolean, text) from public, anon;
revoke all on function public.review_company_verification(uuid, boolean, text) from public, anon;
revoke all on function public.moderate_internship(uuid, text, text) from public, anon;
revoke all on function public.report_internship(uuid, text, text) from public, anon;
revoke all on function public.resolve_report(uuid, text, text) from public, anon;
revoke all on function public.list_audit_logs(integer, integer) from public, anon;
revoke all on function public.list_my_notifications(integer, integer) from public, anon;
revoke all on function public.get_unread_notification_count() from public, anon;
revoke all on function public.mark_notifications_read(uuid[]) from public, anon;
revoke all on function public.reopen_internship(uuid) from public, anon;
revoke all on function public.delete_my_account() from public, anon;

grant execute on function public.submit_education_proof(uuid, text, text, integer) to authenticated, service_role;
grant execute on function public.request_company_verification() to authenticated, service_role;
grant execute on function public.list_pending_verifications() to authenticated, service_role;
grant execute on function public.review_education_proof(uuid, boolean, text) to authenticated, service_role;
grant execute on function public.review_company_verification(uuid, boolean, text) to authenticated, service_role;
grant execute on function public.moderate_internship(uuid, text, text) to authenticated, service_role;
grant execute on function public.report_internship(uuid, text, text) to authenticated, service_role;
grant execute on function public.resolve_report(uuid, text, text) to authenticated, service_role;
grant execute on function public.list_audit_logs(integer, integer) to authenticated, service_role;
grant execute on function public.list_my_notifications(integer, integer) to authenticated, service_role;
grant execute on function public.get_unread_notification_count() to authenticated, service_role;
grant execute on function public.mark_notifications_read(uuid[]) to authenticated, service_role;
grant execute on function public.reopen_internship(uuid) to authenticated, service_role;
grant execute on function public.delete_my_account() to authenticated, service_role;
