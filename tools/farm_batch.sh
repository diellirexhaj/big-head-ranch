#!/bin/bash
# Farm seat: several checks in ONE queue slot (called through gslot by tools/farm_check.sh batch STEPS...).
#   steps: unit | all (hens + big animals, windowed) | big (big animals only, windowed) | save (headless)
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for step in "$@"; do
  case "$step" in
    unit) "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1 ;;
    all) "$G" --path . -- --host --port 24634 --new --nosave --yard --shot ext_farm_big_all --name Rancher --window 0,0,1280,720 --farm-quit --quit-after-sec 540 < /dev/null > logs/all.log 2>&1 ;;
    big) "$G" --path . -- --host --port 24634 --new --nosave --yard --shot ext_farm_big --name Rancher --window 0,0,1280,720 --farm-quit --quit-after-sec 420 < /dev/null > logs/big.log 2>&1 ;;
    save) "$G" --headless --path . -- --host --port 24634 --new --nosave --yard --shot ext_farm_hens_save --name Rancher --farm-quit --quit-after-sec 300 < /dev/null > logs/save.log 2>&1 ;;
  esac
done
