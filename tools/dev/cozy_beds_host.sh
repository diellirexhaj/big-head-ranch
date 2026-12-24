#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/beds_unit.log 2>&1
echo "[beds] unit tests: exit=$? $(grep -E 'TESTS PASSED|TESTS FAILED' logs/beds_unit.log)" > logs/beds_unit_exit.txt
"$G" --path . -- --window 0,0,1280,720 --host --port 24672 --new --nosave --yard --rundown --name Host --shot ext_cozy_beds --quit-after-sec 420 < /dev/null > logs/cozy_beds_host.log 2>&1
echo "[beds] host game: exit=$?" >> logs/beds_unit_exit.txt
