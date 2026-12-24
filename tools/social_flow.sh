#!/bin/bash
# Social seat: the two-player flow test of HELPER_RULES (full world), both tickets queued together. Inside its
# slot the host first waits (at most 5 minutes) until no other run of this seat holds a slot, so its friend can
# get the second one; the friend's slot waits for the host to be hosting. Extra flags (e.g. --newmap) go to both.
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
rm -f logs/flow_host.log logs/flow_friend.log
X="$*"
bash /e/rg-wt/gslot.sh social bash -c 'for i in $(seq 1 150); do [ $(ls /e/rg-wt/_slots/held | grep -c _social_) -le 1 ] && break; sleep 2; done; '"$G"' --headless --path . -- --host --port 24673 --new --nosave '"$X"' --flow-test --name Host --quit-after-sec 290 < /dev/null > logs/flow_host.log 2>&1' > logs/flow_hq.log 2>&1 &
hp=$!
sleep 3
bash /e/rg-wt/gslot.sh social bash -c 'for i in $(seq 1 400); do grep -q "hosting (enet)" logs/flow_host.log 2>/dev/null && break; sleep 2; done; '"$G"' --headless --path . -- --join 127.0.0.1:24673 '"$X"' --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_friend.log 2>&1' > logs/flow_fq.log 2>&1
wait $hp
bash tools/social_grep.sh flow
grep -E "\[flow\] DONE" logs/flow_friend.log
