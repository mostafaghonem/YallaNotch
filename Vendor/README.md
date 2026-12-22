# Vendored code

## mediaremote-adapter

- Source: https://github.com/ungive/mediaremote-adapter
- Commit: `9e9dcbe4f05e322a35e818c256b3e960c3a74f28`
- Licence: BSD 3-Clause, `mediaremote-adapter/LICENSE`. It ships in the app bundle.
- Unmodified: `mediaremote-adapter/` holds exactly the tracked files of that commit.

`scripts/build-adapter.sh` builds it into `Vendor/built` (git-ignored); `scripts/bundle.sh` calls it.

## Adhan

- Source: https://github.com/batoulapps/adhan-swift
- Version: 1.5.0, commit `a6fa2deee80c5abb0b9ad04466f8ab12b53144e7`
- Licence: MIT, `Adhan/LICENSE`. It has to ship in the app bundle.
- Unmodified: `Adhan/Sources` is that commit's `Sources`. Its tests are left out; all 51 passed on 2026-12-22.
- Checked for Cairo with the Egyptian method against api.aladhan.com on eight dates in 2026 and 2027, both sides of the clock changes included: within a minute, once two.

It is an ordinary target of `Package.swift`. Only `NotchCore` imports it.
