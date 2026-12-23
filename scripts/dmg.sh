#!/usr/bin/env bash
# Makes YallaNotch-<version>.dmg: the app and a link to Applications, in a disk image.
# Usage: scripts/dmg.sh [--app <path to YallaNotch.app>] [folder]
# The folder is build/ in the repository when not given. Without --app the app is built first
# (NOTCH_ADHOC=1 builds it ad hoc, as bundle.sh does); with --app that app is copied instead.
# The .dmg of the same name in the folder is replaced only after the new one has been checked.
set -euo pipefail

fail() {
    echo "error: $1" >&2
    exit 1
}

usage() {
    echo "usage: $0 [--app <path to YallaNotch.app>] [folder]" >&2
    exit 2
}

app=""
folder=""
while (($# > 0)); do
    case "$1" in
        --app)
            (($# >= 2)) && [[ -n "$2" && -z "$app" ]] || usage
            app="$2"
            shift 2
            ;;
        "" | -*) usage ;;
        *)
            [[ -z "$folder" ]] || usage
            folder="$1"
            shift
            ;;
    esac
done

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
expected="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$repo/Support/Info.plist")"

# Both arguments are resolved here, before anything else runs, so that relative paths keep their meaning.
if [[ -z "$folder" ]]; then
    folder="$repo/build"
    mkdir -p "$folder" || fail "could not create $folder. No .dmg was made."
else
    [[ -d "$folder" ]] || fail "$folder is not a folder. No .dmg was made."
    [[ -w "$folder" ]] || fail "you may not write to $folder. No .dmg was made."
    folder="$(cd "$folder" && pwd)"
fi
if [[ -n "$app" ]]; then
    app="${app%/}"
    [[ ! -L "$app" ]] || fail "$app is a link. Give the app itself. No .dmg was made."
    [[ -d "$app" ]] || fail "$app is not a folder. No .dmg was made."
    [[ "$app" == *.app ]] || fail "$app does not end in .app. No .dmg was made."
    app="$(cd "$(dirname "$app")" && pwd)/$(basename "$app")"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/yallanotch-dmg.XXXXXX")" || fail "could not make a work folder. No .dmg was made."
mounted="$work/mounted"
attached=0
partial=""

cleanup() {
    local status=$?
    trap '' INT TERM HUP
    if [[ $attached == 1 ]]; then
        hdiutil detach -quiet "$mounted" 2>/dev/null ||
            hdiutil detach -quiet -force "$mounted" 2>/dev/null ||
            echo "error: the disk image is still mounted at $mounted. Eject it, then remove that folder." >&2
    fi
    if [[ -n "$partial" ]]; then rm -f "$partial"; fi
    if [[ $attached == 0 ]]; then rm -rf "$work"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

mkdir -p "$work/image"
copy="$work/image/YallaNotch.app"

if [[ -z "$app" ]]; then
    if [[ "${NOTCH_ADHOC:-}" != 1 ]]; then
        cat <<'NOTE'
Building the app. After the build it is signed, and macOS may ask for your login keychain
password. That is the "codesign" tool asking to use your own "Apple Development" signing key,
so that macOS knows the next version is the same app and keeps the permissions you gave it.
Choose "Deny" to stop: no .dmg will be made.
NOTE
    fi
    status=0
    NOTCH_APP="$copy" "$repo/scripts/bundle.sh" release || status=$?
    case $status in
        0) ;;
        3) fail "the app could not be signed (was the keychain request refused?). No .dmg was made." ;;
        *) fail "the build failed; the reason is above. No .dmg was made." ;;
    esac
else
    ditto "$app" "$copy" || fail "could not copy $app. No .dmg was made."
fi

identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$copy/Contents/Info.plist" 2>/dev/null)" || identifier=""
if [[ "$identifier" != "$expected" && "$identifier" != "$expected.dev" ]]; then
    fail "the app is another app (identifier: ${identifier:-unknown}, expected $expected). No .dmg was made."
fi
codesign --verify --deep --strict "$copy" || fail "the app's signature does not verify. No .dmg was made."
# A debug build names the folders of the Mac it was built on, and so does an app not stripped at release.
if LC_ALL=C grep -aq "/Users/" "$copy/Contents/MacOS/YallaNotch"; then
    fail "the app names folders of the Mac it was built on. Build it again with scripts/bundle.sh release, or leave out --app. No .dmg was made."
fi
ln -s /Applications "$work/image/Applications" || fail "could not make the Applications link. No .dmg was made."

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$copy/Contents/Info.plist" 2>/dev/null)" || version=""
[[ "$version" =~ ^[A-Za-z0-9._-]+$ ]] || fail "the app has no usable version. No .dmg was made."
name="YallaNotch-$version.dmg"
if [[ "$identifier" == *.dev ]]; then name="YallaNotch-$version-dev.dmg"; fi

hdiutil create -quiet -volname YallaNotch -srcfolder "$work/image" -fs HFS+ -format UDZO "$work/$name" ||
    fail "could not make the disk image (is the disk full?). No .dmg was made."

hdiutil verify -quiet "$work/$name" || fail "the disk image does not verify. No .dmg was made."
mkdir -p "$mounted"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mounted" "$work/$name" ||
    fail "could not open the disk image to check it. No .dmg was made."
attached=1
codesign --verify --deep --strict "$mounted/YallaNotch.app" ||
    fail "the app on the disk image does not verify. No .dmg was made."
[[ -L "$mounted/Applications" && "$(readlink "$mounted/Applications")" == /Applications ]] ||
    fail "the Applications link on the disk image is wrong. No .dmg was made."
hdiutil detach -quiet "$mounted" || fail "could not eject the disk image after the check. No .dmg was made."
attached=0

# Copied beside the target first, so that putting it in place is a rename.
path="$folder/$name"
partial="$folder/.$name.partial"
cp "$work/$name" "$partial" || fail "could not write to $folder (is the disk full?). No .dmg was made."
mv -f "$partial" "$path" || fail "could not put the .dmg in $folder. No .dmg was made."
partial=""

size="$(du -h "$path" | awk '{ print $1 }')"
echo "Made: $path ($size)"
if xcrun stapler validate -q "$copy" >/dev/null 2>&1 || xcrun stapler validate -q "$path" >/dev/null 2>&1; then
    :
else
    echo "It is not notarized by Apple. On another Mac, macOS will refuse to open the app the first time; the person has to"
    echo "choose Open Anyway in System Settings, Privacy & Security."
fi
