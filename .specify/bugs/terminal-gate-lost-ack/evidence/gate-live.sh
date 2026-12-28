# usage: gate-live.sh <ReTyper.app> <delays...>; run from the guest run directory
v=$1; shift; swiftc -O gate-live.swift -o gate-live 2>&1 | grep error:
printf '#!/bin/zsh -f\necho $$ > %q\nexec cat >/dev/null\n' "$PWD/cat.pid" > gate-lab.command; chmod +x gate-lab.command; printf 'x' > other.txt
pgrep -x TextEdit && { echo "TextEdit already running"; exit 3; }
open -g -a TextEdit other.txt; open -a Terminal gate-lab.command; sleep 3
for d in "$@"; do $v/Contents/MacOS/ReTyper </dev/null >/dev/null 2>&1 & a=$!; disown; sleep 1.2
./gate-live $d | grep -v RESULT; kill $a; sleep 0.3; done; pkill -x TextEdit; kill $(cat cat.pid); rm -f cat.pid; sleep 0.7; ./gate-live close
