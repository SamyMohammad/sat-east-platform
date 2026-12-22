# Fix: return to checkout after sign-in/sign-up (PAY-02) + refund window copy (PAY-11)

## Context
When a signed-out student taps **Buy**, they go to `/sign-up` (or are redirected to `/sign-in`). After auth they land on `home` and lose the checkout. Separately, the checkout note "Refunds are handled by your teacher shortly after approval." does not state the 24 h window (D9).

Owner decisions (2026-12-16):
- Return-to works after sign-in **and** after sign-up, including the email-confirmation link (`emailRedirectTo`).
- Refund note: "Refunds are possible within {N} hours of approval. Your teacher sends the money back outside the platform, and your access to the course ends." Here {N} comes from `settings.refund_window_hours` (rule 5).

Worktree: `C:/Users/Lenovo/sat-wt-returnto`, branch `fix/PAY-02-return-to-refund-copy` from `origin/main` (05f65f2).
Web uses the default **hash** URL strategy (no `usePathUrlStrategy`), so app routes are `/#/...` and a query before the hash survives a reload. The recovery link already uses `${origin}/?flow=recovery` (`auth_remote_data_source.dart`).

## 1. Docs
- In `docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md`, add a "Follow-ups (2026-12-16)" table with two rows (return-to, refund wording), and mark the refund wording in "Open" as confirmed for checkout.
- Under `docs/07`, note the `?next=` boot parameter only if `docs/05`/`docs/07` documents `flow=recovery`. Otherwise no change.

## 2. Return-to

### 2a. Validator
New `lib/core/router/return_path.dart` holds a pure `String? safeReturnPath(String? raw)`.
- It accepts only `/catalogue/<slug>/buy`, where the slug is `[a-z0-9-]+`.
- It returns null for anything else: `//x`, a scheme, `..`, extra segments, or an empty value.
- This prevents an open redirect.

### 2b. Router (`lib/core/router/app_router.dart`)
1. `authRedirect` takes the full `Uri` (`state.uri`), or the path plus a `from` query.
2. In the signed-out branch on a buy path, it returns `/sign-in?from=<encoded path>` instead of `/sign-in`.
3. In the `AuthSignedIn` branch on a signed-out path (`/sign-in`, `/sign-up`), it returns `safeReturnPath(from)` when that is valid and the user is a student. Otherwise it keeps today's home or teacher target.
4. The assistant, teacher and access-app rules keep their earlier precedence.
5. Update the existing `authRedirect` callers in tests (`assistant_redirect_test`, `access_app_router_test`) for the new signature.
6. The `/sign-in` and `/sign-up` route builders pass `state.uri.queryParameters['from']` (already validated) into `SignInScreen(returnTo:)` and `SignUpScreen(returnTo:)`.

### 2c. Entry point
In `catalogue/.../course_page_screen.dart`, the signed-out `_PurchaseButton` goes to `/sign-up?from=/catalogue/<slug>/buy`. Build it with `Uri(path:, queryParameters:)`. The activation link is unchanged.

### 2d. Screens keep `from`
- `sign_in_screen.dart` "Create an account" and `sign_up_screen.dart` sign-in links (including the `context.go(AppRoutes.signIn)` at about line 205) append `from` when it is set.
- `AuthFooterLink` stays as it is and takes the built path; the `const` is dropped only where needed.

### 2e. Email confirmation link
1. Thread `String? returnTo` through the sign-up chain: `SignUpScreen` → `AuthCubit.signUp(..., returnTo:)` → `AuthRepository.signUp` → `AuthRemoteDataSource.signUp`.
2. The data source sets `emailRedirectTo: '${origin}/?next=<encoded returnTo>'` on web when `returnTo` is valid. It builds the URL like `_resetRedirectTo`, with the injectable `baseUri`.
3. In every other case it passes no `emailRedirectTo`, which is today's behaviour.
4. New pure `lib/core/router/return_path.dart` → `String? initialLocationFor(Uri base)`. It returns `/sign-in?from=<next>` when `base.queryParameters['next']` passes `safeReturnPath`.
5. `app.dart` passes `initialLocation: initialLocationFor(Uri.base)` to `createRouter`. With no hash route, GoRouter uses `initialLocation`.
6. After the PKCE code exchange the user becomes `AuthSignedIn` on `/sign-in?from=…`. Rule 2b step 3 then sends them to checkout.
7. If the exchange fails, they stay on sign-in, `from` is kept, and the next sign-in returns them.

### 2f. Supabase config
- In `supabase/config.toml`, add `http://127.0.0.1:3000/**` to `additional_redirect_urls`. Confirmations are off locally, so this is for parity only.
- **The user does this on the dashboard:** staging and prod Auth → Redirect URLs must allow `https://<site>/?next=…` (e.g. `https://<site>/**`). Otherwise Supabase silently falls back to `site_url` (home). I'll ask before touching this, and say plainly if it is not verified.

## 3. Refund copy
1. In the payments data layer, add a read of `settings` key `refund_window_hours` that returns `Result<int>`. Students can read it through the "settings: signed-in reads" policy, and checkout requires sign-in.
2. Reuse the jsonb int parsing used in `features/teacher/sales/presentation/cubit/refund_window_cubit.dart`. Before adding it, search `lib/core` for a shared settings reader (rule A.2).
3. The repository method on `PaymentsRepository` is `getRefundWindowHours()`.
4. `CheckoutCubit.load` reads it alongside the course and stores `int? refundWindowHours` in `CheckoutChoose`. A failure gives null, which is not an error screen.
5. `PaymentsCopy.refundNote(int? hours)`:
   - With hours, it returns the owner wording, with "1 hour" or "N hours".
   - With null, it returns "Refunds are possible for a short time after approval. Your teacher sends the money back outside the platform, and your access to the course ends." This avoids a hardcoded 24.
6. `checkout_screen.dart` passes `choose.refundWindowHours`.

## Tests (implementer writes them first; names carry PAY-02 / PAY-11)
- `test/core/router/return_path_test.dart`:
  - `safeReturnPath` accepts the buy path and rejects `//evil.com`, `https://…`, `/catalogue/x/buy/extra`, `/home` and empty values.
  - `initialLocationFor` covers present, absent and invalid `next`.
- Router tests (`purchase_router_test` or `auth_guard_test`):
  - A signed-out buy path redirects to `/sign-in?from=…`.
  - A signed-in student on `/sign-in?from=<buy>` goes to buy, and an invalid `from` sends them home.
  - A teacher or assistant ignores `from`.
- `auth_remote_data_source` test: sign-up sends `emailRedirectTo` with `?next=` on web when `returnTo` is valid, and none when it is absent or invalid.
- `auth_cubit_test` and repository tests: `returnTo` is passed through.
- Course page test: a signed-out Buy goes to `/sign-up?from=…`.
- Sign-in and sign-up screen tests: footer links keep `from`.
- Payments tests:
  - The data source reads `refund_window_hours`.
  - `checkout_cubit_test` covers hours loaded and the read failing (null).
  - `payments_copy_test` covers 1, 24 and null.
  - `checkout_screen_test` shows the note.
- Check for any golden that contains the refund text and regenerate it if needed.

## Verification (router runs these itself)
1. From `apps/client` in the worktree, run `dart format` on changed files only, then `flutter analyze --fatal-infos`, then `flutter test -j 1`.
2. Review the diff with `git diff --stat` and then read the changed hunks against this plan.
3. Run `flutter run -d chrome --dart-define-from-file=env/dev.json` with purchase on and do two checks:
   - Signed out, Buy → sign-up → (local, no confirmation) → lands on checkout.
   - Sign-in path → lands on checkout.
   - Check the refund note at 360 and 1280 px.
4. The confirmation-link path can only run on staging after the Redirect URL allowlist is checked. I'll report it as unit-tested only unless it is run there.
5. Run `graphify update .`, commit, then open a PR titled `fix(pay): return to checkout after sign-in, refund window copy (PAY-02, PAY-11)`.
