#!/bin/bash
# Social seat: a two-PC check through the queue, both tickets queued together (host first). The host's slot
# first imports (new scripts and models from a merge), then hosts; the friend's slot waits for the host to be
# hosting before it joins (tools/social_friend.sh). Host windowed (pictures).
# usage: tools/social_two2.sh <name> <host shot> <friend shot> [extra flags for both]
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
name="$1"; hs="$2"; fs="$3"; shift 3
X="$*"
mkdir -p logs
rm -f "logs/${name}_host.log" "logs/${name}_friend.log"
bash /e/rg-wt/gslot.sh social bash -c '"'"$G"'" --headless --path . --import < /dev/null > logs/'"$name"'_import.log 2>&1; "'"$G"'" --path . --window 0,0,1280,720 -- --host --port 24673 --new --nosave '"$X"' --shot '"$hs"' --name Host --quit-after-sec 1300 < /dev/null > logs/'"$name"'_host.log 2>&1' > "logs/${name}_hq.log" 2>&1 &
hp=$!
sleep 3
bash /e/rg-wt/gslot.sh social bash tools/social_friend.sh "$name" "$fs" "$@" > "logs/${name}_fq.log" 2>&1
wait $hp
bash tools/social_grep.sh "$name"
