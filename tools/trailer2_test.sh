#!/usr/bin/env bash
# Quick look at some takes of Trailer 2: films only the named takes (true 1920x1080, High preset, Movie Maker)
# and puts their used frames on contact sheets.
# usage: tools/trailer2_test.sh dawn,zephyr,party [every-Nth-frame] [port]
#   -> shots/trailer/test_<first>_NN.png, log logs/t2test.log
set -e
cd "$(dirname "$0")/.."
NAMES=${1:?names}
EVERY=${2:-5}
PORT=${3:-24614}
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
python tools/trailer2_edit.py plan > /dev/null
if [ -e override.cfg ]; then echo "override.cfg already exists - not touching it"; exit 1; fi
printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\nwindow/stretch/mode="viewport"\n\n[editor]\n\nmovie_writer/mjpeg_quality=0.92\n' > override.cfg
trap 'rm -f override.cfg' EXIT
rm -f logs/t2test.avi
"$G" --path . --resolution 960x540 --write-movie "$PWD/logs/t2test.avi" --fixed-fps 30 --log-file "$PWD/logs/t2test.log" \
  -- --host --port "$PORT" --new --nosave --high --shot "trailer2:$NAMES" < /dev/null > logs/t2test.out 2>&1 || true
rm -f override.cfg
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/t2test.log | head -20 || true
FIRST=${NAMES%%,*}
python tools/trailer2_edit.py takes logs/t2test.avi logs/t2test.log "$PWD/shots/trailer/test_$FIRST" "$EVERY"
