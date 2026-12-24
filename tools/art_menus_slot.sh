#!/usr/bin/env bash
# Runs INSIDE one queue slot:  bash /e/rg-wt/gslot.sh art bash tools/art_menus_slot.sh STEP ...
# Steps (in the order given): fronts (the fronts tour in the yard), m1600 / m1280 (the menu tour at that size),
# export (guns and toy gear to .glb for icons), tests (unit tests). "tests" alone = fronts m1600 export tests.
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
steps="$*"
[ "$steps" = "tests" ] && steps="fronts m1600 export tests"
[ "$steps" = "fronts export tests" ] && steps="import fronts m1600 export tests"   # one wait in line for all of it
for step in $steps; do
  case "$step" in
    fronts)
      "$G" --path . res://tools/art_fronts_lab.tscn < /dev/null > logs/fronts_lab.out 2>&1
      echo "[slot] lab done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/fronts_lab.out)"
      rm -f shots/full/art_fronts_game_*.png
      "$G" --path . --log-file logs/fronts_game.log -- --host --port 24623 --new --nosave --yard --window 0,40,1600,900 --shot ext_art_fronts --quit-after-sec 120 < /dev/null > logs/fronts_game.out 2>&1
      echo "[slot] fronts done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/fronts_game.out), pictures: $(ls shots/full/art_fronts_game_*.png 2>/dev/null | wc -l)";;
    m1600|m1280)
      w=${step#m}; h=900; [ "$w" = "1280" ] && h=720
      rm -f shots/full/art_menu_${w}_*.png
      "$G" --path . --log-file logs/menus_$w.log -- --host --port 24624 --new --nosave --yard --window 0,40,$w,$h --shot ext_art_menus --quit-after-sec 110 < /dev/null > logs/menus_$w.out 2>&1
      echo "[slot] menus $w done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/menus_$w.out), pictures: $(ls shots/full/art_menu_${w}_*.png 2>/dev/null | wc -l)";;
    import)
      "$G" --headless --path . --import < /dev/null > logs/slot_import.log 2>&1
      echo "[slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/slot_import.log)";;
    export)
      "$G" --headless --path . res://tools/art_export_models.tscn < /dev/null > logs/export_models.out 2>&1
      echo "[slot] export: $(grep -c ' ok$' logs/export_models.out) models, error lines: $(grep -c -E "$BAD" logs/export_models.out)";;
    tests|tests_only)
      "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/tests.out 2>&1
      echo "[slot] tests: $(grep -E 'TESTS PASSED|TESTS FAILED' logs/tests.out | tail -1) error lines: $(grep -c -E "$BAD" logs/tests.out)";;
  esac
done
