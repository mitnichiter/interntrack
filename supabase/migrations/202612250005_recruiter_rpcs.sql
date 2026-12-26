create or replace function public.create_company(
  p_name text,
  p_website text default null,
  p_sector text default null,
  p_size text default null,
  p_about text default null,
  p_location text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_website text := nullif(btrim(coalesce(p_website, '')), '');
  v_sector text := nullif(btrim(coalesce(p_sector, '')), '');
  v_size text := nullif(btrim(coalesce(p_size, '')), '');
  v_about text := nullif(btrim(coalesce(p_about, '')), '');
  v_location text := nullif(btrim(coalesce(p_location, '')), '');
  v_company public.companies%rowtype;
  v_existing uuid;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if private.current_role() is distinct from 'recruiter'::public.app_role
     and private.current_role() is distinct from 'student'::public.app_role then
    raise exception 'role_not_allowed' using detail = 'Only student or recruiter accounts can create a company.';
  end if;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'invalid_input' using detail = 'Company name must be 1 to 120 characters.';
  end if;
  if v_website is not null and v_website !~ '^https?://[^[:space:]]+$' then
    raise exception 'invalid_input' using detail = 'Website must start with http:// or https://.';
  end if;
  if v_sector is not null and char_length(v_sector) > 80 then
    raise exception 'invalid_input' using detail = 'Sector must be 80 characters or fewer.';
  end if;
  if v_size is not null and char_length(v_size) > 40 then
    raise exception 'invalid_input' using detail = 'Company size must be 40 characters or fewer.';
  end if;
  if v_about is not null and char_length(v_about) > 2000 then
    raise exception 'invalid_input' using detail = 'About must be 2000 characters or fewer.';
  end if;
  if v_location is not null and char_length(v_location) > 120 then
    raise exception 'invalid_input' using detail = 'Location must be 120 characters or fewer.';
  end if;

  select cm.company_id into v_existing from public.company_members cm where cm.user_id = v_uid;
  if v_existing is not null then
    raise exception 'company_exists' using detail = v_existing::text;
  end if;

  begin
    insert into public.companies (created_by, name, website, sector, size, about, location)
    values (v_uid, v_name, v_website, v_sector, v_size, v_about, v_location)
    returning * into v_company;

    insert into public.company_members (company_id, user_id, member_role)
    values (v_company.id, v_uid, 'owner');

    update public.profiles set role = 'recruiter' where id = v_uid;
  exception when unique_violation then
    raise exception 'company_exists' using detail = 'Your account is already linked to a company.';
  end;

  return jsonb_build_object(
    'id', v_company.id, 'name', v_company.name, 'website', v_company.website,
    'sector', v_company.sector, 'size', v_company.size, 'about', v_company.about,
    'location', v_company.location, 'verification_status', v_company.verification_status,
    'created_at', v_company.created_at
  );
end;
$$;

create or replace function public.update_company_profile(
  p_name text,
  p_website text default null,
  p_sector text default null,
  p_size text default null,
  p_about text default null,
  p_location text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_company_id uuid;
  v_name text := btrim(coalesce(p_name, ''));
  v_website text := nullif(btrim(coalesce(p_website, '')), '');
  v_sector text := nullif(btrim(coalesce(p_sector, '')), '');
  v_size text := nullif(btrim(coalesce(p_size, '')), '');
  v_about text := nullif(btrim(coalesce(p_about, '')), '');
  v_location text := nullif(btrim(coalesce(p_location, '')), '');
  v_company public.companies%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = v_uid;
  if v_company_id is null then
    raise exception 'company_required' using detail = 'Create your company profile first.';
  end if;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'invalid_input' using detail = 'Company name must be 1 to 120 characters.';
  end if;
  if v_website is not null and v_website !~ '^https?://[^[:space:]]+$' then
    raise exception 'invalid_input' using detail = 'Website must start with http:// or https://.';
  end if;
  if v_sector is not null and char_length(v_sector) > 80 then
    raise exception 'invalid_input' using detail = 'Sector must be 80 characters or fewer.';
  end if;
  if v_size is not null and char_length(v_size) > 40 then
    raise exception 'invalid_input' using detail = 'Company size must be 40 characters or fewer.';
  end if;
  if v_about is not null and char_length(v_about) > 2000 then
    raise exception 'invalid_input' using detail = 'About must be 2000 characters or fewer.';
  end if;
  if v_location is not null and char_length(v_location) > 120 then
    raise exception 'invalid_input' using detail = 'Location must be 120 characters or fewer.';
  end if;

  update public.companies
     set name = v_name, website = v_website, sector = v_sector, size = v_size,
         about = v_about, location = v_location
   where id = v_company_id
  returning * into v_company;

  return jsonb_build_object(
    'id', v_company.id, 'name', v_company.name, 'website', v_company.website,
    'sector', v_company.sector, 'size', v_company.size, 'about', v_company.about,
    'location', v_company.location, 'verification_status', v_company.verification_status,
    'created_at', v_company.created_at
  );
end;
$$;

create or replace function private.recruiter_internship_json(p_internship public.internships)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select (to_jsonb(p_internship) - 'search_vector') || jsonb_build_object(
    'skills', coalesce((
      select jsonb_agg(s.slug order by s.slug)
      from public.internship_skills isk
      join public.skills s on s.id = isk.skill_id
      where isk.internship_id = p_internship.id
    ), '[]'::jsonb),
    'rules', coalesce((
      select r.rules from public.eligibility_rules r
      where r.internship_id = p_internship.id and r.version = p_internship.active_rule_version
    ), jsonb_build_object('all', '[]'::jsonb))
  );
$$;

revoke all on function private.recruiter_internship_json(public.internships) from public;

create or replace function public.save_internship(
  p_title text,
  p_description text,
  p_work_mode public.work_mode,
  p_commitment public.commitment_type,
  p_duration_weeks integer,
  p_stipend_amount_paise bigint,
  p_stipend_period public.stipend_period,
  p_openings integer,
  p_application_deadline timestamptz,
  p_internship_id uuid default null,
  p_responsibilities text default null,
  p_location_city text default null,
  p_start_date date default null,
  p_rules jsonb default null,
  p_skill_slugs text[] default '{}'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_company_id uuid;
  v_title text := btrim(coalesce(p_title, ''));
  v_description text := btrim(coalesce(p_description, ''));
  v_responsibilities text := nullif(btrim(coalesce(p_responsibilities, '')), '');
  v_city text := nullif(btrim(coalesce(p_location_city, '')), '');
  v_rules jsonb;
  v_slugs text[];
  v_unknown text[];
  v_row public.internships%rowtype;
  v_version integer;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = v_uid;
  if v_company_id is null then
    raise exception 'company_required' using detail = 'Create your company profile first.';
  end if;

  if char_length(v_title) not between 2 and 120 then
    raise exception 'invalid_input' using detail = 'Title must be 2 to 120 characters.';
  end if;
  if char_length(v_description) not between 10 and 5000 then
    raise exception 'invalid_input' using detail = 'Description must be 10 to 5000 characters.';
  end if;
  if v_responsibilities is not null and char_length(v_responsibilities) > 4000 then
    raise exception 'invalid_input' using detail = 'Responsibilities must be 4000 characters or fewer.';
  end if;
  if p_work_mode is null then
    raise exception 'invalid_input' using detail = 'Choose a work mode.';
  end if;
  if p_commitment is null then
    raise exception 'invalid_input' using detail = 'Choose a commitment type.';
  end if;
  if p_work_mode = 'onsite' and v_city is null then
    raise exception 'invalid_input' using detail = 'Add a city for onsite internships.';
  end if;
  if v_city is not null and char_length(v_city) > 100 then
    raise exception 'invalid_input' using detail = 'City must be 100 characters or fewer.';
  end if;
  if p_duration_weeks is null or p_duration_weeks not between 1 and 104 then
    raise exception 'invalid_input' using detail = 'Duration must be between 1 and 104 weeks.';
  end if;
  if p_stipend_amount_paise is null or p_stipend_amount_paise < 0 then
    raise exception 'invalid_input' using detail = 'Stipend cannot be negative.';
  end if;
  if p_stipend_period is null then
    raise exception 'invalid_input' using detail = 'Choose a stipend period.';
  end if;
  if p_stipend_period = 'unpaid' and p_stipend_amount_paise <> 0 then
    raise exception 'invalid_input' using detail = 'An unpaid internship must have a stipend of zero.';
  end if;
  if p_openings is null or p_openings not between 1 and 100 then
    raise exception 'invalid_input' using detail = 'Openings must be between 1 and 100.';
  end if;
  if p_application_deadline is null then
    raise exception 'invalid_input' using detail = 'Add an application deadline.';
  end if;

  v_rules := private.normalize_rules(p_rules);

  select coalesce(array_agg(distinct lower(btrim(x)) order by lower(btrim(x))), '{}'::text[])
  into v_slugs
  from unnest(coalesce(p_skill_slugs, '{}'::text[])) as x
  where nullif(btrim(x), '') is not null;
  v_slugs := coalesce(v_slugs, '{}'::text[]);
  if cardinality(v_slugs) > 15 then
    raise exception 'invalid_input' using detail = 'Choose up to 15 skills.';
  end if;
  select coalesce(array_agg(s order by s), '{}'::text[]) into v_unknown
  from unnest(v_slugs) as s
  where not exists (select 1 from public.skills k where k.slug = s);
  if cardinality(v_unknown) > 0 then
    raise exception 'unknown_skill' using detail = 'Unknown skills: ' || array_to_string(v_unknown, ', ');
  end if;

  if p_internship_id is not null then
    select * into v_row from public.internships where id = p_internship_id for update;
    if not found or v_row.company_id is distinct from v_company_id then
      raise exception 'internship_not_found' using detail = 'This internship does not exist or belongs to another company.';
    end if;
    if v_row.status not in ('draft', 'published') then
      raise exception 'internship_locked' using detail = 'Only draft or open published internships can be edited.';
    end if;
    if v_row.status = 'published' then
      if exists (
        select 1 from public.applications a
        where a.internship_id = v_row.id and a.status <> 'withdrawn'
      ) then
        raise exception 'internship_locked' using detail = 'Applications already exist. Close this posting and create a new one to change it.';
      end if;
      if p_application_deadline <= clock_timestamp() then
        raise exception 'deadline_in_past' using detail = 'A published internship needs a future deadline.';
      end if;
    end if;

    v_version := v_row.active_rule_version;
    if v_version is null or not exists (
      select 1 from public.eligibility_rules r
      where r.internship_id = v_row.id and r.version = v_version and r.rules = v_rules
    ) then
      select coalesce(max(r.version), 0) + 1 into v_version
      from public.eligibility_rules r where r.internship_id = v_row.id;
      insert into public.eligibility_rules (internship_id, version, rules, created_by)
      values (v_row.id, v_version, v_rules, v_uid);
    end if;

    update public.internships
       set title = v_title,
           description = v_description,
           responsibilities = v_responsibilities,
           work_mode = p_work_mode,
           commitment = p_commitment,
           location_city = v_city,
           duration_weeks = p_duration_weeks,
           stipend_amount_paise = p_stipend_amount_paise,
           stipend_period = p_stipend_period,
           openings = p_openings,
           application_deadline = p_application_deadline,
           start_date = p_start_date,
           active_rule_version = v_version
     where id = v_row.id
    returning * into v_row;

    delete from public.internship_skills where internship_id = v_row.id;
  else
    insert into public.internships (
      company_id, created_by, title, description, responsibilities, work_mode, commitment,
      location_city, duration_weeks, stipend_amount_paise, stipend_period, openings,
      application_deadline, start_date, active_rule_version
    ) values (
      v_company_id, v_uid, v_title, v_description, v_responsibilities, p_work_mode, p_commitment,
      v_city, p_duration_weeks, p_stipend_amount_paise, p_stipend_period, p_openings,
      p_application_deadline, p_start_date, null
    )
    returning * into v_row;

    insert into public.eligibility_rules (internship_id, version, rules, created_by)
    values (v_row.id, 1, v_rules, v_uid);

    update public.internships set active_rule_version = 1 where id = v_row.id returning * into v_row;
  end if;

  insert into public.internship_skills (internship_id, skill_id)
  select v_row.id, s.id from public.skills s where s.slug = any(v_slugs);

  return private.recruiter_internship_json(v_row);
end;
$$;

create or replace function public.publish_internship(p_internship_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_company_id uuid;
  v_row public.internships%rowtype;
begin
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = auth.uid();
  if v_company_id is null then
    raise exception 'company_required' using detail = 'Create your company profile first.';
  end if;

  select * into v_row from public.internships where id = p_internship_id for update;
  if not found or v_row.company_id is distinct from v_company_id then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or belongs to another company.';
  end if;
  if v_row.status <> 'draft' then
    raise exception 'invalid_state' using detail = 'Only draft internships can be published.';
  end if;
  if v_row.application_deadline <= clock_timestamp() then
    raise exception 'deadline_in_past' using detail = 'Set a future application deadline before publishing.';
  end if;

  if v_row.active_rule_version is null then
    insert into public.eligibility_rules (internship_id, version, rules, created_by)
    values (v_row.id, 1, jsonb_build_object('all', '[]'::jsonb), auth.uid());
    update public.internships set active_rule_version = 1 where id = v_row.id;
  end if;

  update public.internships
     set status = 'published', published_at = clock_timestamp(), closed_at = null
   where id = v_row.id
  returning * into v_row;

  return private.recruiter_internship_json(v_row);
end;
$$;

create or replace function public.close_internship(p_internship_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_company_id uuid;
  v_row public.internships%rowtype;
begin
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = auth.uid();
  if v_company_id is null then
    raise exception 'company_required' using detail = 'Create your company profile first.';
  end if;

  select * into v_row from public.internships where id = p_internship_id for update;
  if not found or v_row.company_id is distinct from v_company_id then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or belongs to another company.';
  end if;
  if v_row.status <> 'published' then
    raise exception 'invalid_state' using detail = 'Only published internships can be closed.';
  end if;

  update public.internships
     set status = 'closed', closed_at = clock_timestamp()
   where id = v_row.id
  returning * into v_row;

  return private.recruiter_internship_json(v_row);
end;
$$;

create or replace function public.get_internship(p_internship_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.internships%rowtype;
  v_company public.companies%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;

  select * into v_row from public.internships where id = p_internship_id;
  if not found or (
    v_row.status <> 'published'
    and not private.owns_internship(p_internship_id)
    and not private.is_admin()
  ) then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or is not available.';
  end if;

  select * into v_company from public.companies where id = v_row.company_id;

  return (to_jsonb(v_row) - 'search_vector') || jsonb_build_object(
    'company', jsonb_build_object(
      'id', v_company.id, 'name', v_company.name, 'website', v_company.website,
      'sector', v_company.sector, 'size', v_company.size, 'about', v_company.about,
      'location', v_company.location, 'verification_status', v_company.verification_status
    ),
    'skills', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name) order by s.name)
      from public.internship_skills isk
      join public.skills s on s.id = isk.skill_id
      where isk.internship_id = v_row.id
    ), '[]'::jsonb),
    'rules', coalesce((
      select r.rules from public.eligibility_rules r
      where r.internship_id = v_row.id and r.version = v_row.active_rule_version
    ), jsonb_build_object('all', '[]'::jsonb)),
    'is_open', v_row.status = 'published' and v_row.application_deadline > clock_timestamp()
  );
end;
$$;

create or replace function public.list_recruiter_internships()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_company_id uuid;
  v_result jsonb;
begin
  select cm.company_id into v_company_id from public.company_members cm where cm.user_id = auth.uid();
  if v_company_id is null then
    raise exception 'company_required' using detail = 'Create your company profile first.';
  end if;

  select coalesce(jsonb_agg(
    private.recruiter_internship_json(i) || jsonb_build_object(
      'applicant_count', (
        select count(*)::int from public.applications a
        where a.internship_id = i.id and a.status <> 'withdrawn'
      ),
      'status_counts', jsonb_build_object(
        'submitted', (select count(*)::int from public.applications a where a.internship_id = i.id and a.status = 'submitted'),
        'under_review', (select count(*)::int from public.applications a where a.internship_id = i.id and a.status = 'under_review'),
        'shortlisted', (select count(*)::int from public.applications a where a.internship_id = i.id and a.status = 'shortlisted'),
        'rejected', (select count(*)::int from public.applications a where a.internship_id = i.id and a.status = 'rejected'),
        'withdrawn', (select count(*)::int from public.applications a where a.internship_id = i.id and a.status = 'withdrawn')
      )
    ) order by i.updated_at desc, i.id desc
  ), '[]'::jsonb) into v_result
  from public.internships i
  where i.company_id = v_company_id;

  return v_result;
end;
$$;

create or replace function private.contact_visible(p_status public.application_status)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_status in (
    'shortlisted', 'interview_scheduled', 'selected', 'offer_sent',
    'offer_accepted', 'offer_declined', 'offer_expired', 'internship_active', 'completed'
  );
$$;

revoke all on function private.contact_visible(public.application_status) from public;

create or replace function private.applicant_public_json(p_application_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', a.id,
    'internship_id', a.internship_id,
    'status', a.status,
    'version', a.version,
    'submitted_at', a.submitted_at,
    'updated_at', a.updated_at,
    'note', a.note,
    'resume_filename', sp.resume_filename,
    'resume_path', a.resume_path,
    'student', jsonb_build_object(
      'id', p.id,
      'full_name', p.full_name,
      'headline', sp.headline,
      'location', sp.location,
      'contact_email', case when private.contact_visible(a.status) then p.email else null end,
      'contact_phone', case when private.contact_visible(a.status) then sp.phone else null end,
      'cgpa', (select max(e.cgpa) from public.educations e where e.user_id = p.id),
      'graduation_year', (select min(e.end_year) from public.educations e where e.user_id = p.id),
      'education', coalesce((
        select jsonb_agg(jsonb_build_object(
          'institution', e.institution, 'degree', e.degree, 'field_of_study', e.field_of_study,
          'start_year', e.start_year, 'end_year', e.end_year, 'cgpa', e.cgpa
        ) order by e.end_year desc, e.id)
        from public.educations e where e.user_id = p.id
      ), '[]'::jsonb),
      'skills', coalesce((
        select jsonb_agg(jsonb_build_object('slug', s.slug, 'name', s.name) order by s.name)
        from public.student_skills ss
        join public.skills s on s.id = ss.skill_id
        where ss.user_id = p.id
      ), '[]'::jsonb)
    )
  )
  from public.applications a
  join public.profiles p on p.id = a.student_id
  left join public.student_profiles sp on sp.user_id = p.id
  where a.id = p_application_id;
$$;

revoke all on function private.applicant_public_json(uuid) from public;

create or replace function public.list_internship_applicants(
  p_internship_id uuid,
  p_status public.application_status default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 50), 100));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_items jsonb;
  v_total integer;
begin
  if not private.owns_internship(p_internship_id) and not private.is_admin() then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or is not available.';
  end if;

  with filtered as (
    select a.id, a.submitted_at, count(*) over () as total_count
    from public.applications a
    where a.internship_id = p_internship_id
      and (
        (p_status is null and a.status <> 'withdrawn')
        or (p_status is not null and a.status = p_status)
      )
    order by a.submitted_at asc, a.id asc
    limit v_limit offset v_offset
  )
  select
    coalesce(jsonb_agg(private.applicant_public_json(f.id) order by f.submitted_at asc, f.id asc), '[]'::jsonb),
    coalesce(max(f.total_count), 0)::int
  into v_items, v_total
  from filtered f;

  return jsonb_build_object('items', coalesce(v_items, '[]'::jsonb), 'total', v_total, 'limit', v_limit, 'offset', v_offset);
end;
$$;

create or replace function public.get_applicant_detail(p_application_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_app public.applications%rowtype;
  v_result jsonb;
begin
  select * into v_app from public.applications where id = p_application_id;
  if not found or (not private.owns_internship(v_app.internship_id) and not private.is_admin()) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;

  v_result := private.applicant_public_json(v_app.id);
  return v_result || jsonb_build_object(
    'eligibility_result', v_app.eligibility_result,
    'history', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', h.id, 'from_status', h.from_status, 'to_status', h.to_status,
        'note', h.note, 'created_at', h.created_at, 'actor_name', ap.full_name
      ) order by h.created_at, h.id)
      from public.application_status_history h
      left join public.profiles ap on ap.id = h.actor_id
      where h.application_id = v_app.id
    ), '[]'::jsonb)
  );
end;
$$;

create or replace function public.update_application_status(
  p_application_id uuid,
  p_to_status public.application_status,
  p_note text default null,
  p_expected_version integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_old_status public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if p_to_status is null then
    raise exception 'invalid_input' using detail = 'Choose a new application status.';
  end if;

  select * into v_app from public.applications where id = p_application_id for update;
  if not found or not private.owns_internship(v_app.internship_id) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;

  if v_note is not null and char_length(v_note) > 1000 then
    raise exception 'invalid_input' using detail = 'Note must be 1000 characters or fewer.';
  end if;
  if p_to_status = 'rejected' and v_note is null then
    raise exception 'note_required' using detail = 'Add a short reason when rejecting an applicant.';
  end if;
  if p_expected_version is not null and v_app.version <> p_expected_version then
    raise exception 'stale_version' using detail = jsonb_build_object('current_version', v_app.version, 'current_status', v_app.status)::text;
  end if;
  if not private.can_transition(v_app.status, p_to_status, 'recruiter') then
    raise exception 'application_state_conflict' using detail = jsonb_build_object(
      'current_status', v_app.status, 'requested_status', p_to_status
    )::text;
  end if;

  v_old_status := v_app.status;

  update public.applications
     set status = p_to_status,
         version = version + 1
   where id = v_app.id
  returning * into v_app;

  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old_status, p_to_status, v_uid, v_note);

  return (to_jsonb(v_app) - 'idempotency_key');
end;
$$;

revoke all on function public.create_company(text, text, text, text, text, text) from public, anon;
revoke all on function public.update_company_profile(text, text, text, text, text, text) from public, anon;
revoke all on function public.save_internship(text, text, public.work_mode, public.commitment_type, integer, bigint, public.stipend_period, integer, timestamptz, uuid, text, text, date, jsonb, text[]) from public, anon;
revoke all on function public.publish_internship(uuid) from public, anon;
revoke all on function public.close_internship(uuid) from public, anon;
revoke all on function public.get_internship(uuid) from public, anon;
revoke all on function public.list_recruiter_internships() from public, anon;
revoke all on function public.list_internship_applicants(uuid, public.application_status, integer, integer) from public, anon;
revoke all on function public.get_applicant_detail(uuid) from public, anon;
revoke all on function public.update_application_status(uuid, public.application_status, text, integer) from public, anon;

grant execute on function public.create_company(text, text, text, text, text, text) to authenticated, service_role;
grant execute on function public.update_company_profile(text, text, text, text, text, text) to authenticated, service_role;
grant execute on function public.save_internship(text, text, public.work_mode, public.commitment_type, integer, bigint, public.stipend_period, integer, timestamptz, uuid, text, text, date, jsonb, text[]) to authenticated, service_role;
grant execute on function public.publish_internship(uuid) to authenticated, service_role;
grant execute on function public.close_internship(uuid) to authenticated, service_role;
grant execute on function public.get_internship(uuid) to authenticated, service_role;
grant execute on function public.list_recruiter_internships() to authenticated, service_role;
grant execute on function public.list_internship_applicants(uuid, public.application_status, integer, integer) to authenticated, service_role;
grant execute on function public.get_applicant_detail(uuid) to authenticated, service_role;
grant execute on function public.update_application_status(uuid, public.application_status, text, integer) to authenticated, service_role;
