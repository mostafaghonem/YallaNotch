# YallaNotch

A Mac app that puts the space around the screen's notch to use. Rest the pointer on the notch,
or click it, and a panel opens. Move away and it closes. On a screen without a notch the panel
opens from a small floating shape instead. In English and Arabic.

| ![The Home tab, with the clock, a ring counting down to the next prayer, today's tasks, music and a timer](docs/images/home.png) | ![The Tasks tab, with the current task in green](docs/images/tasks.png) |
| --- | --- |
| ![The Prayer tab in Arabic, with the next prayer highlighted](docs/images/prayer.png) | ![The Timer tab, with the time left beside a ruler](docs/images/timer.png) |
| ![The Quran radio, the second page of the Music tab, playing live](docs/images/radio.png) | ![The Clipboard tab, with copied texts, links and a picture](docs/images/clipboard.png) |
| ![The Notes tab, with several coloured notes](docs/images/notes.png) | ![The Quick settings tab, with its eight tiles](docs/images/quick-settings.png) |
| ![The AI sessions tab, with several sessions, their status and a stop button](docs/images/ai-sessions.png) | ![The Tray tab, with files kept at hand](docs/images/tray.png) |

The pictures are drawn by the app's own snapshot command, with made-up data.

## What it does

- **Home:** the clock, a ring that counts down to the next prayer, today's tasks, what is playing,
  the timer and the next event. When there is no room, the last of these are left out.
- **Music:** shows what is playing, with play, pause, next and previous. A second page plays the
  Quran radio from Cairo over the internet, with its own volume.
- **Timer:** a countdown of up to three hours that you set along a ruler, Pomodoro sessions with a
  daily goal for focus time, or a stopwatch. One runs at a time.
- **Calendar:** your next events. It reads your calendar and never changes it.
- **Tasks:** tasks for today or any later day, with a start and an end, and an alert when one
  starts. Today's also show on Home, where you can tick them off.
- **Prayer times:** for a city you choose, with a countdown, an alert and an optional sound.
- **Tray:** drag files to the notch to keep them at hand, drag them out again, or send them by
  AirDrop.
- **Clipboard:** the last 50 texts, links and pictures you copied, with search. Click one to copy it
  again. Up to 5 can be pinned. Off until you turn it on. It is kept in memory only, so it is gone
  when YallaNotch quits. It skips what an app marks as hidden or temporary (as password managers
  do), files, several items copied at once, and anything over 10 MB; it holds 50 MB in all. Turning
  it off or hiding its tab forgets every copy, pins included.
- **Notes:** up to 30 sticky notes of 20,000 characters each, in six colours. The first line is the
  name.
- **Camera:** a mirror to check yourself before a call. Nothing is recorded.
- **Battery:** a short note when you plug in and when the charge runs low.
- **AI sessions:** which Claude Code and Codex sessions are running on this Mac, and a way to stop
  a Claude Code one.
- **Quick settings:** eight tiles: **Don't Sleep** (30 minutes, 1 hour, 2 hours or until turned
  off), **Dark mode**, **Mute sound**, **Mute microphone**, **Hide the Dock**, **Screenshot**,
  **Turn off display** and **Screen saver**. While it is on, Don't Sleep keeps an idle Mac and its
  screen awake, but not with the lid closed. It ends when YallaNotch quits.
- **Cleaned links:** removes tracking parts from a web link you copy. Off until you turn it on.

Right-click the notch for **Settings** and **Quit YallaNotch**. In Settings you can change the
language and the theme, switch each alert off, hide tabs, and have YallaNotch open at login.

## Install

You build the app on your own Mac. You need:

- macOS 26 or later (tried on macOS 27).
- Xcode (built here with Xcode 27.3).
- CMake. With [Homebrew](https://brew.sh): `brew install cmake`.

Then, in Terminal, from the folder of this project:

```sh
scripts/install.sh
```

It builds the app and puts it in Applications. If YallaNotch is running, it asks it to quit first.
It replaces only YallaNotch, and keeps your old version until the new one has been checked.

Then **open YallaNotch from your Applications folder**. It has no icon in the Dock: rest the pointer
on the notch.

**The keychain question.** While signing, macOS may ask for your login keychain password: the
`codesign` tool is asking to use your own "Apple Development" signing key. With that signature
macOS knows that the next version is the same app and keeps the permissions you gave it. If you
say no, nothing is installed. If you have no such key, the app is signed without one, and macOS
may ask for the permissions again after each update.

To update, get the new source, run `scripts/install.sh` again, and open YallaNotch again.

If someone gave you a `.dmg` file, open it, drag YallaNotch to Applications, then open it from there
and choose Open Anyway in System Settings, Privacy & Security.

### Another Mac

The app is not notarized by Apple (that needs a paid developer account). Apple's own check
rejects the app, so another Mac blocks a copy of it the first time. Choose Open Anyway as above, or
build it on that Mac instead.

## Connect an AI client with MCP

Open YallaNotch and go to **Settings → Connections** (**الربط**). MCP starts off. Read the
permissions and switch it on only if you trust the apps running under your macOS account.
While it is on, any process under that account can use the local connection. A client name
doesn't prove who is calling.

Your client and its AI provider may receive task titles and times, your prayer city and times,
busy intervals and focus status. YallaNotch shares only busy times from Calendar. Event titles,
notes, participants, identifiers and locations stay private. Without available calendar data,
the client sees unknown availability.

The client can add scheduled tasks and mark them done or reopen them directly. YallaNotch
applies changes without another confirmation. Your client may still ask for permission.
Clients cannot delete anything or overwrite existing task titles. Tasks marked done through
MCP stay in Tasks across midnight and relaunch. A client can start 5–120 minutes of focus
and request a short notch alert. Any client can stop a focus session started through MCP.

### Set up the client

Keep YallaNotch running. Copy the command or JSON in **Connections** for the app's current
location. These examples assume YallaNotch is in Applications.

**Claude Code** — run the copied command in Terminal.

```sh
claude mcp add --transport stdio --scope user yallanotch -- '/Applications/YallaNotch.app/Contents/MacOS/YallaNotch' --mcp
```

**Claude Desktop** — edit `~/Library/Application Support/Claude/claude_desktop_config.json`.
Use the copied JSON for a new file. In an existing file, merge just the `yallanotch` entry into
`mcpServers`, keeping other servers and settings. Add `mcpServers` if it's missing.

```json
{
  "mcpServers": {
    "yallanotch": {
      "command": "/Applications/YallaNotch.app/Contents/MacOS/YallaNotch",
      "args": ["--mcp"]
    }
  }
}
```

Quit the client completely and reopen it. If you move YallaNotch, copy the new setup from
**Connections**, replace the old server entry and restart the client again.

### Try it

- “plan my day around the prayers”
- “start 25 minutes of focus”
- “tell me at the notch when you finish”

The client decides when its work is done and requests the alert. Check that AI alerts are on
in YallaNotch.

### Recover or disconnect

- **No tools or unavailable** — open YallaNotch if it closed, check **Connections** and
  reconnect the client. If the app moved, update the path as above.
- **Timer busy** — check Timer. Finish or stop the current session yourself before trying
  again. A paused timer or pending break can also occupy the timer.
- **Uncertain result** — if the connection drops during a change or the client reports
  `outcomeUnknown`, check Tasks, Timer or the alert before retrying. Repeating a task
  addition can create duplicates.

To disconnect, turn MCP off in **Connections** first. This blocks new and pending requests
and clears pending AI alerts. Saved tasks and a running timer remain. Information already
shared stays with the recipient. Remove just `yallanotch` from the client's server list
(`claude mcp remove --scope user yallanotch` in Claude Code, or delete that entry from
`mcpServers` in Claude Desktop), then restart the client.

## Privacy

YallaNotch's own code uses the internet for one thing: the Quran radio. It connects after you press
play. The radio then stays on until you press stop, pause it with a media key or unplug its output,
something else starts to play, the Mac goes to sleep or YallaNotch quits. It disconnects for the
adhan sound and connects again after it, and after a lost network it reconnects by itself.

The radio asks `stream.radiojar.com` for the stream, which sends the player on to a server of
`radiojar.com` over plain `http`, without encryption. Those servers see your Mac's internet address,
as any website does. YallaNotch keeps and sends no cookies for it, and adds nothing that says who
you are.

YallaNotch sends your files only when you send them by AirDrop.

| Permission | What it is for | When macOS asks |
| --- | --- | --- |
| Calendar | Showing your next events (read only) | When you press **Allow Calendar** in the Calendar tab |
| Camera | The mirror, only while its tab is open | When you press **Allow Camera** in the Camera tab |
| Automation (System Events) | **Dark mode** and **Hide the Dock** | At your first click on one of those two tiles |
| Clipboard | Cleaned links and the clipboard history | Only with one of them on |

- **Clipboard:** YallaNotch reads it only with cleaned links or the clipboard history on. The
  history is never written to disk.
- **Notes and tasks:** saved as readable text, in `notes.json` and `tasks.json` in the data folder
  (see [Uninstall](#uninstall)). They are not encrypted.
- **AI sessions:** YallaNotch reads the session files that Claude Code and Codex keep on this Mac,
  and asks `claude` for its list of sessions. For that list `claude` runs in a system sandbox that
  lets it write no file and use no network. YallaNotch changes none of the session files itself. The
  one thing it can do to a session is stop it, and only after you press **Stop** and confirm: a
  background session with `claude stop`, a session in a terminal or an app by asking its process to
  end. `claude stop` runs outside that sandbox, so it may write files and use the network. The
  conversation is kept. Codex sessions cannot be stopped from YallaNotch.
- **Prayer sound:** a sound file you choose stays where it is. YallaNotch only remembers where.

City coordinates for prayer times are public geographic facts, checked against Open-Meteo.

## Uninstall

**First, save your files and notes.** YallaNotch keeps its data in
`~/Library/Application Support/com.mostafaghonem.yallanotch/`. Its `Tray` folder may hold the **only
copy** of files you received from Mail or another app. Your notes are in `notes.json` there, and
your tasks in `tasks.json`. Open the folder (in Finder: **Go**, **Go to Folder**, paste the path)
and copy anything you want to keep somewhere else. Removing such a file from the tray inside the
app moves that copy to the Trash.

1. In YallaNotch's Settings, under General, switch **Open YallaNotch at login** off.
2. In Quick settings, set **Dark mode**, **Hide the Dock**, **Mute sound** and **Mute microphone**
   back to what you want. These change your Mac and stay after YallaNotch is gone. Do this before
   the next steps: for a microphone with no mute switch, only YallaNotch remembers its old level.
3. Right-click the notch and choose **Quit YallaNotch**. This also ends Don't Sleep.
4. In System Settings, under **Privacy & Security**, switch YallaNotch off under **Calendars**,
   **Camera** and **Automation**, and under **Paste from Other Apps**, wherever it is listed.
5. Move **YallaNotch** from Applications to the Trash.
6. Delete the preferences:

   ```sh
   defaults delete com.mostafaghonem.yallanotch
   ```

7. Move the data folder above to the Trash. It holds the tray, your tasks and your notes. If macOS
   made `com.mostafaghonem.yallanotch` folders in `~/Library/Caches` or `~/Library/HTTPStorages`,
   they can go too.

## For developers

SwiftUI and AppKit, built with SwiftPM. `NotchCore` holds the logic and its tests, `NotchApp` the
interface.

```sh
swift test
NOTCH_ADHOC=1 scripts/bundle.sh debug      # build/YallaNotch.app
build/YallaNotch.app/Contents/MacOS/YallaNotch --snapshots /tmp/yallanotch-shots
scripts/check-strings.sh                   # the English and Arabic texts
swift scripts/make-icon.swift              # redraws Support/AppIcon.icns
```

- `NOTCH_ADHOC=1` signs without your keychain and gives the copy its own identifier (`.dev`), so
  it does not get in the way of an installed one. Without it, `bundle.sh` uses your "Apple
  Development" identity.
- `--snapshots` is in debug builds only. It draws the screens to PNG files without opening the app.
- The app is signed with the hardened runtime and three entitlements: calendar, camera and
  Apple events, for System Events (`Support/YallaNotch.entitlements`).
- Third-party code is in `Vendor/`; see `Vendor/README.md`. Music is read with
  [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause), which runs
  in `/usr/bin/perl`. Prayer times come from [Adhan](https://github.com/batoulapps/adhan-swift)
  (MIT). Both licences ship in the app and show under Settings, About.

### Make a .dmg

```sh
scripts/dmg.sh
```

It builds the app and writes `YallaNotch-<version>.dmg` to `build/`, replacing an earlier one. With
`--app <path to YallaNotch.app>` it copies an app you have already built instead. The app runs only
on Macs with Apple silicon and macOS 26 or later.

The app is not notarized by Apple, so on another Mac macOS refuses to open it the first time. The
person then has to choose Open Anyway in System Settings, Privacy & Security.
