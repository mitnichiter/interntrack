# System Design & Architecture

**Student Skill, Internship & Recruitment Management Platform**
Working name: **InternTrack** (placeholder). Mobile apps in **Flutter**, backend in **TypeScript/NestJS**.

Source: `Literature Review Report - Internship Application Platforms.pdf` (report §10 proposes student, eligibility, mock test, interview, recruiter, and result/certification modules). This document turns that proposal into a buildable mobile system. Phase plan and scope live in `PLAN.md`; this file is the engineering reference.

Status: design for review. No application code exists yet.

---

## 1. Product shape: three Flutter apps, one backend

The report describes one integrated platform with six modules and four user groups. On mobile, the right split is by **who is holding the phone**, not by module. Each app is a focused Flutter application with its own navigation, store listing, icon and permissions; all three talk to the same API and database.

| App | Who uses it | The one job | Main tabs |
|---|---|---|---|
| **Student** | Students and fresh graduates | Find a right-fit internship, know why it fits, apply, and follow every step to the certificate | Home, Applications, Tests, Profile |
| **Recruiter** | Startup founders, HR/TA staff, NGOs, company mentors | Turn a posting into a shortlist and a completed intern | Internships, Applicants, Interviews, Company |
| **Admin/Verifier** | Platform admins and college placement-cell verifiers | Keep people, postings and certificates trustworthy | Review, Certificates, More |
| **Public verify page** | Anyone checking a certificate (Phase 5) | Confirm a certificate is genuine in one screen | Web page at `/verify/{token}`, not an app |

Why not one app with role switching? Recruiters and students need different home screens, permissions, copy and store listings; shipping three focused apps keeps each store listing honest and each binary smaller. Why not a backend per app? The modules share one lifecycle (a student's application drives recruiter actions, tests, interviews, offers and certificates); one transactional database removes cross-service consistency bugs at this stage.

Shared across apps: authentication, API client, design tokens, profile/company models, notification handling. Not shared: navigation trees, feature screens, role-specific dashboards.

---

## 2. Design brief

- **Who it is for:** Indian students and fresh graduates looking for their first real work experience; small hiring teams who do not have an ATS; placement-cell staff who verify records.
- **One job per screen:** every screen answers one question — "Is this for me?", "What do I need to fix?", "Where does my application stand?", "Who should I shortlist next?".
- **Mood in three words:** warm, exact, encouraging.
- **Chosen direction:** **warm editorial** — paper neutrals, deep emerald accent, a serif display face for titles and a calm sans for data and controls. It feels like a placement diary, not a corporate job board.
- **The one memorable thing:** the **Eligibility Receipt** on every internship. Instead of a generic "Apply" button, the student sees a short checklist of the posting's actual requirements against their profile, each marked met or missing, with the reason in plain language. When everything matches, the receipt gets a single ink-stamp settle animation and the Apply button becomes active. It removes the most common wasted effort in internship applications.

The project has no existing design system; the tokens in §13 become the source of truth for all three apps.

---

## 3. System context

```mermaid
flowchart LR
  subgraph Clients["Clients"]
    S["Student app<br/>Flutter"]
    R["Recruiter app<br/>Flutter"]
    A["Admin / Verifier app<br/>Flutter"]
    V["Public verify page<br/>web, Phase 5"]
  end

  subgraph Platform["Platform — Docker in Mumbai region"]
    API["NestJS API<br/>/api/v1 + OpenAPI"]
    W["BullMQ worker"]
    DB[("PostgreSQL 16")]
    RD[("Redis")]
    OBJ[("R2 object storage<br/>private buckets")]
  end

  subgraph External["External services"]
    FCM["Firebase Cloud Messaging"]
    MAIL["Resend email"]
    LK["LiveKit Cloud<br/>WebRTC video"]
    SEN["Sentry + OpenTelemetry"]
  end

  S -->|"HTTPS / REST"| API
  R -->|"HTTPS / REST"| API
  A -->|"HTTPS / REST"| API
  V -->|"HTTPS"| API
  API --> DB
  API --> RD
  API --> OBJ
  API --> FCM
  API --> MAIL
  API --> LK
  API --> SEN
  W --> DB
  W --> RD
  W --> OBJ
  W --> FCM
  W --> MAIL
  W --> SEN
```

Trust boundaries:

- The mobile apps hold **no provider secrets**. FCM sender config, LiveKit API secret, R2 keys, JWT signing key and mail keys live only in the API host's secret store.
- The apps never send privileged facts (role, score, eligibility, verification status). They send intent; the API derives everything else from the authenticated user and database state.
- R2 buckets are private. Apps upload and read through short-lived pre-signed URLs issued by the API.
- LiveKit room tokens are minted by the API for one room and one participant with a short lifetime; the LiveKit secret never reaches a device.
- The public verify page is the only unauthenticated data surface, and it returns a minimal, read-only record.

---

## 4. Technology choices

| Area | Choice | Reason | Considered and rejected for v1 |
|---|---|---|---|
| Mobile | Flutter 3.x / Dart 3 | One codebase per app across Android and iOS; strong custom UI for the receipt; good low-end Android performance | React Native/Expo (stack choice is Flutter), separate native apps (two teams, no gain) |
| State + navigation | Riverpod (`Notifier` / `AsyncNotifier`), go_router | Testable state outside widgets; typed routes, nested tab shells, deep links, auth redirects | setState only (does not scale), BLoC (more ceremony for the same result) |
| Networking | Dio + generated OpenAPI client | Interceptors for auth refresh, request IDs, retries, error mapping; no hand-written DTO drift | Hand-written HTTP calls |
| Local storage | drift (SQLite) for cache/outbox; flutter_secure_storage for tokens | Queryable offline cache; tokens in Android Keystore / iOS Keychain | `shared_preferences` for data (no queries), Hive (weaker relational queries) |
| API | NestJS, REST `/api/v1`, OpenAPI 3.1 | Modules map to the report's modules; first-class validation, guards and OpenAPI generation; easy hiring | GraphQL (extra complexity, no need), microservices (premature) |
| Database | PostgreSQL 16 + Prisma | Transactions, partial unique indexes, full-text and trigram search cover Phase 1–5 | MongoDB (lifecycle is relational), search engine at launch (not needed yet) |
| Async work | Redis 7 + BullMQ, transactional outbox | Reliable notifications, PDFs, reminders, auto-expiry without blocking requests | In-process timers (lost on deploy) |
| Files | Cloudflare R2, private buckets, virus scan worker | Cheap, S3-compatible, no egress surprises; private by default | Public bucket (privacy risk) |
| Video | LiveKit Cloud + `livekit_client` | WebRTC SFU, Flutter SDK, server-minted tokens, recording off by default | Self-hosted Jitsi (ops burden now), custom WebRTC (too costly) |
| Push + email | FCM + Resend | Standard Android push; transactional email with delivery logs | SMS (cost; phone OTP not in v1) |
| PDF | Worker renders versioned HTML templates to PDF (headless Chromium) and stores in R2 | Full control over offer letters and certificates; templates are reviewable files | Client-side PDF (forgeable), third-party document SaaS (vendor lock-in) |
| Hosting | Fly.io `bom` (API + worker), Neon Postgres `ap-south-1`, Upstash Redis | Mumbai-region latency and Indian data residency; managed backups | Single VPS (backup/HA work), AWS ECS (more setup for the same result) |
| Observability | Sentry (Flutter + API), OpenTelemetry traces, structured JSON logs | One trace from a tap to a SQL query; crash-free metrics per app version | Logs only |
| CI/CD | GitHub Actions; staging auto-deploy, production on tag | Android builds on Linux runners; iOS builds need a macOS runner | Manual local builds |

**Architecture style: modular monolith + separate worker process.** The API and worker share one codebase and one database, deployed as two containers. Module boundaries (below) are enforced by folder and import rules, and a module owns its tables. If assessments or video need independent scaling later, they can be extracted without reshaping the domain.

---

## 5. Mobile architecture

### 5.1 Planned repository layout

```text
apps/
  student/                  # Flutter app: com.interntrack.student
  recruiter/                # Flutter app: com.interntrack.recruiter
  admin/                    # Flutter app: com.interntrack.admin
packages/
  core/                     # env config, API transport, auth session, error types, logging, connectivity
  design_system/            # tokens, typography, components, icons, bundled fonts
  api_client/               # generated Dart client from services/api/openapi.json
services/
  api/                      # NestJS API + worker (separate entrypoints), Prisma schema, migrations, OpenAPI
docs/
  system-design.md          # this file
PLAN.md
```

Rules:

- Apps depend on packages; packages never import from apps. `services/api` never depends on Dart code.
- Share code only when at least two apps use it. A feature used by one app lives in that app, not in a shared package.
- `api_client` is generated and checked in; CI fails if regenerating produces a diff.

### 5.2 Layering inside each app

Feature-first, not layer-first:

```text
lib/
  main_dev.dart / main_staging.dart / main_prod.dart
  app/                      # bootstrap, router, theme, role guard, push handlers
  features/
    internships/
      data/                 # repository, local dao (drift), remote calls via api_client
      domain/               # view-ready models, validation where purely local
      presentation/         # screens, widgets, Riverpod controllers
    applications/
    ...
```

- **Presentation** listens to Riverpod controllers and renders states: loading skeleton, data, empty, error with retry, offline banner. No business rules, no HTTP.
- **Data** repositories combine the remote API with the local cache. They return domain models, never raw JSON. Server-provided enum values are decoded in one place; unknown future values fall back to a safe "unknown" state instead of crashing an old app version.
- **Domain** contains only client-side concerns: form validation, formatting, local sort/filter of cached lists. **Eligibility, scoring, rank, deadlines and permissions are not recalculated on the client**; the app displays the server's decision and reasons.
- One screen = one primary action; secondary actions move to overflow or a bottom sheet.

### 5.3 Navigation

Each app owns a `go_router` configuration with a `StatefulShellRoute` for bottom tabs and a top-level redirect that sends signed-out users to sign-in and signed-in users to the right shell.

| App | Tabs | Detail routes (push on tab stack) |
|---|---|---|
| Student | Home, Applications, Tests, Profile | Internship detail, apply sheet, application detail, test instructions/player/result, interview detail, offer detail, certificate detail |
| Recruiter | Internships, Applicants, Interviews, Company | Internship editor, posting preview, applicant detail, schedule interview, offer editor, company verification |
| Admin | Review, Certificates, More | Review detail, company detail, posting moderation, certificate detail, audit log |

- Android system back and iOS edge swipe pop the stack; nested routes keep the tab bar visible where the platform expects it.
- Deep links (`interntrack://` and future `https://` app links) target the same routes as push notifications. A link opened while signed out is stored and replayed after sign-in if it is safe (view routes); mutating actions always land on the detail screen for a fresh user tap.
- Unknown or removed content shows a "This no longer exists" screen with a route back to the tab root, never a blank page.

### 5.4 Offline strategy and network failures

Assume flaky mobile data, not offline-first. Reads are cached; business-critical writes are online-only with explicit states.

| Surface | Cached offline? | Offline write? | Behavior |
|---|---|---|---|
| Internship feed, saved internships, internship detail | Yes (last page + detail) | Save/unsave via outbox | Show cached list with "Last updated" time; refresh when online |
| Own applications + status timeline | Yes, read-only | No | Show cached status with a banner; withdraw/apply disabled offline |
| Eligibility receipt | Last server result, timestamped | No | If stale or profile changed locally, show "Connect to check again"; apply requires a fresh check |
| Profile and education | Draft edits locally | Outbox for profile fields; education changes queued only if no verification impact | Sync on reconnect; conflict = server wins and user reviews |
| Resume upload | No | Resumable retry via pre-signed URL | Show upload progress; retry resumes/replaces; delete old file only after new one is clean |
| Mock test | No (questions never cached before start) | No | Test requires connection; active attempt autosaves per answer and shows sync state |
| Interview join | No | No | Requires connection; pre-join device check, retry, reschedule path if media fails |
| Offer accept/decline | No | No | Requires confirmation dialog while online; idempotent request |
| Notifications inbox | Yes, read-only | Mark-read via outbox | Read state syncs later |

Mechanics:

- Repositories expose cached data first, then revalidate (stale-while-revalidate). UI shows a subtle freshness label.
- A persistent connectivity banner appears only when a request cannot reach the API — not merely because the OS reports no network.
- Retries: idempotent GETs retry with exponential backoff and jitter (max 3, only on network errors/5xx). Mutations retry **only** when they carry an idempotency key. 4xx errors never retry automatically.
- The outbox is a drift table with `(id, type, payload, idempotency_key, attempts, last_error, created_at)`. It processes in creation order, one item at a time, and drops an item after a definitive 4xx with a user-visible explanation.
- Optimistic updates are limited to save/unsave and mark-read; a failed request rolls back and shows a snackbar with Retry.
- Local cache stores no more than needed: feed summaries, own applications, own profile, saved items. Tokens are never in SQLite. Cache is cleared on sign-out; Android backup excludes app databases and secure storage.
- Applying while offline is impossible by design (no queued application that could fail after the deadline). The button is disabled with "Connect to apply".

### 5.5 Auth session in the app

- Access token (15 min) is kept in memory; refresh token (30 days, rotating) is in secure storage. Tokens are never logged or put in URLs.
- One Dio interceptor handles 401: a **single-flight** refresh (other requests wait), then retries the original requests once. Refresh failure or reuse detection signs the user out and clears cache.
- Cold start: read refresh token → call `/auth/refresh` → route to shell or sign-in. A splash screen holds the frame until this resolves; a network failure offers Retry and "Sign out".
- Sign out calls the API to revoke the session, then always clears local state even if the call fails.

### 5.6 Push notifications and deep links

- FCM token is registered with the API after sign-in and on token refresh; removed on sign-out. Each app has its own FCM project/app ID.
- Foreground push shows an in-app banner (not a silent update); background tap routes through `data.type` + `data.id` (e.g. `application_status` + application id).
- Notification permission is requested **after** the student's first application or saved search, and after the recruiter's first published posting, with a one-line reason. Denial is respected; the in-app inbox remains the source of truth.
- Critical notifications (offer received, interview reminder, certificate issued) are also emailed so a denied push permission does not lose the event.

### 5.7 Platform conventions and permissions

- **Minimum targets (assumption):** Android 8.0 (API 26) and iOS 14; built and tested on current Android releases. Android first for distribution; iOS code kept ready.
- **Permissions:** notifications (Android 13+ runtime), camera and microphone only when joining an interview, photos/files only when choosing a resume or proof. No location, contacts or background location. No SMS reading.
- Safe areas on every screen (`SafeArea`/SliverAppBar), 48dp minimum touch targets (44pt on iOS), dynamic type up to 200% without clipped controls, TalkBack/VoiceOver labels on icon-only buttons, dark theme following system, haptics only on confirmation moments (applied, shortlisted), reduced-motion respected.
- Predictive back (Android 14+) works through go_router; no custom back interception that traps the user.

### 5.8 Release channels, signing and OTA

| Channel | Build | Distribution | Data |
|---|---|---|---|
| Local/dev | `--flavor dev` | Developer device | Local API + dev seed |
| Staging | `--flavor staging`, debug or release-signed with staging key | Firebase App Distribution (APK), internal testers | Staging API |
| Production | `--flavor prod`, release AAB (Play App Signing) / TestFlight | Play internal → closed → production; iOS later | Production API |

- Environment values come from `--dart-define` files (`API_BASE_URL`, `SENTRY_DSN`, `ENV`); no secrets in the repo or bundle. The release build fails if `API_BASE_URL` is not HTTPS or still points to staging.
- **No over-the-air code updates in v1.** Store releases (or Play internal track) are the update path; feature flags and server-driven copy handle operational switches. If OTA becomes necessary later, evaluate Shorebird with a separate security review.
- A `/app-config` endpoint returns minimum supported version and maintenance/force-update flags so old builds can show "Update to continue" instead of failing strangely.
- Signing keys are created and owned by the project owner, stored in the CI secret store and a secure offline backup; they are never committed.

---

## 6. Backend architecture

### 6.1 Modules

Each module owns its tables, services, controllers and DTOs. Cross-module writes go through the owning module's public service, never direct table writes; cross-module side effects go through domain events in the outbox.

| Module | Owns | Responsibilities |
|---|---|---|
| `identity` | `users`, `sessions`, `email_tokens` | Registration, sign-in, refresh rotation, email verification, password reset, account deletion, role guard |
| `students` | `student_profiles`, `educations`, `student_skills`, `projects`, `experiences`, `resumes` | Profile CRUD, completeness, resume metadata, profile facts for eligibility |
| `companies` | `companies`, `company_members` | Company profile, team membership, verification status |
| `internships` | `internships`, `internship_skills`, `saved_internships`, `internship_alerts` | Draft/publish/close lifecycle, recruiter ownership, search, saved items, alert matching |
| `eligibility` | `eligibility_rules` | Rule schema validation, fact resolution, evaluation, decision snapshots (pure engine + thin service) |
| `applications` | `applications`, `application_status_history` | Apply, withdraw, recruiter pipeline transitions, notes, applicant views with field-level privacy |
| `assessments` | `assessments`, `questions`, `attempts`, `attempt_answers` | Test authoring, scheduling, server-timed attempts, scoring, rankings, result views |
| `interviews` | `interview_slots`, `interviews`, `interview_feedback` | Slot publishing, booking, LiveKit room/token issuance, reminders, feedback and scorecards |
| `offers` | `offers` | Offer drafting, sending, acceptance/decline, expiry |
| `certificates` | `certificates` | Completion confirmation, certificate issuance, PDF job, revocation, public verification |
| `notifications` | `notifications`, `device_tokens`, `notification_preferences` | In-app inbox, push/email dispatch, dedupe, preferences |
| `files` | `files` | Pre-signed uploads/downloads, ownership checks, scan status, retention |
| `admin` | `verification_requests`, `audit_logs` | Review queues, moderation, user lookup, audit trail |
| `platform` | `outbox_events`, `idempotency_keys`, `app_config` | Outbox relay, idempotency storage, health, version config |

### 6.2 Request and consistency model

1. Controller validates input (schema + auth guard + role guard) and calls a module service.
2. Service opens one database transaction, enforces ownership and state-machine preconditions with row locks where races matter (apply, book slot, start attempt, accept offer), writes the change, its history row and an outbox event.
3. After commit, the API responds. The outbox relay (in the worker, polling with `FOR UPDATE SKIP LOCKED`) publishes jobs: notifications, emails, PDFs, alerts, offer expiry, attempt expiry.
4. Jobs are idempotent by event id. A failed job retries with backoff and lands in a dead-letter view after N attempts; failed PDFs/reminders raise an alert.

Failure behavior:

- **Postgres unavailable:** reads fail over to app cache where present; mutations return 503 with retry hint. No partial writes.
- **Redis unavailable:** outbox accumulates; non-critical notifications are delayed, not lost. Auth and applications still work. Login throttling falls back to a per-instance in-memory limiter and logs the degradation.
- **Worker unavailable:** API still serves writes; outbox lag alert fires. Interview reminders and PDFs are delayed.
- **LiveKit unavailable:** join fails with a clear message; interview can be cancelled/rescheduled without losing the application state.
- **Push/email provider failure:** in-app notification still exists; failed sends retry and surface in the dead-letter view.

### 6.3 API conventions

- Base path `/api/v1`; JSON UTF-8; timestamps ISO 8601 UTC; money as integer **paise** (`stipend_amount_paise`, currency `INR`); IDs UUIDv7.
- Errors use RFC 9457 Problem Details plus `code`, `fields`, `traceId`: e.g. `409 state_conflict`, `422 eligibility_failed`, `422 validation_failed`, `403 forbidden`, `429 rate_limited`.
- List endpoints use cursor pagination (`?cursor=&limit=`, default 20, max 50) and return `{ "data": [...], "page": { "nextCursor": "..." } }`. Filters are typed query parameters; unknown filters are rejected.
- Idempotency: `Idempotency-Key` is required on apply, start/submit attempt, book interview, accept/decline offer. Same key + same body returns the stored response; same key + different body returns 422; keys expire after 24 hours.
- State transitions send `expectedStatus`; mismatch returns 409 with the current status and allowed actions so the app can refresh instead of guessing.
- OpenAPI is generated at build time from controllers/DTOs; the spec is committed and is the source of the Dart client.
- Every response carries `X-Request-Id`; clients send one on retries so logs can correlate duplicates.

---

## 7. Data model

```mermaid
erDiagram
  USERS ||--o| STUDENT_PROFILES : "student profile"
  USERS ||--o{ COMPANY_MEMBERS : "member of"
  COMPANIES ||--o{ COMPANY_MEMBERS : "has"
  COMPANIES ||--o{ INTERNSHIPS : publishes
  INTERNSHIPS ||--o{ ELIGIBILITY_RULES : versions
  STUDENT_PROFILES ||--o{ APPLICATIONS : submits
  INTERNSHIPS ||--o{ APPLICATIONS : receives
  APPLICATIONS ||--o{ APPLICATION_STATUS_HISTORY : logs
  APPLICATIONS ||--o| OFFERS : may_receive
  ASSESSMENTS ||--o{ QUESTIONS : contains
  ASSESSMENTS ||--o{ ATTEMPTS : "attempted as"
  STUDENT_PROFILES ||--o{ ATTEMPTS : makes
  ATTEMPTS ||--o{ ATTEMPT_ANSWERS : holds
  QUESTIONS ||--o{ ATTEMPT_ANSWERS : answered_in
  APPLICATIONS ||--o{ INTERVIEWS : schedules
  INTERVIEWS ||--o{ INTERVIEW_FEEDBACK : receives
  APPLICATIONS ||--o| CERTIFICATES : earns
  STUDENT_PROFILES ||--o{ CERTIFICATES : receives
  USERS ||--o{ NOTIFICATIONS : receives
  USERS ||--o{ FILES : owns
```

### 7.1 Tables by domain

Key fields only; every table has `id`, `created_at`, `updated_at` unless noted.

**Identity and profile**

- `users` — `role` (`student | recruiter | admin | verifier`), `email` (unique, case-insensitive), `phone_e164` (nullable), `password_hash`, `email_verified_at`, `status` (`active | suspended | deletion_pending | deleted`). One account has one role in v1; an admin can be a verifier or a super-admin via `admin_scope`.
- `sessions` — `user_id`, `refresh_token_hash`, `device_label`, `expires_at`, `revoked_at`, `replaced_by_id` (rotation and reuse detection).
- `student_profiles` — `user_id` (PK/FK), `full_name`, `headline`, `city`, `state`, `bio`, `avatar_file_id`.
- `educations` — `student_id`, `institution_name`, `institution_id` (nullable), `degree`, `field_of_study`, `start_year`, `end_year`, `is_current`, `cgpa` (numeric 4,2), `verification_status`, `verified_by`, `verified_at`.
- `skills`, `student_skills` — canonical skill catalog; proficiency is optional in v1.
- `projects`, `experiences` — student-entered portfolio and prior experience.
- `resumes` — `student_id`, `file_id`, `is_primary`, `version`, `source` (`uploaded | generated`).

**Companies and internships**

- `companies` — `name`, `slug`, `website`, `sector`, `size`, `about`, `logo_file_id`, `verification_status` (`unverified | pending | verified | rejected`), `verified_by`, `verified_at`, `created_by`.
- `company_members` — `company_id`, `user_id`, `member_role` (`owner | member`); unique `(company_id, user_id)`.
- `internships` — `company_id`, `posted_by`, `title`, `description`, `responsibilities`, `work_mode` (`onsite | remote | hybrid`), `commitment` (`full_time | part_time`), `location_city`, `location_state`, `duration_weeks`, `stipend_amount_paise`, `stipend_period` (`month | total | unpaid`), `openings`, `application_deadline`, `start_date`, `status` (`draft | published | paused | closed | archived`), `published_at`, `closed_at`, `search_vector` (generated `tsvector`).
- `internship_skills` — `(internship_id, skill_id)`.
- `eligibility_rules` — `internship_id`, `version`, `rules` (JSONB), `created_by`; unique `(internship_id, version)`. A published internship points at its active version; history is never edited.
- `saved_internships` — `(student_id, internship_id, created_at)`.
- `internship_alerts` — `student_id`, `filters` (JSONB), `enabled`, `last_notified_at`.

**Applications and hiring**

- `applications` — `internship_id`, `student_id`, `rule_version`, `eligibility_result` (JSONB snapshot), `status`, `resume_id` (snapshot reference), `note`, `answers` (JSONB for employer questions), `idempotency_key`, `submitted_at`. Partial unique index on `(internship_id, student_id) WHERE status <> 'withdrawn'`.
- `application_status_history` — `application_id`, `from_status`, `to_status`, `actor_id`, `note`, `created_at` (append-only).
- `offers` — `application_id` (unique), `stipend_amount_paise`, `start_date`, `end_date`, `terms_file_id`, `status`, `sent_at`, `expires_at`, `responded_at`, `response_note`.

**Assessments**

- `assessments` — `title`, `description`, `owner_company_id` (null = platform mock test; set = company-specific mock test), `duration_minutes`, `opens_at`, `closes_at`, `max_attempts` (default 1), `shuffle_questions`, `marks_per_question`, `negative_marks`, `status` (`draft | published | closed | archived`), `created_by`.
- `questions` — `assessment_id`, `position`, `prompt`, `type` (`single_choice | multi_choice`), `options` (JSONB: `[{id, text}]`), `answer_key` (JSONB: option ids; never serialized to students), `marks` (nullable override).
- `attempts` — `assessment_id`, `student_id`, `attempt_no`, `question_order` (JSONB), `started_at`, `expires_at`, `submitted_at`, `status` (`in_progress | submitted | expired | voided`), `score`, `correct_count`, `wrong_count`, `time_taken_seconds`; unique `(assessment_id, student_id, attempt_no)`.
- `attempt_answers` — PK `(attempt_id, question_id)`, `selected_option_ids` (JSONB), `flagged_for_review`, `answered_at`, `client_revision` (last-write-wins by revision within the attempt).

**Interviews**

- `interview_slots` — `interviewer_id`, `kind` (`mock | recruitment`), `application_id` (nullable, set for recruitment), `starts_at`, `ends_at`, `status` (`open | held | booked | closed`).
- `interviews` — `slot_id`, `application_id` (nullable for mock), `student_id`, `interviewer_id`, `kind`, `room_name`, `scheduled_start`, `scheduled_end`, `status` (`scheduled | completed | cancelled | no_show`), `created_by`.
- `interview_feedback` — `interview_id`, `author_id`, `rating` (1–5), `strengths`, `improvements`, `recommendation` (`strong_yes | yes | no | strong_no`), `is_visible_to_student`, `submitted_at`.

**Certificates, files, platform**

- `certificates` — `application_id` (unique), `student_id`, `internship_id`, `serial` (unique), `verification_token_hash`, `status` (`active | revoked`), `issued_at`, `revoked_at`, `revocation_reason`, `pdf_file_id`, `pdf_version`.
- `files` — `owner_id`, `purpose` (`resume | avatar | company_logo | qualification_proof | offer_terms | certificate`), `bucket`, `storage_key`, `mime`, `size_bytes`, `sha256`, `scan_status` (`pending | clean | infected | failed`), `deleted_at`.
- `verification_requests` — `subject_type` (`education | company`), `subject_id`, `submitted_by`, `document_file_ids` (JSONB), `status` (`pending | approved | rejected`), `reviewer_id`, `note`, `decided_at`.
- `notifications` — `user_id`, `type`, `title`, `body`, `data` (JSONB deep-link payload), `read_at`.
- `device_tokens` — `user_id`, `platform`, `token` (unique), `last_seen_at`.
- `notification_preferences` — `(user_id, type)`, `push_enabled`, `email_enabled`; transactional types cannot be fully disabled.
- `outbox_events` — `event_type`, `aggregate_type`, `aggregate_id`, `payload`, `available_at`, `processed_at`, `attempts`.
- `idempotency_keys` — `(user_id, endpoint, key)`, `request_hash`, `status_code`, `response_body`, `expires_at`.
- `audit_logs` — `actor_id`, `action`, `entity_type`, `entity_id`, `before` (JSONB), `after` (JSONB), `created_at`; append-only, admin-readable.
- `institutions` — admin-managed reference list for dropdowns (`name`, `city`, `state`); free-text institution is still allowed.

### 7.2 State machines

**Application**

```text
submitted ──► under_review ──► shortlisted ──► interview_scheduled ──► selected ──► offer_sent ──► offer_accepted ──► internship_active ──► completed
    │              │                │                  │                  │              │
    ├──► withdrawn ├──► rejected    ├──► rejected      ├──► rejected      │              ├──► offer_declined
    │              │                │                  │                  │              └──► offer_expired
    └──────────────┴────────────────┴──────────────────┘                  │
                     (student withdraw allowed before "selected")          │
```

- Recruiter transitions: `submitted → under_review`, then `shortlisted | rejected`; `shortlisted → interview_scheduled | rejected`; `interview_scheduled → selected | rejected` (cancelling an interview returns to `shortlisted`); `selected → offer_sent` only via the offers module; `offer_accepted → internship_active → completed` with date checks.
- Student transitions: `withdraw` from `submitted`, `under_review`, `shortlisted`, `interview_scheduled`; `offer_sent → offer_accepted | offer_declined` only through the offer endpoints. A withdrawn internship can be re-applied to; rejected cannot.
- Any transition not listed is a 409. Every transition writes `application_status_history`; admin overrides are allowed only through a dedicated, audited endpoint.

**Others**

- `internship`: `draft → published → closed → archived`; `published ↔ paused` (admin/moderation); `paused → closed`. Editing a published internship creates a new revision only for content; eligibility changes create a new rule version and affect future applications only. Material changes after applications exist require closing and reposting (v1 rule, shown in the editor).
- `company / education verification`: `unverified → pending → verified | rejected`; rejected can resubmit a new request.
- `assessment`: `draft → published → closed → archived`. `attempt`: `in_progress → submitted | expired | voided`.
- `interview`: `scheduled → completed | cancelled | no_show`; a booked slot is released only by cancellation before the cutoff.
- `offer`: `draft → sent → accepted | declined | expired`.
- `certificate`: `active → revoked` (terminal; reissue creates a new row only via admin).

### 7.3 Constraints and indexes

- Partial unique index: one active application per student per internship (withdrawn excluded).
- Unique: `(assessment_id, student_id, attempt_no)`; `(assessment_id, student_id)` where attempt is not voided and `attempt_no = 1` for default single-attempt tests; `offers.application_id`; `certificates.application_id`; `company_members(company_id, user_id)`; `device_tokens(token)`.
- Check constraints: `stipend_amount_paise >= 0`, `duration_weeks > 0`, `cgpa BETWEEN 0 AND 10`, `opens_at < closes_at`, `scheduled_start < scheduled_end`, `ends_at > starts_at`.
- Search index: GIN on `internships.search_vector` (title, description, responsibilities, company name, skills) plus `pg_trgm` indexes on `internships.title` and `companies.name` for suggestions.
- Hot-path indexes: `applications(internship_id, status, submitted_at)`, `applications(student_id, submitted_at DESC)`, `internships(status, published_at DESC)`, `internships(application_deadline)`, `notifications(user_id, read_at, created_at DESC)`, `outbox_events(processed_at, available_at)`.
- All timestamps stored in UTC; display in `Asia/Kolkata`. Deadlines are displayed with timezone, and the server clock is authoritative.

---

## 8. Core flows and business rules

### 8.1 Eligibility engine

A small, pure rule engine in the `eligibility` module evaluates a versioned JSON rule set against a facts object derived from the student's profile at request time.

Supported facts:

| Fact | Source | Notes |
|---|---|---|
| `education.degrees` | student's education records | canonical degree codes (e.g. `btech`, `be`, `mca`, `bsc`) |
| `education.fields` | education records | canonical field codes (e.g. `cse`, `it`, `ece`) |
| `education.graduation_year` | earliest end year / expected year | integer |
| `education.cgpa_max` | highest CGPA across records | decimal; absent if not entered |
| `skills` | student skills | canonical skill slugs |
| `verification.education_verified` | verification status | true if at least one education record is verified |
| `profile.has_resume` | primary resume exists and is clean | boolean |

Operators: `in`, `not_in`, `eq`, `neq`, `gte`, `lte`, `contains_all`, `contains_any`, `exists`. Combinators: `all`, `any`, `not`. Unknown fact or operator makes the rule invalid at save time (422), never at evaluation time.

Example rule:

```json
{
  "version": 1,
  "all": [
    { "fact": "education.degrees", "op": "contains_any", "value": ["btech", "be", "mca"] },
    { "fact": "education.graduation_year", "op": "gte", "value": 2026 },
    { "fact": "education.cgpa_max", "op": "gte", "value": 6.5 },
    { "fact": "skills", "op": "contains_all", "value": ["flutter", "dart"] }
  ]
}
```

Rules for the rule engine:

- Every criterion carries an author-written `label` and human-readable `requirement` used verbatim in the app. Missing facts fail the criterion with "Add your CGPA in Profile" rather than "null < 6.5".
- An internship with no rule set is open to everyone and returns an empty criteria list.
- Preview: `POST /internships/{id}/eligibility-check` evaluates the current profile and returns `{ eligible, ruleVersion, checkedAt, criteria: [{ key, label, requirement, actual, passed, reason }] }`. It is rate-limited but cheap and side-effect free.
- Apply: inside the apply transaction, the API re-evaluates against the latest active rule version, stores the full result as `eligibility_result`, and rejects with 422 `eligibility_failed` plus the same criteria if it fails. A preview that goes stale because the profile changed is therefore never trusted.
- The app renders the server's criteria rows as the Eligibility Receipt. It does not evaluate JSON rules in Dart, so there is exactly one implementation of a business rule.
- Profile edits change future checks; existing applications keep their snapshot (what the recruiter and student saw at apply time).

### 8.2 Applying to an internship

```mermaid
sequenceDiagram
  actor S as Student
  participant App as Student app
  participant API as API
  participant DB as PostgreSQL
  S->>App: Tap Apply
  App->>API: POST /internships/:id/applications (Idempotency-Key)
  API->>DB: BEGIN transaction, lock internship row
  API->>API: Check published, deadline, duplicate, eligibility rules
  alt Ineligible or closed
    API-->>App: 422 eligibility_failed / 409 state_conflict
  else Eligible
    API->>DB: INSERT application + snapshot + history + outbox
    API-->>App: 201 application
  end
  App-->>S: Status timeline screen (Submitted)
```

- Duplicate submit with the same idempotency key returns the original 201. A second active application returns 409 `already_applied` with the existing application id.
- Deadline race: the check and insert run under the internship row lock; the first apply after the deadline fails. A failed apply never appears in the list.
- Recruiter visibility: before shortlisting, the recruiter sees name, headline, education summary, skills, test score (if any, Phase 3) and the resume they applied with. Contact details (email/phone) are masked until shortlisted, matching the report's "recruiter access to shortlisted student profiles". Every reveal is logged.

### 8.3 Mock tests, scoring and ranking

- **Authoring (admin; company tests via recruiter in a later phase):** draft an assessment with a window, duration, attempts, question shuffle, marks and optional negative marks. Publishing validates at least one question, correct answer keys, and `opens_at < closes_at`. Questions are immutable once an attempt exists; edits create a new assessment version.
- **Starting:** `POST /assessments/{id}/attempts` with idempotency key. Checks window, attempt count, and that the student's account is active. Creates an attempt with `question_order`, `started_at = now()`, `expires_at = min(started_at + duration, closes_at)`. The response and `GET /attempts/{id}` never include `answer_key`.
- **Answering:** `PATCH /attempts/{id}/answers` upserts one answer at a time with `client_revision`. Autosave on every selection; the app shows "Saved" / "Saving…" / "Not saved — retrying". The server rejects writes after `expires_at + 60s` grace.
- **Submitting:** `POST /attempts/{id}/submit` is idempotent. Scoring runs server-side in one transaction: single-choice = marks if correct, negative marks if wrong, 0 if blank; multi-choice = full marks only for an exact set match (no partial credit in v1); total floored at 0; ties broken by time taken, then submit time. `time_taken_seconds` is capped at the attempt window.
- **Expiry:** if the client disappears, the first read after expiry or a worker job marks the attempt `expired` and scores answers saved before expiry. An expired attempt counts as used; admins can void an attempt with a reason (audit-logged).
- **Ranking:** best non-voided submitted attempt per student; order by `score DESC, time_taken_seconds ASC, submitted_at ASC, attempt_id ASC`; unique rank via `ROW_NUMBER()`. The student sees their own score immediately after submit. The leaderboard (rank, name, score, time — no email) becomes visible to students after `closes_at`; before that only "results pending". Computing a closed assessment's leaderboard is cached in `assessment_results` in the same transaction as closing.
- **Offline:** starting and answering require connectivity. This is an integrity rule, not a limitation to work around.

### 8.4 Mock and recruitment interviews

- **Slots:** approved interviewers (recruiters/mentors appointed by admin) publish `mock` slots; recruiters create `recruitment` slots for a shortlisted application. Publishing a slot in the past or overlapping another open slot is rejected.
- **Booking:** `POST /interviews` with idempotency key locks the slot row (`FOR UPDATE`), verifies `open` and not past, sets `booked`, and creates the interview plus a `room_name` (opaque UUID, not guessable). Two students racing for the last slot: one 201, one 409 `slot_taken`.
- **Cancellation policy (assumption):** student or interviewer may cancel up to 2 hours before start; inside 2 hours only the interviewer or admin can cancel; both parties are notified either way. Cancelling reopens the slot unless it is already in the past.
- **Joining:** `POST /interviews/{id}/token` checks the caller is a participant and `now` is between 15 minutes before start and 15 minutes after end; returns a LiveKit URL and a JWT scoped to that room, identity, name and grants, TTL 60 minutes. Before that window the app shows a countdown; after it, a reschedule message.
- **During the call:** the app uses `livekit_client` with camera on by default for video and mic muted until the student unmutes; network drop shows "Reconnecting…" and returns to the room if LiveKit allows. The app never records.
- **After the call:** LiveKit webhooks mark `completed` or `no_show`. The interviewer submits a scorecard within 48 hours; for mock interviews the student sees rating, strengths and improvements; for recruitment, the candidate sees only the outcome. Reminders go out 24 hours and 1 hour before start.
- **Privacy (assumption):** no recording in v1. If recording is added, it requires explicit consent from both participants at join time, a visible indicator, and a retention period.

### 8.5 Offers and certificates

- **Offer:** recruiter creates a draft from a `selected` application (stipend, start/end dates, terms PDF optional), sends it (status `sent`, expiry 7 days by default), and the application moves to `offer_sent`. Student accepts or declines in the app after a confirmation sheet; acceptance is final and moves the application to `offer_accepted`. A worker expires unanswered offers at `expires_at` and notifies both sides. Recruiters cannot silently withdraw a sent offer; an admin can, with audit.
- **Starting and completing:** after acceptance, the recruiter marks the internship started on/after `start_date` (`internship_active`) and completed on/after `end_date` (`completed`). Completion requires both dates; the student is notified at each step.
- **Certificate:** the `completed` transition enqueues a PDF job. The worker creates the PDF from a versioned HTML template with the student's name, internship title, company, dates, certificate serial, issue date, and a QR code linking to `/verify/{token}`. The random 256-bit token is shown only in the PDF/QR; only its SHA-256 hash is stored. The PDF goes to R2 under a private key; the student downloads it through a short-lived signed URL. One certificate per application.
- **Public verification:** `GET /verify/{token}` looks up the hash and returns `active` or `revoked` with name, internship title, company, dates and issue date; revoked shows only "This certificate has been revoked" plus the issue date. It never exposes email, phone, resume, student ID or user ID. Responses are rate-limited per IP; 404 for unknown tokens; no token enumeration possible.
- **Revocation:** admin-only, requires a reason, audit-logged, immediate on the verify page. The PDF already downloaded still shows the serial, but verification returns revoked.
- **Account deletion interaction (assumption):** deleting a student account revokes unclaimed certificates and removes personal details; already-shared certificates then verify as revoked. This is stated in the privacy notice.

### 8.6 Qualification and employer verification

- v1 verification is **document-based manual review**: the student uploads a marksheet/enrolment proof for an education record; the company uploads registration/GST or similar proof. Files are scanned before reaching the reviewer.
- `POST /verification-requests` creates a `pending` request and sets the subject to `pending`; admin approves or rejects with a note. Approval sets `verified`, the verified-by/at fields, and writes an audit log. Rejection notifies the applicant with the note so they can fix and resubmit.
- No direct integration with AICTE, ABC, universities or government databases. That is a partnership/legal project, not a backlog item.
- In Phase 1, companies are `unverified` and their published internships carry a visible "Employer not yet verified" badge. Phase 2 turns on admin review and, if desired, a feature flag that requires company verification before publishing; existing postings keep their badge until reviewed.

### 8.7 Notifications

Triggers: application submitted (recruiter), status changed (student), interview booked/rescheduled/cancelled/reminder (both), offer received/expiring (student), offer response (recruiter), verification decision (applicant), certificate issued (student), new internship matching a saved alert (student), account security events (email always).

Delivery: outbox event → notification row (in-app) → push to active device tokens → email for critical types. Preferences are per type; security and legal emails cannot be disabled. Push payloads contain only `type` and IDs — no names, scores or status text in the OS notification body beyond a generic title, so lock-screen previews do not leak details.

---

## 9. API surface

All routes are under `/api/v1`. `S` = student, `R` = recruiter/company member, `A` = admin/verifier, `P` = public.

| Area | Routes | Phase |
|---|---|---|
| Auth | `POST /auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/verify-email`, `/auth/resend-verification`, `/auth/forgot-password`, `/auth/reset-password` | 1 |
| Profile | `GET/PUT /me`, `GET/PUT /me/profile`; CRUD `/me/educations`, `/me/skills`, `/me/projects`, `/me/experiences`, `/me/resumes` | 1 |
| Files | `POST /files` (pre-signed PUT + file id), `POST /files/{id}/complete`, `GET /files/{id}/download-url` | 1 |
| Internships (S) | `GET /internships` (filters: `q`, `city`, `workMode`, `commitment`, `minStipend`, `sector`, `skill`, `pageCursor`), `GET /internships/{id}`, `POST /internships/{id}/eligibility-check`, `PUT/DELETE /internships/{id}/saved` | 1 |
| Alerts (S) | `GET/POST /me/alerts`, `PATCH/DELETE /me/alerts/{id}` | 2 |
| Applications (S) | `POST /internships/{id}/applications`, `GET /me/applications`, `GET /applications/{id}`, `POST /applications/{id}/withdraw` | 1 |
| Recruiter | `POST /recruiter/companies`, `GET/PUT /recruiter/company`; `GET/POST /recruiter/internships`, `GET/PATCH /recruiter/internships/{id}`, `POST /recruiter/internships/{id}/publish`, `/close`, `/reopen`; `GET /recruiter/internships/{id}/applications`, `GET /applications/{id}`, `PATCH /applications/{id}/status` | 1 |
| Verification | `POST /verification-requests`, `GET /me/verification-requests`; `GET /admin/verification-requests`, `POST /admin/verification-requests/{id}/decision`; `POST /admin/companies/{id}/verify` | 2 |
| Admin | `GET /admin/users`, `GET /admin/internships`, `POST /admin/internships/{id}/moderation`, `GET /admin/audit-logs` | 2 |
| Assessments | `GET /assessments`, `GET /assessments/{id}`, `POST /assessments/{id}/attempts`, `GET /attempts/{id}`, `PATCH /attempts/{id}/answers`, `POST /attempts/{id}/submit`, `GET /assessments/{id}/leaderboard`, `GET /me/results`; admin CRUD `/admin/assessments`, `/admin/assessments/{id}/questions`, `/admin/assessments/{id}/publish` | 3 |
| Interviews | `GET /interview-slots`, `POST /interviews`, `GET /interviews`, `GET /interviews/{id}`, `POST /interviews/{id}/token`, `POST /interviews/{id}/cancel`, `POST /interviews/{id}/feedback`; `POST /recruiter/interview-slots`, `POST /interviews/{id}/scorecard`; LiveKit webhook `/webhooks/livekit` | 4 |
| Offers | `POST /applications/{id}/offers`, `POST /offers/{id}/send`, `GET /me/offers`, `GET /offers/{id}`, `POST /offers/{id}/accept`, `POST /offers/{id}/decline` | 5 |
| Completion + certificates | `POST /applications/{id}/start`, `POST /applications/{id}/complete`, `GET /me/certificates`, `GET /certificates/{id}`, `GET /certificates/{id}/download-url`, `POST /admin/certificates/{id}/revoke`, `GET /public/verify/{token}` (P) | 5 |
| Notifications | `GET /me/notifications`, `POST /me/notifications/{id}/read`, `POST /me/devices`, `DELETE /me/devices/{id}`, `GET/PUT /me/notification-preferences` | 2 |
| Platform | `GET /app-config`, `GET /healthz`, `GET /readyz` | 1 |

API contract detail (request/response schemas, examples) lives in the generated OpenAPI file once `services/api` exists. The table above fixes the shape; field-level details are settled there before each phase starts.

---

## 10. Security, privacy and compliance

- **Authentication:** Argon2id password hashing; email verification before applying/posting; access JWT 15 minutes signed with a rotated key; refresh token 30 days, hashed at rest, rotated on every use, reuse detection revokes the whole session family. Login and password-reset endpoints are rate-limited per account and IP; responses do not reveal whether an email exists.
- **Authorization:** role guard + object ownership in services. Students can read only their own profile, applications, attempts, offers and certificates. Recruiters act only for their company's internships and applications. Recruiters on the same company share applicant access; contact details stay masked until shortlist. Admin actions require a specific `admin_scope` and are audit-logged. No authorization decisions in the client.
- **Transport and secrets:** TLS everywhere; HSTS on the API; secrets only in the host secret store (`DATABASE_URL`, `REDIS_URL`, `JWT_PRIVATE_KEY`, `LIVEKIT_API_KEY/SECRET`, `FCM_SERVICE_ACCOUNT`, `RESEND_API_KEY`, `R2_ACCESS_KEY/SECRET`, `SENTRY_DSN`). CI uses short-lived tokens. No secret is compiled into a Flutter build: only non-secret `--dart-define` values (API base URL, Sentry DSN, environment) are injected, and release builds are checked for accidentally embedded keys.
- **Uploads:** pre-signed PUT restricted by content type and 5 MB limit (resume/proof) or 2 MB (avatar/logo); server verifies magic bytes, SHA-256 and size on completion; the file is quarantined until ClamAV scan in the worker reports clean; infected files are deleted and the uploader notified. Downloads go through 5-minute signed URLs. PDFs are rendered only from server-controlled HTML (no user HTML injection).
- **Abuse controls:** per-user and per-IP rate limits on auth, eligibility preview, file upload, public verification and application submission; generic error messages on auth; audit log for admin and recruiter status overrides; feature-flag kill switch for posting creation and live video.
- **Privacy and Indian DPDP Act 2023 (working posture, legal review required):** clear notice at signup of what is collected and why; consent for optional processing (e.g. video recording if ever enabled); data minimization (no date of birth, no government ID, no location); purpose limitation; in-app account deletion with immediate disable and purge within 30 days except audit records required by law; certificates revoked on account deletion; breach notification process; data stored in Indian regions (Neon `ap-south-1`, Fly `bom`, Upstash `ap-south-1`; R2 location chosen as close to India as available). A DPO contact and grievance officer are published before launch.
- **Video privacy:** no recording by default; tokens are short-lived and room-scoped; room names are unguessable; participants see a pre-join device check.
- **Store compliance:** Google Play Data Safety and Apple privacy labels filled from the actual data map; in-app account deletion; no unnecessary permissions; target API level current at release; privacy policy and terms URLs; age/content rating; no misleading listing claims (e.g. no claim of government affiliation or AICTE certification unless actually granted).

---

## 11. Reliability, performance and observability

**Year-1 planning assumptions (to validate with real usage):** 50,000 registered students, 2,000 recruiters, 2,000 live internships, peak 500 concurrent app users, 1,000 concurrent test-takers during a campus drive, 100 concurrent video interviews, 50k applications in a peak month.

| SLO | Target |
|---|---|
| API availability (monthly) | 99.5% (excludes planned maintenance announced in-app) |
| Read latency p95 (server-side, feed/detail) | < 300 ms |
| Write latency p95 (apply, status change) | < 600 ms |
| Eligibility preview p95 | < 400 ms |
| Test answer autosave p95 | < 500 ms; p99 < 1 s |
| Test submit / result p95 | < 2 s |
| Crash-free sessions | ≥ 99.5% per app |
| Push/email event delivery (excluding provider outage) | 99% within 60 s |
| Outbox lag | < 30 s steady state; alert at > 2 min |
| RPO / RTO | RPO ≤ 15 min (Neon PITR + R2 versioning); RTO ≤ 2 h with runbook |

Design choices serving those targets:

- Postgres connection pooling (Neon pooler / PgBouncer); read-only queries for feed/search; no N+1 queries (Prisma includes narrowed to needed columns).
- Feed search stays in Postgres with GIN/trigram indexes through v1; move to OpenSearch only if postings exceed roughly 100k or search p95 exceeds target.
- Tests: answers are tiny writes; scoring is a single transaction. If concurrent test-takers exceed 5,000, scale API instances and isolate assessment routes with a separate rate limit/bulkhead before considering a service split.
- Static assets, fonts and illustrations are bundled in the app; company logos and avatars are cached with `cached_network_image`, sized on upload (thumbnail variants).
- Cold start: refresh-token check and `/app-config` run in parallel; shell renders with cached profile while the feed revalidates.
- Low-end devices: release builds with obfuscation and split ABI; no heavy animation libraries; image decode sizes bounded; target < 30 MB base APK before assets (measure at first release).

Observability:

- Sentry for Flutter crashes and API exceptions, release-tagged by app + version + flavor; source maps/dSYMs uploaded in CI; `beforeSend` strips tokens, emails and resume text.
- OpenTelemetry traces on the API: HTTP → service → SQL spans; `trace_id` returned in Problem Details and logged with the request id.
- Structured JSON logs with no PII; audit logs are in the database, not in log streams.
- Dashboards: request rate/errors/p95 per route, DB connections and slow queries, outbox lag, job failures, FCM/email failure rate, test submit failures, LiveKit join failures, crash-free rate by app version, signup → profile complete → first application funnel.
- Product analytics events (no PII): `signup_completed`, `profile_completed`, `internship_viewed`, `eligibility_checked`, `application_submitted`, `application_status_viewed`, `test_started`, `test_submitted`, `interview_booked`, `interview_joined`, `offer_received`, `offer_responded`, `certificate_issued`, `certificate_verified`. User id is an internal random id, never email/phone.

Backups and recovery: Neon point-in-time restore (7 days minimum) plus daily logical dump to R2 with a 30-day lifecycle; R2 versioning and lifecycle for deleted files; quarterly restore drill; documented runbook for "API down", "worker down", "bad migration", "provider outage" and "leaked secret".

---

## 12. Environments, CI/CD and testing

- **Local:** Docker Compose for Postgres + Redis (and optional MinIO/LiveKit dev); API runs with `pnpm dev`; apps run on emulator/device against `http://10.0.2.2:3000` (Android emulator) or LAN IP. `.env.example` lists names only.
- **Staging:** auto-deploy on merge to `main` after checks; Fly.io `bom`, Neon branch/staging DB, staging R2 bucket, LiveKit staging project, separate FCM app IDs. Seeded only by an explicit dev seed script; seed data is labelled and never copied to production.
- **Production:** manual tag/release workflow; migrations run as a pre-deploy release command using expand-contract (add nullable column → backfill → dual read/write if needed → drop in a later release); rollback is redeploy of the previous image plus reversible migrations only.
- **API CI:** lint, typecheck, unit tests, e2e tests against service containers (Postgres + Redis), Prisma migration check (`migrate diff --exit-code`), OpenAPI generation diff check, Docker build.
- **Flutter CI:** `flutter analyze`, `dart format --output=none --set-exit-if-changed .`, `flutter test` (unit + widget + golden for design-system components), debug APK for staging, AAB for production tags, upload APK to Firebase App Distribution for internal testers. Integration tests (`integration_test`) on an Android emulator for sign-up → apply → status and test start → submit. iOS jobs are added when a macOS runner and Apple account are available.
- **Test coverage expectations:** eligibility engine table-driven tests (every operator, combinator, missing facts, unknown facts rejected at save), application state-machine transition matrix, apply concurrency and deadline race, test scoring/expiry/duplicate-submit/ranking ties, slot-booking race, certificate token hashing and revocation, authorization tests per role (student cannot read another's application, recruiter cannot act outside their company, public verify leaks nothing).
- **Release checklist:** run staging smoke journey on a physical Android device, verify force-update config, privacy policy and data safety, crash-free baseline on internal track, then promote.

---

## 13. Design system and screens

### 13.1 Tokens

Semantic names, defined once in `packages/design_system` and used by all apps. Light and dark mode both exist.

| Token | Light | Dark | Use |
|---|---|---|---|
| `bg` | `#F7F5F0` | `#0E1512` | App background (warm paper / near-black green) |
| `surface` | `#FFFFFF` | `#151F1B` | Cards, sheets, inputs |
| `text` | `#17201C` | `#E9EFEA` | Primary text |
| `muted` | `#5A655F` | `#A6B3AC` | Secondary text, metadata |
| `accent` | `#0B5D4B` | `#6BD3B4` | Primary actions, links, eligible state |
| `onAccent` | `#FFFFFF` | `#06251D` | Text/icons on accent |
| `border` | `#D9D4C7` | `#2B3833` | Dividers, input borders |
| `danger` | `#B42318` | `#FFB4AB` | Errors, rejected, destructive |
| `warning` | `#8A4B08` | `#F5C36B` | Deadlines soon, pending review |
| `focus` | `#0B5D4B` | `#6BD3B4` | Focus ring (2dp, 2dp offset) |

Measured contrast (WCAG 2.x, sRGB): all text/background pairs in the table are **at least 5.57:1** — the lowest is `muted` on light `bg` (5.57:1), and `text` on `surface` is 16.67:1 light / 14.47:1 dark. `accent` on `bg` is 7.19:1 light / 10.22:1 dark; `onAccent` on `accent` is 7.83:1 light / 8.99:1 dark. These values were computed from the hex codes above and must be re-checked whenever a token changes.

Imagery direction: the product is data-led, so there are no decorative hero photos. Company logos and student avatars use uploaded images with a typographic initial fallback; the receipt uses stamped type and simple geometric marks drawn in Flutter; icons come from one Lucide-style set at 20/24dp. This avoids stock-photo filler and keeps the app light on low-end phones.

### 13.2 Type, spacing, radii, elevation, motion

- **Display face:** Fraunces (600/700, optical size on) for screen titles, internship titles and the eligibility stamp. **Text face:** Public Sans (400/500/600) for body, labels, inputs and data. Both are OFL fonts bundled in the app (no runtime font download).
- **Type scale (6 steps):** 40/44 display; 28/34 screen title; 20/26 section; 16/24 body; 14/20 label; 12/16 caption. Tighten tracking (-1%) on display/title only. Body width capped around 60–75 characters in long text; tabular numerals for stipend, CGPA, scores, ranks, dates and counts.
- **Spacing (4/8 basis):** 4, 8, 12, 16, 24, 32, 48. Screen gutter 16 on phones, 24 on tablets. Groups use 8 inside, 24 between.
- **Radii:** 12 (controls, fields, chips) and 24 (cards, sheets, the receipt). No other radii.
- **Elevation:** level 1 shadow `0 1 2 rgba(23,32,28,0.08)` for cards; level 2 `0 8 24 rgba(23,32,28,0.12)` for sheets/menus. Dark mode uses surface tint instead of heavy shadows.
- **Motion:** 120–200 ms for state feedback, 240–320 ms for layout/sheet transitions; transform and opacity only; ease-out to enter, ease-in to exit. One signature moment per page at most (the receipt stamp). `MediaQuery.disableAnimations` / reduced motion shows the final state immediately.
- **Accessibility:** text scales with system settings up to 200% (no fixed-height buttons; labels wrap); 48dp Android / 44pt iOS minimum targets; icon-only buttons have semantic labels; color is never the only signal (icon + text for pass/fail/status); focus order follows visual order.

### 13.3 States and components

Core components: `AppButton` (primary, secondary, ghost, destructive; loading and disabled), `AppTextField` (label, helper, error, character count), `StatusPill` (application/offer/interview states), `EligibilityReceipt`, `InternshipCard` (company, title, mode, stipend, deadline, badge), `ApplicationTimeline`, `EmptyState` (illustration mark + one action), `ErrorState` (message + retry), skeleton loaders matching final layout, `OfflineBanner`, `ConfirmSheet`, `FileUploadTile` (progress, scan pending, retry), `ScoreRing`/leaderboard rows, `StatTile`.

Rules: skeletons mirror final layout to avoid shift; empty states always offer a next step ("Complete your profile to check eligibility"); errors keep what the user typed; destructive actions use a confirmation sheet; loading buttons prevent double submit and keep their width.

### 13.4 Screen inventory (one job each)

| App | Screen | One job | Phase |
|---|---|---|---|
| Student | Welcome / Sign in / Create account | Get into the right account with the least friction | 1 |
| Student | Profile setup and editor | Capture the facts eligibility depends on (education, skills, resume) | 1 |
| Student | Home feed | Show internships worth opening now, with search entry | 1 |
| Student | Search and filters | Narrow by role, city, remote, stipend, commitment, skill | 1 |
| Student | Internship detail + Eligibility Receipt | Decide "can I apply, and what is missing?" | 1 |
| Student | Apply sheet | Confirm resume/note and submit once | 1 |
| Student | My Applications + timeline | Answer "where does each application stand?" | 1 |
| Student | Saved | Revisit shortlisted opportunities | 1 |
| Student | Tests list / Instructions / Player / Result | Practise under real timing and see an honest score | 3 |
| Student | Interviews list / Detail / Pre-join / Call / Feedback | Join on time and know what happens next | 4 |
| Student | Offer detail | Accept or decline with clear terms | 5 |
| Student | Certificates + detail | Download and share proof of completion | 5 |
| Recruiter | Sign in / Company onboarding | Set up the hiring organisation | 1 |
| Recruiter | Internships list | See what is live, draft, closed and what needs attention | 1 |
| Recruiter | Internship editor + eligibility builder | Publish a clear role with fair, explainable criteria | 1 |
| Recruiter | Applicants list + applicant detail | Decide who to shortlist, with profile and resume at hand | 1 |
| Recruiter | Interviews / schedule / scorecard | Run interviews and record a decision | 4 |
| Recruiter | Offer editor / status | Send correct terms and see the response | 5 |
| Recruiter | Company profile + verification | Present the company and earn the verified badge | 1–2 |
| Admin | Review queue + request detail | Verify or reject with a clear note | 2 |
| Admin | Certificates + revoke | Issue oversight and revoke with reason | 5 |
| Admin | Assessments (authoring) | Build fair timed tests without leaking answers | 3 |
| Admin | More: users, postings, audit log | Moderate and investigate | 2 |

Every screen is reachable from the navigation or a primary action on a built screen in its phase; no dead links to unbuilt phases.

---

## 14. Risks, assumptions and open questions

| Item | Type | Default / mitigation |
|---|---|---|
| Report is a literature review, not a validated spec | Risk | Build the core loop first; validate with real students/recruiters before Phase 3; keep scope in phases |
| Manual verification does not scale and can be gamed | Risk | Clear evidence checklist, audit log, verified badges; sample audits; automated document checks are a later project |
| Mock-test cheating | Risk | Server timing, per-attempt question order, one attempt, leaderboard after close; no proctoring claim in v1 |
| LiveKit Cloud cost/outage | Risk | No recording, slot limits per interviewer, self-host LiveKit as a later option; reschedule path in UI |
| Push/Firebase setup needs accounts and config files | Dependency | Owner creates Firebase projects and shares config through CI secrets; Phase 2 start is blocked until then |
| No Flutter/Android toolchain on the current Windows machine | Dependency | Install Flutter + Android SDK locally or run the build in a cloud workspace; no APK can be produced until one exists |
| iOS requires macOS + Apple Developer account | Dependency | Keep code iOS-ready; schedule TestFlight when both exist |
| Low-end Android devices (2–4 GB RAM) | Risk | Bundle fonts/icons, bound image sizes, test on a real low-end device, measure APK size at first release |
| Data residency with R2 | Assumption | Use nearest available R2 location; if strict India-only storage is required, swap the storage adapter to an India-region S3-compatible bucket |
| Email-only auth in Phase 1 | Assumption | Add phone OTP when SMS budget and provider are chosen |
| One attempt per mock test by default | Assumption | Configurable per assessment; expired attempt counts as used |
| Negative marking off by default | Assumption | Optional per assessment; score floored at 0 |
| Interview cancellation cut-off | Assumption | 2 hours before start; configurable server-side |
| Offer validity | Assumption | 7 days by default; configurable per offer |
| Account deletion and certificates | Assumption | Delete revokes certificates so verification shows revoked; disclose in privacy notice |
| Product name | Open | "InternTrack" is a working name only; rename before store listing |
| Android-first distribution | Assumption | Android APK/AAB first; iOS code and CI job enabled when a Mac is available |
| English-only UI | Assumption | Strings externalized; Hindi and other languages after launch feedback |

---

## 15. Phase summary

The detailed deliverables and acceptance lines are in `PLAN.md`.

| Phase | Theme | Flagship outcome |
|---|---|---|
| 1 | Foundation and the two-sided core loop | Student app + Recruiter app + API: post, discover, eligibility receipt, apply, shortlist |
| 2 | Trust layer, admin app and notifications | Admin/Verifier app, document verification, moderation, push and inbox, production environment |
| 3 | Mock tests, scoring and ranking | Timed assessments, server scoring, leaderboard, test score visible to recruiters |
| 4 | Mock interviews and final selection | LiveKit video interviews, booking, feedback, recruiter scorecard and outcome |
| 5 | Offers, certificates, verification and launch | Offer accept/decline, completion certificate, public verify page, Play internal testing and production release |
