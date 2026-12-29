# 04 — User Flows & Screen Inventory

## 1. Core student flows

### 1.1 Discover → buy
```
Landing page → Course page → Sign up → (Free Topic 1)
     → Checkout → Payment gateway → Webhook → Enrolment active → Course map
```

### 1.2 Topic loop
```
Course map → Topic
   Video (≥80% watched)
     → Notes (opened)
       → Practice (≥10 attempted)
         → Homework (submit → auto-grade → report)
           → Quiz ──pass (≥75%)──→ Next topic unlocked
                 └─fail──→ Review set on missed skills → cooldown 12h → Retake (new questions)
```

### 1.3 Mock phase
```
All topics passed  OR  ≤30 days to test date
   → Mock plan (suggested schedule)
     → Pre-exam screen (rules, device tip: use laptop/tablet)
       → Module 1 (22 Q, 35 min)
         → Module 2 routed easy/hard (22 Q, 35 min)
           → Score report → Drill set → Next mock
```

### 1.4 Ask for help
```
Answered question → "Ask AI" → AI explains from stored solution
   → "Still confused" → Teacher inbox → Teacher reply / added to live session
```

### 1.5 Teacher daily loop
```
Dashboard (alerts: stuck, inactive, reports, escalations)
   → Completion matrix → filter "homework not submitted" → announce / message
   → Review queue (reported questions) → fix key → auto re-grade
```

## 2. Screen inventory

### Public
| # | Screen | Notes |
|---|--------|-------|
| S-01 | Landing page | Hero, courses, teacher bio, results/testimonials (real only), FAQ |
| S-02 | Course page | Syllabus by unit/topic, free topic CTA, price in local currency. Main button follows the student's order (web, PAY-02): Buy (no open order) / Continue payment (`awaiting_payment`) / View request (`under_review` or `rejected`) / Go to course (enrolled). Expired or cancelled orders show Buy again. Access app: signed out, "Sign in to try the free topic" sits by each Free tag and at the end of the page; the course list is titled Courses. |
| S-03 | Sign up / Sign in / Reset password | Email + Google. App builds: password reset is done on the website (the screen links there); check-inbox and the unconfirmed-email banner offer 'Send it again' (60 s cooldown); sign-up pins the security check above the button. A stored session with no connection at launch shows the offline page (`/offline`, Retry / Sign out) with nothing else reachable. |
| S-04 | Legal: Terms, Privacy, Refund policy | Required by payment gateway |

### Student

Section navigation uses the visible page. On native desktop, Back shortcuts work on subpages, and Ctrl+1 through Ctrl+5 switch sections while section navigation is shown. F5 and Ctrl+R refresh the visible Home, Courses, Topic, Skills, Mock Exams hub, or Profile page on native desktop. Page Up, Page Down, Home and End scroll the current page.

| # | Screen | Notes |
|---|--------|-------|
| S-10 | Onboarding: profile + target test + test date | Sets access window |
| S-11 | Device limit screen | List devices (last used, short device code), remove one; one sign-out button. Access app with no change left: "Contact your teacher" when configured. |
| S-12 | Home | Continue card with a step-specific action, next deadline-free step, streak, upcoming live session. Beta (LRN-07, 2026-11-02): greeting, continue card, course progress, expiry banner; no streak or live session yet. Access app with no course or an ended one (also My courses, Skills and Mock exams): one shared card with "Check again" (the no-course card also has the signed-in email, "Sign out" and, where the preview rule allows, "Try the free topic"), and "Contact your teacher" when the build sets `SUPPORT_CONTACT`. Home, My courses and Skills reload it when the app returns to the foreground. While a mock exam's clock is running (MCK-01), Home shows a banner at the top with "Resume". |
| S-13 | My courses | SAT / EST cards, access expiry |
| S-14 | Course map | Units → topics, lock states, progress rings. The map initially reveals the current topic. The head links to the numbered topic beside progress, and the current card says Open topic. Empty and error cards share the map reading column. |
| S-15 | Topic page | One path of up to 5 steps (Video, Notes, Practice, Homework, Quiz): the current step is the open card with the only primary action, finished steps use compact expandable rows while another step is current, and the current card is brought fully into view on first load when needed. Locked steps say what unlocks them. A visible topic refreshes when its quiz cooldown ends or when the app resumes after three minutes away. A failed automatic refresh keeps the topic visible, and a failed cooldown refresh retries with increasing delays. The shell header links back to Courses, and a passed topic links to the next one (spec `superpowers/specs/2026-12-19-topic-page-redesign-design.md`) |
| S-16 | Video player | Encrypted HLS player (DRM later), chapters, moving watermark; titled with the topic, "Watched" mark, end card (watch again, next step); click to play, double-click or F for full screen, M to mute, speeds 0.75x to 2x; full screen controls fade after 3 s while playing (not while assistive technology is on); a failed progress save retries for up to 3 heartbeats without stopping playback; a closed video (and closed notes) says what opens it, with Back to topic; on Windows the screen stays awake only while the video plays |
| S-17 | Notes viewer | Paged PDF viewer (identity stamped into the file by the server), no download; bar with page number (editable), previous/next, zoom, Fit width and Fit page; opens at most 800 px wide; Page Down, Page Up and Space move 90% of the view |
| S-18 | Practice setup | Subtopic + difficulty filters |
| S-19 | Question player (practice mode) | Immediate feedback with links to off-screen hints or worked examples. Close and load errors lead back to the topic. The summary’s primary See next step action opens the topic, where step availability is shown. |
| S-20 | Homework player | Navigator, autosave, submit confirm; Mark for review in the question header; choices can be crossed out (not restored on reopening: the start call does not return them) |
| S-21 | Result report (homework/quiz) | Score, per-skill, time per Q, review answers. The report lists incorrect or unanswered questions first, marks the chosen and correct choices on the choices themselves, and names the topic when the caller knew it. The report sits under the capture cover and watermark |
| S-22 | Quiz player | Timer, no feedback, spiral questions. The quiz route hides section navigation and the shell header; Leave quiz in the exam bar, Back and section changes ask before leaving a running quiz, as does closing the Windows window. Choices can be crossed out (saved with the answers, not restored on reopening). The result shows its actions directly under the score (after a fail, Review answers is primary); on windows under 800px high the pass band is compact and the fail illustration is dropped; the skill tip links to the topic practice. |
| S-23 | Quiz failed → review set | Opened from the topic's Quiz step (Start / Continue review): the practice question flow on the missed skills, resumes at the first unanswered question, ends with a link back to the topic, which shows when the retake opens |
| S-24 | Skills / analytics | Weekly mastery out of 100 with a labelled quiz pass mark, and missed answers as a share of attempts. Topic rows and skills with a known topic open that topic; locked topics are never linked or offered for practice. Practice actions open practice when progress confirms access. On wide pages, Weekly mastery and All skills sit beside the main content, with Topics in two columns below. |
| S-25 | Mistake notebook | Filter by topic/skill, re-attempt |
| S-26 | AI tutor panel | Chat bound to one question; escalate button |
| S-27 | Mock hub | Mock list, plan, score history, log official score. A finished form shows "View report" (opens S-31) |
| S-28 | Mock pre-exam | Rules, tools tour, Back to Mock Exams in the shell header. Says there is no built-in calculator yet, names the reference sheet and, where there is a keyboard UI, lists the shortcuts |
| S-29 | **Exam screen (Bluebook-style)** | See 08 §4. Built (MCK-01): `/mock-exams/run/:groupId`, shared `QuestionView`, review page, reference sheet, Leave in the exam bar, leave guard (also on Windows close during a module). From 1000px wide the reference sheet is a non-modal side panel under the exam bar (Esc or Close returns focus to Reference); narrower windows keep the sheet or dialog, two columns where they fit |
| S-30 | Module break / transition | Built (MCK-01): gap view with server-synced countdown |
| S-31 | Mock score report | Range, domains, time analysis, drill set CTA. Basic report built (MCK-04) on the run route `/mock-exams/run/:groupId`, also reopened from the hub: range, route, per module, per domain and per skill, then every question wrong-first with key and explanation; time chart, marked list and drill set still open |
| S-32 | Live sessions | Upcoming (local time) + recordings |
| S-33 | Checkout / order history / receipts | Order history at `/orders` (web, PAY-10): all my orders, newest first, each with course, amount, method, status, dates and the reject reason; a row opens its checkout. Receipts by email come later (lane F story 5). The checkout itself is the screen below. |
| S-33a | Checkout (new id: a sub-screen of S-33, the S-number list has no gap) | Route `/catalogue/:slug/buy`, web only (`ENABLE_PURCHASE`), sign-in required; follows the order state from `get_my_orders`. States: (1) choose method (InstaPay / wallet), target test date, optional coupon; (2) awaiting payment: locked amount, receiver details with copy buttons, expiry countdown, Cancel request; (3) proof form: transaction reference, sender phone/account, receipt screenshot (JPEG/PNG/WebP); (4) under review; (5) rejected: reason and resubmit proof on the same order; (6) approved: go to course; (7) expired: start a new request; (8) cancelled; (9) transfer details not set up yet (receiver empty): no proof form. |
| S-34 | Profile & settings | One scroll shows Your details (name, email, course and access dates), Devices, Appearance, collapsed Change password, Open-source licences on Windows, Sign out and Delete account. At about 900 px of content width, details sit beside Devices, Appearance and Change password. A scheduled deletion shows at the top with Cancel deletion. Deleting is behind 'Delete account…' and a dialog. Access app: "Contact your teacher" when configured. Returning to the screen reloads it. |
| S-35 | Notifications center | |

### Teacher (admin area of the same app, best on laptop)
| # | Screen | Notes |
|---|--------|-------|
| T-01 | Dashboard | KPIs, alerts, sales |
| T-02 | Course builder | Tree + detail panel for units/topics/subtopics; per-topic readiness (video, notes, practice, homework, quiz); drag or menu reorder; publish warns when incomplete (spec `superpowers/specs/2026-12-16-course-builder-redesign-design.md`) |
| T-03 | Topic editor | Attach videos, notes, pool settings, publish |
| T-04 | Video upload | Direct upload to video host, processing status |
| T-05 | Question bank browser | Filters: topic, subtopic, skill, difficulty, status, pool |
| T-06 | Question editor | Markdown+LaTeX live preview, choices, answer, explanation, tags |
| T-07 | Import | Upload JSON/CSV, validation report, commit |
| T-08 | Review queue | Needs-review + student reports |
| T-09 | Completion matrix | Students × steps, filters, export |
| T-10 | Student detail | Progress, attempts, devices, enrolments, override unlock |
| T-11 | Class insights | Hardest questions, wrong-option stats, stuck students |
| T-12 | AI escalations inbox | Reply / add to live session |
| T-13 | Live sessions manager | Schedule, attach recording |
| T-14 | Mock templates & mock sets | Blueprint config, generate set. Built (MCK-03, `/teacher/mock-exams`): readiness / shortage report, forms list, assemble a form per set; form detail `/teacher/mock-exams/:set/:form` with preview, swap, delete draft, publish. Blueprint is read-only (changed by migration) |
| T-15 | Coupons & activation codes | Built in the Sales area, see T-18 (Coupons and Codes tabs) |
| T-16 | Announcements | |
| T-17 | Settings | Pass mark, cooldown, device limit, access window, pool split |
| T-18 | Sales | Lane F story 3 (PAY-03, ADM-05, ADM-08), web, behind `ENABLE_PURCHASE`. Tabs: **Requests** (`/teacher/sales/requests`: status filter, paged list, detail with proof screenshot, fixed bank-check warning, Approve / Reject with reason; phones open `/teacher/sales/requests/:orderId`), **Prices** (EGP price per course + InstaPay / wallet transfer details), **Assistants** (add by email, remove). Pending badge on the nav entry. An assistant sees only Requests. **Coupons** (`/teacher/sales/coupons`, PAY-05: cards with status, New coupon / Edit / Activate / Deactivate; percent or fixed EGP, course or all, max uses, last day; discount and course lock once an order uses it; an active coupon can't make the price 0) and **Codes** (`/teacher/sales/codes`, PAY-06: Generate codes for a course with a required label and a count up to `code_batch_max`; batch cards; `/teacher/sales/codes/:batchId` lists every code with its redemption and has Copy unused codes) are teacher only: an assistant is sent back to Requests (story 4) |

## 3. Responsive rules
- Phone (≤ 600 px): bottom nav, single column, question player full screen.
- Tablet (600–1024 px): two-pane where useful (navigator + question).
- Laptop (≥ 1024 px): exam screen mirrors Bluebook split layout; teacher area designed for this size first.
- Exam screen on phone: allowed but shows a warning recommending tablet/laptop.
- Windows restores the last window bounds and maximized state if the title bar is still reachable, fitting the bounds to the current monitor's work area. The default is a centered 1280 × 720 logical window fitted to the work area. It starts maximized if the work area is narrower than 1300 or shorter than 740 logical pixels. The window appears after about one second if the first Flutter frame is delayed.
- A Windows close request can be cancelled by a screen that registers an exit guard. Windows shutdown and sign-out proceed without confirmation.
