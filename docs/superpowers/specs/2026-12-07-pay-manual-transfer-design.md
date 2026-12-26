# Payments without a gateway — manual transfer + teacher approval

> Date: 2026-12-07 · Owner decisions from the payments grilling session of 2026-12-07.
> Supersedes the Paymob decision in `ADR-003`. Each build story still gets its own plan.

## Intent

The teacher has no commercial register or tax card and will not get one (Q-03, final). Every
Egyptian gateway (Paymob, Fawry, Kashier) needs one, and PayPal is out by owner choice. Students
must still be able to buy a course without WhatsApp back-and-forth, and the server must stay the
only place that grants access (rule 2).

## Decisions

| # | Decision |
|---|---|
| D1 | No payment gateway. Paymob is dropped, not deferred. |
| D2 | Egypt only for now. International card payments (a Merchant of Record such as Paddle or Lemon Squeezy) are deferred until there is real demand; research must confirm it accepts an individual in Egypt and pays out there before any commitment. USD prices (PAY-04 USD part) are deferred with it. |
| D3 | Primary flow: an in-app **payment request** the teacher approves. Activation codes (PAY-06, done) stay for cash, gifts and schools. |
| D4 | Methods: **InstaPay** (IPA address) and **one mobile wallet** number. Receiver details (IPA, wallet number, receiver name) live in `settings` and the teacher edits them in the dashboard. The student picks the method on the request. |
| D5 | Proof: transaction reference (required, unique per method), sender phone/account (required) and a receipt screenshot (required). Screenshots go to a private Storage bucket: the student uploads and reads only their own; reviewers read through a signed URL. Screenshots are deleted `proof_retention_days` (90) after the decision by `pg_cron`. |
| D6 | Order lifecycle below. The amount (price minus coupon) is locked server-side when the order is created. Approval creates the enrolment in the same transaction, with the access window of PAY-07 (same rule as code redemption). |
| D7 | Notifications: in-app (pending-count badge for reviewers, request status on the course page for the student) **and** email through Brevo from an Edge Function — new request → teacher; approved → student (this email is the receipt, PAY-10); rejected → student with the reason. The Brevo API key is an Edge Function secret. |
| D8 | In scope now: coupons (PAY-05), manual refund (PAY-11). Deferred: renewal (PAY-08, needs a second mock set), bundle (PAY-09, needs EST content and a bundle price). |
| D9 | Refund: allowed within `refund_window_hours` (24) of approval; teacher only. The server rejects a refund after the window; exceptions are done by hand in SQL. Money goes back outside the platform. Refund → order `refunded`, enrolment revoked. Policy text on the Refund Policy page and the checkout screen. |
| D10 | New role `assistant` (added to `public.user_role`). It does **not** pass `is_teacher()`. A new helper `can_review_payments()` is true for `teacher` and `assistant`. The assistant can list, approve and reject requests — nothing else (no refunds, codes, coupons, prices, transfer details, content). The teacher assigns/removes an assistant by the email of an existing account (`teacher_set_assistant`); removal returns the account to `student`. An assistant who signs in sees only the request review screen. Every approve/reject/refund records who and when. |
| D11 | Teacher dashboard gets one **Sales** area with tabs: Requests, Coupons, Codes, Prices (EGP price + transfer details), Assistants. Assistants see only Requests. Student side: **Buy** on the course page → amount + transfer details → upload proof → request status. Purchase UI stays web-only (`ENABLE_PURCHASE`, ADR-006). |

## Order lifecycle

```
awaiting_payment --(student submits proof)--> under_review
awaiting_payment --(no proof within order_expiry_hours = 48, pg_cron)--> expired
awaiting_payment --(student cancels)--> cancelled
under_review --(reviewer approves)--> approved   (enrolment created, same txn)
under_review --(reviewer rejects, reason required)--> rejected
rejected --(student resubmits proof on the same order)--> under_review
approved --(teacher refunds within refund_window_hours)--> refunded (enrolment revoked)
```

- One open order (`awaiting_payment` / `under_review` / `rejected`) per student per course. `cancelled` is not open.
- No new order while the student has an active enrolment in that course.
- Reviewer screen shows a fixed warning: approve only after seeing the transfer in the bank or
  wallet app yourself — screenshots are easy to fake.

## New `settings` keys

| Key | Default |
|---|---|
| `payment_methods` | `{"instapay":{"ipa":"","receiver_name":""},"wallet":{"number":"","provider":"","receiver_name":""}}` |
| `order_expiry_hours` | 48 |
| `proof_retention_days` | 90 |
| `refund_window_hours` | 24 |

## Security notes

- Amount is computed only on the server from `prices` and `coupons`; the client never sends it.
- Coupon use count is incremented on approval, not on order creation; the coupon is re-checked
  at creation and the locked amount is honoured at approval.
- Proof bucket: private, RLS per owner; path `{user_id}/{order_id}/...`; size and MIME limits.
- Rate limit order creation and proof submission (`private` rate-limit table).
- Every new table ships with RLS + a pgTAP test; every RPC gets an explicit grant (rules 3, 9).

## Story 2 — student checkout (decisions 2026-12-09)

| # | Decision |
|---|---|
| S2-1 | Checkout has its own route `/catalogue/:slug/buy` (web only, behind `ENABLE_PURCHASE`, sign-in required). One screen that follows the order state from `get_my_orders`: choose method (InstaPay / wallet) + target test date (date picker; server range: yesterday .. today + `test_date_max_days`) + optional coupon code → awaiting payment (locked amount from the server, receiver details with copy buttons, expiry countdown) → proof form (transaction reference, sender phone/account, receipt screenshot JPEG/PNG/WebP) → under review → rejected (reason shown, resubmit proof on the same order) → approved (go to course) / expired (start a new request) / cancelled. |
| S2-2 | If the receiver details for a method are empty (the teacher has not set them yet), checkout shows a "transfer details not set up yet" state and no proof form. |
| S2-3 | The course page shows the student's open order status and switches its main button: Buy / Continue payment / View request / Go to course (enrolled). |
| S2-4 | The coupon field moves into story 2 (from story 4). Story 4 keeps coupon admin (the teacher creates coupons) and the Codes tab. |
| S2-5 | The order history page (PAY-10, screen S-33) moves into story 2 (from story 5): route `/orders`, a list of all my orders (course, amount, method, status, dates, reject reason). Receipts by email stay in story 5. |
| S2-6 | New student RPC `cancel_my_order(p_order_id uuid)`: only the owner, only while status = `awaiting_payment` (before proof is sent). It sets the new order status `cancelled` (added to `public.order_status`). Returns `{ok:true, order_id, status:'cancelled'}` or `{ok:false,error}` with `order_not_found` / `order_not_open`; raises `not_authenticated`. Rate limited with the same key family as orders. It lets a student change method or coupon without waiting 48 h. `cancelled` is not an open status (it does not block a new order). No proof screenshot exists in `awaiting_payment`, so nothing to delete. |
| S2-7 | The file picker used by the teacher screens moves to `lib/core` so checkout can share it (no new package). |
| S2-8 | Doc fix: `rate_limited` from `private.hit_rate_limit` is raised (a Postgres exception), not returned. `docs/07` is corrected. |

## Story 3 — teacher Sales area (decisions 2026-12-10)

| # | Decision |
|---|---|
| S3-1 | One **Sales** entry in the teacher navigation with tabs Requests, Prices, Assistants; each tab is its own route (`/teacher/sales/requests`, `/teacher/sales/prices`, `/teacher/sales/assistants`). Story 4 adds Coupons and Codes tabs (S4-1). On phones Sales sits in the drawer, not the bottom nav (five items is the 360 px limit). |
| S3-2 | The **assistant** uses the same teacher shell with only Sales → Requests and sign out: no bottom nav, no question-review badge. The router sends an assistant to `/teacher/sales/requests` from sign-in, from any student route and from every other `/teacher` route; auth routes stay reachable. |
| S3-3 | Refund (PAY-11) stays in story 5 with the refund wording. |
| S3-4 | Reviewers see a pending badge on Sales: the `total` of `list_payment_requests('under_review', 1)`. No new RPC. Refreshed on navigation and after each approve or reject. |
| S3-5 | Two new teacher-only read RPCs: `teacher_list_prices()` (every course, drafts included, with its active EGP `full` price or null) and `teacher_list_assistants()` (name, email, since). |
| S3-6 | The proof screenshot is downloaded as bytes through Storage (reviewers can read through RLS) and shown in the app in a zoomable dialog. No signed URL, no CSP change. A missing object shows "Screenshot no longer available". |
| S3-7 | The Sales area, its badge and assistant routing exist only when `ENABLE_PURCHASE` is on (ADR-006). With the flag off an assistant gets the student app. |
| S3-8 | Request detail: list and detail side by side on wide screens; on phones a full-screen route `/teacher/sales/requests/:orderId`. Detail: student, course, amount, method, target test date, reference, sender, screenshot, the fixed warning (approve only after seeing the transfer in your bank or wallet app), Approve (confirm) and Reject (reason 1-500 characters). |
| S3-9 | `invalid_state` on a decision means someone else already decided it: show "This request was already decided" and refresh. `forbidden` on a decision means the reviewer's own order. The status filter offers Under review (default), Awaiting payment, Approved, Rejected, Expired, Refunded and All; never `cancelled` (the RPC rejects it). |

Found while planning story 3: the screenshot purge after `proof_retention_days` (D5) has no cron job yet; it is a story 5 follow-up.

## Story 5 — refund, emails, purge (decisions 2026-12-15)

| # | Decision |
|---|---|
| S5-1 | Split into three PRs in this order: (a) refund UI, (b) Brevo emails, (c) proof screenshot purge cron. (a) first because A5 account deletion also touches `orders`. |
| S5-2 | Refund: `teacher_refund_order` already exists (story 1). PR (a) is client only: a Refund button in the approved request detail, teacher only (hidden for the assistant), shown while inside `refund_window_hours`, behind a confirm dialog that states the money goes back outside the platform. Maps `refund_window_closed` to English copy. Refund policy wording on the checkout screen. |
| S5-3 | Emails (D7): one Edge Function calls the Brevo API; the key is an Edge Function secret. Events: new request to teacher, approved to student (receipt), rejected to student with the reason. |
| S5-4 | Purge: `pg_cron` job deletes screenshots in the proof bucket `proof_retention_days` after the decision (D5). |

## Story 4 — coupon admin and codes (decisions 2026-12-12)

| # | Decision |
|---|---|
| S4-1 | Tabs follow D11: Requests, Coupons, Codes, Prices, Assistants. Routes: `/teacher/sales/coupons`, `/teacher/sales/codes`, `/teacher/sales/codes/:batchId`. Teacher only, behind `ENABLE_PURCHASE` (S3-7). An assistant is sent to Requests from all three. |
| S4-2 | Coupon codes are 3-32 characters from `A-Z 0-9 - _`, stored in capitals. The code can't change after creation. A coupon made in SQL may have another shape: it stays editable and its code is resent unchanged. |
| S4-3 | Discount and course scope are editable until an order uses the coupon, then locked (`in_use`). Max uses, expiry and active are always editable. There is no delete: deactivate instead. Open orders keep their locked amount. |
| S4-4 | **Owner decision (2026-12-12): a coupon can never make a course free.** Saving an **active** coupon of 100%, or of a fixed amount at or above the price (its course, or the cheapest published course for an "All courses" coupon), fails with `coupon_covers_price`. `create_order` also returns `invalid_coupon` if the result is 0, in case the price drops later. Free access goes through activation codes. |
| S4-5 | Expiry is a day: the coupon works through the end of that day in the teacher's device time zone. The client sends the next local midnight as a UTC instant. No day means no expiry. |
| S4-6 | Codes are managed by batch. A batch has a course, a required label (1-120 characters) and 1 to `code_batch_max` (100) codes. `activation_codes.batch_id` ties them together; existing codes are grouped by course, note and creation time. |
| S4-7 | After generating, the app opens the batch page. It lists every code with its redemption (student name, email, date) and has "Copy unused codes", so codes can be copied again later. |
| S4-8 | Codes may be generated for a draft course; the form says students can redeem only after it is published. |
| S4-9 | Activation codes never go into `audit_log`, app logs, analytics or error reports. Audit rows hold ids and counts. |
| S4-10 | **Owner decision (2026-12-12): the Sales area stays off in the production web build during the beta** (S3-7 unchanged). The codes-only beta keeps generating codes in the SQL editor until the flag is turned on. |
| S4-11 | **Owner decision (2026-12-14): turn purchase on in the production web build** (`ENABLE_PURCHASE: true` in `deploy-prod.yml`). Replaces S4-10. Android builds stay off (ADR-006). |

## Follow-ups (2026-12-16)

| # | Decision |
|---|---|
| F-1 | **Return to checkout (PAY-02).** Signed out, Buy goes to `/sign-up?from=/catalogue/<slug>/buy`; a signed-out visit to a checkout path is redirected to `/sign-in?from=…`. After sign-in or sign-up a student lands on checkout instead of home. Only `/catalogue/<slug>/buy` is accepted as `from`/`next` (no open redirect); a teacher or assistant ignores it. The sign-up email-confirmation link carries `?next=<path>` (`emailRedirectTo`); the app opens `/sign-in?from=…` and, once the PKCE exchange signs the student in, returns to checkout. Staging and prod Auth Redirect URLs must allow `https://<site>/?next=…` (for example `https://<site>/**`), otherwise Supabase falls back to the site URL. |
| F-2 | **Refund wording on checkout (PAY-11).** "Refunds are possible within {N} hours of approval. Your teacher sends the money back outside the platform, and your access to the course ends." `{N}` is `settings.refund_window_hours`, read by the signed-in student ("settings: signed-in reads"); "1 hour" when N is 1. If the setting cannot be read: "Refunds are possible for a short time after approval. …" (no hardcoded number). |

## Stories (to plan separately)

1. DB: order lifecycle, proofs, `assistant` role, `can_review_payments()`, settings, RPCs, cron, tests.
2. Student checkout UI (web): Buy → transfer details → proof upload → status; coupon field; cancel; order history (PAY-10, S-33).
3. Teacher Sales area: Requests (+ assistant view), Prices/transfer details, Assistants.
4. Coupon admin (PAY-05, teacher creates coupons) + Codes tab (generate batch, redemptions).
5. Emails and receipts via Brevo Edge Function (D7); refund (PAY-11).

## Open

- Q-09: bundle discount still open (deferred with PAY-09).
- Legal pages (Terms, Privacy, Refund) text — owner to confirm the refund wording. Checkout wording confirmed 2026-12-16 (F-2); the legal pages are still open.
