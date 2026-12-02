# ADR-010: App visual uplift: landing vocabulary in the app

**Status:** Proposed · **Date:** 2026-12-02 · **Deciders:** Developer

## Context
The app UI reads as too basic next to the landing page. `DESIGN.md` set a calm, precise direction (one brand colour, flat surfaces, short motion) and said nothing from the landing page "enters the Flutter app". Mocks for Home, Course map, Quiz result and Skills were approved on 2026-12-02 (`.impeccable/mocks/wave1/index.html`). They reuse the landing vocabulary in a few places: a navy band with graph paper, a serif display voice, a method-path rail, the rising curve and a quiet unlock moment. That needs an explicit, narrow amendment to the direction, plus a few packages and a font.

## Decision
Admit exactly this slice of the landing vocabulary into the app, as shared widgets and tokens (foundation PR), then use it screen by screen:

1. **Navy band** (`BandSurface`, `band*` tokens): a ground for the Home hero and the quiz-pass moment only. An approved exception to the One Brand Colour Rule. Graph-paper appears only inside the band, plus a faint `tintGrid` on page heads.
2. **Domine** (700, variable TTF bundled like Lexend) for display moments only: hero, page titles, section heads, big numerals. Lexend stays everywhere else; `QuestionView` is untouched.
3. **Path rail** (`PathRailDisc`, `PathRailLine`) for the course map; **rising curve** (`RisingCurveProgress`) as the progress meter.
4. **Quiet unlock celebration** (`UnlockCelebration`): a hand-authored Lottie, recoloured from tokens, no confetti, final frame under reduced motion.
5. **Motion adapter** in `AppMotion`: one place that maps durations and curves to `flutter_animate` and `fl_chart`, and returns the end state under reduced motion. No repeating or looping effects.

Packages (latest stable at the time of the foundation PR, pinned by caret in `pubspec.yaml`):
- `flutter_animate`: sequenced reveals (stagger, fade and slide) without hand-written controllers per widget; replaces ad-hoc `AnimationController` boilerplate for entrances. Driven only through the adapter.
- `fl_chart`: the Skills screen needs a weekly accuracy line chart with a pass-mark line and tooltips; hand-painting axes, hit-testing and tooltips is more code and more risk than the package.
- `lottie`: plays the unlock animation from a small JSON authored in-repo; supports value delegates for runtime recolouring and a controllable progress, so the final frame is easy to render.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Admit a narrow slice, documented (chosen) | Big visual gain where it matters; rules stay intact elsewhere; testable via goldens | Three new packages and one font; exceptions to maintain |
| Keep the calm direction, polish spacing and type only | No new dependencies | Does not answer "too basic"; mocks already approved |
| Roll the whole landing look (bands, serif, grid) across the app | Consistent with landing | Breaks One Brand Colour, clutters 360px, hurts exam calm and `QuestionView` |
| `CustomPainter` for charts and celebration instead of packages | No dependencies | Reimplements axes, tooltips, hit-testing and timeline tooling; slower to iterate |
| Rive or a third-party Lottie file | Richer animation | Heavier runtime, licence and recolouring concerns; the moment is small and quiet |
| Confetti or particle burst on unlock | Familiar reward cue | Rejected in the approved spec (gamified chrome) |

## Consequences
- `DESIGN.md` gains the exceptions (Overview, One Brand Colour Rule, Typography, Components, Motion, Do's and Don'ts). Code stays the source of truth.
- Web bundle grows by the three packages, the Domine TTF (about 100 KB variable) and a 5 KB Lottie; measure after the foundation PR.
- Domine is an OFL font with a Reserved Font Name, so it is bundled unmodified (the variable font; weights 600 and 700 declared against it, with the `wght` axis set explicitly in the display styles). The licence file ships beside it.
- Existing goldens do not change: the new tokens are additive and no existing widget uses them. Screen PRs update goldens for the screens they touch.
- Every new animation goes through `AppMotion`, so reduced motion collapses it to the end state.
