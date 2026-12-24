#!/bin/bash
# Farm seat: a two-copy check through the queue. The host and the friend are queued one right after the other;
# inside its slot the friend waits for the host's ready line, so neither copy waits long for the other.
#   tools/farm_pair.sh flow    the game's own two-player flow test (full world, headless) -> [flow] DONE fails=0
#   tools/farm_pair.sh duobig  big animals: the friend (late joiner) leads the host's pig home on the rope
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh farm"
case "$1" in
  flow)
    H=logs/flow_host.log; F=logs/flow_client.log; READY="\[net\] hosting"
    $Q "$G" --headless --path . -- --host --port 24635 --new --nosave --flow-test --name Host --quit-after-sec 1440 < /dev/null > $H 2>&1 &
    sleep 3
    $Q bash -c "for i in \$(seq 1 900); do grep -q '$READY' $H 2>/dev/null && break; sleep 2; done; sleep 3; '$G' --headless --path . -- --join 127.0.0.1:24635 --flow-test --name Flow --nosave --quit-after-sec 300" < /dev/null > $F 2>&1
    wait
    grep -E "\[flow\] (DONE|FAIL)" $F | tail -12 ;;
  duobig)
    H=logs/duob_host.log; F=logs/duob_friend.log
    $Q "$G" --headless --path . -- --host --port 24635 --new --nosave --yard --shot ext_farm_big_host --name Host --quit-after-sec 1440 < /dev/null > $H 2>&1 &
    sleep 3
    $Q bash -c "for i in \$(seq 1 900); do grep -q 'DIGEST A' $H 2>/dev/null && break; sleep 2; done; sleep 3; '$G' --path . -- --join 127.0.0.1:24635 --nosave --yard --shot ext_farm_big_friend --name Friend --window 0,0,1280,720 --quit-after-sec 240" < /dev/null > $F 2>&1
    wait
    grep -E "\[farm\] (FAIL|HENS DONE)" $H $F
    echo "passes: host $(grep -c '\[farm\] PASS' $H) friend $(grep -c '\[farm\] PASS' $F)"
    a_host=$(grep "DIGEST A " $H | head -1 | sed 's/.*DIGEST A //')
    a_friend=$(grep "DIGEST A " $F | head -1 | sed 's/.*DIGEST A //')
    [ -n "$a_host" ] && [ "$a_host" = "$a_friend" ] && echo "LATE JOIN DIGEST: same on both PCs" || { echo "LATE JOIN DIGEST: DIFFERENT"; echo " host:   $a_host"; echo " friend: $a_friend"; }
    e_friend=$(grep "DIGEST END " $F | tail -1 | sed 's/.*DIGEST END //')
    if [ -n "$e_friend" ] && grep -F -q "DIGEST T $e_friend" $H; then echo "END DIGEST: same on both PCs"; else echo "END DIGEST: DIFFERENT"; fi ;;
esac
for f in $H $F; do echo "== errors in $f: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f)"; grep -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f | sort | uniq -c | head -8; done
