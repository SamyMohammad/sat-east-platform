# Lane F story 4 — coupon admin and Codes tab: PAY-05, PAY-06, ADM-05

## Context
Students can already type a coupon at checkout (story 2) and redeem an activation code (lane 1b), but the teacher can only create either one in the SQL editor. Story 4 adds two teacher-only tabs to the Sales area:
- **Coupons**: create, edit, activate and deactivate.
- **Codes**: generate a batch of activation codes, copy the unused ones, see who redeemed which code.

Spec: `docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md` (Story 4, D3, D6, D8, D10, D11, S2-4, S3-1, S3-7). Read `CLAUDE.md`, `supabase/templates/README.md` and `DESIGN.md` before you start.

Branch and worktree: `feat/PAY-05-coupons-codes` in `C:/Users/Lenovo/sat-wt-pay4` (from `a6a4649`).

**Out of scope**
- Refund, emails and receipts, the proof-screenshot purge cron (all story 5).
- The Prices and Assistants tabs (see fact 1).
- Deleting coupons, voiding or deleting unused codes, CSV export, sales reports, per-student coupon limits, USD, bundle and renewal.
- Any change to who can see the Sales area (S3-7 stays).

## Facts found in the code
Checked on `a6a4649`. Re-check line numbers if `main` has moved.

1. **Prices and Assistants are blank on main.** PR #135 merged after story 3's task 4: `salesPrices()` and `salesAssistants()` still show `_SalesPlaceholder` (`apps/client/lib/core/router/teacher_routes.dart:82-102`). Their RPCs exist. Don't build them here and don't depend on them. Someone may finish them in parallel, so this story uses its own repositories and fixtures and never extends `SalesRepository` or `FakeSalesRepository`. **A first version of both tabs exists, uncommitted and without tab or cubit tests, in `C:/Users/Lenovo/sat-wt-pay3`.** It edits `teacher_routes.dart`, `teacher_module.dart`, `sales_copy.dart` and `sales_fixtures.dart`, and deletes `_SalesPlaceholder`. Don't touch that worktree.
2. **Tables exist** (`supabase/migrations/20261006235113_f2_schema.sql`):
   - `coupons` L73-86: `code` unique, optional `course_id`, exactly one of `percent_off` (1-100) / `amount_off_minor` (>0), `currency`, `max_uses`, `used_count`, `expires_at`, `active`.
   - `activation_codes` L105-114: `code`, `course_id`, `created_by`, `redeemed_by`, `redeemed_at`, `note`, `created_at`. Nothing ties the codes of one batch together.
   - `orders.coupon_id` is `on delete restrict` (L93).
3. **No admin RPC exists for either.** `docs/07` L93 lists `teacher_list_coupons` / `teacher_save_coupon` as "planned".
4. **`create_order`** (only definition: `20261207100200_pay02_order_rpcs.sql:7-108`):
   - matches `cp.code = upper(btrim(input))` (L23, L69), so a code stored in lowercase can never be used;
   - takes a fixed amount only when `currency` is null or `EGP` (L73);
   - clamps the amount with `greatest(..., 0)` (L80), so a 100% or oversized coupon creates a 0 EGP order that still asks for a transfer proof. That is a dead end for the student.
5. **`used_count` rises on approval** (same file, L332-334), never at order creation. Spec-settled, so a coupon can end slightly above `max_uses`.
6. **`private.generate_activation_codes(uuid, int, text)`** (`20261018400000_lane1b_activation.sql:88-134`) makes 12-character codes and sets `created_by` null. Execute is revoked from every API role. pgTAP `31_activation.test.sql:168-198` pins the 3-argument signature, the privileges and `created_by is null` for SQL-editor calls. Keep the signature: a fourth parameter would create a second overload.
7. **Redeemed means `redeemed_at is not null`.** Deleting a student sets `redeemed_by` to null and keeps `redeemed_at` (`20261125110000_p3_admin_delete_student.sql:2-3`, pgTAP 56).
8. **Redemption ignores case, dashes and spaces** (`redeem_activation_code`, latest in `20261207100100_pay02_orders.sql:152-225`), so codes can be shown as `ABCD-EFGH-JKLM`. An unpublished course returns `code_invalid`.
9. **Access:** `is_teacher()` is false for an assistant. Both tables have only the "teacher manages all" policy (`20261007003820_f2_rls_policies.sql`, section 2), and client writes were revoked in `20261125100000_p3_revoke_dml_grants.sql`.
10. **Client errors:** `mapPostgrestException` turns any code missing from `ErrorCodes._serverCodes` into `internal` (`apps/client/lib/core/errors/error_codes.dart:90-133`, `supabase_error_mapper.dart`).
11. **Sales client:**
    - Tabs: `salesTabs` and `salesTabIndex` in `features/teacher/sales/presentation/screens/sales_screen.dart:10-26`. The tab bar scrolls, so five tabs fit at 360 px.
    - Routes: `AppRoutes` at `core/router/app_router.dart:94-99`, the flag-gated block at L619-665.
    - `authRedirect` (L715-729) already sends an assistant from every non-Requests path to Requests, and a teacher with the flag off to `/teacher`. No redirect change is needed, only tests.
    - The shell highlights Sales for any `/teacher/sales*` path.
    - Teacher code is deferred (ADR-011): `app_router.dart` must not import or name any coupon or code type.
    - DI: append after `ProofImageCubit` in `core/di/teacher_module.dart:110`.
12. **Reuse:**
    - Courses: `CourseBuilderRepository.listCourses()` (`teacher_list_courses`, drafts included). `FindSatCourse` is the precedent for using it from another teacher feature.
    - `formatPrice`, `PaymentsCopy.errorBody`, `AppDialog`, `AppChip`, `AppBanner`, `LoadingButton`, `AppSkeleton`, `EmptyState`, `ErrorRetry`. Dialog example: `mock_assemble_dialog.dart`. Clipboard example: `payments/presentation/widgets/copy_row.dart`.
    - Test fakes: `test/core/fakes/fake_rpc.dart`, `FakeBuilderRepository` in `test/features/teacher/course_builder/builder_fixtures.dart`, `registerReviewFakes`, `registerSalesFakes`.
13. **Flag per build:** web staging has `ENABLE_PURCHASE` true (`.github/workflows/ci.yml:247`), web prod has it false (`.github/workflows/deploy-prod.yml:96`).

## Decisions (add to the spec as "Story 4 — coupon admin and codes (decisions 2026-12-12)")
| # | Decision |
|---|---|
| S4-1 | Tabs follow D11: Requests, Coupons, Codes, Prices, Assistants. Routes: `/teacher/sales/coupons`, `/teacher/sales/codes`, `/teacher/sales/codes/:batchId`. Teacher only, behind `ENABLE_PURCHASE` (S3-7). |
| S4-2 | Coupon codes are 3-32 characters from `A-Z 0-9 - _`, stored in capitals. The code can't change after creation. |
| S4-3 | Discount and course scope are editable until an order uses the coupon, then locked (`in_use`). Max uses, expiry and active are always editable. There is no delete: deactivate instead. Open orders keep their locked amount. |
| S4-4 | A coupon can't make a course free. Saving an **active** coupon of 100%, or of a fixed amount at or above the price (its course, or the cheapest published course for an "All courses" coupon), fails with `coupon_covers_price`. `create_order` also returns `invalid_coupon` if the result is 0, in case the price drops later. Free access goes through activation codes. |
| S4-5 | Expiry is a day: the coupon works through the end of that day in the teacher's device time zone. The client sends the next local midnight as a UTC instant. No day means no expiry. |
| S4-6 | Codes are managed by batch. A batch has a course, a required label (1-120 characters) and 1 to `code_batch_max` (100) codes. `activation_codes.batch_id` ties them together; existing codes are grouped by course, note and creation time. |
| S4-7 | After generating, the app opens the batch page. It lists every code with its redemption (student name, email, date) and has "Copy unused codes", so codes can be copied again later. |
| S4-8 | Codes may be generated for a draft course; the form says students can redeem only after it is published. |
| S4-9 | Activation codes never go into `audit_log`, app logs, analytics or error reports. Audit rows hold ids and counts. |

## Server contract
Every RPC: `security definer`, `set search_path = ''`, `auth.uid()` null → `not_authenticated`, not `is_teacher()` → `forbidden`, execute revoked from `public, anon` and granted to `authenticated`. Errors are raised with the code as the message. Reads are `stable`. No new table and no RLS policy change.

| RPC | Returns | Errors besides the two above |
|---|---|---|
| `teacher_list_coupons()` | `[{id, code, course_id, course_title, percent_off, amount_off_minor, currency, max_uses, used_count, expires_at, active, status, locked, created_at}]`, newest first, then id | none |
| `teacher_save_coupon(p_id uuid, p_code text, p_course_id uuid, p_percent_off int, p_amount_off_minor int, p_max_uses int, p_expires_at timestamptz, p_active boolean)` | `{ok:true, id}` | `invalid_input`, `coupon_not_found`, `coupon_code_taken`, `in_use`, `coupon_covers_price` |
| `teacher_generate_activation_codes(p_course_id uuid, p_count int, p_note text)` | `{ok:true, batch_id, count}` | `invalid_input` |
| `teacher_list_code_batches(p_page int default 1)` | `{total, page, page_size, max_count, rows:[{batch_id, course_id, course_title, note, created_at, code_count, redeemed_count}]}`, newest first | `invalid_input` |
| `teacher_get_code_batch(p_batch_id uuid)` | `{batch:{same fields as a row}, codes:[{id, code, redeemed_at, student_name, student_email}]}`, redeemed first (latest first), then by code | `invalid_input` (null or unknown batch) |

- `status` uses the server clock, first match wins: `inactive`, `expired` (`expires_at <= now()`), `used_up` (`used_count >= max_uses`), `active`.
- `locked` is true when any order has this `coupon_id`.
- New error codes: `coupon_not_found`, `coupon_code_taken`, `coupon_covers_price`. `in_use` and `invalid_input` already exist.
- New setting: `code_batch_max` = 100 (hidden, not in `private.teacher_setting_spec()`). The batch list reuses `payment_page_size`.

## Tasks
Tests first in every task. One implementer, tasks in order: they share `error_codes.dart`, the router and DI. **The implementer does not commit.** The router session reviews and commits after each task. Suggested split: Tasks 0-2 push early as a draft PR so CI runs pgTAP, and the client work continues meanwhile.

### Task 0 — docs
Files: the spec, `docs/07-backend-logic-and-api.md`, `docs/06-data-model.md`, `docs/04-user-flows-and-screens.md`, `docs/12-testing-strategy.md`, `docs/setup/activation-codes.md`.
- Spec: add the S4 table after Story 3.
- `docs/07`:
  - replace the planned row at L93 with the five RPC rows above;
  - §7 Coupons: add S4-3 and S4-4; §7 Activation codes (L302): generation is now in the dashboard, the SQL path stays;
  - `create_order` row and `invalid_coupon` in §9: add "or the discount covers the whole price";
  - §9: add the three new codes; extend `in_use` with "teacher_save_coupon: an order already uses the coupon".
- `docs/06`: `batch_id uuid not null` and `created_at` on `activation_codes`; `code_batch_max` in §6; `payment_page_size` is now also used by `teacher_list_code_batches`.
- `docs/04`: T-15 points to T-18; T-18 lists the Coupons and Codes tabs and their routes.
- `docs/12` Payments: coupon admin refuses assistants; a coupon can't reach a 0 amount; a batch shows its redemptions.
- `docs/setup/activation-codes.md`: the dashboard is the normal path; SQL is for builds with the flag off.
- **Don't edit `docs/STATUS.md`.** Only the router session edits it, after the merge.

### Task 1 — coupon RPCs (PAY-05)
Files:
- create `supabase/migrations/20261212110000_pay05_coupon_admin.sql`
- create `supabase/tests/70_pay_coupon_admin.test.sql`

Migration (start from `supabase/templates/rpc.sql`), three functions:
1. `teacher_list_coupons()` as in the contract. Left join `courses` for the title.
2. `teacher_save_coupon(...)`. Core logic, after the auth checks:
```sql
  -- v_code text := upper(btrim(coalesce(p_code, '')));
  if p_active is null
     -- Create only: a coupon made in SQL may have another shape and must stay editable.
     or (p_id is null and v_code !~ '^[A-Z0-9_-]{3,32}$')
     or (p_percent_off is null) = (p_amount_off_minor is null)
     or p_percent_off not between 1 and 100
     or p_amount_off_minor < 1 or p_max_uses < 1
     or (p_course_id is not null
         and not exists (select 1 from public.courses c where c.id = p_course_id)) then
    raise exception 'invalid_input';
  end if;

  if p_id is not null then
    select cp.* into v_coupon from public.coupons cp where cp.id = p_id for update;
    if not found then
      raise exception 'coupon_not_found';
    end if;
    if upper(btrim(v_coupon.code)) <> v_code then
      raise exception 'invalid_input';  -- the code never changes (S4-2)
    end if;
    if (v_coupon.course_id, v_coupon.percent_off, v_coupon.amount_off_minor)
         is distinct from (p_course_id, p_percent_off, p_amount_off_minor)
       and exists (select 1 from public.orders o where o.coupon_id = p_id) then
      raise exception 'in_use';
    end if;
  end if;

  if p_active then
    if p_course_id is not null then
      select pr.amount_minor into v_price from public.prices pr
      where pr.course_id = p_course_id and pr.kind = 'full' and pr.active and pr.currency = 'EGP'
      order by pr.created_at desc limit 1;
    else
      select min(pr.amount_minor) into v_price
      from public.prices pr join public.courses c on c.id = pr.course_id
      where c.is_published and pr.kind = 'full' and pr.active and pr.currency = 'EGP';
    end if;
    if p_percent_off = 100 or p_amount_off_minor >= v_price then  -- no price yet: only 100% is refused
      raise exception 'coupon_covers_price';
    end if;
  end if;
```
   - Then insert with `on conflict (code) do nothing returning id`; a null id means `coupon_code_taken`. Or update every field except `code` and `used_count`.
   - `currency` is `'EGP'` for a fixed amount and null for a percentage.
   - Audit `payment.coupon_save`, entity `coupons`, the coupon id, diff `{created, active, percent_off, amount_off_minor, max_uses, course_id}`.
3. `create_order`: copy the whole current body from `20261207100200_pay02_order_rpcs.sql:7-108` unchanged, and add one check at the end of the coupon branch, after the amount is computed. Keep the revoke and grant.
```sql
    if v_amount <= 0 then  -- a free order has nothing to transfer (S4-4)
      return jsonb_build_object('ok', false, 'error', 'invalid_coupon');
    end if;
```

pgTAP 70 (fixtures as in test 66: teacher, assistant, students; a published SAT course at EGP 100000 minor; a draft EST course):
- Create percent and fixed coupons. `' spring10 '` is stored as `SPRING10`, and `create_order(..., 'spring10')` as a student gives the discounted amount. A fixed coupon stores `EGP`.
- `invalid_input`: both discounts, neither, percent 0 and 101, amount 0, max uses 0, a code with a space inside, a 2-character code, unknown course, null `p_active`.
- `coupon_code_taken` for a duplicate in different case; `coupon_not_found` for an unknown id; `invalid_input` when an update changes the code. A coupon inserted by SQL as `OLD CODE` can still be deactivated, and its code stays as it was.
- `coupon_covers_price`: active 100%, active fixed amount equal to the price, the same for an "All courses" coupon. The same coupon with `p_active false` saves.
- Once an order uses it: changing percent, amount or course gives `in_use`; changing max uses, expiry and active works; `locked` is true; the order's `amount_minor` is unchanged.
- `status` for each of the four values, and `inactive` wins over `expired`.
- A 100% coupon inserted directly by SQL gives `{"ok":false,"error":"invalid_coupon"}` from `create_order` and leaves no order.
- Assistant and student get `forbidden` from both teacher RPCs. A direct `select` on `coupons` returns 0 rows for the assistant. `anon` has no execute. One audit row per save.

Accept when: tests 62 and 63 still pass unchanged, 70 passes in CI, and the checklist in `supabase/templates/README.md` is walked.

### Task 2 — activation code batches (PAY-06)
Files:
- create `supabase/migrations/20261212110100_pay06_code_batches.sql`
- create `supabase/tests/71_pay_code_batches.test.sql`

Migration:
1. Setting `code_batch_max` = `100` (`templates/setting.sql`, `on conflict do nothing`).
2. Batch column, backfill and index:
```sql
alter table public.activation_codes add column batch_id uuid not null default gen_random_uuid();
-- Codes made by one generator call share course, note and created_at (the transaction time).
-- Materialized: the uuid must be computed once per group, whatever the join plan.
with g as materialized (
  select k.course_id, k.note, k.created_at, gen_random_uuid() as batch_id
  from (select distinct course_id, note, created_at from public.activation_codes) k
)
update public.activation_codes a set batch_id = g.batch_id
from g
where a.course_id = g.course_id and a.created_at = g.created_at and a.note is not distinct from g.note;
create index activation_codes_batch_id_idx on public.activation_codes (batch_id);
```
3. `create or replace private.generate_activation_codes(uuid, int, text)`: same signature and body, plus one `v_batch uuid := gen_random_uuid()` written to every inserted row. `created_by` stays null. Repeat the revoke from `public, anon, authenticated, service_role`.
4. `teacher_generate_activation_codes`:
   - Trim the label. `invalid_input` when the course is null, the count is null or outside 1..`private.setting_int('code_batch_max')`, or the label is not 1-120 characters. An unknown course already raises `invalid_input` in the private function. Read the setting into a variable first and raise `internal` when it is null, as `get_my_skills` does: `p_count > null` is null, so a missing setting would remove the limit.
   - Collect the codes with `v_codes := array(select g from private.generate_activation_codes(p_course_id, p_count, v_note) g);`, then set `created_by = v_uid` where `code = any(v_codes)`, then read `batch_id` with a separate select on `v_codes[1]`. Don't use `update ... returning into`: it fails on more than one row.
   - Audit `codes.generate`, entity `activation_codes`, entity id = batch id, diff `{count, course_id}` only.
5. `teacher_list_code_batches`: page size from `payment_page_size`, `total` is the number of distinct batches, `max_count` is `code_batch_max`. Group by `batch_id` only and take `(array_agg(a.course_id))[1]`, rather than relying on `min(uuid)`. Order by creation time descending, then `batch_id`.
6. `teacher_get_code_batch`: left join `profiles` and `auth.users` on `redeemed_by`.

pgTAP 71:
- The teacher generates 5 codes: the rows share one `batch_id`, have the trimmed label, `created_by` = teacher, and match `^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{12}$`.
- A student redeems one of them with dashes and lowercase through `redeem_activation_code`. The batch then shows `redeemed_count` 1 and that student's name and email; the redeemed code is listed first.
- With `redeemed_by` set to null and `redeemed_at` kept, the code still counts as redeemed, with null name and email.
- Two direct calls to the private generator as `postgres` give two batches, each with one shared `batch_id` and null `created_by`.
- Paging: set `payment_page_size` to 1 and check `total` and page 2. Page 0 is `invalid_input`.
- `invalid_input`: count 0, `code_batch_max` + 1, blank label, 121-character label, unknown course, unknown batch id.
- A draft course is accepted.
- Assistant and student get `forbidden` from all three RPCs; the assistant reads 0 rows from `activation_codes`; `anon` has no execute; `authenticated` still can't execute the private generator.
- The audit diff has exactly the keys `count` and `course_id`.

Accept when: tests 31, 49 and 56 still pass unchanged and 71 passes in CI.

### Task 3 — client groundwork
Files (under `apps/client/`):
- edit `lib/core/errors/error_codes.dart`, `test/core/errors/supabase_error_mapper_test.dart`
- create `lib/features/teacher/sales/data/models/json_fields.dart`; edit `data/models/payment_request_model.dart`
- create `lib/features/teacher/sales/presentation/widgets/sales_pager.dart`; edit `presentation/widgets/request_list.dart`
- create `test/features/teacher/sales/presentation/sales_pager_test.dart`

Work:
- Add `couponNotFound`, `couponCodeTaken`, `couponCoversPrice` to `ErrorCodes` **and** to `_serverCodes`. Test them the way the `mock_*` codes are tested (L157-169).
- Move the private helpers `_int`, `_string`, `_optString`, `_optDate` out of `payment_request_model.dart` into `json_fields.dart` (names `jsonInt`, `jsonString`, `jsonOptString`, `jsonOptDate`) and add `jsonOptInt` and `jsonBool`. They throw `FormatException` as now.
- Extract the pager `Wrap` from `request_list.dart` into `SalesPager(start, end, total, onPrevious, onNext)`, where a null callback disables the button. Reuse the `SalesCopy` labels.

Accept when: no behaviour change, and the existing sales tests pass unedited.

### Task 4 — coupons: domain, data, cubits (PAY-05)
Files under `apps/client/lib/features/teacher/sales/`:
- `domain/entities/coupon.dart`, `domain/repositories/coupons_repository.dart`
- `data/models/coupon_model.dart`, `data/datasources/coupons_remote_data_source.dart`, `data/repositories/coupons_repository_impl.dart`
- `presentation/cubit/coupons_cubit.dart`, `coupons_state.dart`, `coupon_form_cubit.dart`, `coupon_form_state.dart`

Tests: `test/features/teacher/sales/coupons_fixtures.dart` (with `FakeCouponsRepository`), `data/coupons_data_test.dart`, `domain/coupon_test.dart`, `presentation/coupons_cubits_test.dart`.

- **Domain**
  - `CouponStatus { active, inactive, expired, usedUp }` with wire parsing; an unknown value throws `FormatException` in the model.
  - Sealed `CouponDiscount`: `PercentDiscount(int percent)` and `FixedDiscount(int amountMinor)`.
  - `Coupon`, plus `CouponDraft(id?, code, courseId?, discount, maxUses?, expiresAt?, active)`.
  - Pure helpers: `couponExpiryInstant(DateTime day)` → `DateTime(day.year, day.month, day.day + 1).toUtc()`, and `couponLastDay(DateTime expiresAt)` → the local calendar day of one microsecond before it.
  - `CouponsRepository`: `Future<Result<List<Coupon>>> list()`, `Future<Result<String>> save(CouponDraft draft)`.
- **Data:** same `_call` shape as `SalesRemoteDataSource`. Always send all eight parameters, with explicit nulls; send `p_expires_at` as ISO 8601 UTC. A save response without `ok: true` and a string `id` is `internal`. When parsing the list, accept any non-empty `code` and a null `currency` on a fixed amount: both are possible for a coupon made in SQL, and one such row must not fail the whole list.
- **`CouponsCubit`** (`CouponsRepository`)
  - `load()`, `refresh()` (silent), `setActive(Coupon, bool)`.
  - State: phase, coupons, error, `busyId`, `actionError`.
  - `setActive` saves the same coupon with the new flag, then refreshes. Ignore a second call while one is running. On failure keep the list and set `actionError`.
- **`CouponFormCubit`** (`CouponsRepository`, `CourseBuilderRepository`)
  - `loadCourses()`, `save(CouponDraft)`.
  - State: courses phase with error, `saving`, `saved`, `error`. Ignore `save` while saving.
- Check `isClosed` after every `await`, and drop stale loads with a generation counter as `PaymentRequestsCubit` does.

Test: each public method's success and failure; model parsing, including null course, null max uses and bad payloads; exact RPC name and parameters; the mapping of `coupon_code_taken`, `coupon_covers_price`, `in_use`, `network` and `internal`; expiry round trip, including 31 December.

### Task 5 — Coupons tab and both routes' scaffolding (PAY-05)
Files:
- create `presentation/coupons_copy.dart`, `presentation/widgets/coupons_tab.dart`, `coupon_tile.dart`, `coupon_form_dialog.dart` in the sales feature
- edit `presentation/screens/sales_screen.dart`, `presentation/sales_copy.dart` (tab labels only)
- edit `lib/core/router/app_router.dart`, `lib/core/router/teacher_routes.dart`, `lib/core/di/teacher_module.dart`
- tests: create `test/features/teacher/sales/presentation/coupons_tab_test.dart`; edit `sales_screen_test.dart`, `test/core/router/sales_router_test.dart`, `test/core/router/assistant_redirect_test.dart`, `test/core/di/teacher_module_test.dart`

Routing:
- `AppRoutes`: `teacherSalesCoupons`, `teacherSalesCodes`, `teacherSalesCodeBatch(String id)`.
- Insert Coupons and Codes into `salesTabs` at index 1 and 2. **Prices moves from 1 to 3 and Assistants from 2 to 4**: update the hard-coded indexes in `sales_screen_test.dart` and `sales_router_test.dart`.
- Add the three routes in the `purchaseEnabled` sales block through `teacherRoute(() => teacher_routes....)`. In this task the two codes routes use `_SalesPlaceholder`; Task 7 replaces them. If story 3 has landed and removed that class, use `const SizedBox.expand()` instead.
- Register the coupon fakes in `sales_router_test.dart`. Those tests pre-register `ReviewCountsCubit`, so `registerTeacher` returns early and the real coupon cubits are never registered.
- Router tests: a teacher reaches the new routes with the right tab selected (a batch path selects Codes); an assistant is sent to Requests from all three; with the flag off none of them is a route and `authRedirect` gives `/teacher`.

Screen behaviour:
- Header row with **New coupon**. The list is cards: code, discount ("10% off" or "EGP 200 off" through `formatPrice`), course title or "All courses", "3 of 20 used" or "3 used", "Through 31 Dec 2026" or "No expiry", and a status chip. Actions: **Edit**, and **Deactivate** or **Activate**.
- Deactivate asks for confirmation: "New requests can't use it. Requests already sent keep their price." Activate doesn't ask.
- The form dialog (`AppDialog`, scrollable, works at 360 px) has:
  - Code (capitalised as typed; read-only when editing). Check its format only when creating; when editing, resend the stored code unchanged;
  - discount type chips Percent / Fixed amount, and the value: whole 1-99, or whole EGP of at least 1, sent × 100;
  - Course dropdown with "All courses" first and drafts marked "(draft)";
  - Max uses (empty = no limit) and Last day (date picker from today, clearable, injected `now`).
- A locked coupon shows discount and course disabled, with "An order already uses this coupon, so its discount and course can't change."
- A stored fixed amount with piastres (created in SQL) is shown and resent unchanged unless the teacher edits the field.
- A new coupon is active. Editing keeps the current active flag.
- Client validation only guides the teacher; the server decides. Show the server error inside the dialog and keep what was typed:
  - `coupon_code_taken` → "That code is already used by another coupon."
  - `coupon_covers_price` → "This discount covers the whole price. Use a smaller discount, or give free access with an activation code."
  - `in_use` → the locked message
  - `coupon_not_found` → "This coupon no longer exists."
  - anything else → `PaymentsCopy.errorBody`
- On save, close the dialog, refresh and show a snackbar.
- Loading, empty ("No coupons yet"), error with retry. If the course list fails to load, the dialog shows a retry and Save stays disabled.

Widget tests at 360 and 1280: list content, empty, error and retry, create (checks the sent draft), edit locked and unlocked, edit and deactivate a coupon whose code has a space, each error text, deactivate with confirm and cancel, no overflow.

### Task 6 — codes: domain, data, cubits (PAY-06)
Files under `apps/client/lib/features/teacher/sales/`:
- `domain/entities/code_batch.dart`, `domain/repositories/activation_codes_repository.dart`
- `data/models/code_batch_model.dart`, `data/datasources/activation_codes_remote_data_source.dart`, `data/repositories/activation_codes_repository_impl.dart`
- `presentation/cubit/code_batches_cubit.dart`, `code_batches_state.dart`, `code_batch_cubit.dart`, `code_batch_state.dart`, `generate_codes_cubit.dart`, `generate_codes_state.dart`

Tests: `codes_fixtures.dart` (with `FakeActivationCodesRepository`), `data/codes_data_test.dart`, `domain/code_batch_test.dart`, `presentation/codes_cubits_test.dart`.

- **Domain:** `CodeBatch`, `CodeBatchesPage` (page maths as `PaymentRequestsPage`, plus `maxCount`), `ActivationCode` (`isRedeemed` = `redeemedAt != null`; `display` = groups of four joined by dashes), `CodeBatchDetail` (`unusedCodes`).
- **Repository:** `listBatches(int page)`, `getBatch(String id)`, `generate({courseId, count, label})` → `Result<String>` (the batch id).
- **`CodeBatchesCubit`:** `load`, `refresh`, `retry`, `nextPage`, `previousPage`.
- **`CodeBatchCubit`:** `load(batchId)`, `refresh`. `invalid_input` becomes a "not found" state, not an error.
- **`GenerateCodesCubit`:** `loadCourses()`, `generate(...)`. Ignore a second call while one runs, so a double tap can't make two batches.
- Entities that hold codes must not expose them in `toString`: set `stringify => false` on `ActivationCode` and `CodeBatchDetail`. Never pass a code or an RPC payload to the error reporter or analytics (S4-9).

Test: each public method's success and failure; parsing, including a deleted student (redeemed with null name and email) and a null note; exact RPC parameters; the double-submit guard; the dash format.

### Task 7 — Codes tab and batch page (PAY-06)
Files:
- create `presentation/codes_copy.dart`, `presentation/widgets/codes_tab.dart`, `code_batch_view.dart`, `generate_codes_dialog.dart` in the sales feature
- edit `lib/core/router/teacher_routes.dart` (replace the two placeholders), `lib/core/di/teacher_module.dart`
- tests: create `test/features/teacher/sales/presentation/codes_tab_test.dart`, `code_batch_view_test.dart`; edit `sales_router_test.dart` to register the fakes

Behaviour:
- **Codes tab:** header with **Generate codes**; batch cards with label ("No label" for old batches without a note), course, date, "7 of 25 redeemed"; `SalesPager`; tap opens `/teacher/sales/codes/:batchId`.
- **Generate dialog:** course (required), number of codes (whole number 1 to `maxCount`, default empty), label (required, up to 120 characters, hint "Who are these for?"). Selecting a draft course shows "Students can redeem these after you publish the course."
  - Success: close and go to the batch page.
  - `network` or `internal`: "We couldn't confirm this. Check the list before you try again.", and refresh the list behind the dialog, because the batch may have been saved.
- **Batch page:** back link, label, course, date, redeemed count, and the line "Each code gives one student full access. Share it only with that student." **Copy unused codes** copies one dashed code per line and shows "Copied 18 codes"; it is disabled when none are left. If the clipboard refuses, show "Couldn't copy. Select the codes and copy them yourself."
- **Code rows:** selectable code; "Not used yet", or the student's name, email and date, or "Redeemed — account deleted".
- Unknown batch: an empty state with a link back to Codes. Loading and error states as in the Requests tab.

Widget tests at 360 and 1280: list, paging, generate (valid, each invalid field, failure keeps the input and refreshes the list), navigation to the batch page, copy content through a mocked clipboard channel, clipboard failure, deleted student, not found, no overflow.

### Task 8 — goldens, gates and review
- Edit `test/goldens/features/teacher/teacher_golden_test.dart`: add surfaces `coupons`, `codes` and `codebatch`, light and dark, 360 and 1280, with `TeacherShell(purchaseEnabled: true)` and the sales fakes registered. Use fixed dates. Generate baselines on Windows for the new names only and look at every PNG.
- Run the gates below, then `/flutter-code-quality:review-gate`, then `/flutter-code-review`, then offer the `code-reviewer` agent.
- PR title: `feat(pay): PAY-05 PAY-06 ADM-05 coupon admin and activation code batches`.

## Gate commands
From `apps/client/`:
```powershell
dart format <changed files only>
flutter analyze --fatal-infos
flutter test -j 1 test/features/teacher/sales test/core/router test/core/errors test/core/di
flutter test -j 1 --tags golden test/goldens/features/teacher/teacher_golden_test.dart
```
- Never format the whole repo: it rewrites about 170 files.
- pgTAP runs only in CI (`supabase start` fails on this machine). Open a draft PR after Task 2 and wait for the `db` job. `supabase db lint` and `scripts/api-private-check.ps1` run in the same job.
- After the last task, build the web release with a define file that has `"ENABLE_PURCHASE": true` (same shape as `env/ci.json` in `.github/workflows/ci.yml:108`; `env/dev.example.json` has it false, which can strip the Sales code and make this check meaningless): `flutter build web --release --dart-define-from-file=env/<that file>.json`. Then confirm a string from `coupons_copy.dart` is missing from `build/web/main.dart.js` and present in a `*.part.js` (ADR-011).

## Manual check on staging after deploy (web, 360 and 1280 px)
1. The teacher creates `SPRING10` (10%, SAT, 2 uses). A student types `spring10` at checkout and sees the reduced amount.
2. The teacher opens the coupon: discount and course are locked. Approve the order: the coupon shows 1 of 2 used.
3. Deactivate it: the next student gets "That coupon code isn't valid", and the open order keeps its price.
4. Try 100% and a fixed amount above the price: both are refused with the explanation.
5. Generate 3 codes, copy them, redeem one as a student. The batch shows 1 of 3 redeemed, with the student's name.
6. Sign in as an assistant: only Requests is visible, and typing the coupon and code URLs goes back to Requests.

Staging has no price screen yet (fact 1). If the course has no active EGP `full` price, add the `prices` row in the SQL editor first (`teacher_set_price` needs a signed-in teacher, so it fails there).

## Risks
- **Merge after the mock report PR** (`feat/MCK-04-mock-report`, migrations `20261212100000` and `20261212100100`). CI runs `supabase db push` without `--include-all`, which refuses a local migration older than the newest one on the remote. If this PR must land first, the mock report migrations have to be renamed to later timestamps before that PR merges.
- **Story 3 is unfinished on main.** Until Prices and Assistants are built, the teacher can't set a price, transfer details or an assistant in the app.
- **The Codes tab is absent from prod for now:** `deploy-prod.yml` builds with the flag off. The codes-only beta keeps using the SQL editor unless the owner decides otherwise.
- **Merge conflicts:** the unfinished story 3 work (fact 1) edits the same `teacher_routes.dart`, `teacher_module.dart` and `sales_copy.dart`. Whichever lands second keeps both sides: five tabs, real Prices and Assistants bodies, and no unused `_SalesPlaceholder`. Keep those edits small and rebase before the PR.
- **`create_order` is copied whole** to add one check. Compare it with the original line by line in review.
- **Coupons can pass `max_uses`,** because use is counted on approval (D6, security notes). That is intended.
- **A leaked unused code can only be removed in SQL** in this story.
