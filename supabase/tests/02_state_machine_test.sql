begin;

create temp table test_results (suite text, passed int) on commit drop;

do $test$
declare
  v_from public.application_status;
  v_to public.application_status;
  v_actor text;
  v_expected boolean;
  v_actual boolean;
  v_passed int := 0;
  v_statuses int;
begin
  select count(*) into v_statuses from pg_enum e join pg_type t on t.oid = e.enumtypid where t.typname = 'application_status';
  if v_statuses <> 13 then
    raise exception 'ASSERT application_status should define 13 states, found %', v_statuses;
  end if;
  v_passed := v_passed + 1;

  for v_from in select unnest(enum_range(null::public.application_status)) loop
    for v_to in select unnest(enum_range(null::public.application_status)) loop
      foreach v_actor in array array['student', 'recruiter', 'admin', ''] loop
        v_expected := case v_actor
          when 'student' then
            v_from in ('submitted', 'under_review', 'shortlisted', 'interview_scheduled') and v_to = 'withdrawn'
          when 'recruiter' then
            (v_from = 'submitted' and v_to in ('under_review', 'shortlisted', 'rejected'))
            or (v_from = 'under_review' and v_to in ('shortlisted', 'rejected'))
            or (v_from = 'shortlisted' and v_to = 'rejected')
          else false
        end;
        v_actual := private.can_transition(v_from, v_to, v_actor);
        if v_actual is distinct from v_expected then
          raise exception 'ASSERT can_transition(%, %, %) = %, expected %', v_from, v_to, v_actor, v_actual, v_expected;
        end if;
        v_passed := v_passed + 1;
      end loop;
    end loop;
  end loop;

  if not private.can_transition('submitted', 'shortlisted', 'recruiter') then
    raise exception 'ASSERT recruiters can shortlist directly from submitted';
  end if;
  if private.can_transition('rejected', 'shortlisted', 'recruiter') then
    raise exception 'ASSERT a rejected application cannot be revived';
  end if;
  if private.can_transition('withdrawn', 'under_review', 'recruiter') then
    raise exception 'ASSERT a withdrawn application cannot be moved by a recruiter';
  end if;
  if private.can_transition('submitted', 'submitted', 'recruiter') then
    raise exception 'ASSERT self transitions are not allowed';
  end if;
  if not private.can_transition('shortlisted', 'withdrawn', 'student') then
    raise exception 'ASSERT students can withdraw while shortlisted';
  end if;
  v_passed := v_passed + 4;
  insert into test_results (suite, passed) values ('application_state_machine', v_passed);
end;
$test$;

select suite, passed from test_results;
rollback;
