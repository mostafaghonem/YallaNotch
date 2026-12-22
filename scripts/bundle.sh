#!/usr/bin/env bash
# Builds, assembles and signs build/Notch.app.
# Usage: scripts/bundle.sh [debug|release]
# NOTCH_ADHOC=1 signs ad hoc and leaves the keychain alone.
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
if [[ -d Vendor/built ]]; then
    cp -R Vendor/built/. "$app/Contents/Resources/"
fi

if [[ "${NOTCH_ADHOC:-}" == 1 ]]; then
    echo "notice: NOTCH_ADHOC=1, signing ad hoc"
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

codesign --force --timestamp=none --sign "$identity" "$app"
codesign --verify --strict "$app"
echo "built $app ($config)"
