#!/bin/bash
set -euo pipefail

# Isolated build-path regression: a successful build must not select a stale conventional path.
project="$(cd "$(dirname "$0")/.." && pwd)"
root="$(mktemp -d "${TMPDIR:-/tmp}/retyper-build-path.XXXXXX")"
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/project/.build/debug" "$root/project/scripts" "$root/project/ReTyper.app/Contents" "$root/bin" "$root/output with spaces"
cp "$project/build.sh" "$root/project/build.sh"
cp "$project/scripts/build-binary.sh" "$root/project/scripts/"
cp "$project/ReTyper.app/Contents/Info.plist" "$root/project/ReTyper.app/Contents/"
printf 'stale\n' > "$root/project/.build/debug/ReTyper"
cat > "$root/bin/swift" <<'SH'
#!/bin/bash
set -eu
if [[ "$*" == *" --show-bin-path" ]]; then
    # The path belongs to the engine, configuration and architecture that were just built.
    [[ "$*" == "$(cat "$TEST_ARGS") --show-bin-path" ]] || exit 91
    printf '%s\n' "$TEST_OUTPUT"
elif printf '%s\n' "$*" > "$TEST_ARGS"; [[ "${TEST_FAIL:-0}" == 1 ]]; then
    exit 92
elif [[ "${TEST_MISSING:-0}" != 1 ]]; then
    printf 'fresh\n' > "$TEST_OUTPUT/ReTyper"
    chmod +x "$TEST_OUTPUT/ReTyper"
fi
SH
cat > "$root/bin/codesign" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$root/bin/swift" "$root/bin/codesign"
export PATH="$root/bin:$PATH" TEST_OUTPUT="$root/output with spaces" TEST_ARGS="$root/build arguments"
bash "$root/project/build.sh" >/dev/null
cmp "$TEST_OUTPUT/ReTyper" "$root/project/ReTyper.app/Contents/MacOS/ReTyper"
[[ "$(cat "$root/project/ReTyper.app/Contents/MacOS/ReTyper")" == fresh ]]
printf 'PASS: resolved output is packaged instead of stale .build/debug\n'
[[ "$(cat "$TEST_ARGS")" == *"-c debug"* && "$(cat "$TEST_ARGS")" != *--build-system* ]]
RETYPER_BUILD_SYSTEM=other bash "$root/project/scripts/build-binary.sh" release arm64 > /dev/null
[[ "$(cat "$TEST_ARGS")" == *"-c release --build-system other --arch arm64 --scratch-path .build/release-arm64"* ]]
printf 'PASS: the path is asked with the arguments of the build\n'
if TEST_FAIL=1 bash "$root/project/build.sh" >/dev/null 2>&1; then
    echo 'FAIL: ignored build failure' >&2; exit 1
fi
printf 'PASS: failed build cannot package cached output\n'
rm "$TEST_OUTPUT/ReTyper"
if TEST_MISSING=1 bash "$root/project/build.sh" >/dev/null 2>&1; then
    echo 'FAIL: accepted missing executable' >&2; exit 1
fi
[[ "$(cat "$root/project/ReTyper.app/Contents/MacOS/ReTyper")" == fresh ]]
printf 'PASS: missing output preserves the installed bundle\n'
