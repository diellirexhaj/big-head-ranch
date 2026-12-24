#!/bin/bash
# Art seat: runs the picture tours the art / UI audit needs, one copy of the game at a time (each through the queue /e/rg-wt/gslot.sh), then
# builds the contact sheets. From the seat folder:  tools/art_audit_run.sh [step ...]
# Steps (default: all): audit ui uihud uimap uiinv build admin guns small
# Pictures land in shots/ (git-ignored); sheets in shots/full/art_*.png. Every log is grepped for errors.
cd "$(dirname "$0")/.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24623
BIG=0,40,1600,900
SMALL=0,40,1280,720
mkdir -p logs shots/full/ui1600 shots/full/ui1280

# every start of the game goes through the PC's one queue (helper rules, addendum 3)
SLOT="bash /e/rg-wt/gslot.sh art"

run() {  # name, window, flags...
	local name=$1 win=$2
	shift 2
	$SLOT "$G" --path . --log-file "logs/art_$name.log" -- --new --nosave --window "$win" "$@" < /dev/null > "logs/art_$name.out" 2>&1
	local bad
	bad=$(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' "logs/art_$name.out")
	echo "== $name done $(date +%H:%M) error lines: $bad"
}

steps="$*"
[ -z "$steps" ] && steps="audit ui uihud uimap uiinv build admin guns small"
for s in $steps; do
	case $s in
		audit) run audit1 $BIG --host --port $PORT --shot ext_art_audit_icons_models_lineup --quit-after-sec 360
			run audit2 $BIG --host --port $PORT --shot ext_art_audit_cars_fronts --quit-after-sec 300 ;;
		ui) run ui $BIG --shot ui --quit-after-sec 240
			mv shots/ui_*.png shots/full/ui1600/ 2>/dev/null ;;
		uihud) run uihud $BIG --shot uihud --quit-after-sec 200 ;;
		uimap) run uimap $BIG --shot uimap --quit-after-sec 120 ;;
		uiinv) run uiinv $BIG --shot uiinv --quit-after-sec 120 ;;
		build) run build $BIG --host --port $PORT --shot ext_build --quit-after-sec 200 ;;
		admin) run admin $BIG --host --port $PORT --shot ext_admin --quit-after-sec 200 ;;
		guns) run guns $BIG --host --port $PORT --shot ext_combat_guns --quit-after-sec 200 ;;
		small) run uimenu_small $SMALL --shot uimenu --quit-after-sec 60
			run uihud_small $SMALL --shot uihud --quit-after-sec 200
			UI_PANELS=general,livestock,dealer,diner run uipanels_small $SMALL --shot uipanels --quit-after-sec 120
			mv shots/uimenu_*.png shots/uihud_1280_*.png shots/uipanels_1280_*.png shots/full/ui1280/ 2>/dev/null ;;
	esac
done
python tools/art_sheets.py > logs/art_sheets.out 2>&1
echo "== sheets done $(date +%H:%M)"
