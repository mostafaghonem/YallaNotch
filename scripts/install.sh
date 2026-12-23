#!/usr/bin/env bash
# Builds the app and installs it, replacing an earlier copy of it.
# Usage: scripts/install.sh [folder]      (the folder is /Applications when not given)
#
# The earlier version stays beside the new one until the new one is in place and verified,
# and is put back if anything goes wrong. A running copy is asked to quit, never killed.
set -euo pipefail

fail() {
    echo "error: $1" >&2
    exit 1
}

if [[ $# -gt 1 || "${1:-}" == -* ]]; then
    echo "usage: $0 [folder]" >&2
    exit 2
fi
folder="${1:-/Applications}"
[[ -d "$folder" ]] || fail "$folder is not a folder. Nothing was changed."
folder="$(cd "$folder" && pwd)"
[[ -w "$folder" ]] || fail "you may not write to $folder. Nothing was changed."

cd "$(dirname "${BASH_SOURCE[0]}")/.."

target="$folder/YallaNotch.app"
backup="$folder/YallaNotch.previous.app"

identifier_of() {
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null
}

# Refuses to go on unless what is at the path is missing or is our app.
ours_or_nothing() {
    local path="$1" wanted="$2" found
    [[ -e "$path" || -L "$path" ]] || return 0
    [[ -d "$path" && ! -L "$path" ]] || fail "$path is not an app. Move it away first. Nothing was changed."
    found="$(identifier_of "$path")" || found="unknown"
    [[ "$found" == "$wanted" ]] ||
        fail "$path is another app (identifier: $found). It will not be replaced. Nothing was changed."
}

# Asked before building, so that nobody waits for a build that cannot be installed.
expected="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Support/Info.plist)"
if [[ "${NOTCH_ADHOC:-}" == 1 ]]; then expected="$expected.dev"; fi
if [[ -e "$backup" && -e "$target" ]]; then
    fail "$backup is left from an install that was interrupted. Check which of the two you want,
       move the other one away, and run this again. Nothing was changed."
fi
ours_or_nothing "$target" "$expected"
ours_or_nothing "$backup" "$expected"
# Only the earlier version is there: it goes back first, so that a failure below leaves it usable.
if [[ -e "$backup" && ! -e "$target" ]]; then
    mv "$backup" "$target"
    echo "An earlier install was interrupted. Its previous version was put back first."
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/yallanotch-build.XXXXXX")"
staging=""
# What has to be undone if the script stops early. Each is set before its rename, so that an
# interruption between the two is undone as well.
replaced=0
placed=0
finished=0
quit_one=0

cleanup() {
    local status=$?
    trap '' INT TERM HUP
    if [[ $finished == 0 ]]; then
        if [[ $placed == 1 ]]; then rm -rf "$target"; fi
        if [[ $replaced == 1 && -e "$backup" ]]; then
            if [[ ! -e "$target" ]] && mv "$backup" "$target"; then
                echo "The previous version was put back at $target." >&2
            else
                echo "error: the previous version is at $backup. Rename it to YallaNotch.app." >&2
            fi
        fi
        if [[ $quit_one == 1 ]]; then echo "The app had quit for this install: open it again." >&2; fi
    fi
    rm -rf "$work"
    if [[ -n "$staging" ]]; then rm -rf "$staging"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

if [[ "${NOTCH_ADHOC:-}" != 1 ]]; then
    cat <<'EOF'
Building the app. After the build it is signed, and macOS may ask for your login keychain
password. That is the "codesign" tool asking to use your own "Apple Development" signing key,
so that macOS knows the next version is the same app and keeps the permissions you gave it.
Choose "Deny" to stop: nothing will be installed or changed.
EOF
fi

status=0
NOTCH_APP="$work/YallaNotch.app" scripts/bundle.sh release || status=$?
case $status in
    0) ;;
    3) fail "the app could not be signed (was the keychain request refused?). Nothing was changed." ;;
    *) fail "the build failed; the reason is above. Nothing was changed." ;;
esac

identifier="$(identifier_of "$work/YallaNotch.app")" || fail "the build has no identifier. Nothing was changed."

# Copied onto the destination's own disk first, so that putting it in place is a rename.
staging="$(mktemp -d "$folder/.yallanotch-install.XXXXXX")" ||
    fail "could not write to $folder. Nothing was changed."
ditto "$work/YallaNotch.app" "$staging/YallaNotch.app" ||
    fail "could not copy the app to $folder (is the disk full?). Nothing was changed."
codesign --verify --deep --strict "$staging/YallaNotch.app" ||
    fail "the new app's signature does not verify. Nothing was changed."

ours_or_nothing "$target" "$identifier"

# Prints how many copies with this identifier are running, after asking each to quit if told to.
# macOS allows the request to quit without asking for permission to control the app.
running() {
    osascript -l JavaScript - "$identifier" "$1" <<'EOF'
function run(argv) {
    ObjC.import("AppKit")
    const apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier(argv[0])
    let count = 0
    for (let i = 0; i < apps.count; i++) {
        const app = apps.objectAtIndex(i)
        if (app.terminated) continue
        count++
        if (argv[1] === "quit") app.terminate
    }
    return count
}
EOF
}

was_running="$(running quit)" || fail "could not see whether the app is running. Nothing was changed."
if [[ "$was_running" != 0 ]]; then
    echo "The app is running. Asked it to quit, waiting..."
    left="$was_running"
    for _ in {1..30}; do
        sleep 0.5
        # The run loop of a new process sees the current list.
        left="$(running count)" || fail "could not see whether the app is running. Nothing was changed."
        if [[ "$left" == 0 ]]; then break; fi
    done
    [[ "$left" == 0 ]] ||
        fail "the app did not quit. Quit it yourself and run this again. Nothing was changed."
    quit_one=1
fi

if [[ -e "$target" ]]; then
    replaced=1
    mv "$target" "$backup" || fail "could not set the old version aside (see above). Nothing was changed.
       If macOS blocked it, allow your terminal in System Settings, Privacy & Security, App Management."
fi
placed=1
mv "$staging/YallaNotch.app" "$target" || fail "could not put the new version in place."
codesign --verify --deep --strict "$target" || fail "the installed app does not verify."
finished=1

if [[ $replaced == 1 ]]; then
    rm -rf "$backup" || echo "notice: the previous version could not be removed: $backup"
    echo "Replaced the previous version: $target"
else
    echo "Installed: $target"
fi
if [[ "$was_running" != 0 ]]; then echo "The running copy was quit."; fi
signature="$(codesign -dvv "$target" 2>&1)" || signature=""
if [[ "$signature" == *"Signature=adhoc"* ]]; then
    echo "It is signed without a signing identity: after each update macOS may ask again for"
    echo "the calendar, camera, automation and clipboard permissions."
fi
echo "Open it with: open \"$target\""
