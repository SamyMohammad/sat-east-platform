# Status board

> One place for "where are we". Update it in the same PR that changes a row.
> Start every new session here, then open the linked plan.
> Last updated: 2026-11-21

## Now — pre-beta build (owner, 2026-11-12)

The first closed-beta slice (activation codes, no Paymob) is done and staging-checked. The owner widened the beta scope: the SAT mock, Ask AI and the small gaps ship before the first student. Web only. Scope, decisions and order: [pre-beta roadmap](superpowers/specs/2026-11-12-pre-beta-roadmap-design.md). Each project still gets its own brainstorm → spec → plan.

| Lane | Projects, in order | State |
|------|--------------------|-------|
| A | SAT mock exam ([spec](superpowers/specs/2026-11-12-mock-sat-design.md)): assembly server → teacher review → exam screen → report | part 1 (#87) and part 2 (#88) merged; part 3a engine server merged (#89), hardening in review (two-number teacher-editable unlock rule, per-run snapshot, no-wedge finish); staging checks for #88/#89 pending owner sign-in; part 3b student screens next |
| B | Ask AI (free: Cloudflare Workers AI, Groq fallback) → review-set screen (S-23) → regrade after a key fix (student's favour only) | spec next |
| C | PostHog NFR-18 events → staff course preview → intro video off YouTube → `register-device` Edge Function | spec next |
| D | **SEC-03+ capture protection (in progress, branch `feat/SEC-03-capture-protection`):** students only; mobile whole-app block (Android `FLAG_SECURE`, iOS secure-layer + recording blur), web deterrents + tiled `QuestionView` watermark, `capture_events` log via `log_capture_event` (no penalty in beta; teacher view later). DB + docs first, then `lib/core/secure_screen`, UI, platform config | router |
| — | Desmos calculator on every question | on hold until Desmos answers on commercial use (owner writes to them) |

Setup and content, in parallel:

| Item | Owner | State |
|------|-------|-------|
| Prod Supabase project `sat-prod` (eu-central-1) exists and GitHub prod vars are set, but the project is **INACTIVE (paused)** and both prod environments have no secrets (checked 2026-11-11). Confirm it can still be restored, restore it (stays on **Free**: owner decided $0 on 2026-11-21), add secrets — [prod runbook](setup/prod.md) | user | to do |
| First prod deploy (`Deploy prod` workflow) + restore drill | router + user | after the prod project exists |
| Teacher taxonomy loaded into `skills`; first real topics (videos, notes, questions) | teacher | waiting |
| Retire the demo seed before real SAT content (see Open: Demo course code) | router | when content arrives |
| Staging: Confirm email OFF for the beta (no SMTP yet) | user | check |

## Production-readiness roadmap (2026-11-11)

Review verdict: keep Supabase + Flutter (target is 2,000 students / 300 concurrent; logic is portable SQL; security is strong). The gaps are prod operations, the video pipeline and unmeasured DB performance. Each item below gets its own brainstorm → plan → Codex → review loop.

| Phase | Items | Owner |
|-------|-------|-------|
| R0 — before the first real student | **Superseded by the [prod readiness plan](superpowers/specs/2026-11-21-prod-readiness-design.md) (2026-11-21):** closed beta, web, **$0** (Free Supabase, `*.pages.dev`, Brevo SMTP, Healthchecks.io + UptimeRobot + Sentry → email/Telegram). Phases: P0 VID-01 ffmpeg core from jsDelivr (#96, in review) · ~~P1 CI ≤ 4 min + branch protection~~ done (#95) · P2 prod alive on Free (keep-alive, backup alerts, restore drill, limit watch) — waits on owner accounts · P3 security (~~P3a headers + CSP report-only + NFR-07 test~~ #99; enforce CSP, Turnstile, auth settings, grant revoke, privacy + `admin_delete_student` next) · P4 monitoring · P5 performance · P6 go-live | router; owner actions listed in the spec |
| R1 — load | ~~R1a: FK indexes, expire-cron partial index, cron history purge~~ done (#81, #82). Per-row RLS rewrite dropped — the only direct `topic_assets` read filters by `topic_id`, so the index is the fix. R1b rate-limit rollback closed by design: Postgres has no autonomous transactions, the only fixes are a `dblink` loopback (DB password inside the DB) or rewriting ~18 RPCs, and the one guess-style RPC (`redeem_activation_code`) already returns errors; flood protection belongs at the edge. R1c k6 load test workflow (#83) — first runs pending the `STAGING_JWT_SECRET` secret | router |
| R2 — video | **VID-01 (in progress, branch `feat/VID-01-dashboard-video-upload`):** teachers upload from the Videos screen; the browser transcodes with ffmpeg.wasm (540p encrypted HLS, same output as the CLI) and uploads to R2 with presigned URLs; YouTube removed server + client; caps `video_upload_max_source_mb` 500 / `video_upload_max_duration_s` 900. Spike: ~0.36x realtime (10 min video ≈ 28 min, tab must stay open). Still open: apply migration on staging/prod (check YouTube row counts first), R2 CORS `PUT`, GPL note for the ffmpeg core (ADR-002), manual browser check. Managed provider (Bunny/Cloudflare Stream, ABR, resumable, mobile) stays a later option; owner decides the "$0 R2 bill" anti-goal | user decides, router builds |
| R3 — mobile release | Real Android release signing; iOS flavors + matching bundle ids; ~~FLAG_SECURE + iOS capture blocking (SEC-03)~~ moved to the SEC-03+ story below | router |
| R4 — structure | Declarative schema baseline; move table reads out of `core/di/injection.dart`; ~~persistent answer outbox~~ done (#84); integration tests + goldens on CI; fix doc drift (`docs/05` Riverpod, `docs/16` "private repo"); PostHog NFR-18 events | router |

Later: blanket `authenticated` write grant on public tables (`f2_rls_policies.sql:9`); content (R-01: 10 topics × 100 questions) is still the real critical path.

## Next — after launch

Deferred for the closed beta (user, 2026-10-25), in the order chosen on 2026-11-12: (1) Paymob (P-2/P-3, blocked on Q-03), coupons, SMTP emails (Resend), Google sign-in (A-1); (2) live sessions, announcements, completion matrix (ANL-05); (3) quiz spiral + difficulty blueprint, homework E/M/H blueprint; (4) mobile release (R2, R3). Steps 2–4 are the router's proposed order.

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
| Backup prod workflow | The nightly `Backup prod` run fails with "PGPASSWORD is not set" until the prod project and its secrets exist ([prod runbook](setup/prod.md)) — expected, not a code bug |
| Skill taxonomy | Import rejects unknown skill codes; the teacher's taxonomy (`docs/09` §4) must be loaded into `skills` before real imports |
| Regrade after key fix | Fixing a key (editor / review queue) does not regrade past attempts; its own story |
| Mock bank in skill totals | `private.course_questions` (`anl01_get_my_skills`) counts every published question of a published topic, any pool, so real `mock_reserve` questions will inflate the Skills page totals. The demo bank avoids it with an unpublished topic. Decide in mock part 4 (report): pool filter for totals only, keeping mock answers in mastery |
| Mock blueprint copy | The template stores a copy of `mock_blueprint_sat` at first use; changing the setting later does not change an existing template — update both in the migration |
| Staff course preview | Teachers/admins see `not_enrolled` on Courses (not auto-enrolled); staff preview belongs to the teacher area |
| Local `supabase start` | Also exits 139 on fresh init (Realtime); pgTAP for part 3 ran in a scratch Postgres container — CI is the source of truth |
| register-device Edge Function | register-device Edge Function (App Check) deferred; the client calls the RPC directly |
| Login type size | Login screens use labelLarge 14/600 vs design 13/600 |
| Login a11y | Verify AuthTextField semantics with a screen reader on staging |
| Video CLI on Windows | Scoop's ffmpeg shim fails on the dev machine; prepend `%LOCALAPPDATA%\Microsoft\WinGet\Links` to PATH before `tools/video-pipeline` |
| Teacher asks | `15` §0 list — Paymob onboarding, taxonomy, pilot topic block launch more than code |

## Done

| Phase 0 row | Story / Req | PR |
|-------------|-------------|----|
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
