#!/bin/bash
# Farm seat (package 4, animals): the checks, each game start through the fair queue (/e/rg-wt/gslot.sh).
#   tools/farm_check.sh import   pick up new scripts
#   tools/farm_check.sh unit     unit tests (logs/unit.log)
#   tools/farm_check.sh hens     one player, real key presses, pictures in shots/full/farm_*.png (logs/hens.log)
#   tools/farm_check.sh save     save, forget, load (logs/save.log)
#   tools/farm_check.sh duo      host + a friend who joins late (logs/duo_host.log, logs/duo_friend.log)
#   tools/farm_check.sh flow     the game's own two-player flow test (logs/flow_host.log, logs/flow_client.log)
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh farm"
PORT=24634
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs shots/full

errs() { for f in "$@"; do echo "== errors in $f: $(grep -c -E "$BAD" "$f")"; grep -E "$BAD" "$f" | sort | uniq -c | head -12; done; }

case "$1" in
  import)
    $Q "$G" --headless --path . --import < /dev/null > logs/import.log 2>&1
    errs logs/import.log ;;
  unit)
    $Q "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
    grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -30; errs logs/unit.log ;;
  hens)
    $Q "$G" --path . -- --host --port $PORT --new --nosave --yard --shot ext_farm_hens --name Rancher --window 0,0,1280,720 --quit-after-sec 600 < /dev/null > logs/hens.log 2>&1
    grep -E "\[farm\] (FAIL|HENS DONE)" logs/hens.log; grep -c "\[farm\] PASS" logs/hens.log; errs logs/hens.log ;;
  big)
    $Q "$G" --path . -- --host --port $PORT --new --nosave --yard --shot ext_farm_big --name Rancher --window 0,0,1280,720 --quit-after-sec 300 < /dev/null > logs/big.log 2>&1
    grep -E "\[farm\] (FAIL|HENS DONE)" logs/big.log; grep -c "\[farm\] PASS" logs/big.log; errs logs/big.log ;;
  all)
    $Q "$G" --path . -- --host --port $PORT --new --nosave --yard --shot ext_farm_big_all --name Rancher --window 0,0,1280,720 --quit-after-sec 600 < /dev/null > logs/all.log 2>&1
    grep -E "\[farm\] (FAIL|HENS DONE)" logs/all.log; grep -c "\[farm\] PASS" logs/all.log; errs logs/all.log ;;
  batch)
    shift
    $Q bash tools/farm_batch.sh "$@" < /dev/null > logs/batch.log 2>&1
    for st in "$@"; do
      case "$st" in
        unit) grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -20; errs logs/unit.log ;;
        *) f=logs/$st.log; grep -E "\[farm\] (FAIL|HENS DONE)" $f; echo "passes: $(grep -c '\[farm\] PASS' $f)"; errs $f ;;
      esac
    done ;;
  save)
    $Q "$G" --headless --path . -- --host --port $((PORT + 1)) --new --nosave --yard --shot ext_farm_hens_save --name Rancher --quit-after-sec 480 < /dev/null > logs/save.log 2>&1
    grep -E "\[farm\] (FAIL|PASS|HENS DONE)" logs/save.log; errs logs/save.log ;;
  duo)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave --yard --shot ext_farm_hens_host --name Host --quit-after-sec 1440 < /dev/null > logs/duo_host.log 2>&1 &
    # the friend starts once the host has its slot and its world (and is a late joiner by design)
    for i in $(seq 1 600); do grep -q "DIGEST A" logs/duo_host.log 2>/dev/null && break; sleep 1; done
    sleep 3
    $Q "$G" --path . -- --join 127.0.0.1:$PORT --nosave --yard --shot ext_farm_hens_friend --name Friend --window 0,0,1280,720 --quit-after-sec 600 < /dev/null > logs/duo_friend.log 2>&1
    sleep 4
    grep -E "\[farm\] (FAIL|HENS DONE)" logs/duo_host.log logs/duo_friend.log
    echo "passes: host $(grep -c '\[farm\] PASS' logs/duo_host.log) friend $(grep -c '\[farm\] PASS' logs/duo_friend.log)"
    a_host=$(grep "DIGEST A " logs/duo_host.log | head -1 | sed 's/.*DIGEST A //')
    a_friend=$(grep "DIGEST A " logs/duo_friend.log | head -1 | sed 's/.*DIGEST A //')
    [ -n "$a_host" ] && [ "$a_host" = "$a_friend" ] && echo "LATE JOIN DIGEST: same on both PCs" || { echo "LATE JOIN DIGEST: DIFFERENT"; echo " host:   $a_host"; echo " friend: $a_friend"; }
    e_friend=$(grep "DIGEST END " logs/duo_friend.log | tail -1 | sed 's/.*DIGEST END //')
    if [ -n "$e_friend" ] && grep -F -q "DIGEST T $e_friend" logs/duo_host.log; then echo "END DIGEST: same on both PCs"; else echo "END DIGEST: DIFFERENT"; echo " friend: $e_friend"; echo " host:   $(grep 'DIGEST T ' logs/duo_host.log | tail -1 | sed 's/.*DIGEST T //')"; fi
    wait
    errs logs/duo_host.log logs/duo_friend.log ;;
  duobig)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave --yard --shot ext_farm_big_host --name Host --quit-after-sec 480 < /dev/null > logs/duob_host.log 2>&1 &
    for i in $(seq 1 900); do grep -q "DIGEST A" logs/duob_host.log 2>/dev/null && break; sleep 1; done
    sleep 3
    $Q "$G" --path . -- --join 127.0.0.1:$PORT --nosave --yard --shot ext_farm_big_friend --name Friend --window 0,0,1280,720 --quit-after-sec 240 < /dev/null > logs/duob_friend.log 2>&1
    sleep 4
    grep -E "\[farm\] (FAIL|HENS DONE)" logs/duob_host.log logs/duob_friend.log
    echo "passes: host $(grep -c '\[farm\] PASS' logs/duob_host.log) friend $(grep -c '\[farm\] PASS' logs/duob_friend.log)"
    a_host=$(grep "DIGEST A " logs/duob_host.log | head -1 | sed 's/.*DIGEST A //')
    a_friend=$(grep "DIGEST A " logs/duob_friend.log | head -1 | sed 's/.*DIGEST A //')
    [ -n "$a_host" ] && [ "$a_host" = "$a_friend" ] && echo "LATE JOIN DIGEST: same on both PCs" || { echo "LATE JOIN DIGEST: DIFFERENT"; echo " host:   $a_host"; echo " friend: $a_friend"; }
    e_friend=$(grep "DIGEST END " logs/duob_friend.log | tail -1 | sed 's/.*DIGEST END //')
    if [ -n "$e_friend" ] && grep -F -q "DIGEST T $e_friend" logs/duob_host.log; then echo "END DIGEST: same on both PCs"; else echo "END DIGEST: DIFFERENT"; echo " friend: $e_friend"; echo " host:   $(grep 'DIGEST T ' logs/duob_host.log | tail -1 | sed 's/.*DIGEST T //')"; fi
    wait
    errs logs/duob_host.log logs/duob_friend.log ;;
  flow)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 330 < /dev/null > logs/flow_host.log 2>&1 &
    for i in $(seq 1 900); do grep -q "\[net\] hosting" logs/flow_host.log 2>/dev/null && break; sleep 1; done
    sleep 3
    $Q "$G" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 300 < /dev/null > logs/flow_client.log 2>&1
    grep -E "\[flow\] (DONE|FAIL)" logs/flow_client.log | tail -12
    wait
    errs logs/flow_host.log logs/flow_client.log ;;
  *)
    echo "usage: tools/farm_check.sh import|unit|hens|big|save|duo|duobig|flow" ;;
esac
