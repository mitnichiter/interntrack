# InternTrack walkthrough and verification

This guide walks through the implemented student, recruiter, and administrator journeys. It distinguishes live backend assertions, browser observations, and features that are not deployed or implemented. A successful build is not proof that every external integration works.

## Design reference

The interface follows the supplied video: charcoal surfaces, geometric Outfit typography, capsule controls, circular actions, layered lavender/yellow/coral cards, and inset navigation. The light theme preserves the same geometry.

- [Design-language analysis](../design-reference/DESIGN-LANGUAGE.md)
- [Contact sheet](../design-reference/contact-sheet.jpg)
- [All 210 exported frames](../design-reference/exported-frames.zip)
- [Student home](screenshots/student-home.png)
- [Administrator workspace](screenshots/admin-dashboard-mobile.png)

The app does not copy the reference's shipping brands, watermark, barcode, or nonfunctional scanning controls.

## Get the Android app

Download the [successful APK artifact](https://github.com/mitnichiter/interntrack/actions/runs/51896760553/artifacts/17891274297) from the private repository. Extract `app-release.apk`, transfer it to an Android device, and install it. Android might require permission to install from that download source. The [Actions run](https://github.com/mitnichiter/interntrack/actions/runs/51896760553) passed all 37 tests and produced the 58.2 MB APK.

The artifact uses the existing development/debug signing configuration even though Flutter builds it in release mode. It targets the configured development Supabase project. It is not a production-store-signed release. Installation and operation on a physical Android device have not been verified here.

## Simulated case

The isolated test case uses fictional users and a generated Northstar Studio company. Assertions exercise real Supabase Auth, Postgres RPCs, RLS, and private Storage—not a mock backend. Generated credentials are never included in these reports. The temporary users, documents, companies, and associated records were cleaned up afterward; these demonstration logins no longer exist.

### 1. Establish student and employer identity

1. Create Asha and Dev student accounts. Sign in and refresh their sessions.
2. Save profile details, education, skills, and private PDF resumes.
3. Upload education proofs; verify that another student cannot download them.
4. Create recruiter Riya's company, update its profile, and request company verification.
5. As administrator Aditi, review education and company submissions. Exercise rejection with a reason, resubmission, and approval.

**Verified:** role/bootstrap identity, profile readback, document download policies, verification status, and review queues. The browser displayed verified education, private-document metadata, company verification, and editable forms. Editors inspected without saving were canceled.

### 2. Publish and discover opportunities

1. Create three internship postings with real role, location, stipend, skill, and deadline fields.
2. Publish postings; edit an allowed field and exercise closing/reopening.
3. Search using text, city, work mode, commitment, stipend, and skill filters.
4. Save the same posting twice. Confirm one saved record, then unsave it.
5. Evaluate eligibility using verified education, skills, and the current resume.
6. Report a fixture posting. As administrator, dismiss the report, pause/remove the posting, and restore it.

**Verified:** published visibility, filtered search, idempotent saving, eligibility receipts, moderation visibility, and audit records. The student browser opened an opportunity, displayed eligibility, and saved/removed it through the actual controls.

### 3. Apply and manage the pipeline

1. Apply as Asha with an idempotency key.
2. Use Dev's separate application to withdraw and reapply with a new key.
3. Check the old withdrawn record and new submitted record.
4. As recruiter, move Asha through review and shortlist using the expected application version.
5. Exercise duplicate submissions, deadline races, stale versions, invalid transitions, and company isolation through the regression suite.

**Verified:** live application transitions, histories, idempotency, race behavior, and authorization. Browser inspection exposed two existing client bugs: student applications and recruiter postings expected an `items` wrapper although their RPCs return arrays. Both parsers are corrected and have offline regression tests. The retained browser screenshots/reports capture the pre-fix empty lists; a final post-fix browser rerun was not performed before local builds were stopped in favor of Actions. Do not interpret those screenshots as final-build proof of the corrected lists.

### 4. Assess and interview

1. As administrator, author an assessment, add questions, publish it, and attach it to a posting.
2. Start an attempt as Asha; autosave answers, resume, and submit.
3. Check server scoring, explanations, leaderboard, and recruiter-visible scores.
4. Use Dev for a failing attempt.
5. Create mock-interview slots, book/cancel/reopen a slot, and complete mock feedback.
6. Schedule/cancel/reschedule a recruitment interview. Complete it with a selection recommendation and feedback.

**Verified:** scoring, answer privacy, attempt locking, ranking, slot lifecycle, feedback, and application advancement. The browser completed Asha's second attempt through the actual player: **100%, 5/5 marks, two correct answers**, with answer explanations. It displayed Asha's recruitment feedback and Dev's completed mock feedback and failing assessment.

### 5. Offer, complete, and verify

1. Send Asha an offer after selection. Inspect it as both student and recruiter.
2. Accept the offer and confirm internship start.
3. Complete the internship with permitted actual dates; verify certificate issuance.
4. Use Dev's separate selected application to decline an offer.
5. Verify the certificate anonymously, confirm private fields are absent, and test an unknown token.
6. As administrator, revoke the certificate with a reason. Verify that public lookup now reports revocation.

The test accelerates the lifecycle using dates accepted by the real RPCs; it does not force application states through service-role writes.

**Verified:** accepted/declined offers, active/completed transitions, certificate issuance, privacy, and revocation. Browser evidence includes accepted/declined offer screens and revoked certificate/public lookup. Certificate PDF generation is not implemented.

### 6. Notifications, privacy, and administration

1. Inspect notifications generated for each role.
2. Check unread counts, mark one/all read, and verify persistence and isolation.
3. Inspect real administrator totals and the generated audit trail.
4. Open privacy/terms pages and review profile/skills/education forms.
5. Delete a dedicated disposable account and verify removal of its Auth user and profile.
6. Clean up all remaining fixture resources.

**Verified:** live notification ownership/read state, dashboard/audit data, account deletion, and cleanup. Browser checks covered notifications, legal pages, administration routes, assessment editing restrictions, slots, certificate registry, and expandable audit details.

## Executed verification

| Verification | Observed result |
| --- | --- |
| `node scripts/db.mjs test` | 2 SQL suites passed: 72 eligibility assertions + 681 transition assertions |
| `node scripts/e2e.mjs` | 19 passed, 0 failed |
| `node scripts/walkthrough.mjs --keep-fixtures` | 159 passed, 0 failed; external/unimplemented items separately classified |
| `node scripts/walkthrough.mjs --cleanup` | 29 passed, 0 failed |
| Reference UI widget tests | 33 passed across mobile/desktop, light/dark, large text, validation, navigation, and shared components |
| Final raw-array parser regressions | All 4 passed in Actions; 37 total UI/repository tests passed |
| Physical Android installation/video calls | Not verified |
| `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` | Passed with 36 warning/info findings and no analysis errors |
| `flutter build apk --release --no-pub --dart-define-from-file=...` in Actions | Passed; 58.2 MB development APK uploaded |

Detailed evidence:

- [Safe lifecycle assertion results](walkthrough-results.json)
- [Student browser report](student-browser.json)
- [Recruiter browser report](recruiter-browser.json)
- [Administrator browser report](admin-browser.json)
- [Successful Actions build and artifact evidence](actions-build.json)
- [Local build/cache cleanup proof](local-build-cleanup.json)

## Limits—not an entire-project green claim

- The public certificate **RPC** works, but the separate HTML Verify Edge Function was unavailable.
- Email outbox records were generated. Email-worker deployment and actual provider delivery were unavailable; no delivered-email claim is made.
- Account export, push delivery, and certificate PDFs are not implemented.
- Interview scheduling/feedback was verified; actual external video/audio connection was not.
- Existing-assessment question editing was locked after attempts, as intended. Browser checks did not create a new assessment to unlock question editing; API authoring assertions cover that contract.
- Existing analyzer warnings/deprecations are not hidden. Actions permits those existing findings while still failing on analysis errors.

## Reproduce safely

For an authorized development backend, run the following from the repository root:

```sh
node scripts/db.mjs test
node scripts/e2e.mjs
node scripts/walkthrough.mjs --keep-fixtures
node scripts/walkthrough.mjs --cleanup
```

These commands create/delete real development resources. Supply credentials through the environment or ignored `.env.local`; never put privileged credentials in Flutter configuration or GitHub source. Use `--keep-fixtures` only while inspecting the generated case, and always finish with cleanup.

APK builds run in `.github/workflows/android-apk.yml`, with `SUPABASE_URL` and `SUPABASE_ANON_KEY` stored as repository Actions secrets. Local downloaded toolchains, generated build outputs, and caches are intentionally not retained.
