# Notch

A Mac app that puts the space around the screen's notch to use. Rest the pointer on the notch,
or click it, and a panel opens. Move away and it closes. On a screen without a notch the panel
opens from a small floating shape instead. In English and Arabic.

| ![The Home tab, with the clock, the next prayer, music, a timer and the next event](docs/images/home.png) | ![The Tasks tab, with the current task in green](docs/images/tasks.png) |
| --- | --- |
| ![The Prayer tab in Arabic, with the next prayer highlighted](docs/images/prayer.png) | ![The AI sessions tab, with several sessions and their status](docs/images/ai-sessions.png) |
| ![The Music tab, with a song playing](docs/images/music.png) | ![The Tray tab, with files kept at hand](docs/images/tray.png) |

The pictures are drawn by the app's own snapshot command, with made-up data.

## What it does

- **Music:** shows what is playing, with play, pause, next and previous.
- **Timer:** a countdown or Pomodoro sessions.
- **Calendar:** your next events. It reads your calendar and never changes it.
- **Tasks:** today's and tomorrow's tasks, with a time, and an alert when one starts.
- **Prayer times:** for a city you choose, with a countdown, an alert and an optional sound.
- **Tray:** drag files to the notch to keep them at hand, drag them out again, or send them by AirDrop.
- **Camera:** a mirror to check yourself before a call. Nothing is recorded.
- **Battery:** a short note when you plug in and when the charge runs low.
- **AI sessions:** which Claude Code and Codex sessions are running on this Mac, and a way to stop
  a Claude Code one.
- **Cleaned links:** removes tracking parts from a web link you copy. Off until you turn it on.

Right-click the notch for **Settings** and **Quit Notch**. In Settings you can change the language
and the theme, switch each alert off, hide tabs, and have Notch open at login.

## Install

You build the app on your own Mac. You need:

- macOS 26 or later (tried on macOS 27).
- Xcode (built here with Xcode 27.3).
- CMake. With [Homebrew](https://brew.sh): `brew install cmake`.

Then, in Terminal, from the folder of this project:

```sh
scripts/install.sh
```

It builds the app and puts it in Applications. If Notch is running, it asks it to quit first.
It replaces only Notch, and keeps your old version until the new one has been checked.

Then **open Notch from your Applications folder**. It has no icon in the Dock: rest the pointer on
the notch.

**The keychain question.** While signing, macOS may ask for your login keychain password: the
`codesign` tool is asking to use your own "Apple Development" signing key. With that signature
macOS knows that the next version is the same app and keeps the permissions you gave it. If you
say no, nothing is installed. If you have no such key, the app is signed without one, and macOS
may ask for the permissions again after each update.

To update, get the new source, run `scripts/install.sh` again, and open Notch again.

### Another Mac

The app is not notarized by Apple (that needs a paid developer account). Apple's own check
rejects the app, so expect another Mac to block a copy of it. Build it on that Mac instead.

## Privacy

Nothing leaves your Mac. Notch has no network code. Files are sent only when you send them by
AirDrop.

| Permission | What it is for | When macOS asks |
| --- | --- | --- |
| Calendar | Showing your next events (read only) | When you press **Allow Calendar** in the Calendar tab |
| Camera | The mirror, only while its tab is open | When you press **Allow Camera** in the Camera tab |
| Clipboard | Cleaning copied links | Only with cleaned links on |

- **Clipboard:** Notch looks at it only with cleaned links on.
- **AI sessions:** Notch reads the session files that Claude Code and Codex keep on this Mac, and
  asks `claude` for its list of sessions. `claude` runs in a system sandbox that lets it write no
  file and use no network. Notch changes none of these files.
  The one thing it can do to a session is stop it, and only after you press **Stop** and confirm: a
  background session with `claude stop`, a session in a terminal or an app by asking its process to
  end. The conversation is kept. Codex sessions cannot be stopped from Notch.
- **Prayer sound:** a sound file you choose stays where it is. Notch only remembers where.

City coordinates for prayer times are public geographic facts, checked against Open-Meteo.

## Uninstall

**First, save your files.** Notch keeps its data in
`~/Library/Application Support/com.mostafaghonem.notch/`. Its `Tray` folder may hold the **only
copy** of files you received from Mail or another app. Open it (in Finder: **Go**, **Go to
Folder**, paste the path) and move anything you want to keep somewhere else. Removing such a file
from the tray inside the app moves that copy to the Trash.

1. In Notch's Settings, under General, switch **Open Notch at login** off.
2. Right-click the notch and choose **Quit Notch**.
3. In System Settings, under **Privacy & Security**, switch Notch off under **Calendars** and
   **Camera**, and under **Paste from Other Apps** if it is listed there.
4. Move **Notch** from Applications to the Trash.
5. Delete the preferences:

   ```sh
   defaults delete com.mostafaghonem.notch
   ```

6. Move the data folder above to the Trash. It holds the tray and your tasks.

## For developers

SwiftUI and AppKit, built with SwiftPM. `NotchCore` holds the logic and its tests, `NotchApp` the
interface.

```sh
swift test
NOTCH_ADHOC=1 scripts/bundle.sh debug      # build/Notch.app
build/Notch.app/Contents/MacOS/Notch --snapshots /tmp/notch-shots
scripts/check-strings.sh                   # the English and Arabic texts
swift scripts/make-icon.swift              # redraws Support/AppIcon.icns
```

- `NOTCH_ADHOC=1` signs without your keychain and gives the copy its own identifier (`.dev`), so
  it does not get in the way of an installed one. Without it, `bundle.sh` uses your "Apple
  Development" identity.
- `--snapshots` is in debug builds only. It draws the screens to PNG files without opening the app.
- The app is signed with the hardened runtime and two entitlements, calendar and camera
  (`Support/Notch.entitlements`).
- Third-party code is in `Vendor/`; see `Vendor/README.md`. Music is read with
  [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause), which runs
  in `/usr/bin/perl`. Prayer times come from [Adhan](https://github.com/batoulapps/adhan-swift)
  (MIT). Both licences ship in the app and show under Settings, About.
