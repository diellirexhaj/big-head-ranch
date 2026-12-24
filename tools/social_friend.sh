#!/bin/bash
# Social seat: the friend of a two-PC check. Runs INSIDE its own queue slot (tools/social_two2.sh queues it
# right behind the host): waits until the host's log says it is hosting, then joins.
# usage: tools/social_friend.sh <name> <friend shot> [extra flags]
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
name="$1"; fs="$2"; shift 2
for i in $(seq 1 600); do
  grep -q "hosting (enet)" "logs/${name}_host.log" 2>/dev/null && break
  sleep 2
done
"$G" --headless --path . -- --join 127.0.0.1:24673 "$@" --shot "$fs" --name Friend --nosave --quit-after-sec 400 < /dev/null > "logs/${name}_friend.log" 2>&1
