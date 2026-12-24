#!/usr/bin/env bash
# Fronts and signs lab through the PC's queue:  tools/art_fronts_run.sh [import] [ui1280] [flow]
#   import = one import first (new class names or assets), in the same slot as the lab
#   ui1280 = afterwards the UI tour at 1280x720;  flow = afterwards the two-player flow check
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh art"
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs shots/full
imp=""
for a in "$@"; do [ "$a" = "import" ] && imp="import"; done
$SLOT bash tools/art_fronts_slot.sh $imp
for a in "$@"; do
  if [ "$a" = "ui1280" ]; then
    $SLOT "$G" --path . --log-file logs/artui_1280.log -- --host --port 24623 --new --nosave --window 0,40,1280,720 --shot ext_art_ui --quit-after-sec 100 < /dev/null > logs/artui_1280.out 2>&1
    echo "[fronts-run] ui 1280 done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/artui_1280.out), pictures: $(ls shots/full/art_ui_1280_*.png 2>/dev/null | wc -l)"
  fi
  if [ "$a" = "flow" ]; then rm -f logs/skip_flow; tools/art_flow.sh; fi
done
echo "[fronts-run] finished $(date +%H:%M)"
