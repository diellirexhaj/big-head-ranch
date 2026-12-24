#!/usr/bin/env bash
# Everything the art seat proves in the game, through the PC's queue, pictures first:
#   1. goat tour + UI tour in ONE start of the game at 1600x900
#   2. the unit tests   3. the UI tour at 1280x720   4. the two-player flow check
# "import" as first word runs an import before all of it (after new assets or a new class_name).
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh art"
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs shots/full
if [ "$1" = "import" ]; then
  $SLOT "$G" --headless --path . --import < /dev/null > logs/goat_import.log 2>&1
  echo "[art-all] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/goat_import.log)"
fi
$SLOT "$G" --path . --log-file logs/art_all.log -- --host --port 24623 --new --nosave --window 0,40,1600,900 --shot ext_art_all --quit-after-sec 170 < /dev/null > logs/art_all.out 2>&1
echo "[art-all] tours done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/art_all.out), goat pictures: $(ls shots/full/art_goat_game_*.png 2>/dev/null | wc -l), ui pictures: $(ls shots/full/art_ui_1600_*.png 2>/dev/null | wc -l)"
$SLOT "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/goat_tests.log 2>&1
echo "[art-all] tests done $(date +%H:%M): $(grep -E 'TESTS (PASSED|FAILED)' logs/goat_tests.log | tail -1), error lines: $(grep -c -E "$BAD" logs/goat_tests.log)"
$SLOT "$G" --path . --log-file logs/artui_1280.log -- --host --port 24623 --new --nosave --window 0,40,1280,720 --shot ext_art_ui --quit-after-sec 100 < /dev/null > logs/artui_1280.out 2>&1
echo "[art-all] ui 1280 done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/artui_1280.out), pictures: $(ls shots/full/art_ui_1280_*.png 2>/dev/null | wc -l)"
tools/art_flow.sh
echo "[art-all] finished $(date +%H:%M)"
