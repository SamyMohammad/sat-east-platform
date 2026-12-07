# ADR-003: Payments

**Status:** Accepted (2026-12-07) · **Date:** 2026-10-05, revised 2026-12-07 · **Deciders:** Teacher (legal/business), Developer

## Context
One-time course purchases, Egypt first. Egyptian buyers use InstaPay, mobile wallets, cards, cash.
The teacher has no commercial register or tax card and will not get one (Q-03, final). Every
Egyptian gateway (Paymob, Fawry, Kashier) needs one.

## Decision (2026-12-07)
No payment gateway. Full design: [`2026-12-07-pay-manual-transfer-design.md`](../superpowers/specs/2026-12-07-pay-manual-transfer-design.md).
- **Manual transfer + in-app approval.** The student creates a payment request, pays by InstaPay or
  a mobile wallet, and uploads proof (reference, sender, receipt screenshot). The teacher or an
  `assistant` approves or rejects. Approval creates the enrolment on the server, in one transaction.
- **Activation codes** (PAY-06) stay for cash, gifts and schools.
- **Paymob is rejected for good** (no commercial register). It is not deferred.
- **International card payments are deferred.** A Merchant of Record (Paddle, Lemon Squeezy) is
  the only candidate. Research must confirm it accepts an individual in Egypt and pays out there
  before any commitment. USD prices wait for it.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| **Manual transfer + in-app approval (chosen)** | No papers, no gateway fees, server still grants access, works with InstaPay/wallets | Manual review; fake-screenshot risk (R-06) |
| Activation codes only | Zero fees, no papers | No self-service, teacher hands out every code |
| Paymob (rejected) | Strong in Egypt, cards + wallets | Needs commercial register / tax card (Q-03) |
| Fawry, Kashier (rejected) | Local cash network / cards | Same papers requirement |
| PayPal (rejected by owner) | Global | Owner choice |
| Stripe | Best DX | Not available for Egyptian-registered businesses |
| Merchant of Record (Paddle, Lemon Squeezy) (deferred) | Handles tax, accepts individuals, international cards | Unverified for Egypt payout; only worth it with international demand |

## Consequences
- Rule 2 holds: only server-side approval grants access. The client never sends an amount.
- Receiver details, expiry, refund window and proof retention come from `settings`.
- Notifications through Brevo from an Edge Function; the approval email is the receipt (PAY-10).
- Reviewer workload and fake receipts are the new risks (R-06). The reviewer screen warns to check
  the bank or wallet app before approving.
- Renewal (PAY-08), bundle (PAY-09) and USD (PAY-04) are deferred.
- Legal pages (Terms, Privacy, Refund policy) are still needed.

## Superseded: Paymob decision (2026-10-05)
Kept as history. **Paymob** as the online gateway plus activation codes, with the options Paymob,
Fawry, Stripe and codes only. Webhook rules: HMAC verification, idempotency, server-side price.

### Spike results (2026-10-08, superseded)
Findings: [`docs/spikes/2026-10-08-paymob.md`](../spikes/2026-10-08-paymob.md). The flow was
proven against a mock Paymob. Live test mode was never run. Rules recorded then:
- Match the webhook to the order by the **signed** Paymob order id + amount + currency, never by
  `merchant_order_id` (not covered by the HMAC).
- A declined attempt leaves the order `pending`, because Paymob allows a retry on the same order.
- Idempotency per transaction event (`private.payment_events`), not only `orders.gateway_txn_id`.
- The redirect is UX only. `payment-webhook` runs with `verify_jwt = false` and HMAC first.

## Action items
1. [x] Teacher: commercial register / tax card — not available, Paymob dropped (Q-03 final).
2. [x] Paymob spike — superseded; not continued.
3. [ ] Build the five stories of the spec (order lifecycle DB, checkout UI, Sales area, coupons, Brevo emails + refund).
4. [ ] Owner: confirm the Refund Policy wording.
5. [ ] Later, if international demand appears: research a Merchant of Record for an individual in Egypt.
