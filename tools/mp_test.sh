#!/usr/bin/env bash
# Headless-ish local MP test from Git Bash: host + N bot clients for S seconds, then grep logs.
# usage: tools/mp_test.sh N SECONDS [exe] [port]      (or PORT=24660 tools/mp_test.sh N SECONDS)
# Default port 24565 (the game's normal port). Use another port when other games/tests are running.
N=${1:-3}; S=${2:-60}; EXE=${3:-}; PORT=${4:-${PORT:-24565}}
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs; rm -f logs/mp_*.log
if [ -n "$EXE" ]; then RUN="$EXE"; BASE=""; else RUN="$G"; BASE="--path ."; fi
PORTARG=""; JOIN="127.0.0.1"
if [ "$PORT" != "24565" ]; then PORTARG="--port $PORT"; JOIN="127.0.0.1:$PORT"; fi
"$RUN" $BASE --log-file "$(pwd -W)/logs/mp_host.log" --resolution 480x270 -- --host $PORTARG --new --nosave --bot --name Host --window 0,0,480,270 --quit-after-sec $((S+8)) < /dev/null > /dev/null 2>&1 &
sleep 5
for i in $(seq 1 $N); do
  x=$(( (i % 4) * 480 )); y=$(( (i / 4) * 300 ))
  "$RUN" $BASE --log-file "$(pwd -W)/logs/mp_c$i.log" --resolution 480x270 -- --join $JOIN --bot --nosave --name Bot$i --window $x,$y,480,270 --low --quit-after-sec $S < /dev/null > /dev/null 2>&1 &
  sleep 0.7
done
wait
echo "=== errors per log (port $PORT)"
for f in logs/mp_*.log; do echo "$f: $(grep -cE 'SCRIPT ERROR|ERROR' $f) errors, $(grep -c 'WARNING' $f) warnings, $(grep -c 'spawned player' $f) spawns"; done
