#!/bin/bash
# Runs the project's checks inside a dedicated Tart virtual machine; see VM.md.
#
#   bash Tools/ReTyperStand/run-in-vm.sh [unit|smoke|native|terminal|editor|all] [output-directory]
#
# RETYPER_VM names the machine (default retyper-tests). It must be stopped: a running one belongs
# to somebody else and is never taken over. Only the machine started here is shut down.
# Exit code: 0 all checks passed, 1 a check failed, 2 the run could not be prepared or collected.
set -euo pipefail

VM="${RETYPER_VM:-retyper-tests}"
MODE="${1:-all}"
case "$MODE" in
    unit|smoke|native|terminal|editor|all) ;;
    *) echo "Usage: bash Tools/ReTyperStand/run-in-vm.sh [unit|smoke|native|terminal|editor|all] [output-directory]" >&2; exit 2 ;;
esac
STAND="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$STAND/../.." && pwd)"
OUT="${2:-$STAND/out/vm-$(date +%Y%m%d-%H%M%S)-$MODE}"
command -v tart >/dev/null || { echo "Tart is not installed: https://tart.run" >&2; exit 2; }
tart list --source local --format json | /usr/bin/python3 -c '
import json, sys
found = [vm for vm in json.load(sys.stdin) if vm["Name"] == sys.argv[1]]
if len(found) != 1: sys.exit("No local virtual machine named " + sys.argv[1])
if found[0]["State"].lower() != "stopped": sys.exit(sys.argv[1] + " is in use; it is never taken over")
' "$VM" || exit 2

# Only these files enter the guest: sources, tests, stand, scripts and the bundle's resources.
cd "$ROOT"
FILES=(Package.swift build.sh Sources/ReTyper/*.swift Tests/ReTyperTests/*.swift
       Tools/ReTyperStand/*.sh Tools/ReTyperStand/*.swift scripts/*.sh
       ReTyper.app/Contents/Info.plist ReTyper.app/Contents/Resources/AppIcon.icns)
for file in "${FILES[@]}"; do
    test -f "$file" && test ! -L "$file" || { echo "Not a regular file: $file" >&2; exit 2; }
done

mkdir -p "$OUT/reports"
OUT="$(cd "$OUT" && pwd)"
RUN="run-$(date +%Y%m%d-%H%M%S)-$$"
echo "Results: $OUT"

# No shared folders, clipboard, audio or window: the host desktop is not touched.
tart run "$VM" --no-graphics --no-clipboard --no-audio --no-usb-accessories --net-host > "$OUT/boot.log" 2>&1 &
VM_PID=$!
PREPARED=""
finish() {
    local rc=$?
    trap - EXIT INT TERM
    if kill -0 "$VM_PID" 2>/dev/null; then
        if [[ -n "$PREPARED" ]]; then
            if tart exec "$VM" /bin/bash -c 'cd "$HOME/retyper-lab/$1/reports" && tar -cf - .' bash "$RUN" > "$OUT/reports.tar" \
                && /usr/bin/tar -xf "$OUT/reports.tar" -C "$OUT/reports" && [[ -n "$(ls -A "$OUT/reports")" ]]; then
                /bin/rm -f -- "$OUT/reports.tar"
                # The reports are here now; remove this run's directory from the guest.
                tart exec "$VM" /bin/bash -ec '
                    [[ "$1" =~ ^run-[0-9]{8}-[0-9]{6}-[0-9]+$ ]]
                    cd "$HOME/retyper-lab"
                    test -d "$1" && test ! -L "$1"
                    /bin/rm -rf -- "./$1"' bash "$RUN" || echo "Guest directory $RUN was not removed" >&2
            else
                echo "Reports were not collected; they remain in the guest: ~/retyper-lab/$RUN/reports" >&2
                [[ $rc -ne 0 ]] || rc=2
            fi
        fi
        tart exec "$VM" /bin/bash -c 'sync; sudo -n /sbin/shutdown -h now' >> "$OUT/boot.log" 2>&1 || true
        for _ in {1..30}; do kill -0 "$VM_PID" 2>/dev/null || break; sleep 1; done
        if kill -0 "$VM_PID" 2>/dev/null; then tart stop "$VM" --timeout 40 >> "$OUT/boot.log" 2>&1 || true; fi
    elif [[ $rc -eq 0 ]]; then rc=2; fi
    wait "$VM_PID" 2>/dev/null || true
    if [[ $rc -eq 0 ]]; then echo "PASSED $MODE — $OUT"; else echo "NOT PASSED $MODE (code $rc) — $OUT"; fi
    exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

sleep 2
tart ip "$VM" --resolver agent --wait 120 > /dev/null || { cat "$OUT/boot.log" >&2; exit 2; }
kill -0 "$VM_PID" 2>/dev/null || { cat "$OUT/boot.log" >&2; exit 2; }
tart exec "$VM" /bin/bash -ec '
    [[ "$(sysctl -n hw.model)" == VirtualMac* ]]
    test ! -d "/Volumes/My Shared Files"
    test ! -e "$HOME/retyper-lab/$1"
    mkdir -p "$HOME/retyper-lab/$1/reports"' bash "$RUN" || { echo "The guest is not usable for tests" >&2; exit 2; }
PREPARED=1
COPYFILE_DISABLE=1 /usr/bin/tar -cf - "${FILES[@]}" \
    | tart exec -i "$VM" /bin/bash -c '/usr/bin/tar -xf - -C "$HOME/retyper-lab/$1"' bash "$RUN"

set +e
tart exec "$VM" /bin/bash -c 'cd "$HOME/retyper-lab/$1" && exec bash Tools/ReTyperStand/vm-guest.sh "$2"' bash "$RUN" "$MODE" 2>&1 | tee "$OUT/run.log"
CODE=${PIPESTATUS[0]}
exit "$CODE"
