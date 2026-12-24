#!/usr/bin/env bash
# The goat in the real game. Every start of Godot goes through the PC's one queue (/e/rg-wt/gslot.sh).
#   tools/art_goat_game.sh            import once (new model), unit tests, then the goat picture tour
#   tools/art_goat_game.sh tour       only the tour
# Pictures: shots/full/art_goat_game_*.png. Logs: logs/goat_import.log, goat_tests.log, goat_tour.log
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh art"
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs shots/full
if [ "$1" != "tour" ]; then
  $SLOT "$G" --headless --path . --import < /dev/null > logs/goat_import.log 2>&1
  echo "[goat-game] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/goat_import.log)"
  $SLOT "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/goat_tests.log 2>&1
  echo "[goat-game] tests done $(date +%H:%M): $(grep -E 'TESTS (PASSED|FAILED)' logs/goat_tests.log | tail -1)"
fi
$SLOT "$G" --path . --log-file logs/goat_tour.log -- --host --port 24623 --new --nosave --window 0,40,1600,900 --shot ext_art_goat --quit-after-sec 120 < /dev/null > logs/goat_tour.out 2>&1
echo "[goat-game] tour done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/goat_tour.out), pictures: $(ls shots/full/art_goat_game_*.png 2>/dev/null | wc -l)"
