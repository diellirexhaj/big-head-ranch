#!/bin/bash
# Social seat: the three-PC check (host + 2 friends), the three tickets asked for one after another, host first
# (GSLOT_PER_SEAT=3 for this check only, by the lead's leave). The host's slot imports, then hosts; friend 1
# joins when the host is hosting; friend 2 (the late joiner) joins once fight A is under way.
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
export GSLOT_PER_SEAT=3
F="--newmap"   # the full new map: the gym on its pad, and The Honest Cut for the street pictures
mkdir -p logs
rm -f logs/box3_host.log logs/box3_f1.log logs/box3_f2.log logs/box3_f2_go
bash /e/rg-wt/gslot.sh social bash -c "\"$G\" --headless --path . --import < /dev/null > logs/box3_import.log 2>&1; \"$G\" --path . --window 0,0,1280,720 -- --host --port 24673 --new --nosave $F --shot ext_social_box3_host --name Host --quit-after-sec 1500 < /dev/null > logs/box3_host.log 2>&1" > logs/box3_hq.log 2>&1 &
h=$!
sleep 3
bash /e/rg-wt/gslot.sh social bash -c "for i in \$(seq 1 600); do grep -q 'hosting (enet)' logs/box3_host.log 2>/dev/null && break; sleep 2; done; \"$G\" --headless --path . -- --join 127.0.0.1:24673 $F --shot ext_social_box3_f1 --name Mira --nosave --quit-after-sec 1300 < /dev/null > logs/box3_f1.log 2>&1" > logs/box3_q1.log 2>&1 &
f1=$!
sleep 3
bash /e/rg-wt/gslot.sh social bash -c "touch logs/box3_f2_go; for i in \$(seq 1 900); do grep -q 'fight A:' logs/box3_host.log 2>/dev/null && break; sleep 2; done; sleep 4; \"$G\" --headless --path . -- --join 127.0.0.1:24673 $F --shot ext_social_box3_f2 --name Juno --nosave --quit-after-sec 1200 < /dev/null > logs/box3_f2.log 2>&1" > logs/box3_q2.log 2>&1
wait $h $f1
for who in host f1 f2; do
  f="logs/box3_$who.log"
  echo "== $who: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "$f") script errors, $(grep -c 'ERROR' "$f") ERROR lines"
  grep -E "SCRIPT ERROR|Parse Error|ERROR:" "$f" | sort | uniq -c | sort -rn | head -8
  grep -E "^\[box3\]|^\[box\] winner" "$f" | head -30
done
