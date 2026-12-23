# Reviews of round 2

Impeccable audit after each task with something to see, scored from the code, the tests and the snapshots (English and Arabic, black, white, glass, Increase Contrast). To pass: 16 of 20 and no open P0 or P1.

| Task | Accessibility | Performance | Theming | Native feel | Adaptivity | Total |
|---|---|---|---|---|---|---|
| 20 New look and size | 4 | 3 | 4 | 3 | 3 | 17 |
| 21 Task days, today on Home | 4 | 4 | 4 | 3 | 3 | 18 |
| 22 Prayer ring on Home | 4 | 4 | 4 | 3 | 3 | 18 |
| 23 Timer | 4 | 4 | 4 | 3 | 3 | 18 |
| 24 Quran radio | 4 | 4 | 4 | 3 | 3 | 18 |
| 25 Stop an AI session | 4 | 4 | 4 | 3 | 3 | 18 |
| 26 Clipboard | 4 | 4 | 4 | 3 | 3 | 18 |
| 27 Sticky notes | 4 | 4 | 4 | 3 | 3 | 18 |
| 28 Quick settings | 4 | 4 | 4 | 3 | 3 | 18 |

## Task 20: new look and size
- Every text and tint has a test for its contrast on what it lies on, in every theme. In the black theme the purple is for the panel and cards only.
- P3, accepted: in the white theme the inner tabs that are not chosen show only their label.
- P3, accepted: a display narrower than 892 pt would cut the content.
- P3, to task 25: a session with only a title leaves the lower half of its row empty.
- Only the owner can see: real glass, hover and press on the yellow buttons, the wider panel on the real display.

## Task 21: task days, and today's tasks on Home
- Picking a day never takes the caret out of the row. Past days are off, today is ringed, and days with tasks have a dot that VoiceOver says in words.
- P3, to the closing polish: on Home the two times leave a title little room, even when the card stands alone. The start is enough there.
- P3, to the closing polish: Escape while picking a day, in the title, selects the whole title; with no field in use it closes the panel and not the month.
- P3, accepted: the Home card writes times without AM and PM. The tab and the card's help have them whole.
- Only the owner can see: the caret staying in its place, a tick on Home, "Add a task".

## Task 22: prayer ring on Home
- The ring steps with the words of the countdown and ticks only while it is on screen. Orange in the last ten minutes, and the figure says the same without colour.
- P3, accepted: with tasks, music and timer cards on Home, the calendar card has no room and is left out.
- P3, accepted: when the Mac is in another time zone than the prayer city, the ring shows the city's time without saying so. The Prayer tab says it.
- Only the owner can see: the change to orange, and to the next prayer at its time.

## Task 23: timer
- Fixed in review: one group of three inner tabs instead of three groups of one, so VoiceOver reads them as one choice.
- Only the owner can see: dragging the ruler, in both directions and past its ends.

## Task 24: Quran radio
- Fixed in review: a pause from outside (media key, headphones removed) stops the radio, so the page never says "Live" in silence.
- P3, accepted: an app that is resumed within 3 seconds of the radio starting plays together with it.
- Only the owner can hear: that it is the right station, and the adhan over it.

## Task 25: stop an AI session
- The question lies in the session's own row, names it, and says that the conversation is kept and how to resume it. Keep is the default and lies where the stop icon was, so a double-click stops nothing.
- Before a signal is sent, the process is checked again: its owner, its start time and its program.
- P3, accepted: Codex sessions have no stop button, as their process cannot be told for certain.
- Never run for real. Only the owner can see: stopping a session of their choice, and resuming it.

## Task 26: clipboard
- P2, to the closing polish: with the tab hidden in Settings the history goes on, where it cannot be seen or turned off. It must stop.
- P3, to the closing polish: while searching, the count is of all copies and not of those found.
- Only the owner can see: macOS's question, a password not being taken, typing in the search, pasting after a click.

## Task 27: sticky notes
- Each line runs its own way, Arabic or English. Each note has its own undo, and a deleted note can be brought back until the tab closes.
- Fixed while building: a key in a note of 20,000 characters took up to 63 ms and now takes under 10, and 11 in the worst case measured.
- P3, accepted: with 30 notes, a full one and Undo at once, the names have room for little more than the chosen one.
- Only the owner can see: typing for real in both languages, the first click into a note, and the text still there after quitting.

## Task 28: quick settings
- A switch shows its new state only after it has been read back from the Mac. What went wrong has a mark and words, not only a colour.
- P3, to the closing polish: with the tab hidden while Don't Sleep is on, only quitting turns it off. The notch's right-click menu should offer it, as it does for the radio.
- P3, to the closing polish: "Don't Sleep" has a straight apostrophe, the other texts a curved one.
- P3, accepted: a Dock change made elsewhere shows when the tab is opened again.
- Only the owner can see: every tile for real, macOS's question about System Events, and the microphone's level after muting.
