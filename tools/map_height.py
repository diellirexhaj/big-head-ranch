"""The ROAD and PAD parts of MapPlan.height() (scripts/mapplan/map_plan.gd), line for line, for the plan checks
tools/map_steps.py and tools/map_pads.py (first written by the ground builder as mapb_steps / mapb_pads).

Road height (MapPlan.road_height): every road piece whose corridor edge lies within BLEND (6 m) of the nearest
piece's corridor edge shares the height, weighted (nearest + BLEND - its own)^2; each piece gives the height of its
centre line at the point's projection, carried on along the piece's own grade up to EXTRA (3 m) past its ends.
One road, straight and at one grade: exactly the old height. Where the nearest piece changes: no step.
Pads: among the level lots whose building box is within 8 m, the boxes within PAD_FLAT (1.5 m) of the nearest box
share the pad height, weighted (nearest + 1.5 - its own)^2: inside its own box a lot's pad always wins, whatever
the order of the lots. The level weight near a road corridor rises from 0 at the corridor edge to 1 at the box.
"""
import io
import json
import math
from collections import defaultdict

d = json.load(io.open("data/map_plan.json", encoding="utf-8"))
cls = d["classes"]
CELL, REACH = 40.0, 56.0
BLEND, EXTRA, ROUND = 6.0, 3.0, 1.0
PAD_LIFT, PAD_FLAT, PAD_ROAD = 0.12, 1.5, 2.0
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
grid = defaultdict(list)
for r, p in enumerate(P):
    for ix in range(math.floor((min(p[0], p[3]) - REACH) / CELL), math.floor((max(p[0], p[3]) + REACH) / CELL) + 1):
        for iz in range(math.floor((min(p[1], p[4]) - REACH) / CELL), math.floor((max(p[1], p[4]) + REACH) / CELL) + 1):
            grid[(ix, iz)].append(r)


def _proj(r, x, z):
    ax, az, _, bx, bz, _, hw, cor, _ = P[r]
    dx, dz = bx - ax, bz - az
    l2 = dx * dx + dz * dz
    tu = ((x - ax) * dx + (z - az) * dz) / l2 if l2 > 1e-6 else 0.0
    t = min(max(tu, 0.0), 1.0)
    dd = math.hypot(x - (ax + dx * t), z - (az + dz * t))
    return tu, t, dd, l2


def near(x, z):
    """the nearest piece by (distance - corridor half width): row, distance to its centre line, t, best"""
    best, bi, bd, bt = math.inf, -1, 0.0, 0.0
    for r in grid.get((math.floor(x / CELL), math.floor(z / CELL)), []):
        tu, t, dd, _ = _proj(r, x, z)
        if dd - P[r][7] < best:
            best, bi, bd, bt = dd - P[r][7], r, dd, t
    return bi, bd, bt, best


def road_height(x, z):
    """MapPlan.road_height(): None far from roads; else (height, on the carriageway, nearest row)"""
    bi, bd, bt, best = near(x, z)
    if bi < 0 or best >= REACH:
        return None
    rows = grid.get((math.floor(x / CELL), math.floor(z / CELL)), [])
    best_s = min(math.sqrt(_proj(r, x, z)[2] ** 2 + ROUND * ROUND) - P[r][7] for r in rows)
    lim = best_s + BLEND
    sw = sy = 0.0
    for r in grid.get((math.floor(x / CELL), math.floor(z / CELL)), []):
        tu, t, dd, l2 = _proj(r, x, z)
        rel = math.sqrt(dd * dd + ROUND * ROUND) - P[r][7]
        if rel >= lim:
            continue
        w = (lim - rel) ** 2
        te = tu
        if l2 > 1e-6:
            e = EXTRA / math.sqrt(l2)
            te = min(max(tu, -e), 1.0 + e)
        sy += w * (P[r][2] + (P[r][5] - P[r][2]) * te)
        sw += w
    y = sy / sw if sw > 0 else P[bi][2] + (P[bi][5] - P[bi][2]) * bt
    return y, bd <= P[bi][6], bi


# ------------------------------------------------------------------ pads
LOTS = d["lots"]
B = []   # bx bz fx fz hw hd pad level id
for l in LOTS:
    b = l["bld"]
    B.append((b["x"], b["z"], l["face"][0], l["face"][1], b["w"] * 0.5, b["d"] * 0.5, l["y"] + PAD_LIFT, bool(l.get("level", True)), l["id"]))
lot_grid = defaultdict(list)
for i, b in enumerate(B):
    rr = b[4] + b[5] + 8.0
    for ix in range(math.floor((b[0] - rr) / CELL), math.floor((b[0] + rr) / CELL) + 1):
        for iz in range(math.floor((b[1] - rr) / CELL), math.floor((b[1] + rr) / CELL) + 1):
            lot_grid[(ix, iz)].append(i)


def box_d(i, x, z):
    bx, bz, fx, fz, hw, hd = B[i][:6]
    dx, dz = x - bx, z - bz
    u = max(abs(dx * fz - dz * fx) - hw, 0.0)
    v = max(abs(dx * fx + dz * fz) - hd, 0.0)
    return math.hypot(u, v)


def sstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def pad_line(h, x, z, cor_d):
    """the pad part of MapPlan.height(): h before it, cor_d = distance to the nearest road corridor's edge"""
    if cor_d <= 0.0:
        return h
    near_b = [(box_d(i, x, z), i) for i in lot_grid.get((math.floor(x / CELL), math.floor(z / CELL)), []) if B[i][7]]
    near_b = [(bd, i) for bd, i in near_b if bd < 8.0]
    if not near_b:
        return h
    bmin = min(bd for bd, _ in near_b)
    lim = bmin + PAD_FLAT
    sw = sp = sc = 0.0
    road_w = sstep(PAD_ROAD + 4.0, PAD_ROAD + 8.0, cor_d)
    e_out = max(cor_d - PAD_ROAD, 0.0)
    for bd, i in near_b:
        if bd >= lim:
            continue
        w = (lim - bd) ** 2
        pw = max(road_w, sstep(0.0, 1.0, e_out / max(e_out + bd, 0.001)))
        sw += w
        sp += w * B[i][6]
        sc += w * (1.0 - sstep(PAD_FLAT, 8.0, bd)) * pw
    return h + (sp / sw - h) * (sc / sw)
