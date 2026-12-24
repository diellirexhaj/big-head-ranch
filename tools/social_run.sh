#!/bin/bash
# Social seat helper: run one Godot command through the queue with a log, then grep the log for errors.
# usage: tools/social_run.sh <log name> <godot args...>
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
name="$1"; shift
mkdir -p logs
bash /e/rg-wt/gslot.sh social "$G" "$@" < /dev/null > "logs/$name.log" 2>&1
echo "== $name: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "logs/$name.log") script errors, $(grep -c 'ERROR' "logs/$name.log") ERROR lines"
grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR:" "logs/$name.log" | sort | uniq -c | sort -rn | head -20
grep -E "^\[box\]|^\[orders\]|TESTS|FAIL|DONE" "logs/$name.log" | head -60
