#!/bin/bash
# Social seat: a two-PC check through the queue. Host (windowed, pictures) + friend (headless).
# usage: tools/social_two.sh <name> <host shot> <friend shot> [extra flags for both, e.g. --newmap --yard]
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
name="$1"; hs="$2"; fs="$3"; shift 3
extra="$*"
PORT=24673
mkdir -p logs
rm -f "logs/${name}_host.log" "logs/${name}_friend.log"
bash /e/rg-wt/gslot.sh social "$G" --path . --window 0,0,1280,720 -- --host --port $PORT --new --nosave $extra --shot "$hs" --name Host --quit-after-sec 420 < /dev/null > "logs/${name}_host.log" 2>&1 &
hp=$!
for i in $(seq 1 600); do
  grep -q "hosting (enet)" "logs/${name}_host.log" 2>/dev/null && break
  if ! kill -0 $hp 2>/dev/null; then echo "host ended early"; break; fi
  sleep 2
done
bash /e/rg-wt/gslot.sh social "$G" --headless --path . -- --join 127.0.0.1:$PORT $extra --shot "$fs" --name Friend --nosave --quit-after-sec 400 < /dev/null > "logs/${name}_friend.log" 2>&1
wait $hp
for who in host friend; do
  f="logs/${name}_${who}.log"
  echo "== $who: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "$f") script errors, $(grep -c 'ERROR' "$f") ERROR lines"
  grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR:" "$f" | sort | uniq -c | sort -rn | head -12
  grep -E "^\[box\]|^\[orders\]|FAIL|DONE" "$f" | head -50
done
