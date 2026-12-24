#!/bin/bash
# Social seat: error grep and results of a two-PC check's logs.  usage: tools/social_grep.sh <name>
cd "/c/rg-wt/social" || exit 1
for who in host friend; do
  f="logs/${1}_${who}.log"
  [ -f "$f" ] || continue
  echo "== $who: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "$f") script errors, $(grep -c 'ERROR' "$f") ERROR lines"
  grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR:" "$f" | sort | uniq -c | sort -rn | head -12
  grep -E "^\[box\]|^\[orders\]|^\[flow\]|FAIL|DONE" "$f" | head -60
done
