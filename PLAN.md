# Plan — Student Skill, Internship & Recruitment Platform (Flutter)

Working name: **InternTrack** (placeholder). Source: `Literature Review Report - Internship Application Platforms.pdf`.
Full design: `docs/system-design.md`.

## Goal and users

A mobile-first internship platform that joins the whole journey the report describes: discover an internship, check eligibility, apply, prepare with mock tests and mock interviews, get selected, receive an offer, and earn a verifiable completion certificate.

- **Students and fresh graduates (India):** find right-fit internships, apply without wasted attempts, track every status, and build proof of skill.
- **Recruiters (startups, companies, NGOs):** publish internships with clear eligibility, review and shortlist applicants, interview, release offers, and confirm completion.
- **Platform admins and college verifiers:** verify qualifications and employers, moderate postings, manage assessments, and issue or revoke certificates.

"Working" means a student can discover a real internship, see an eligibility decision, apply, and watch the recruiter move the application — end to end, with no simulated data.

## Scope

**In scope (report §10):** role-based registration; student profile and resume; qualification verification; automatic eligibility checking; internship search, filters, saved items and alerts; application submission and status tracking; recruiter company profile, postings and candidate pipeline; mock tests with scores and ranking; mock interviews (slots, booking, feedback and final score — no video call for now); selection/rejection status; offer letters; internship completion certificates with public verification.

**Future feature (deferred, not in the current build):** video calling for mock and recruitment interviews (LiveKit-style WebRTC rooms with server-minted tokens, a join window and camera/mic controls). Decided 26 Dec 2026 to ship interviews as scheduled sessions with feedback first and add video in a later release.

**Out of scope for now:** live AICTE / ABC / government or university database integration (needs formal agreements; v1 uses document-based admin verification); in-app chat; AI proctoring or AI interview scoring; paid training or payments; permanent job board; a separate web admin portal; iOS App Store release (needs macOS and an Apple Developer account; the Flutter code stays iOS-ready).

## Architecture

Three Flutter apps — **Student**, **Recruiter**, **Admin/Verifier** — in one repository, sharing design, networking, auth and API-client packages. One NestJS modular-monolith API and worker serve all three. A small public certificate-verification web page (Phase 5) is served by the API, not another mobile app.

| Layer | Choice | Why |
|---|---|---|
| Mobile | Flutter 3.x / Dart 3, Riverpod, go_router, Dio, drift (SQLite cache), flutter_secure_storage | One codebase per role, testable state, predictable navigation, offline reads |
| Backend | NestJS (TypeScript), REST `/api/v1`, OpenAPI, PostgreSQL 16 + Prisma, Redis + BullMQ | Module boundaries match the report's modules; one transactional database keeps applications, tests and results consistent |
| Files | Cloudflare R2 (S3-compatible), private buckets, signed URLs, virus scan | Resumes, proofs, offer letters and certificates are private by default |
| Video | Future feature (deferred 26 Dec 2026) — LiveKit WebRTC rooms planned | Current build schedules and tracks interviews in-app; video rooms will be added in a later release |
| Notifications | Firebase Cloud Messaging (push) + Resend (email) + in-app inbox | Reliable phone alerts and email receipts |
| Hosting | Docker on Fly.io `bom` (Mumbai), Neon Postgres `ap-south-1`, Upstash Redis | Low latency for Indian users and data residency in India |
| Client contract | OpenAPI is the source of truth; generated Dart client in `packages/api_client` | No hand-drifted request/response models |
| Observability | Sentry (apps + API), OpenTelemetry traces, structured logs | Trace a failed application or test attempt end to end |

Core data: `users`, `student_profiles`, `educations`, `companies`, `internships`, `eligibility_rules`, `applications` + `application_status_history`, `assessments` / `questions` / `attempts` / `attempt_answers`, `interviews` / `interview_feedback`, `offers`, `certificates`, `files`, `notifications`, `outbox_events`, `audit_logs`. The API is the only writer of business state; eligibility, scoring, ranking and certificate validity are never computed in the app.

### Mobile decisions (owned by this plan)

- **Navigation:** each app has its own `go_router` tree and bottom tabs. Student: Home, Applications, Tests, Profile. Recruiter: Internships, Applicants, Interviews, Company. Admin: Review, Certificates, More. Detail screens push onto the tab stack; deep links and push notifications resolve to the same routes behind an auth guard.
- **Offline strategy:** cache-first reads for the internship feed, saved items, own applications and results; an outbox for safe edits (save/unsave, profile drafts). Applications, test attempts/submissions, offer responses and interview bookings require a live connection. Optimistic UI only where rollback is safe; idempotency keys on apply and submit.
- **Native vs pure Dart:** pure Flutter plus official SDKs (secure storage, file picker; push and video deferred — no LiveKit or camera/mic in the current build). No custom native modules in v1.
- **Permissions and store compliance:** notifications asked after the first useful action, photos/files only when uploading a resume or proof; no camera, mic, location or contacts. In-app account deletion, privacy policy and Play Data Safety form before release.
- **Release and OTA:** `dev`, `staging`, `prod` flavors; Android debug APK for early builds, Play internal testing for staging, production AAB for launch. No over-the-air code updates in v1 — store releases plus server-side feature flags; iOS through TestFlight when a Mac and Apple account exist.

## Risks and assumptions

- The report is a feature study, not a specification; flows not described there (notification timing, tie-breaks, retention) are decided in `docs/system-design.md` and marked as assumptions.
- Qualification verification is manual document review by an admin; no automated government or university lookup in v1.
- LiveKit Cloud, Firebase, Resend and Sentry each need an account and credentials. Media and push are not built in-house.
- Mock tests are server-timed multiple-choice assessments; no proctoring and no coding judge in v1.
- Flutter is not installed on this Windows machine. Local APK builds need Flutter + Android SDK + JDK; a cloud workspace has Flutter preinstalled. iOS builds need macOS.
- Two-sided cold start: Phase 1 needs real recruiter postings; development seed data stays in seed scripts and is never shown as real inventory in the app.

## Open questions and defaults

| Open question | Default used in this plan |
|---|---|
| Product name and brand | "InternTrack" as a working name only; rename before store listing |
| Platform order | Android first (debug APK), iOS-ready code, TestFlight later |
| Auth methods | Email + password with email verification in Phase 1; phone OTP later |
| Resume | Structured profile plus uploaded PDF; generated resume template later |
| Mock test format | Single- and multi-choice questions, timed, one attempt by default |
| Who conducts mock interviews | Platform-approved interviewers/mentors on published slots; students book; no AI interviewer |
| App language | English first; copy kept string-ready for Hindi and other Indian languages |
| Certificate verification | Public page on a random token URL; no auth, rate-limited, minimal data shown |

## Phase 1: Foundation and the two-sided core loop
Goal: a recruiter publishes a real internship and a student discovers it, gets an eligibility decision, applies, and sees the recruiter's decision.

- [ ] Monorepo: `apps/student`, `apps/recruiter`, `packages/core`, `packages/design_system`, `packages/api_client`, `services/api`; `dev`/`staging`/`prod` flavors.
- [ ] API: email/password auth with rotating refresh tokens; student profile, education, skills and resume upload; company profile; internship create/edit/publish/close; search and filters; versioned eligibility-rule engine; applications with status history, idempotency and withdraw; OpenAPI spec.
- [ ] Student app: onboarding, profile editor, Home feed, search and filters, internship detail with the eligibility receipt, apply sheet, My Applications timeline, saved internships, cached reads for feed and own applications.
- [ ] Recruiter app: onboarding and company profile, create/edit internship with an eligibility-rule builder, internship list, applicants list and applicant detail, shortlist/reject with note and optimistic concurrency check.
- [ ] Shared design system tokens (light and dark), core widgets and states; app icon and splash.
- [ ] CI: `flutter analyze`, `flutter test`, API unit and e2e tests, debug APK artifact; staging API container with health checks and migrations.
- [ ] Tests: table-driven eligibility engine tests, application state-machine tests, API e2e for duplicate apply and deadline race, widget tests for eligibility receipt and apply flow.
- [ ] Dev-only seed script; no hardcoded inventory in the apps.

Acceptance: with the staging API running, a recruiter signs up and publishes an internship (shown as "Employer not yet verified"); a student signs up, completes a profile, finds the posting, sees "Eligible" or the exact missing requirements, applies once, and sees the status move to Shortlisted after the recruiter acts — including after an app restart.

## Phase 2: Trust layer, admin app and notifications
Goal: verified people and postings, an admin control room, and reliable updates.

- [ ] Admin/Verifier Flutter app: review queue for education proofs and companies, approve/reject with notes, pause or remove postings, view audit log.
- [ ] Student: upload qualification proof and see verification status; postings can require verified education.
- [ ] Recruiter: verified-company badge, edit/close/reopen postings, team member invite, notes.
- [ ] FCM push, in-app notification inbox, deep links; email receipts via Resend.
- [ ] Account deletion, report-a-posting, privacy policy and terms links; Play Data Safety draft.
- [ ] Production environment, backups, alerting and staging-to-production release checklist.

Acceptance: an admin verifies a college proof and a company; the verified labels appear in both apps; a shortlisted student receives a push and lands on the right application when tapping it.

## Phase 3: Mock tests, scoring and ranking
Goal: students practise timed assessments and see an honest score and rank.

- [ ] Admin assessment authoring: test, sections, single/multi-choice questions, answer key, windows, attempts, marking scheme.
- [ ] Student: test list, instructions, server-timed player with autosave, submit and result; leaderboard after the test window closes.
- [ ] Server-authoritative scoring and deterministic ranking; no answer key ever sent to the client; late submits handled by a defined grace window.
- [ ] Recruiter: attach a platform assessment to an internship and see a shortlisted candidate's verified test score.
- [ ] Tests for scoring boundaries, expiry, duplicate submit and ranking ties.

Acceptance: a student completes a live test on a flaky connection without losing answers; the score matches the answer key; the leaderboard orders ties correctly.

## Phase 4: Mock interviews and final selection
Goal: students rehearse interviews and recruiters run selection interviews and record outcomes. In-app video calling is a future feature (deferred, not in the current build); interviews are managed as scheduled sessions with feedback.

- [ ] Video rooms for mock and recruitment interviews — future feature (deferred, not in the current build): LiveKit tokens, join window, camera/mic permission prompts, reconnect handling and device controls.
- [ ] Interviewer availability slots, student booking with row-level lock, reminders, cancel/reschedule policy.
- [ ] Mock interview feedback form (rating, strengths, improvements); student sees feedback.
- [ ] Recruiter: schedule a recruitment interview from a shortlisted application, record final score and select/reject; student sees the outcome and history.
- [x] Privacy: no recording (video and recording are out of scope).

Acceptance: a student books a mock interview and receives feedback; a recruiter completes a selection interview and the candidate's status updates. (No video join step.)

## Phase 5: Offers, certificates, verification and launch
Goal: close the loop from offer letter to verifiable certificate and ship to testers.

- [ ] Offer letter: recruiter drafts and sends; PDF generated in the worker; student accepts or declines; application status follows.
- [ ] Completion: recruiter confirms start/end dates; worker generates certificate PDF with QR and one-time verification token; student downloads and shares it.
- [ ] Public verification page on a random token URL, rate-limited, showing only name, internship, organisation, dates and validity; admin revocation.
- [ ] Product analytics events (no PII), crash-free and API SLO dashboards, load test at the target peak.
- [ ] Store readiness: icons, screenshots, listing copy, privacy policy, data safety, content rating; Play internal testing; production AAB with a user-owned signing key.

Acceptance: an offer is accepted, completion is confirmed, a certificate is issued and verified from the QR on a second device; revoking it makes verification show "revoked"; release build installs and completes the full journey.

## Current build status (26 Dec 2026)

The build shipped as a single role-aware Flutter app (`app/`) on Supabase (Postgres + RLS + RPCs, Storage, Edge Functions) instead of the three-app + NestJS layout described above. Eligibility, scoring, ranking, offers and certificate validity are computed in database functions. Video calling is a future feature (deferred, not in this build).

Built:
- Auth (email/password), student/recruiter profiles, resume and education proof upload, company verification request and admin review.
- Internship discovery, eligibility engine, applications + status history, recruiter pipeline and applicant management.
- Assessments: admin authoring, student attempts with autosave and timer, server-side scoring, results and leaderboards.
- Interviews: admin mock slots, booking and cancel; recruiter schedules recruitment interviews, records feedback/score and select/reject outcome (scheduled sessions only, no video).
- Offers: recruiter sends, student accepts/declines; start and completion confirmation; certificate issued with a public verification token; admin revocation and public verify screen.
- Notifications inbox, internship reports and moderation (pause/remove), audit log, account deletion, privacy policy and terms.
- Edge functions written: `verify` (public verification page) and `process-outbox` (email via Resend).

Still open:
- Build and sign the debug APK / AAB (the Flutter tool could not spawn processes in the build sandbox; the Dart compile check passed).
- Deploy the `verify` and `process-outbox` edge functions and set `RESEND_API_KEY` and `VERIFY_PAGE_URL`.
- Recruiter UI control to attach an assessment to an existing internship (RPC `set_internship_assessment` and repository method exist; no screen button yet).
- PDF offer letters and PDF/QR certificates (currently offer details are text and certificates share a copyable verification token; needs `pdf`, `printing`, `qr_flutter` from pub.dev).
- Push notifications (FCM), CI workflow, product analytics dashboards, store listing assets and Data Safety form.
- Flutter widget/integration tests (`app/test/` is empty).
