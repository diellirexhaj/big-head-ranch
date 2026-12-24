"""Plan check (first written by the ground builder as tools/mapb_steps.py): does the road height of MapPlan.height()
jump? Scans every carriageway on a 0.5 m grid with the plan's own arithmetic (tools/map_height.py, line for line the
same as MapPlan.road_height()) and reports places where the road height changes by more than 2 cm between two
carriageway points 0.25 m apart beyond what the nearest road's own grade gives (a 9 % lane climbs 2.25 cm in 25 cm
without any step).     Usage: python tools/map_steps.py [x0 z0 x1 z1]     (from the project folder)"""
import math
import sys

from map_height import P, d, road_height

if __name__ == "__main__":
    area = [float(v) for v in sys.argv[1:5]] if len(sys.argv) >= 5 else None
    steps = []
    raw_n = 0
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
                y0 = road_height(x, z)
                if y0 is None or not y0[1]:
                    continue
                q = P[y0[2]]
                ql = math.hypot(q[3] - q[0], q[4] - q[1])
                g = (q[5] - q[2]) / ql if ql > 1e-3 else 0.0
                qu = ((q[3] - q[0]) / ql, (q[4] - q[1]) / ql) if ql > 1e-3 else (0.0, 0.0)
                for ddx, ddz in ((0.25, 0.0), (0.0, 0.25)):
                    y1 = road_height(x + ddx, z + ddz)
                    if y1 is None or not y1[1]:
                        continue
                    raw = abs(y1[0] - y0[0])
                    if raw > 0.02:
                        raw_n += 1
                    # a step = the change that the road's own grade does not explain
                    j = abs(y1[0] - y0[0] - g * (qu[0] * ddx + qu[1] * ddz))
                    if j > 0.02:
                        nd = min(math.hypot(n["x"] - x, n["z"] - z) for n in d["nodes"])
                        steps.append((j, x, z, nd, P[y0[2]][8], P[y1[2]][8]))
    steps.sort(reverse=True)
    print("points on carriageways checked: %d; height changes > 2 cm within 25 cm (grade included): %d" % (len(seen), raw_n))
    print("STEPS: places where the road height changes > 2 cm within 25 cm more than the road's own grade explains: %d" % len(steps))
    print("  of them > 5 cm: %d, > 10 cm: %d, > 20 cm: %d; within 30 m of a junction: %d" % (
        len([s for s in steps if s[0] > 0.05]), len([s for s in steps if s[0] > 0.1]), len([s for s in steps if s[0] > 0.2]), len([s for s in steps if s[3] < 30])))
    for s in steps[:10]:
        print("  jump %.3f m at (%.1f, %.1f), nearest junction %.0f m, between edge %d and edge %d" % s)
