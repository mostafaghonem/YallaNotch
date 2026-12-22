# Notch app: approved design (2026-12-22)

A native macOS app that turns the MacBook notch into an interactive panel, inspired by NotchAR. Personal use first; selling stays possible.

## Goals
- Closed: a narrow black pill around the notch showing one live activity (music or timer).
- Alert: the pill widens for a few seconds (charging, low battery, timer finished), then closes.
- Expanded: opens on hover or click into a card panel with a tab bar below it.
- Version 1 features: music, calendar, timer/Pomodoro, camera mirror, file tray + AirDrop, battery alerts, settings, three themes (black, white, glass), launch at login.
- Arabic (RTL) and English from day one.

## Non-goals for version 1
Tasks, habits, clipboard, system monitor, clock styles (version 2). Prayer times, adhkar, Quran radio, YouTube, companion (version 3). Volume/brightness replacement. Licensing, notarization, Mac App Store.

## Anti-goals
- Never block the menu bar: clicks outside the visible shape reach whatever is underneath.
- Never steal keyboard focus unless the user clicks into the panel.
- Never delete a user's original file.
- No GPL code, no NotchAR assets, name or copy.

## Constraints
- Native SwiftUI + AppKit, no third-party packages except the vendored mediaremote-adapter (BSD-3).
- Notch size is read from the screen, never hardcoded. Displays without a notch get a floating pill.
- Every pill and alert kind has an off switch, because macOS 27.3 shows its own Live Activities.
- The pill stays narrow: macOS 27 menu bar items sit close to the notch.

## Approaches considered
1. **Native from scratch (chosen):** full control, no licence obligations.
2. Fork boring.notch: faster, but GPL-3.0 binds every distributed version.
3. Electron/Tauri: poor fit for an always-on overlay above the menu bar.
