#!/bin/bash
# Social seat: several one-PC checks in ONE queue slot (run through gslot by tools/social_batch_q.sh).
# usage (inside a slot): tools/social_batch.sh <list of: tests orders gym places audit>
cd "/c/rg-wt/social" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
for job in "$@"; do
  case "$job" in
    import) "$G" --headless --path . --import < /dev/null > logs/b_import.log 2>&1 ;;
    tests) "$G" --headless --path . --import < /dev/null > logs/b_import.log 2>&1; "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/b_tests.log 2>&1 ;;
    orders) "$G" --path . --window 0,0,1280,720 -- --host --port 24674 --new --nosave --newmap --yard --shot ext_orders_sell --quit-after-sec 120 < /dev/null > logs/b_orders.log 2>&1 ;;
    gym) "$G" --path . --window 0,0,1280,720 -- --host --port 24674 --new --nosave --newmap --yard --shot ext_social_gym --quit-after-sec 120 < /dev/null > logs/b_gym.log 2>&1 ;;
    places) "$G" --path . --window 0,0,1280,720 -- --host --port 24674 --new --nosave --newmap --shot ext_social_gym --quit-after-sec 400 < /dev/null > logs/b_places.log 2>&1 ;;
    audit) "$G" --path . --low --window 0,0,960,540 -- --host --port 24674 --new --nosave --newmap --shot mapaudit --quit-after-sec 500 < /dev/null > logs/b_audit.log 2>&1 ;;
  esac
  f="logs/b_$job.log"
  echo "== $job: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "$f") script errors, $(grep -c 'ERROR' "$f") ERROR lines"
  grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR:" "$f" | sort | uniq -c | sort -rn | head -12
  grep -E "^\[box\]|^\[orders\]|TESTS|FAIL|DONE|VERDICT|\[mapaudit\]" "$f" | head -40
done
