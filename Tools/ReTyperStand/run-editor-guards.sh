#!/bin/bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
if [[ "${1:-}" != "--self-test" && $# -lt 5 ]]; then
    echo 'Usage: bash Tools/ReTyperStand/run-editor-guards.sh CODE_PID /absolute/test/repro.txt /absolute/output TEXTEDIT_PID /absolute/native-probe.txt [--window-only | --secure-only] [--scenario=NAME]' >&2
    echo '       bash Tools/ReTyperStand/run-editor-guards.sh --self-test' >&2
    exit 2
fi
mkdir -p "$DIR/build"
swiftc -O "$DIR/EditorRecoveryGuards.swift" -o "$DIR/build/editor-recovery-guards"
"$DIR/build/editor-recovery-guards" "$@"
