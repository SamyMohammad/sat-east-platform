# Setup: sign-in email and Google (A-1, AUTH-01)

Decisions (docs/02 AUTH notes): email confirmation is on in staging and prod, and Google sign-in
is coded in A-1 but shown only once the steps below are done.

## 0. Site URL (every hosted project, before the first sign-up)
Supabase dashboard → Authentication → URL Configuration:
- **Site URL** = the web app URL (staging `https://sat-staging.pages.dev`; prod: its domain).
- **Redirect URLs** add `<web app URL>/**`.
- Also add `<web app URL>/?flow=recovery` for password reset; staging:
  `https://sat-staging.pages.dev/?flow=recovery`. Native reset deep links are
  deferred until the store builds.

### Password policy
Hosted projects must match `supabase/config.toml`: minimum length **8** and required characters
**letters and digits** (`password_requirements = "letters_digits"`). Dashboard → Authentication →
Sign In / Providers → Email (or Attack Protection / password settings). The client mirrors the rule
for UX only; GoTrue re-validates and answers `weak_password`.

### Captcha (Cloudflare Turnstile)
Sign-up, sign-in and password-reset requests carry a Turnstile token, on the web and in the Android and Windows apps.
The app runs the challenge in a WebView on `<web app URL>/app-captcha/`, a page the web build serves
(`apps/client/web/app-captcha/`). It lives on the web app's own host, so the widget needs no extra
hostname and web and app share one site key (Supabase holds one CAPTCHA secret per project).
1. Cloudflare dashboard → Turnstile → add a widget. Hostnames: `sat-staging.pages.dev` and the prod
   web hostname. Managed mode.
2. Supabase dashboard → Authentication → Attack Protection → enable CAPTCHA, provider
   **Turnstile**, paste the **secret key** there (never in the repo or in `env/*.json`).
3. Put the **site key** (public) in the client build as `TURNSTILE_SITE_KEY` in `env/<flavor>.json`.
   Empty means captcha off: no widget and no token. Turn the Supabase CAPTCHA setting on only
   together with a client build that has the key, otherwise sign-in is rejected with
   `captcha_failed`.
   Mobile builds also need `WEB_APP_URL`, the web app's origin (public, `https://host`, no path).
   With a key but no valid `WEB_APP_URL` the form shows "The security check didn't load."; the
   Android release workflow refuses to build that combination. The key must be the same as the
   web build's.
   **Deploy order:** the web deploy that contains `/app-captcha/` goes out before an app build
   that uses it, and a web rollback past it breaks app sign-in. The Windows app (WebView2) also
   needs the page version whose `app-captcha.js` reads the channel as `window.CaptchaBridge` or the
   global `CaptchaBridge` (the Windows plugin declares it as a global const): against the older page
   the Windows form never gets `ready` and shows "The security check didn't load." The page is served
   with `Cache-Control: no-cache` (`/app-captcha/*` in `web/_headers`), so a deploy takes effect at once.
   Likewise the migration `20261226100000_sec13_device_platform_windows.sql` (device platform
   `windows`) must be on the server before a Windows app is released against it.
4. The CSP in `apps/client/web/_headers` already allows `https://challenges.cloudflare.com`.
   Local Supabase keeps captcha off (`[auth.captcha]` stays commented in `config.toml`).
5. Do not remove the web hostname from the widget: the app page is served from it, so both web and
   app sign-in would stop. Error `110200` in Sentry (reported by the app, code only) means the
   hostname is missing from the widget.

The default Site URL is `http://localhost:3000`. If it is left as is, the confirmation link still
confirms the email, but it then redirects to localhost and shows "This site can't be reached".

## 1. Email sender (SMTP), needed before beta
Supabase's built-in mailer is rate-limited and meant only for testing.
1. Use Brevo SMTP (host `smtp-relay.brevo.com`, port `587`). Verify the sending domain.
2. Supabase dashboard → Project settings → Authentication → SMTP: fill in host, port, login and
   key. The login and key live in the GitHub secrets `BREVO_SMTP_LOGIN` / `BREVO_SMTP_KEY` and are
   set on prod at go-live; they never go in the repo.
3. Authentication → Providers → Email: turn **Confirm email** on (staging and prod). Local dev
   keeps `enable_confirmations = false` in `supabase/config.toml`.
4. Edit the confirmation and reset-password templates to read in English (UI copy rule 8).

## 2. Google sign-in
1. In Google Cloud console, create project `sat-east`, then set up the OAuth consent screen
   (External, app name, support email, logo).
2. Create an OAuth client ID of type **Web application**, with this authorised redirect URI:
   `https://<project-ref>.supabase.co/auth/v1/callback` (one per Supabase project: staging, prod).
3. Supabase dashboard → Authentication → Providers → Google: enable it and paste the client ID and
   secret. The secret goes only into the dashboard.
4. Authentication → URL configuration: the site URL is the web app URL, and the redirect URLs add
   the mobile deep link (decided in A-1, e.g. `dev.sateast.satEast://login-callback`).
5. Tell Claude it is done, so the Google button gets switched on in the client.
