#!/usr/bin/env bash
# Builds, assembles and signs build/YallaNotch.app.
# Usage: scripts/bundle.sh [debug|release]
# NOTCH_ADHOC=1 signs ad hoc, leaves the keychain alone and appends .dev to the bundle identifier.
# NOTCH_APP=<path ending in .app> assembles there instead of build/YallaNotch.app.
# Exits with 3 when the signing fails.
set -euo pipefail

config="${1:-debug}"
case "$config" in
    debug | release) ;;
    *)
        echo "usage: $0 [debug|release]" >&2
        exit 2
        ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/.."

scripts/build-adapter.sh
swift build -c "$config"
bin_dir="$(swift build -c "$config" --show-bin-path)"

app="${NOTCH_APP:-build/YallaNotch.app}"
if [[ "$app" != *.app ]]; then
    echo "error: NOTCH_APP must end in .app" >&2
    exit 2
fi
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/YallaNotch" "$app/Contents/MacOS/YallaNotch"
if [[ "$config" == release ]]; then
    # The paths of the Mac it was built on do not belong in an app that is passed on.
    strip_log="$(strip -S "$app/Contents/MacOS/YallaNotch" 2>&1)" || {
        echo "$strip_log" >&2
        exit 1
    }
    # strip always warns that the linker's ad-hoc signature is gone; the app is signed again below.
    if [[ -n "$strip_log" ]]; then grep -v 'code signature' <<<"$strip_log" >&2 || true; fi
fi
cp Support/Info.plist "$app/Contents/Info.plist"
cp Support/AppIcon.icns "$app/Contents/Resources/"
for lproj in Resources/*.lproj; do
    if [[ -d "$lproj" ]]; then cp -R "$lproj" "$app/Contents/Resources/"; fi
done
# The now-playing adapter. `cp -R` keeps the framework's symlinks.
mkdir -p "$app/Contents/Frameworks"
cp -R Vendor/built/MediaRemoteAdapter.framework "$app/Contents/Frameworks/"
cp Vendor/built/mediaremote-adapter.pl "$app/Contents/Resources/"
cp Vendor/built/LICENSE "$app/Contents/Resources/mediaremote-adapter-LICENSE.txt"
# Every `<library>-LICENSE.txt` shows in the About pane.
cp Vendor/Adhan/LICENSE "$app/Contents/Resources/Adhan-LICENSE.txt"

if [[ "${NOTCH_ADHOC:-}" == 1 ]]; then
    echo "notice: NOTCH_ADHOC=1, signing ad hoc"
    # Its own identifier, or the app's single-instance guard takes it and an installed copy for one.
    plist="$app/Contents/Info.plist"
    identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $identifier.dev" "$plist"
    identity="-"
else
    # Only the certificate hash is kept: the identity's name contains a person's name.
    identity="$(security find-identity -v -p codesigning |
        awk '/"Apple Development/ && !found { print $2; found = 1 }')"
    if [[ -z "$identity" ]]; then
        echo "notice: no Apple Development identity found, signing ad hoc"
        identity="-"
    fi
fi

sign() {
    codesign --force --timestamp=none --sign "$identity" "$@" || {
        echo "error: signing failed, or access to the signing key was refused." >&2
        exit 3
    }
}

# Inside out: the app's signature covers the framework's.
sign "$app/Contents/Frameworks/MediaRemoteAdapter.framework"
# The hardened runtime keeps other code out of a process that may read the calendar, use the camera
# and send Apple events to System Events, and it then needs the three entitlements. The framework is
# loaded by /usr/bin/perl, not by the app, so the app's library validation does not apply to it.
sign --options runtime --entitlements Support/YallaNotch.entitlements "$app"
codesign --verify --deep --strict "$app"
echo "built $app ($config)"
