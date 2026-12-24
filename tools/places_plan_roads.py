"""Roads near Hollowbrook and Starfall: which edges cross the ruin fence, where the lane runs."""
import io, json, math, sys

d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
nodes = {n["id"]: n for n in d["nodes"]}
fence = None
for f in d["features"]:
    if f["id"] == "ruin_fence":
        fence = f["pts"]


def seg_x(a, b, c, e):
    # intersection of segment ab and ce
    d1 = (b[0] - a[0], b[1] - a[1])
    d2 = (e[0] - c[0], e[1] - c[1])
    den = d1[0] * d2[1] - d1[1] * d2[0]
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * d2[1] - (c[1] - a[1]) * d2[0]) / den
    u = ((c[0] - a[0]) * d1[1] - (c[1] - a[1]) * d1[0]) / den
    if 0 <= t <= 1 and 0 <= u <= 1:
        return (a[0] + d1[0] * t, a[1] + d1[1] * t, t, u)
    return None


print("edge keys:", list(d["edges"][0].keys()))
for e in d["edges"]:
    pts = e.get("pts") or []
    name = e.get("name", "")
    if not pts:
        continue
    near = any(1550 < p[0] < 2000 and -1250 < p[1] < -300 for p in pts)
    if not near:
        continue
    print("EDGE", e.get("id"), name, e.get("cls", e.get("class")), "n", len(pts), "first", pts[0][:2], "last", pts[-1][:2])
    for i in range(len(pts) - 1):
        for j in range(len(fence)):
            x = seg_x(pts[i], pts[i + 1], fence[j], fence[(j + 1) % len(fence)])
            if x:
                print("   crosses fence edge", j, "at", round(x[0], 1), round(x[1], 1))
for k in ("rail",):
    r = d.get(k)
    if isinstance(r, list):
        for line in r:
            pts = line.get("pts", []) if isinstance(line, dict) else line
            if any(1550 < p[0] < 2000 and -1250 < p[1] < -300 for p in pts):
                print("RAIL", (line.get("id") if isinstance(line, dict) else ""), len(pts), pts[:2], pts[-2:])
                for i in range(len(pts) - 1):
                    for j in range(len(fence)):
                        x = seg_x(pts[i], pts[i + 1], fence[j], fence[(j + 1) % len(fence)])
                        if x:
                            print("   rail crosses fence edge", j, "at", round(x[0], 1), round(x[1], 1))
    elif isinstance(r, dict):
        print("rail dict keys", list(r.keys()))
print("reserved:", [x for x in d.get("reserved", []) if "sf" in json.dumps(x) or "hb" in json.dumps(x) or "starfall" in json.dumps(x).lower()][:5])
print("parking near:", [p for p in d.get("parking", []) if isinstance(p, dict) and 1550 < float(p.get("x", 0)) < 2000][:5])
