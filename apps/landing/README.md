# Landing page

Static marketing page for Abdelrahman Elmenshawy | SAT & EST Math. Plain HTML, CSS and JS with no build step and self-hosted fonts. Copy comes from the teacher's brief (2026-10-27). The brand rules are in `docs/superpowers/specs/2026-10-29-brand-rollout-design.md`.

## Run locally

Open `index.html` in a browser, or run `npx serve apps/landing`.

## Deploy (Cloudflare)

Static assets on Cloudflare Workers (the successor to Pages), project `menshawy-landing`, live at
https://menshawy-landing.tech11.workers.dev. It is separate from the Flutter app. Deploy by hand from this folder:

```
npx wrangler@4 deploy
```

`wrangler.jsonc` holds the config; `.assetsignore` keeps this README and the config off the site.

## Before launch

- `delete-account.html` (A5, 2026-12-17) is the public account deletion page Google Play links to (`/delete-account`).
- `privacy.html` and `terms.html` are published (2026-11-29, owner-approved for the closed beta; teacher review pending). Contact: `CONTACT_EMAIL` in `main.js`. A lawyer review is recommended before opening to minors at scale.

- The app links point at the **staging** app (`https://sat-staging.pages.dev`), so sign-ups land in the staging database. When the prod app is deployed (domain Q-01), update `APP_ORIGIN` in `main.js` and the `href`s in `index.html`, then redeploy.
- When a custom domain is added, point `og:image` in `index.html` at it (it uses the workers.dev URL today).
- Mark Cognia as awarded only after the credential arrives.

## Motion

GSAP 3.13.0 with ScrollTrigger, SplitText and MotionPathPlugin is vendored in `vendor/gsap` under the Standard "no charge" license: https://gsap.com/standard-license. No CDN or build step. `main.js` owns the hero timeline, counters, method rail, course and list entrances, button hover and verdict motion. Reduced motion uses end states; content and final numbers remain visible without GSAP or JavaScript.
