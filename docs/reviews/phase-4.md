# Phase 4 design review (Impeccable)

In progress. Judged from source and generated snapshots, in English and Arabic. Real glass, VoiceOver on screen, keyboard navigation and the real login switch are **not** covered: they need live checks. `impeccable detect` reads web code only and was not run.

## Audits

| Dimension | Settings and themes | Shared groundwork | Prayer | AI sessions | Tasks | AirDrop and links |
|---|---|---|---|---|---|---|
| Accessibility | 4 | 4 | 4 | 4 | 4 | 4 |
| Performance | 4 | 4 | 4 | 3 | 4 | 4 |
| Appearance and theming | 4 | 4 | 4 | 4 | 4 | 4 |
| Platform conformance | 3 | 3 | 3 | 4 | 3 | 3 |
| Adaptivity | 3 | 3 | 3 | 3 | 3 | 3 |
| **Total** | **18/20** | **18/20** | **18/20** | **18/20** | **18/20** | **18/20** |

Pass mark: 16 and no open P0 or P1.

## Findings

| | Finding | Outcome |
|---|---|---|
| P2 | "Show on all displays" off with the lid closed leaves no panel, so Settings cannot be reached | Fixed in Task 13: the main display takes over |
| P2 | An alert that is showing or waiting outlives its switch | Fixed in Task 13 |
| P2 | A long prayer sound cannot be stopped from the notch once its alert is gone and the tab is hidden | Fixed in Task 15: "Stop Sound" in the notch's right-click menu |
| P2 | An older `claude` was asked first and cost about twice the CPU | Fixed in Task 16: the newest installed one is asked |
| P2 | A task for tomorrow morning, written in the evening, was saved for today and over at once | Fixed in Task 14: it goes to tomorrow, says so, and shows in a "Tomorrow" group |
| P2 | The Arabic hint called Return "زر الرجوع", which reads as a Back button | Fixed in Task 14 |
| P2 | A link cleaned while the notch was busy gave no way to undo it | Fixed in Task 17: "Restore Original Link" in the right-click menu for a minute |
| P3 | "Undo" in the link alert does not look like an action | Polish |
| P3 | A task ticked while another tab is open can still be announced | Polish |
| P3 | Asking `claude` every 2 s costs some CPU | Accepted: only while the AI sessions tab is open |
| P3 | With three cards the short Arabic date says "ثلاثاء", not "الثلاثاء" | Task 11 |
| P3 | The panes are chosen in the window, not in its toolbar | Accepted: the toolbar does not turn round for Arabic when only the app is in Arabic |
| P3 | The system's own error text can be English in the Arabic window | Accepted: it stands on its own line |
| P3 | The window buttons stay on the left in Arabic when the system is in English | Accepted: the system draws them |

Closed from phase 3: Increase Contrast, the glass tint, and the memory use of the snapshot renderer (609 MB, now about 200 MB).

## Behaviour checked

- Settings and themes: 344 tests pass on a clean copy with warnings as errors; eight faults planted in the settings, login and theme code were all caught by tests. Text reaches 4.5:1 on every theme, on glass over both a white and a black backdrop. The model leaves out the real material's blur and highlights.
- Test builds have their own identifier: one ran beside the owner's open copy without closing it.
- `scripts/check-strings.sh` compares the English and Arabic texts.
- Prayer: 9 simulated city-years with random sleeps, 11,618 announcements, none wrong, late or repeated. Times agree with an independent service to within 2 minutes on eight dates in Cairo.
- AI sessions: the `claude` command runs in a sandbox that refuses writes to disk and the network. Asked on this Mac, it listed the sessions and left no process behind. Twelve faults planted in the rules: eleven caught, the twelfth has a test now.
- Tasks: 800 simulated runs with random edits, sleeps and clock changes, 1,421 announcements, none wrong, late, repeated or missed. Twelve faults planted in the rules: eleven caught, the twelfth (an unreadable file would be overwritten) has a test now.
- The link cleaner was tried on 48 links outside its own tests.
- Cleaned links: with the switch off, the clipboard is never opened. Tests use a private pasteboard only. Twelve faults planted in the rules: ten caught, the other two have tests now.
- AirDrop: only "sent" is announced. "Received" needs a real transfer to find out whether it can be noticed.

## Live checks for the owner

- Glass over a light and a busy wallpaper.
- Every pane with the keyboard alone, and Command-W with an Arabic keyboard layout.
- "Open Notch at login": on, restart, off.
- Changing theme, language and hover while the panel is in use.
- Prayer: the times against your own mosque, the sound, "Stop Sound" in the menu, and one prayer after the Mac slept through it.
- AI sessions: rows that change while you watch, and a click that brings the right app forward.
- Tasks: typing in the panel, in English and Arabic, and with Command-V. This has never been tried on a real screen.
- AirDrop: send a file from the tray and see the alert.
- Cleaned links: switch it on, copy a link with `utm_` in it, answer macOS's question, and undo once from the alert and once from the menu.
