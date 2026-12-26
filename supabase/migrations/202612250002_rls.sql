create or replace function private.current_role()
returns public.app_role
language sql
stable
security definer
set search_path = ''
as $$
  select role from public.profiles where id = (select auth.uid());
$$;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select role = 'admin' from public.profiles where id = (select auth.uid())), false);
$$;

create or replace function private.is_company_member(p_company_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.company_members cm
    where cm.company_id = p_company_id
      and cm.user_id = (select auth.uid())
  );
$$;

create or replace function private.owns_internship(p_internship_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.internships i
    join public.company_members cm on cm.company_id = i.company_id
    where i.id = p_internship_id
      and cm.user_id = (select auth.uid())
  );
$$;

create or replace function private.can_view_application(p_application_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.applications a
    where a.id = p_application_id
      and (
        a.student_id = (select auth.uid())
        or private.owns_internship(a.internship_id)
        or private.is_admin()
      )
  );
$$;

create or replace function private.recruiter_can_view_resume(p_student_folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.applications a
    join public.internships i on i.id = a.internship_id
    join public.company_members cm on cm.company_id = i.company_id
    where a.student_id::text = p_student_folder
      and cm.user_id = (select auth.uid())
      and a.status <> 'withdrawn'
  );
$$;

revoke all on function private.current_role() from public;
revoke all on function private.is_admin() from public;
revoke all on function private.is_company_member(uuid) from public;
revoke all on function private.owns_internship(uuid) from public;
revoke all on function private.can_view_application(uuid) from public;
revoke all on function private.recruiter_can_view_resume(text) from public;
grant execute on function private.current_role() to authenticated, service_role;
grant execute on function private.is_admin() to authenticated, service_role;
grant execute on function private.is_company_member(uuid) to authenticated, service_role;
grant execute on function private.owns_internship(uuid) to authenticated, service_role;
grant execute on function private.can_view_application(uuid) to authenticated, service_role;
grant execute on function private.recruiter_can_view_resume(text) to authenticated, service_role;

alter table public.profiles enable row level security;
alter table public.student_profiles enable row level security;
alter table public.educations enable row level security;
alter table public.skills enable row level security;
alter table public.student_skills enable row level security;
alter table public.companies enable row level security;
alter table public.company_members enable row level security;
alter table public.internships enable row level security;
alter table public.eligibility_rules enable row level security;
alter table public.internship_skills enable row level security;
alter table public.saved_internships enable row level security;
alter table public.applications enable row level security;
alter table public.application_status_history enable row level security;

revoke all on public.profiles, public.student_profiles, public.educations, public.skills,
  public.student_skills, public.companies, public.company_members, public.internships,
  public.eligibility_rules, public.internship_skills, public.saved_internships,
  public.applications, public.application_status_history from anon, authenticated;
revoke all on sequence public.skills_id_seq, public.application_status_history_id_seq from anon, authenticated;

grant select on public.profiles to authenticated;
grant update (full_name) on public.profiles to authenticated;

grant select, insert, update, delete on public.student_profiles to authenticated;
grant select, insert, update, delete on public.educations to authenticated;
grant select on public.skills to authenticated;
grant select, insert, delete on public.student_skills to authenticated;

grant select on public.companies to authenticated;
grant select on public.company_members to authenticated;
grant select on public.internships to authenticated;
grant select on public.eligibility_rules to authenticated;
grant select on public.internship_skills to authenticated;
grant select, insert, delete on public.saved_internships to authenticated;
grant select on public.applications to authenticated;
grant select on public.application_status_history to authenticated;

grant all on public.profiles, public.student_profiles, public.educations, public.skills,
  public.student_skills, public.companies, public.company_members, public.internships,
  public.eligibility_rules, public.internship_skills, public.saved_internships,
  public.applications, public.application_status_history to service_role;
grant all on sequence public.skills_id_seq, public.application_status_history_id_seq to service_role;

create policy profiles_select on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or private.is_admin());
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy student_profiles_select_own on public.student_profiles
  for select to authenticated using (user_id = (select auth.uid()));
create policy student_profiles_insert_own on public.student_profiles
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy student_profiles_update_own on public.student_profiles
  for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy student_profiles_delete_own on public.student_profiles
  for delete to authenticated using (user_id = (select auth.uid()));

create policy educations_select_own on public.educations
  for select to authenticated using (user_id = (select auth.uid()));
create policy educations_insert_own on public.educations
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy educations_update_own on public.educations
  for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy educations_delete_own on public.educations
  for delete to authenticated using (user_id = (select auth.uid()));

create policy skills_select_authenticated on public.skills
  for select to authenticated using (true);

create policy student_skills_select_own on public.student_skills
  for select to authenticated using (user_id = (select auth.uid()));
create policy student_skills_insert_own on public.student_skills
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy student_skills_delete_own on public.student_skills
  for delete to authenticated using (user_id = (select auth.uid()));

create policy companies_select_authenticated on public.companies
  for select to authenticated using (true);
create policy companies_update_members on public.companies
  for update to authenticated
  using (private.is_company_member(id))
  with check (private.is_company_member(id));

create policy company_members_select_own on public.company_members
  for select to authenticated using (user_id = (select auth.uid()) or private.is_admin());

create policy internships_select_visible on public.internships
  for select to authenticated
  using (status = 'published' or private.is_company_member(company_id) or private.is_admin());

create policy eligibility_rules_select_visible on public.eligibility_rules
  for select to authenticated
  using (
    private.is_admin()
    or private.owns_internship(internship_id)
    or exists (
      select 1 from public.internships i
      where i.id = eligibility_rules.internship_id
        and i.status = 'published'
        and i.active_rule_version = eligibility_rules.version
    )
  );

create policy internship_skills_select_visible on public.internship_skills
  for select to authenticated
  using (
    exists (
      select 1 from public.internships i
      where i.id = internship_skills.internship_id
        and (i.status = 'published' or private.is_company_member(i.company_id) or private.is_admin())
    )
  );

create policy saved_internships_select_own on public.saved_internships
  for select to authenticated using (student_id = (select auth.uid()));
create policy saved_internships_insert_own on public.saved_internships
  for insert to authenticated
  with check (
    student_id = (select auth.uid())
    and exists (select 1 from public.internships i where i.id = internship_id and i.status = 'published')
  );
create policy saved_internships_delete_own on public.saved_internships
  for delete to authenticated using (student_id = (select auth.uid()));

create policy applications_select_visible on public.applications
  for select to authenticated
  using (
    student_id = (select auth.uid())
    or private.is_admin()
    or private.owns_internship(internship_id)
  );

create policy application_history_select_visible on public.application_status_history
  for select to authenticated
  using (private.can_view_application(application_id));

drop policy if exists resumes_select_own on storage.objects;
drop policy if exists resumes_select_recruiter on storage.objects;
drop policy if exists resumes_insert_own on storage.objects;
drop policy if exists resumes_update_own on storage.objects;
drop policy if exists resumes_delete_own on storage.objects;

create policy resumes_select_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'resumes'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
create policy resumes_select_recruiter on storage.objects
  for select to authenticated
  using (
    bucket_id = 'resumes'
    and private.recruiter_can_view_resume((storage.foldername(name))[1])
  );
create policy resumes_insert_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'resumes'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
create policy resumes_update_own on storage.objects
  for update to authenticated
  using (
    bucket_id = 'resumes'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'resumes'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
create policy resumes_delete_own on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'resumes'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
