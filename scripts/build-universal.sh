#!/bin/bash
# Builds both architectures and joins them: scripts/build-universal.sh OUTPUT
set -euo pipefail
OUTPUT="${1:?output file}"
HERE="$(cd "$(dirname "$0")" && pwd)"
MINIMUM="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$HERE/../ReTyper.app/Contents/Info.plist")"
SDK="$(xcrun --sdk macosx --show-sdk-version)"

# A wrong architecture, minimum system or SDK must stop the release, whatever engine built it.
PARTS=()
for arch in arm64 x86_64; do
    binary="$(cd "$HERE/.." && bash scripts/build-binary.sh release "$arch")"
    [[ "$binary" == /* ]] || binary="$HERE/../$binary"
    version="$(vtool -show-build "$binary" | awk '$1 == "minos" || $1 == "sdk" { printf "%s %s ", $1, $2 }')"
    [[ "$(lipo -archs "$binary")" == "$arch" && "$version" == "minos $MINIMUM sdk $SDK " ]] || {
        echo "Unexpected $arch build: $(lipo -archs "$binary"), $version(expected minos $MINIMUM sdk $SDK)" >&2; exit 1; }
    PARTS+=("$binary")
done
lipo -create "${PARTS[@]}" -output "$OUTPUT"
[[ "$(lipo -archs "$OUTPUT" | tr ' ' '\n' | sort | tr '\n' ' ')" == "arm64 x86_64 " ]] || { echo "Not universal: $OUTPUT" >&2; exit 1; }
echo "$OUTPUT: $(lipo -archs "$OUTPUT"), minos $MINIMUM, SDK $SDK"
