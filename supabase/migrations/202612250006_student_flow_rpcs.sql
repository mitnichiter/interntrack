create or replace function private.can_transition(
  p_from public.application_status,
  p_to public.application_status,
  p_actor text
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case p_actor
    when 'student' then
      p_from in ('submitted', 'under_review', 'shortlisted', 'interview_scheduled') and p_to = 'withdrawn'
    when 'recruiter' then
      (p_from = 'submitted' and p_to in ('under_review', 'shortlisted', 'rejected'))
      or (p_from = 'under_review' and p_to in ('shortlisted', 'rejected'))
      or (p_from = 'shortlisted' and p_to = 'rejected')
    else false
  end;
$$;

create or replace function private.application_json(p_application public.applications)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select to_jsonb(p_application) - 'idempotency_key';
$$;

revoke all on function private.can_transition(public.application_status, public.application_status, text) from public;
revoke all on function private.application_json(public.applications) from public;

create or replace function private.escape_like(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select replace(replace(replace(p_text, '\', '\\'), '%', '\%'), '_', '\_');
$$;

revoke all on function private.escape_like(text) from public;

create or replace function public.search_internships(
  p_q text default null,
  p_city text default null,
  p_work_mode public.work_mode default null,
  p_commitment public.commitment_type default null,
  p_min_stipend_paise bigint default null,
  p_skill text default null,
  p_saved_only boolean default false,
  p_limit integer default 20,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(btrim(coalesce(p_q, '')), '');
  v_city text := nullif(btrim(coalesce(p_city, '')), '');
  v_skill text := lower(nullif(btrim(coalesce(p_skill, '')), ''));
  v_q_like text;
  v_city_like text;
  v_items jsonb;
  v_total integer;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;

  if v_q is not null then
    v_q_like := '%' || private.escape_like(v_q) || '%';
  end if;
  if v_city is not null then
    v_city_like := '%' || private.escape_like(v_city) || '%';
  end if;

  with filtered as (
    select
      i.id, i.company_id, i.title, i.description, i.work_mode, i.commitment, i.location_city,
      i.duration_weeks, i.stipend_amount_paise, i.stipend_period, i.openings,
      i.application_deadline, i.start_date, i.published_at,
      c.name as company_name, c.verification_status as company_verification,
      count(*) over () as total_count
    from public.internships i
    join public.companies c on c.id = i.company_id
    where i.status = 'published'
      and i.application_deadline > now()
      and (
        v_q is null
        or i.search_vector @@ websearch_to_tsquery('english', v_q)
        or i.title ilike v_q_like
        or c.name ilike v_q_like
      )
      and (v_city is null or i.location_city ilike v_city_like)
      and (p_work_mode is null or i.work_mode = p_work_mode)
      and (p_commitment is null or i.commitment = p_commitment)
      and (p_min_stipend_paise is null or (i.stipend_period <> 'unpaid' and i.stipend_amount_paise >= p_min_stipend_paise))
      and (
        v_skill is null
        or exists (
          select 1 from public.internship_skills isk
          join public.skills s on s.id = isk.skill_id
          where isk.internship_id = i.id and s.slug = v_skill
        )
      )
      and (
        not coalesce(p_saved_only, false)
        or exists (
          select 1 from public.saved_internships sv
          where sv.internship_id = i.id and sv.student_id = v_uid
        )
      )
    order by i.published_at desc nulls last, i.id desc
    limit v_limit offset v_offset
  )
  select
    coalesce(jsonb_agg(
      jsonb_build_object(
        'id', f.id,
        'title', f.title,
        'description', f.description,
        'work_mode', f.work_mode,
        'commitment', f.commitment,
        'location_city', f.location_city,
        'duration_weeks', f.duration_weeks,
        'stipend_amount_paise', f.stipend_amount_paise,
        'stipend_period', f.stipend_period,
        'openings', f.openings,
        'application_deadline', f.application_deadline,
        'start_date', f.start_date,
        'published_at', f.published_at,
        'company', jsonb_build_object(
          'id', f.company_id, 'name', f.company_name, 'verification_status', f.company_verification
        ),
        'skills', coalesce((
          select jsonb_agg(s.slug order by s.slug)
          from public.internship_skills isk
          join public.skills s on s.id = isk.skill_id
          where isk.internship_id = f.id
        ), '[]'::jsonb)
      ) order by f.published_at desc nulls last, f.id desc
    ), '[]'::jsonb),
    coalesce(max(f.total_count), 0)::int
  into v_items, v_total
  from filtered f;

  return jsonb_build_object('items', coalesce(v_items, '[]'::jsonb), 'total', v_total, 'limit', v_limit, 'offset', v_offset);
end;
$$;

create or replace function public.apply_to_internship(
  p_internship_id uuid,
  p_idempotency_key uuid,
  p_note text default null,
  p_resume_path text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.internships%rowtype;
  v_existing public.applications%rowtype;
  v_app public.applications%rowtype;
  v_now timestamptz;
  v_resume_current text;
  v_resume text;
  v_rules jsonb;
  v_evaluation jsonb;
begin
  if p_idempotency_key is null then
    raise exception 'invalid_input' using detail = 'An idempotency key is required.';
  end if;
  if v_note is not null and char_length(v_note) > 1000 then
    raise exception 'invalid_input' using detail = 'Note must be 1000 characters or fewer.';
  end if;

  select * into v_row from public.internships where id = p_internship_id for update;
  if not found then
    raise exception 'internship_not_found' using detail = 'This internship does not exist.';
  end if;

  select * into v_existing from public.applications
  where student_id = v_uid and idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('application', private.application_json(v_existing), 'idempotent', true);
  end if;

  v_now := clock_timestamp();

  if v_row.status <> 'published' then
    raise exception 'internship_not_open' using detail = 'This internship is not accepting applications.';
  end if;
  if v_now > v_row.application_deadline then
    raise exception 'deadline_passed' using detail = 'The application deadline has passed.';
  end if;

  select * into v_existing from public.applications
  where internship_id = p_internship_id and student_id = v_uid and status <> 'withdrawn';
  if found then
    raise exception 'already_applied' using detail = jsonb_build_object(
      'application_id', v_existing.id, 'status', v_existing.status
    )::text;
  end if;

  select sp.resume_path into v_resume_current from public.student_profiles sp where sp.user_id = v_uid;
  if p_resume_path is not null and p_resume_path is distinct from v_resume_current then
    raise exception 'invalid_resume' using detail = 'Use the resume saved in your profile.';
  end if;
  v_resume := v_resume_current;

  if v_row.active_rule_version is not null then
    select r.rules into v_rules from public.eligibility_rules r
    where r.internship_id = p_internship_id and r.version = v_row.active_rule_version;
  end if;
  v_evaluation := private.evaluate_rules(v_rules, private.student_facts(v_uid));
  if not coalesce((v_evaluation ->> 'eligible')::boolean, false) then
    raise exception 'eligibility_failed' using detail = jsonb_build_object(
      'rule_version', v_row.active_rule_version,
      'mode', v_evaluation -> 'mode',
      'criteria', v_evaluation -> 'criteria',
      'checked_at', to_jsonb(v_now)
    )::text;
  end if;

  begin
    insert into public.applications (
      internship_id, student_id, rule_version, eligibility_result, resume_path, note,
      idempotency_key, submitted_at, updated_at
    ) values (
      p_internship_id, v_uid, v_row.active_rule_version,
      jsonb_build_object(
        'eligible', true, 'mode', v_evaluation -> 'mode',
        'criteria', v_evaluation -> 'criteria', 'checked_at', to_jsonb(v_now)
      ),
      v_resume, v_note, p_idempotency_key, v_now, v_now
    )
    returning * into v_app;
  exception when unique_violation then
    select * into v_existing from public.applications
    where student_id = v_uid and idempotency_key = p_idempotency_key;
    if found then
      return jsonb_build_object('application', private.application_json(v_existing), 'idempotent', true);
    end if;
    raise exception 'already_applied' using detail = 'An active application already exists for this internship.';
  end;

  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note, created_at)
  values (v_app.id, null, 'submitted', v_uid, null, v_now);

  return jsonb_build_object('application', private.application_json(v_app), 'idempotent', false);
end;
$$;

create or replace function public.withdraw_application(
  p_application_id uuid,
  p_expected_version integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_app public.applications%rowtype;
  v_old public.application_status;
begin
  select * into v_app from public.applications where id = p_application_id for update;
  if not found or v_app.student_id <> v_uid then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  if p_expected_version is not null and v_app.version <> p_expected_version then
    raise exception 'stale_version' using detail = jsonb_build_object(
      'current_version', v_app.version, 'current_status', v_app.status
    )::text;
  end if;
  if not private.can_transition(v_app.status, 'withdrawn', 'student') then
    raise exception 'application_state_conflict' using detail = jsonb_build_object(
      'current_status', v_app.status, 'requested_status', 'withdrawn'
    )::text;
  end if;

  v_old := v_app.status;
  update public.applications
     set status = 'withdrawn', version = version + 1, withdrawn_at = clock_timestamp()
   where id = v_app.id
  returning * into v_app;

  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old, 'withdrawn', v_uid, null);

  return private.application_json(v_app);
end;
$$;

create or replace function public.list_my_applications()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', a.id,
      'internship_id', a.internship_id,
      'status', a.status,
      'version', a.version,
      'rule_version', a.rule_version,
      'eligibility_result', a.eligibility_result,
      'resume_path', a.resume_path,
      'note', a.note,
      'submitted_at', a.submitted_at,
      'updated_at', a.updated_at,
      'withdrawn_at', a.withdrawn_at,
      'internship', jsonb_build_object(
        'id', i.id, 'title', i.title, 'status', i.status, 'work_mode', i.work_mode,
        'location_city', i.location_city, 'application_deadline', i.application_deadline,
        'company', jsonb_build_object('id', c.id, 'name', c.name)
      ),
      'history', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', h.id, 'from_status', h.from_status, 'to_status', h.to_status,
          'note', h.note, 'created_at', h.created_at
        ) order by h.created_at, h.id)
        from public.application_status_history h
        where h.application_id = a.id
      ), '[]'::jsonb)
    ) order by a.submitted_at desc, a.id desc
  ), '[]'::jsonb) into v_result
  from public.applications a
  join public.internships i on i.id = a.internship_id
  join public.companies c on c.id = i.company_id
  where a.student_id = v_uid;

  return coalesce(v_result, '[]'::jsonb);
end;
$$;

create or replace function public.get_admin_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if not private.is_admin() then
    raise exception 'forbidden' using detail = 'This dashboard is only available to administrators.';
  end if;

  select jsonb_build_object(
    'counts', jsonb_build_object(
      'students', (select count(*)::int from public.profiles where role = 'student'),
      'recruiters', (select count(*)::int from public.profiles where role = 'recruiter'),
      'admins', (select count(*)::int from public.profiles where role = 'admin'),
      'companies', (select count(*)::int from public.companies),
      'published_internships', (select count(*)::int from public.internships where status = 'published'),
      'draft_internships', (select count(*)::int from public.internships where status = 'draft'),
      'applications', (select count(*)::int from public.applications),
      'applications_by_status', coalesce((
        select jsonb_object_agg(q.status, q.cnt)
        from (
          select a.status::text as status, count(*)::int as cnt
          from public.applications a group by a.status
        ) q
      ), '{}'::jsonb)
    ),
    'recent_companies', coalesce((
      select jsonb_agg(q.row_json order by q.created_at desc)
      from (
        select c.created_at, jsonb_build_object(
          'id', c.id, 'name', c.name, 'sector', c.sector, 'location', c.location,
          'verification_status', c.verification_status, 'created_at', c.created_at
        ) as row_json
        from public.companies c order by c.created_at desc limit 5
      ) q
    ), '[]'::jsonb),
    'recent_internships', coalesce((
      select jsonb_agg(q.row_json order by q.created_at desc)
      from (
        select i.created_at, jsonb_build_object(
          'id', i.id, 'title', i.title, 'status', i.status, 'company_name', c.name,
          'application_deadline', i.application_deadline, 'created_at', i.created_at
        ) as row_json
        from public.internships i join public.companies c on c.id = i.company_id
        order by i.created_at desc limit 5
      ) q
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.search_internships(text, text, public.work_mode, public.commitment_type, bigint, text, boolean, integer, integer) from public, anon;
revoke all on function public.apply_to_internship(uuid, uuid, text, text) from public, anon;
revoke all on function public.withdraw_application(uuid, integer) from public, anon;
revoke all on function public.list_my_applications() from public, anon;
revoke all on function public.get_admin_dashboard() from public, anon;

grant execute on function public.search_internships(text, text, public.work_mode, public.commitment_type, bigint, text, boolean, integer, integer) to authenticated, service_role;
grant execute on function public.apply_to_internship(uuid, uuid, text, text) to authenticated, service_role;
grant execute on function public.withdraw_application(uuid, integer) to authenticated, service_role;
grant execute on function public.list_my_applications() to authenticated, service_role;
grant execute on function public.get_admin_dashboard() to authenticated, service_role;
