# ADR-006: Distribution — web first, app stores with care

**Status:** Accepted (Android, 2026-12-10) · **Date:** 2026-10-05 · **Deciders:** Teacher, Developer

## Context
Students use phone, tablet and laptop. Apple App Store and Google Play generally require their own
in-app purchase systems (with commission) for digital content sold and consumed inside the app, and
reject apps that link to or describe outside purchase methods; exact rules differ by region and
change over time. Selling courses inside native apps without IAP is a common rejection reason.
Native apps, however, give stronger content protection (screenshot blocking) and push notifications.

## Decision
1. **Launch on the web** (responsive Flutter web, works on all devices) — all purchases happen here.
2. Ship **Android and iOS apps as access apps** for students who already have an account: login,
   learning, mocks — **no prices, buy buttons or links to purchase** inside the apps.
3. Before store submission, re-check current Apple/Google guidelines for the target storefronts;
   if access-only apps are rejected, choose between adding IAP (price includes commission) or
   staying web-only (installable PWA).

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Web-first + access-only apps (proposed) | No commission; fastest launch | Store review risk for iOS |
| Native apps with IAP | Store-compliant purchase | 15–30% commission, IAP integration work, refund handling via stores |
| Web/PWA only | Simplest | No FLAG_SECURE / weaker protection; no store presence |

## Consequences
- Checkout code exists only in the web build (compile-time flag `ENABLE_PURCHASE`).
- App Store review needs a **demo student account** with an active enrollment.
- Revisit after the first store review outcome.

## Update 2026-12-10 (Android)
Accepted for Android: the Play app is a student access app with no purchase UI, no activation-code screen and no copy pointing to buying; staff roles are sent to the website. Plan and gaps: [Android on Google Play](../superpowers/specs/2026-12-10-android-play-store-design.md). iOS stays undecided.

## Update 2026-12-23 (Windows)
Accepted for Windows: a student-only access app, like Android, distributed through the Microsoft Store as an MSIX package. A native window can block screen capture, which a web page cannot; the website keeps working as today. No prices, purchase or activation, and staff roles are sent to the website. No notes cache on disk on Windows. Plan and stories: [Windows student app](../superpowers/specs/2026-12-23-windows-app-design.md).

## Update 2026-12-27 (Windows package)
The Microsoft Store access app is an MSIX package built by `scripts/windows-package.ps1`. Microsoft signs the Store package, so no certificate is bought. Release packages are built on CI: a `windows-vX.Y.Z` tag gives the prod package, and a manual run on `main` gives an unsigned staging package. Prod release uses its own GitHub environment, `windows-release`. Setup and the first Store upload: [Windows app setup](../setup/windows.md). Store text: [Microsoft Store listing](../setup/microsoft-store-listing.md).
