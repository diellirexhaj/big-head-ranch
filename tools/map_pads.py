"""Plan check (first written by the ground builder as tools/mapb_pads.py): is MapPlan.height() level under every
building box? Inside a level lot's box the ground must be the lot's y + 0.12 (PAD_LIFT) whatever the land, the
other lots' blends and the order of the lots (tools/map_height.py, line for line MapPlan's pad arithmetic).
Usage: python tools/map_pads.py     (from the project folder)"""
from map_height import B, near, pad_line

off = []
in_road = []
for i, b in enumerate(B):
    if not b[7]:
        continue
    bx, bz, fx, fz, hw, hd, pad = b[:7]
    worst = 0.0
    n = 6
    for a in range(-n, n + 1):
        for c in range(-n, n + 1):
            lx, lz = hw * a / n, hd * c / n
            x = bx + lx * fz + lz * fx
            z = bz - lx * fx + lz * fz
            r, dd, _, best = near(x, z)
            cor_d = best if r >= 0 else 1000.0
            if cor_d <= 0.0:
                in_road.append(b[8])
                break
            for land in (pad + 1.7, pad - 2.3):   # whatever the land does, the box stays level
                worst = max(worst, abs(pad_line(land, x, z, cor_d) - pad))
    if worst > 0.01:
        off.append((worst, b[8]))
off.sort(reverse=True)
lv = sum(1 for b in B if b[7])
print("level lots: %d; boxes not level (> 1 cm) under their building: %d, worst %.3f m" % (lv, len(off), off[0][0] if off else 0.0))
for w, i in off[:8]:
    print("  %.3f m  lot %s" % (w, i))
print("boxes reaching into a road corridor: %d %s" % (len(set(in_road)), sorted(set(in_road))[:6]))
