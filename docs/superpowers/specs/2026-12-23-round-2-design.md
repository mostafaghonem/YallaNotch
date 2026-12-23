# Round 2: colours, Home, timer, radio, clipboard, notes and quick settings

2026-12-23. **Status: asked for by the owner in chat after trying the first build, with four screenshots of NotchAR as the reference for colours and layout.** Choices the owner did not make are marked "ours" and can be changed one by one. The two earlier designs stay binding except where this one says otherwise.

## Asked for by the owner
1. The colours of the screenshots, plus `#FFFF39`.
2. The next prayer on Home as a circular countdown.
3. Stopping a running AI session, with a confirmation.
4. The minutes of a task time stay selected while + is clicked. **Done:** each step gave the field its calendar again, which moves the selection back to the hour.
5. A task can be given a day, and Home shows today's tasks.
6. Two inner tabs in Music: music, and إذاعة القرآن الكريم.
7. The timer like the screenshot.
8. A clipboard tab.
9. A sticky notes tab like the screenshot, which we may improve.
10. A tab with quick Mac settings, such as Don't Sleep.

NotchAR stays a reference for behaviour, layout and colour. No asset, name or text is copied.

## Colours
| Token | Black | Use |
|---|---|---|
| surface | `#000000` | the panel |
| card | `#121212` | cards, without a visible edge |
| control | `#1E1E1E` | a button or field on a card |
| selection | `#2A2A2A` | the chosen one of a set |
| accent | `#FFFF39` | selected tab, badges, the one main action, notes. Replaces apricot |
| green | `#1ACB58` | prayer, music, "now" and everything positive |
| orange | `#FF9228` | timer, and warnings, which always also have a symbol or words |
| pink | `#FF5E92` | tasks |
| purple | `#B752EA` | calendar |
| blue | `#4DA3FF` | AI sessions, clipboard. Lighter than the screenshot's `#037CF9`, which is under 4.5:1 on a card (ours) |

- Purple as text on a card may need to be lighter for 4.5:1; as a fill it stays as above.
- A feature's colour is used inside its own tab and its card on Home, for its figure, its progress and its main action. Never as decoration.
- White theme: the same names with darker values, each at least 4.5:1 on its card. `#FFFF39` cannot be read on white, so there it is only a fill under dark text, and accent text and symbols are a dark yellow.
- Glass and Increase Contrast keep their rules.

## Size (ours)
The open panel grows from 680 to 860 points wide and by 28 points in height, so that the ruler, today's tasks and the ring fit. It is still closed most of the time, and a narrower display still caps it. The tab bar may grow to 500 points for twelve tabs.

## Home
- From the leading side: clock, prayer ring, today's tasks, music, timer, calendar. When there is no room the last is left out first, so the ring and the tasks stay.
- **Prayer ring:** a circle that empties from the previous prayer to the next, with the next prayer's name, its time and the time left inside or beside it. It replaces the line under the clock. In the last hour it counts seconds. If the prayer tab is hidden, so is the ring.
- **Today's tasks:** how many are done out of how many, a tick, the title and the times of each, the current one green. As many as fit, starting with the current or next one, and "+2" for the rest. A tick works from Home. With no tasks today it offers to add one.

## Tasks
- The input row gets the day: Today, Tomorrow, or any day in a small month calendar inside the panel, not in a separate window.
- A day the owner picked is kept. Only an untouched "today" still moves to tomorrow when its times are over.
- Later tasks are grouped by day, with the day as heading. "Tomorrow" is only tomorrow.

## AI sessions: stopping
- A row whose session can be stopped has a stop button. It turns the row into a question that names the session: Stop, or Keep. Nothing is stopped by one click, and Escape keeps it.
- **Background sessions:** the tool's own command, `claude stop <id>`.
- **Sessions in a terminal or an app:** the process is asked to end with the ordinary request (`SIGTERM`), never forced. Directly before, the list is read again: the same session must still have the same process, and that process must be Claude Code.
- The conversation is kept by the tool and can be resumed. The question says so.
- The row says "Stopping" until the session is gone from the list, and says so if it is still there after 10 seconds.
- **Codex:** its sessions do not say which process they run in, and stopping its app would end all of them. No button.
- This replaces "read only" in the earlier design for this one action. Nothing else is written to or sent to a session.

## Music and radio
- Two inner tabs at the top of the tab: Music, and Quran Radio (إذاعة القرآن الكريم).
- Radio: play or stop, its own volume, "live", and what is wrong when it cannot be reached, with a retry. It reconnects by itself after a short loss of the network.
- Starting the radio pauses what is playing on the Mac. When something else starts playing, the radio stops. The adhan alert's sound pauses it, and it goes on afterwards.
- It goes on when the panel closes; the closed notch shows it like music. Sleep stops it.
- **Source:** `https://stream.radiojar.com/8s5u5tpdtwzuv`, listed as "إذاعة القرآن الكريم من القاهرة" in public station directories. It is a relay, not the broadcaster's own address: the broadcaster's site only offers a web video player. The owner confirms by ear that it is the right station.
- It redirects to plain `http`, so the app allows that for `radiojar.com` alone. Checked with a muted player in a bundled app: it plays with the exception and not without.
- **This is the app's only use of the internet, and only while the radio plays.**

## Timer
- Three inner tabs: Timer, Pomodoro, Stopwatch.
- The time large in orange beside a ruler. The length is set by dragging along the ruler, clicking on it, or with the keyboard. While running, the pointer moves back towards zero. The ruler reads left to right in Arabic too, like a transport bar. It covers 60 minutes, and a longer timer switches it to 180.
- Pomodoro: focus, short break, long break, sessions before the long one and the daily goal, each with − and +. Dots for the session of the cycle. Today's focus minutes and sessions with progress towards the goal, starting again each day.
- Stopwatch: start, pause, reset, with hundredths only while the tab is open. It survives a restart, like the timer. No laps.
- One of the three is under way at a time, as now.

## Clipboard
- The last 50 things copied: text, links and pictures, newest first, with search. A click copies one again. One can be deleted, or all cleared. Up to 5 can be pinned, which keeps them at the front.
- Off until switched on in the tab, because macOS asks for permission.
- **In memory only (ours):** it is empty after the app quits, pins included.
- Passwords and other items marked hidden or temporary are never taken. Neither are files, which belong in the tray, nor pictures over 10 MB. 50 MB in all.
- One watcher serves both the clipboard tab and link cleaning, so that a copied link appears once, cleaned, and a click in the history is not taken as a new copy.

## Sticky notes
- Notes as chips along the top, a + for a new one, the text below, the number of characters, copy and delete. The first line is the name.
- Better than the reference (ours): each note has one of six colours, which tints its chip and page; delete can be undone; the text runs in the direction of its language, line by line; saved as it is typed; a damaged file is set aside and never overwritten.
- Stored on this Mac only. Up to 30 notes of up to 20,000 characters.

## Quick settings
Tiles with a symbol, a name and their real state. Read when the tab opens and after each click.

| Tile | How | Permission |
|---|---|---|
| Don't Sleep: off, 30 min, 1 h, 2 h, until turned off | a power assertion held by this app, display included | none |
| Mute sound | the output device's mute | none |
| Mute microphone | the input device's mute, or its level where it has none | none |
| Dark mode | System Events | macOS asks once |
| Hide the Dock | System Events | macOS asks once |
| Screenshot | opens Apple's Screenshot app | none |
| Turn off display | `pmset displaysleepnow` | none |
| Screen saver | opens Apple's screen saver | none |

- Don't Sleep ends when the app quits, and does not keep a Mac awake with the lid closed. The tile says when it ends. While it is on, a small sign shows in the header of the open panel.
- Left out: Wi-Fi, Bluetooth, Focus and Low Power Mode, which need private interfaces or an administrator.

## Tabs
Twelve: Home, Music, Timer, Calendar, Tasks, Prayer, Tray, Clipboard, Notes, Camera, AI sessions, Quick settings. Each except Home can be hidden in Settings.

## Left out
Habits, ticking off prayers, YouTube, lyrics, clock styles, the system monitor: they are in the screenshots and were not asked for.
