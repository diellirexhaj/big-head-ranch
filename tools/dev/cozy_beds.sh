#!/bin/bash
# Cozy seat: unit tests (exit code = segfault check), then beds bought, placed anywhere and slept in by two players.
cd "$(dirname "$0")/../.."
mkdir -p logs
rm -f logs/cozy_beds_host.log logs/cozy_beds_friend.log logs/beds_unit_exit.txt
bash /e/rg-wt/gslot.sh interiors bash tools/dev/cozy_beds_host.sh < /dev/null &
HP=$!
sleep 2
bash /e/rg-wt/gslot.sh interiors bash tools/dev/cozy_beds_friend.sh < /dev/null
wait $HP
cat logs/beds_unit_exit.txt
echo "== host"; grep -E "\[cozy\]|SCRIPT ERROR|Parse Error" logs/cozy_beds_host.log | head -40
echo "== friend"; grep -E "\[cozy\]|SCRIPT ERROR|Parse Error" logs/cozy_beds_friend.log | head -30
