# Google Play store listing (lane G, A6)

Everything the owner types into Play Console for `com.elmenshawy.math`, ready to paste. Decisions: `docs/superpowers/specs/2026-12-10-android-play-store-design.md` (decision 11, A6 table). Re-check this file whenever the app starts collecting new data.

## 1. URLs

| Field | Value |
|-------|-------|
| Privacy policy | `https://menshawy-landing.tech11.workers.dev/privacy` |
| Account deletion | `https://menshawy-landing.tech11.workers.dev/delete-account` |
| Website | `https://menshawy-landing.tech11.workers.dev` |
| Contact email | the address in `CONTACT_EMAIL` (`apps/landing/main.js`) |

Redeploy the landing site (`apps/landing/README.md`) before submitting, so both pages are live. Update the URLs here and in Play Console when a custom domain arrives.

## 2. Main store listing

- **App name** (30 max): `Elmenshawy: SAT & EST Math`
- **Short description** (80 max): `Video lessons, practice and full mock exams for SAT and EST Math students.`
- **Category:** Education. **Tags:** Education, Exam preparation (pick the closest offered).
- **Full description** (4000 max):

```
Elmenshawy Math is the study app for students of Abdelrahman Elmenshawy's SAT and EST Math courses.

Sign in with the same account you use on the website and continue where you stopped:

• Video lessons for every topic, with your progress saved
• Lesson notes to read on your phone
• Practice questions with instant checking and clear explanations
• Homework and quizzes from your teacher
• Full-length mock exams with a score report
• A skills view that shows what to review next

The app is for students who already have an account. Courses are managed on the website.

SAT is a trademark registered by the College Board, which is not affiliated with, and does not endorse, this app.
```

Rules for the copy (ADR-006, decision 8): no prices, no "buy" or "activate" wording, no link to purchase. "SAT" is descriptive only, so keep the trademark line.

## 3. Graphics

| Asset | File | Spec |
|-------|------|------|
| App icon | `docs/store/android/icon-512.png` | 512 × 512 PNG, from the launcher icon (`apps/client/assets/launcher/icon_legacy.png`) |
| Feature graphic | `docs/store/android/feature-graphic.png` | 1024 × 500 PNG, no alpha. Source `feature-graphic.html`, render with `node scripts/render-store-graphics.cjs` |
| Phone screenshots | owner, see below | 2–8 images, 1080 × 1920 (9:16) |

### Screenshots

The Android app blocks screenshots while a student is signed in (`FLAG_SECURE`, SEC-03), so take them from the **staging web app** in Chrome:

1. Sign in on `https://sat-staging.pages.dev` as a demo student whose name is `Demo Student` (the name shows in the video watermark) with an active course and some progress.
2. DevTools → device toolbar → add a custom device 360 × 640, device pixel ratio 3 (gives 1080 × 1920).
3. ⋮ menu → **Capture screenshot** on each screen below.

Shot list, in this order: Home, course map, a video lesson (playing), a practice question with its explanation, a mock exam question, the mock score report. Use light theme and English content only. No prices, checkout or activation screens.

## 4. App content (Policy → App content)

| Section | Answer |
|---------|--------|
| Privacy policy | URL above |
| Ads | No, the app has no ads |
| App access | All functionality is restricted. Add a reviewer login: a student account on **`sat-prod`** with an active course (create it in A7, when `sat-prod` is restored). Instructions: "Sign in with the email and password below. The account has an active course." |
| Content rating (IARC) | Category: Education / Reference. Violence, sexuality, language, controlled substances, gambling: all No. Users interact with each other: No. Shares location: No. Digital purchases: No. Expected rating: Everyone / PEGI 3 |
| Target audience | 13–15, 16–17, 18 and over (not under 13, so the Families policy does not apply). Unintended appeal to children: No |
| News app | No |
| Health apps | No |
| Financial features | None |
| Government app | No |
| Data safety | Section 5 |
| Account deletion | Users can create an account in the app: Yes. Deletion URL above; deletion is also in **My account** in the app |

## 5. Data safety

Covers what the **Android app** collects. Payment proofs are uploaded on the website only, so they are not in this form (they are in the privacy policy).

General answers:
- Collects or shares any required user data: **Yes**.
- All data encrypted in transit: **Yes** (HTTPS only).
- Users can request deletion: **Yes** (URL above).
- Shared with third parties: **No**. Supabase, Cloudflare, Sentry and PostHog act as service providers on our behalf, which Play does not count as sharing.

| Data type (Play category) | Collected | Required or optional | Purposes | Where |
|---------------------------|-----------|----------------------|----------|-------|
| Personal info → Name | Yes | Required | App functionality, Account management | sign-up; video watermark |
| Personal info → Email address | Yes | Required | App functionality, Account management, Developer communications | sign-in; account emails |
| Personal info → User IDs | Yes | Required | App functionality, Analytics | account ID sent to Sentry and PostHog |
| App activity → App interactions | Yes | Required | App functionality, Analytics | lessons opened, video progress, analytics events |
| App activity → Other user-generated content | Yes | Required | App functionality | answers, scores, quiz and mock results |
| App info and performance → Crash logs | Yes | Required | App functionality (fixing crashes) | Sentry |
| App info and performance → Diagnostics | Yes | Required | App functionality, Analytics | Sentry performance data, PostHog |
| Device or other IDs | Yes | Required | App functionality, Fraud prevention / security | random device ID for the device limit; Turnstile check |

Not collected by the app: location, phone number, financial info, photos or files, contacts, messages, audio, health, web history, installed apps. Is the data processed ephemerally? No for all rows.

If the app later adds the AI tutor on Android, add App activity → Other user-generated content purpose "AI tutor messages" and update the privacy policy first.

## 6. Order of work in Play Console

1. Create the app (name above, default language English (United States), App, Free).
2. App content: every row of section 4 and the Data safety form.
3. Main store listing: text and graphics.
4. Internal testing release with the first AAB (A7, `docs/setup/android.md` §4).
