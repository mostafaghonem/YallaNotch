# Tasks, prayer times, new alerts and AI sessions

2026-12-22. **Status: approved by the owner on 2026-12-22, including the Adhan library.** It moves tasks (from version 2) and prayer times (from version 3) into version 1, and adds alerts and a section for running AI sessions.

> Changed on 2026-12-23 by `2026-12-23-round-2-design.md`: the prayer countdown on Home, days for tasks, stopping an AI session, clipboard history and Quran radio.

## Asked for by the owner
1. Tasks with a start and end time. The one whose time is now is green.
2. An alert when a task's time starts, saying what to do now.
3. Prayer times, with a countdown to the next prayer.
4. Alerts for the adhan, AirDrop, the battery and cleaned links.
5. A section for the AI sessions that are running, with a headline for what each is actually doing.

Everything below that is not in this list is a proposal.

## Tasks
- A tab with today's tasks: title, from, to, done. Added, edited and deleted in the panel. Stored on this Mac only.
- The task whose time is now is green and also says "Now", so colour is not the only sign. Overlapping tasks are all green.
- An end earlier than the start means the next day.
- A task left undone moves to an "Earlier" group until it is ticked or deleted. It does not alert again.
- Home shows a task card while a task is running or starts within the hour.
- While something is being typed the panel stays open. The first Escape cancels the typing, the next closes the panel.

## Prayer
- A tab with the five prayers and sunrise for today, the next prayer marked, and a live countdown.
- Home shows the next prayer and its countdown under the clock, always. Not as a card, which could be left out for lack of room.
- The closed notch shows the countdown for the last 30 minutes, or always if chosen in Settings. Order in the closed notch: timer, prayer, music.
- After Isha the countdown runs to tomorrow's Fajr. Sunrise is never "the next prayer".
- City from a list inside the app, Cairo at first, in that city's time zone. No location permission, no network.
- Egyptian General Authority of Survey method and standard Asr at first; both can be changed.
- Times come from adhan-swift 1.5.0 (MIT), copied into the repository. It is the first library added since the music adapter.

## Alerts
| Alert | Behaviour |
|---|---|
| Task starts | "Now", the title, and when it ends. 8 s. Tasks that start together are shown one after the other |
| Prayer time | The prayer's name, 10 s, with a short sound. A click stops the sound. No adhan recording is included, because we have none with a licence; the owner can choose an audio file |
| Battery | Exists already: charging, low, very low |
| AirDrop sent | After the system reports that sending finished |
| AirDrop received | Only if a test with a real transfer shows that macOS marks the file reliably. May need access to Downloads |
| Link cleaned | See below |

- Each has its own switch in Settings.
- An alert that comes due while the panel is open waits for it to close: up to 2 minutes for a task, 10 for a prayer. The timer keeps its 10 seconds.
- After sleep: a task still running is announced once; a prayer only if it began at most 10 minutes ago.
- A changed clock, time zone or day recalculates what comes next.

## Cleaned links
- Off until switched on, because it changes the clipboard.
- When a single web link is copied, known tracking parameters (such as `utm_*`, `fbclid`, `gclid`, `igsh`) are removed, and an alert says so. A click puts the original back.
- The app first asks macOS whether the clipboard looks like a link, which reads nothing. Only then does it read it. macOS asks the owner for permission; Settings explains "Always Allow".
- Items marked as hidden or temporary, such as passwords, are skipped. Nothing is stored or sent. Short links are not followed.
- There is no system notice for a new copy, so the change count is checked about once a second while the feature is on. This is the one exception to the rule against polling.

## AI sessions
- A tab with one row for each session: its title, the tool, the project folder's name, its state, and one line for what it is doing now.
- States: working, waiting for you, idle. Working ones come first. Said in words, not only by colour.
- First version: Claude Code and Codex, the two in use on this Mac. Others can follow where they keep readable sessions. Ordinary chats in the ChatGPT, Gemini and Claude apps cannot be read, and the empty state says which tools are covered.
- **Claude Code:** titles and states come from its own command, `claude agents --json` (0.14 s here). The line for what it is doing is the description of its latest step, read from the end of the session's log. Checked on this Mac.
- **Codex:** the title comes from its session index, and working or done from the end of its log. Its steps have no description, so the line is general, such as "Running a command". The files were looked at; showing them live is not proven yet.
- The logs are not a documented format and an update can change them. Then the row keeps its title and state and leaves the line out, or says that the tool could not be read. It never guesses.
- Read only: no settings of those tools are changed, and nothing is sent to a session. Key files beside the session files are never opened.
- Titles and lines stay in memory. They are not stored, logged or sent. They are visible to anyone who can see the screen while the tab is open.
- Refreshed every 2 seconds while the tab is open, and not at all while it is closed.
- Clicking a row brings that session's app to the front, where it can be found.
- To confirm while building: that `claude agents --json` starts nothing and changes nothing, and that it is found when the app is opened from Finder.

## Tabs
With tasks, prayer and AI sessions there are nine. Settings gets a switch for each tab except Home.

## Left out
Alerts when an AI session finishes or needs an answer; starting, stopping or answering a session from the notch. Ticking off prayers, sunnah, adhkar and Quran; repeating tasks; clipboard history; reminders before a task or prayer.

## Approaches considered
- **Own prayer calculation:** no library, but a mistake is easy to make and hard to notice. Rejected.
- **Prayer times from a web service:** needs the network and sends the city out. Rejected.
- **Location permission:** exact, but one more prompt for a difference of about a minute within a city. Can be added later.
- **Tasks from Apple Reminders:** already synced, but reminders have no end time. Rejected.
- **AI sessions through hooks:** documented and immediate, but it means editing the settings of each tool and running a command at every step. Rejected for now.

## Order of work
1. Finish and merge the settings task.
2. One commit with what is shared: new alert and pill kinds, how long each alert shows and stays valid.
3. Tasks, prayer and AI sessions in parallel. Typing in the panel comes first in the tasks work and is tried by the owner, because it has never been tested live.
4. AirDrop and link alerts.
5. Then the Arabic pass, polish and packaging, as planned.

## Checks
- Prayer times for Cairo on a winter and a summer date against independently published times.
- Link cleaning is tested on a private clipboard, never the owner's.
- AI sessions are tested with made-up session files. Real titles never go into tests, reports or snapshots.
- The same review as every other part: code, tests and Impeccable.
