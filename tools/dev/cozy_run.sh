#!/bin/bash
# Cozy seat: import + one game run, inside ONE queue slot (call through gslot.sh).
# usage: bash tools/dev/cozy_run.sh <log name> <game args after -- ...>
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
name="$1"; shift
mkdir -p logs
if [ "${COZY_IMPORT:-1}" = "1" ]; then
  "$G" --headless --path . --import < /dev/null > logs/${name}_import.log 2>&1
  if grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/${name}_import.log | grep -v "^$" | head -20; then
    echo "[cozy_run] import shows errors - see logs/${name}_import.log"
  fi
fi
if [ "${COZY_HEADLESS:-0}" = "1" ]; then
  "$G" --headless --path . -- "$@" < /dev/null > logs/${name}.log 2>&1
else
  "$G" --path . -- --window 0,0,1280,720 "$@" < /dev/null > logs/${name}.log 2>&1
fi
grep -E "\[cozy\]|SCRIPT ERROR|Parse Error|Failed to load|ERROR" logs/${name}.log | head -120
if [ "$name" = "cozy_map" ] || [ "${COZY_UNIT:-0}" = "1" ]; then
  "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/${name}_unit.log 2>&1
  grep -E "TESTS PASSED|TESTS FAILED|FAIL|SCRIPT ERROR|Parse Error" logs/${name}_unit.log | head -30
fi
