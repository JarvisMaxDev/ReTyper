#!/bin/bash
# Builds ReTyper and prints the path of the fresh executable; the build log goes to stderr.
#
#   scripts/build-binary.sh debug|release [arm64|x86_64]
#
# Uses the default engine of the installed Swift toolchain. Engines keep their products in different
# directories, so the path is always asked from the same engine with the same arguments.
# RETYPER_BUILD_SYSTEM selects another engine for a comparison.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:?debug or release}"
ARCH="${2:-}"

ARGS=(-c "$CONFIG")
[[ -z "${RETYPER_BUILD_SYSTEM:-}" ]] || ARGS+=(--build-system "$RETYPER_BUILD_SYSTEM")
# The default engine of Swift 6.4 puts every architecture into one directory: a second build
# would overwrite the first one.
[[ -z "$ARCH" ]] || ARGS+=(--arch "$ARCH" --scratch-path ".build/$CONFIG-$ARCH")
# The same engine records the minimum macOS as the SDK version. macOS chooses the appearance and
# behavior of an app by that field, so state the real SDK explicitly.
MINIMUM="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' ReTyper.app/Contents/Info.plist)"
SDK="$(xcrun --sdk macosx --show-sdk-version)"
for value in -platform_version macos "$MINIMUM" "$SDK"; do ARGS+=(-Xlinker "$value"); done

swift build "${ARGS[@]}" >&2
BINARY="$(swift build "${ARGS[@]}" --show-bin-path)/ReTyper"
test -x "$BINARY" || { echo "Built executable not found: $BINARY" >&2; exit 1; }
printf '%s\n' "$BINARY"
