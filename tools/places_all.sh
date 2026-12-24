#!/bin/bash
# Places seat, ONE queue slot: import, new-map audit, story test, picture tour.
cd "/c/rg-wt/places" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
rm -f logs/audit.log logs/story_test.log logs/tour.log logs/unit.log
bash /e/rg-wt/gslot.sh places bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import_all.log 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1; \"$G\" --headless --path . -- --host --port 24671 --new --nosave --newmap --shot mapaudit --quit-after-sec 600 < /dev/null > logs/audit.log 2>&1; \"$G\" --headless --path . -- --host --port 24671 --new --nosave --newmap --shot ext_places_story --quit-after-sec 300 < /dev/null > logs/story_test.log 2>&1; \"$G\" --path . -- --host --port 24671 --new --nosave --newmap --window 0,0,1280,720 --shot ext_places --quit-after-sec 330 < /dev/null > logs/tour.log 2>&1"
grep -E "\[mapaudit\] (ruins|mansion|wolfridge) |NEW MAP" logs/audit.log | cut -c1-220
python -I -c "
import json,io
d=json.load(io.open('shots/full/map_audit_new.json',encoding='utf-8'))
def walk(o):
    if isinstance(o,dict):
        if 'owner' in o and any(k in str(o.get('owner')) for k in ('Hollowbrook','Starfall')): yield o
        for v in o.values(): yield from walk(v)
    elif isinstance(o,list):
        for v in o: yield from walk(v)
seen=set()
for f in walk(d):
    k=(str(f.get('owner')),str(f.get('what'))[:90],str(f.get('pos')))
    if k in seen: continue
    seen.add(k); print('MINE', f.get('check',''), f.get('owner'), str(f.get('pos'))[:40], str(f.get('what'))[:140])
"
grep -E "\[places\]" logs/story_test.log logs/tour.log | grep -E "story|SELFTEST|STORY|tour done"
echo "unit: $(grep -E 'TESTS PASSED|TESTS FAILED' logs/unit.log)"; grep -E "^FAIL" logs/unit.log | head -5
for f in logs/unit.log logs/audit.log logs/story_test.log logs/tour.log; do echo "$f errors: $(grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' $f)"; done
