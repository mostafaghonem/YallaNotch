# Alerts on one line (2026-12-23)

The alerts became one row beside the camera: the symbol in its feature's colour, one line of text, and a value at the end.
The strip is as wide as the text needs, 120 to 190 points on each side of the camera.

Impeccable audit (native, adjusted for the Mac), scored by the author and checked in review: 17/20.

| Accessibility | Performance | Theming | Native feel | Adaptivity |
|---|---|---|---|---|
| 3 | 4 | 4 | 3 | 3 |

Known and accepted:
- A title of more than about 22 characters takes two smaller lines, then truncates: a wider strip would cover more menu bar items.
- The change from "Plugged in" to "Charging" is not read out by VoiceOver, which has just announced the alert.
- Seen live: one alert coming and going. Not seen live: one alert replacing another, and Reduce Motion.

# Alerts while the panel is open (0.2.1, 2026-12-23)

Found after the owner saw only the charging alert: the open panel held every alert back and dropped most after 10 seconds, and a task that started while the Tasks tab was open was never announced.
Now an alert shows at once. With the panel open it stands in the top row, beside the camera, and stays there when the panel opens or closes under it.

Impeccable audit, scored by the author and checked in review: 17/20.

| Accessibility | Performance | Theming | Native feel | Adaptivity |
|---|---|---|---|---|
| 3 | 4 | 4 | 3 | 3 |

Seen in a running copy, with clicks sent inside its own window:
- A task that starts while its tab is open is announced (0.04 and 1 second after the minute in two runs) and leaves after its 8 seconds.
- Typing in a text field goes on before, under and after an alert, with no letter lost.
- The tab bar and the gear take clicks while an alert shows. A click on an "AirDrop sent" alert opens the tray; one on the charging alert does nothing.
- An alert stays when the panel opens over it, by hover or by click, and when the panel closes. The other display shows the closed strip meanwhile.

Known and accepted:
- The alert's button cannot be reached with the keyboard: it must never take the keyboard from a tab.
- With Don't Sleep also in the top row, a long alert hides the battery and Don't Sleep until it goes.
- On a screen narrower than about 860 points the ends of the top row, the gear included, are cut off. This was so before.
- Not seen live: VoiceOver, Reduce Motion, and the prayer and cleaned-link clicks in the open panel (pictures and tests only).

Release builds now log each alert's kind when it is posted, shown or dropped (category `alerts`), never its text.
