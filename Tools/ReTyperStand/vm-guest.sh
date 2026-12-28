#!/bin/bash
# Guest side of run-in-vm.sh: builds the copied sources and runs the project's own drivers.
# It presses keys and changes the clipboard and layout, so it refuses to run on a real Mac.
set -euo pipefail
[[ "$(sysctl -n hw.model)" == VirtualMac* ]] || { echo "Only for a virtual machine; use run-in-vm.sh" >&2; exit 2; }

MODE="${1:-all}"
STAND="$(cd "$(dirname "$0")" && pwd)"
cd "$STAND/../.."
OUT="$PWD/reports"
BUILD="$STAND/build"
FAILED=0
APP_PID="" EDITOR_PID="" TEXT_PID=""
mkdir -p "$OUT" "$BUILD"

# Stop only what this run started. The apps quit normally: macOS reopens an app that was killed
# by a signal after the next login, and the next run would find it in its way.
cleanup() {
    local rc=$?
    trap - EXIT
    for pid in $EDITOR_PID $TEXT_PID; do
        osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSRunningApplication.runningApplicationWithProcessIdentifier($pid).terminate" > /dev/null 2>&1 || true
        for _ in {1..20}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
        kill -TERM "$pid" 2>/dev/null || true
    done
    [[ -z "$APP_PID" ]] || kill -TERM "$APP_PID" 2>/dev/null || true
    exit "$rc"
}
trap cleanup EXIT

wants() { local mode; for mode in "$@"; do [[ "$MODE" == "$mode" ]] && return 0; done; return 1; }

# check NAME COMMAND...: the full output goes to a log, its end is shown after a failure.
check() {
    local name="$1"; shift
    if "$@" < /dev/null > "$OUT/$name.log" 2>&1; then echo "PASS $name"; return 0; fi
    echo "FAIL $name"; FAILED=1
    { grep -m 5 -E 'error:|^FAIL|^INVALID' "$OUT/$name.log" || true; echo ...; tail -6 "$OUT/$name.log"; } | cut -c1-240 | sed 's/^/    /'
    return 0
}

# check_report NAME COUNT COMMAND...: also reads every entry of $OUT/NAME/report.json.
# COUNT is the number of scenarios, or "total" when the driver chooses it by keyboard type.
check_report() {
    local name="$1" count="$2"; shift 2
    local before=$FAILED
    check "$name" "$@"
    [[ $FAILED -eq $before ]] || return 0
    /usr/bin/python3 - "$OUT/$name/report.json" "$count" <<'PY' || { echo "FAIL $name: the report does not confirm the exit code"; FAILED=1; }
import json, sys
report = json.load(open(sys.argv[1]))
entries = report if isinstance(report, list) else report["results"]
meta = {} if isinstance(report, list) else report
count = meta["total"] if sys.argv[2] == "total" else int(sys.argv[2])
passed = sum(e.get("passed") is True or e.get("pass") is True or str(e.get("status")).lower() == "pass" for e in entries)
broken = meta.get("aborted") or meta.get("failure") or meta.get("exitCode")
print(f"    {passed}/{count}")
sys.exit(0 if count > 0 and passed == len(entries) == count and not broken else 1)
PY
}

sw_vers | tr '\n' ' '; echo; xcodebuild -version | tr '\n' ' '; echo
echo "Revision files: $(find Sources Tests -name '*.swift' | sort | xargs shasum | shasum | cut -c1-12)"

if wants unit smoke all; then
    check unit swift test
    grep -E 'Executed [0-9]+ tests' "$OUT/unit.log" | tail -1 || true
fi
if wants unit; then exit "$FAILED"; fi

if wants all; then
    check stand-self-test bash "$STAND/run.sh" --self-test
    check guards-self-test bash "$STAND/run-editor-guards.sh" --self-test
    check build-path bash scripts/test-build-path.sh
    check package bash scripts/test-package-release.sh
fi
if wants all; then
    # The release build is what users get, so the full set runs exactly that binary.
    check build bash scripts/build-universal.sh "$PWD/ReTyper-universal"
    tail -1 "$OUT/build.log"
    [[ $FAILED -eq 0 ]] || exit 1
    mkdir -p ReTyper.app/Contents/MacOS
    cp ReTyper-universal ReTyper.app/Contents/MacOS/ReTyper
    codesign --force --sign - ReTyper.app
else
    check build bash build.sh
fi
codesign --verify --deep --strict --all-architectures ReTyper.app || exit 1
shasum -a 256 ReTyper.app/Contents/MacOS/ReTyper > "$OUT/binary.sha256"

if pgrep -x ReTyper > /dev/null; then echo "Another ReTyper is running in the guest" >&2; exit 2; fi
"$PWD/ReTyper.app/Contents/MacOS/ReTyper" < /dev/null > "$OUT/process.log" 2>&1 &
APP_PID=$!
sleep 2
kill -0 "$APP_PID" 2>/dev/null || { echo "ReTyper did not start" >&2; tail -5 "$OUT/process.log"; exit 1; }

if wants smoke; then check_report smoke total bash "$STAND/run.sh" --copy-race --secure-input "$OUT/smoke"; fi
if wants native all; then
    check_report native total bash "$STAND/run.sh" "$OUT/native"
    for flags in "--recipient" "--rapid" "--rapid --copy-race" "--copy-race" "--secure-input" "--secure-field"; do
        name="$(tr -d ' ' <<< "${flags#--}")"
        # shellcheck disable=SC2086
        check_report "$name" total "$BUILD/stand-driver" --stand "$BUILD/ReTyperStand.app" $flags --out "$OUT/$name"
    done
fi
if wants terminal all; then
    check_report terminal 23 bash "$STAND/run.sh" --terminal --repeat 1 --out "$OUT/terminal"
fi

if wants editor all; then
    CODE_APP="$HOME/Applications/Visual Studio Code.app"
    test -d "$CODE_APP" || { echo "Visual Studio Code is not installed in ~/Applications" >&2; exit 2; }
    if pgrep -x TextEdit > /dev/null; then echo "TextEdit is already running in the guest" >&2; exit 2; fi
    PROFILE="$PWD/profile" FILES="$PWD/fixtures"
    mkdir -p "$PROFILE/User" "$PWD/extensions" "$FILES"
    # Without the trust setting the terminal panel opens a dialog instead of a terminal.
    cat > "$PROFILE/User/settings.json" <<'JSON'
{"editor.accessibilitySupport": "auto", "window.restoreWindows": "none", "telemetry.telemetryLevel": "off",
 "update.mode": "none", "workbench.startupEditor": "none", "security.workspace.trust.enabled": false}
JSON
    printf 'sample' > "$FILES/repro.txt"
    printf 'untouched' > "$FILES/native-probe.txt"
    printf 'untouched-target\n' > "$FILES/window-target.txt"
    open_editor() {
        "$CODE_APP/Contents/Resources/app/bin/code" --user-data-dir="$PROFILE" --extensions-dir="$PWD/extensions" \
            --disable-extensions --skip-welcome --skip-release-notes --new-window "$1" < /dev/null > /dev/null 2>&1
    }
    open_editor "$FILES/repro.txt"
    # Other editor instances, for example restored after login, use another profile and are ignored.
    for _ in {1..60}; do
        EDITOR_PID="$(ps -axww -o pid=,command= | awk -v app="$CODE_APP/Contents/MacOS/" -v profile=" --user-data-dir=$PROFILE " '
            { pid = $1; sub(/^[[:space:]]*[0-9]+[[:space:]]+/, ""); if (index($0, app) == 1 && index($0 " ", profile)) print pid }')"
        [[ "$EDITOR_PID" =~ ^[0-9]+$ ]] && break
        EDITOR_PID=""; sleep 0.5
    done
    [[ -n "$EDITOR_PID" ]] || { echo "No single editor process with this run's profile" >&2; exit 2; }
    echo "Editor process $EDITOR_PID, all: $(pgrep -f "$CODE_APP/Contents/MacOS/" | tr '\n' ' ')"
    sleep 5
    check_report editor 9 bash "$STAND/run-editor-recovery.sh" "$EDITOR_PID" "$FILES/repro.txt" "$OUT/editor" 1

    open -g -F -a TextEdit "$FILES/native-probe.txt"
    for _ in {1..20}; do TEXT_PID="$(pgrep -x TextEdit || true)"; [[ -n "$TEXT_PID" ]] && break; sleep 0.5; done
    sleep 1
    guards() { local name="$1"; shift; bash "$STAND/run-editor-guards.sh" "$EDITOR_PID" "$FILES/repro.txt" "$OUT/$name" "$TEXT_PID" "$FILES/native-probe.txt" "$@"; }
    check_report guards 8 guards guards
    open_editor "$FILES/window-target.txt"
    sleep 4
    check_report guards-window 2 guards guards-window --window-only
fi

# ReTyper must log metadata only.
if grep -qE 'ghbdtn|привет' "$HOME/Library/Caches/com.retyper.app/retyper.log"; then echo "FAIL log contains test text"; FAILED=1; else echo "PASS log has no test text"; fi
exit "$FAILED"
