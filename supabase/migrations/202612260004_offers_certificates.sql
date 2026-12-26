-- Phase 5: offers, internship completion, certificates with public verification,
-- certificate revocation and product analytics.

create table if not exists public.offers (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null unique references public.applications (id) on delete cascade,
  internship_id uuid not null references public.internships (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  sent_by uuid references public.profiles (id) on delete set null,
  details text not null check (char_length(btrim(details)) between 10 and 3000),
  start_date date not null,
  end_date date,
  response_deadline timestamptz not null,
  status text not null default 'sent' check (status in ('sent', 'accepted', 'declined', 'expired', 'revoked')),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint offers_dates check (end_date is null or end_date >= start_date)
);

create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null unique references public.applications (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  internship_id uuid references public.internships (id) on delete set null,
  company_id uuid references public.companies (id) on delete set null,
  student_name text not null,
  internship_title text not null,
  company_name text not null,
  start_date date not null,
  end_date date not null,
  issued_by uuid references public.profiles (id) on delete set null,
  issued_at timestamptz not null default now(),
  valid_until date not null,
  verification_token text not null unique default encode(gen_random_bytes(16), 'hex'),
  revoked_at timestamptz,
  revoked_by uuid references public.profiles (id) on delete set null,
  revocation_reason text check (revocation_reason is null or char_length(revocation_reason) <= 300),
  created_at timestamptz not null default now(),
  constraint certificates_dates check (end_date >= start_date)
);
create index if not exists certificates_student_idx on public.certificates (student_id, issued_at desc);

create table if not exists public.analytics_events (
  id bigserial primary key,
  user_id uuid references public.profiles (id) on delete set null,
  name text not null check (name ~ '^[a-z0-9_.-]{2,60}$'),
  props jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists analytics_events_name_idx on public.analytics_events (name, created_at desc);

create trigger offers_updated_at before update on public.offers
  for each row execute function private.set_updated_at();

alter table public.offers enable row level security;
alter table public.certificates enable row level security;
alter table public.analytics_events enable row level security;

revoke all on public.offers, public.certificates, public.analytics_events from anon, authenticated;
revoke all on sequence public.analytics_events_id_seq from anon, authenticated;
grant all on public.offers, public.certificates, public.analytics_events to service_role;
grant all on sequence public.analytics_events_id_seq to service_role;

-- Internal helpers

create or replace function private.offer_json(p_offer public.offers)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select to_jsonb(p_offer) || jsonb_build_object(
    'internship_title', (select i.title from public.internships i where i.id = p_offer.internship_id),
    'company_name', (
      select c.name from public.internships i join public.companies c on c.id = i.company_id
      where i.id = p_offer.internship_id
    ),
    'company_location', (
      select c.location from public.internships i join public.companies c on c.id = i.company_id
      where i.id = p_offer.internship_id
    ),
    'application_status', (select a.status::text from public.applications a where a.id = p_offer.application_id)
  );
$$;

create or replace function private.expire_offers()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rec record;
  v_app public.applications%rowtype;
begin
  for v_rec in
    select o.id, o.application_id
    from public.offers o
    where o.status = 'sent' and o.response_deadline <= now()
  loop
    update public.offers set status = 'expired' where id = v_rec.id and status = 'sent';
    select * into v_app from public.applications where id = v_rec.application_id for update;
    if found and v_app.status = 'offer_sent' then
      update public.applications set status = 'offer_expired', version = version + 1
      where id = v_app.id returning * into v_app;
      insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
      values (v_app.id, 'offer_sent', 'offer_expired', null, 'Offer response deadline passed.');
    end if;
  end loop;
end;
$$;

revoke all on function private.offer_json(public.offers) from public, anon, authenticated;
revoke all on function private.expire_offers() from public, anon, authenticated;

-- Recruiter: send offer, confirm start, complete internship and issue certificate

create or replace function public.send_offer(
  p_application_id uuid,
  p_details text,
  p_start_date date,
  p_end_date date default null,
  p_response_deadline timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_details text := btrim(coalesce(p_details, ''));
  v_deadline timestamptz := coalesce(p_response_deadline, now() + interval '7 days');
  v_offer public.offers%rowtype;
  v_old public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  perform private.expire_offers();

  select * into v_app from public.applications where id = p_application_id for update;
  if not found or not private.owns_internship(v_app.internship_id) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  if v_app.status <> 'selected' then
    raise exception 'application_state_conflict' using detail = 'Offers can only be sent to selected candidates.';
  end if;
  if char_length(v_details) not between 10 and 3000 then
    raise exception 'invalid_input' using detail = 'Offer details must be 10 to 3000 characters.';
  end if;
  if p_start_date is null or p_start_date < current_date then
    raise exception 'invalid_input' using detail = 'Start date must be today or later.';
  end if;
  if p_end_date is not null and p_end_date < p_start_date then
    raise exception 'invalid_input' using detail = 'End date must be on or after the start date.';
  end if;
  if v_deadline <= now() then
    raise exception 'invalid_input' using detail = 'Response deadline must be in the future.';
  end if;
  if v_deadline > p_start_date::timestamptz + interval '1 day' then
    raise exception 'invalid_input' using detail = 'Response deadline must be before the start date.';
  end if;

  insert into public.offers (application_id, internship_id, student_id, sent_by, details, start_date, end_date, response_deadline)
  values (v_app.id, v_app.internship_id, v_app.student_id, v_uid, v_details, p_start_date, p_end_date, v_deadline)
  returning * into v_offer;

  v_old := v_app.status;
  update public.applications set status = 'offer_sent', version = version + 1
  where id = v_app.id returning * into v_app;
  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old, 'offer_sent', v_uid,
    'Offer sent. Respond by ' || to_char(v_deadline, 'DD Mon YYYY HH24:MI') || ' UTC.');

  perform private.audit(v_uid, 'offer_sent', 'offer', v_offer.id::text, jsonb_build_object('application_id', v_app.id));
  return jsonb_build_object('offer', private.offer_json(v_offer), 'application', to_jsonb(v_app) - 'idempotency_key');
end;
$$;

create or replace function public.confirm_internship_start(p_application_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_offer public.offers%rowtype;
  v_old public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_app from public.applications where id = p_application_id for update;
  if not found or not private.owns_internship(v_app.internship_id) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  if v_app.status <> 'offer_accepted' then
    raise exception 'application_state_conflict' using detail = 'The offer must be accepted before the internship can start.';
  end if;
  select * into v_offer from public.offers where application_id = v_app.id;

  v_old := v_app.status;
  update public.applications set status = 'internship_active', version = version + 1
  where id = v_app.id returning * into v_app;
  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old, 'internship_active', v_uid,
    'Internship started' || coalesce(' on ' || to_char(v_offer.start_date, 'DD Mon YYYY') || '.', '.'));

  return to_jsonb(v_app) - 'idempotency_key';
end;
$$;

create or replace function public.complete_internship(
  p_application_id uuid,
  p_start_date date default null,
  p_end_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_offer public.offers%rowtype;
  v_start date;
  v_end date;
  v_student_name text;
  v_title text;
  v_company_name text;
  v_company_id uuid;
  v_cert public.certificates%rowtype;
  v_old public.application_status;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_app from public.applications where id = p_application_id for update;
  if not found or not private.owns_internship(v_app.internship_id) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  if v_app.status <> 'internship_active' then
    raise exception 'application_state_conflict' using detail = 'Only an active internship can be completed.';
  end if;
  select * into v_offer from public.offers where application_id = v_app.id;
  v_start := coalesce(p_start_date, v_offer.start_date);
  v_end := coalesce(p_end_date, current_date);
  if v_start is null or v_end is null or v_end < v_start then
    raise exception 'invalid_input' using detail = 'End date must be on or after the start date.';
  end if;
  if v_end > current_date then
    raise exception 'invalid_input' using detail = 'Completion date cannot be in the future.';
  end if;

  select p.full_name into v_student_name from public.profiles p where p.id = v_app.student_id;
  select i.title, i.company_id, c.name into v_title, v_company_id, v_company_name
  from public.internships i join public.companies c on c.id = i.company_id
  where i.id = v_app.internship_id;

  v_old := v_app.status;
  update public.applications set status = 'completed', version = version + 1
  where id = v_app.id returning * into v_app;
  insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
  values (v_app.id, v_old, 'completed', v_uid,
    'Internship completed (' || to_char(v_start, 'DD Mon YYYY') || ' – ' || to_char(v_end, 'DD Mon YYYY') || ').');

  insert into public.certificates (
    application_id, student_id, internship_id, company_id, student_name, internship_title,
    company_name, start_date, end_date, issued_by, valid_until
  )
  values (
    v_app.id, v_app.student_id, v_app.internship_id, v_company_id, coalesce(v_student_name, 'Student'), v_title,
    coalesce(v_company_name, 'Company'), v_start, v_end, v_uid, (v_end + interval '3 years')::date
  )
  on conflict (application_id) do update
    set start_date = excluded.start_date,
        end_date = excluded.end_date,
        valid_until = excluded.valid_until
  returning * into v_cert;

  perform private.audit(v_uid, 'internship_completed', 'application', v_app.id::text,
    jsonb_build_object('certificate_id', v_cert.id));
  perform private.notify(
    v_app.student_id,
    'certificate',
    'Internship certificate issued',
    'Your completion certificate for ' || coalesce(v_title, 'your internship') || ' is ready to view and download.',
    jsonb_build_object('certificate_id', v_cert.id, 'token', v_cert.verification_token)
  );

  return jsonb_build_object(
    'application', to_jsonb(v_app) - 'idempotency_key',
    'certificate', to_jsonb(v_cert)
  );
end;
$$;

-- Student: offers and certificates

create or replace function public.list_my_offers()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_items jsonb;
begin
  perform private.expire_offers();
  select coalesce(jsonb_agg(private.offer_json(o) order by o.created_at desc), '[]'::jsonb) into v_items
  from public.offers o
  where o.student_id = v_uid;
  return jsonb_build_object('items', v_items);
end;
$$;

create or replace function public.respond_to_offer(p_offer_id uuid, p_accept boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_offer public.offers%rowtype;
  v_app public.applications%rowtype;
  v_status text;
  v_app_status public.application_status;
  v_member uuid;
begin
  perform private.expire_offers();
  select * into v_offer from public.offers where id = p_offer_id for update;
  if not found or v_offer.student_id <> v_uid then
    raise exception 'not_found' using detail = 'This offer does not exist.';
  end if;
  if v_offer.status = 'expired' then
    raise exception 'offer_expired' using detail = 'The response deadline for this offer has passed.';
  end if;
  if v_offer.status <> 'sent' then
    raise exception 'offer_state_conflict' using detail = 'You have already responded to this offer.';
  end if;
  if v_offer.response_deadline <= now() then
    raise exception 'offer_expired' using detail = 'The response deadline for this offer has passed.';
  end if;

  v_status := case when coalesce(p_accept, false) then 'accepted' else 'declined' end;
  v_app_status := case when coalesce(p_accept, false) then 'offer_accepted'::public.application_status else 'offer_declined'::public.application_status end;

  update public.offers
     set status = v_status, responded_at = now()
   where id = v_offer.id
  returning * into v_offer;

  select * into v_app from public.applications where id = v_offer.application_id for update;
  if v_app.status = 'offer_sent' then
    update public.applications set status = v_app_status, version = version + 1
    where id = v_app.id returning * into v_app;
    insert into public.application_status_history (application_id, from_status, to_status, actor_id, note)
    values (v_app.id, 'offer_sent', v_app_status, v_uid,
      case when v_status = 'accepted' then 'Candidate accepted the offer.' else 'Candidate declined the offer.' end);
  end if;

  perform private.audit(v_uid, 'offer_' || v_status, 'offer', v_offer.id::text, jsonb_build_object('application_id', v_app.id));
  if v_offer.sent_by is not null and v_offer.sent_by <> v_uid then
    perform private.notify(
      v_offer.sent_by,
      'offer',
      case when v_status = 'accepted' then 'Offer accepted' else 'Offer declined' end,
      'The candidate ' || v_status || ' the offer for ' ||
        coalesce((select i.title from public.internships i where i.id = v_offer.internship_id), 'your internship') ||
        ' (' || coalesce((select p.full_name from public.profiles p where p.id = v_uid), 'candidate') || ').',
      jsonb_build_object('offer_id', v_offer.id, 'application_id', v_app.id)
    );
  end if;
  return jsonb_build_object('offer', private.offer_json(v_offer), 'application', to_jsonb(v_app) - 'idempotency_key');
end;
$$;

create or replace function public.get_application_offer(p_application_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_app public.applications%rowtype;
  v_offer public.offers%rowtype;
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  select * into v_app from public.applications where id = p_application_id;
  if not found or not (private.owns_application(v_app.id) or private.is_admin()) then
    raise exception 'application_not_found' using detail = 'This application does not exist or is not available.';
  end if;
  perform private.expire_offers();
  select * into v_offer from public.offers where application_id = v_app.id;
  if not found then
    return jsonb_build_object('offer', null);
  end if;
  return jsonb_build_object('offer', private.offer_json(v_offer));
end;
$$;

create or replace function public.list_my_certificates()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_student();
  v_items jsonb;
begin
  select coalesce(jsonb_agg(to_jsonb(c) order by c.issued_at desc), '[]'::jsonb) into v_items
  from public.certificates c
  where c.student_id = v_uid;
  return jsonb_build_object('items', v_items);
end;
$$;

create or replace function public.get_public_certificate(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_token text := btrim(coalesce(p_token, ''));
  v_cert public.certificates%rowtype;
begin
  if v_token = '' or char_length(v_token) > 80 then
    return jsonb_build_object('found', false);
  end if;
  select * into v_cert from public.certificates where verification_token = v_token;
  if not found then
    return jsonb_build_object('found', false);
  end if;
  return jsonb_build_object(
    'found', true,
    'valid', v_cert.revoked_at is null and v_cert.valid_until >= current_date,
    'revoked', v_cert.revoked_at is not null,
    'revoked_at', v_cert.revoked_at,
    'revocation_reason', v_cert.revocation_reason,
    'student_name', v_cert.student_name,
    'internship_title', v_cert.internship_title,
    'company_name', v_cert.company_name,
    'start_date', v_cert.start_date,
    'end_date', v_cert.end_date,
    'issued_at', v_cert.issued_at,
    'valid_until', v_cert.valid_until,
    'token', v_cert.verification_token
  );
end;
$$;

-- Admin: certificates list and revocation

create or replace function public.admin_list_certificates(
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
  select count(*) into v_total from public.certificates;
  select coalesce(jsonb_agg(x order by x ->> 'issued_at' desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(c) || jsonb_build_object(
      'student_email', (select p.email from public.profiles p where p.id = c.student_id)
    ) as x
    from public.certificates c
    order by c.issued_at desc
    limit v_limit offset v_offset
  ) s;
  return jsonb_build_object('items', v_items, 'total', v_total);
end;
$$;

create or replace function public.revoke_certificate(
  p_certificate_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_admin();
  v_reason text := btrim(coalesce(p_reason, ''));
  v_cert public.certificates%rowtype;
begin
  if char_length(v_reason) not between 5 and 300 then
    raise exception 'invalid_input' using detail = 'Revocation reason must be 5 to 300 characters.';
  end if;
  select * into v_cert from public.certificates where id = p_certificate_id for update;
  if not found then
    raise exception 'not_found' using detail = 'This certificate does not exist.';
  end if;
  if v_cert.revoked_at is not null then
    raise exception 'certificate_state_conflict' using detail = 'This certificate is already revoked.';
  end if;
  update public.certificates
     set revoked_at = now(), revoked_by = v_uid, revocation_reason = v_reason
   where id = v_cert.id
  returning * into v_cert;
  perform private.audit(v_uid, 'certificate_revoked', 'certificate', v_cert.id::text, jsonb_build_object('reason', v_reason));
  perform private.notify(
    v_cert.student_id,
    'certificate',
    'Certificate revoked',
    'Your certificate for ' || v_cert.internship_title || ' was revoked: ' || v_reason,
    jsonb_build_object('certificate_id', v_cert.id)
  );
  return to_jsonb(v_cert);
end;
$$;

-- Product analytics (no PII)

create or replace function public.track_event(p_name text, p_props jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_props jsonb := coalesce(p_props, '{}'::jsonb);
begin
  if v_uid is null then
    raise exception 'unauthenticated' using detail = 'Sign in to continue.';
  end if;
  if v_name !~ '^[a-z0-9_.-]{2,60}$' then
    raise exception 'invalid_input' using detail = 'Event names use lowercase letters, digits, dots, dashes and underscores.';
  end if;
  if jsonb_typeof(v_props) <> 'object' or length(v_props::text) > 2000 then
    raise exception 'invalid_input' using detail = 'Event properties must be a small JSON object.';
  end if;
  insert into public.analytics_events (user_id, name, props) values (v_uid, v_name, v_props);
  return jsonb_build_object('tracked', true);
end;
$$;

-- Grants

revoke all on function public.send_offer(uuid, text, date, date, timestamptz) from public, anon;
revoke all on function public.confirm_internship_start(uuid) from public, anon;
revoke all on function public.complete_internship(uuid, date, date) from public, anon;
revoke all on function public.list_my_offers() from public, anon;
revoke all on function public.respond_to_offer(uuid, boolean) from public, anon;
revoke all on function public.get_application_offer(uuid) from public, anon;
revoke all on function public.list_my_certificates() from public, anon;
revoke all on function public.get_public_certificate(text) from public, anon;
revoke all on function public.admin_list_certificates(integer, integer) from public, anon;
revoke all on function public.revoke_certificate(uuid, text) from public, anon;
revoke all on function public.track_event(text, jsonb) from public, anon;

grant execute on function public.send_offer(uuid, text, date, date, timestamptz) to authenticated, service_role;
grant execute on function public.confirm_internship_start(uuid) to authenticated, service_role;
grant execute on function public.complete_internship(uuid, date, date) to authenticated, service_role;
grant execute on function public.list_my_offers() to authenticated, service_role;
grant execute on function public.respond_to_offer(uuid, boolean) to authenticated, service_role;
grant execute on function public.get_application_offer(uuid) to authenticated, service_role;
grant execute on function public.list_my_certificates() to authenticated, service_role;
grant execute on function public.get_public_certificate(text) to anon, authenticated, service_role;
grant execute on function public.admin_list_certificates(integer, integer) to authenticated, service_role;
grant execute on function public.revoke_certificate(uuid, text) to authenticated, service_role;
grant execute on function public.track_event(text, jsonb) to authenticated, service_role;
