"""mapd seat: quick look at the plan's lots (no game needed). python tools/dev/mapd_lots.py [x0 z0 x1 z1]"""
import io, json, sys, collections

d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
lots = d["lots"]
r = [float(v) for v in sys.argv[1:5]] if len(sys.argv) >= 5 else None
kinds = collections.Counter()
dist = collections.Counter()
for l in lots:
    kinds[l["kind"]] += 1
    dist[(l.get("district", ""), l["kind"])] += 1
print("lots", len(lots), dict(kinds))
for k, v in sorted(dist.items()):
    print("  ", k, v)
print("keys", sorted(lots[0].keys()))
if r:
    for l in lots:
        if r[0] <= l["x"] <= r[2] and r[1] <= l["z"] <= r[3]:
            print(l["id"], l["kind"], l.get("use"), l.get("address"), "x%.0f z%.0f yaw%.2f w%.0f d%.0f y%.2f" % (l["x"], l["z"], l["yaw"], l["w"], l["d"], l["y"]), "bld", l["bld"], "level", l.get("level"))
