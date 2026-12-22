#!/usr/bin/env bash
# Builds the vendored mediaremote-adapter into Vendor/built. Does nothing when the output is
# already there and neither the vendored source nor this script has changed.
# Usage: scripts/build-adapter.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

source_dir="Vendor/mediaremote-adapter"
out="Vendor/built"
framework="$out/MediaRemoteAdapter.framework"
stamp="$out/.source-hash"

hash="$({ find "$source_dir" -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum
    shasum scripts/build-adapter.sh; } | shasum | cut -d' ' -f1)"

if [[ -f "$stamp" && "$(<"$stamp")" == "$hash" && -f "$framework/MediaRemoteAdapter" &&
    -f "$out/mediaremote-adapter.pl" && -f "$out/LICENSE" ]]; then
    exit 0
fi

cmake="$(command -v cmake || true)"
for candidate in /opt/homebrew/bin/cmake /usr/local/bin/cmake; do
    if [[ -z "$cmake" && -x "$candidate" ]]; then cmake="$candidate"; fi
done
if [[ -z "$cmake" ]]; then
    echo "error: cmake is needed to build $source_dir and was not found." >&2
    echo "       Install it (for example with 'brew install cmake') and run this again." >&2
    exit 1
fi

rm -rf "$out"
mkdir -p "$out/cmake"
# Quiet unless it fails. Only the framework is built: the app does not ship the test client.
log="$out/cmake.log"
{ "$cmake" -S "$source_dir" -B "$out/cmake" -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 &&
    "$cmake" --build "$out/cmake" --target MediaRemoteAdapter; } >"$log" 2>&1 || {
    cat "$log" >&2
    echo "error: building $source_dir failed." >&2
    exit 1
}

cp -R "$out/cmake/MediaRemoteAdapter.framework" "$framework"
cp "$source_dir/bin/mediaremote-adapter.pl" "$source_dir/LICENSE" "$out/"
rm -rf "$out/cmake" "$log"
# Last, so that an interrupted build is built again.
echo "$hash" >"$stamp"
echo "built $framework"
