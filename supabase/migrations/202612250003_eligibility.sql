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
    'education.cgpa_max', 'skills', 'profile.has_resume'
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
  elsif v_fact = 'profile.has_resume' then
    if v_op not in ('eq', 'neq', 'exists') then
      raise exception 'invalid_rules' using detail = format('Operator %s is not allowed for profile.has_resume.', v_op);
    end if;
    if v_op = 'exists' then
      if v_value is not null and jsonb_typeof(v_value) <> 'null' and jsonb_typeof(v_value) <> 'boolean' then
        raise exception 'invalid_rules' using detail = 'The exists operator takes true or false.';
      end if;
    elsif v_value is null or jsonb_typeof(v_value) <> 'boolean' then
      raise exception 'invalid_rules' using detail = format('Operator %s for profile.has_resume takes true or false.', v_op);
    end if;
  end if;
end;
$$;

create or replace function private.validate_rules(p_rules jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_keys text[];
  v_key text;
  v_element jsonb;
begin
  if p_rules is null or jsonb_typeof(p_rules) = 'null' then
    return;
  end if;
  if jsonb_typeof(p_rules) <> 'object' then
    raise exception 'invalid_rules' using detail = 'Eligibility rules must be a JSON object.';
  end if;

  select array_agg(k) into v_keys from jsonb_object_keys(p_rules) as k;
  if v_keys is null or cardinality(v_keys) = 0 then
    raise exception 'invalid_rules' using detail = 'Eligibility rules must not be an empty object.';
  end if;
  if cardinality(v_keys) > 1 then
    raise exception 'invalid_rules' using detail = 'A rule group has exactly one key: all, any, not, or a single criterion.';
  end if;

  v_key := v_keys[1];
  if v_key in ('all', 'any') then
    if jsonb_typeof(p_rules -> v_key) <> 'array' then
      raise exception 'invalid_rules' using detail = format('The %s rule group must be a list.', v_key);
    end if;
    if v_key = 'all' and jsonb_array_length(p_rules -> v_key) = 0 then
      return;
    end if;
    if jsonb_array_length(p_rules -> v_key) = 0 then
      raise exception 'invalid_rules' using detail = 'An any group needs at least one criterion.';
    end if;
    for v_element in select value from jsonb_array_elements(p_rules -> v_key) loop
      perform private.validate_rule_leaf(v_element);
    end loop;
  elsif v_key = 'not' then
    perform private.validate_rule_leaf(p_rules -> 'not');
  else
    perform private.validate_rule_leaf(p_rules);
  end if;
end;
$$;

create or replace function private.normalize_rules(p_rules jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
begin
  if p_rules is null or jsonb_typeof(p_rules) = 'null' then
    return jsonb_build_object('all', '[]'::jsonb);
  end if;
  perform private.validate_rules(p_rules);
  return p_rules;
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
  elsif v_fact = 'profile.has_resume' then
    v_bool := (v_actual #>> '{}')::boolean;
    if v_op = 'eq' then
      v_passed := v_bool = (v_target #>> '{}')::boolean;
      if not v_passed then
        v_reason := case when (v_target #>> '{}')::boolean then 'Upload your resume in Profile.' else 'A resume is already on file.' end;
      end if;
    elsif v_op = 'neq' then
      v_passed := v_bool <> (v_target #>> '{}')::boolean;
      if not v_passed then
        v_reason := case when (v_target #>> '{}')::boolean then 'A resume is already on file.' else 'Upload your resume in Profile.' end;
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

create or replace function private.evaluate_rules(p_rules jsonb, p_facts jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_rules jsonb := coalesce(p_rules, jsonb_build_object('all', '[]'::jsonb));
  v_keys text[];
  v_mode text;
  v_criteria jsonb := '[]'::jsonb;
  v_element jsonb;
  v_result jsonb;
  v_results boolean[] := '{}';
  v_overall boolean;
  v_index integer := 0;
begin
  select array_agg(k) into v_keys from jsonb_object_keys(v_rules) as k;
  if v_keys is null or cardinality(v_keys) = 0 then
    return jsonb_build_object('eligible', true, 'mode', 'none', 'criteria', v_criteria);
  end if;

  v_mode := v_keys[1];
  if v_mode in ('all', 'any') then
    for v_element in select value from jsonb_array_elements(v_rules -> v_mode) loop
      v_index := v_index + 1;
      v_result := private.evaluate_rule_leaf(v_element, p_facts, v_index);
      v_criteria := v_criteria || jsonb_build_array(v_result);
      v_results := array_append(v_results, (v_result ->> 'passed')::boolean);
    end loop;
    if v_mode = 'all' then
      select coalesce(bool_and(x), true) into v_overall from unnest(v_results) as x;
    else
      select coalesce(bool_or(x), false) into v_overall from unnest(v_results) as x;
    end if;
  elsif v_mode = 'not' then
    v_result := private.evaluate_rule_leaf(v_rules -> 'not', p_facts, 1);
    v_criteria := jsonb_build_array(v_result);
    v_overall := not (v_result ->> 'passed')::boolean;
  else
    v_result := private.evaluate_rule_leaf(v_rules, p_facts, 1);
    v_criteria := jsonb_build_array(v_result);
    v_overall := (v_result ->> 'passed')::boolean;
  end if;

  return jsonb_build_object('eligible', v_overall, 'mode', v_mode, 'criteria', v_criteria);
end;
$$;

create or replace function public.check_eligibility(p_internship_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_internship public.internships%rowtype;
  v_rules jsonb;
  v_evaluation jsonb;
begin
  if v_uid is null then
    raise exception 'unauthenticated';
  end if;

  select * into v_internship from public.internships where id = p_internship_id;
  if not found or (
    v_internship.status <> 'published'
    and not private.owns_internship(p_internship_id)
    and not private.is_admin()
  ) then
    raise exception 'internship_not_found' using detail = 'This internship does not exist or is not available.';
  end if;

  if v_internship.active_rule_version is not null then
    select r.rules into v_rules
    from public.eligibility_rules r
    where r.internship_id = p_internship_id
      and r.version = v_internship.active_rule_version;
  end if;

  v_evaluation := private.evaluate_rules(v_rules, private.student_facts(v_uid));
  return jsonb_build_object(
    'eligible', v_evaluation -> 'eligible',
    'mode', v_evaluation -> 'mode',
    'rule_version', v_internship.active_rule_version,
    'checked_at', to_jsonb(now()),
    'criteria', v_evaluation -> 'criteria'
  );
end;
$$;

revoke all on function private.validate_rule_leaf(jsonb) from public;
revoke all on function private.validate_rules(jsonb) from public;
revoke all on function private.normalize_rules(jsonb) from public;
revoke all on function private.student_facts(uuid) from public;
revoke all on function private.evaluate_rule_leaf(jsonb, jsonb, integer) from public;
revoke all on function private.evaluate_rules(jsonb, jsonb) from public;
revoke all on function public.check_eligibility(uuid) from public, anon;
grant execute on function public.check_eligibility(uuid) to authenticated, service_role;
