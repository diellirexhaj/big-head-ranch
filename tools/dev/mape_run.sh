#!/bin/bash
# Runs one of the traffic tours of the new map through the queue (gslot), log into logs/mape_<what>.log.
#   bash tools/dev/mape_run.sh pics|soak|bench|tests|unit
cd "/e/rg-wt/mape" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
what="$1"
log="logs/mape_$what.log"
case "$what" in
  pics)  bash /e/rg-wt/gslot.sh mape "$G" --path . -- --host --port 24644 --new --nosave --newmap --shot mape_pics --window 0,0,1600,900 --quit-after-sec 300 < /dev/null > "$log" 2>&1 ;;
  soak)  bash /e/rg-wt/gslot.sh mape "$G" --headless --path . -- --host --port 24644 --new --nosave --newmap --shot mape_soak --quit-after-sec 600 < /dev/null > "$log" 2>&1 ;;
  bench) bash /e/rg-wt/gslot.sh mape "$G" --path . -- --host --port 24644 --new --nosave --newmap --shot mape_bench --window 0,0,1280,720 --quit-after-sec 200 < /dev/null > "$log" 2>&1 ;;
  picsbench) bash /e/rg-wt/gslot.sh mape bash -c "'$G' --path . -- --host --port 24644 --new --nosave --newmap --shot mape_pics --window 0,0,1600,900 --quit-after-sec 300 < /dev/null > logs/mape_pics.log 2>&1; '$G' --path . -- --host --port 24644 --new --nosave --newmap --shot mape_bench --window 0,0,1280,720 --quit-after-sec 200 < /dev/null > logs/mape_bench.log 2>&1" > "$log" 2>&1
         grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/mape_pics.log logs/mape_bench.log | head -8 ;;
  soaktests) bash /e/rg-wt/gslot.sh mape bash -c "'$G' --headless --path . res://tools/dev/mape_tests.tscn < /dev/null > logs/mape_tests.log 2>&1; '$G' --headless --path . -- --host --port 24644 --new --nosave --newmap --shot mape_soak --quit-after-sec 600 < /dev/null > logs/mape_soak.log 2>&1" > "$log" 2>&1
         grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/mape_tests.log logs/mape_soak.log | head -8 ;;
  tests) bash /e/rg-wt/gslot.sh mape "$G" --headless --path . res://tools/dev/mape_tests.tscn < /dev/null > "$log" 2>&1 ;;
  unit)  bash /e/rg-wt/gslot.sh mape "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > "$log" 2>&1 ;;
esac
echo "[mape_run] $what finished $(date +%H:%M)"
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" "$log" | head -8
