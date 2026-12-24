"""rh1 seat: print the plan's pads for the town places this seat re-houses (id, lot, address, centre, yaw, bld, face, door, y)."""
import io, json, math, sys

IDS = sys.argv[1:] or ["general", "diner", "post", "bank", "clothes", "market", "casino", "arcade", "bank_hq", "cityhall",
                       "hotel", "clinic", "tuning", "garage", "gas2", "gas", "chapel", "library", "watertower", "toyworks",
                       "radio", "xmasmarket", "funfair", "windmillgreen", "snowmanpark", "coffee", "toys", "realty",
                       "station", "gift1", "gift2", "gift3", "gift4", "gift5"]
d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
lots = {l["id"]: l for l in d["lots"]}
places = {p["id"]: p for p in d["places"]}
for pid in IDS:
    p = places.get(pid)
    if not p:
        print(pid, "NOT IN PLAN")
        continue
    l = lots[p["lot"]]
    print("%-13s lot=%-10s %-26s c=(%.1f,%.1f) yaw=%.3f(%.0fdeg) w=%.1f d=%.1f bld=%s face=%s door=%s y=%.2f kind=%s level=%s" % (
        pid, l["id"], l["address"], l["x"], l["z"], l["yaw"], math.degrees(l["yaw"]), l["w"], l["d"], l.get("bld"),
        [round(v, 2) for v in l["face"]], [round(v, 1) for v in l["door"]], l["y"], l["kind"], l.get("level")))
