# Lane F story 3 — teacher Sales area: PAY-03, ADM-05, ADM-08

## Context
Story 1 (#133) shipped the payment DB, and story 2 (#134, `46127c9`) shipped student checkout. Students can now send payment requests, but no one can review them in the app. Story 3 gives the teacher a **Sales** area with three tabs:
- **Requests**: review, approve and reject.
- **Prices**: the EGP price per course, plus the transfer details.
- **Assistants**: assign or remove an assistant by email.

It also gives the `assistant` role a client experience. That role exists in the DB, but the client knows nothing about it: today an assistant signs in as a student.

Spec: `docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md` (D4, D10, D11). RPCs: `docs/07` §1.1.

## Brainstorm decisions (2026-12-10) → spec §"Story 3" as S3-1..S3-9
| # | Decision |
|---|---|
| S3-1 | One **Sales** nav entry with tabs Requests \| Prices \| Assistants. Each tab is its own route (`/teacher/sales/requests`, `/prices`, `/assistants`); story 4 adds Coupons and Codes. On mobile, Sales goes in the drawer, not the bottom nav (5 items is the 360 px limit). |
| S3-2 | **Assistant** shares the `TeacherShell`, with navigation cut down to Sales → Requests plus sign out: no bottom nav, no question-review badge, no `ReviewCountsCubit` (it calls teacher-only RPCs). The router sends an assistant to `/teacher/sales/requests` from sign-in, from `/home` or any student route, and from every other `/teacher*` route. Auth and sign-out routes stay reachable. |
| S3-3 | Refund stays in story 5 (PAY-11), which also needs the refund wording. |
| S3-4 | Pending badge on Sales = `total` from `list_payment_requests('under_review', 1)`. No new RPC. It refreshes on navigation and after each approve or reject. |
| S3-5 | Two new teacher-only RPCs: `teacher_list_prices()` and `teacher_list_assistants()`. |
| S3-6 | Proof screenshot: download the bytes with `supabase.storage.from('payment-proofs').download(path)` (RLS already lets reviewers read). Show them with `Image.memory` inside an `InteractiveViewer` dialog. No signed URL and no CSP change. A missing object shows "Screenshot no longer available", not an error. |
| S3-7 | The whole Sales area, its badge and assistant routing exist only when `Env.enablePurchase` is on (ADR-006). With the flag off, an assistant falls back to the student app. |
| S3-8 | Request detail: master-detail at 1280 px (list on the left, detail on the right). At 360 px it is a full-screen route `/teacher/sales/requests/:orderId`. The detail shows student, course, amount, method, target date, reference, sender, a screenshot thumbnail, and the fixed warning "Approve only after you see the transfer in your bank or wallet app — screenshots are easy to fake." It has Approve (with confirm) and Reject (dialog with a reason of 1–500 characters). |
| S3-9 | Error copy: `invalid_state` → "This request was already decided" + refresh the list and badge. `forbidden` on a decision → "You can't decide your own order". `already_enrolled` → its own copy. The status filter offers Under review (default), Awaiting payment, Approved, Rejected, Expired, Refunded, All. It never offers `cancelled`, which the RPC rejects. |

**Follow-up found (not in this story):** the spec D5 screenshot purge after `proof_retention_days` was never built. Only the `expire-orders` cron exists (`20261207100200_pay02_order_rpcs.sql:623`). Add it to STATUS as a lane F follow-up for story 5.

## Key facts (verified in `sat-wt-pay2`; re-check line numbers in the new worktree)
- RPCs exist, all `security definer` with grants to `authenticated`:
  - `list_payment_requests(p_status, p_page)`, `approve_payment_request(p_order_id)`, `reject_payment_request(p_order_id, p_reason)`: `pay02_order_rpcs.sql` L220/283/349;
  - `teacher_set_assistant(p_email, p_enabled)`: L438;
  - `teacher_get_payment_settings()` / `teacher_save_payment_settings(p_methods)`: L484/528;
  - `teacher_set_price(p_course_id, p_amount_minor)`: L557.
- Transfer details are validated by `private.valid_payment_methods`: exactly the keys `instapay{ipa,receiver_name}` and `wallet{number,provider,receiver_name}`, all strings of at most 100 characters. Client validation mirrors this (UX only).
- Client:
  - `AppUser` has only `isTeacher`, parsed in `auth_remote_data_source.dart` L36-51.
  - Role redirects are in `app_router.dart` `_authRedirect` L589-619.
  - Teacher routes are deferred (`teacherRoute`/`DeferredRoute` L117-136, `teacher_routes.dart`).
  - Shell: `features/teacher/shell/teacher_shell.dart` (sidebar L94-186, `ReviewCountsCubit` L27-33) and `teacher_bottom_navigation.dart` (path→index L8-20).
  - DI: `core/di/teacher_module.dart`.
- Reuse:
  - `OrderStatus`, `PaymentMethod`, `Receiver`, `payments_copy.dart` (`features/payments/domain`, imported across features, as with `CheckCoursePreview`; no move to core).
  - `formatPrice` (`catalogue/presentation/price_format.dart`).
  - The pagination pattern from `teacher/questions/domain/entities/bank_page.dart` + `bank_results.dart` L60-72.
  - The settings group-card layout (`teacher/settings/presentation/widgets/settings_group_card.dart`).
  - Shared widgets: `LoadingButton`, `AppBanner`, `AppDialog`, `AppSkeleton`, `EmptyState`, `ErrorRetry`, `AuthTextField`.
- No `TabBar` exists yet. Use the Material `TabBar` driven by the route (selected index from the path) so tabs stay deep-linkable.

## Tasks
- **Router:** I create the worktree, review every task and commit.
- **Implementer:** Sonnet (`claude-sonnet-5-5`); writes tests first and never commits.
- **Gates (mine):** I run them after each task, then `git diff --stat` and read the hunks.
- **Formatting:** `dart format` only on changed files, never repo-wide.
- **Flaky tests:** use `flutter test -j 1` and shard by folder if the VM crashes.
- **Parallel:** tasks 1 and 2 run in parallel in separate worktrees. The client mocks the RPC contract from docs/07.

**0. Setup + docs**
- `git worktree add C:/Users/Lenovo/sat-wt-pay3 -b feat/PAY-03-ADM-05-ADM-08-teacher-sales origin/main` (main = `46127c9`).
- Write S3-1..S3-9 into the spec, plus:
  - docs/07 rows for `teacher_list_prices` and `teacher_list_assistants`;
  - docs/04: T-18 "Sales" (tabs, assistant view; T-15 stays for coupons and codes in story 4);
  - docs/02: tag PAY-03/ADM-05/ADM-08 as in progress, if that is the convention there;
  - STATUS lane F: story 3 in progress, plus the purge follow-up.
- Commit `docs(pay): story 3 teacher Sales decisions (PAY-03, ADM-05, ADM-08)`.

**1. Backend: two read RPCs** (start from `supabase/templates/`, docs/16 §2)
- Migration `2026121010xxxx_pay03_sales_reads.sql`, sorted after `20261207100400`.
- `teacher_list_prices()`:
  - Returns `[{course_id,code,title,is_published,amount_minor|null,currency|null}]` for every course, including drafts, ordered by course sort.
  - The price is the active EGP `full` price (the same row `teacher_set_price` writes).
  - `is_teacher()` else `forbidden`.
- `teacher_list_assistants()`:
  - Returns `[{user_id,name,email,since}]` for profiles with role `assistant`. The email comes from `auth.users`; `since` is the latest `role.assistant_set` audit time, falling back to `profiles.updated_at`.
  - Teacher only.
- Both `stable`, `search_path=''`, revoke from public and anon, grant to authenticated.
- pgTAP `supabase/tests/66_pay_sales_reads.test.sql`:
  - teacher OK; assistant and student get `forbidden`; anon has no execute;
  - a course with no price returns null;
  - an assistant appears after `teacher_set_assistant` and disappears after removal.
- Push early so CI runs pgTAP (local `supabase start` exits 139).

**2. Client role model + router** (ADM-08)
- `domain`: `enum UserRole { student, teacher, assistant, parent }` on `AppUser`, keeping the `isTeacher` getter.
  - Reason: four roles, and the new `canReviewPayments` makes boolean flags ambiguous.
  - Unknown wire values map to `student`.
- `_authRedirect`, assistant with the flag on: every non-auth route other than `/teacher/sales/requests*` redirects there, sign-in landing included. With the flag off, the assistant is treated as a student.
- Teacher-only `/teacher/*` routes still reject assistants. Make sure the deferred teacher module loads for the assistant route.
- Tests:
  - role parsing;
  - router redirect table: assistant × flag on/off × routes; teacher on sales routes with the flag off → `/teacher`;
  - no redirect loops.

**3. Shell + Sales scaffold** (after 2)
- `TeacherShell`:
  - Add the Sales sidebar and drawer entry with the badge (`SalesCountCubit` → `list_payment_requests('under_review',1).total`).
  - Assistant mode: only Sales→Requests and sign out; no `ReviewCountsCubit`, no bottom nav.
  - `teacher_bottom_navigation` treats `/teacher/sales/*` as no selected destination, without throwing.
- New feature `lib/features/teacher/sales/{data,domain,presentation}`:
  - `SalesScreen` with a route-driven `TabBar`, where assistants see only Requests;
  - routes under `if (Env.enablePurchase)`;
  - DI in `teacher_module.dart`.

**4. Requests tab** (PAY-03, after 1 & 3)
- `data`: `SalesRemoteDataSource.listRequests/approve/reject/downloadProof`, models, and error mapping through `supabase_error_mapper`.
- `domain`: `PaymentRequest`, `RequestsPage`, and a `SalesRepository` returning `Result<T>`.
- Cubits:
  - `PaymentRequestsCubit`: filter, page, selection, refresh;
  - `RequestDecisionCubit`: approve/reject, then refresh the list and badge;
  - `ProofImageCubit`: loading / bytes / missing / error.
  - All check `isClosed` after `await`.
- `presentation`:
  - list rows (student, course, `formatPrice`, method, created date, status chip), pagination and filter;
  - master-detail ≥ the shell breakpoint; at 360 px, push `/teacher/sales/requests/:orderId`;
  - detail with the fixed warning, the screenshot thumbnail and zoom dialog, and Approve (confirm) / Reject (reason dialog);
  - empty, loading and error states;
  - error copy per S3-9.

**5. Prices tab** (ADM-05, after 1 & 3)
- Per-course price list (`teacher_list_prices`) with inline edit:
  - EGP whole pounds in the field, converted to minor units ×100 and checked > 0 before `teacher_set_price`;
  - copy notes "Existing requests keep their price."
- Transfer details card: `teacher_get_payment_settings` → InstaPay (IPA, receiver name) + Wallet (number, provider, receiver name), each at most 100 characters → `teacher_save_payment_settings`. Save bar as in settings.

**6. Assistants tab** (ADM-08, after 1 & 3)
- List (`teacher_list_assistants`).
- Add by email (`teacher_set_assistant(email,true)`): `student_not_found` → "No account with that email"; `forbidden` → "That account can't be an assistant".
- Remove with a confirm (`false`).
- Copy explains what assistants can do (review requests only).

**7. Goldens + review**
- Add `sales_requests` and `sales_prices` surfaces to `test/goldens/features/teacher/teacher_golden_test.dart` (light and dark, 360 + 1280; tag `golden`, excluded on CI).
- Then `/flutter-code-quality:review-gate` → `/flutter-code-review` → offer the `code-reviewer` agent.
- PR via git-expert. Title: `feat(pay): PAY-03 ADM-05 ADM-08 teacher Sales area`.

## Verification
- `scripts/api-private-check.ps1`, plus CI pgTAP `66_pay_sales_reads` green.
- From `apps/client`: `dart format <changed files>`, `flutter analyze --fatal-infos`, `flutter test -j 1` (shard if needed).
- Manual web run with `ENABLE_PURCHASE=true` (`flutter run -d chrome --dart-define-from-file=env/dev.json`) against staging or dev data, at 360 and 1280 px:
  1. The teacher sets a price and transfer details.
  2. A student buys and uploads a proof.
  3. The teacher sees the badge, opens the request, zooms the screenshot and approves; the student gets access.
  4. A second request is rejected with a reason, and the student sees the reason.
  5. Assign an assistant and sign in as them: only Requests is visible, and `/home` and `/teacher/settings` redirect to Requests.
  6. Remove the assistant; they become a student again.
  7. With the flag off, there is no Sales area and the assistant gets the student app.
