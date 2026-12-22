# Phase 0: now-playing via mediaremote-adapter

## Verdict: GO WITH LIMITS

Reading and controlling now-playing works on this Mac (macOS 27.0.1, arm64, Xcode 27.3).
Limits: it rests on a private framework reached through `/usr/bin/perl`; only the fake player and a
paused Chrome session were seen; packaging (re-sign, notarize, sandbox) is untested.

Library: github.com/ungive/mediaremote-adapter at `9e9dcbe4f05e322a35e818c256b3e960c3a74f28` (BSD-3).
Test player: a throwaway `.app` (bundle id `test.phase0.fakeplayer`, AVAudioEngine, MPNowPlayingInfoCenter).
A paused Chrome session belonging to the user existed throughout. It was never sent a command.

## Source review

No network calls and no file writes found. The only subprocess is in `test`, which launches the helper
passed to it. MediaRemote is loaded from `/System/Library/PrivateFrameworks`. The build ad-hoc signs the
framework. CMake hard-sets `x86_64;arm64`. README claims `bundleIdentifier` is mandatory; the code
actually requires `processIdentifier`, `playing` and a non-empty `title`.

## Evidence

| Step | Observed |
|---|---|
| Build | Succeeded, both slices. Default `minos` was 27.0. Rebuild with target 14.0 gave `minos 14.0`, `test` exit 0, `get` worked (run on 27.0.1 only). |
| 3 `test` | Exit 0, no output. It found existing media (Chrome), so the helper was not launched on this run. |
| 3 `test`, helper path | With a titleless session elected (`get` = `null`): exit 0 in 0.70 s playing, 0.22 s paused. |
| 5a `get` | Fake player elected. Arabic title equal string-for-string. artist, album, duration 240, elapsedTime, playing, bundleIdentifier present. |
| 5a artwork | `artworkData` absent on the first `get` a few seconds after publish, present on the next about 13 s after publish (6142-byte JPEG; arrival time not measured). About 20 ms per call. |
| 5b `stream` | Track change: `diff:false`, then a `diff:true` with only `artworkData` 3-9 ms later. Pause/resume: `diff:true`. |
| 5b latency | Player change to stdout line: about 7-36 ms. `send` launch to line: 35-51 ms. |
| 5c `send` | 2 toggle, 1 pause, 0 play, 4 next, 5 previous all reached the player. Exit 0; process about 23-26 ms; received 24-31 ms after launch. |
| 5c `seek` | `seek 90000000` arrived as 90.0 s: unit is microseconds. Stream reported elapsedTime 90.00. |
| 5c errors | `send 3` and `send 8`: exit 1, stderr "not supported by the current now playing application". |
| 5d empty | Observed with a titleless session (same code path, not a truly idle system): `get` printed `null`; `stream` sent `diff:false` with `payload:{}`. |
| 5d player quits | `stream` sent a `diff:false` for the paused Chrome session after 41 ms; `get` returned it. |
| 5e parent SIGKILL | perl survives, reparented to PID 1, while idle. With default SIGPIPE it dies at the next write (also true with Swift `Process`). |
| 5e SIGPIPE ignored | If the parent spawned it with SIGPIPE ignored, it survived 3 further events: a permanent orphan. |
| 5e SIGTERM | `stream` exits with status 0. It also removed an orphan. |
| 5f idle `stream` | 0.0 %CPU, CPU time stayed 0:00.02 over 25 s, RSS about 25 MB. |
| 6 | Framework: x86_64 + arm64, ad-hoc signed, verifies. Test client: x86_64 + arm64, arm64 linker-signed ad-hoc, **x86_64 slice unsigned**. |

## Command lines for the app

`ADAPTER=/usr/bin/perl <abs>/mediaremote-adapter.pl <abs>/MediaRemoteAdapter.framework`

```
$ADAPTER stream --micros                 # long-running, one JSON object per line
$ADAPTER get --micros --now              # one-shot
$ADAPTER send <ID>
$ADAPTER seek <MICROSECONDS>
/usr/bin/perl <script> <framework> <abs>/MediaRemoteAdapterTestClient test   # exit 0 = usable
```

Command IDs: play **0**, pause **1**, toggle **2**, next **4**, previous **5**.
`--micros` renames `duration`, `elapsedTime`, `timestamp` to `durationMicros`, `elapsedTimeMicros`,
`timestampEpochMicros` (verified on `get` and `stream` key names). The samples below are without it.

## Sample full payload (from `stream`; artwork truncated, supportedCommands shortened)

```json
{"type":"data","diff":false,"payload":{"title":"أغنية الاختبار الأولى - مرحبا","artist":"Fake Artist One",
"album":"Fake Album","duration":240,"elapsedTime":0.00285,"timestamp":"2026-12-22T18:30:59Z",
"playing":true,"playbackRate":1,"mediaType":"kMRMediaRemoteNowPlayingInfoTypeAudio",
"bundleIdentifier":"test.phase0.fakeplayer","processIdentifier":25747,
"contentItemIdentifier":"0BA896AA-EDF3-4852-B56C-AA0BE8D5A0F6",
"artworkMimeType":"image/jpeg","artworkData":"/9j/4AAQSkZJRgAB...",
"supportedCommands":[{"id":2,"name":"TogglePlayPause","enabled":true}]}}
```

## Sample diff payload (pause)

```json
{"type":"data","diff":true,"payload":{"playing":false,"playbackRate":0,"elapsedTime":2.0039,
"timestamp":"2026-12-22T18:31:30Z","contentItemIdentifier":"5CCC97B1-5174-47E7-9E25-90978CA5E743"}}
```

## Files to bundle

- `mediaremote-adapter.pl` (from `bin/`)
- `MediaRemoteAdapter.framework` (whole directory, symlinks intact; do not link against it)
- `MediaRemoteAdapterTestClient` (only needed for `test`)
- `LICENSE` (BSD-3: its notice must ship with the binaries)

Rebuild (the scratchpad copy is volatile):

```
git clone https://github.com/ungive/mediaremote-adapter && cd mediaremote-adapter
git checkout 9e9dcbe4f05e322a35e818c256b3e960c3a74f28
cmake -S . -B build -DCMAKE_OSX_DEPLOYMENT_TARGET=<app's minimum> && cmake --build build
```

## Gotchas

- **Merge diffs** into the last state. Per source, a `null` value means remove the key. `diff:false` replaces all state.
- **Artwork is late.** Do not treat a full payload without `artworkData` as "no artwork". `--debounce=100` did not merge it.
- **Toggle can emit two diffs** (rate/elapsed first, then `playing` about 6 ms later).
- **`contentItemIdentifier` changed on every publish** by the test player; do not use it as track identity.
- **Progress:** `elapsedTime` is the value at `timestamp`, not now. While playing, add `(now - timestamp) * playbackRate`.
  Without `--micros`, `timestamp` is truncated to whole seconds.
- **Buffer by newline.** A line carries base64 artwork and can be hundreds of KB with real players (per README).
- **Process lifetime:** terminate `stream` on quit; keep SIGPIPE at default when spawning; after a crash an idle
  orphan can remain until the next media event, so consider killing a recorded stale PID at launch
  (check it is still that perl command first).
- **`send`/`seek` target whatever is elected now**; there is no per-app targeting. Exit 0 does not prove delivery:
  confirm from the stream. Check `supportedCommands` before enabling buttons.
- **Quitting a player does not mean empty:** the previous session takes over, possibly paused.
- **`test` shortcut:** exit 0 whenever `get` already sees media. Without media it launches a helper that can
  briefly appear as now playing.
- **A one-shot `get` can miss artwork;** use `stream` for it.
- **Sign the test client** yourself (x86_64 slice is unsigned) and re-sign nested code with the app identity.
- **Set the deployment target**, otherwise binaries require the build machine's macOS (27.0 here).
- **Titleless media looks like nothing playing** unless `--allow-missing-title` is passed (then `title` is absent).

## Not verified

A truly idle system (no session at all); `test` failure exit codes; control of real players (Music, Spotify,
Safari, Chrome was only read); Developer ID signing, notarization, hardened runtime, App Sandbox; running on
Intel or on macOS older than 27; large artwork; sleep/wake and long-running behavior; a future macOS update.
