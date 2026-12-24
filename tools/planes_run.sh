#!/bin/bash
# Planes seat: every way the game is started for the planes checks, each start through the fair queue
# (/e/rg-wt/gslot.sh). Usage, from the seat:  bash tools/planes_run.sh <what>
#   import        one short import (new scripts / models)
#   unit          unit tests
#   check [type]  flight check numbers (headless)        -> logs/planes_check.out
#   tour [type]   picture tour (window)                   -> shots/full/planes_*.png, logs/planes_tour.out
#   duo 1|2|3     two-PC runs: 1 = friend rides along, then watches; 2 = friend flies, host watches; 3 = late joiner
#   flow          the project's two-player flow test on port+1
cd "$(dirname "$0")/.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh planes"
PORT=24624
mkdir -p logs shots/full
errs() { grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" "$1" | grep -v "godotsteam\|GDExtension\|Error loading extension\|leaked at exit\|still in use at exit\|PagedAllocator" | sort | uniq -c | sort -rn | head -12; }
wait_line() { # file, text, seconds
  local n=0
  while ! grep -q "$2" "$1" 2>/dev/null; do sleep 2; n=$((n + 2)); [ $n -ge "$3" ] && return 1; done
  return 0
}
case "$1" in
  import)
    $Q "$G" --headless --path . --import < /dev/null > logs/planes_import.out 2>&1
    errs logs/planes_import.out ;;
  unit)
    $Q "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/planes_unit.out 2>&1
    grep -E "FAIL|TESTS|checks," logs/planes_unit.out | head -20; errs logs/planes_unit.out ;;
  check)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave --yard --shot "ext_planes_check${2:+_$2}" $3 $4 --quit-after-sec 900 < /dev/null > logs/planes_check.out 2>&1
    errs logs/planes_check.out; grep "planecheck" logs/planes_check.out ;;
  validate)
    # one slot: a short import (new models and scripts), then the unit tests; leaves logs/planes_ok or logs/planes_bad
    rm -f logs/planes_ok logs/planes_bad
    $Q bash -c "\"$G\" --headless --path . --import < /dev/null > logs/planes_import.out 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/planes_unit.out 2>&1"
    if grep -q 'TESTS PASSED' logs/planes_unit.out && ! grep -q 'SCRIPT ERROR' logs/planes_unit.out; then : > logs/planes_ok; else : > logs/planes_bad; fi
    grep -E "FAIL|TESTS|checks," logs/planes_unit.out | head -20; errs logs/planes_import.out; errs logs/planes_unit.out; ls logs/planes_ok logs/planes_bad 2>/dev/null ;;
  unitcheck)
    # one slot: unit tests first (they also show any script error at once), then the flight check
    $Q bash -c "\"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/planes_unit.out 2>&1; if grep -q 'TESTS PASSED' logs/planes_unit.out && ! grep -q 'SCRIPT ERROR' logs/planes_unit.out; then \"$G\" --headless --path . -- --host --port $PORT --new --nosave --yard --shot ext_planes_check --quit-after-sec 900 < /dev/null > logs/planes_check.out 2>&1; else echo 'unit tests failed: no flight check' > logs/planes_check.out; fi"
    grep -E "FAIL|TESTS|checks," logs/planes_unit.out | head -20; errs logs/planes_unit.out; errs logs/planes_check.out; grep "planecheck" logs/planes_check.out ;;
  nwtour)
    $Q "$G" --path . -- --newmap --host --port $PORT --new --nosave --shot "ext_planes${2:+_$2}" --window 20,40,1600,900 --quit-after-sec 600 < /dev/null > logs/planes_nwtour.out 2>&1
    errs logs/planes_nwtour.out; grep "\[planes\]" logs/planes_nwtour.out ;;
  tour)
    $Q "$G" --path . -- --host --port $PORT --new --nosave --shot "ext_planes${2:+_$2}" --window 20,40,1600,900 --quit-after-sec 340 < /dev/null > logs/planes_tour.out 2>&1
    errs logs/planes_tour.out; grep "\[planes\]" logs/planes_tour.out ;;
  duo)
    part="${2:-1}"
    if [ "$part" = "3" ]; then
      # leg 4: the host flies alone, a late joiner comes while the plane is in the air
      $Q "$G" --path . -- --host --port $PORT --new --nosave --name Host --shot ext_planes_host3 --window 20,40,1280,720 --quit-after-sec 345 < /dev/null > logs/planes_duo3_host.out 2>&1 &
      wait_line logs/planes_duo3_host.out "LEG4 START" 1800 || { echo "leg 4 never started"; exit 1; }
      sleep 10
      $Q "$G" --path . -- --join 127.0.0.1:$PORT --nosave --name Late --shot ext_planes_late --window 660,300,1280,720 --quit-after-sec 60 < /dev/null > logs/planes_duo3_late.out 2>&1 &
    else
      # both copies queue up together; the friend's copy waits inside its slot until the host's world stands
      rm -f "logs/planes_duo${part}_host.out" "logs/planes_duo${part}_friend.out"
      $Q "$G" --path . -- --host --port $PORT --new --nosave --name Host --shot "ext_planes_host$part" --netcar --window 20,40,1280,720 --quit-after-sec 720 < /dev/null > "logs/planes_duo${part}_host.out" 2>&1 &
      sleep 3
      $Q bash -c "n=0; until grep -q '\[traffic\]' logs/planes_duo${part}_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 900 ] && exit 1; done; sleep 6; \"$G\" --path . -- --join 127.0.0.1:$PORT --nosave --name Friend --shot ext_planes_friend$part --netcar --window 660,300,1280,720 --quit-after-sec 420 < /dev/null" > "logs/planes_duo${part}_friend.out" 2>&1 &
    fi
    wait
    for f in logs/planes_duo${part}_*.out; do echo "== $f"; errs "$f"; grep -E "\[duo\]|\[netcar\]" "$f"; done ;;
  nwsolo)
    # one slot: import, unit tests, then (only if they pass) the valley flight from Northwind on the new map, headless
    rm -f logs/planes_ok logs/planes_bad
    $Q bash -c "\"$G\" --headless --path . --import < /dev/null > logs/planes_import.out 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/planes_unit.out 2>&1; if grep -q 'TESTS PASSED' logs/planes_unit.out && ! grep -q 'SCRIPT ERROR' logs/planes_unit.out; then \"$G\" --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwsolo --window 20,40,1280,720 --quit-after-sec 600 < /dev/null > logs/planes_nwsolo.out 2>&1; else echo 'unit tests failed: no flight' > logs/planes_nwsolo.out; fi"
    grep -E "FAIL|TESTS|checks," logs/planes_unit.out | head -20; errs logs/planes_import.out; errs logs/planes_unit.out; errs logs/planes_nwsolo.out; grep -E "\[valley\]|\[planes\]|\[yard\] ready|unit tests failed" logs/planes_nwsolo.out ;;
  nwduo)
    # host + friend on the new map, windowed: pictures of the airfield, the friend rides along round the valley
    rm -f logs/planes_nw_host.out logs/planes_nw_friend.out
    $Q "$G" --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost --netcar --window 20,40,1280,720 --quit-after-sec 900 < /dev/null > logs/planes_nw_host.out 2>&1 &
    sleep 3
    $Q bash -c "n=0; until grep -q 'hosting (enet)' logs/planes_nw_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; sleep 8; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Friend --shot ext_planes_nwfriend --netcar --window 660,300,1280,720 --quit-after-sec 840 < /dev/null" > logs/planes_nw_friend.out 2>&1 &
    wait
    for f in logs/planes_nw_host.out logs/planes_nw_friend.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[netcar\]|\[planes\]" "$f"; done ;;
  nwduo2)
    # host + friend on the new map: the host's picture tour of every aircraft, then the friend flies Juno's lesson
    # while the host watches from the apron (pictures)
    rm -f logs/planes_nw2_host.out logs/planes_nw2_friend.out
    # (the host's slot first imports and runs the unit tests: the friend only starts once the host is hosting)
    $Q bash -c "\"$G\" --headless --path . --import < /dev/null > logs/planes_import.out 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/planes_unit.out 2>&1; if grep -q 'TESTS PASSED' logs/planes_unit.out && ! grep -q 'SCRIPT ERROR' logs/planes_unit.out; then \"$G\" --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost2 --netcar --window 20,40,1280,720 --quit-after-sec 1200 < /dev/null; else echo 'unit tests failed: hosting (enet) never - stop'; fi" > logs/planes_nw2_host.out 2>&1 &
    sleep 3
    $Q bash -c "n=0; until grep -q 'hosting (enet)' logs/planes_nw2_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; sleep 8; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Friend --shot ext_planes_nwfriend2 --netcar --window 660,300,1280,720 --quit-after-sec 1140 < /dev/null" > logs/planes_nw2_friend.out 2>&1 &
    wait
    for f in logs/planes_nw2_host.out logs/planes_nw2_friend.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[netcar\]|\[duo\]" "$f"; done ;;
  nwlate)
    # the host flies the valley alone (headless); a late joiner comes while the plane is in the air (window, pictures)
    rm -f logs/planes_nw3_host.out logs/planes_nw3_late.out logs/planes_flow_host.out logs/planes_flow_client.out
    $Q "$G" --headless --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost3 --quit-after-sec 600 < /dev/null > logs/planes_nw3_host.out 2>&1 &
    sleep 3
    $Q bash -c "n=0; until grep -q 'LATE LEG START' logs/planes_nw3_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; sleep 40; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Late --shot ext_planes_nwlate --window 660,300,1280,720 --quit-after-sec 200 < /dev/null" > logs/planes_nw3_late.out 2>&1 &
    wait
    for f in logs/planes_nw3_host.out logs/planes_nw3_late.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[duo\]" "$f"; done ;;
  nwverify)
    # two slots: host = import, then (window) the valley flight alone with the new map's audit after it;
    # friend = a late joiner while the plane is in the air
    rm -f logs/planes_nw3_host.out logs/planes_nw3_late.out
    $Q bash -c "\"$G\" --headless --path . --import < /dev/null > logs/planes_import.out 2>&1; \"$G\" --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost3 --window 20,40,1280,720 --quit-after-sec 700 < /dev/null > logs/planes_nw3_host.out 2>&1" &
    sleep 3
    $Q bash -c "n=0; until grep -q 'LATE LEG START' logs/planes_nw3_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1800 ] && exit 1; done; sleep 40; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Late --shot ext_planes_nwlate --window 660,300,1280,720 --quit-after-sec 200 < /dev/null > logs/planes_nw3_late.out 2>&1" &
    wait
    for f in logs/planes_nw3_host.out logs/planes_nw3_late.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[duo\]" "$f"; done
    grep -E "\[mapaudit\] +airport|mapaudit\].*airport" logs/planes_nw3_host.out | head -5 ;;
  nwlesson)
    # host + friend on the new map: the friend flies Juno's lesson, the host watches from the apron (no tour)
    rm -f logs/planes_nw2_host.out logs/planes_nw2_friend.out
    rm -f logs/planes_nw3_host.out logs/planes_nw3_late.out logs/planes_flow_host.out logs/planes_flow_client.out
    $Q bash -c "\"$G\" --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost4 --netcar --window 20,40,1280,720 --quit-after-sec 700 < /dev/null > logs/planes_nw2_host.out 2>&1; \"$G\" --headless --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost3 --quit-after-sec 600 < /dev/null > logs/planes_nw3_host.out 2>&1; echo FLOWHOST START > logs/planes_flow_host.out; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null >> logs/planes_flow_host.out 2>&1" &
    sleep 3
    $Q bash -c "n=0; until grep -q 'hosting (enet)' logs/planes_nw2_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; sleep 8; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Friend --shot ext_planes_nwfriend2 --netcar --window 660,300,1280,720 --quit-after-sec 640 < /dev/null > logs/planes_nw2_friend.out 2>&1; n=0; until grep -q 'LATE LEG START' logs/planes_nw3_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; sleep 40; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Late --shot ext_planes_nwlate --window 660,300,1280,720 --quit-after-sec 200 < /dev/null > logs/planes_nw3_late.out 2>&1; n=0; until grep -q 'hosting (enet)' logs/planes_flow_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1800 ] && exit 1; done; sleep 12; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/planes_flow_client.out 2>&1" &
    wait
    for f in logs/planes_nw2_host.out logs/planes_nw2_friend.out logs/planes_nw3_host.out logs/planes_nw3_late.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[netcar\]|\[duo\]" "$f"; done
    echo "== flow (today's map)"; grep -E "\[flow\] (DONE|FAIL)" logs/planes_flow_client.out | tail -8; errs logs/planes_flow_client.out; errs logs/planes_flow_host.out ;;
  nwrest)
    # two slots: host = Firefly flight check (yard, headless), the late-joiner flight, the --newmap flow host;
    # friend = the late joiner (window, pictures), then the --newmap flow client
    rm -f logs/planes_nw3_host.out logs/planes_nw3_late.out logs/planes_flow_host.out logs/planes_flow_client.out logs/planes_check_ff.out
    $Q bash -c "\"$G\" --headless --path . -- --host --port $PORT --new --nosave --yard --shot ext_planes_check_firefly --quit-after-sec 600 < /dev/null > logs/planes_check_ff.out 2>&1; \"$G\" --headless --path . -- --newmap --host --port $PORT --new --nosave --name Host --shot ext_planes_nwhost3 --quit-after-sec 600 < /dev/null > logs/planes_nw3_host.out 2>&1; echo FLOWHOST START > logs/planes_flow_host.out; \"$G\" --headless --path . -- --newmap --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null >> logs/planes_flow_host.out 2>&1" &
    sleep 3
    $Q bash -c "n=0; until grep -q 'LATE LEG START' logs/planes_nw3_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && break; done; sleep 40; \"$G\" --path . -- --newmap --join 127.0.0.1:$PORT --nosave --name Late --shot ext_planes_nwlate --window 660,300,1280,720 --quit-after-sec 200 < /dev/null > logs/planes_nw3_late.out 2>&1; n=0; until grep -q 'FLOWHOST START' logs/planes_flow_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; done; until grep -q 'hosting (enet)' logs/planes_flow_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1800 ] && exit 1; done; sleep 12; \"$G\" --headless --path . -- --newmap --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/planes_flow_client.out 2>&1" &
    wait
    echo "== firefly check"; errs logs/planes_check_ff.out; grep "planecheck" logs/planes_check_ff.out | grep -E "firefly|DONE"
    for f in logs/planes_nw3_host.out logs/planes_nw3_late.out; do echo "== $f"; errs "$f"; grep -E "\[valley\]|\[duo\]" "$f"; done
    echo "== flow"; grep -E "\[flow\] (DONE|FAIL)" logs/planes_flow_client.out | tail -8; errs logs/planes_flow_client.out; errs logs/planes_flow_host.out ;;
  flow)
    # both copies queue up together. With "after-validate" the host first waits (inside its slot) for the result of
    # a validate run queued just ahead of it and gives the slot back at once if that failed.
    rm -f logs/planes_flow_host.out logs/planes_flow_client.out
    pre="true"
    [ "$2" = "after-validate" ] && pre="n=0; until [ -e logs/planes_ok ] || [ -e logs/planes_bad ]; do sleep 2; n=\$((n + 2)); [ \$n -ge 900 ] && exit 1; done; [ -e logs/planes_ok ] || exit 1"
    $Q bash -c "$pre; echo FLOWHOST START; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null" > logs/planes_flow_host.out 2>&1 &
    sleep 3
    $Q bash -c "n=0; until grep -q 'FLOWHOST START' logs/planes_flow_host.out 2>/dev/null; do sleep 2; n=\$((n + 2)); [ \$n -ge 1500 ] && exit 1; [ -e logs/planes_bad ] && exit 1; done; sleep 12; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null" > logs/planes_flow_client.out 2>&1 &
    wait
    grep -E "\[flow\] (DONE|FAIL)" logs/planes_flow_client.out | tail -8; errs logs/planes_flow_client.out; errs logs/planes_flow_host.out ;;
  *) echo "usage: bash tools/planes_run.sh import|unit|check [type]|tour [type]|duo 1|2|flow" ;;
esac
