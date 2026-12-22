# Phase 2 design review (Impeccable)

2026-12-22, commit `6aa3a29`: music, timer and Pomodoro, battery. Fixes in `6cade05`. Judged from source, 348 generated snapshots (black, white, glass; English and Arabic) and two extra renders of Home with the real modules together. Hover, motion, real glass and VoiceOver on screen are **not** covered: they need live checks. `impeccable detect` reads web code only and was not run.

## Audits

| Dimension | Music | Timer | Battery |
|---|---|---|---|
| Accessibility | 4 | 4 | 4 |
| Performance | 3 | 3 | 3 |
| Appearance and theming | 4 | 3 | 3 |
| Platform conformance | 3 | 3 | 4 |
| Adaptivity | 4 | 4 | 4 |
| **Total** | **18/20** | **17/20** | **18/20** |

Pass mark: 16 and no open P0 or P1. Performance is held at 3 until CPU is measured with the pill moving.

## Critique

Mode: Operate.

| Heuristic | Phase 1 | Phase 2 | Why |
|---|---|---|---|
| Visibility of system status | 3 | 4 | Paused, finished, charging and unavailable each look and read differently |
| Match with the real world | 4 | 4 | |
| User control and freedom | 3 | 3 | A cancelled drag seeks nowhere; a timer reset cannot be undone |
| Consistency and standards | 3 | 4 | After the Home fix: one accent, and the same controls in every card |
| Error prevention | n/a | 3 | Commands a player does not support are disabled |
| Recognition rather than recall | 3 | 3 | Tabs are icons with tooltips |
| Flexibility and efficiency | 2 | 2 | No keyboard way to open the panel |
| Aesthetic and minimalist design | 3 | 3 | |
| Error recovery | n/a | 3 | Music says what failed and offers one way on |
| Help and documentation | 2 | 2 | |
| **Total** | **23/32** | **31/40** | |

Cognitive load is low: one of eight checks fails (six tabs is more than four choices). Works well: one large thing per tab, status told by words and shape as well as colour, and Arabic that reads as designed rather than flipped.

## Findings

| | Finding | Outcome |
|---|---|---|
| P2 | App Nap could delay a timer's finish | Fixed in `e39e841` |
| P2 | Unplugging at 10 % or less gave no warning | Fixed in `4817f45` |
| P2 | Two identical accent buttons side by side on Home | Fixed in `6cade05` |
| P2 | On Home, the clock and a running timer are two large white times (from phase 1) | Fixed: the timer has a name, a card and a progress bar |
| P3 | Control rows of the two Home cards sit 1 pt apart | Fixed in `6cade05` |
| P3 | Next and previous show after about 0.6 s; the adapter adds no delay of its own | Open: check with real players |
| P3 | `cardControlHeight` is defined in the music card, not with the other metrics | `polish` before Task 12 |
| P3 | A finish alert is dropped when the panel stays open for more than 10 s | Accepted: the sound plays and the tab shows it |

Still open from phase 1: Increase Contrast and real glass (Task 10), a keyboard shortcut (owner's decision in phase 4), tab bar width and Escape after VoiceOver (`polish` before Task 12).

## Behaviour checked on the signed build

- Music helper: two processes while the app runs, none about 0.4 s after a forced or a normal termination.
- Closed and idle: 0.02 s of CPU over 15 s, 50 MB.
- 209 tests pass on the merged code with warnings as errors.
