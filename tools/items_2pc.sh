#!/bin/bash
# Items seat: the two-PC check (host + a friend who joins LATE), both through the fair queue.
# usage: bash tools/items_2pc.sh [extra game flags, e.g. --yard] ; set WINDOW=1 for pictures (windowed)
# The friend's slot is asked for together with the host's, so it does not wait a second time; the friend's
# copy of the game only starts once the host has said "HOST READY" (everything is laid out: a real late join).
cd /e/rg-wt/items || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24631
HEAD="--headless"
WIN=""
if [ "$WINDOW" = "1" ]; then HEAD=""; WIN="--window 0,0,1280,720"; fi
mkdir -p logs
rm -f logs/items_host.out logs/items_friend.out
bash /e/rg-wt/gslot.sh items "$G" $HEAD --path . -- --host --port $PORT --new --nosave --shot ext_items_host --name Host $WIN --quit-after-sec 600 "$@" < /dev/null > logs/items_host.out 2>&1 &
cat > logs/_friend_start.sh <<EOF
#!/bin/bash
cd /e/rg-wt/items
# UNIT=1: the unit tests run headless in this slot while the host builds its world (no extra slot)
if [ "$UNIT" = "1" ]; then "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.out 2>&1; fi
for i in \$(seq 1 590); do
  grep -q -E "HOST READY|HOST END|SHOT FAIL|DONE fails" logs/items_host.out 2>/dev/null && break
  sleep 1
done
if ! grep -q "HOST READY" logs/items_host.out 2>/dev/null; then echo "[items] FRIEND NOT STARTED: the host never got ready"; exit 1; fi
exec "$G" $HEAD --path . -- --join 127.0.0.1:$PORT --nosave --shot ext_items_friend --name Friend $WIN --quit-after-sec 320 $* < /dev/null
EOF
sleep 3
bash /e/rg-wt/gslot.sh items bash logs/_friend_start.sh > logs/items_friend.out 2>&1
wait
echo "=== host"
grep -E "\[items\]|\[gslot\]" logs/items_host.out | tail -60
echo "=== friend"
grep -E "\[items\]|\[gslot\]" logs/items_friend.out
echo "=== error lines"
grep -n -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/items_host.out logs/items_friend.out | cut -c1-240 | head -30
echo "=== end"
