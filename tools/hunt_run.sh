#!/bin/bash
# Hunt seat: every start of the game goes through the fair queue (/e/rg-wt/gslot.sh).
# usage: tools/hunt_run.sh import | unit | host <shot> [secs] | friend <shot> [secs] | solo <shot> [secs] | flowhost | flowclient
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh hunt"
PORT=24635
mkdir -p logs shots/full
what="$1"; shot="$2"; secs="${3:-200}"
# YARD="--yard" (default) runs in the quick test world; YARD="" for the full world, YARD="--yard --yard-land" for forest
Y="${YARD---yard}"
case "$what" in
  import)
    $Q "$G" --headless --path . --import < /dev/null > logs/import.log 2>&1 ;;
  unit)
    $Q "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1 ;;
  host)
    $Q "$G" --path . -- --host --port $PORT --new --nosave $Y --name Host --window 0,40,1280,720 --shot "$shot" --quit-after-sec "$secs" < /dev/null > "logs/${shot}_host.log" 2>&1 ;;
  friend)
    $Q "$G" --path . -- --join 127.0.0.1:$PORT --nosave $Y --name Mira --window 1290,40,1280,720 --shot "$shot" --quit-after-sec "$secs" < /dev/null > "logs/${shot}_friend.log" 2>&1 ;;
  hhost)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave $Y --name Host --shot "$shot" --quit-after-sec "$secs" < /dev/null > "logs/${shot}_hhost.log" 2>&1 ;;
  hfriend)
    $Q "$G" --headless --path . -- --join 127.0.0.1:$PORT --nosave $Y --name Mira --shot "$shot" --quit-after-sec "$secs" < /dev/null > "logs/${shot}_hfriend.log" 2>&1 ;;
  solo)
    $Q "$G" --path . -- --host --port $PORT --new --nosave $Y --name Host --window 0,40,1280,720 --shot "$shot" --quit-after-sec "$secs" < /dev/null > "logs/${shot}.log" 2>&1 ;;
  flowhost)
    $Q "$G" --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null > logs/flow_host.log 2>&1 ;;
  flowclient)
    $Q "$G" --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client.log 2>&1 ;;
  *) echo "unknown: $what"; exit 2 ;;
esac
echo "[hunt_run] $what $shot done rc=$?"
