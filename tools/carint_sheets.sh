#!/usr/bin/env bash
# Contact sheets of the car cabin tour (carint seat): one sheet per view, every car type on it.
#   bash tools/carint_sheets.sh        (after --shot ext_carint...; pictures in shots/full/)
cd "$(dirname "$0")/.."
S=shots/full
TYPES="bramble bramble_worn zephyr hauler comet woolly puddle snowdrift flatbed tumbleweed gizmo frosty jamboree rallycar driftcar dragcar"
for view in door parked eye_day eye_turn hands pass out side eye_night out_night; do
  files=""
  for t in $TYPES; do
    [ -f "$S/carint_${t}_${view}.png" ] && files="$files $S/carint_${t}_${view}.png"
  done
  [ -n "$files" ] && python tools/carint_sheet.py "$S/carint_sheet_${view}.png" 5 512 $files
done
