#!/usr/bin/env node
import { randomUUID } from 'node:crypto';
import { chmod, mkdir, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { loadSupabaseEnv } from './lib/supabase.mjs';

// Live, disposable dev fixtures. Never run against a production project.
const root = fileURLToPath(new URL('../', import.meta.url));
process.chdir(root);
const fixturePath = '.tmp/walkthrough-fixtures.json';
const resultPath = '.tmp/walkthrough-results.json';
const flags = new Set(process.argv.slice(2));
const cleanupOnly = flags.has('--cleanup');
const keep = flags.has('--keep-fixtures');
const results = [];
let environment;
let fixtures;
const sessions = new Map();
const startedAt = new Date();
const day = 86_400_000;
const future = (days) => new Date(startedAt.getTime() + days * day).toISOString();
const date = (days = 0) => future(days).slice(0, 10);
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

class ApiError extends Error {
  constructor(status, payload) {
    super('Remote operation failed');
    this.status = status;
    this.code = typeof payload?.code === 'string' ? payload.code : 'remote_error';
    // Keep raw response bodies, tokens, email addresses and SQL details out of reports.
    this.reason = /^[a-z][a-z0-9_]{1,70}$/.test(payload?.message ?? '') ? payload.message : 'remote_error';
  }
}
class OutcomeError extends Error {
  constructor(message, recorded = false) {
    super(message);
    this.recorded = recorded;
  }
}
class DependencyError extends Error {}

function record(caseName, expected, actual, pass, status = pass ? 'passed' : 'failed') {
  results.push({ case: caseName, expected, actual: actual === undefined ? null : actual, pass, status });
  console.log(`${pass === true ? 'PASS' : pass === false ? 'FAIL' : status.toUpperCase()} ${caseName}`);
}
function check(caseName, actual, expected) {
  const pass = JSON.stringify(actual) === JSON.stringify(expected);
  record(caseName, expected, actual, pass);
  if (!pass) throw new OutcomeError('Outcome did not match', true);
}
function requireValue(value) {
  if (value === undefined || value === null) throw new DependencyError('Prerequisite did not complete');
  return value;
}
function user(role) {
  return requireValue(fixtures.users.find((item) => item.role === role));
}
function token(role) {
  return requireValue(sessions.get(role));
}
function items(value) {
  if (Array.isArray(value)) return value;
  if (Array.isArray(value?.items)) return value.items;
  throw new OutcomeError('Expected an item collection');
}
async function step(label, action) {
  try {
    await action();
  } catch (error) {
    if (!(error instanceof OutcomeError)) {
      const actual = error instanceof ApiError
        ? { httpStatus: error.status, code: error.code, reason: error.reason }
        : { error: error instanceof DependencyError ? 'prerequisite_failed' : 'operation_failed' };
      record(label, 'feature completes with asserted outcomes', actual, false,
        error instanceof DependencyError ? 'blocked' : 'failed');
    } else if (!error.recorded) {
      record(label, 'valid response contract', 'unexpected_response_shape', false);
    }
  }
}
async function privateJson(path, value) {
  await mkdir('.tmp', { recursive: true });
  const temporary = `${path}.writing`;
  await writeFile(temporary, `${JSON.stringify(value, null, 2)}\n`, { mode: 0o600 });
  await chmod(temporary, 0o600);
  await rename(temporary, path);
}
async function journal() {
  await privateJson(fixturePath, fixtures);
}
async function optionalJson(path) {
  try {
    return JSON.parse(await readFile(path, 'utf8'));
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}
async function request(path, { method = 'GET', token: accessToken, body, headers = {} } = {}) {
  const response = await fetch(`${environment.url}${path}`, {
    method,
    signal: AbortSignal.timeout(30_000),
    headers: {
      apikey: environment.anonKey,
      Authorization: `Bearer ${accessToken || environment.anonKey}`,
      ...(body !== undefined && !(body instanceof Uint8Array) ? { 'Content-Type': 'application/json' } : {}),
      ...headers,
    },
    body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body),
  });
  const text = await response.text();
  let payload = text;
  try { payload = text ? JSON.parse(text) : null; } catch { /* HTML and Storage responses are not JSON. */ }
  return { ok: response.ok, status: response.status, payload };
}
async function api(path, options) {
  const response = await request(path, options);
  if (!response.ok) throw new ApiError(response.status, response.payload);
  return response.payload;
}
const rest = (path, options) => api(`/rest/v1/${path}`, options);
const service = (path, options = {}) => rest(path, { ...options, token: environment.serviceRoleKey });
async function rpc(name, args = {}, role) {
  // These real RPCs expire *all* overdue offers. Refuse to trigger mutations of
  // another run's rows; never invoke the global outbox worker for the same reason.
  if (['send_offer', 'respond_to_offer', 'list_my_offers', 'get_application_offer'].includes(name)) {
    const overdue = await service(`offers?select=id,student_id&status=eq.sent&response_deadline=lte.${encodeURIComponent(new Date().toISOString())}`);
    if (overdue.some((row) => !fixtures.users.some((entry) => entry.id === row.student_id))) {
      throw new DependencyError('Unrelated overdue offers require owner action');
    }
  }
  return rest(`rpc/${name}`, { method: 'POST', body: args, token: role ? token(role) : undefined });
}
async function expectError(label, action, reason) {
  try {
    await action();
  } catch (error) {
    if (!(error instanceof ApiError)) throw error;
    check(label, error.reason, reason);
    return;
  }
  check(label, 'operation_succeeded', reason);
}
async function remember(collection, row) {
  fixtures[collection].push(row.id);
  await journal();
  return row;
}
async function createUser(role, name) {
  const email = `${fixtures.runTag}.${role}@example.com`;
  const password = `Wt-${randomUUID()}-Aa1!`;
  // Persist the unique email before creating Auth data, so cleanup can recover
  // the profile ID even when the create response is lost after server commit.
  fixtures.pendingUsers.push({ role, email, password });
  await journal();
  const response = await api('/auth/v1/admin/users', {
    method: 'POST', token: environment.serviceRoleKey,
    body: { email, password, email_confirm: true, user_metadata: { full_name: name } },
  });
  const entry = { role, id: response.id, email, password };
  fixtures.users.push(entry);
  fixtures.pendingUsers = fixtures.pendingUsers.filter((entry) => entry.email !== email);
  await journal();
  const session = await api('/auth/v1/token?grant_type=password', { method: 'POST', body: { email, password } });
  sessions.set(role, session.access_token);
  check(`auth/${role}/password-session`, session.user?.id === entry.id && Boolean(session.access_token), true);
  return entry;
}
function pdfBytes(text) {
  // A real one-page PDF so private signed links can be opened in the browser.
  const stream = `BT /F1 16 Tf 50 750 Td (${text.replace(/[()\\]/g, '')}) Tj ET`;
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    `<< /Length ${Buffer.byteLength(stream)} >>\nstream\n${stream}\nendstream`,
  ];
  let document = '%PDF-1.4\n';
  const offsets = [0];
  for (const [index, object] of objects.entries()) {
    offsets.push(Buffer.byteLength(document));
    document += `${index + 1} 0 obj\n${object}\nendobj\n`;
  }
  const xref = Buffer.byteLength(document);
  document += `xref\n0 6\n0000000000 65535 f \n${offsets.slice(1).map((offset) => `${String(offset).padStart(10, '0')} 00000 n \n`).join('')}trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
  return new Uint8Array(Buffer.from(document));
}
async function upload(role, bucket, filename) {
  const path = `${user(role).id}/${fixtures.runTag}-${filename}`;
  fixtures.storage.push({ bucket, path });
  await journal();
  const bytes = pdfBytes(`InternTrack walkthrough ${bucket}`);
  await api(`/storage/v1/object/${bucket}/${path}`, {
    method: 'POST', token: token(role), body: bytes,
    headers: { 'Content-Type': 'application/pdf', 'x-upsert': 'true' },
  });
  return { path, bytes: bytes.length };
}
async function signedFile(role, bucket, path) {
  const signed = await api(`/storage/v1/object/sign/${bucket}/${path}`, {
    method: 'POST', token: token(role), body: { expiresIn: 300 },
  });
  const signedPath = requireValue(signed.signedURL ?? signed.signedUrl);
  const response = await fetch(new URL(signedPath.startsWith('/object/') ? `/storage/v1${signedPath}` : signedPath, environment.url), {
    signal: AbortSignal.timeout(30_000),
  });
  const body = await response.text();
  check(`storage/${role}/${bucket}/signed-download`, response.ok && body.startsWith('%PDF-1.4'), true);
}
async function profile(role) {
  const headline = 'Software engineering student';
  const saved = await rpc('save_student_profile', { p_headline: headline, p_location: 'Pune', p_phone: '+91 98765 43210' }, role);
  check(`profile/${role}/save`, saved.headline, headline);
  const education = await rpc('save_education', {
    p_institution: `Walkthrough Institute ${fixtures.runTag}`, p_degree: 'B.Tech', p_field_of_study: 'Computer Science',
    p_start_year: startedAt.getUTCFullYear() - 3, p_end_year: startedAt.getUTCFullYear() + 1, p_cgpa: 8.5,
  }, role);
  fixtures.educations[role] = education.id;
  await journal();
  const catalog = await rest('skills?select=id,slug,name&slug=in.(flutter,dart,git)', { token: token(role) });
  check(`profile/${role}/reference-skills`, catalog.length, 3);
  await rpc('set_student_skills', { p_skill_ids: catalog.map((skill) => skill.id) }, role);
  const resume = await upload(role, 'resumes', 'resume.pdf');
  await rpc('set_student_resume', { p_path: resume.path, p_filename: 'resume.pdf', p_size_bytes: resume.bytes }, role);
  const proof = await upload(role, 'proofs', 'education.pdf');
  const pending = await rpc('submit_education_proof', {
    p_education_id: education.id, p_path: proof.path, p_filename: 'education.pdf', p_size_bytes: proof.bytes,
  }, role);
  check(`profile/${role}/proof-pending`, pending.verification_status, 'pending');
  const bundle = await rpc('get_my_student_profile', {}, role);
  check(`profile/${role}/readback`, {
    headline: bundle.profile?.headline,
    resume: bundle.profile?.resume_path === resume.path,
    education: bundle.educations?.some((row) => row.id === education.id),
    skills: bundle.skills?.map((row) => row.slug).sort(),
  }, { headline, resume: true, education: true, skills: ['dart', 'flutter', 'git'] });
  await signedFile(role, 'resumes', resume.path);
  await signedFile('admin', 'proofs', proof.path);
  const denied = await request(`/storage/v1/object/authenticated/proofs/${proof.path}`, { token: token(role === 'student' ? 'student-reapply' : 'student') });
  check(`privacy/${role}/other-student-proof-denied`, !denied.ok, true);
}
function postingPayload(label, overrides = {}) {
  return {
    p_title: `${label} ${fixtures.runTag}`, p_description: 'Build thoughtful Flutter experiences with mentoring, code review and practical product work.',
    p_responsibilities: 'Deliver accessible screens and explain implementation trade-offs.',
    p_work_mode: 'remote', p_commitment: 'full_time', p_location_city: 'Pune', p_duration_weeks: 8,
    p_stipend_amount_paise: 2500000, p_stipend_period: 'month', p_openings: 5,
    p_application_deadline: future(30), p_start_date: date(7),
    p_rules: { all: [
      { fact: 'education.verified', op: 'eq', value: true, label: 'Verified education', requirement: 'An approved education proof' },
      { fact: 'skills', op: 'contains_all', value: ['flutter', 'dart'], label: 'Skills', requirement: 'Flutter and Dart' },
      { fact: 'profile.has_resume', op: 'eq', value: true, label: 'Resume', requirement: 'A private PDF resume' },
    ] },
    p_skill_slugs: ['flutter', 'dart', 'git'], ...overrides,
  };
}
async function createPosting(key, label) {
  const row = await rpc('save_internship', postingPayload(label), 'recruiter');
  fixtures.postings[key] = row.id;
  await journal();
  check(`postings/${key}/draft`, row.status, 'draft');
  const published = await rpc('publish_internship', { p_internship_id: row.id }, 'recruiter');
  check(`postings/${key}/published`, published.status, 'published');
  return row.id;
}
async function application(role, postingKey, key) {
  const response = await rpc('apply_to_internship', {
    p_internship_id: requireValue(fixtures.postings[postingKey]), p_idempotency_key: randomUUID(), p_note: 'Isolated live walkthrough application.',
  }, role);
  fixtures.applications[key] = response.application.id;
  await journal();
  check(`applications/${key}/submitted`, response.application.status, 'submitted');
  return response.application;
}
async function changeStatus(id, status) {
  const current = await rpc('get_applicant_detail', { p_application_id: id }, 'recruiter');
  const updated = await rpc('update_application_status', {
    p_application_id: id, p_to_status: status, p_expected_version: current.version, p_note: 'Walkthrough reviewed candidate.',
  }, 'recruiter');
  check(`applications/status/${status}`, updated.status, status);
  return updated;
}
function assessmentPayload(status, id = null) {
  return {
    p_assessment_id: id, p_title: `Flutter foundations ${fixtures.runTag}`,
    p_description: 'A server-scored single and multi-choice walkthrough.', p_instructions: 'Choose the best answers, then submit.',
    p_duration_minutes: 15, p_pass_percent: 60, p_max_attempts: 2, p_starts_at: null, p_ends_at: null, p_status: status,
  };
}
async function takeAssessment(role, correct) {
  const session = await rpc('start_assessment_attempt', { p_assessment_id: requireValue(fixtures.assessments[0]) }, role);
  const attemptId = session.attempt.id;
  fixtures.attempts[role] = attemptId;
  await journal();
  check(`assessments/${role}/answers-not-leaked`, session.questions.every((row) => !('correct_keys' in row)), true);
  for (const question of session.questions) {
    const keys = correct ? (question.kind === 'multi' ? ['a', 'c'] : ['a']) : ['b'];
    const saved = await rpc('save_attempt_answer', { p_attempt_id: attemptId, p_question_id: question.id, p_selected_keys: keys }, role);
    check(`assessments/${role}/autosave/${question.position}`, saved.selected_keys, keys);
  }
  const resumed = await rpc('start_assessment_attempt', { p_assessment_id: fixtures.assessments[0] }, role);
  check(`assessments/${role}/resume`, resumed.attempt.id === attemptId && Object.keys(resumed.answers).length === 2, true);
  const result = await rpc('submit_assessment_attempt', { p_attempt_id: attemptId }, role);
  check(`assessments/${role}/server-score`, {
    status: result.attempt.status, score: Number(result.attempt.score), max: Number(result.attempt.max_score),
    percent: Number(result.attempt.percent), passed: result.attempt.passed,
  }, { status: 'submitted', score: correct ? 5 : 0, max: 5, percent: correct ? 100 : 0, passed: correct });
  const readback = await rpc('get_attempt_result', { p_attempt_id: attemptId }, role);
  check(`assessments/${role}/result-review`, readback.questions.every((row) => row.is_correct === correct) && readback.attempt.id === attemptId, true);
}

async function simulate() {
  for (const [role, name] of [
    ['student', 'Asha Walkthrough'], ['student-reapply', 'Dev Walkthrough'],
    ['recruiter', 'Riya Walkthrough'], ['admin', 'Aditi Walkthrough'],
  ]) {
    await step(`auth/${role}`, async () => {
      await createUser(role, name);
      if (role === 'admin') {
        await service(`profiles?id=eq.${user(role).id}`, { method: 'PATCH', body: { role: 'admin' } });
      }
      const bootstrap = await rpc('get_bootstrap', {}, role);
      check(`auth/${role}/bootstrap-role`, bootstrap.profile.role, role === 'admin' ? 'admin' : 'student');
    });
  }
  await step('auth/refresh', async () => {
    const entry = user('student');
    const signed = await api('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: entry.email, password: entry.password } });
    const refreshed = await api('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: signed.refresh_token } });
    sessions.set('student', refreshed.access_token);
    check('auth/refresh/identity', refreshed.user?.id === entry.id && Boolean(refreshed.access_token), true);
  });
  for (const role of ['student', 'student-reapply']) await step(`profile/${role}`, () => profile(role));
  await step('profile/education-edit-delete', async () => {
    const education = await rpc('save_education', {
      p_institution: 'Temporary Walkthrough College', p_degree: 'Diploma', p_field_of_study: 'Computing',
      p_start_year: startedAt.getUTCFullYear() - 5, p_end_year: startedAt.getUTCFullYear() - 4, p_cgpa: 7,
    }, 'student');
    const edited = await rpc('save_education', {
      p_education_id: education.id, p_institution: 'Temporary Walkthrough College', p_degree: 'Diploma',
      p_field_of_study: 'Software', p_start_year: education.start_year, p_end_year: education.end_year, p_cgpa: 8,
    }, 'student');
    check('profile/education-edited', edited.field_of_study, 'Software');
    await rpc('delete_education', { p_education_id: education.id }, 'student');
    const bundle = await rpc('get_my_student_profile', {}, 'student');
    check('profile/education-deleted', bundle.educations.some((row) => row.id === education.id), false);
  });
  await step('company/setup', async () => {
    const company = await rpc('create_company', {
      p_name: `Northstar Studio ${fixtures.runTag}`, p_website: 'https://example.com', p_sector: 'Technology',
      p_size: '11-50', p_about: 'An isolated employer created for the complete product walkthrough.', p_location: 'Pune',
    }, 'recruiter');
    await remember('companies', company);
    const updated = await rpc('update_company_profile', {
      p_name: company.name, p_website: 'https://example.com', p_sector: 'Software', p_size: '11-50',
      p_about: 'Mentored engineering internships with clear expectations and private candidate records.', p_location: 'Pune',
    }, 'recruiter');
    check('company/profile-updated', updated.sector, 'Software');
    const bootstrap = await rpc('get_bootstrap', {}, 'recruiter');
    check('company/recruiter-role-and-membership', bootstrap.profile.role === 'recruiter' && bootstrap.company?.id === company.id, true);
    const pending = await rpc('request_company_verification', {}, 'recruiter');
    check('company/verification-pending', pending.verification_status, 'pending');
  });
  await step('trust/review-queue', async () => {
    const queue = await rpc('list_pending_verifications', {}, 'admin');
    check('trust/queue-fixtures', {
      students: ['student', 'student-reapply'].every((role) => queue.educations.some((row) => row.id === fixtures.educations[role])),
      company: queue.companies.some((row) => row.id === requireValue(fixtures.companies[0])),
    }, { students: true, company: true });
  });
  for (const role of ['student', 'student-reapply']) {
    await step(`trust/${role}/approval`, async () => {
      const educationId = requireValue(fixtures.educations[role]);
      if (role === 'student-reapply') {
        const rejected = await rpc('review_education_proof', { p_education_id: educationId, p_approve: false, p_note: 'Please submit a clearer document.' }, 'admin');
        check('trust/proof-rejection', rejected.verification_status, 'rejected');
        const bundle = await rpc('get_my_student_profile', {}, role);
        const education = bundle.educations.find((row) => row.id === educationId);
        await rpc('submit_education_proof', { p_education_id: educationId, p_path: education.proof_path, p_filename: education.proof_filename, p_size_bytes: education.proof_size_bytes }, role);
      }
      const approved = await rpc('review_education_proof', { p_education_id: educationId, p_approve: true, p_note: 'Walkthrough proof reviewed.' }, 'admin');
      check(`trust/${role}/verified`, approved.verification_status, 'verified');
    });
  }
  await step('trust/company-approval', async () => {
    const approved = await rpc('review_company_verification', { p_company_id: requireValue(fixtures.companies[0]), p_approve: true, p_note: 'Walkthrough employer reviewed.' }, 'admin');
    check('trust/company-verified', approved.verification_status, 'verified');
  });
  for (const [key, title] of [['main', 'Product engineering intern'], ['reapply', 'Mobile engineering intern'], ['decline', 'Platform engineering intern']]) {
    await step(`postings/${key}`, () => createPosting(key, title));
  }
  await step('postings/edit-close-reopen', async () => {
    const id = requireValue(fixtures.postings.reapply);
    const edited = await rpc('save_internship', postingPayload('Mobile engineering intern', { p_internship_id: id, p_openings: 6 }), 'recruiter');
    check('postings/edit-openings', edited.openings, 6);
    check('postings/closed', (await rpc('close_internship', { p_internship_id: id }, 'recruiter')).status, 'closed');
    check('postings/reopened', (await rpc('reopen_internship', { p_internship_id: id }, 'recruiter')).status, 'published');
    const list = await rpc('list_recruiter_internships', {}, 'recruiter');
    check('postings/recruiter-list', Object.values(fixtures.postings).every((postingId) => items(list).some((row) => row.id === postingId)), true);
  });
  await step('discovery/search-save-eligibility', async () => {
    const id = requireValue(fixtures.postings.main);
    const found = await rpc('search_internships', { p_q: fixtures.runTag, p_city: 'Pune', p_work_mode: 'remote', p_commitment: 'full_time', p_min_stipend_paise: 1000000, p_skill: 'flutter', p_limit: 50, p_offset: 0 }, 'student');
    check('discovery/filtered-search', items(found).some((row) => row.id === id), true);
    const saveRequest = {
      method: 'POST', token: token('student'), headers: { Prefer: 'resolution=ignore-duplicates,return=minimal' }, body: { student_id: user('student').id, internship_id: id },
    };
    await rest('saved_internships?on_conflict=student_id,internship_id', saveRequest);
    await rest('saved_internships?on_conflict=student_id,internship_id', saveRequest);
    const savedRows = await rest(`saved_internships?select=internship_id&student_id=eq.${user('student').id}&internship_id=eq.${id}`, { token: token('student') });
    check('discovery/duplicate-save-idempotent', items(savedRows).map((row) => row.internship_id), [id]);
    const saved = await rpc('search_internships', { p_q: fixtures.runTag, p_saved_only: true }, 'student');
    check('discovery/saved-search', items(saved).map((row) => row.id), [id]);
    await rest(`saved_internships?student_id=eq.${user('student').id}&internship_id=eq.${id}`, { method: 'DELETE', token: token('student') });
    check('discovery/unsaved', items(await rpc('search_internships', { p_q: fixtures.runTag, p_saved_only: true }, 'student')).length, 0);
    const receipt = await rpc('check_eligibility', { p_internship_id: id }, 'student');
    check('eligibility/verified-education-and-resume', receipt.eligible, true);
    check('eligibility/verified-fact', receipt.criteria.some((criterion) => criterion.fact === 'education.verified' && criterion.passed), true);
    const detail = await rpc('get_internship', { p_internship_id: id }, 'student');
    check('discovery/detail-contract', detail.id === id && detail.is_open && detail.company?.verification_status === 'verified', true);
  });
  await step('moderation/report-resolve', async () => {
    const report = await rpc('report_internship', { p_internship_id: requireValue(fixtures.postings.main), p_reason: 'misleading', p_details: 'Isolated demonstration report; no real employer is implicated.' }, 'student-reapply');
    fixtures.reports.push(report.report_id);
    await journal();
    check('moderation/report-open', report.status, 'open');
    const queue = await rpc('list_pending_verifications', {}, 'admin');
    check('moderation/report-in-admin-queue', queue.reports.some((row) => row.id === report.report_id), true);
    const resolved = await rpc('resolve_report', { p_report_id: report.report_id, p_status: 'dismissed', p_note: 'Simulation report reviewed and dismissed.' }, 'admin');
    check('moderation/report-dismissed', resolved.status, 'dismissed');
  });
  await step('moderation/pause-remove-restore', async () => {
    const id = requireValue(fixtures.postings.main);
    try {
      check('moderation/paused', (await rpc('moderate_internship', { p_internship_id: id, p_action: 'pause', p_reason: 'Simulation pause.' }, 'admin')).moderation_state, 'paused');
      const search = await rpc('search_internships', { p_q: fixtures.runTag }, 'student');
      check('moderation/paused-hidden', items(search).some((row) => row.id === id), false);
      check('moderation/removed', (await rpc('moderate_internship', { p_internship_id: id, p_action: 'remove', p_reason: 'Simulation removal and restoration.' }, 'admin')).moderation_state, 'removed');
    } finally {
      const restored = await rpc('moderate_internship', { p_internship_id: id, p_action: 'restore', p_reason: 'Simulation complete.' }, 'admin');
      check('moderation/restored', { status: restored.status, moderation: restored.moderation_state }, { status: 'published', moderation: 'active' });
    }
  });
  await step('applications/main', () => application('student', 'main', 'main'));
  await step('applications/withdraw-reapply', async () => {
    const first = await application('student-reapply', 'reapply', 'withdrawn');
    const withdrawn = await rpc('withdraw_application', { p_application_id: first.id, p_expected_version: first.version }, 'student-reapply');
    check('applications/withdrawn', withdrawn.status, 'withdrawn');
    const second = await application('student-reapply', 'reapply', 'reapply');
    check('applications/reapply-new-record', second.id !== first.id, true);
    const history = items(await rpc('list_my_applications', {}, 'student-reapply'));
    check('applications/withdraw-reapply-history', {
      withdrawn: history.some((row) => row.id === first.id && row.status === 'withdrawn' && row.history.some((entry) => entry.to_status === 'withdrawn')),
      active: history.filter((row) => row.internship_id === fixtures.postings.reapply && row.status !== 'withdrawn').length,
    }, { withdrawn: true, active: 1 });
  });
  await step('assessments/authoring', async () => {
    const assessment = await rpc('admin_save_assessment', assessmentPayload('draft'), 'admin');
    await remember('assessments', assessment);
    const questions = [
      { p_position: 1, p_prompt: 'Which language powers Flutter?', p_kind: 'single', p_marks: 2, p_options: [{ key: 'a', text: 'Dart' }, { key: 'b', text: 'SQL' }], p_correct_keys: ['a'], p_explanation: 'Flutter applications are written in Dart.' },
      { p_position: 2, p_prompt: 'Which practices improve delivery?', p_kind: 'multi', p_marks: 3, p_options: [{ key: 'a', text: 'Review changes' }, { key: 'b', text: 'Ignore errors' }, { key: 'c', text: 'Test outcomes' }], p_correct_keys: ['a', 'c'], p_explanation: 'Review and outcome checks improve reliability.' },
    ];
    const temporary = await rpc('admin_save_question', { p_assessment_id: assessment.id, p_position: 3, p_prompt: 'Temporary question', p_kind: 'single', p_marks: 1, p_options: [{ key: 'a', text: 'Yes' }, { key: 'b', text: 'No' }], p_correct_keys: ['a'] }, 'admin');
    check('assessments/delete-draft-question', (await rpc('admin_delete_question', { p_question_id: temporary.id }, 'admin')).deleted, true);
    for (const question of questions) await rpc('admin_save_question', { p_assessment_id: assessment.id, ...question }, 'admin');
    const detail = await rpc('admin_get_assessment', { p_assessment_id: assessment.id }, 'admin');
    check('assessments/authoring-readback', { questions: detail.questions.length, marks: detail.questions.reduce((sum, row) => sum + Number(row.marks), 0) }, { questions: 2, marks: 5 });
    const published = await rpc('admin_save_assessment', assessmentPayload('published', assessment.id), 'admin');
    check('assessments/published', published.status, 'published');
    check('assessments/admin-list', items(await rpc('admin_list_assessments', {}, 'admin')).some((row) => row.id === assessment.id), true);
    check('assessments/student-list', items(await rpc('list_assessments', {}, 'student')).some((row) => row.id === assessment.id && row.availability === 'open'), true);
    check('assessments/recruiter-catalog', items(await rpc('list_assessment_catalog', {}, 'recruiter')).some((row) => row.id === assessment.id), true);
    const linked = await rpc('set_internship_assessment', { p_internship_id: requireValue(fixtures.postings.main), p_assessment_id: assessment.id }, 'recruiter');
    check('assessments/attached-to-posting', linked.assessment_id, assessment.id);
  });
  await step('assessments/passing-attempt', () => takeAssessment('student', true));
  await step('assessments/failing-attempt', () => takeAssessment('student-reapply', false));
  await step('assessments/ranking-and-recruiter-results', async () => {
    const id = requireValue(fixtures.assessments[0]);
    const leaderboard = await rpc('get_assessment_leaderboard', { p_assessment_id: id }, 'student');
    check('assessments/leaderboard', { available: leaderboard.available, mine: Number(leaderboard.me?.rank), percents: leaderboard.items.map((row) => Number(row.percent)) }, { available: true, mine: 1, percents: [100, 0] });
    const attempts = await rpc('admin_list_assessment_attempts', { p_assessment_id: id, p_limit: 50, p_offset: 0 }, 'admin');
    check('assessments/admin-attempts', Number(attempts.total), 2);
    const scores = await rpc('get_applicant_test_scores', { p_application_id: requireValue(fixtures.applications.main) }, 'recruiter');
    check('assessments/applicant-score', items(scores).some((row) => row.assessment_id === id && Number(row.best_percent) === 100 && row.passed && row.attached_to_internship), true);
    const detail = await rpc('admin_get_assessment', { p_assessment_id: id }, 'admin');
    await expectError('assessments/questions-locked-after-attempt', () => rpc('admin_delete_question', { p_question_id: detail.questions[0].id }, 'admin'), 'assessment_locked');
  });
  await step('interviews/mock-slots-book-cancel-feedback', async () => {
    const slot = await rpc('admin_create_interview_slot', { p_interviewer_name: 'Morgan Mentor', p_interviewer_title: 'Engineering mentor', p_starts_at: future(3), p_duration_minutes: 30, p_notes: 'Walkthrough mock practice.' }, 'admin');
    await remember('slots', slot);
    check('interviews/mock-open-slot', items(await rpc('list_open_interview_slots', {}, 'student-reapply')).some((row) => row.id === slot.id), true);
    const booked = await rpc('book_interview_slot', { p_slot_id: slot.id }, 'student-reapply');
    check('interviews/mock-booked', { kind: booked.kind, status: booked.status, room: Boolean(booked.meeting_room) }, { kind: 'mock', status: 'scheduled', room: true });
    check('interviews/mock-booked-admin-view', items(await rpc('admin_list_interview_slots', {}, 'admin')).some((row) => row.id === slot.id && row.status === 'booked' && row.interview_id === booked.id), true);
    check('interviews/mock-cancelled', (await rpc('cancel_interview', { p_interview_id: booked.id }, 'student-reapply')).status, 'cancelled');
    check('interviews/mock-slot-reopened', items(await rpc('list_open_interview_slots', {}, 'student-reapply')).some((row) => row.id === slot.id), true);
    const rebooked = await rpc('book_interview_slot', { p_slot_id: slot.id }, 'student-reapply');
    const completed = await rpc('complete_interview', { p_interview_id: rebooked.id, p_status: 'completed', p_rating: 4, p_strengths: 'Clear technical reasoning.', p_improvements: 'Use more concrete examples.', p_final_score: 80, p_recommendation: 'hold' }, 'admin');
    check('interviews/mock-feedback', { status: completed.status, rating: completed.feedback?.rating }, { status: 'completed', rating: 4 });
    const view = await rpc('get_interview', { p_interview_id: rebooked.id }, 'student-reapply');
    check('interviews/mock-student-feedback', view.feedback?.strengths, 'Clear technical reasoning.');
    const spare = await rpc('admin_create_interview_slot', { p_interviewer_name: 'Casey Mentor', p_starts_at: future(5), p_duration_minutes: 30 }, 'admin');
    await remember('slots', spare);
    check('interviews/admin-slot-cancelled', (await rpc('admin_cancel_interview_slot', { p_slot_id: spare.id }, 'admin')).status, 'cancelled');
    const open = await rpc('admin_create_interview_slot', { p_interviewer_name: 'Taylor Mentor', p_interviewer_title: 'Product engineer', p_starts_at: future(6), p_duration_minutes: 30 }, 'admin');
    await remember('slots', open);
    fixtures.browser.openMockSlot = open.id;
    await journal();
  });
  await step('interviews/recruitment-schedule-feedback', async () => {
    const id = requireValue(fixtures.applications.main);
    await changeStatus(id, 'under_review');
    await changeStatus(id, 'shortlisted');
    const schedule = () => rpc('schedule_recruitment_interview', { p_application_id: id, p_scheduled_at: future(2), p_duration_minutes: 45, p_interviewer_name: 'Riya Walkthrough' }, 'recruiter');
    const first = await schedule();
    check('interviews/recruitment-scheduled', first.application.status, 'interview_scheduled');
    check('interviews/recruitment-cancelled', (await rpc('cancel_interview', { p_interview_id: first.interview.id }, 'recruiter')).application_status, 'shortlisted');
    const second = await schedule();
    fixtures.browser.recruitmentInterview = second.interview.id;
    await journal();
    const completed = await rpc('complete_interview', { p_interview_id: second.interview.id, p_status: 'completed', p_rating: 5, p_strengths: 'Strong implementation and collaboration.', p_improvements: 'Keep developing architectural judgement.', p_final_score: 92, p_recommendation: 'select' }, 'recruiter');
    check('interviews/recruitment-selection', { status: completed.status, application: completed.application_status, recommendation: completed.feedback?.recommendation }, { status: 'completed', application: 'selected', recommendation: 'select' });
    const studentView = await rpc('get_interview', { p_interview_id: second.interview.id }, 'student');
    check('interviews/recruitment-student-feedback', Number(studentView.feedback?.final_score), 92);
    check('interviews/student-list', items(await rpc('list_my_interviews', {}, 'student')).some((row) => row.id === second.interview.id), true);
    check('interviews/recruiter-list', items(await rpc('list_my_interviews', {}, 'recruiter')).some((row) => row.id === second.interview.id), true);
  });
  await step('offers/accept-start-complete', async () => {
    const id = requireValue(fixtures.applications.main);
    // The RPC permits an offer starting today. Keep its response deadline within
    // today so completion can use honest, non-future dates without backdating rows.
    const responseDeadline = new Date(Math.min(Date.now() + 10 * 60_000, Date.parse(date(1)))).toISOString();
    fixtures.browser.simulatedDates = { postingPlannedStart: date(7), offerStart: date(), offerEnd: date(), actualStart: date(), actualCompletion: date(), responseDeadline };
    await journal();
    const sent = await rpc('send_offer', { p_application_id: id, p_details: 'Paid mentored engineering placement for this isolated live simulation.', p_start_date: date(), p_end_date: date(), p_response_deadline: responseDeadline }, 'recruiter');
    fixtures.offers.push(sent.offer.id);
    await journal();
    check('offers/sent', { offer: sent.offer.status, application: sent.application.status }, { offer: 'sent', application: 'offer_sent' });
    check('offers/student-list', items(await rpc('list_my_offers', {}, 'student')).some((row) => row.id === sent.offer.id), true);
    check('offers/recruiter-detail', (await rpc('get_application_offer', { p_application_id: id }, 'recruiter')).offer?.id === sent.offer.id, true);
    const accepted = await rpc('respond_to_offer', { p_offer_id: sent.offer.id, p_accept: true }, 'student');
    check('offers/accepted', { offer: accepted.offer.status, application: accepted.application.status }, { offer: 'accepted', application: 'offer_accepted' });
    check('offers/internship-started', (await rpc('confirm_internship_start', { p_application_id: id }, 'recruiter')).status, 'internship_active');
    const completed = await rpc('complete_internship', { p_application_id: id, p_start_date: date(), p_end_date: date() }, 'recruiter');
    await remember('certificates', completed.certificate);
    fixtures.browser.certificateToken = completed.certificate.verification_token;
    await journal();
    check('certificates/issued-on-completion', { application: completed.application.status, owner: completed.certificate.student_id === user('student').id, dates: completed.certificate.start_date === date() && completed.certificate.end_date === date() }, { application: 'completed', owner: true, dates: true });
  });
  await step('offers/decline', async () => {
    const applied = await application('student-reapply', 'decline', 'decline');
    await changeStatus(applied.id, 'shortlisted');
    const scheduled = await rpc('schedule_recruitment_interview', {
      p_application_id: applied.id, p_scheduled_at: future(4), p_duration_minutes: 30, p_interviewer_name: 'Riya Walkthrough',
    }, 'recruiter');
    const selected = await rpc('complete_interview', {
      p_interview_id: scheduled.interview.id, p_status: 'completed', p_rating: 4,
      p_strengths: 'Good foundations.', p_improvements: 'Build more project experience.', p_final_score: 82, p_recommendation: 'select',
    }, 'recruiter');
    check('offers/decline-candidate-selected', selected.application_status, 'selected');
    const sent = await rpc('send_offer', { p_application_id: applied.id, p_details: 'A separate optional placement for the decline-response simulation.', p_start_date: date(7), p_end_date: date(63), p_response_deadline: future(2) }, 'recruiter');
    fixtures.offers.push(sent.offer.id);
    await journal();
    const declined = await rpc('respond_to_offer', { p_offer_id: sent.offer.id, p_accept: false }, 'student-reapply');
    check('offers/declined', { offer: declined.offer.status, application: declined.application.status }, { offer: 'declined', application: 'offer_declined' });
  });
  await step('certificates/private-public-verify', async () => {
    const id = requireValue(fixtures.certificates[0]);
    const certificates = items(await rpc('list_my_certificates', {}, 'student'));
    const own = requireValue(certificates.find((row) => row.id === id));
    check('certificates/student-view', own.application_id === fixtures.applications.main, true);
    check('certificates/admin-view', items(await rpc('admin_list_certificates', { p_limit: 100, p_offset: 0 }, 'admin')).some((row) => row.id === id), true);
    const publicView = await rpc('get_public_certificate', { p_token: own.verification_token });
    check('certificates/public-valid', { found: publicView.found, valid: publicView.valid, revoked: publicView.revoked }, { found: true, valid: true, revoked: false });
    check('certificates/public-no-private-fields', ['student_id', 'application_id', 'student_email', 'email', 'resume_path'].some((key) => key in publicView), false);
    check('certificates/unknown-token', (await rpc('get_public_certificate', { p_token: randomUUID().replaceAll('-', '') })).found, false);
  });
  await step('external/verify-edge-function', async () => {
    const certificateToken = requireValue(fixtures.browser.certificateToken);
    const response = await request(`/functions/v1/verify?token=${certificateToken}`);
    if ([401, 403, 404].includes(response.status)) {
      record('external/verify-edge-function', 'deployed public HTML verification', { httpStatus: response.status, reason: 'not_deployed_or_public_access_not_configured' }, null, 'unavailable');
    } else if (response.ok && typeof response.payload === 'string' && response.payload.includes('Verification unavailable')) {
      record('external/verify-edge-function', 'configured public HTML verification', 'deployed_function_not_configured', null, 'unavailable');
    } else {
      check('external/verify-edge-valid-html', response.ok && typeof response.payload === 'string' && response.payload.includes('badge ok') && response.payload.includes('Valid'), true);
    }
  });
  await step('certificates/revoke', async () => {
    const revoked = await rpc('revoke_certificate', { p_certificate_id: requireValue(fixtures.certificates[0]), p_reason: 'Revoked only to demonstrate the simulation review workflow.' }, 'admin');
    check('certificates/revoked-record', Boolean(revoked.revoked_at), true);
    const view = await rpc('get_public_certificate', { p_token: requireValue(fixtures.browser.certificateToken) });
    check('certificates/public-revoked', { found: view.found, valid: view.valid, revoked: view.revoked }, { found: true, valid: false, revoked: true });
  });
  await step('applications/full-history-and-applicant-view', async () => {
    const id = requireValue(fixtures.applications.main);
    const detail = await rpc('get_applicant_detail', { p_application_id: id }, 'recruiter');
    const expected = ['submitted', 'under_review', 'shortlisted', 'interview_scheduled', 'shortlisted', 'interview_scheduled', 'selected', 'offer_sent', 'offer_accepted', 'internship_active', 'completed'];
    check('applications/recruiter-history', detail.history.map((entry) => entry.to_status), expected);
    const own = items(await rpc('list_my_applications', {}, 'student')).find((row) => row.id === id);
    check('applications/student-history', own?.history.map((entry) => entry.to_status), expected);
    const applicants = await rpc('list_internship_applicants', { p_internship_id: requireValue(fixtures.postings.main), p_status: 'completed', p_limit: 50, p_offset: 0 }, 'recruiter');
    check('applications/completed-applicant-filter', items(applicants).some((row) => row.id === id), true);
  });
  for (const role of ['student', 'student-reapply', 'recruiter', 'admin']) {
    await step(`notifications/${role}`, async () => {
      const before = await rpc('list_my_notifications', { p_limit: 100, p_offset: 0 }, role);
      check(`notifications/${role}/generated`, items(before).length > 0 && before.unread > 0, true);
      const count = await rpc('get_unread_notification_count', {}, role);
      check(`notifications/${role}/count`, count.count, before.unread);
      const foreign = await rest(`notifications?select=id&user_id=neq.${user(role).id}`, { token: token(role) });
      check(`privacy/${role}/notifications-isolated`, foreign.length, 0);
      const first = items(before).find((row) => row.read_at === null);
      const marked = await rpc('mark_notifications_read', { p_ids: [requireValue(first).id] }, role);
      check(`notifications/${role}/single-read`, marked.unread, before.unread - 1);
      check(`notifications/${role}/mark-all`, (await rpc('mark_notifications_read', { p_ids: null }, role)).unread, 0);
      check(`notifications/${role}/persisted-read`, (await rpc('get_unread_notification_count', {}, role)).count, 0);
    });
  }
  await step('admin/dashboard-audit', async () => {
    const dashboard = await rpc('get_admin_dashboard', {}, 'admin');
    check('admin/dashboard-real-counts', dashboard.counts.students >= 2 && dashboard.counts.recruiters >= 1 && dashboard.counts.admins >= 1 && dashboard.counts.applications >= 4, true);
    const audit = await rpc('list_audit_logs', { p_limit: 100, p_offset: 0 }, 'admin');
    const own = items(audit).filter((row) => fixtures.users.some((entry) => entry.id === row.actor_id));
    check('admin/fixture-audit-trail', ['company_verified', 'education_proof_approved', 'assessment_saved', 'internship_completed', 'certificate_revoked'].every((action) => own.some((row) => row.action === action)), true);
  });
  await step('settings/analytics-and-privacy', async () => {
    const tracked = await rpc('track_event', { p_name: 'walkthrough.settings_view', p_props: { fixture: fixtures.runTag, screen: 'settings' } }, 'student');
    check('settings/analytics-accepted', tracked.tracked, true);
    check('settings/analytics-persisted', (await service(`analytics_events?select=id&user_id=eq.${user('student').id}&name=eq.walkthrough.settings_view`)).length, 1);
    const privateProfile = await rest(`student_profiles?select=user_id&user_id=eq.${user('student').id}`, { token: token('student-reapply') });
    check('privacy/profile-isolated', privateProfile.length, 0);
    record('settings/account-export', 'implemented export API', 'No account export RPC or repository workflow is implemented.', null, 'not_implemented');
    record('settings/privacy-and-terms-pages', 'rendered static legal content', 'Static Flutter pages require the browser walkthrough; no backend mutation exists.', null, 'browser_required');
  });
  await step('settings/delete-disposable-account', async () => {
    await createUser('delete-account', 'Disposable Walkthrough');
    const uploaded = await upload('delete-account', 'resumes', 'delete-resume.pdf');
    await rpc('set_student_resume', { p_path: uploaded.path, p_filename: 'delete-resume.pdf', p_size_bytes: uploaded.bytes }, 'delete-account');
    await api('/storage/v1/object/resumes', { method: 'DELETE', token: token('delete-account'), body: { prefixes: [uploaded.path] } });
    check('settings/delete-account-rpc', (await rpc('delete_my_account', {}, 'delete-account')).deleted, true);
    check('settings/deleted-profile-absent', (await service(`profiles?select=id&id=eq.${user('delete-account').id}`)).length, 0);
    const auth = await request(`/auth/v1/admin/users/${user('delete-account').id}`, { token: environment.serviceRoleKey });
    check('settings/deleted-auth-user-absent', auth.status, 404);
  });
  await step('external/email-outbox-and-delivery', async () => {
    const rows = [];
    for (const entry of fixtures.users) rows.push(...await service(`outbox_events?select=id,status,event_type&payload->>to=eq.${encodeURIComponent(entry.email)}`));
    check('external/email-outbox-generated', rows.some((row) => row.event_type === 'email'), true);
    const counts = { pending: 0, sent: 0, failed: 0 };
    for (const row of rows) counts[row.status] += 1;
    record('external/email-provider-delivery', 'provider delivery independently observed', { ...counts, reason: 'No fixture-scoped worker contract; invoking process-outbox would process unrelated pending mail. Inbox delivery is not observed.' }, null, 'unavailable');
    const worker = await request('/functions/v1/process-outbox', { headers: { Authorization: `Bearer ${environment.anonKey}` } });
    if ([401, 403, 404].includes(worker.status)) {
      record('external/email-worker-deployment', 'deployed authenticated worker', { httpStatus: worker.status, reason: worker.status === 404 ? 'not_deployed' : 'protected_endpoint_reachable' }, null, 'unavailable');
    } else if (worker.status === 500 && worker.payload?.error === 'server_not_configured') {
      record('external/email-worker-deployment', 'configured worker', 'server_not_configured', null, 'unavailable');
    } else {
      check('external/email-worker-protected', worker.status, 401);
    }
    record('external/push-delivery', 'implemented push delivery service', 'No push delivery worker or device registration workflow is implemented.', null, 'not_implemented');
    record('external/certificate-pdf', 'implemented certificate PDF renderer', 'Certificates expose an in-app document and public verification; no generated PDF endpoint is implemented.', null, 'not_implemented');
    record('external/interview-video', 'live two-party video meeting', 'Meeting-room identifiers are asserted; media connectivity requires real browser participants and is not claimed.', null, 'browser_required');
  });
  await step('auth/signout', async () => {
    const loggedOut = await request('/auth/v1/logout?scope=local', { method: 'POST', token: token('student') });
    check('auth/signout-response', loggedOut.ok, true);
    const entry = user('student');
    const newSession = await api('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: entry.email, password: entry.password } });
    sessions.set('student', newSession.access_token);
    check('auth/signin-after-signout', newSession.user?.id === entry.id, true);
  });
  fixtures.browser.sequence = [
    'Sign in as student: Home, Discover/search/filter, saved list, internship detail and eligibility, applications/completed history, assessment result and leaderboard, interview feedback, offers, revoked certificate/public verify, notifications, profile/resume/proof, privacy/terms/settings; sign out.',
    'Sign in as student-reapply: withdrawn and fresh submitted application, declined offer, failing assessment result, mock interview feedback; book the retained open mock slot if desired; sign out.',
    'Sign in as recruiter: dashboard, verified company/setup, postings/rules/assessment link, applicants/completed timeline, test scores, interview feedback and accepted/declined offers, notifications; sign out.',
    'Sign in as admin: dashboard, verification/report queues, assessment authoring/results, mock slots, certificates/revocation, audit log and notifications; sign out.',
    'Use only generated fixture IDs for further actions. Run node scripts/walkthrough.mjs --cleanup after browser inspection.',
  ];
  await journal();
}

function validateManifest(manifest) {
  if (manifest?.version !== 1 || !/^walkthrough-[a-z0-9-]+$/.test(manifest.runTag ?? '') || manifest.url !== environment.url || !Array.isArray(manifest.users) || !Array.isArray(manifest.pendingUsers)) {
    throw new Error('Invalid or mismatched fixture manifest');
  }
  const validOwner = (entry) => ['student', 'student-reapply', 'recruiter', 'admin', 'delete-account'].includes(entry.role)
    && entry.email === `${manifest.runTag}.${entry.role}@example.com`;
  if (manifest.pendingUsers.some((entry) => !validOwner(entry))) throw new Error('Invalid pending fixture owner');
  for (const entry of manifest.users) {
    if (!uuidPattern.test(entry.id) || !validOwner(entry)) throw new Error('Invalid fixture owner');
  }
  for (const key of ['companies', 'assessments', 'slots', 'certificates', 'offers', 'reports']) {
    if (!Array.isArray(manifest[key]) || manifest[key].some((id) => !uuidPattern.test(id))) throw new Error('Invalid fixture resource');
  }
  if (!Array.isArray(manifest.storage) || manifest.storage.some((entry) => !['resumes', 'proofs'].includes(entry.bucket) || !manifest.users.some((owner) => entry.path.startsWith(`${owner.id}/${manifest.runTag}-`)))) {
    throw new Error('Invalid fixture storage ownership');
  }
}
async function cleanup() {
  validateManifest(fixtures);
  for (const pending of fixtures.pendingUsers) {
    const rows = await service(`profiles?select=id&email=eq.${encodeURIComponent(pending.email)}`);
    if (rows.length > 1) throw new Error('Ambiguous fixture identity');
    if (rows.length === 1 && !fixtures.users.some((entry) => entry.id === rows[0].id)) {
      fixtures.users.push({ ...pending, id: rows[0].id });
    }
  }
  fixtures.pendingUsers = [];
  await journal();
  let failed = false;
  const clean = async (label, action) => {
    try { await action(); record(`cleanup/${label}`, 'removed or already absent', 'removed or already absent', true); }
    catch (error) {
      failed = true;
      record(`cleanup/${label}`, 'removed or already absent', error instanceof ApiError ? { httpStatus: error.status, code: error.code, reason: error.reason } : 'cleanup_failed', false);
    }
  };
  // Check identities before deleting anything. Nothing is selected by a broad
  // timestamp/title prefix, and all subsequent discovery is owner-ID scoped.
  for (const entry of fixtures.users) {
    const rows = await service(`profiles?select=id,email&id=eq.${entry.id}`);
    if (rows.some((row) => row.email !== entry.email)) throw new Error('Fixture identity mismatch');
  }
  const ownerIds = fixtures.users.map((entry) => entry.id);
  const owned = async (table, column, ids) => {
    if (!ids.length) return [];
    return service(`${table}?select=id&${column}=in.(${ids.join(',')})`);
  };
  const companyIds = (await owned('companies', 'created_by', ownerIds)).map((row) => row.id);
  const assessmentIds = (await owned('assessments', 'created_by', ownerIds)).map((row) => row.id);
  const slotIds = (await owned('interview_slots', 'created_by', ownerIds)).map((row) => row.id);
  // Remove Storage via the Storage API *before* auth deletion (storage owner FKs).
  // Discover any later browser uploads only inside these disposable user folders.
  for (const entry of fixtures.users) {
    for (const bucket of ['resumes', 'proofs']) {
      await clean(`storage-${entry.role}-${bucket}`, async () => {
        let offset = 0;
        const paths = new Set(fixtures.storage.filter((file) => file.bucket === bucket && file.path.startsWith(`${entry.id}/`)).map((file) => file.path));
        for (;;) {
          const listed = await api(`/storage/v1/object/list/${bucket}`, { method: 'POST', token: environment.serviceRoleKey, body: { prefix: `${entry.id}/`, limit: 100, offset, sortBy: { column: 'name', order: 'asc' } } });
          for (const file of listed) {
            if (!file.id) throw new Error('Unexpected nested fixture storage folder');
            paths.add(`${entry.id}/${file.name}`);
          }
          if (listed.length < 100) break;
          offset += listed.length;
        }
        if (paths.size) await api(`/storage/v1/object/${bucket}`, { method: 'DELETE', token: environment.serviceRoleKey, body: { prefixes: [...paths] } });
        const remaining = await api(`/storage/v1/object/list/${bucket}`, { method: 'POST', token: environment.serviceRoleKey, body: { prefix: `${entry.id}/`, limit: 1 } });
        if (remaining.length) throw new Error('Storage cleanup incomplete');
      });
    }
  }
  const removeWhere = async (table, column, ids) => {
    if (!ids.length) return;
    const filter = `${column}=in.(${ids.join(',')})`;
    await service(`${table}?${filter}`, { method: 'DELETE' });
    if ((await service(`${table}?select=id&${filter}&limit=1`)).length) throw new Error('Row cleanup incomplete');
  };
  // Explicit children first: assessment answers/feedback cascade; no FK rewrite,
  // trigger disabling or mass mutation is needed.
  await clean('interviews', () => removeWhere('interviews', 'student_id', ownerIds));
  await clean('certificates', () => removeWhere('certificates', 'student_id', ownerIds));
  await clean('applications', () => removeWhere('applications', 'student_id', ownerIds));
  await clean('companies', () => removeWhere('companies', 'id', companyIds));
  await clean('assessments', () => removeWhere('assessments', 'id', assessmentIds));
  await clean('interview-slots', () => removeWhere('interview_slots', 'id', slotIds));
  await clean('analytics', () => removeWhere('analytics_events', 'user_id', ownerIds));
  await clean('audit', () => removeWhere('audit_logs', 'actor_id', ownerIds));
  for (const entry of fixtures.users) {
    await clean(`outbox-${entry.role}`, async () => {
      const filter = `payload->>to=eq.${encodeURIComponent(entry.email)}`;
      await service(`outbox_events?${filter}`, { method: 'DELETE' });
      if ((await service(`outbox_events?select=id&${filter}&limit=1`)).length) throw new Error('Outbox cleanup incomplete');
    });
  }
  // If storage deletion failed, retain users and the journal for an idempotent
  // retry rather than leaving objects with an unresolvable owner.
  if (!failed) {
    for (const entry of [...fixtures.users].reverse()) {
      await clean(`auth-${entry.role}`, async () => {
        const response = await request(`/auth/v1/admin/users/${entry.id}`, { method: 'DELETE', token: environment.serviceRoleKey });
        if (!response.ok && response.status !== 404) throw new ApiError(response.status, response.payload);
        const remaining = await service(`profiles?select=id&id=eq.${entry.id}`);
        if (remaining.length) throw new Error('Profile cleanup incomplete');
      });
    }
  }
  if (!failed) await rm(fixturePath, { force: true });
  return !failed;
}

async function main() {
  if ([...flags].some((flag) => !['--cleanup', '--keep-fixtures'].includes(flag)) || (cleanupOnly && keep)) {
    throw new Error('Usage: node scripts/walkthrough.mjs [--keep-fixtures | --cleanup]');
  }
  environment = await loadSupabaseEnv();
  const appConfig = JSON.parse(await readFile('app/config/dev.json', 'utf8'));
  const normalized = (value) => new URL(value).href.replace(/\/$/, '');
  check('safety/app-and-script-backend-match', normalized(appConfig.SUPABASE_URL) === normalized(environment.url), true);
  const existing = await optionalJson(fixturePath);
  if (cleanupOnly) {
    if (!existing) { record('cleanup/no-fixtures', 'no remaining journal', 'no remaining journal', true); return; }
    fixtures = existing;
    await cleanup();
    return;
  }
  if (existing) throw new Error('Existing fixtures must be cleaned before starting another run');
  fixtures = {
    version: 1, url: environment.url, runTag: `walkthrough-${Date.now().toString(36)}-${randomUUID().slice(0, 8)}`,
    createdAt: startedAt.toISOString(), users: [], pendingUsers: [], companies: [], assessments: [], slots: [], certificates: [], offers: [], reports: [],
    storage: [], educations: {}, postings: {}, applications: {}, attempts: {}, browser: {},
  };
  await journal();
  try {
    await simulate();
  } finally {
    if (keep) console.log(`Fixtures retained privately in ${fixturePath}`);
    else await cleanup();
  }
}

try {
  await main();
} catch (error) {
  record('walkthrough/fatal', 'safe complete execution', error instanceof ApiError
    ? { httpStatus: error.status, code: error.code, reason: error.reason }
    : { error: 'execution_aborted', reason: error instanceof OutcomeError ? 'assertion_failed' : 'configuration_manifest_or_operation_error' }, false);
} finally {
  const summary = {
    passed: results.filter((result) => result.pass === true).length,
    failed: results.filter((result) => result.pass === false).length,
    unavailable: results.filter((result) => result.status === 'unavailable').length,
    browserRequired: results.filter((result) => result.status === 'browser_required').length,
    notImplemented: results.filter((result) => result.status === 'not_implemented').length,
  };
  await privateJson(resultPath, { version: 1, mode: cleanupOnly ? 'cleanup' : keep ? 'keep-fixtures' : 'case-and-cleanup', startedAt: startedAt.toISOString(), finishedAt: new Date().toISOString(), summary, results });
  console.log(`Walkthrough: ${summary.passed} passed, ${summary.failed} failed, ${summary.unavailable} unavailable, ${summary.browserRequired} browser-required, ${summary.notImplemented} not implemented.`);
  console.log(`Machine-readable results: ${resultPath}`);
  if (summary.failed) process.exitCode = 1;
}
