#!/bin/bash
# Items seat: the short headless checks, one after the other in ONE queue slot (never two copies at once).
# usage: bash /e/rg-wt/gslot.sh items bash tools/items_check.sh [import] [unit] [test]
cd /e/rg-wt/items || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
for what in "$@"; do
  case "$what" in
    import) "$G" --headless --path . --import < /dev/null > logs/import.out 2>&1 ;;
    unit)   "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.out 2>&1 ;;
    test)   "$G" --headless --path . -- --host --port 24631 --new --nosave --shot ext_items_test --quit-after-sec 60 < /dev/null > logs/selftest.out 2>&1 ;;
  esac
done
