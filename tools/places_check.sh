#!/bin/bash
# Places seat: import, picture tour (window) and the new-map audit in ONE queue slot.
cd "/c/rg-wt/places" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
bash /e/rg-wt/gslot.sh places bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import_c.log 2>&1; \"$G\" --path . -- --host --port 24671 --new --nosave --newmap --window 0,0,1280,720 --shot ext_places --quit-after-sec 330 < /dev/null > logs/tour.log 2>&1; \"$G\" --headless --path . -- --host --port 24671 --new --nosave --newmap --shot mapaudit --quit-after-sec 600 < /dev/null > logs/audit.log 2>&1"
grep -E "\[places\] (SELFTEST|tour done)" logs/tour.log
grep -E "\[mapaudit\] (ruins|mansion|wolfridge) " logs/audit.log | cut -c1-200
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
for f in logs/tour.log logs/audit.log; do echo "$f errors: $(grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' $f)"; done
