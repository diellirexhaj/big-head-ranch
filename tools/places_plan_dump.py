"""Print the map plan rows that the places seat builds on: Hollowbrook district, its lots, the mansion pad, spots."""
import io, json, sys

d = json.load(io.open(sys.argv[1] if len(sys.argv) > 1 else "data/map_plan.json", encoding="utf-8"))
print("top keys:", list(d.keys()))
for k in ("districts", "wild"):
    for r in d.get(k, []):
        if isinstance(r, dict) and any(s in json.dumps(r)[:400].lower() for s in ("hollow", "starfall", "wolf", "mansion")):
            rr = dict(r)
            if "poly" in rr:
                rr["poly"] = "%d pts %s" % (len(rr["poly"]), rr["poly"][:4])
            print(k, json.dumps(rr)[:600])
for p in d.get("places", []):
    if any(s in json.dumps(p).lower() for s in ("hb_", "ruin", "mansion", "starfall", "hollow")):
        print("place", json.dumps(p)[:500])
lots = d.get("lots", [])
print("lots total", len(lots))
n = 0
for l in lots:
    if l.get("district") == "hollowbrook" or "ruin" in json.dumps(l).lower() or "mansion" in json.dumps(l).lower():
        n += 1
        if n <= 60:
            print("lot", json.dumps(l)[:400])
print("hollowbrook-ish lots", n)
sp = d.get("spots", {})
for k, v in sp.items():
    if k.startswith(("hb_", "sf_", "hide_", "ridge")):
        print("spot", k, v)
for f in d.get("features", []):
    if any(s in json.dumps(f).lower() for s in ("hollow", "starfall", "sf_", "hb_", "mansion", "lane", "fence", "gate")):
        print("feature", json.dumps(f)[:400])
for f in d.get("flats", []):
    print("flat", f) if any(s in json.dumps(f).lower() for s in ("sf", "starfall", "hb")) else None
