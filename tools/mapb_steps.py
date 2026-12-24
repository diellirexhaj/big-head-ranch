"""Test tool (map package B): where does the ROAD part of MapPlan.height() jump?
Same arithmetic as MapPlan._near() + the corridor line of MapPlan.height(): the nearest piece by (distance - corridor
half width), the road height lerped along that piece. Scans every carriageway (where the road surface lies) on a
0.5 m grid and reports places where the road height changes by more than 2 cm between two points 0.25 m apart.
Usage: python tools/mapb_steps.py [x0 z0 x1 z1]"""
import io, json, math, sys
from collections import defaultdict

d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
cls = d["classes"]
P = []  # ax az ay bx bz by hw cor edge
for e in d["edges"]:
    c = cls[e["cls"]]
    hw = float(c.get("w", 8.0)) * 0.5
    cor = hw + float(c.get("walk", 0.0)) + float(c.get("buffer", 0.0))
    pts = e["pts"]
    for i in range(len(pts) - 1):
        P.append((pts[i][0], pts[i][1], pts[i][2], pts[i + 1][0], pts[i + 1][1], pts[i + 1][2], hw, cor, e["id"]))
for ci in d.get("circles", []):
    P.append((ci["x"], ci["z"], ci["y"], ci["x"], ci["z"], ci["y"], ci["r"], ci["r"] + 2.0, -1))
CELL, REACH = 40.0, 56.0
grid = defaultdict(list)
for r, p in enumerate(P):
    for ix in range(math.floor((min(p[0], p[3]) - REACH) / CELL), math.floor((max(p[0], p[3]) + REACH) / CELL) + 1):
        for iz in range(math.floor((min(p[1], p[4]) - REACH) / CELL), math.floor((max(p[1], p[4]) + REACH) / CELL) + 1):
            grid[(ix, iz)].append(r)


def near(x, z):
    best, bi, bd, bt = math.inf, -1, 0.0, 0.0
    for r in grid.get((math.floor(x / CELL), math.floor(z / CELL)), []):
        ax, az, _, bx, bz, _, hw, cor, _ = P[r]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        t = 0.0
        if l2 > 1e-6:
            t = min(max(((x - ax) * dx + (z - az) * dz) / l2, 0.0), 1.0)
        dd = math.hypot(x - (ax + dx * t), z - (az + dz * t))
        if dd - cor < best:
            best, bi, bd, bt = dd - cor, r, dd, t
    return bi, bd, bt


def road_y(x, z):
    i, dd, t = near(x, z)
    if i < 0:
        return None
    p = P[i]
    return p[2] + (p[5] - p[2]) * t, dd <= p[6], i


if __name__ == "__main__":
    area = [float(v) for v in sys.argv[1:5]] if len(sys.argv) >= 5 else None
    nodes = {n["id"]: n for n in d["nodes"]}
    steps = []
    seen = set()
    for r, p in enumerate(P):
        ax, az, _, bx, bz, _, hw, cor, eid = p
        L = math.hypot(bx - ax, bz - az)
        ux, uz = ((bx - ax) / L, (bz - az) / L) if L > 0 else (1.0, 0.0)
        nx, nz = -uz, ux
        n_along = max(1, int(L / 0.5))
        for a in range(n_along + 1):
            for b in range(-int(hw / 0.5), int(hw / 0.5) + 1):
                x = ax + ux * a * 0.5 + nx * b * 0.5
                z = az + uz * a * 0.5 + nz * b * 0.5
                if area and not (area[0] <= x <= area[2] and area[1] <= z <= area[3]):
                    continue
                key = (round(x * 2), round(z * 2))
                if key in seen:
                    continue
                seen.add(key)
                y0 = road_y(x, z)
                if y0 is None or not y0[1]:
                    continue
                for ddx, ddz in ((0.25, 0.0), (0.0, 0.25)):
                    y1 = road_y(x + ddx, z + ddz)
                    if y1 is None or not y1[1]:
                        continue
                    j = abs(y1[0] - y0[0])
                    if j > 0.02:
                        nd = min(math.hypot(n["x"] - x, n["z"] - z) for n in d["nodes"])
                        steps.append((j, x, z, nd, P[y0[2]][8], P[y1[2]][8]))
    steps.sort(reverse=True)
    print("points on carriageways checked: %d; places where the road height jumps > 2 cm within 25 cm: %d" % (len(seen), len(steps)))
    big = [s for s in steps if s[0] > 0.05]
    print("  of them > 5 cm: %d, > 10 cm: %d, > 20 cm: %d; within 30 m of a junction: %d" % (
        len(big), len([s for s in steps if s[0] > 0.1]), len([s for s in steps if s[0] > 0.2]), len([s for s in steps if s[3] < 30])))
    for s in steps[:10]:
        print("  jump %.3f m at (%.1f, %.1f), nearest junction %.0f m, between edge %d and edge %d" % s)
