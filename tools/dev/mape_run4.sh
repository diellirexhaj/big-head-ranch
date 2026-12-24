#!/bin/bash
# One queue slot, several runs in a row (seat on the SSD: each start is quick). Logs in logs/mape_*.log.
#   bash tools/dev/mape_run3.sh "import tests soak"     (any of: import tests soak pics bench unit)
cd "/e/rg-wt/mape" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P=24644
cmds=""
for w in $1; do
  case "$w" in
    import) c="'$G' --headless --path . --import" ;;
    tests)  c="'$G' --headless --path . res://tools/dev/mape_tests.tscn" ;;
    soak)   c="'$G' --headless --path . -- --host --port $P --new --nosave --newmap --shot mape_soak --quit-after-sec 600" ;;
    pics)   c="'$G' --path . -- --host --port $P --new --nosave --newmap --shot mape_pics --window 0,0,1600,900 --quit-after-sec 300" ;;
    bench)  c="'$G' --path . -- --host --port $P --new --nosave --newmap --shot mape_bench --window 0,0,1280,720 --quit-after-sec 220" ;;
    unit)   c="'$G' --headless --path . res://tests/test_runner.tscn" ;;
    waitimport) c="until [ logs/mape_tests.log -nt logs/.queued_marker ]; do sleep 2; done" ;;   # (another slot of mine imports first)
    *) continue ;;
  esac
  if [ "$w" = "waitimport" ]; then cmds="$cmds $c;"; continue; fi
  cmds="$cmds $c < /dev/null > logs/mape_$w.log 2>&1; echo \"[mape_run3] $w done \$(date +%H:%M)\";"
done
bash /e/rg-wt/gslot.sh mape bash -c "$cmds"
for w in $1; do
  echo "== $w"; grep -E "SCRIPT ERROR|Parse Error|Failed to load" "logs/mape_$w.log" | head -5
done
