#!/bin/bash
# The story seat's checks. EVERY start of the game goes through the fair queue (/e/rg-wt/gslot.sh).
# usage:  bash tools/story_check.sh unit            unit tests (headless)
#         bash tools/story_check.sh tour [1600|1280] picture tour of chapters 0 to 2 (pictures: shots/full/story_<width>_*.png)
#         bash tools/story_check.sh late            picture tour of chapters 3 to 8 and the ending
#         bash tools/story_check.sh twopc           host (headless) + a friend who joins late (pictures: story_1280_*_friend_*.png)
#         bash tools/story_check.sh flow            today's two-player flow test
cd "/e/rg-wt/story" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24633
BAD="SCRIPT ERROR|ERROR|Parse Error|Failed to load"
mkdir -p logs shots/full
q() { bash "${GSLOT:-/e/rg-wt/gslot.sh}" story "$@"; }   # GSLOT/GSLOT_T: re-queue at a place already held (after a seat move)
case "$1" in
  boot)   # one slot: a short import (new scripts and models), then the unit tests
    q bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import.log 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1"
    echo "import error lines: $(grep -c -E "$BAD" logs/import.log)"; grep -E "$BAD" -A 3 logs/import.log | head -60
    grep -E "TESTS (PASSED|FAILED)|checks|FAIL" logs/unit.log | tail -25
    echo "unit error lines: $(grep -c -E "$BAD" logs/unit.log)"; grep -E "$BAD" -A 2 logs/unit.log | head -60
    ;;
  batch)  # ONE slot: unit tests, then both picture tours (chapters 0-2, then 3-8) in the yard
    q bash -c "until [ -z \"$WAIT_FOR\" ] || grep -q 'error lines' \"$WAIT_FOR\" 2>/dev/null; do sleep 2; done; [ -z \"$IMPORT\" ] || \"$G\" --headless --path . --import < /dev/null > logs/import.log 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1; \"$G\" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --admin-test --shot ext_story --window 0,0,1600,900 --quit-after-sec 360 < /dev/null > logs/tour.log 2>&1; sleep 5; \"$G\" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --shot ext_story_late --window 0,0,1600,900 --quit-after-sec 360 < /dev/null > logs/late.log 2>&1; [ -z \"$MAP\" ] || { sleep 5; \"$G\" --path . -- --host --port $PORT --new --nosave --newmap --admin-test --shot ext_story_map --window 0,0,1600,900 --quit-after-sec 420 < /dev/null > logs/map.log 2>&1; }"
    [ -z "$IMPORT" ] || echo "import error lines: $(grep -c -E "$BAD" logs/import.log)"
    grep -E "TESTS (PASSED|FAILED)|FAIL" logs/unit.log | tail -15; echo "unit error lines: $(grep -c -E "$BAD" logs/unit.log)"; grep -E "$BAD" -A 2 logs/unit.log | head -30
    for f in tour late; do grep -E "storycheck. FAIL|TOUR DONE" logs/$f.log; echo "$f passes: $(grep -c "storycheck. PASS" logs/$f.log)  error lines: $(grep -c -E "$BAD" logs/$f.log)"; grep -E "$BAD" -A 3 logs/$f.log | head -30; done
    [ -z "$MAP" ] || { grep -E "storycheck. FAIL|MAP TOUR DONE" logs/map.log; echo "map passes: $(grep -c "storycheck. PASS" logs/map.log)  error lines: $(grep -c -E "$BAD" logs/map.log)"; }
    echo "CHECKS DONE"
    ;;
  unit)
    q "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
    grep -E "TESTS (PASSED|FAILED)|checks|FAIL" logs/unit.log | tail -25
    echo "error lines: $(grep -c -E "$BAD" logs/unit.log)"; grep -E "$BAD" -A 2 logs/unit.log | head -40
    ;;
  tour)   # one run gives both picture sets (1600x900 and 1280x720): the tour resizes its window
    q "$G" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --admin-test --shot ext_story --window 0,0,1600,900 --quit-after-sec 360 < /dev/null > logs/tour.log 2>&1
    grep -E "storycheck. FAIL|TOUR DONE" logs/tour.log
    echo "passes: $(grep -c "storycheck. PASS" logs/tour.log)  error lines: $(grep -c -E "$BAD" logs/tour.log)"; grep -E "$BAD" -A 3 logs/tour.log | head -40
    ;;
  late)   # chapters 3 to 8 and the ending (pictures: shots/full/story_<width>_late_*.png)
    q "$G" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --shot ext_story_late --window 0,0,1600,900 --quit-after-sec 360 < /dev/null > logs/late.log 2>&1
    grep -E "storycheck. FAIL|TOUR DONE" logs/late.log
    echo "passes: $(grep -c "storycheck. PASS" logs/late.log)  error lines: $(grep -c -E "$BAD" logs/late.log)"; grep -E "$BAD" -A 3 logs/late.log | head -40
    ;;
  map)    # the story on the new map: chapters 0-4, every target (pictures: shots/full/story_<width>_map_*.png)
    q bash -c "for i in \$(seq 1 300); do [ -z \"$WAIT_FOR\" ] || grep -q 'error lines' \"$WAIT_FOR\" 2>/dev/null && break; sleep 2; done; \"$G\" --path . -- --host --port $PORT --new --nosave --newmap --admin-test --shot ext_story_map --window 0,0,1600,900 --quit-after-sec 420 < /dev/null > logs/map.log 2>&1"
    grep -E "storycheck. FAIL|MAP TOUR DONE" logs/map.log; grep "\[storymap\]" logs/map.log | cut -c1-200
    echo "passes: $(grep -c "storycheck. PASS" logs/map.log)  error lines: $(grep -c -E "$BAD" logs/map.log)"; grep -E "$BAD" -A 3 logs/map.log | head -30
    ;;
  dg)     # ONE slot: the storage-door diagnostic (yard) and the new player's guidance walk (new map); WAIT_FOR as rdflow
    q bash -c "for i in \$(seq 1 450); do [ -z \"$WAIT_FOR\" ] || grep -q 'CHECKS DONE' \"$WAIT_FOR\" 2>/dev/null && break; sleep 2; done; \"$G\" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --shot ext_story_diag --window 0,0,1280,720 --quit-after-sec 120 < /dev/null > logs/diag.log 2>&1; sleep 4; \"$G\" --path . -- --host --port $PORT --new --nosave --newmap --admin-test --shot ext_story_guide --window 0,0,1600,900 --quit-after-sec 420 < /dev/null > logs/guide.log 2>&1"
    grep "storydiag\|DIAG DONE" logs/diag.log; echo "diag error lines: $(grep -c -E "$BAD" logs/diag.log)"
    grep -E "\[guide\]|GUIDE WALK DONE" logs/guide.log | cut -c1-260; echo "guide error lines: $(grep -c -E "$BAD" logs/guide.log)"; grep -E "$BAD" -A 3 logs/guide.log | head -20
    echo "CHECKS DONE"
    ;;
  guide)  # a new player's walk by the guidance alone, chapters 0-4 (NEWMAP=1: on the new map); run-down start
    NM=""; [ -n "$NEWMAP" ] && NM="--newmap"
    q "$G" --path . -- --host --port $PORT --new --nosave $NM --admin-test --shot ext_story_guide --window 0,0,1600,900 --quit-after-sec 420 < /dev/null > logs/guide.log 2>&1
    grep -E "\[guide\]|GUIDE WALK DONE" logs/guide.log | cut -c1-260; echo "error lines: $(grep -c -E "$BAD" logs/guide.log)"; grep -E "$BAD" -A 3 logs/guide.log | head -20
    echo "CHECKS DONE"
    ;;
  diag)   # what E picks beside the ranch storage door (yard, today's ranch)
    q "$G" --path . -- --host --port $PORT --new --nosave --oldstart --oldmap --yard --shot ext_story_diag --window 0,0,1280,720 --quit-after-sec 120 < /dev/null > logs/diag.log 2>&1
    grep "storydiag\|DIAG DONE" logs/diag.log; echo "error lines: $(grep -c -E "$BAD" logs/diag.log)"
    echo "CHECKS DONE"
    ;;
  twopc)  # host and friend queue one right after the other; the friend joins once the host's log says it is hosting
    rm -f logs/twopc_host.log logs/twopc_friend.log
    q "$G" --headless --path . -- --host --port $PORT --new --nosave --yard --name Host --shot ext_story_host --quit-after-sec 1100 < /dev/null > logs/twopc_host.log 2>&1 &
    sleep 3
    q bash -c "for i in \$(seq 1 300); do grep -q 'hosting (enet)' logs/twopc_host.log 2>/dev/null && break; sleep 2; done; \"$G\" --path . -- --join 127.0.0.1:$PORT --name Mira --nosave --yard --shot ext_story_friend --window 0,0,1600,900 --quit-after-sec 600 < /dev/null > logs/twopc_friend.log 2>&1"
    wait
    grep -E "storycheck. FAIL|DONE" logs/twopc_host.log logs/twopc_friend.log
    echo "passes: host $(grep -c "storycheck. PASS" logs/twopc_host.log) friend $(grep -c "storycheck. PASS" logs/twopc_friend.log)"
    echo "error lines: host $(grep -c -E "$BAD" logs/twopc_host.log) friend $(grep -c -E "$BAD" logs/twopc_friend.log)"; grep -E "$BAD" -A 3 logs/twopc_host.log logs/twopc_friend.log | head -40
    ;;
  pair)   # TWO slots for two checks: today's flow test (full world, headless), then the story's two-PC check (yard).
          # Host slot: flow host (stopped once the client is DONE), then the story host. Friend slot: flow client, then
          # the story friend. Each friend joins only when its host's log says it is hosting. WAIT_FOR as in batch.
    rm -f logs/flow_host.log logs/flow_client.log logs/twopc_host.log logs/twopc_friend.log
    GSLOT_T=${PAIR_T1:-$GSLOT_T} q bash -c "until [ -z \"$WAIT_FOR\" ] || grep -q 'late passes' \"$WAIT_FOR\" 2>/dev/null; do sleep 2; done; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 1200 < /dev/null > logs/flow_host.log 2>&1 & HP=\$!; for i in \$(seq 1 600); do grep -q '\[flow\] DONE' logs/flow_client.log 2>/dev/null && break; kill -0 \$HP 2>/dev/null || break; sleep 2; done; sleep 4; kill \$HP 2>/dev/null; wait \$HP 2>/dev/null; sleep 3; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --yard --name Host --shot ext_story_host --quit-after-sec 900 < /dev/null > logs/twopc_host.log 2>&1" &
    sleep 3
    GSLOT_T=${PAIR_T2:-$GSLOT_T} q bash -c "for i in \$(seq 1 900); do grep -q 'hosting (enet)' logs/flow_host.log 2>/dev/null && break; sleep 2; done; sleep 5; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 600 < /dev/null > logs/flow_client.log 2>&1; for i in \$(seq 1 300); do grep -q 'hosting (enet)' logs/twopc_host.log 2>/dev/null && break; sleep 2; done; \"$G\" --path . -- --join 127.0.0.1:$PORT --name Mira --nosave --yard --shot ext_story_friend --window 0,0,1600,900 --quit-after-sec 600 < /dev/null > logs/twopc_friend.log 2>&1"
    wait
    grep -E "\[flow\] (DONE|FAIL)" logs/flow_client.log | tail -12
    echo "flow error lines: host $(grep -c -E "$BAD" logs/flow_host.log) client $(grep -c -E "$BAD" logs/flow_client.log)"; grep -E "$BAD" -A 3 logs/flow_host.log logs/flow_client.log | head -30
    grep -E "storycheck. FAIL|DONE" logs/twopc_host.log logs/twopc_friend.log
    echo "twopc passes: host $(grep -c "storycheck. PASS" logs/twopc_host.log) friend $(grep -c "storycheck. PASS" logs/twopc_friend.log)"
    echo "twopc error lines: host $(grep -c -E "$BAD" logs/twopc_host.log) friend $(grep -c -E "$BAD" logs/twopc_friend.log)"; grep -E "$BAD" -A 3 logs/twopc_host.log logs/twopc_friend.log | head -30
    ;;
  rdflow) # the two-player flow test on the run-down start (host -- --rundown --new); the client is the friend
          # who plays it. Host slot: stopped once the client is DONE. MODE=old runs today's flow the same way.
    LT=${LT:-_$(date +%H%M)}     # each run its own logs (a queued run must not delete a running one's)
    rm -f logs/rdflow${LT}_host.log logs/rdflow${LT}_client.log
    echo "logs: logs/rdflow${LT}_host.log logs/rdflow${LT}_client.log"
    RD="--rundown"; [ "$MODE" = "old" ] && RD="--oldstart"; [ -n "$NEWMAP" ] && RD="$RD --newmap"; NM=""; [ -n "$NEWMAP" ] && NM="--newmap"
    q bash -c "for i in \$(seq 1 300); do [ -z \"$WAIT_FOR\" ] || grep -q 'CHECKS DONE' \"$WAIT_FOR\" 2>/dev/null && break; sleep 2; done; [ -z \"$IMPORT\" ] || \"$G\" --headless --path . --import < /dev/null > logs/import.log 2>&1; \"$G\" --headless --path . -- --host --port $PORT --new --nosave $RD --flow-test --name Host --quit-after-sec 900 < /dev/null > logs/rdflow${LT}_host.log 2>&1 & HP=\$!; for i in \$(seq 1 450); do grep -q '\[flow\] DONE' logs/rdflow${LT}_client.log 2>/dev/null && break; kill -0 \$HP 2>/dev/null || break; sleep 2; done; sleep 4; kill \$HP 2>/dev/null; wait \$HP 2>/dev/null" &
    sleep 3
    q bash -c "for i in \$(seq 1 450); do grep -q 'hosting (enet)' logs/rdflow${LT}_host.log 2>/dev/null && break; sleep 2; done; sleep 5; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT $NM --flow-test --name Flow --nosave --quit-after-sec 600 < /dev/null > logs/rdflow${LT}_client.log 2>&1"
    wait
    grep -E "\[flow\] (DONE|FAIL|NOTE)" logs/rdflow${LT}_client.log | tail -20
    echo "passes: $(grep -c "\[flow\] PASS" logs/rdflow${LT}_client.log)  stand-ins on the host: $(grep -c "STAND-IN" logs/rdflow${LT}_host.log)"
    echo "error lines: host $(grep -c -E "$BAD" logs/rdflow${LT}_host.log) client $(grep -c -E "$BAD" logs/rdflow${LT}_client.log)"; grep -E "$BAD" -A 3 logs/rdflow${LT}_host.log logs/rdflow${LT}_client.log | grep -v "leaked at exit\|Unreferenced static string" | head -30
    echo "CHECKS DONE"
    ;;
  flow)   # host and client queue one after the other; the client joins once the host is hosting.
          # WAIT_FOR=<file>: the host waits (in its slot) until that file says "error lines" (another check of mine is done)
    rm -f logs/flow_host.log logs/flow_client.log
    q bash -c "for i in \$(seq 1 600); do [ -z \"$WAIT_FOR\" ] || grep -q 'error lines' \"$WAIT_FOR\" 2>/dev/null && break; sleep 2; done; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 420 < /dev/null > logs/flow_host.log 2>&1" &
    sleep 3
    q bash -c "for i in \$(seq 1 600); do grep -q 'hosting (enet)' logs/flow_host.log 2>/dev/null && break; sleep 2; done; sleep 5; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client.log 2>&1"
    wait
    grep -E "\[flow\] (DONE|FAIL)" logs/flow_client.log | tail -12
    echo "error lines: host $(grep -c -E "$BAD" logs/flow_host.log) client $(grep -c -E "$BAD" logs/flow_client.log)"; grep -E "$BAD" -A 3 logs/flow_host.log logs/flow_client.log | head -40
    ;;
  *) echo "usage: story_check.sh unit | tour [1600|1280] | twopc | flow" ;;
esac
