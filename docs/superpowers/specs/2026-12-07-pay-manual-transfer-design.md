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
| S3-1 | One **Sales** entry in the teacher navigation with tabs Requests, Prices, Assistants; each tab is its own route (`/teacher/sales/requests`, `/teacher/sales/prices`, `/teacher/sales/assistants`). Story 4 adds Coupons and Codes tabs. On phones Sales sits in the drawer, not the bottom nav (five items is the 360 px limit). |
| S3-2 | The **assistant** uses the same teacher shell with only Sales → Requests and sign out: no bottom nav, no question-review badge. The router sends an assistant to `/teacher/sales/requests` from sign-in, from any student route and from every other `/teacher` route; auth routes stay reachable. |
| S3-3 | Refund (PAY-11) stays in story 5 with the refund wording. |
| S3-4 | Reviewers see a pending badge on Sales: the `total` of `list_payment_requests('under_review', 1)`. No new RPC. Refreshed on navigation and after each approve or reject. |
| S3-5 | Two new teacher-only read RPCs: `teacher_list_prices()` (every course, drafts included, with its active EGP `full` price or null) and `teacher_list_assistants()` (name, email, since). |
| S3-6 | The proof screenshot is downloaded as bytes through Storage (reviewers can read through RLS) and shown in the app in a zoomable dialog. No signed URL, no CSP change. A missing object shows "Screenshot no longer available". |
| S3-7 | The Sales area, its badge and assistant routing exist only when `ENABLE_PURCHASE` is on (ADR-006). With the flag off an assistant gets the student app. |
| S3-8 | Request detail: list and detail side by side on wide screens; on phones a full-screen route `/teacher/sales/requests/:orderId`. Detail: student, course, amount, method, target test date, reference, sender, screenshot, the fixed warning (approve only after seeing the transfer in your bank or wallet app), Approve (confirm) and Reject (reason 1-500 characters). |
| S3-9 | `invalid_state` on a decision means someone else already decided it: show "This request was already decided" and refresh. `forbidden` on a decision means the reviewer's own order. The status filter offers Under review (default), Awaiting payment, Approved, Rejected, Expired, Refunded and All; never `cancelled` (the RPC rejects it). |

Found while planning story 3: the screenshot purge after `proof_retention_days` (D5) has no cron job yet; it is a story 5 follow-up.

## Stories (to plan separately)

1. DB: order lifecycle, proofs, `assistant` role, `can_review_payments()`, settings, RPCs, cron, tests.
2. Student checkout UI (web): Buy → transfer details → proof upload → status; coupon field; cancel; order history (PAY-10, S-33).
3. Teacher Sales area: Requests (+ assistant view), Prices/transfer details, Assistants.
4. Coupon admin (PAY-05, teacher creates coupons) + Codes tab (generate batch, redemptions).
5. Emails and receipts via Brevo Edge Function (D7); refund (PAY-11).

## Open

- Q-09: bundle discount still open (deferred with PAY-09).
- Legal pages (Terms, Privacy, Refund) text — owner to confirm the refund wording.
