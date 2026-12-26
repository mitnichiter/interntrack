begin;

create temp table test_results (suite text, passed int) on commit drop;

do $test$
declare
  v_facts jsonb := $j${
    "education.degrees": ["b.tech", "mba"],
    "education.fields": ["computer science"],
    "education.graduation_year": 2027,
    "education.cgpa_max": 8.4,
    "skills": ["dart", "flutter", "sql"],
    "profile.has_resume": true
  }$j$::jsonb;
  v_cases jsonb := $j$[
    {"name":"degrees contains_any hit","rules":{"fact":"education.degrees","op":"contains_any","value":["b.tech"],"label":"Degree","requirement":"BTech"},"expected":true,"flags":[true]},
    {"name":"degrees contains_any miss","rules":{"fact":"education.degrees","op":"contains_any","value":["b.sc"],"label":"Degree","requirement":"BSc"},"expected":false,"flags":[false]},
    {"name":"degrees contains_all hit","rules":{"fact":"education.degrees","op":"contains_all","value":["b.tech","mba"],"label":"Degrees","requirement":"BTech and MBA"},"expected":true,"flags":[true]},
    {"name":"degrees contains_all miss","rules":{"fact":"education.degrees","op":"contains_all","value":["b.tech","m.sc"],"label":"Degrees","requirement":"BTech and MSc"},"expected":false,"flags":[false]},
    {"name":"degrees not_in pass","rules":{"fact":"education.degrees","op":"not_in","value":["b.sc"],"label":"Degree exclusion","requirement":"No BSc"},"expected":true,"flags":[true]},
    {"name":"degrees not_in fail","rules":{"fact":"education.degrees","op":"not_in","value":["mba"],"label":"Degree exclusion","requirement":"No MBA"},"expected":false,"flags":[false]},
    {"name":"fields contains_any hit","rules":{"fact":"education.fields","op":"contains_any","value":["computer science"],"label":"Field","requirement":"CS"},"expected":true,"flags":[true]},
    {"name":"fields contains_all miss","rules":{"fact":"education.fields","op":"contains_all","value":["computer science","mathematics"],"label":"Fields","requirement":"CS and Maths"},"expected":false,"flags":[false]},
    {"name":"skills contains_all hit","rules":{"fact":"skills","op":"contains_all","value":["dart","flutter"],"label":"Core skills","requirement":"Dart and Flutter"},"expected":true,"flags":[true]},
    {"name":"skills contains_any hit","rules":{"fact":"skills","op":"contains_any","value":["python","sql"],"label":"One backend skill","requirement":"Python or SQL"},"expected":true,"flags":[true]},
    {"name":"skills contains_any miss","rules":{"fact":"skills","op":"contains_any","value":["python","go"],"label":"One backend skill","requirement":"Python or Go"},"expected":false,"flags":[false]},
    {"name":"skills not_in pass","rules":{"fact":"skills","op":"not_in","value":["python"],"label":"Skill exclusion","requirement":"No Python"},"expected":true,"flags":[true]},
    {"name":"skills not_in fail","rules":{"fact":"skills","op":"not_in","value":["flutter"],"label":"Skill exclusion","requirement":"No Flutter"},"expected":false,"flags":[false]},
    {"name":"year gte pass","rules":{"fact":"education.graduation_year","op":"gte","value":2026,"label":"Batch","requirement":"2026 or later"},"expected":true,"flags":[true]},
    {"name":"year gte fail","rules":{"fact":"education.graduation_year","op":"gte","value":2028,"label":"Batch","requirement":"2028 or later"},"expected":false,"flags":[false]},
    {"name":"year lte pass","rules":{"fact":"education.graduation_year","op":"lte","value":2027,"label":"Batch","requirement":"2027 or earlier"},"expected":true,"flags":[true]},
    {"name":"year lte fail","rules":{"fact":"education.graduation_year","op":"lte","value":2026,"label":"Batch","requirement":"2026 or earlier"},"expected":false,"flags":[false]},
    {"name":"year eq pass","rules":{"fact":"education.graduation_year","op":"eq","value":2027,"label":"Batch","requirement":"2027"},"expected":true,"flags":[true]},
    {"name":"year eq fail","rules":{"fact":"education.graduation_year","op":"eq","value":2026,"label":"Batch","requirement":"2026"},"expected":false,"flags":[false]},
    {"name":"year neq pass","rules":{"fact":"education.graduation_year","op":"neq","value":2026,"label":"Batch","requirement":"Not 2026"},"expected":true,"flags":[true]},
    {"name":"year neq fail","rules":{"fact":"education.graduation_year","op":"neq","value":2027,"label":"Batch","requirement":"Not 2027"},"expected":false,"flags":[false]},
    {"name":"year in pass","rules":{"fact":"education.graduation_year","op":"in","value":[2026,2027],"label":"Batch","requirement":"2026 or 2027"},"expected":true,"flags":[true]},
    {"name":"year in fail","rules":{"fact":"education.graduation_year","op":"in","value":[2025,2026],"label":"Batch","requirement":"2025 or 2026"},"expected":false,"flags":[false]},
    {"name":"year not_in fail","rules":{"fact":"education.graduation_year","op":"not_in","value":[2026,2027],"label":"Batch","requirement":"Not 2026 or 2027"},"expected":false,"flags":[false]},
    {"name":"year not_in pass","rules":{"fact":"education.graduation_year","op":"not_in","value":[2025,2026],"label":"Batch","requirement":"Not 2025 or 2026"},"expected":true,"flags":[true]},
    {"name":"cgpa gte pass","rules":{"fact":"education.cgpa_max","op":"gte","value":8,"label":"CGPA","requirement":"8.0 or higher"},"expected":true,"flags":[true]},
    {"name":"cgpa gte fail","rules":{"fact":"education.cgpa_max","op":"gte","value":8.5,"label":"CGPA","requirement":"8.5 or higher"},"expected":false,"flags":[false]},
    {"name":"cgpa lte pass","rules":{"fact":"education.cgpa_max","op":"lte","value":8.4,"label":"CGPA","requirement":"8.4 or lower"},"expected":true,"flags":[true]},
    {"name":"cgpa lte fail","rules":{"fact":"education.cgpa_max","op":"lte","value":8.39,"label":"CGPA","requirement":"8.39 or lower"},"expected":false,"flags":[false]},
    {"name":"cgpa eq pass","rules":{"fact":"education.cgpa_max","op":"eq","value":8.40,"label":"CGPA","requirement":"Exactly 8.4"},"expected":true,"flags":[true]},
    {"name":"cgpa neq fail","rules":{"fact":"education.cgpa_max","op":"neq","value":8.4,"label":"CGPA","requirement":"Not 8.4"},"expected":false,"flags":[false]},
    {"name":"resume eq true pass","rules":{"fact":"profile.has_resume","op":"eq","value":true,"label":"Resume","requirement":"Resume attached"},"expected":true,"flags":[true]},
    {"name":"resume eq false fail","rules":{"fact":"profile.has_resume","op":"eq","value":false,"label":"Resume","requirement":"No resume"},"expected":false,"flags":[false]},
    {"name":"resume neq true fail","rules":{"fact":"profile.has_resume","op":"neq","value":true,"label":"Resume","requirement":"No resume"},"expected":false,"flags":[false]},
    {"name":"resume false fact passes eq false","rules":{"fact":"profile.has_resume","op":"eq","value":false,"label":"Resume","requirement":"No resume"},"facts":{"profile.has_resume":false},"expected":true,"flags":[true]},
    {"name":"exists true on present","rules":{"fact":"education.degrees","op":"exists","value":true,"label":"Degree present","requirement":"Add a degree"},"expected":true,"flags":[true]},
    {"name":"exists false on present","rules":{"fact":"education.degrees","op":"exists","value":false,"label":"Degree absent","requirement":"No degree on file"},"expected":false,"flags":[false]},
    {"name":"exists false on missing","rules":{"fact":"education.degrees","op":"exists","value":false,"label":"Degree absent","requirement":"No degree on file"},"facts":{},"expected":true,"flags":[true]},
    {"name":"missing cgpa fails gte","rules":{"fact":"education.cgpa_max","op":"gte","value":6,"label":"CGPA","requirement":"6.0 or higher"},"facts":{},"expected":false,"flags":[false]},
    {"name":"missing cgpa fails lte","rules":{"fact":"education.cgpa_max","op":"lte","value":9,"label":"CGPA","requirement":"9.0 or lower"},"facts":{},"expected":false,"flags":[false]},
    {"name":"missing skills fails not_in","rules":{"fact":"skills","op":"not_in","value":["python"],"label":"Skills","requirement":"No Python"},"facts":{"skills":[]},"expected":false,"flags":[false]},
    {"name":"null resume fact fails eq false","rules":{"fact":"profile.has_resume","op":"eq","value":false,"label":"Resume","requirement":"No resume"},"facts":{"profile.has_resume":null},"expected":false,"flags":[false]},
    {"name":"all with two passing leaves","rules":{"all":[
      {"fact":"education.cgpa_max","op":"gte","value":8,"label":"CGPA","requirement":"8.0 or higher"},
      {"fact":"skills","op":"contains_all","value":["dart","flutter"],"label":"Core skills","requirement":"Dart and Flutter"}
    ]},"expected":true,"flags":[true,true]},
    {"name":"all with one failing leaf","rules":{"all":[
      {"fact":"education.cgpa_max","op":"gte","value":8,"label":"CGPA","requirement":"8.0 or higher"},
      {"fact":"skills","op":"contains_all","value":["dart","rust"],"label":"Core skills","requirement":"Dart and Rust"}
    ]},"expected":false,"flags":[true,false]},
    {"name":"all with empty list is open","rules":{"all":[]},"expected":true,"flags":[]},
    {"name":"any with one passing leaf","rules":{"any":[
      {"fact":"education.cgpa_max","op":"gte","value":9.5,"label":"High CGPA","requirement":"9.5 or higher"},
      {"fact":"skills","op":"contains_any","value":["sql"],"label":"SQL","requirement":"SQL skill"}
    ]},"expected":true,"flags":[false,true]},
    {"name":"any with all failing leaves","rules":{"any":[
      {"fact":"education.cgpa_max","op":"gte","value":9.5,"label":"High CGPA","requirement":"9.5 or higher"},
      {"fact":"skills","op":"contains_any","value":["rust"],"label":"Rust","requirement":"Rust skill"}
    ]},"expected":false,"flags":[false,false]},
    {"name":"not inverts a passing leaf","rules":{"not":{"fact":"education.cgpa_max","op":"gte","value":8,"label":"CGPA","requirement":"8.0 or higher"}},"expected":false,"flags":[true]},
    {"name":"not inverts a failing leaf","rules":{"not":{"fact":"education.cgpa_max","op":"gte","value":9,"label":"CGPA","requirement":"9.0 or higher"}},"expected":true,"flags":[false]},
    {"name":"single leaf passes","rules":{"fact":"education.cgpa_max","op":"gte","value":8,"label":"CGPA","requirement":"8.0 or higher"},"expected":true,"flags":[true]}
  ]$j$::jsonb;
  v_invalid jsonb := $j$[
    {"name":"empty object","rules":{}},
    {"name":"two group keys","rules":{"all":[],"any":[]}},
    {"name":"unknown fact","rules":{"fact":"profile.age","op":"gte","value":18,"label":"Age","requirement":"18+"}},
    {"name":"operator not allowed for fact","rules":{"fact":"education.degrees","op":"gte","value":5,"label":"Degree","requirement":"Score"}},
    {"name":"empty any group","rules":{"any":[]}},
    {"name":"empty contains_any list","rules":{"fact":"skills","op":"contains_any","value":[],"label":"Skills","requirement":"Any skill"}},
    {"name":"numeric operator with text value","rules":{"fact":"education.cgpa_max","op":"gte","value":"8","label":"CGPA","requirement":"8.0 or higher"}},
    {"name":"cgpa above ten","rules":{"fact":"education.cgpa_max","op":"gte","value":11,"label":"CGPA","requirement":"11 or higher"}},
    {"name":"year out of range","rules":{"fact":"education.graduation_year","op":"eq","value":1970,"label":"Batch","requirement":"1970"}},
    {"name":"year list with decimal","rules":{"fact":"education.graduation_year","op":"in","value":[2026.5],"label":"Batch","requirement":"2026.5"}},
    {"name":"blank label","rules":{"fact":"profile.has_resume","op":"eq","value":true,"label":"   ","requirement":"Resume attached"}},
    {"name":"long requirement","rules":{"fact":"profile.has_resume","op":"eq","value":true,"label":"Resume","requirement":"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"}},
    {"name":"unknown leaf field","rules":{"fact":"profile.has_resume","op":"eq","value":true,"label":"Resume","requirement":"Resume attached","weight":2}},
    {"name":"top level array","rules":[]},
    {"name":"nested group inside all","rules":{"all":[{"any":[]}]}},
    {"name":"has_resume eq with text","rules":{"fact":"profile.has_resume","op":"eq","value":"yes","label":"Resume","requirement":"Resume attached"}},
    {"name":"empty string in skill list","rules":{"fact":"skills","op":"contains_any","value":["  "],"label":"Skills","requirement":"Any skill"}}
  ]$j$::jsonb;
  v_case jsonb;
  v_result jsonb;
  v_rules jsonb;
  v_expected boolean;
  v_flags boolean[];
  v_actual_flags boolean[];
  v_rejected boolean;
  v_passed int := 0;
  v_first_reason text;
begin
  if private.normalize_rules(null) is distinct from '{"all":[]}'::jsonb then
    raise exception 'ASSERT normalize_rules(null) should produce an open all-group';
  end if;
  v_passed := v_passed + 1;

  for v_case in select value from jsonb_array_elements(v_cases) loop
    v_rules := v_case -> 'rules';
    v_result := private.evaluate_rules(v_rules, coalesce(v_case -> 'facts', v_facts));
    v_expected := (v_case ->> 'expected')::boolean;
    if (v_result ->> 'eligible')::boolean is distinct from v_expected then
      raise exception 'ASSERT eligibility case "%" returned %, expected % (result %)', v_case ->> 'name', v_result ->> 'eligible', v_expected, v_result;
    end if;
    select coalesce(array_agg((elem ->> 'passed')::boolean order by ord), '{}'::boolean[])
    into v_actual_flags
    from jsonb_array_elements(v_result -> 'criteria') with ordinality as t(elem, ord);
    select coalesce(array_agg((elem)::boolean order by ord), '{}'::boolean[])
    into v_flags
    from jsonb_array_elements_text(v_case -> 'flags') with ordinality as t(elem, ord);
    if v_actual_flags is distinct from v_flags then
      raise exception 'ASSERT eligibility case "%" flags %, expected %', v_case ->> 'name', v_actual_flags, v_flags;
    end if;
    v_passed := v_passed + 1;
  end loop;

  v_result := private.evaluate_rules(
    '{"all":[{"fact":"education.cgpa_max","op":"gte","value":9,"label":"CGPA","requirement":"9.0 or higher"}]}'::jsonb,
    v_facts
  );
  v_first_reason := v_result -> 'criteria' -> 0 ->> 'reason';
  if v_first_reason is distinct from 'Needs at least 9.' then
    raise exception 'ASSERT failing reason should explain the threshold, got "%"', v_first_reason;
  end if;
  v_passed := v_passed + 1;

  v_result := private.evaluate_rules(
    '{"all":[{"fact":"education.cgpa_max","op":"gte","value":7,"label":"CGPA","requirement":"7.0 or higher"}]}'::jsonb,
    '{}'::jsonb
  );
  if v_result -> 'criteria' -> 0 ->> 'reason' is distinct from 'Add your CGPA in Profile.' then
    raise exception 'ASSERT missing fact should point the student to Profile, got "%"', v_result -> 'criteria' -> 0 ->> 'reason';
  end if;
  if (v_result -> 'criteria' -> 0 ->> 'key') is distinct from 'criterion_1' then
    raise exception 'ASSERT criteria keys should be stable and numbered';
  end if;
  if (v_result -> 'criteria' -> 0 ->> 'label') is distinct from 'CGPA' then
    raise exception 'ASSERT author label must be preserved in the receipt';
  end if;
  v_passed := v_passed + 3;

  for v_case in select value from jsonb_array_elements(v_invalid) loop
    v_rejected := false;
    begin
      perform private.validate_rules(v_case -> 'rules');
    exception when others then
      if sqlerrm = 'invalid_rules' then
        v_rejected := true;
      else
        raise;
      end if;
    end;
    if not v_rejected then
      raise exception 'ASSERT validator accepted invalid rules "%"', v_case ->> 'name';
    end if;
    v_passed := v_passed + 1;
  end loop;

  insert into test_results (suite, passed) values ('eligibility', v_passed);
end;
$test$;

select suite, passed from test_results;
rollback;
