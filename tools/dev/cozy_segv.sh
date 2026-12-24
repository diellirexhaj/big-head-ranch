#!/bin/bash
# Segfault-at-exit hunt: the unit tests normally, then with the cozy seat switched off (restored afterwards).
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --headless --path . --import < /dev/null > logs/segv_import.log 2>&1
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/segv_on.log 2>&1
echo "[segv] cozy ON: exit=$? $(grep -E 'TESTS PASSED|TESTS FAILED' logs/segv_on.log)"
sed -i 's/^const ON := true/const ON := false/' scripts/ext/cozy_ext.gd
sed -i 's/^static func selftest() -> Array:$/static func selftest() -> Array:\n\tif not ON:\n\t\treturn []/' scripts/ext/cozy_ext.gd
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/segv_off.log 2>&1
echo "[segv] cozy OFF: exit=$? $(grep -E 'TESTS PASSED|TESTS FAILED' logs/segv_off.log)"
git checkout -- scripts/ext/cozy_ext.gd
