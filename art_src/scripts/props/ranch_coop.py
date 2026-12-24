# Grandpa's old hen coop with its run: broken (door off, three gaps in the run fence) and mended,
# plus the fence panel that closes one gap and the door. Blender 5.2:
#   blender -b -P art_src/scripts/props/ranch_coop.py -- [--pics]
# Out: assets/models/full/art/coop_broken.glb, coop_mended.glb, coop_fence_patch.glb, coop_door.glb
# Origin: ground, middle of the whole footprint (run + house). Front (run gate) = +Z in Godot.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

RX, RY0, RY1 = 2.5, -2.6, 1.0            # run: x -RX..RX, y RY0 (front) .. RY1 (house front)
HX0, HX1, HY0, HY1 = -1.1, 1.1, 1.0, 2.6  # house footprint
FL = 0.5                                  # house floor
WT = 1.62                                 # wall top
RIDGE = 2.3
GATE = (-0.5, 0.5)
FPOST = [-RX, -1.3, GATE[0], GATE[1], 1.3, RX]
SPOST = [RY0, -1.4, -0.2, RY1]
GAPS = [("front", 1.3, RX), ("left", -1.4, -0.2), ("right", -0.2, RY1)]   # coop_gap_1..3
FENCE_H = 1.08
OLD = ("old_wood", "old_wood2", "old_wood3")
PAINT = ("red_faded", "red_faded2", "barn_red2")


def panel(m, a, b, fresh=False, broken=False):
    """One fence panel from point a to b on the ground: two rails and vertical laths (the 'chicken lath')."""
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    ax = d.normalized()
    side = Vector((-ax.y, ax.x, 0))
    rail = "new_wood2" if fresh else "old_wood2"
    lath = ("new_wood", "new_wood2") if fresh else OLD
    if broken:
        # a stub of the top rail hangs from one post, laths lie in the snow
        m.board(a + Vector((0, 0, FENCE_H - 0.05)), a + ax * 0.55 + Vector((0, 0, 0.35)), 0.09, 0.05, rail, up=side, brk=(0, 0.1))
        for k in range(3):
            p = a + ax * (0.25 + k * 0.32) - side * (0.25 + 0.2 * k)
            m.board(p, p + ax * 0.15 - side * 0.6 + Vector((0, 0, 0.02 * k)), 0.06, 0.02, lath[k % len(lath)], up=(0, 0, 1))
        return
    for z in (0.14, FENCE_H - 0.05):
        m.board(a + Vector((0, 0, z)), b + Vector((0, 0, z)), 0.09, 0.05, rail, up=side, jitter=0.004)
    n = max(2, int(L / 0.14))
    for k in range(1, n):
        p = a + d * (k / n) + side * 0.035
        lean = 0.0 if fresh else m.rnd.uniform(-0.02, 0.02)
        m.box((0.05, 0.015, FENCE_H - 0.06), (p.x, p.y, (FENCE_H) * 0.5 + 0.02), lath[k % len(lath)], rot=(0, lean * 57, math.degrees(math.atan2(ax.y, ax.x))))


def post(m, x, y, h=FENCE_H + 0.12, col="old_dark"):
    m.box((0.1, 0.1, h), (x, y, h * 0.5), col, jitter=0.004, top_m="old_wood3")


def fence(m, mended):
    gaps = {g[0]: (g[1], g[2]) for g in GAPS}
    for x in FPOST:
        post(m, x, RY0)
    for y in SPOST[1:]:
        post(m, -RX, y)
        post(m, RX, y)
    for x in (-RX, RX):
        pass
    # front
    for (x0, x1) in zip(FPOST[:-1], FPOST[1:]):
        if (x0, x1) == GATE:
            continue
        g = gaps["front"]
        if abs(x0 - g[0]) < 0.01:
            if mended:
                panel(m, (x0, RY0, 0), (x1, RY0, 0), fresh=True)
            else:
                panel(m, (x0, RY0, 0), (x1, RY0, 0), broken=True)
            continue
        panel(m, (x0, RY0, 0), (x1, RY0, 0))
    for (sx, nm) in ((-RX, "left"), (RX, "right")):
        for (y0, y1) in zip(SPOST[:-1], SPOST[1:]):
            g = gaps[nm]
            a, b = (sx, y0, 0), (sx, y1, 0)
            if sx > 0:
                a, b = (sx, y1, 0), (sx, y0, 0)
            if abs(y0 - g[0]) < 0.01:
                panel(m, a, b, fresh=mended, broken=not mended)
            else:
                panel(m, a, b)
    # back short runs from the side fences to the house corners
    panel(m, (-RX, RY1, 0), (HX0, RY1, 0))
    panel(m, (HX1, RY1, 0), (RX, RY1, 0))
    # gate: a lath leaf on its hinges, shut, with a latch
    with m.at((GATE[0] + 0.05, RY0 - 0.03, 0.0)):
        w = GATE[1] - GATE[0] - 0.1
        for z in (0.16, 0.6, 1.02):
            m.box((w, 0.04, 0.08), (w * 0.5, 0, z), "old_wood2")
        m.board((0.05, -0.03, 0.2), (w - 0.05, -0.03, 0.98), 0.07, 0.03, "old_wood3", up=(0, -1, 0))
        k = 0
        x = 0.07
        while x < w - 0.03:
            m.box((0.05, 0.015, 0.92), (x, 0.03, 0.6), OLD[k % 3])
            x += 0.13
            k += 1
        m.box((0.12, 0.05, 0.03), (w + 0.02, -0.04, 0.62), "iron")


def house(m, mended):
    hw = (HX1 - HX0) * 0.5
    # legs and floor
    for x in (HX0 + 0.08, HX1 - 0.08):
        for y in (HY0 + 0.08, HY1 - 0.08):
            m.box((0.12, 0.12, FL), (x, y, FL * 0.5), "old_dark")
    m.box((HX1 - HX0 + 0.06, HY1 - HY0 + 0.06, 0.08), (0, (HY0 + HY1) * 0.5, FL - 0.02), "old_wood2", top_m="in_board")
    # clapboard walls (rows of 0.185), front wall has the pop hole, +X wall the person door, back a window
    rows = 6
    rh = (WT - FL) / rows
    pop = (-0.55, -0.2, FL, FL + 0.38)
    pdoor = (HY0 + 0.35, HY0 + 1.1)          # y range on the +X wall, up to WT - 0.1
    win = (-0.35, 0.35, FL + 0.55, FL + 0.95)
    for i in range(rows):
        z = FL + (i + 0.5) * rh
        col = PAINT[(i * 2) % 3]
        tilt = -6.0
        # front (y = HY0) and back (y = HY1)
        for (y, cut) in ((HY0, pop), (HY1, win)):
            spans = [(HX0 - 0.03, HX1 + 0.03)]
            if cut[2] - 0.05 < z < cut[3] + 0.05:
                spans = [(HX0 - 0.03, cut[0]), (cut[1], HX1 + 0.03)]
            for (a, b) in spans:
                out = -1 if y == HY0 else 1
                m.box((b - a, 0.025, rh + 0.03), ((a + b) * 0.5, y + out * 0.012, z), col, rot=(tilt * out * -1, 0, 0), jitter=0.004)
        for x in (HX0, HX1):
            spans = [(HY0 - 0.03, HY1 + 0.03)]
            if x == HX1 and z < WT - 0.1:
                spans = [(HY0 - 0.03, pdoor[0]), (pdoor[1], HY1 + 0.03)]
            for (a, b) in spans:
                out = -1 if x == HX0 else 1
                m.box((0.025, b - a, rh + 0.03), (x + out * 0.012, (a + b) * 0.5, z), PAINT[(i * 2 + 1) % 3], rot=(0, tilt * out, 0), jitter=0.004)
    # corner boards
    for x in (HX0, HX1):
        for y in (HY0, HY1):
            m.box((0.08, 0.08, WT - FL + 0.05), (x, y, (WT + FL) * 0.5), "trim")
    # gables (on the +-X walls) and roof (ridge along X)
    t = (RIDGE - WT) / ((HY1 - HY0) * 0.5)
    yc = (HY0 + HY1) * 0.5
    for x in (HX0 - 0.015, HX1 + 0.015):
        pts = [(x, HY0, WT), (x, HY1, WT), (x, yc, RIDGE - 0.05)]
        if x < 0:
            pts = pts[::-1]
        m.slab(pts, 0.03, "red_faded", side_m="trim")
        m.box((0.04, 0.16, 0.16), (x, yc, WT + 0.3), "hole")
    ov = 0.3
    for side in (-1, 1):
        y_e = yc + side * ((HY1 - HY0) * 0.5 + ov)
        z_e = WT - ov * t
        nrows = 4
        for r in range(nrows):
            f0, f1 = r / nrows, min(1.0, (r + 1.3) / nrows)
            ya, za = y_e + (yc - y_e) * f0, z_e + (RIDGE - z_e) * f0 + 0.03
            yb, zb = y_e + (yc - y_e) * f1, z_e + (RIDGE - z_e) * f1
            x0, x1 = HX0 - 0.3, HX1 + 0.3
            pieces = [(x0, x1)]
            if not mended and side < 0 and r == 1:
                pieces = [(x0, -0.2), (0.25, x1)]        # a few shingles gone on the front slope
            for (a, b) in pieces:
                q = [(a, ya, za), (b, ya, za), (b, yb, zb), (a, yb, zb)]
                if side > 0:
                    q = [q[1], q[0], q[3], q[2]]
                m.slab(q, 0.03, ("shingle", "shingle2", "shingle3")[(r + (side > 0)) % 3], side_m="shingle3", bot_m="old_wood2", jitter=0.004)
    m.board((HX0 - 0.32, yc, RIDGE + 0.02), (HX1 + 0.32, yc, RIDGE + 0.02), 0.18, 0.05, "old_dark")
    # pop hole frame, its slide-up hatch, the ramp with cleats down into the run
    m.box((pop[1] - pop[0] + 0.1, 0.04, 0.05), ((pop[0] + pop[1]) * 0.5, HY0 - 0.03, pop[3] + 0.02), "old_dark")
    m.box((pop[1] - pop[0] - 0.02, 0.03, 0.34), ((pop[0] + pop[1]) * 0.5, HY0 - 0.05, pop[3] + 0.22), "old_wood3")
    m.box((pop[1] - pop[0] - 0.02, 0.02, pop[3] - pop[2] - 0.02), ((pop[0] + pop[1]) * 0.5, HY0 + 0.02, (pop[2] + pop[3]) * 0.5), "hole")
    rx = (pop[0] + pop[1]) * 0.5
    m.board((rx, HY0 - 0.02, FL), (rx, HY0 - 1.15, 0.03), 0.34, 0.03, "old_wood2", up=(0, -0.4, 1))
    for k in range(5):
        f = (k + 0.5) / 5
        m.box((0.32, 0.03, 0.025), (rx, HY0 - 0.02 - 1.13 * f, FL - (FL - 0.03) * f + 0.03), "old_dark")
    # back window with wire (bars)
    m.box((win[1] - win[0], 0.02, win[3] - win[2]), (0, HY1 - 0.01, (win[2] + win[3]) * 0.5), "hole")
    for k in range(4):
        m.box((0.02, 0.03, win[3] - win[2]), (win[0] + (k + 0.5) * (win[1] - win[0]) / 4, HY1 + 0.03, (win[2] + win[3]) * 0.5), "wire")
    for z in (win[2], win[3]):
        m.box((win[1] - win[0] + 0.1, 0.05, 0.05), (0, HY1 + 0.03, z), "old_dark")
    # the doorway on the +X side (dark inside) and its frame
    m.box((0.02, pdoor[1] - pdoor[0], WT - 0.1 - FL), (HX1 - 0.01, (pdoor[0] + pdoor[1]) * 0.5, (WT - 0.1 + FL) * 0.5), "hole")
    for y in pdoor:
        m.box((0.05, 0.06, WT - FL), (HX1 + 0.03, y, (WT + FL) * 0.5), "old_dark")
    m.box((0.05, pdoor[1] - pdoor[0] + 0.1, 0.06), (HX1 + 0.03, (pdoor[0] + pdoor[1]) * 0.5, WT - 0.08), "old_dark")
    m.box((0.32, 0.5, 0.06), (HX1 + 0.2, (pdoor[0] + pdoor[1]) * 0.5, 0.3), "old_wood2")         # a step block
    m.box((0.3, 0.4, 0.27), (HX1 + 0.2, (pdoor[0] + pdoor[1]) * 0.5, 0.135), "stone2")
    # nest box bolted to the -X wall, lid sloping down outward
    nb = (HX0 - 0.42, HX0, HY0 + 0.25, HY1 - 0.25, FL + 0.08, FL + 0.5)
    m.box((nb[1] - nb[0], nb[3] - nb[2], nb[5] - nb[4]), ((nb[0] + nb[1]) * 0.5, (nb[2] + nb[3]) * 0.5, (nb[4] + nb[5]) * 0.5), "old_wood", jitter=0.004)
    m.slab([(nb[0] - 0.05, nb[2] - 0.04, nb[5] - 0.02), (nb[0] - 0.05, nb[3] + 0.04, nb[5] - 0.02), (nb[1], nb[3] + 0.04, nb[5] + 0.16), (nb[1], nb[2] - 0.04, nb[5] + 0.16)],
           0.03, "shingle2", side_m="old_dark")
    for y in (nb[2] + 0.1, nb[3] - 0.1):
        m.board((nb[0] + 0.1, y, nb[4]), (HX0 - 0.02, y, nb[4] - 0.25), 0.05, 0.05, "old_dark", up=(0, 1, 0))
    m.box((0.03, 0.12, 0.05), (nb[0] - 0.02, (nb[2] + nb[3]) * 0.5, nb[5] - 0.1), "iron")
    # inside: straw on the floor and a roost bar
    m.slab([(HX0 + 0.05, HY0 + 0.05, FL + 0.04), (HX1 - 0.05, HY0 + 0.05, FL + 0.04), (HX1 - 0.05, HY1 - 0.05, FL + 0.04), (HX0 + 0.05, HY1 - 0.05, FL + 0.04)],
           0.02, "in_straw")
    m.log((HX0 + 0.05, yc + 0.3, FL + 0.6), (HX1 - 0.05, yc + 0.3, FL + 0.6), 0.03, "old_wood3", seg=5)


def troughs(m):
    # wooden feed trough on legs and a galvanised water pan, inside the run
    with m.at((-1.5, -1.2, 0.0), (0, 0, 8)):
        m.prism([(-0.13, 0.0), (0.13, 0.0), (0.2, 0.18), (-0.2, 0.18)], 0.9, (0, 0, 0.12), "old_wood2", rot=(0, 0, 90), side_m="old_dark")
        for y in (-0.38, 0.38):
            m.box((0.45, 0.05, 0.12), (0, y, 0.06), "old_dark")
        m.box((0.3, 0.8, 0.02), (0, 0, 0.29), "hole")
    m.cyl(0.32, 0.36, 0.14, (1.4, -1.0, 0.0), "steel", seg=12, cap_m="hole")
    m.cyl(0.29, 0.29, 0.005, (1.4, -1.0, 0.135), "water", seg=12)


def coop_door(m, hung):
    pdoor = (HY0 + 0.35, HY0 + 1.1)
    w = pdoor[1] - pdoor[0] - 0.03
    h = WT - 0.12 - FL
    cols = ("new_wood", "new_wood2") if hung else OLD
    if hung:
        m.part("door", origin=(HX1 + 0.04, pdoor[0] + 0.015, FL))
        with m.at((HX1 + 0.04, pdoor[0] + 0.015, FL)):
            for k in range(3):
                m.box((0.035, w / 3 - 0.01, h), (0, (k + 0.5) * w / 3, h * 0.5), cols[k % 2], jitter=0.003)
            for z in (0.18, h - 0.18):
                m.box((0.03, w - 0.06, 0.1), (0.03, w * 0.5, z), "new_wood2")
            m.board((0.03, 0.08, 0.25), (0.03, w - 0.08, h - 0.25), 0.09, 0.03, "new_wood2", up=(1, 0, 0))
            m.box((0.05, 0.12, 0.04), (0.05, w - 0.1, h * 0.5), "iron")
        m.part("body")
    else:
        m.part("door_old", origin=(HX1 + 0.9, HY0 - 0.2, 0.0))
        with m.at((HX1 + 0.9, HY0 - 0.2, 0.03), (0, 0, 22)):
            for k in range(3):
                m.box((h * (0.9 if k == 2 else 1.0), w / 3 - 0.01, 0.035), (h * 0.5 * (0.9 if k == 2 else 1.0), (k + 0.5) * w / 3, 0.0), cols[k], jitter=0.004)
            for x in (0.18, h - 0.18):
                m.box((0.1, w - 0.06, 0.03), (x, w * 0.5, 0.03), "old_dark")
        m.part("body")


def coop(name, mended, only=None):
    m = P.Model(name)
    if only == "patch":
        m.part("panel")
        panel(m, (-0.6, 0, 0), (0.6, 0, 0), fresh=True)
        m.save()
        return m
    if only == "door":
        coop_door(m, True)
        m.parts = [p for p in m.parts if p.name == "door"]
        m.save()
        return m
    house(m, mended)
    fence(m, mended)
    troughs(m)
    coop_door(m, mended)
    # snow piled at the fence foot and against the house
    for k, (x, y, sx, sy) in enumerate(((-2.0, -2.4, 1.6, 0.6), (2.2, 0.4, 0.6, 1.4), (0.0, 2.75, 2.6, 0.5))):
        m.mound((sx, sy, 0.22), (x, y, 0.0), "snow", seed=60 + k, seg=8)
    for (a, b, c) in ((((-RX, RY0), (RX, RY0))), (((-RX, RY0), (-RX, RY1))), (((RX, RY0), (RX, RY1)))) if False else ():
        pass
    m.col((HX1 - HX0, HY1 - HY0, WT), (0, (HY0 + HY1) * 0.5, WT * 0.5))
    for (x0, x1) in ((-RX, GATE[0]), (GATE[1], RX)):
        m.col((x1 - x0, 0.1, FENCE_H), ((x0 + x1) * 0.5, RY0, FENCE_H * 0.5))
    for x in (-RX, RX):
        m.col((0.1, RY1 - RY0, FENCE_H), (x, (RY0 + RY1) * 0.5, FENCE_H * 0.5))
    m.anchor("coop_gap_1", ((GAPS[0][1] + GAPS[0][2]) * 0.5, RY0, 0.0))
    m.anchor("coop_gap_2", (-RX, (GAPS[1][1] + GAPS[1][2]) * 0.5, 0.0))
    m.anchor("coop_gap_3", (RX, (GAPS[2][1] + GAPS[2][2]) * 0.5, 0.0))
    m.anchor("coop_door", (HX1 + 0.7, HY0 + 0.72, 0.0))
    m.anchor("coop_eggs", (HX0 - 0.75, (HY0 + HY1) * 0.5, 0.0))
    m.anchor("coop_gate", (0.0, RY0 - 0.6, 0.0))
    m.anchor("feed_trough", (-1.5, -1.2, 0.0))
    m.anchor("water_trough", (1.4, -1.0, 0.0))
    m.save()
    return m


if __name__ == "__main__":
    P.reset()
    coop("coop_broken", False)
    coop("coop_mended", True)
    coop("coop_fence_patch", True, only="patch")
    coop("coop_door", True, only="door")
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        fit = ((0.0, 0.0, 0.9), 3.4)
        for nm in ("coop_broken", "coop_mended"):
            P.pics(nm, cam, fit=fit)
        P.pics("coop_fence_patch", cam)
        P.lineup(["coop_broken", "coop_mended"], cam, "coop_states", fit,
                 views=(("front34", (0.8, -1.0, 0.55)), ("back34", (-0.8, 1.0, 0.6))))
