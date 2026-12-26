#!/usr/bin/env node
import { randomUUID } from 'node:crypto';
import { loadSupabaseEnv } from './lib/supabase.mjs';

const { url, anonKey, serviceRoleKey } = await loadSupabaseEnv();
const suffix = `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`;
const runTag = `e2e-${suffix}`;
const password = `Pw-${randomUUID()}-Aa1!`;
const createdUsers = [];
const createdCompanies = [];
const uploadedResumes = [];
const results = [];

function assert(condition, message) {
  if (!condition) throw new Error(`Assertion failed: ${message}`);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

class ApiError extends Error {
  constructor(status, payload, label) {
    super(`${label} failed (${status}): ${payload?.message || JSON.stringify(payload)}`);
    this.status = status;
    this.payload = payload;
    this.code = payload?.code;
    this.details = payload?.details;
    this.apiMessage = payload?.message;
  }
}

async function request(base, path, { method = 'GET', token, body, headers = {}, label = path } = {}) {
  const response = await fetch(`${base}${path}`, {
    method,
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${token || anonKey}`,
      ...(body !== undefined && !(body instanceof Uint8Array) ? { 'Content-Type': 'application/json' } : {}),
      ...headers,
    },
    body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body),
  });
  const text = await response.text();
  let payload = null;
  if (text) {
    try {
      payload = JSON.parse(text);
    } catch {
      payload = text;
    }
  }
  return { status: response.status, ok: response.ok, payload };
}

async function rest(path, options = {}) {
  const result = await request(`${url}/rest/v1`, path, options);
  if (!result.ok) throw new ApiError(result.status, result.payload, options.label || `REST ${options.method || 'GET'} ${path}`);
  return result.payload;
}

async function rpc(name, args, token, label = name) {
  return rest(`/rpc/${name}`, { method: 'POST', token, body: args, label });
}

async function expectApiError(fn, expectedMessage) {
  try {
    await fn();
  } catch (error) {
    if (!(error instanceof ApiError)) throw error;
    assert(error.apiMessage === expectedMessage, `expected error "${expectedMessage}", got "${error.apiMessage}" (${error.message})`);
    return error;
  }
  throw new Error(`Expected "${expectedMessage}" but the call succeeded`);
}

async function createUser(tag, fullName) {
  const email = `${runTag}.${tag}@example.com`;
  const result = await request(`${url}/auth/v1`, '/admin/users', {
    method: 'POST',
    token: serviceRoleKey,
    body: { email, password, email_confirm: true, user_metadata: { full_name: fullName } },
    label: 'auth admin create user',
  });
  if (!result.ok) throw new ApiError(result.status, result.payload, 'auth admin create user');
  const user = result.payload;
  createdUsers.push(user.id);
  const signIn = await request(`${url}/auth/v1/token`, '?grant_type=password', {
    method: 'POST',
    body: { email, password },
    label: 'sign in',
  });
  if (!signIn.ok) throw new ApiError(signIn.status, signIn.payload, 'sign in');
  return {
    id: user.id,
    email,
    token: signIn.payload.access_token,
    refreshToken: signIn.payload.refresh_token,
  };
}

async function signIn(email, pwd) {
  const result = await request(`${url}/auth/v1/token`, '?grant_type=password', {
    method: 'POST',
    body: { email, password: pwd },
    label: 'sign in',
  });
  if (!result.ok) throw new ApiError(result.status, result.payload, 'sign in');
  return result.payload;
}

function skillIds(catalog, slugs) {
  return slugs.map((slug) => {
    const found = catalog.find((skill) => skill.slug === slug);
    if (!found) throw new Error(`Missing skill fixture: ${slug}`);
    return found.id;
  });
}

async function test(name, fn) {
  try {
    await fn();
    results.push({ name, ok: true });
    console.log(`PASS ${name}`);
  } catch (error) {
    results.push({ name, ok: false, error: error.message });
    console.error(`FAIL ${name}: ${error.message}`);
  }
}

let studentA;
let studentB;
let studentC;
let studentD;
let recruiter1;
let recruiter2;
let admin;
let company1;
let company2;
let catalog;
let mainInternship;
let withdrawInternship;
let closedInternship;
let draftInternship;
let raceInternship;
let mainApplicationId;
let mainApplicationCreatedAt;
let withdrawApplicationId;

const uniqueTitle = `Flutter Mobile Intern ${suffix}`;
const mainRules = {
  all: [
    { fact: 'education.degrees', op: 'contains_any', value: ['b.tech'], label: 'Degree', requirement: 'Bachelor of Technology (B.Tech)' },
    { fact: 'education.cgpa_max', op: 'gte', value: 7, label: 'CGPA', requirement: '7.0 or higher' },
    { fact: 'education.graduation_year', op: 'in', value: [2026, 2027], label: 'Batch', requirement: 'Graduating in 2026 or 2027' },
    { fact: 'skills', op: 'contains_any', value: ['flutter', 'dart'], label: 'Mobile skill', requirement: 'Flutter or Dart' },
    { fact: 'profile.has_resume', op: 'eq', value: true, label: 'Resume', requirement: 'PDF resume uploaded' },
  ],
};

async function setupStudent(user, { degree, field, startYear, endYear, cgpa, skills, resume }) {
  await rpc('save_student_profile', { p_headline: `${degree} student`, p_location: 'Pune', p_phone: '+91 98765 43210' }, user.token);
  await rpc('save_education', {
    p_institution: 'Example Institute of Technology',
    p_degree: degree,
    p_field_of_study: field,
    p_start_year: startYear,
    p_end_year: endYear,
    p_cgpa: cgpa,
  }, user.token);
  await rpc('set_student_skills', { p_skill_ids: skillIds(catalog, skills) }, user.token);
  if (resume) await uploadResume(user, resume);
}

async function uploadResume(user, filename) {
  const path = `${user.id}/resume.pdf`;
  const bytes = new TextEncoder().encode('%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\ntrailer\n<< /Root 1 0 R >>\n%%EOF\n');
  const upload = await request(`${url}/storage/v1`, `/object/resumes/${path}`, {
    method: 'POST',
    token: user.token,
    body: bytes,
    headers: { 'Content-Type': 'application/pdf', 'x-upsert': 'true' },
    label: 'resume upload',
  });
  if (!upload.ok) throw new ApiError(upload.status, upload.payload, 'resume upload');
  uploadedResumes.push(path);
  return rpc('set_student_resume', { p_path: path, p_filename: filename, p_size_bytes: bytes.length }, user.token);
}

function internshipPayload(overrides = {}) {
  return {
    p_title: uniqueTitle,
    p_description: 'Build and ship Flutter screens for our internship marketplace with tests and reviews.',
    p_responsibilities: 'Own a feature slice end to end and pair with senior engineers.',
    p_work_mode: 'onsite',
    p_commitment: 'full_time',
    p_location_city: 'Bengaluru',
    p_duration_weeks: 12,
    p_stipend_amount_paise: 3000000,
    p_stipend_period: 'month',
    p_openings: 2,
    p_application_deadline: new Date(Date.now() + 15 * 60_000).toISOString(),
    p_start_date: '2027-01-11',
    p_rules: mainRules,
    p_skill_slugs: ['flutter', 'dart', 'git'],
    ...overrides,
  };
}

async function applicantDetail(token, applicationId) {
  return rpc('get_applicant_detail', { p_application_id: applicationId }, token);
}

async function cleanup() {
  for (const companyId of createdCompanies.reverse()) {
    try {
      await rest(`/companies?id=eq.${companyId}`, { method: 'DELETE', token: serviceRoleKey, headers: { Prefer: 'return=minimal' } });
    } catch (error) {
      console.error(`cleanup company ${companyId}: ${error.message}`);
    }
  }
  if (uploadedResumes.length > 0) {
    try {
      await request(`${url}/storage/v1`, '/object/resumes', {
        method: 'DELETE',
        token: serviceRoleKey,
        body: { prefixes: uploadedResumes },
        label: 'resume cleanup',
      });
    } catch (error) {
      console.error(`cleanup resumes: ${error.message}`);
    }
  }
  for (const userId of createdUsers.reverse()) {
    try {
      const response = await request(`${url}/auth/v1/admin/users/${userId}`, '', { method: 'DELETE', token: serviceRoleKey });
      if (!response.ok) console.error(`cleanup user ${userId}: HTTP ${response.status}`);
    } catch (error) {
      console.error(`cleanup user ${userId}: ${error.message}`);
    }
  }
}

try {
  await test('auth: email/password signup records a student profile and rotating refresh tokens', async () => {
    studentA = await createUser('student-a', 'Asha Student');
    const bootstrap = await rpc('get_bootstrap', {}, studentA.token);
    assert(bootstrap.profile.role === 'student', 'new signup should default to student');
    assert(bootstrap.profile.email === studentA.email, 'bootstrap email mismatch');
    assert(bootstrap.company === null, 'new student should not have a company');

    const firstRefresh = await request(`${url}/auth/v1/token`, '?grant_type=refresh_token', {
      method: 'POST',
      body: { refresh_token: studentA.refreshToken },
      label: 'refresh token',
    });
    assert(firstRefresh.ok, 'refresh token should succeed');
    assert(firstRefresh.payload.refresh_token !== studentA.refreshToken, 'refresh should rotate the refresh token');
    studentA.token = firstRefresh.payload.access_token;
    studentA.refreshToken = firstRefresh.payload.refresh_token;

    const secondRefresh = await request(`${url}/auth/v1/token`, '?grant_type=refresh_token', {
      method: 'POST',
      body: { refresh_token: studentA.refreshToken },
      label: 'second refresh token',
    });
    assert(secondRefresh.ok, 'rotated refresh token should work');
    assert(secondRefresh.payload.refresh_token !== studentA.refreshToken, 'each refresh should rotate the token');
    studentA.token = secondRefresh.payload.access_token;
    studentA.refreshToken = secondRefresh.payload.refresh_token;
  });

  await test('setup: create users, companies, student facts and catalog', async () => {
    studentB = await createUser('student-b', 'Bilal Student');
    studentC = await createUser('student-c', 'Chitra Student');
    studentD = await createUser('student-d', 'Dev Student');
    recruiter1 = await createUser('recruiter-1', 'Riya Recruiter');
    recruiter2 = await createUser('recruiter-2', 'Rohan Recruiter');
    admin = await createUser('admin', 'Aditi Admin');

    const promoted = await rest(`/profiles?id=eq.${admin.id}`, {
      method: 'PATCH',
      token: serviceRoleKey,
      body: { role: 'admin' },
      headers: { Prefer: 'return=representation' },
    });
    assert(promoted[0]?.role === 'admin', 'admin fixture should be promoted');

    company1 = await rpc('create_company', {
      p_name: `E2E Labs ${suffix}`,
      p_website: 'https://e2e-labs.example.com',
      p_sector: 'Software',
      p_size: '11-50',
      p_about: 'A product studio used only by the end-to-end suite.',
      p_location: 'Bengaluru',
    }, recruiter1.token);
    createdCompanies.push(company1.id);
    const recruiterBootstrap = await rpc('get_bootstrap', {}, recruiter1.token);
    assert(recruiterBootstrap.profile.role === 'recruiter', 'creating a company should switch the role to recruiter');
    assert(recruiterBootstrap.company.id === company1.id, 'bootstrap should expose the company');

    company2 = await rpc('create_company', { p_name: `E2E Other ${suffix}` }, recruiter2.token);
    createdCompanies.push(company2.id);

    await expectApiError(() => rpc('create_company', { p_name: 'Second Company' }, recruiter1.token), 'company_exists');
    await expectApiError(() => rpc('create_company', { p_name: '   ' }, studentB.token), 'invalid_input');

    catalog = await rest('/skills?select=id,slug&order=slug.asc', { token: studentA.token });
    assert(catalog.length >= 32, 'skill catalog should be seeded');

    await setupStudent(studentA, { degree: 'B.Tech', field: 'Computer Science', startYear: 2023, endYear: 2027, cgpa: 8.6, skills: ['flutter', 'dart', 'sql'], resume: 'Asha_Resume.pdf' });
    await setupStudent(studentB, { degree: 'B.Sc', field: 'Physics', startYear: 2024, endYear: 2028, cgpa: 6.4, skills: ['python'] });
    await setupStudent(studentC, { degree: 'B.Tech', field: 'Information Technology', startYear: 2023, endYear: 2026, cgpa: 7.8, skills: ['dart'] });
    await setupStudent(studentD, { degree: 'B.Tech', field: 'Electronics', startYear: 2022, endYear: 2025, cgpa: 9.1, skills: ['flutter'] });
  });

  await test('student profile and resume: saves facts and reads back through RPC and storage', async () => {
    const profile = await rpc('get_my_student_profile', {}, studentA.token);
    assert(profile.profile.resume_filename === 'Asha_Resume.pdf', 'resume filename saved');
    assert(profile.educations.length === 1 && Number(profile.educations[0].cgpa) === 8.6, 'education saved');
    assert(profile.skills.map((s) => s.slug).sort().join(',') === 'dart,flutter,sql', 'skills saved');

    const facts = await rpc('check_eligibility', { p_internship_id: null }, studentA.token).catch((error) => error);
    assert(facts instanceof ApiError, 'eligibility on missing internship should fail');
    await expectApiError(() => rpc('set_student_resume', { p_path: `${studentB.id}/resume.pdf`, p_filename: 'x.pdf', p_size_bytes: 10 }, studentA.token), 'invalid_input');
    await expectApiError(() => rpc('save_education', { p_institution: 'X', p_degree: 'B.Tech', p_field_of_study: 'CS', p_start_year: 2023, p_end_year: 2027 }, studentA.token), 'invalid_input');
    await expectApiError(() => rpc('save_education', { p_institution: 'Example', p_degree: 'B.Tech', p_field_of_study: 'CS', p_start_year: 2027, p_end_year: 2023 }, studentA.token), 'invalid_input');

    const object = await request(`${url}/storage/v1`, `/object/resumes/${studentA.id}/resume.pdf`, { token: studentA.token, label: 'download own resume' });
    assert(object.ok, 'student should read their own resume PDF');
    const otherRead = await request(`${url}/storage/v1`, `/object/resumes/${studentA.id}/resume.pdf`, { token: studentB.token });
    assert(!otherRead.ok, 'another student must not read the resume');
  });

  await test('eligibility receipt: eligible student sees every criterion pass', async () => {
    const internship = await rpc('save_internship', internshipPayload(), recruiter1.token);
    mainInternship = internship;
    assert(internship.status === 'draft' && internship.active_rule_version === 1, 'new internship starts as draft rule v1');
    assert(internship.skills.join(',') === 'dart,flutter,git', 'internship skills saved');
    assert(internship.rules.all.length === 5, 'rule snapshot saved');

    const published = await rpc('publish_internship', { p_internship_id: mainInternship.id }, recruiter1.token);
    assert(published.status === 'published' && published.published_at, 'internship published');
    mainInternship = published;

    const receipt = await rpc('check_eligibility', { p_internship_id: mainInternship.id }, studentA.token);
    assert(receipt.eligible === true, 'eligible student should pass');
    assert(receipt.rule_version === 1, 'receipt uses active rule version');
    assert(receipt.criteria.length === 5 && receipt.criteria.every((c) => c.passed), 'all criteria rows pass');
    assert(receipt.criteria[0].label === 'Degree' && receipt.criteria[0].requirement.includes('B.Tech'), 'author labels and requirements are preserved');
    assert(receipt.criteria[0].actual.includes('b.tech'), 'criteria include the evaluated fact');
  });

  await test('eligibility receipt: ineligible student sees failed criteria with actionable reasons', async () => {
    const receipt = await rpc('check_eligibility', { p_internship_id: mainInternship.id }, studentB.token);
    assert(receipt.eligible === false, 'ineligible student should fail');
    const failed = receipt.criteria.filter((c) => !c.passed);
    assert(failed.length === 5, 'all five criteria should fail for student B');
    assert(receipt.criteria.some((c) => c.reason === 'Upload your resume in Profile.'), 'missing resume reason shown');
    assert(receipt.criteria.some((c) => c.reason.startsWith('Needs at least 7')), 'CGPA threshold reason shown');
  });

  await test('apply: ineligible application is rejected and leaves no row', async () => {
    const error = await expectApiError(
      () => rpc('apply_to_internship', { p_internship_id: mainInternship.id, p_idempotency_key: randomUUID() }, studentB.token),
      'eligibility_failed',
    );
    const detail = JSON.parse(error.details);
    assert(detail.criteria.length === 5, 'failure detail carries the receipt');
    const apps = await rpc('list_my_applications', {}, studentB.token);
    assert(apps.length === 0, 'failed apply must not create an application');
  });

  await test('apply: succeeds once, is idempotent on retry, and rejects a duplicate key', async () => {
    const key = randomUUID();
    const first = await rpc('apply_to_internship', { p_internship_id: mainInternship.id, p_idempotency_key: key, p_note: 'Excited about Flutter.' }, studentA.token);
    assert(first.idempotent === false, 'first apply is not idempotent');
    assert(first.application.status === 'submitted' && first.application.version === 1, 'application starts submitted v1');
    assert(first.application.eligibility_result.eligible === true, 'eligibility snapshot stored');
    assert(first.application.eligibility_result.criteria.length === 5, 'receipt snapshot stored');
    assert(first.application.resume_path === `${studentA.id}/resume.pdf`, 'resume path snapshotted');
    mainApplicationId = first.application.id;
    mainApplicationCreatedAt = first.application.submitted_at;

    const retry = await rpc('apply_to_internship', { p_internship_id: mainInternship.id, p_idempotency_key: key }, studentA.token);
    assert(retry.idempotent === true && retry.application.id === mainApplicationId, 'same idempotency key returns the original application');
    assert(retry.application.submitted_at === mainApplicationCreatedAt, 'retry does not change timestamps');

    await expectApiError(
      () => rpc('apply_to_internship', { p_internship_id: mainInternship.id, p_idempotency_key: randomUUID() }, studentA.token),
      'already_applied',
    );
    const apps = await rpc('list_my_applications', {}, studentA.token);
    assert(apps.length === 1, 'duplicate attempts leave exactly one row');
    assert(apps[0].history.length === 1 && apps[0].history[0].to_status === 'submitted', 'initial timeline event exists');
  });

  await test('RLS: students cannot read each other, escalate roles, or write tables directly', async () => {
    const otherProfiles = await rest(`/profiles?select=id,email&id=eq.${studentA.id}`, { token: studentB.token });
    assert(otherProfiles.length === 0, 'student B cannot read student A profile');
    const otherEducation = await rest(`/educations?select=id&user_id=eq.${studentA.id}`, { token: studentB.token });
    assert(otherEducation.length === 0, 'student B cannot read student A education');
    const otherApplications = await rest(`/applications?select=id&student_id=eq.${studentA.id}`, { token: studentB.token });
    assert(otherApplications.length === 0, 'student B cannot read student A applications');
    const otherStudentProfile = await rest(`/student_profiles?select=user_id&user_id=eq.${studentA.id}`, { token: studentB.token });
    assert(otherStudentProfile.length === 0, 'student B cannot read student A profile details');

    const escalation = await rest(`/profiles?id=eq.${studentA.id}`, {
      method: 'PATCH',
      token: studentA.token,
      body: { role: 'admin' },
      headers: { Prefer: 'return=minimal' },
    }).then(() => ({ ok: true })).catch((error) => error);
    assert(escalation instanceof ApiError, 'a student must not be able to update their own role');
    const bootstrap = await rpc('get_bootstrap', {}, studentA.token);
    assert(bootstrap.profile.role === 'student', 'role stays student after escalation attempt');

    const directPosting = await fetch(`${url}/rest/v1/internships`, {
      method: 'POST',
      headers: { apikey: anonKey, Authorization: `Bearer ${recruiter1.token}`, 'Content-Type': 'application/json', Prefer: 'return=minimal' },
      body: JSON.stringify({ company_id: company1.id, title: 'Direct insert', description: 'Should never be allowed', work_mode: 'remote', commitment: 'full_time', duration_weeks: 4, application_deadline: new Date(Date.now() + 60000).toISOString() }),
    });
    assert(!directPosting.ok, 'direct internship inserts must be denied');

    const directStatusUpdate = await fetch(`${url}/rest/v1/applications?id=eq.${mainApplicationId}`, {
      method: 'PATCH',
      headers: { apikey: anonKey, Authorization: `Bearer ${studentA.token}`, 'Content-Type': 'application/json', Prefer: 'return=minimal' },
      body: JSON.stringify({ status: 'shortlisted' }),
    });
    assert(!directStatusUpdate.ok, 'direct application status updates must be denied');
  });

  await test('recruiter applicants: company scoping, privacy, resume access, and contact reveal on shortlist', async () => {
    const list = await rpc('list_internship_applicants', { p_internship_id: mainInternship.id }, recruiter1.token);
    assert(list.total === 1 && list.items[0].id === mainApplicationId, 'recruiter sees the applicant');
    const before = list.items[0];
    assert(before.student.contact_email === null && before.student.contact_phone === null, 'contact details hidden before shortlist');
    assert(before.student.education.length === 1 && before.student.skills.some((s) => s.slug === 'flutter'), 'applicant profile summary present');
    assert(before.resume_path === `${studentA.id}/resume.pdf`, 'resume path available to recruiter');

    await expectApiError(() => rpc('list_internship_applicants', { p_internship_id: mainInternship.id }, recruiter2.token), 'internship_not_found');
    await expectApiError(() => rpc('get_applicant_detail', { p_application_id: mainApplicationId }, recruiter2.token), 'application_not_found');
    await expectApiError(() => rpc('update_application_status', { p_application_id: mainApplicationId, p_to_status: 'shortlisted', p_expected_version: 1 }, recruiter2.token), 'application_not_found');

    const resumeForRecruiter = await request(`${url}/storage/v1`, `/object/resumes/${before.resume_path}`, { token: recruiter1.token });
    assert(resumeForRecruiter.ok, 'recruiter should be able to download an applicant resume');
    const resumeForOtherRecruiter = await request(`${url}/storage/v1`, `/object/resumes/${studentA.id}/resume.pdf`, { token: recruiter2.token });
    assert(!resumeForOtherRecruiter.ok, 'another company must not read the resume');

    const shortlisted = await rpc('update_application_status', {
      p_application_id: mainApplicationId,
      p_to_status: 'shortlisted',
      p_note: 'Strong Flutter portfolio.',
      p_expected_version: 1,
    }, recruiter1.token);
    assert(shortlisted.status === 'shortlisted' && shortlisted.version === 2, 'shortlist increments version');

    const detail = await applicantDetail(recruiter1.token, mainApplicationId);
    assert(detail.student.contact_email === studentA.email, 'contact email revealed after shortlist');
    assert(detail.student.contact_phone === '+91 98765 43210', 'contact phone revealed after shortlist');
    assert(detail.history.length === 2 && detail.history[1].to_status === 'shortlisted' && detail.history[1].note === 'Strong Flutter portfolio.', 'shortlist history recorded');
    assert(detail.history[1].actor_name === 'Riya Recruiter', 'history records the recruiter name');
  });

  await test('recruiter updates: stale version, invalid transition, and required rejection note', async () => {
    await expectApiError(
      () => rpc('update_application_status', { p_application_id: mainApplicationId, p_to_status: 'rejected', p_note: 'Old tab', p_expected_version: 1 }, recruiter1.token),
      'stale_version',
    );
    await expectApiError(
      () => rpc('update_application_status', { p_application_id: mainApplicationId, p_to_status: 'under_review', p_note: 'Back', p_expected_version: 2 }, recruiter1.token),
      'application_state_conflict',
    );
    await expectApiError(
      () => rpc('update_application_status', { p_application_id: mainApplicationId, p_to_status: 'rejected', p_expected_version: 2 }, recruiter1.token),
      'note_required',
    );

    const rejected = await rpc('update_application_status', {
      p_application_id: mainApplicationId,
      p_to_status: 'rejected',
      p_note: 'We need a longer internship commitment.',
      p_expected_version: 2,
    }, recruiter1.token);
    assert(rejected.status === 'rejected' && rejected.version === 3, 'rejection increments version');
    const detail = await applicantDetail(recruiter1.token, mainApplicationId);
    assert(detail.history.length === 3 && detail.history[2].to_status === 'rejected', 'rejection history recorded');
    assert(detail.student.contact_email === null, 'contact hidden again after rejection');
  });

  await test('student timeline: sees status history and cannot withdraw after rejection', async () => {
    const apps = await rpc('list_my_applications', {}, studentA.token);
    const app = apps.find((item) => item.id === mainApplicationId);
    assert(app && app.status === 'rejected' && app.version === 3, 'timeline shows latest status');
    assert(app.history.map((h) => h.to_status).join(',') === 'submitted,shortlisted,rejected', 'timeline order preserved');
    assert(app.history[2].note === 'We need a longer internship commitment.', 'student sees recruiter note');
    await expectApiError(() => rpc('withdraw_application', { p_application_id: mainApplicationId, p_expected_version: 3 }, studentA.token), 'application_state_conflict');
    await expectApiError(() => rpc('apply_to_internship', { p_internship_id: mainInternship.id, p_idempotency_key: randomUUID() }, studentA.token), 'already_applied');
  });

  await test('published internship edits: allowed before applications, locked after one exists', async () => {
    const created = await rpc('save_internship', internshipPayload({
      p_title: `Backend Intern ${suffix}`,
      p_work_mode: 'remote',
      p_location_city: null,
      p_stipend_amount_paise: 2500000,
      p_stipend_period: 'month',
      p_application_deadline: new Date(Date.now() + 12 * 60_000).toISOString(),
      p_rules: { all: [{ fact: 'skills', op: 'contains_all', value: ['sql'], label: 'SQL', requirement: 'SQL skill' }] },
      p_skill_slugs: ['sql', 'postgresql'],
    }), recruiter1.token);
    withdrawInternship = await rpc('publish_internship', { p_internship_id: created.id }, recruiter1.token);

    const edited = await rpc('save_internship', internshipPayload({
      p_internship_id: withdrawInternship.id,
      p_title: `Backend Intern ${suffix}`,
      p_work_mode: 'remote',
      p_location_city: null,
      p_stipend_amount_paise: 2500000,
      p_stipend_period: 'month',
      p_application_deadline: new Date(Date.now() + 12 * 60_000).toISOString(),
      p_rules: { all: [{ fact: 'education.cgpa_max', op: 'gte', value: 7, label: 'CGPA', requirement: '7.0 or higher' }] },
      p_skill_slugs: ['sql'],
    }), recruiter1.token);
    assert(edited.status === 'published' && edited.active_rule_version === 2, 'rule change creates version 2');
    assert(edited.rules.all[0].fact === 'education.cgpa_max', 'new rule is active');
    const versions = await rest(`/eligibility_rules?select=version&internship_id=eq.${withdrawInternship.id}&order=version.asc`, { token: recruiter1.token });
    assert(versions.map((v) => v.version).join(',') === '1,2', 'old rule version retained');

    const applyKey = randomUUID();
    const first = await rpc('apply_to_internship', { p_internship_id: withdrawInternship.id, p_idempotency_key: applyKey }, studentA.token);
    withdrawApplicationId = first.application.id;
    assert(first.application.rule_version === 2, 'application snapshots rule version 2');

    await expectApiError(() => rpc('save_internship', internshipPayload({
      p_internship_id: withdrawInternship.id,
      p_title: `Backend Intern ${suffix}`,
      p_work_mode: 'remote',
      p_location_city: null,
      p_stipend_amount_paise: 2500000,
      p_stipend_period: 'month',
      p_application_deadline: new Date(Date.now() + 12 * 60_000).toISOString(),
      p_rules: { all: [] },
      p_skill_slugs: ['sql'],
    }), recruiter1.token), 'internship_locked');
    await expectApiError(() => rpc('save_internship', internshipPayload({ p_title: 'x' }), recruiter1.token), 'invalid_input');
    await expectApiError(() => rpc('save_internship', internshipPayload({
      p_rules: { all: [{ fact: 'skills', op: 'gte', value: 2, label: 'Bad', requirement: 'Bad rule' }] },
    }), recruiter1.token), 'invalid_rules');
  });

  await test('withdraw and reapply: a withdrawn application frees the slot and gets a new timeline', async () => {
    await expectApiError(() => rpc('withdraw_application', { p_application_id: withdrawApplicationId, p_expected_version: 9 }, studentA.token), 'stale_version');
    const withdrawn = await rpc('withdraw_application', { p_application_id: withdrawApplicationId, p_expected_version: 1 }, studentA.token);
    assert(withdrawn.status === 'withdrawn' && withdrawn.version === 2 && withdrawn.withdrawn_at, 'withdrawn v2 recorded');
    await expectApiError(() => rpc('withdraw_application', { p_application_id: withdrawApplicationId, p_expected_version: 2 }, studentA.token), 'application_state_conflict');

    const listBefore = await rpc('list_internship_applicants', { p_internship_id: withdrawInternship.id }, recruiter1.token);
    assert(listBefore.total === 0, 'withdrawn applicant is not listed to recruiters');

    const second = await rpc('apply_to_internship', { p_internship_id: withdrawInternship.id, p_idempotency_key: randomUUID() }, studentA.token);
    assert(second.idempotent === false && second.application.id !== withdrawApplicationId, 'reapply creates a new application');
    assert(second.application.status === 'submitted' && second.application.version === 1, 'reapplied application starts fresh');
    const apps = await rpc('list_my_applications', {}, studentA.token);
    const onWithdraw = apps.filter((app) => app.internship_id === withdrawInternship.id);
    assert(onWithdraw.length === 2, 'timeline keeps both the withdrawn and new application');
    const active = await rest(`/applications?select=id&internship_id=eq.${withdrawInternship.id}&student_id=eq.${studentA.id}&status=neq.withdrawn`, { token: studentA.token });
    assert(active.length === 1, 'only one active application per internship');
  });

  await test('search and filters: text, city, mode, commitment, stipend, skill, saved-only and pagination', async () => {
    const q = await rpc('search_internships', { p_q: uniqueTitle, p_limit: 10, p_offset: 0 }, studentA.token);
    assert(q.total === 1 && q.items[0].id === mainInternship.id, 'text search finds the main internship');
    assert(q.items[0].company.name === company1.name && q.items[0].company.verification_status === 'unverified', 'company info included');
    assert(q.items[0].skills.includes('flutter'), 'skills included in feed cards');

    const stemmed = await rpc('search_internships', { p_q: 'mobile internship', p_limit: 10 }, studentA.token);
    assert(stemmed.items.some((i) => i.id === mainInternship.id), 'full-text search matches stemmed terms');

    const city = await rpc('search_internships', { p_q: uniqueTitle, p_city: 'bengaluru' }, studentA.token);
    assert(city.total === 1, 'case-insensitive city filter works');
    const wrongCity = await rpc('search_internships', { p_q: uniqueTitle, p_city: 'Delhi' }, studentA.token);
    assert(wrongCity.total === 0, 'city filter excludes other cities');
    const remote = await rpc('search_internships', { p_q: uniqueTitle, p_work_mode: 'remote' }, studentA.token);
    assert(remote.total === 0, 'work mode filter applies');
    const partTime = await rpc('search_internships', { p_q: uniqueTitle, p_commitment: 'part_time' }, studentA.token);
    assert(partTime.total === 0, 'commitment filter applies');
    const stipendHit = await rpc('search_internships', { p_q: uniqueTitle, p_min_stipend_paise: 3000000 }, studentA.token);
    assert(stipendHit.total === 1, 'minimum stipend includes equal amount');
    const stipendMiss = await rpc('search_internships', { p_q: uniqueTitle, p_min_stipend_paise: 3000001 }, studentA.token);
    assert(stipendMiss.total === 0, 'minimum stipend excludes lower amount');
    const skillHit = await rpc('search_internships', { p_q: uniqueTitle, p_skill: 'flutter' }, studentA.token);
    assert(skillHit.total === 1, 'skill filter matches');
    const skillMiss = await rpc('search_internships', { p_q: uniqueTitle, p_skill: 'kotlin' }, studentA.token);
    assert(skillMiss.total === 0, 'skill filter excludes missing skill');
    const capped = await rpc('search_internships', { p_limit: 500, p_offset: 0 }, studentA.token);
    assert(capped.limit === 50, 'limit is capped at 50');
    const page = await rpc('search_internships', { p_q: uniqueTitle, p_limit: 1, p_offset: 0 }, studentA.token);
    assert(page.items.length === 1 && page.total === 1, 'pagination metadata is consistent');

    await rest('/saved_internships', {
      method: 'POST',
      token: studentA.token,
      body: { student_id: studentA.id, internship_id: mainInternship.id },
      headers: { Prefer: 'return=minimal' },
    });
    const saved = await rpc('search_internships', { p_saved_only: true }, studentA.token);
    assert(saved.items.some((i) => i.id === mainInternship.id), 'saved-only feed contains the saved internship');
    const bSaved = await rpc('search_internships', { p_saved_only: true }, studentB.token);
    assert(!bSaved.items.some((i) => i.id === mainInternship.id), 'saved list is private to its student');
    await rest(`/saved_internships?student_id=eq.${studentA.id}&internship_id=eq.${mainInternship.id}`, { method: 'DELETE', token: studentA.token, headers: { Prefer: 'return=minimal' } });
    const savedAfter = await rpc('search_internships', { p_saved_only: true }, studentA.token);
    assert(!savedAfter.items.some((i) => i.id === mainInternship.id), 'unsaving removes it from saved-only feed');
  });

  await test('internship lifecycle: drafts are private, closed postings leave the feed, and outsiders cannot manage them', async () => {
    draftInternship = await rpc('save_internship', internshipPayload({
      p_title: `Draft Role ${suffix}`,
      p_work_mode: 'hybrid',
      p_rules: { all: [] },
      p_skill_slugs: [],
    }), recruiter1.token);
    assert(draftInternship.status === 'draft', 'new posting starts as draft');
    await expectApiError(() => rpc('get_internship', { p_internship_id: draftInternship.id }, studentA.token), 'internship_not_found');
    const draftSearch = await rpc('search_internships', { p_q: `Draft Role ${suffix}` }, studentA.token);
    assert(draftSearch.total === 0, 'drafts are absent from search');
    const ownerView = await rpc('get_internship', { p_internship_id: draftInternship.id }, recruiter1.token);
    assert(ownerView.status === 'draft' && ownerView.rules.all.length === 0, 'owner can load the draft for editing');
    await expectApiError(() => rpc('publish_internship', { p_internship_id: draftInternship.id }, recruiter2.token), 'internship_not_found');
    await expectApiError(() => rpc('close_internship', { p_internship_id: draftInternship.id }, recruiter1.token), 'invalid_state');

    closedInternship = await rpc('publish_internship', { p_internship_id: draftInternship.id }, recruiter1.token);
    const beforeClose = await rpc('search_internships', { p_q: `Draft Role ${suffix}` }, studentA.token);
    assert(beforeClose.total === 1, 'published posting is searchable');
    const closed = await rpc('close_internship', { p_internship_id: closedInternship.id }, recruiter1.token);
    assert(closed.status === 'closed' && closed.closed_at, 'closing records closed_at');
    const afterClose = await rpc('search_internships', { p_q: `Draft Role ${suffix}` }, studentA.token);
    assert(afterClose.total === 0, 'closed posting leaves the feed');
    await expectApiError(() => rpc('get_internship', { p_internship_id: closedInternship.id }, studentA.token), 'internship_not_found');
    await expectApiError(() => rpc('publish_internship', { p_internship_id: closedInternship.id }, recruiter1.token), 'invalid_state');
    await expectApiError(() => rpc('close_internship', { p_internship_id: closedInternship.id }, recruiter1.token), 'invalid_state');

    const recruiterList = await rpc('list_recruiter_internships', {}, recruiter1.token);
    const listed = recruiterList.find((i) => i.id === closedInternship.id);
    assert(listed && listed.status === 'closed', 'recruiter list includes closed postings');
    const mainListed = recruiterList.find((i) => i.id === mainInternship.id);
    assert(mainListed.applicant_count === 1 && mainListed.status_counts.rejected === 1, 'recruiter counts reflect applicants');

    const updateCompany = await rpc('update_company_profile', {
      p_name: `E2E Labs ${suffix}`,
      p_website: 'https://e2e-labs.example.com',
      p_sector: 'Software',
      p_size: '51-200',
      p_about: 'Updated company profile.',
      p_location: 'Bengaluru',
    }, recruiter1.token);
    assert(updateCompany.size === '51-200', 'company profile updates through RPC');
    await expectApiError(() => rpc('update_company_profile', { p_name: 'Valid Name', p_website: 'ftp://not-allowed' }, recruiter1.token), 'invalid_input');
    const otherCompany = await rpc('update_company_profile', { p_name: `E2E Other ${suffix}` }, recruiter2.token);
    assert(otherCompany.id === company2.id, 'company updates only ever touch the caller company');
  });

  await test('deadline race: concurrent applies never create a submission after the deadline', async () => {
    const deadline = new Date(Date.now() + 8000).toISOString();
    const created = await rpc('save_internship', internshipPayload({
      p_title: `Deadline Race ${suffix}`,
      p_work_mode: 'remote',
      p_location_city: null,
      p_rules: { all: [] },
      p_skill_slugs: [],
      p_application_deadline: deadline,
    }), recruiter1.token);
    raceInternship = await rpc('publish_internship', { p_internship_id: created.id }, recruiter1.token);

    const deadlineMs = new Date(deadline).getTime();
    const waitMs = deadlineMs - Date.now() - 200;
    if (waitMs > 0) await sleep(waitMs);

    const attempts = await Promise.all([
      rpc('apply_to_internship', { p_internship_id: raceInternship.id, p_idempotency_key: randomUUID() }, studentB.token)
        .then((value) => ({ ok: true, value })).catch((error) => ({ ok: false, error })),
      rpc('apply_to_internship', { p_internship_id: raceInternship.id, p_idempotency_key: randomUUID() }, studentC.token)
        .then((value) => ({ ok: true, value })).catch((error) => ({ ok: false, error })),
    ]);

    for (const attempt of attempts) {
      if (attempt.ok) {
        assert(new Date(attempt.value.application.submitted_at).getTime() <= deadlineMs + 1, 'successful submission must be timestamped before the deadline');
      } else {
        assert(attempt.error instanceof ApiError && attempt.error.apiMessage === 'deadline_passed', `unexpected race error: ${attempt.error.message}`);
      }
    }
    for (const student of [studentB, studentC]) {
      const apps = await rpc('list_my_applications', {}, student.token);
      for (const app of apps.filter((item) => item.internship_id === raceInternship.id)) {
        assert(new Date(app.submitted_at).getTime() <= deadlineMs + 1, 'persisted submission must be before the deadline');
      }
    }

    const late = await sleep(Math.max(0, deadlineMs - Date.now()) + 300).then(() =>
      rpc('apply_to_internship', { p_internship_id: raceInternship.id, p_idempotency_key: randomUUID() }, studentD.token)
        .then(() => null).catch((error) => error));
    assert(late instanceof ApiError && late.apiMessage === 'deadline_passed', `late apply should fail with deadline_passed, got ${late?.message || 'success'}`);

    const afterDeadline = await rpc('search_internships', { p_q: `Deadline Race ${suffix}` }, studentD.token);
    assert(afterDeadline.total === 0, 'expired posting leaves the feed immediately');
    const expiredView = await rpc('get_internship', { p_internship_id: raceInternship.id }, studentD.token);
    assert(expiredView.is_open === false && expiredView.status === 'published', 'expired posting stays viewable but is marked not open');
  });

  await test('concurrent duplicate apply: two keys at once create exactly one application', async () => {
    const created = await rpc('save_internship', internshipPayload({
      p_title: `Concurrent Apply ${suffix}`,
      p_work_mode: 'remote',
      p_location_city: null,
      p_rules: { all: [] },
      p_skill_slugs: [],
      p_application_deadline: new Date(Date.now() + 15 * 60_000).toISOString(),
    }), recruiter1.token);
    const internship = await rpc('publish_internship', { p_internship_id: created.id }, recruiter1.token);

    const outcomes = await Promise.all([
      rpc('apply_to_internship', { p_internship_id: internship.id, p_idempotency_key: randomUUID() }, studentB.token)
        .then((value) => ({ ok: true, value })).catch((error) => ({ ok: false, error })),
      rpc('apply_to_internship', { p_internship_id: internship.id, p_idempotency_key: randomUUID() }, studentB.token)
        .then((value) => ({ ok: true, value })).catch((error) => ({ ok: false, error })),
    ]);
    const successes = outcomes.filter((o) => o.ok);
    const failures = outcomes.filter((o) => !o.ok);
    assert(successes.length === 1, `exactly one concurrent apply should succeed, got ${successes.length}`);
    assert(failures.length === 1 && failures[0].error instanceof ApiError && failures[0].error.apiMessage === 'already_applied', 'the other must fail with already_applied');
    const rows = await rest(`/applications?select=id&internship_id=eq.${internship.id}&student_id=eq.${studentB.id}`, { token: serviceRoleKey });
    assert(rows.length === 1, 'exactly one application row exists after the race');
  });

  await test('admin dashboard: forbidden to non-admins and aggregates real counts for admins', async () => {
    await expectApiError(() => rpc('get_admin_dashboard', {}, studentA.token), 'forbidden');
    const dashboard = await rpc('get_admin_dashboard', {}, admin.token);
    assert(dashboard.counts.students >= 4, 'student count includes fixtures');
    assert(dashboard.counts.recruiters >= 2, 'recruiter count includes both companies');
    assert(dashboard.counts.companies >= 2, 'company count includes both companies');
    assert(dashboard.counts.applications >= 4, 'application count includes submitted applications');
    assert(Array.isArray(dashboard.recent_companies) && dashboard.recent_companies.length >= 2, 'recent companies listed');
    assert(Array.isArray(dashboard.recent_internships) && dashboard.recent_internships.length >= 1, 'recent internships listed');
  });

  await test('auth sessions: rotated refresh tokens work and sign-out revokes the session', async () => {
    const original = await signIn(studentD.email, password);
    const refreshed = await request(`${url}/auth/v1/token`, '?grant_type=refresh_token', {
      method: 'POST',
      body: { refresh_token: original.refresh_token },
      label: 'refresh rotation',
    });
    assert(refreshed.ok && refreshed.payload.refresh_token !== original.refresh_token, 'refresh rotates the refresh token');

    const rotatedAgain = await request(`${url}/auth/v1/token`, '?grant_type=refresh_token', {
      method: 'POST',
      body: { refresh_token: refreshed.payload.refresh_token },
      label: 'use rotated refresh token',
    });
    assert(rotatedAgain.ok, 'the rotated refresh token is accepted');

    const logout = await request(`${url}/auth/v1`, '/logout?scope=global', {
      method: 'POST',
      token: rotatedAgain.payload.access_token,
      label: 'global sign out',
    });
    assert(logout.ok, `sign-out should succeed, got HTTP ${logout.status}`);

    for (const token of [refreshed.payload.refresh_token, rotatedAgain.payload.refresh_token]) {
      const replay = await request(`${url}/auth/v1/token`, '?grant_type=refresh_token', {
        method: 'POST',
        body: { refresh_token: token },
        label: 'refresh after sign-out',
      });
      assert(!replay.ok, `refresh tokens must be revoked by sign-out, got HTTP ${replay.status}`);
    }
  });
} finally {
  await cleanup();
}

const failed = results.filter((result) => !result.ok);
console.log(`\nE2E: ${results.length - failed.length} passed, ${failed.length} failed`);
if (failed.length > 0) {
  for (const failure of failed) console.error(`- ${failure.name}: ${failure.error}`);
  process.exitCode = 1;
}
