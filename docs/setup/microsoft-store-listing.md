# Microsoft Store listing (SEC-13, W5)

Everything the owner types into Partner Center for the Windows app, ready to paste. Decisions: `docs/superpowers/specs/2026-12-23-windows-app-design.md`. Same rules as the Play listing (`docs/setup/play-store-listing.md`). Re-check this file whenever the app starts collecting new data.

Field limits were not verified for this text. Check each limit in Partner Center before pasting.

## 1. URLs

| Field | Value |
|-------|-------|
| Privacy policy | `https://menshawy-landing.tech11.workers.dev/privacy` |
| Account deletion | `https://menshawy-landing.tech11.workers.dev/delete-account` |
| Website | `https://menshawy-landing.tech11.workers.dev` |
| Contact email | the address in `CONTACT_EMAIL` (`apps/landing/main.js`) |

Redeploy the landing site before submitting, so both pages are live. Update the URLs here and in Partner Center when a custom domain arrives.

## 2. Product listing

- **App name:** `Elmenshawy Math`. Check the reservation in Partner Center.
- **Short description:** `Video lessons, practice and full mock exams for SAT and EST Math students.`
- **Category:** Education. Pick the closest sub-category offered.
- **Full description:**

```
Elmenshawy Math is the study app for students of Abdelrahman Elmenshawy's SAT and EST Math courses.

Sign in with the same account you use on the website and continue where you stopped:

• Video lessons for every topic, with your progress saved
• Lesson notes to read on your computer
• Practice questions with instant checking and clear explanations
• Homework and quizzes from your teacher
• Full-length mock exams with a score report
• A skills view that shows what to review next

Lesson videos and notes are protected on Windows: the app asks Windows to block screen capture of its window.

The app is for students who already have an account. Courses are managed on the website.

SAT is a trademark registered by the College Board, which is not affiliated with, and does not endorse, this app.
```

Rules for the copy (ADR-006, decision 8): no prices, no "buy" or "activate" wording, no link to purchase. Keep the SAT trademark line.

## 3. Graphics and screenshots

| Asset | Source | Spec |
|-------|--------|------|
| Store logo | `docs/store/android/icon-512.png` | Check the size in Partner Center |
| Screenshots | owner, see below | Check the size and count in Partner Center |

The Windows app blocks screen capture of its window by design, so screenshots of the app come out black. Take them from the **staging web app** in Chrome, as for the Play listing (`docs/setup/play-store-listing.md` §3):

1. Sign in on `https://sat-staging.pages.dev` as a demo student with an active course and some progress.
2. Use a desktop window size that Partner Center accepts.
3. Capture each screen below.

Shot list, in this order: Home, course map, a video lesson (playing), a practice question with its explanation, a mock exam question, the mock score report. Use light theme and English content only. No prices, checkout or activation screens.

## 4. Reviewer notes (Partner Center certification)

- Sign-in: a student account on `sat-prod` with an active course. The owner creates it and enters the email and password in Partner Center. Do not paste the password into this file.
- Text for the reviewer: "Sign in with the email and password above. The account has an active course. The app shows lesson videos and notes with capture protection on, so screenshots and recordings of those screens are black by design. Sign-in uses the same security check as the website."
- The app has no purchase, price or activation screens.

## 5. Data collection (Partner Center privacy questions)

Covers what the **Windows app** collects. It uses the same services as the Android app. Payment proofs are uploaded on the website only, so they are not in this form (they are in the privacy policy).

- Collects personal data: **Yes**.
- Data is sent encrypted: **Yes** (HTTPS only).
- Users can ask for deletion: **Yes** (URL above).
- Shared with third parties: **No**. Supabase, Cloudflare, Sentry and PostHog act as service providers on our behalf.

| Data | Collected | Purpose |
|------|-----------|---------|
| Name | Yes | Account, the name shown over videos and stamped on notes |
| Email address | Yes | Sign-in, account emails |
| User ID | Yes | Account, analytics |
| Learning activity (lessons opened, progress, answers, scores) | Yes | App functionality, analytics |
| Crash logs and diagnostics | Yes | Fixing crashes, analytics |
| Device ID ("Windows app" device label) | Yes | Device limit, security check |

The Windows app does not use the camera, microphone, location, contacts or files, and it does not save lesson notes on the computer.

Check each answer against the Partner Center questionnaire when it is shown.

## 6. Order of work in Partner Center

1. Register the developer account and reserve the name (section 2).
2. Copy the package identity values into the `windows-release` variables (`docs/setup/windows.md` §4).
3. Fill the listing, screenshots, reviewer notes and data collection (sections 2 to 5).
4. Upload the tagged `.msix` package by hand (`docs/setup/windows.md` §6).
