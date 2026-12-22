# Status board

> One place for "where are we". Update it in the same PR that changes a row.
> Start every new session here, then open the linked plan.
> Last updated: 2026-12-22

## Now — pre-beta build (owner, 2026-11-12)

The first closed-beta slice (activation codes, no online payment) is done and staging-checked. The owner widened the beta scope: the SAT mock, Ask AI and the small gaps ship before the first student. Web only. Scope, decisions and order: [pre-beta roadmap](superpowers/specs/2026-11-12-pre-beta-roadmap-design.md). Each project still gets its own brainstorm → spec → plan.

| Lane | Projects, in order | State |
|------|--------------------|-------|
| A | SAT mock exam ([spec](superpowers/specs/2026-11-12-mock-sat-design.md)): assembly server → teacher review → exam screen → report | **done:** assembly (#87), teacher screen (#88), engine (#89) + hardening (#91), student hub + pre-exam pages (#92), unlock after all topics (MCK-09, #93), exam screen (MCK-01, #137), report + module 1 leak fix + mock questions out of skill totals (MCK-04, #149). Not browser-checked on staging yet. Follow-up: `QuestionView` rebuilds every second with the clock (quiz too) |
| B | Ask AI (free: Cloudflare Workers AI, Groq fallback) → review-set screen (S-23) → regrade after a key fix (student's favour only) | Ask AI deferred until after launch (owner, 2026-12-22). Review set: see lane E. Regrade (GRD-04): server merged (#175); the question editor offers Regrade after a key fix and the student's attempt report shows the old and new score. Needs a staging check with a test student |
| C | PostHog NFR-18 events ([spec](superpowers/specs/2026-12-16-nfr18-server-analytics-design.md)) → staff course preview → `register-device` Edge Function (intro video off YouTube done by VID-01, #96) | NFR-18 events merged (#164; owner sets `POSTHOG_KEY` / `POSTHOG_HOST` Edge secrets). Staff course preview merged (#166, [spec](superpowers/specs/2026-12-16-staff-course-preview-design.md)). `register-device` Edge Function merged (#167, AUTH-04): the client registers through the EF, the RPC is service-role only, App Check stays in monitor mode for the web beta. Lane C done. Device enforcement: practice, quiz, mock and review paths check `x-device-id` (#180), and a request with no device header is refused (#183, AUTH-04) |
| D | ~~SEC-03+ capture protection~~ done (#111) → capture hardening ([spec](superpowers/specs/2026-12-16-capture-protection-hardening-design.md)): H1 real-device check → H2 Android capture detection (SEC-07) → H3 web key fetch cap (SEC-10) → H4 teacher capture log + student warning (SEC-09) → H5 Play Integrity (SEC-08) | spec merged (#162) and H1 checklist merged (#163); web video stays with $0 hardening (owner, 2026-12-16). Next: owner runs the H1 checklist ([`docs/setup/capture-protection-check.md`](setup/capture-protection-check.md)). One active video stream per student (SEC-11, #182). Notes carry the student's name and short id inside the file (SEC-12, [spec](superpowers/specs/2026-12-22-stamped-notes-design.md)): the `notes` Edge Function and RPCs (#184), then the client switch and the closed Storage read (PR 2, this change). Staging check of PR 2 still open |
| E | Student topic page redesign merged (LRN-02, PRC-03, #168, #177). Review set after a failed quiz (LRN-04): the student can start, resume and finish it from the topic page, and a question retired mid-review no longer blocks the retake. Both still need a browser check on staging. ~~Wave-1 visual uplift ([ADR-010](adr/ADR-010-app-visual-uplift.md)): foundation, server fields, Home, Course map, Quiz result, Skills~~ done (#114, #115, #117, #118, #119, #120). Web `main.dart.js` 4.71 → 5.13 MB (+415 KB: fl_chart, lottie, new screens); feed into P5 deferred imports. Open: quiz-result heading keeps the topic number (needs an unprefixed `topic_title` from the quiz RPCs) | — |
| F | Payments without a gateway ([spec](superpowers/specs/2026-12-07-pay-manual-transfer-design.md), [ADR-003](adr/ADR-003-payments.md)): (1) DB: order lifecycle, proofs, `assistant` role, RPCs, cron, tests → (2) student checkout UI (web) + coupon field, cancel, order history → (3) teacher Sales area: requests, prices and transfer details, assistants → (4) coupon admin (PAY-05) + codes tab → (5) Brevo emails/receipts + refund (PAY-11). Renewal, bundle and USD deferred | stories 1–4 merged: DB (#133), student checkout (#134), Sales requests (#135), prices + assistants (#147), coupons + codes tabs (PAY-05/06, #150). Fixes: EGP default currency so checkout has a price (PAY-04, #151); expired students get Browse courses (PAY-02, #152). Owner ran a full InstaPay order → proof → approve on staging (2026-12-13). Story 5 merged: teacher refund (PAY-11, #156), payment emails through Brevo (PAY-12, #157), proof screenshot purge after `proof_retention_days` (PAY-02, #158, #159). Return to checkout after sign-in and refund copy from settings merged (PAY-02, #178). Open: turn purchase on in the prod web build (#165, waits on `sat-prod`) |
| G | Android on Google Play ([spec](superpowers/specs/2026-12-10-android-play-store-design.md), ADR-006 accepted): A1 foundation (id, signing, CI AAB) → A2 access-app gating → A3 native video engine → A4 Turnstile WebView → A5 self-service account deletion → A6 store listing → A7 internal test → staged rollout | A1–A4 merged (#139, #141, #143, #142, #144, #148). A4 done once sign-in, sign-up and reset pass on a real phone with the staging APK (owner). A5 self-service deletion merged (#160; 7-day grace, orders anonymised, `/delete-account` page); owner checks request + cancel with a test student on staging after deploy. A6 store listing merged (#161): privacy update, copy, Data safety, graphics in [`docs/setup/play-store-listing.md`](setup/play-store-listing.md); owner fills Play Console and takes the screenshots. Reviewer login (App access) and A7 wait on `sat-prod` |
| — | Desmos calculator on every question | on hold until Desmos answers on commercial use (owner writes to them) |

Setup and content, in parallel:

| Item | Owner | State |
|------|-------|-------|
| Prod Supabase project `sat-prod` (eu-central-1) was restored on 2026-12-22 and is still empty (no migrations or functions); a Free project pauses after about a week idle. The `production` / `production-backup` environments still have no secrets: `Backup prod` fails nightly, `Ops weekly check` fails (prod size query, Supabase token expires 2027-01-05), `Deploy prod` never ran. Add secrets — [prod runbook](setup/prod.md) (stays on **Free**: owner decided $0 on 2026-11-21) | user | to do |
| First prod deploy (`Deploy prod` workflow) + restore drill | router + user | after the prod project exists |
| Teacher taxonomy loaded into `skills`; first real topics (videos, notes, questions) | teacher | waiting |
| Retire the demo seed before real SAT content (see Open: Demo course code) | router | when content arrives |
| Staging: Confirm email OFF for the beta (no SMTP yet) | user | check |
| Owner accounts: Brevo, Healthchecks.io, Telegram bot, Cloudflare repo secrets exist (2026-12-02). Still missing: `STAGING_JWT_SECRET` (k6), prod Turnstile site key, Supabase usage emails, Privacy/Terms text review, renew `SUPABASE_ACCESS_TOKEN` before 2027-01-05 | user | to do |

## Production-readiness roadmap (2026-11-11)

Review verdict: keep Supabase + Flutter (target is 2,000 students / 300 concurrent; logic is portable SQL; security is strong). The gaps are prod operations, the video pipeline and unmeasured DB performance. Each item below gets its own brainstorm → plan → Codex → review loop.

| Phase | Items | Owner |
|-------|-------|-------|
| R0 — before the first real student | **Superseded by the [prod readiness plan](superpowers/specs/2026-11-21-prod-readiness-design.md) (2026-11-21):** closed beta, web, **$0** (Free Supabase, `*.pages.dev`, Brevo SMTP, Healthchecks.io + UptimeRobot + Sentry → email/Telegram). Phases: ~~P0 VID-01~~ done (#96) · ~~P1 CI ≤ 4 min + branch protection~~ done (#95) · P2 prod alive on Free: code done (backup alerts #101, restore drill + Free-limit watch #102); running it waits on `sat-prod` + secrets · ~~P3 security~~ done (headers #99, read-only API roles #103, student delete #104, Privacy/Terms #105 + #110, Turnstile + enforced CSP + password policy #107) · ~~P4 monitoring~~ code done (Sentry release + source maps, `GET /health`, #108) · **P5 performance in progress** (deferred teacher + mock hub per ADR-011, notes PDF cache, WebAssembly web build with JS fallback #154; k6 run waits on `STAGING_JWT_SECRET`) · P6 go-live after `sat-prod` is restored | router; owner actions listed in the spec |
| R1 — load | ~~R1a: FK indexes, expire-cron partial index, cron history purge~~ done (#81, #82). Per-row RLS rewrite dropped — the only direct `topic_assets` read filters by `topic_id`, so the index is the fix. R1b rate-limit rollback closed by design: Postgres has no autonomous transactions, the only fixes are a `dblink` loopback (DB password inside the DB) or rewriting ~18 RPCs, and the one guess-style RPC (`redeem_activation_code`) already returns errors; flood protection belongs at the edge. R1c k6 load test workflow (#83) — first runs pending the `STAGING_JWT_SECRET` secret | router |
| R2 — video | **VID-01 done (#96):** teachers upload from the Videos screen; the browser transcodes with ffmpeg.wasm (540p encrypted HLS, same output as the CLI) and uploads to R2 with presigned URLs; YouTube removed server + client; caps `video_upload_max_source_mb` 500 / `video_upload_max_duration_s` 900. Spike: ~0.36x realtime (10 min video ≈ 28 min, tab must stay open). Staging upload + playback checked by the owner (2026-11-25); prod gets the migration with the first prod deploy. Managed provider (Bunny/Cloudflare Stream, ABR, resumable, mobile) stays a later option; owner decides the "$0 R2 bill" anti-goal | user decides, router builds |
| R3 — mobile release | Real Android release signing; iOS flavors + matching bundle ids; ~~FLAG_SECURE + iOS capture blocking~~ done (SEC-03, #111) | router |
| R4 — structure | Declarative schema baseline; move table reads out of `core/di/injection.dart`; ~~persistent answer outbox~~ done (#84); integration tests + goldens on CI; fix doc drift (`docs/05` Riverpod, `docs/16` "private repo"); PostHog NFR-18 events | router |

Later: content (R-01: 10 topics × 100 questions) is still the real critical path.

## Next — after launch

Deferred for the closed beta (user, 2026-10-25), in the order chosen on 2026-11-12: (1) Google sign-in (A-1) (payments are lane F; Paymob dropped, no commercial register); (2) live sessions, announcements, completion matrix (ANL-05); (3) quiz spiral + difficulty blueprint, homework E/M/H blueprint; (4) mobile release (R2, R3). Steps 2–4 are the router's proposed order.

### How we work (lanes)
Up to 3 lanes at once, each in its own `git worktree` branched from `main` (never stacked). Each lane goes brainstorm → plan → Codex → review → PR.

Shared hotspots: `lib/core/di/injection.dart`, `lib/core/router/`, `pubspec.yaml`, migration timestamps, `docs/07` §9 error codes, this file.
- Lanes only append to DI and the router; each plan reserves its migration names and error codes up front.
- Only the router session edits this file, after a merge; other lanes rebase on `main` after each merge and re-run gates.
- Run Flutter gates one lane at a time (`flutter test -j 2`, OOM otherwise). Open a draft PR early so CI runs pgTAP.

## Open

| Item | Notes |
|------|-------|
| Demo course code | Demo course uses code `SAT`. Before real SAT content lands on staging, retire the demo by deleting the CI step "Seed staging demo data" and `supabase/seeds/demo` (or change the demo code) — never edit staging data; re-seeding undoes it and a real `SAT` course breaks every deploy |
| Demo seed in prod | Prod workflow has no seed step, guards demo seed paths and asserts prod/staging refs differ (`.github/workflows/deploy-prod.yml`) |
| Prod backups | Nightly encrypted R2 backups and backup-before-migrate; owner setup + restore drill: [prod runbook](setup/prod.md) |
| Local `db reset` | Fails with exit 139 at "Initialising schema"; workaround `supabase migration up --local` + restart auth container (`supabase/seeds/demo/README.md`) |
| Quiz follow-ups | Spiral + difficulty blueprint; review-set UI (S-23); quiz repeats on the 12-question demo pools (accepted for the slice) |
| Rate-limit rollback | `private.hit_rate_limit` counts only calls that don't raise (a raise rolls back the increment). Fine for practice/quiz RPCs; guess-style RPCs must return errors instead of raising (lane 1b `redeem_activation_code` does) |
| Auth Site URL | Staging done (2026-10-24). Prod: set Site URL + Redirect URLs per `docs/setup/auth.md` §0 — user, part of the [prod runbook](setup/prod.md) |
| Password reset redirect | Staging done (2026-10-24). Prod: add `<site>/?flow=recovery` (`docs/setup/auth.md` §0) — user |
| Backup prod workflow | The nightly `Backup prod` run fails (still failing 2026-12-01) until the prod project and its secrets exist ([prod runbook](setup/prod.md)) — expected, not a code bug |
| Skill taxonomy | Import rejects unknown skill codes; the teacher's taxonomy (`docs/09` §4) must be loaded into `skills` before real imports |
| Course builder follow-ups | "Add N more" opens the question bank without a topic filter (the bank route has no topic parameter); delete has no Undo (needs server support) |
| Regrade limits (GRD-04) | The Regrade banner is only in the question editor, not the review queue: after fixing a key there, open the question in the editor. Mastery levels are not replayed (they recover with new answers). A regraded mock module raises the marks but its report has no "score went up" line |
| Mock blueprint copy | The template stores a copy of `mock_blueprint_sat` at first use; changing the setting later does not change an existing template — update both in the migration |
| Local `supabase start` | Also exits 139 on fresh init (Realtime); pgTAP for part 3 ran in a scratch Postgres container — CI is the source of truth |
| Login type size | Login screens use labelLarge 14/600 vs design 13/600 |
| Login a11y | Verify AuthTextField semantics with a screen reader on staging |
| Video CLI on Windows | Scoop's ffmpeg shim fails on the dev machine; prepend `%LOCALAPPDATA%\Microsoft\WinGet\Links` to PATH before `tools/video-pipeline` |
| Teacher asks | `15` §0 list — taxonomy and pilot topic block launch more than code. InstaPay/wallet details: test values are set on staging; real ones go in the Sales area on prod |

## Done

| Phase 0 row | Story / Req | PR |
|-------------|-------------|----|
| SEC-12 | Stamped notes: students only get a copy with their name and short id on every page, through the `notes` Edge Function; direct Storage read of the `notes` bucket closed for students; upload check before confirm; app overlay removed | #184, PR 2 |
| T-02 | Course builder redesign (CRS-02/03/06, [spec](superpowers/specs/2026-12-16-course-builder-redesign-design.md)): readiness counts in `teacher_get_course_tree`; tree + detail panel, banner, filters, publish warning, reorder undo. Browser check on a real course still open | #172, #173 |
| ANL-01b | Skills page charts (ANL-01b): domain radar hero, per-skill sparklines + accuracy/speed, trend target line; additive `get_my_skills` fields | #94 |
| SEC-03/05/06 | Capture protection for students: mobile whole-app block (`FLAG_SECURE`, iOS secure layer), web deterrents + `QuestionView` watermark, `capture_events` log | #111 |
| P3 | Landing Privacy/Terms with the real contact address | #110 |
| P4 | Sentry release + source maps, `GET /health`, Turnstile copy in English | #108 |
| P3.1–P3.3 | Turnstile captcha, enforced CSP, password policy | #107 |
| P2 | Backup alerts (Healthchecks + Telegram); restore drill script + weekly Free-limit watch | #101, #102 |
| VID-01 | Teachers upload videos from the dashboard (ffmpeg.wasm → encrypted HLS → R2); YouTube removed | #96 |
| MCK | SAT mock: assembly, teacher screen, engine + hardening, student screens, unlock after all topics (MCK-01/03/09) | #87–#89, #91–#93 |
| P3.4 | Revoke blanket `authenticated`/`anon` write grants on `public` (read-only; writes via RPC/EF), pgTAP `55`; VID-01 manual staging check done (upload + playback, owner 2026-11-25) | #103 |
| P3.7 | Teacher hard-deletes a student (`admin_delete_student`, Settings card, pgTAP `56`) and draft Privacy + Terms pages linked from sign-up; contact email is a placeholder until the owner creates the dedicated address (go-live checklist, `docs/setup/prod.md` §9) | #104, #105 |
| P3a | Security + cache `_headers` (app, landing), CSP report-only, NFR-07 client test | #99 |
| P1 | CI: path filters, file-sharded tests, `ci-ok` required check (PR 3m22, main 5m25); Dependabot, CODEOWNERS, SECURITY.md, secret-grep patterns, token-expiry check | #95 |
| R4a | Persistent answer outbox for quiz and homework (hive_ce) | #84 |
| R1a | 47 FK indexes + pgTAP FK-index invariant, `attempts_quiz_in_progress_idx`, nightly purge of `cron.job_run_details` (`cron_history_keep_days`) (NFR-01/02) | #81, #82 |
| P1 | Student Home (LRN-07): continue card with the next step, course progress, access-expiry banner from `access_expiry_warn_days`; bell hidden | #76, #77 |
| P1 | Free topic preview without an enrolment (CRS-06): server, then course page, preview map and activation prompt | #70, #71 |
| P1 | Teacher's real AE logo replaces the A∫E mark | #79 |
| P1 | Landing page: polish, Cloudflare deploy, staging app links, GSAP motion | #72–#75, #78 |
| — | Owner answers to open questions Q-02..Q-16 | #69 |
| P1 | Brand rollout: A∫E mark, navy palette across the app, static landing page (`apps/landing`) | #68 |
| P2 | Skills screen + server skill mastery (ANL-01), quiz per-skill report (ANL-02) | #64 |
| P1 | Staging-check polish: no lost video seconds, whole percents, MB quota, report rows | #60 |
| P1 | Trim EF video secrets (staging R2 key had a stray character) | #59 |
| P1 | Prod deploy (manual) + nightly encrypted backups to R2 + prod runbook | #58 |
| P1 | Homework (PRC-02, PRC-05, ANL-02) + shared attempt report, staging-checked | #57 |
| L-2c | Video client: player, watermark, progress, teacher Videos screen (LRN-02, SEC-01, C-2), staging-checked | #56 |
| L-2b | Video publish CLI + presigned uploads (C-2) | #54, #55 |
| L-2a | Protected video server (SEC-01, LRN-02) | #53 |
| C-6 | Question reports + review queue (QB-04, QB-08), staging-checked | #52 |
| 1 | F-1 scaffold | — |
| 2 | F-2 hardening + SQL templates | #1 |
| 2b | F-2 schema + settings seed | #3 |
| 3 | F-2 RLS baseline | #4 |
| 4 | GRD-02 SPR grader | #5 |
| 5 | F-3 CI + staging | #6 |
| 6 | F-4 design brief, Claude Design export | #8, #12 |
| 6 | F-4 theme + tokens | #13 |
| 6 | F-4 `MathText` | #15 |
| 6 | F-4 components A — answer inputs | #16 |
| 6 | F-4 components B — buttons + feedback, AppShell | #18, #19 → re-landed in #20 |
| 6 | F-4 `QuestionView` PR 1 — practice + homework | #22 |
| 6 | F-4 `QuestionView` PR 2 — quiz | #23 |
| P1 | Slice 1/5 — staging demo seed | #26 |
| P1 | Slice 2/5 — email login + device limit (staging login check pending, user) | #27 |
| P1 | Slice 3/5 — course map (staging check pending, user) | #29 |
| P1 | Slice 4/5 — practice (staging check pending, user) | #30 |
| P1 | Slice 5/5 — quiz + unlock (staging check pending, user) | #32 |
| — | Auth Site URL setup doc | #31 |
| 6 | F-4 design gallery (staging `#/gallery` checked) — Phase 0 UI exit | #24 |
| Lanes | STATUS parallel lanes | #33 |
| Lane 2a | Expiry cron, rate limits, teacher unlock (LRN-05) | #35 |
| Lane 2b | Review set after a fail (LRN-04), `get_attempt_review` | #36 |
| Lane 1a | Password reset (web), My account, name locked (AUTH-06, AUTH-04) | #37 |
| Lane 1c | Catalogue + course page (P-1, PAY-01) | #39 |
| L-3 | Protected notes + teacher upload (SEC-02, C-3), staging-checked; finished students exempt from the notes gate | #50, #51 |
| Lane 3c-2 | Question bank + editor (C-5, QB-06), staging-checked; editor polish, LaTeX-$ guard | #46, #47, #49 |
| — | Open product questions settled: pass mark 75, SPR zero fill, zero-answer copy | #48 |
| Lane 3c-1 | Question import (C-4, QB-05), staging-checked | #44, #45 |
| Lane 3b | Teacher settings (C-7, ADM-06), staging-checked | #42, #43 |
| Lane 3a | Teacher area + course builder (C-1, ADM-01), staging-checked | #40, #41 |
| Lane 1b | Activation code + test date (PAY-06, AUTH-02, PAY-07) | #38 |
| 7–8 | Spikes: encrypted HLS, Paymob | #9 |
| 9–10 | Spike: PDF viewer · F-5 observability | #10 |
| S1 (early) | AUTH-04/05 device limit, PAY-01/04 catalogue backend | #11 |
