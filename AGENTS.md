# Repository Guidelines

## Project Overview

InternTrack is a role-aware internship platform for students, recruiters, and administrators. It covers profiles, eligibility, applications, assessments, interviews, offers, certificates, and trust/moderation workflows. Use these guidelines when changing the implemented app and backend; `docs/system-design.md` describes an aspirational three-app/NestJS architecture, not this implementation.

## Architecture & Data Flow

- One Flutter app talks directly to Supabase Auth, Postgres RPCs, and private Storage. There is no implemented NestJS service or separate app per role.
- `app/lib/main.dart` initializes Supabase from compile-time defines. Its root gate observes auth, calls `get_bootstrap`, and selects the student, recruiter, or admin shell from the returned profile.
- Request flow: screen → Riverpod-provided `AppRepository` → Supabase RPC → SQL validation/mutation → JSON → typed model factory. Keep business rules and authorization in Postgres, not only in widgets.
- Riverpod injects the client/repository and small revision counters. Screens use local `setState` and `AsyncView<T>`/`FutureBuilder`; do not assume a global notifier/cache layer.
- SQL migrations contain executable business logic, RLS, grants, and storage policies. Later migrations replace earlier functions; check the latest definition before editing behavior. Privileged functions generally use `SECURITY DEFINER` with an empty `search_path` and explicit role/ownership checks.
- Eligibility is recalculated when applying. Preserve idempotency keys, application version checks, status transitions, and database uniqueness/locking guarantees. Recruiter permissions depend on company membership, not just a UI role.
- `verify` serves public certificate verification through a restricted RPC. `process-outbox` handles email delivery separately and requires server-side credentials/Resend configuration.

## Key Directories

- `app/lib/`: role shells and feature screens in flat Dart files; `assessments.dart`, `interviews.dart`, and `offers_certificates.dart` hold cross-role workflows.
- `supabase/migrations/`: ordered schema, policies, and RPC implementations; treat these as backend source.
- `supabase/tests/`: executable SQL regression suites, not pgTAP.
- `supabase/functions/`: Supabase Edge Functions; deployment is separate from running Flutter.
- `scripts/`: dependency-free Node `.mjs` database and live API tooling.
- `app/config/`: compile-time environment configuration and staging/production examples. `.tools/` and `.tmp/` are local tooling/cache areas, not product source.

## Development Commands

Run Flutter commands from `app/` with the Flutter SDK on `PATH`:
Prefer the GitHub Actions **Android APK** workflow for APK builds; do not download local Android/Flutter toolchains or recreate build caches unless explicitly requested. Configure repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY`, then dispatch `.github/workflows/android-apk.yml`.


```sh
flutter pub get
flutter analyze
dart format --output=none --set-exit-if-changed lib
flutter run -d web-server --web-hostname=127.0.0.1 --web-port=8080 --dart-define-from-file=config/dev.json
flutter build web --dart-define-from-file=config/dev.json
flutter build apk --debug --dart-define-from-file=config/dev.json
```

The web-server command prints the URL to open in your browser. `app/web/index.html` is the Flutter browser host. For Android, select a device/emulator with `flutter run --dart-define-from-file=config/dev.json`.

Run backend commands from the repository root:

```sh
node scripts/db.mjs apply
node scripts/db.mjs test
node scripts/db.mjs sql SQL_FILE
node scripts/e2e.mjs
```

Replace `SQL_FILE` with a SQL file path. These commands target the configured remote Supabase project. `apply` executes sorted migrations and records versions in `private.applied_migrations`; it is not a local database reset. Run E2E only against an intended test project: it creates/deletes real users, companies, postings, and files.

## Code Conventions & Common Patterns

- Dart: `UpperCamelCase` types, `lowerCamelCase` members, `_private` helpers, and typed `fromJson` models. Reuse `models.dart`/`models_extra.dart` conversion helpers; their tolerant defaults do not replace server validation.
- Reuse `app/lib/ui.dart` for the reference-driven charcoal/violet design, accent cards, and floating navigation. Keep light/dark themes, pill controls, bundled Outfit typography, and responsive behavior consistent. Visual evidence and adaptation rules are in `reports/design-reference/DESIGN-LANGUAGE.md`; do not introduce a second theme system.
- Add data access to `AppRepository`; keep RPC names and `p_*` parameters aligned with SQL. Follow existing trimming/blank-to-null handling.
- Async UI actions use loading state, `try/catch`, and `mounted` checks before UI updates. Reuse `friendlyError`, `showMessage`, and `AsyncView` retry/reload behavior. Dispose controllers and subscriptions.
- Refresh affected views/revision counters after mutations; handle stale-version/state-conflict responses rather than bypassing backend checks.
- Keep resume/proof uploads private and scoped to the user's UUID folder. Follow existing upload → associate-by-RPC → cleanup patterns; do not replace them with public URLs or unrestricted table writes.
- Follow `flutter_lints` and `dart format`. `analysis_options.yaml` disables several const-preference rules and `sort_child_properties_last`; do not introduce unrelated style churn.

## Important Files

- `app/lib/main.dart`: initialization, auth lifecycle, and role routing.
- `app/lib/repository.dart`: Riverpod dependencies and Supabase API boundary.
- `app/lib/core.dart`: compile-time configuration, error translation, theme, and formatting helpers.
- `app/lib/ui.dart`: shared design tokens and branded presentation primitives.
- `app/lib/widgets.dart`: shared async/loading/error UI.
- `app/pubspec.yaml`, `app/pubspec.lock`, `app/analysis_options.yaml`: dependencies, resolved SDK constraints, and lint policy.
- `app/assets/fonts/`: bundled Outfit variable font and its SIL Open Font License; no runtime font downloads.
- `scripts/lib/supabase.mjs`: environment loading, Management API access, and key resolution.
- `PLAN.md`: implementation status; verify claims against source rather than treating planned work as shipped.

## Runtime/Tooling Preferences

- Use Flutter/Dart and `flutter pub`; preserve `app/pubspec.lock`. The manifest allows Dart `^3.12.0`/Flutter `>=3.41.0`, but the lockfile requires Dart `>=3.14.0`/Flutter `>=3.47.0`.
- GitHub Actions pins Flutter 3.50.4 and provisions Java/Android tooling on the runner. Local downloaded toolchains and generated caches are not retained. Release builds use the project's debug signing configuration and are development artifacts, not production-store signing.
- Node scripts use built-in APIs including `fetch`; no root `package.json`, JS lockfile, or npm/Bun dependency installation is configured.
- Flutter reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` through `--dart-define-from-file`. Keep service-role and Management API credentials out of Flutter defines, source, and logs.
- Backend scripts load `.env.local` or process variables. Database operations need `SUPABASE_PROJECT_REF` and `SUPABASE_ACCESS_TOKEN` (or `SUPABASE_API_KEY`). E2E needs URL/anon/service-role credentials or Management API credentials to resolve them. Never expose secret values in documentation or command output.

## Testing & QA

- `.github/workflows/android-apk.yml` runs both `test/ui_redesign_test.dart` and `test/repository_application_test.dart`, analyzes the app, and builds the APK. Locally, the equivalent focused command is `flutter test test/ui_redesign_test.dart test/repository_application_test.dart`. No coverage threshold is enforced; do not infer full coverage from a successful build.
- `node scripts/db.mjs test` runs eligibility validation/evaluation and application transition-matrix SQL suites.
- `node scripts/e2e.mjs` covers live Auth/REST/RPC/Storage journeys, RLS and recruiter isolation, eligibility, optimistic versions, duplicate applications, and deadline/concurrency cases. It attempts cleanup in `finally`; cleanup is not a reason to use production.
- `node scripts/walkthrough.mjs` exercises an isolated cross-role feature lifecycle against the configured development backend. `--keep-fixtures` retains private browser fixtures under `.tmp/`; finish with `--cleanup`. The script refuses to mutate a backend that does not match `app/config/dev.json`.
- Match verification to the change: analyze Dart, exercise affected backend suites for SQL/RPC changes, and inspect the actual rendered surface for UI changes. Existing backend tests do not establish coverage for every later feature.
- Follow `.mlai/CONVENTIONS.md`: claim a test/build/fix passes only after running it in the same task; quote the command and result. Otherwise state `Not verified:`.
