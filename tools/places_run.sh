#!/bin/bash
# Places seat checks, each through the queue. usage: bash tools/places_run.sh unit|test|tour|flow [extra args]
cd "/c/rg-wt/places" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
what="$1"; shift
case "$what" in
  unit)
    bash /e/rg-wt/gslot.sh places "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
    grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -20 ;;
  test)
    bash /e/rg-wt/gslot.sh places "$G" --headless --path . -- --host --port 24671 --new --nosave --newmap --shot ext_places_test --quit-after-sec 240 "$@" < /dev/null > logs/test.log 2>&1
    grep -E "\[places\]|\[planworld\]" logs/test.log | head -20 ;;
  tour)
    bash /e/rg-wt/gslot.sh places bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import3.log 2>&1; \"$G\" --path . -- --host --port 24671 --new --nosave --newmap --window 0,0,1280,720 --shot ext_places --quit-after-sec 330 $* < /dev/null; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1" > logs/tour.log 2>&1
    grep -E "\[places\]|\[shot\]" logs/tour.log | head -60 ;;
  tourplain)
    bash /e/rg-wt/gslot.sh places "$G" --path . -- --host --port 24671 --new --nosave --newmap --window 0,0,1280,720 --shot ext_places --quit-after-sec 330 "$@" < /dev/null > logs/tour.log 2>&1
    grep -E "\[places\]|\[shot\]" logs/tour.log | head -60 ;;
esac
grep -E "SCRIPT ERROR|Parse Error|Failed to load|^ERROR|ERROR:" logs/${what}.log | grep -v "^\s*$" | sort | uniq -c | sort -rn | head -25
