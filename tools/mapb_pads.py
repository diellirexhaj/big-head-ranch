"""Test tool (map package B): is MapPlan.height() level under every building box?
Inside a level lot's box the plan says: ground = the lot's y + 0.12 (PAD_LIFT). The pad lines of MapPlan.height() are
applied lot after lot, so a LATER lot whose 8 m blend reaches into an earlier lot's box pulls that box off level,
and a box within 1.2 m of a road corridor is only partly levelled (pad_w). This reports both, per lot, from the JSON.
Usage: python tools/mapb_pads.py"""
import io, json, math, sys
sys.path.insert(0, "tools")
from mapb_steps import near, P  # noqa: E402  (same piece list and nearest-piece rule as MapPlan)

d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
lots = d["lots"]
B = []
for l in lots:
    b = l["bld"]
    B.append((b["x"], b["z"], l["face"][0], l["face"][1], b["w"] * 0.5, b["d"] * 0.5, l["y"] + 0.12, bool(l.get("level", True)), l["id"]))


def box_d(i, x, z):
    bx, bz, fx, fz, hw, hd = B[i][:6]
    dx, dz = x - bx, z - bz
    u = max(abs(dx * fz - dz * fx) - hw, 0.0)
    v = max(abs(dx * fx + dz * fz) - hd, 0.0)
    return math.hypot(u, v)


def sstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


off = []
near_road = []
for i, b in enumerate(B):
    if not b[7]:
        continue
    bx, bz, fx, fz, hw, hd, pad = b[:7]
    worst, worst_road = 0.0, 0.0
    others = [j for j in range(i + 1, len(B)) if B[j][7] and math.hypot(B[j][0] - bx, B[j][1] - bz) < hw + hd + B[j][4] + B[j][5] + 10]
    n = 6
    for a in range(-n, n + 1):
        for c in range(-n, n + 1):
            lx, lz = hw * a / n, hd * c / n
            x = bx + lx * fz + lz * fx
            z = bz - lx * fx + lz * fz
            r, dd, _ = near(x, z)
            cor_d = dd - P[r][7] if r >= 0 else 1000.0
            if cor_d < 1.2:
                worst_road = max(worst_road, 1.2 - max(cor_d, 0.0))
            pw = sstep(0.0, 1.2, cor_d)
            h = pad  # this lot's line leaves exactly its pad (weight 1 inside its own box when pw = 1)
            for j in others:
                bdj = box_d(j, x, z)
                if bdj < 8.0:
                    h = h + (B[j][6] - h) * (1.0 - sstep(1.5, 8.0, bdj)) * pw
            worst = max(worst, abs(h - pad))
    if worst > 0.01:
        off.append((worst, b[8]))
    if worst_road > 0.0:
        near_road.append((worst_road, b[8]))
off.sort(reverse=True)
near_road.sort(reverse=True)
lv = sum(1 for b in B if b[7])
print("level lots: %d; boxes pulled off level by a later lot's pad blend (> 1 cm): %d, worst %.3f m" % (lv, len(off), off[0][0] if off else 0.0))
for w, i in off[:8]:
    print("  %.3f m  lot %s" % (w, i))
print("boxes reaching within 1.2 m of a road corridor (only partly levelled there): %d" % len(near_road))
for w, i in near_road[:5]:
    print("  %.2f m into the 1.2 m band  lot %s" % (w, i))
