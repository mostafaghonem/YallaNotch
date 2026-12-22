# Phase 3 design review (Impeccable)

2026-12-22, `develop` after merging tasks 7, 8 and 9: calendar, file tray with AirDrop, camera mirror. Judged from source and 656 generated snapshots (black, white, glass; English and Arabic), with all tabs also compared side by side. Hover, motion, real glass, VoiceOver on screen, the real calendar, the real camera, real drags and AirDrop are **not** covered: they need live checks. `impeccable detect` reads web code only and was not run.

## Audits

| Dimension | Calendar | Tray | Camera |
|---|---|---|---|
| Accessibility | 4 | 3 | 4 |
| Performance | 3 | 4 | 4 |
| Appearance and theming | 4 | 4 | 4 |
| Platform conformance | 3 | 4 | 3 |
| Adaptivity | 4 | 3 | 3 |
| **Total** | **18/20** | **18/20** | **18/20** |

Pass mark: 16 and no open P0 or P1.

## Critique

Mode: Operate.

| Heuristic | Phase 2 | Phase 3 | Why |
|---|---|---|---|
| Visibility of system status | 4 | 4 | "Now", missing files, a full tray and each camera state are told apart by words and shape |
| Match with the real world | 4 | 4 | |
| User control and freedom | 3 | 3 | Tray removals can be undone; a timer reset still cannot |
| Consistency and standards | 4 | 3 | "Allow" beside "Allow Camera"; empty tabs are not laid out alike |
| Error prevention | 3 | 3 | A full tray refuses before the drop; the camera is never started by hovering |
| Recognition rather than recall | 3 | 3 | Tabs are icons with tooltips |
| Flexibility and efficiency | 2 | 2 | No keyboard way to open the panel or act on a tray item |
| Aesthetic and minimalist design | 3 | 3 | |
| Error recovery | 3 | 3 | Each failure says what to do next |
| Help and documentation | 2 | 3 | Permissions are explained before they are asked for; the empty tray says how to use it |
| **Total** | **31/40** | **31/40** | |

Cognitive load is low: one of eight checks fails (six tabs is more than four choices).

## Findings

| | Finding | Outcome |
|---|---|---|
| P2 | Home dropped the calendar card for a long song title or a wide date | Fixed in `587190b` |
| P2 | The panel closed 0.35 s after allowing the camera | Fixed in `912c727` |
| P2 | The camera stayed on when the screen was locked with the pointer on it | Fixed in `912c727`, `1eb273a`; uses an undocumented notification, needs a live check |
| P2 | An iPhone could report itself as a built-in camera | Fixed in `912c727` |
| P2 | Drags from Mail did not open the tray | Fixed in `d34df36`, needs a live check |
| P2 | Removing one tray item could not be undone | Fixed in `3af41f4` |
| P2 | A full tray looked as if it would accept a drop | Fixed in `3af41f4` |
| P3 | Permission and settings buttons are worded differently in calendar and camera | `polish` before Task 12 |
| P3 | Empty tabs differ: icon above or beside the text, bold or regular | `polish` before Task 12 |
| P3 | After allowing the calendar the panel closes; the camera's stays 5 s | `polish` before Task 12 |
| P3 | Tray items cannot be reached by keyboard focus alone | `polish` before Task 12 |
| P3 | With two displays, an open camera tab carries over to the second | Accepted: it was already on by a click |
| P3 | The snapshot renderer peaks at 647 MB again (140 MB in phase 2); debug builds only | Look at in Task 10 |

Still open from earlier: Increase Contrast and real glass (Task 10), a keyboard shortcut (owner's decision), next and previous after about 0.6 s, tab bar width, Escape after VoiceOver, `cardControlHeight`.

## Behaviour checked

- 330 tests pass on the merged code with warnings as errors. The signed release bundle verifies and holds no fixtures.
- Safety rules broken on purpose: calendar 4, camera 6, tray 5. Two showed missing tray tests, since added. Two changed nothing: one step was redundant and is removed, one is covered by a second safeguard.
- The merged release was run for 20 s as a copy with another bundle identifier, because a second copy quits by design while the owner's is open: two helpers, no measurable CPU over 15 s closed, 13 MB, a clean quit with no helper left, no crash report. No permission was asked for and no tab was opened.

## Live checks by the owner

2026-12-22, signed release: the owner reports that the camera and dragging from Mail work. Dropping a file from the Desktop is confirmed: the closed notch opened, and the tray lists the original without copying it. Mail stays open, because no promised file has been received yet. The tray after a restart is confirmed: a Desktop file added at 23:10:04 was still listed after a quit at 23:10:14 and a new start at 23:10:16. Still open too: screen lock, drag out, AirDrop, calendar, menu bar beside the pill.

## Known risk, still open

`NSFilePromiseReceiver` throws, and so ends the app, when a promised file is called in outside a real drag. A temporary test program did so with a fake drag. The tray calls it inside `performDragOperation`, as the AppKit header asks, but only a real drag of a promised file can prove it. The owner's Mail check did not: receiving one creates `Tray/Incoming`, which nothing removes, and it was not there.
