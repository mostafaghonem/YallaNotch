# Phase 1 design review (Impeccable)

2026-12-22, commit `83bc34f`. Judged from source and 86 generated snapshots (black, white, glass; English and Arabic). Hover, motion, real glass and VoiceOver on screen are **not** covered: they need live checks. `impeccable detect` reads web code only and was not run.

## Audit

| Dimension | First pass | After fixes | What holds it back |
|---|---|---|---|
| Accessibility | 2 | 3 | No keyboard way to open the panel; no Increase Contrast treatment |
| Performance | 3 | 3 | Idle CPU of this build not measured yet |
| Appearance and theming | 3 | 3 | Real glass unreviewed |
| Platform conformance | 3 | 3 | Hover and tooltips in a non-key window unproven; settings window still empty |
| Adaptivity | 3 | 4 | From snapshots only; no real second display tried |
| **Total** | **14/20** | **16/20** | Pass mark: 16 and no open P0 or P1 |

## Critique

Mode: Operate. Content other than the clock is sample data, so error prevention and error recovery have nothing to judge yet and are left out of the total.

| Heuristic | Score |
|---|---|
| Visibility of system status | 3 |
| Match with the real world | 4 |
| User control and freedom | 3 |
| Consistency and standards | 3 |
| Recognition rather than recall | 3 |
| Flexibility and efficiency | 2 |
| Aesthetic and minimalist design | 3 |
| Help and documentation | 2 |
| **Total** | **23/32** |

Cognitive load is low: one of eight checks fails (six tabs is more than four choices). Works well: one black shape that reads as hardware, the clock with no box around it, one accent colour used only for what is active, and an Arabic layout that mirrors everything except the transport controls.

- **Power user:** no shortcut opens the panel.
- **VoiceOver user:** can now open, use and close it; not yet tried with VoiceOver itself.

## Findings

| | Finding | Outcome |
|---|---|---|
| P1 | VoiceOver could not open the closed notch | Fixed in `4e78ff8` |
| P2 | Alerts were not announced | Fixed in `4e78ff8` |
| P2 | Alert text cut short on displays without a notch | Fixed in `4e78ff8` |
| P2 | No keyboard way to open the panel | Open: new scope, needs the owner's decision in Phase 4 |
| P2 | No Increase Contrast treatment | Open: Task 10 |
| P2 | On Home, the clock and a running timer are two large white times side by side | Open: Task 5 must set the timer apart |
| P2 | Tabs are icons only, with tooltips | Accepted: six labels do not fit 320 pt, and selection is shown by fill and weight |
| P3 | Timer digits sit 5 pt from the pill's edge, the symbol 11 pt | Open: Task 5 |
| P3 | Tab bar keeps its full width with few tabs | `polish` before Task 12 |
| P3 | Escape after opening with VoiceOver makes the next hover do nothing, once | `polish` before Task 12 |
