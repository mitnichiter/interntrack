create or replace function private.require_student()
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
  if private.current_role() is distinct from 'student'::public.app_role then
    raise exception 'role_not_allowed' using detail = 'This action is only available to student accounts.';
  end if;
  return v_uid;
end;
$$;

revoke all on function private.require_student() from public;
grant execute on function private.require_student() to authenticated, service_role;

create or replace function public.get_bootstrap()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_profile jsonb;
  v_company jsonb;
  v_student_profile jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;

  select jsonb_build_object(
    'id', p.id, 'email', p.email, 'full_name', p.full_name, 'role', p.role, 'created_at', p.created_at
  ) into v_profile
  from public.profiles p
  where p.id = v_uid;

  if v_profile is null then
    raise exception 'profile_not_found' using detail = 'Your account profile is missing. Contact support.';
  end if;

  select jsonb_build_object(
    'id', c.id, 'name', c.name, 'website', c.website, 'sector', c.sector, 'size', c.size,
    'about', c.about, 'location', c.location, 'verification_status', c.verification_status,
    'created_at', c.created_at
  ) into v_company
  from public.company_members cm
  join public.companies c on c.id = cm.company_id
  where cm.user_id = v_uid;

  select to_jsonb(sp) into v_student_profile
  from public.student_profiles sp
  where sp.user_id = v_uid;

  return jsonb_build_object(
    'profile', v_profile,
    'company', coalesce(v_company, 'null'::jsonb),
    'student_profile', coalesce(v_student_profile, 'null'::jsonb)
  );
end;
$$;

create or replace function public.get_my_student_profile()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_profile jsonb;
  v_educations jsonb;
  v_skills jsonb;
  v_catalog jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;

  select to_jsonb(sp) into v_profile from public.student_profiles sp where sp.user_id = v_uid;

  select coalesce(jsonb_agg(to_jsonb(e) order by e.end_year desc, e.created_at desc, e.id), '[]'::jsonb)
  into v_educations
  from public.educations e
  where e.user_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name) order by s.name), '[]'::jsonb)
  into v_skills
  from public.student_skills ss
  join public.skills s on s.id = ss.skill_id
  where ss.user_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name) order by s.name), '[]'::jsonb)
  into v_catalog
  from public.skills s;

  return jsonb_build_object(
    'profile', coalesce(v_profile, 'null'::jsonb),
    'educations', v_educations,
    'skills', v_skills,
    'skill_catalog', v_catalog
  );
end;
$$;

create or replace function public.save_student_profile(
  p_headline text default null,
  p_location text default null,
  p_phone text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_headline text := nullif(btrim(coalesce(p_headline, '')), '');
  v_location text := nullif(btrim(coalesce(p_location, '')), '');
  v_phone text := nullif(btrim(coalesce(p_phone, '')), '');
  v_row public.student_profiles%rowtype;
begin
  if v_headline is not null and char_length(v_headline) > 120 then
    raise exception 'invalid_input' using detail = 'Headline must be 120 characters or fewer.';
  end if;
  if v_location is not null and char_length(v_location) > 100 then
    raise exception 'invalid_input' using detail = 'Location must be 100 characters or fewer.';
  end if;
  if v_phone is not null and v_phone !~ '^[0-9+() -]{7,20}$' then
    raise exception 'invalid_input' using detail = 'Enter a valid phone number with 7 to 20 digits.';
  end if;

  insert into public.student_profiles (user_id, headline, location, phone)
  values (v_uid, v_headline, v_location, v_phone)
  on conflict (user_id) do update
    set headline = excluded.headline,
        location = excluded.location,
        phone = excluded.phone
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

create or replace function public.save_education(
  p_institution text,
  p_degree text,
  p_field_of_study text,
  p_start_year integer,
  p_end_year integer,
  p_education_id uuid default null,
  p_cgpa numeric default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_institution text := btrim(coalesce(p_institution, ''));
  v_degree text := btrim(coalesce(p_degree, ''));
  v_field text := btrim(coalesce(p_field_of_study, ''));
  v_row public.educations%rowtype;
begin
  if char_length(v_institution) not between 2 and 160 then
    raise exception 'invalid_input' using detail = 'Institution must be 2 to 160 characters.';
  end if;
  if char_length(v_degree) not between 2 and 80 then
    raise exception 'invalid_input' using detail = 'Degree must be 2 to 80 characters.';
  end if;
  if char_length(v_field) not between 2 and 80 then
    raise exception 'invalid_input' using detail = 'Field of study must be 2 to 80 characters.';
  end if;
  if p_start_year is null or p_start_year not between 1980 and 2100 then
    raise exception 'invalid_input' using detail = 'Start year must be between 1980 and 2100.';
  end if;
  if p_end_year is null or p_end_year not between 1980 and 2100 or p_end_year < p_start_year then
    raise exception 'invalid_input' using detail = 'End year must be between 1980 and 2100 and not before the start year.';
  end if;
  if p_cgpa is not null and (p_cgpa < 0 or p_cgpa > 10) then
    raise exception 'invalid_input' using detail = 'CGPA must be between 0 and 10.';
  end if;

  if p_education_id is null then
    insert into public.educations (user_id, institution, degree, field_of_study, start_year, end_year, cgpa)
    values (v_uid, v_institution, v_degree, v_field, p_start_year, p_end_year, p_cgpa)
    returning * into v_row;
  else
    update public.educations
       set institution = v_institution,
           degree = v_degree,
           field_of_study = v_field,
           start_year = p_start_year,
           end_year = p_end_year,
           cgpa = p_cgpa
     where id = p_education_id
       and user_id = v_uid
    returning * into v_row;
    if not found then
      raise exception 'education_not_found' using detail = 'This education entry no longer exists.';
    end if;
  end if;

  return to_jsonb(v_row);
end;
$$;

create or replace function public.delete_education(p_education_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
begin
  delete from public.educations where id = p_education_id and user_id = v_uid;
  if not found then
    raise exception 'education_not_found' using detail = 'This education entry no longer exists.';
  end if;
  return true;
end;
$$;

create or replace function public.set_student_skills(p_skill_ids bigint[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_ids bigint[];
  v_found integer;
  v_result jsonb;
begin
  select coalesce(array_agg(distinct x order by x), '{}') into v_ids
  from unnest(coalesce(p_skill_ids, '{}'::bigint[])) as x
  where x is not null;

  if cardinality(v_ids) > 20 then
    raise exception 'invalid_input' using detail = 'Choose up to 20 skills.';
  end if;

  select count(*) into v_found from public.skills where id = any(v_ids);
  if v_found <> cardinality(v_ids) then
    raise exception 'unknown_skill' using detail = 'One or more selected skills do not exist in the skill catalog.';
  end if;

  delete from public.student_skills where user_id = v_uid;
  insert into public.student_skills (user_id, skill_id)
  select v_uid, s.id from public.skills s where s.id = any(v_ids);

  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name) order by s.name), '[]'::jsonb)
  into v_result
  from public.skills s
  where s.id = any(v_ids);

  return v_result;
end;
$$;

create or replace function public.set_student_resume(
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
  v_uid uuid := private.require_student();
  v_path text := btrim(coalesce(p_path, ''));
  v_filename text := btrim(coalesce(p_filename, ''));
  v_row public.student_profiles%rowtype;
begin
  if v_path not like (v_uid::text || '/%') or char_length(v_path) > 200 or position('..' in v_path) > 0 then
    raise exception 'invalid_input' using detail = 'Resume files must be stored in your own folder.';
  end if;
  if char_length(v_filename) not between 1 and 120 or lower(v_filename) not like '%.pdf' then
    raise exception 'invalid_input' using detail = 'Upload a PDF resume (up to 5 MB).';
  end if;
  if p_size_bytes is null or p_size_bytes not between 1 and 5242880 then
    raise exception 'invalid_input' using detail = 'Resume size must be between 1 byte and 5 MB.';
  end if;
  if not exists (
    select 1 from storage.objects o where o.bucket_id = 'resumes' and o.name = v_path
  ) then
    raise exception 'resume_upload_missing' using detail = 'Upload the PDF before saving it to your profile.';
  end if;

  insert into public.student_profiles (user_id, resume_path, resume_filename, resume_size_bytes)
  values (v_uid, v_path, v_filename, p_size_bytes)
  on conflict (user_id) do update
    set resume_path = excluded.resume_path,
        resume_filename = excluded.resume_filename,
        resume_size_bytes = excluded.resume_size_bytes
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

revoke all on function public.get_bootstrap() from public, anon;
revoke all on function public.get_my_student_profile() from public, anon;
revoke all on function public.save_student_profile(text, text, text) from public, anon;
revoke all on function public.save_education(text, text, text, integer, integer, uuid, numeric) from public, anon;
revoke all on function public.delete_education(uuid) from public, anon;
revoke all on function public.set_student_skills(bigint[]) from public, anon;
revoke all on function public.set_student_resume(text, text, integer) from public, anon;

grant execute on function public.get_bootstrap() to authenticated, service_role;
grant execute on function public.get_my_student_profile() to authenticated, service_role;
grant execute on function public.save_student_profile(text, text, text) to authenticated, service_role;
grant execute on function public.save_education(text, text, text, integer, integer, uuid, numeric) to authenticated, service_role;
grant execute on function public.delete_education(uuid) to authenticated, service_role;
grant execute on function public.set_student_skills(bigint[]) to authenticated, service_role;
grant execute on function public.set_student_resume(text, text, integer) to authenticated, service_role;
