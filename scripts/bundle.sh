#!/usr/bin/env bash
# Builds, assembles and signs build/Notch.app.
# Usage: scripts/bundle.sh [debug|release]
# NOTCH_ADHOC=1 signs ad hoc, leaves the keychain alone and appends .dev to the bundle identifier.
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

app="build/Notch.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/Notch" "$app/Contents/MacOS/Notch"
cp Support/Info.plist "$app/Contents/Info.plist"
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

# Inside out: the app's signature covers the framework's.
codesign --force --timestamp=none --sign "$identity" "$app/Contents/Frameworks/MediaRemoteAdapter.framework"
codesign --force --timestamp=none --sign "$identity" "$app"
codesign --verify --deep --strict "$app"
echo "built $app ($config)"
