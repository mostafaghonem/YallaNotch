# Tasks, prayer times and new alerts

2026-12-22. **Status: waiting for the owner's approval. Nothing here is built.** It moves tasks (from version 2) and prayer times (from version 3) into version 1, and adds alerts.

## Asked for by the owner
1. Tasks with a start and end time. The one whose time is now is green.
2. An alert when a task's time starts, saying what to do now.
3. Prayer times, with a countdown to the next prayer.
4. Alerts for the adhan, AirDrop, the battery and cleaned links.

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

## Left out
Ticking off prayers, sunnah, adhkar and Quran; repeating tasks; clipboard history; reminders before a task or prayer.

## Approaches considered
- **Own prayer calculation:** no library, but a mistake is easy to make and hard to notice. Rejected.
- **Prayer times from a web service:** needs the network and sends the city out. Rejected.
- **Location permission:** exact, but one more prompt for a difference of about a minute within a city. Can be added later.
- **Tasks from Apple Reminders:** already synced, but reminders have no end time. Rejected.

## Order of work
1. Finish and merge the settings task.
2. One commit with what is shared: new alert and pill kinds, how long each alert shows and stays valid.
3. Tasks and prayer in parallel. Typing in the panel comes first in the tasks work and is tried by the owner, because it has never been tested live.
4. AirDrop and link alerts.
5. Then the Arabic pass, polish and packaging, as planned.

## Checks
- Prayer times for Cairo on a winter and a summer date against independently published times.
- Link cleaning is tested on a private clipboard, never the owner's.
- The same review as every other part: code, tests and Impeccable.
