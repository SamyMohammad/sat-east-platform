# Lane F story 2 — student checkout (web): PAY-02, PAY-10

## Context
Payments have no gateway. Story 1 (#133) shipped the DB: `create_order`, `submit_payment_proof`, `get_my_orders`, the private `payment-proofs` bucket and its cron. No client calls it yet. Story 2 gives students the web flow: Buy → transfer details → upload proof → track status. It also adds the extras agreed in the 2026-12-09 brainstorm: a coupon field, cancelling before proof, order history at `/orders`, and order status on the course page.

The decisions are already written up, uncommitted, in worktree `C:/Users/Lenovo/sat-wt-pay2` (branch `feat/PAY-02-PAY-10-student-checkout`): spec §"Story 2" (S2-1..S2-8), docs/02, 04 (S-02, S-33, S-33a), 06, 07 and STATUS.

## Key facts
- **`create_order(course, method, test_date, coupon?)`**
  - Returns `{ok, order{…}, receiver}`, or `{ok:false,error}` with `course_not_found`, `already_enrolled`, `order_open_exists`, `price_unavailable` or `invalid_coupon`.
  - Raises `invalid_input`, `not_authenticated` and `rate_limited`.
  - The test date must fall between yesterday and today + `test_date_max_days`.
  - It does not refuse an order when the receiver details are empty, so the UI handles that case (S2-2).
- **`submit_payment_proof`:**
  - The client uploads the screenshot to `{uid}/{order_id}/<[A-Za-z0-9._-]{1,100}>` first, then calls the RPC.
  - Storage allows insert but not update or delete, so every upload uses a new unique file name.
  - Allowed MIME types are jpeg, png and webp, up to `proof_max_mb`. Students can't read that setting, so a storage rejection is mapped to copy.
- **`get_my_orders(course?)`:** has no course title or slug, so order history could not show the course or link to it. Task 1 adds them as new fields; existing fields are unchanged.
- **Client patterns to reuse:**
  - `{ok:false}` handling: `activation_remote_data_source.dart:25-47`.
  - `RpcCaller` data source and error mapping: `catalogue_remote_data_source.dart:28`, `core/errors/supabase_error_mapper.dart`.
  - Copy class: `activation_copy.dart`.
  - Date picker and `now` injection: `activate_screen.dart:59`.
  - Shared widgets: `LoadingButton`, `AppBanner`, `AppDialog`, `AppSkeleton`, `EmptyState`, `ErrorRetry`, `AuthTextField`.
  - `formatPrice`: `catalogue/presentation/price_format.dart`.
  - Enrolment check: `AuthRepository.listMyEnrollments()`; cross-feature repository use has precedent in `CheckCoursePreview` and `GetHomeSummary`.
- **Router:**
  - `/catalogue/*` is public (`_isPublic`, `app_router.dart:606`), so `/buy` needs its own signed-out redirect to sign-in.
  - The only flag-gated route is gallery (`if (galleryEnabled)`, l.540); follow that pattern with `Env.enablePurchase`.
- **File picker:** it lives in the deferred `teacher_module.dart:100` (`FilePickerService` with `pickJson` and `pickPdf`, web, stub and conditional import in `features/teacher/questions/...`).

## Tasks
Each task goes to an `implementer` (Sonnet, tests first, no commit). After each one I run the gates and read the diff, then commit. Tasks 1 and 2 run in parallel in separate worktrees because their files don't overlap; the rest run in order.

**0. Docs:** commit the docs already written: `docs(pay): story 2 checkout decisions (PAY-02, PAY-10)`.

**1. Backend: cancel + course fields** (PAY-02; start from `supabase/templates/`; docs/16 §2 checklist)
- `20261207100300_pay02_order_cancelled.sql`: `alter type public.order_status add value 'cancelled'`. It gets its own file because a new enum value can't be used in the same transaction.
- `20261207100400_pay02_cancel_order.sql`:
  - `public.cancel_my_order(p_order_id uuid)`:
    - security definer, `search_path=''`;
    - rate-limit key `cancel_order:`||uid on `rate_order_per_hour`;
    - owner and `awaiting_payment` only, with `for update`;
    - returns `order_not_found` or `order_not_open`;
    - revoke from public and anon, grant to authenticated.
  - Re-create `get_my_orders` with the added `course_title` and `course_slug` fields.
  - Check that `expire_open_orders`, the open-order partial unique index and `list_payment_requests` all ignore `cancelled`.
- pgTAP `supabase/tests/65_pay_cancel_order.test.sql`:
  - The owner can cancel.
  - A second cancel returns `order_not_open`, and so does cancelling while `under_review`.
  - Another user's order returns `order_not_found`; anon has no execute grant.
  - After a cancel, a new `create_order` succeeds.
  - `get_my_orders` returns the course title and slug.
- Update docs/07: `get_my_orders` row, plus a rate-limit note for the cancel.

**2. Move the file picker to `lib/core/files/`** (refactor, no behaviour change; rule A2)
- Move the interface, entities (`PickedFile`, `PickedPdf`), web version, stub and conditional import to `lib/core/files/`.
- Add `pickImage()`, which returns `PickedImage(name, bytes, mimeType)`:
  - `accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"`;
  - `mimeType` comes from the file's magic bytes; anything else returns `Failure(invalid_file_type)`.
- Register it in `injection.dart` (main, not deferred) and remove the registration from `teacher_module.dart`.
- Repoint the 3 teacher importers and the test fakes. Teacher tests must stay green.

**3. Payments data + domain:** `lib/features/payments/`
- **Domain:**
  - `PaymentMethod {instapay, wallet}`; `OrderStatus` enum with the 7 values.
  - Sealed `Receiver` with `InstapayReceiver(ipa, receiverName)` and `WalletReceiver(number, provider, receiverName)`, plus `isConfigured`.
  - `Order` (id, courseId, courseTitle, courseSlug, status, amountMinor, currency, method, targetTestDate, expiresAt, createdAt, decidedAt?, rejectReason?, receiver?).
  - `PaymentsRepository`.
  - Use case `GetCoursePurchaseStatus(paymentsRepo, authRepo)` returns sealed `PurchaseStatus`: none, awaitingPayment, underReview, rejected or enrolled. It is shared by the course page and checkout.
- **Data:**
  - `PaymentsRemoteDataSource(RpcCaller, SupabaseStorageClient)` with `createOrder`, `cancelOrder`, `submitProof`, `getMyOrders` and `uploadProof`.
  - It handles both error forms: returned `{ok:false}` with whitelisted codes, and raised `PostgrestException` through `mapPostgrestException`.
  - `StorageException` becomes `proof_too_large` (413) or `invalid_file_type`, otherwise internal.
  - Upload name: `proof_<epochMs>_<6 random [a-z0-9]>.<ext>`, with `contentType` set.
  - The repository runs upload, then `submitProof`, in one call: `submitProof(orderId, reference, sender, PickedImage)`.
- **Models:** hand-written `fromJson`. `amount_minor` is shown exactly as received; the client computes no amounts.
- Add the 11 pay codes to `ErrorCodes._serverCodes`, plus the client codes `proof_too_large` and `invalid_file_type`.
- Never log the reference, sender, path or receiver.
- Tests: models (all statuses, malformed input), data source (each error code and the raised `rate_limited`), repository and use case.

**4. `CheckoutCubit`** (presentation)
- Dependencies: `CatalogueRepository` (course page by slug: id, title, price), `PaymentsRepository`, `GetCoursePurchaseStatus`, `FilePickerService`, and `DateTime Function() now`.
- Sealed states:
  - `CheckoutLoading`, `CheckoutFailed(AppError)`;
  - `CheckoutChoose(course, price, notice?)`: `notice` covers the previous order expiring or being cancelled;
  - `CheckoutAwaitingPayment(order, receiver, proofDraft)`;
  - `CheckoutUnderReview(order)`, `CheckoutRejected(order, proofDraft)`, `CheckoutEnrolled(course)`.
- Side fields: `isSubmitting` and `actionError`.
- Methods: `load(slug)`, `createOrder(method, testDate, coupon?)`, `cancelOrder()`, `pickProof()`, `submitProof(reference, sender)` and `refresh()`.
- `order_open_exists` re-loads.
- Validation (UX only):
  - reference 4–64 characters, sender 3–64;
  - test date in the server range, checked with the `test_date_max_days` default as the picker bound. Students can't read the setting, so this is UX only and the server stays the source of truth.
- Check `isClosed` after every await. No timers: the deadline shows as a time, worked out from `expiresAt` when the screen builds.
- `blocTest` for each public method, success and failure.

**5. Checkout screen** `/catalogue/:slug/buy` (S-33a, `PaymentsCopy`)
- Small composed widgets per state:
  - method choice (`AppChip` filter or radio cards), date picker, coupon `AuthTextField` and `LoadingButton` Buy;
  - transfer card: amount via `formatPrice`, IPA or wallet number, receiver name, copy buttons (`Clipboard`) and a "Pay by …" deadline;
  - S2-2: an `AppBanner` warning when `!receiver.isConfigured`;
  - proof form: reference, sender and image pick (name and size shown);
  - status cards for under review, rejected (shows the reason, then the proof form) and enrolled (Go to course);
  - Cancel request uses an `AppDialog` confirm.
- `PaymentsCopy.errorBody(code)` covers all pay codes plus `rate_limited` and `not_authenticated`.
- English only, LTR. Widget tests per state at 360 and 1280 px; one golden per main state, light and dark.

**6. Order history** `/orders` (S-33, PAY-10)
- `OrdersCubit` (load, retry) and `OrdersScreen`: list newest first showing course title, amount, method, status chip text, created and decided dates, and the reject reason. Tapping a row opens `/catalogue/<slug>/buy`.
- Empty state: `EmptyState`. Account screen gets a "My orders" link (only with `enablePurchase`).
- Cubit and widget tests.

**7. Course page CTA + router** (S-02)
- `CoursePageCubit` takes `GetCoursePurchaseStatus`. `CoursePageLoaded` gets `PurchaseStatus? purchase`, loaded only when signed in and purchase is enabled.
- The main CTA changes:

  | Status | Button | Goes to |
  |---|---|---|
  | none | Buy | `/buy`, or sign-up when signed out |
  | awaitingPayment | Continue payment | `/buy` |
  | underReview or rejected | View request | `/buy` |
  | enrolled | Go to course | course map |

  Free preview and `_ActivationLink` stay.
- Router:
  - `AppRoutes.coursePurchase(slug)` and `AppRoutes.orders`, both registered only `if (Env.enablePurchase)` (ADR-006; the gallery pattern).
  - Signed out on `/catalogue/:slug/buy` redirects to sign-in.
  - Only append to `app_router.dart` and `injection.dart`; the mock-exam lane edits the same files.
- DI: payments data source, repo and use case as lazy singletons; the cubits as factories.
- Update the course page cubit tests, widget tests and golden.

## Constraints for every implementer brief
- Layers: presentation → domain → data, with no logic in widgets.
- `isClosed` before every emit after an await.
- `const` widgets; controllers created in `initState`.
- No codegen, no new packages.
- No logging of PII or proof data.
- English copy.
- `flutter test -j 2`.
- Do not commit.

## Verification
- **Gates:** from `apps/client/`, run `dart format .`, `flutter analyze --fatal-infos` and `flutter test -j 2`. pgTAP runs in CI (local `supabase start` exits 139), with `scripts/db-test.ps1` if the local DB comes up. Also run `scripts/api-private-check.ps1`.
- **Manual on web** (`flutter run -d chrome --dart-define-from-file=env/dev.json` with `ENABLE_PURCHASE=true`), checked at 360 and 1280 px:
  - Buy → pick wallet → transfer card;
  - cancel → choose again;
  - InstaPay → upload a PNG plus reference and sender → under review;
  - order shows on `/orders` and the course page shows View request;
  - with `ENABLE_PURCHASE=false`, `/buy` and `/orders` are not routes and Buy is hidden.
- **Reviews:** `/flutter-code-quality:review-gate`, then `/flutter-code-review`, then `/security-review` (payments, docs/15 step 8), then the `code-reviewer` agent.
- **Ship:** `graphify update .` and STATUS lane F updated. PR "feat(pay): PAY-02 PAY-10 student checkout (web)" with a note that the coupon field is only unit-tested until story 4 can create coupons.
