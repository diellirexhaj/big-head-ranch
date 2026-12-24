#!/bin/bash
# mapd seat: started by mapd_run.sh inside its queue slot. Starts the game with the new map and one tour.
# Run one --import through gslot first after a merge that brings new class names or assets.
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
NAME=$1
SECS=$2
HEAD=$3
if [ ! -d .godot/imported ] || [ -e .godot_tmp ]; then
	echo "[mapd] no import cache in this seat yet: not starting the game"
	exit 3
fi
echo "[mapd] slot taken $(date +%H:%M:%S)"
exec "$G" $HEAD --path . --log-file "logs/$NAME.log" -- --host --port 24643 --new --nosave --newmap --shot "$NAME" --window 0,0,1600,900 --quit-after-sec "$SECS" < /dev/null
