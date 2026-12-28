#!/bin/bash
# Builds and runs the ReTyper test stand against the ReTyper instance that is running now.
#
#   Tools/ReTyperStand/run.sh [output-directory]
#   Tools/ReTyperStand/run.sh --self-test    (scenario table only; nothing is pressed)
#
# The stand is its own app with one text field; the driver presses a double ⌥ only while the stand
# is the active app, checks text, layout, clipboard restore and the log, and restores the user's
# clipboard, layout and "Switch Only Last Word" afterwards. Do not type during the run (~1 minute).
# Needs: ReTyper running, Polish Pro + Russian – PC enabled, Accessibility for the calling terminal.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD="$DIR/build"
if [[ "${1:-}" == "--terminal" ]]; then
    shift
    mkdir -p "$BUILD"
    swiftc -O "$DIR/TerminalDriver.swift" "$DIR/../../Sources/ReTyper/KeyLayout.swift" -o "$BUILD/terminal-driver"
    exec "$BUILD/terminal-driver" "$@"
fi
SELF_TEST=""
if [[ "${1:-}" == "--self-test" ]]; then SELF_TEST=1; shift; fi
DRIVER_ARGS=(--stand "$BUILD/ReTyperStand.app")
while [[ "${1:-}" == "--rapid" || "${1:-}" == "--recipient" || "${1:-}" == "--copy-race" || "${1:-}" == "--secure-input" || "${1:-}" == "--secure-field" ]]; do
    DRIVER_ARGS+=("$1")
    shift
done
OUT="${1:-$DIR/out/$(date +%Y%m%d-%H%M%S)}"
APP="$BUILD/ReTyperStand.app"

mkdir -p "$APP/Contents/MacOS"
swiftc -O "$DIR/Stand.swift" -o "$APP/Contents/MacOS/ReTyperStand"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.retyper.stand</string>
    <key>CFBundleName</key><string>ReTyper Stand</string>
    <key>CFBundleExecutable</key><string>ReTyperStand</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null
swiftc -O "$DIR/Driver.swift" -o "$BUILD/stand-driver"

if [[ -n "$SELF_TEST" ]]; then exec "$BUILD/stand-driver" --self-test; fi
mkdir -p "$OUT"
echo "Output: $OUT"
"$BUILD/stand-driver" "${DRIVER_ARGS[@]}" --out "$OUT"
