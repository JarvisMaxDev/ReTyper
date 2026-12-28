#!/bin/bash
# run-el.sh <ReTyper.app> <stand dir> <tag>: starts Electron through LaunchServices; Option taps are sent
# from here, because a child of Electron has no Accessibility permission.
cd /Users/admin/retyper-lab/rt4/el
go=$PWD/$3.go; out=$PWD/$3.txt; rm -f "$go" "$out"
"../$1/Contents/MacOS/ReTyper" </dev/null >/dev/null 2>"$3.log" & a=$!; disown; sleep 1.5
/usr/bin/open -n --env OUT="$out" --env GO="$go" x/Electron.app --args "$PWD/$2"
end=$((SECONDS+100)); shown=
while [ ! -s "$out" ] && [ $SECONDS -lt $end ]; do
  if [ -e "$go" ]; then
    [ -z "$shown" ] && { shown=1; swift -e 'import Cocoa; for a in NSWorkspace.shared.runningApplications where a.localizedName == "Electron" { print("launchDate", a.launchDate as Any) }' & }
    ./opt; rm -f "$go"; fi
  sleep 0.05; done
sleep 0.5; kill $a; echo "== $1: $(grep -c ^PASS "$out") pass, $(grep -c ^FAIL "$out") fail"; grep -v ^PASS "$out"
