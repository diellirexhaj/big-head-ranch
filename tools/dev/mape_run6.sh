#!/bin/bash
# One queue slot, several runs in a row (seat on the SSD). Logs in logs/mape_<step>.log.
#   bash tools/dev/mape_run6.sh PORT "import tests soak pics bench unit"   ("waitimport" waits for my other slot's import)
cd "/e/rg-wt/mape" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P="$1"
cmds=""
for w in $2; do
  case "$w" in
    import) c="'$G' --headless --path . --import < /dev/null > logs/mape_import.log 2>&1; touch logs/.import_done" ;;
    waitimport) c="until [ logs/.import_done -nt logs/.queued_marker ]; do sleep 2; done" ;;
    tests)  c="'$G' --headless --path . res://tools/dev/mape_tests.tscn < /dev/null > logs/mape_tests.log 2>&1" ;;
    soak)   c="'$G' --headless --path . -- --host --port $P --new --nosave --newmap --shot mape_soak --quit-after-sec 600 < /dev/null > logs/mape_soak.log 2>&1" ;;
    pics)   c="'$G' --path . -- --host --port $P --new --nosave --newmap --shot mape_pics --window 0,0,1600,900 --quit-after-sec 300 < /dev/null > logs/mape_pics.log 2>&1" ;;
    bench)  c="'$G' --path . -- --host --port $P --new --nosave --newmap --shot mape_bench --window 0,0,1280,720 --quit-after-sec 220 < /dev/null > logs/mape_bench.log 2>&1" ;;
    unit)   c="'$G' --headless --path . res://tests/test_runner.tscn < /dev/null > logs/mape_unit.log 2>&1" ;;
    *) continue ;;
  esac
  cmds="$cmds $c; echo \"[mape_run] $w done \$(date +%H:%M)\";"
done
bash /e/rg-wt/gslot.sh mape bash -c "$cmds"
exit 0
