create extension if not exists pgcrypto;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

create type public.app_role as enum ('student', 'recruiter', 'admin');
create type public.work_mode as enum ('onsite', 'remote', 'hybrid');
create type public.commitment_type as enum ('full_time', 'part_time');
create type public.stipend_period as enum ('month', 'total', 'unpaid');
create type public.internship_status as enum ('draft', 'published', 'closed', 'archived');
create type public.verification_status as enum ('unverified', 'pending', 'verified', 'rejected');
create type public.application_status as enum (
  'submitted', 'under_review', 'shortlisted', 'interview_scheduled', 'selected',
  'rejected', 'withdrawn', 'offer_sent', 'offer_accepted', 'offer_declined',
  'offer_expired', 'internship_active', 'completed'
);

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role public.app_role not null default 'student',
  full_name text not null check (char_length(btrim(full_name)) between 1 and 120),
  email text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.student_profiles (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  headline text check (headline is null or char_length(headline) <= 120),
  location text check (location is null or char_length(location) <= 100),
  phone text check (phone is null or phone ~ '^[0-9+() -]{7,20}$'),
  resume_path text,
  resume_filename text,
  resume_size_bytes integer check (resume_size_bytes is null or resume_size_bytes between 0 and 5242880),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint student_profiles_resume_pair check ((resume_path is null) = (resume_filename is null)),
  constraint student_profiles_resume_owner check (
    resume_path is null or split_part(resume_path, '/', 1) = user_id::text
  )
);

create table public.educations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  institution text not null check (char_length(btrim(institution)) between 2 and 160),
  degree text not null check (char_length(btrim(degree)) between 2 and 80),
  field_of_study text not null check (char_length(btrim(field_of_study)) between 2 and 80),
  start_year integer not null check (start_year between 1980 and 2100),
  end_year integer not null check (end_year between 1980 and 2100),
  cgpa numeric(4, 2) check (cgpa is null or cgpa between 0 and 10),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint educations_year_order check (end_year >= start_year)
);

create index educations_user_id_idx on public.educations (user_id, end_year);

create table public.skills (
  id bigserial primary key,
  slug text not null unique check (slug ~ '^[a-z0-9+#.-]+$'),
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);

create table public.student_skills (
  user_id uuid not null references public.profiles (id) on delete cascade,
  skill_id bigint not null references public.skills (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, skill_id)
);

create table public.companies (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.profiles (id) on delete set null,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  website text check (website is null or website ~ '^https?://[^[:space:]]+$'),
  sector text check (sector is null or char_length(sector) <= 80),
  size text check (size is null or char_length(size) <= 40),
  about text check (about is null or char_length(about) <= 2000),
  location text check (location is null or char_length(location) <= 120),
  verification_status public.verification_status not null default 'unverified',
  verified_by uuid references public.profiles (id) on delete set null,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.company_members (
  company_id uuid not null references public.companies (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  member_role text not null default 'owner' check (member_role in ('owner', 'member')),
  created_at timestamptz not null default now(),
  primary key (company_id, user_id),
  constraint company_members_one_company_per_user unique (user_id)
);

create table public.internships (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies (id) on delete cascade,
  created_by uuid references public.profiles (id) on delete set null,
  title text not null check (char_length(btrim(title)) between 2 and 120),
  description text not null check (char_length(btrim(description)) between 10 and 5000),
  responsibilities text check (responsibilities is null or char_length(responsibilities) <= 4000),
  work_mode public.work_mode not null,
  commitment public.commitment_type not null,
  location_city text check (location_city is null or char_length(location_city) <= 100),
  duration_weeks integer not null check (duration_weeks between 1 and 104),
  stipend_amount_paise bigint not null default 0 check (stipend_amount_paise >= 0),
  stipend_period public.stipend_period not null default 'month',
  openings integer not null default 1 check (openings between 1 and 100),
  application_deadline timestamptz not null,
  start_date date,
  status public.internship_status not null default 'draft',
  active_rule_version integer,
  published_at timestamptz,
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  search_vector tsvector generated always as (
    to_tsvector(
      'english',
      coalesce(title, '') || ' ' || coalesce(description, '') || ' ' || coalesce(responsibilities, '')
    )
  ) stored,
  constraint internships_unpaid_amount check (stipend_period <> 'unpaid' or stipend_amount_paise = 0),
  constraint internships_onsite_city check (
    work_mode <> 'onsite' or (location_city is not null and char_length(btrim(location_city)) > 0)
  )
);

create index internships_company_id_idx on public.internships (company_id, updated_at desc);
create index internships_status_published_idx on public.internships (status, published_at desc, id desc);
create index internships_deadline_idx on public.internships (application_deadline);
create index internships_search_vector_idx on public.internships using gin (search_vector);

create table public.eligibility_rules (
  id uuid primary key default gen_random_uuid(),
  internship_id uuid not null references public.internships (id) on delete cascade,
  version integer not null check (version >= 1),
  rules jsonb not null,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint eligibility_rules_version_unique unique (internship_id, version)
);

create table public.internship_skills (
  internship_id uuid not null references public.internships (id) on delete cascade,
  skill_id bigint not null references public.skills (id) on delete cascade,
  primary key (internship_id, skill_id)
);

create index internship_skills_skill_idx on public.internship_skills (skill_id, internship_id);

create table public.saved_internships (
  student_id uuid not null references public.profiles (id) on delete cascade,
  internship_id uuid not null references public.internships (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (student_id, internship_id)
);

create table public.applications (
  id uuid primary key default gen_random_uuid(),
  internship_id uuid not null references public.internships (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  rule_version integer,
  eligibility_result jsonb not null default '{}'::jsonb,
  status public.application_status not null default 'submitted',
  resume_path text,
  note text check (note is null or char_length(note) <= 1000),
  idempotency_key uuid not null,
  version integer not null default 1 check (version >= 1),
  submitted_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  withdrawn_at timestamptz,
  constraint applications_student_idempotency_unique unique (student_id, idempotency_key)
);

create unique index applications_one_active_idx
  on public.applications (internship_id, student_id)
  where status <> 'withdrawn';
create index applications_internship_status_idx
  on public.applications (internship_id, status, submitted_at, id);
create index applications_student_submitted_idx
  on public.applications (student_id, submitted_at desc, id desc);

create table public.application_status_history (
  id bigserial primary key,
  application_id uuid not null references public.applications (id) on delete cascade,
  from_status public.application_status,
  to_status public.application_status not null,
  actor_id uuid references public.profiles (id) on delete set null,
  note text check (note is null or char_length(note) <= 1000),
  created_at timestamptz not null default now()
);

create index application_status_history_application_idx
  on public.application_status_history (application_id, created_at, id);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger student_profiles_updated_at before update on public.student_profiles
  for each row execute function private.set_updated_at();
create trigger educations_updated_at before update on public.educations
  for each row execute function private.set_updated_at();
create trigger companies_updated_at before update on public.companies
  for each row execute function private.set_updated_at();
create trigger internships_updated_at before update on public.internships
  for each row execute function private.set_updated_at();
create trigger applications_updated_at before update on public.applications
  for each row execute function private.set_updated_at();

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (
    new.id,
    new.email,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(new.email, '@', 1)),
    'student'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('resumes', 'resumes', false, 5242880, array['application/pdf'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;
