# The 12 MUST cozy furniture pieces (design 11.4) in a warm cabin style: wood stove, sofa, armchair, three rugs,
# floor lamp, radio, cook stove, table, chair, pantry shelf, single bed, chest. Blender 5.2:
#   blender -b -P art_src/scripts/props/furniture.py -- [--pics] [names...]
# Out: assets/models/full/art/furn_<name>.glb - origin on the floor at the middle, the side you USE faces +Z in
# Godot (-Y here), the back goes against a wall. Use spots (sit, sleep, stand) in the manifest.
# Lit parts (stove fire, lamp shade, radio dial) are separate nodes so the game can switch them.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
P.NO_COLLIDERS = True        # carried / towed: the game gives these their own physics
from mathutils import Vector


def leg(m, x, y, h, w=0.06, col="walnut", turned=False):
    if turned:
        m.cyl(w * 0.5, w * 0.42, h * 0.35, (x, y, 0), col, seg=6)
        m.cyl(w * 0.62, w * 0.62, 0.05, (x, y, h * 0.35), col, seg=6)
        m.cyl(w * 0.45, w * 0.55, h * 0.65 - 0.05, (x, y, h * 0.35 + 0.05), col, seg=6)
    else:
        m.box((w, w, h), (x, y, h / 2), col, taper=0.85)


def cushion(m, size, at, col, rot=(0, 0, 0), puff=0.25):
    """A soft cushion: a box whose top and side middles bulge (a loft of 3 rings)."""
    sx, sy, sz = size
    with m.at(at, rot):
        rings = []
        for (f, k) in ((-0.5, 0.88), (0.0, 1.0), (0.5, 0.88)):
            x = f * sx
            hy, hz = sy / 2 * k, sz / 2 * (1.0 if f == 0 else 0.85)
            rings.append([(x, -hy, -hz), (x, hy, -hz), (x, hy * (1 + puff * 0.2), 0.0), (x, hy, hz), (x, 0.0, hz * (1 + puff)), (x, -hy, hz), (x, -hy * (1 + puff * 0.2), 0.0)])
        m.loft(rings, col, jitter=0.003)


# ---------------------------------------------------------------- living room
def wood_stove():
    m = P.Model("furn_wood_stove")
    w, d, h, lh = 0.62, 0.52, 0.52, 0.18
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        for y in (-d / 2 + 0.06, d / 2 - 0.06):
            m.box((0.06, 0.06, lh), (x, y, lh / 2), "cast_iron", taper=0.7)
    m.box((w, d, h), (0, 0, lh + h / 2), "cast_iron", top_m="cast_iron2")
    m.box((w + 0.06, d + 0.06, 0.04), (0, 0, lh + h + 0.02), "cast_iron2")
    m.box((w + 0.04, d + 0.04, 0.03), (0, 0, lh + 0.015), "cast_iron2")
    # ribs on the sides, the door with its window and handle, an ash lip
    for x in (-w / 2 - 0.005, w / 2 + 0.005):
        for k in range(4):
            m.box((0.012, d - 0.08, 0.03), (x, 0, lh + 0.1 + k * 0.1), "cast_iron2")
    m.box((0.4, 0.03, 0.32), (0, -d / 2 - 0.015, lh + 0.27), "cast_iron2")
    m.box((0.3, 0.06, 0.04), (0, -d / 2 - 0.02, lh + 0.06), "cast_iron2")
    m.cyl(0.012, 0.012, 0.1, (0.17, -d / 2 - 0.04, lh + 0.3), "chrome", rot=(0, 90, 0), seg=5)
    m.part("fire", origin=(0, -d / 2 - 0.03, lh + 0.29))
    m.box((0.26, 0.012, 0.16), (0, -d / 2 - 0.032, lh + 0.29), "glow_fire")
    for x in (-0.06, 0.0, 0.06):
        m.box((0.012, 0.014, 0.16), (x, -d / 2 - 0.036, lh + 0.29), "cast_iron")
    m.part("body")
    # stovepipe with a damper, up to 2.3 m, a kettle on top
    m.cyl(0.075, 0.075, 2.3 - (lh + h + 0.04), (0.0, 0.08, lh + h + 0.04), "cast_iron", seg=10)
    m.cyl(0.085, 0.085, 0.04, (0.0, 0.08, 1.3), "cast_iron2", seg=10)
    m.cyl(0.006, 0.006, 0.22, (-0.11, 0.08, 1.32), "chrome", rot=(0, 90, 0), seg=4)
    m.cyl(0.1, 0.07, 0.13, (-0.15, -0.08, lh + h + 0.04), "copper", seg=10)
    m.cyl(0.04, 0.02, 0.05, (-0.15, -0.08, lh + h + 0.17), "copper", seg=8)
    m.board((-0.24, -0.08, lh + h + 0.12), (-0.33, -0.08, lh + h + 0.2), 0.03, 0.03, "copper")
    m.ring(0.07, 0.008, (-0.15, -0.08, lh + h + 0.19), "cast_iron", seg=8, tseg=3, arc=180)
    m.col((w, d, lh + h), (0, 0, (lh + h) / 2))
    m.anchor("use", (0, -0.85, 0))
    m.save()


def sofa(name="furn_sofa", seats=3):
    m = P.Model(name)
    W = 0.68 * seats + 0.3
    D, sh = 0.88, 0.44
    # wooden plinth and feet, back and arms, seat and back cushions, a folded throw and pillows
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        for y in (-D / 2 + 0.08, D / 2 - 0.08):
            leg(m, x, y, 0.1, 0.07, "walnut", turned=True)
    m.box((W, D, 0.16), (0, 0, 0.18), "walnut2", jitter=0.002)
    m.box((W, 0.2, 0.62), (0, D / 2 - 0.1, 0.26 + 0.31), "fabric_rust2", jitter=0.003)
    for s in (-1, 1):
        cushion(m, (0.16, D - 0.02, 0.42), (s * (W / 2 - 0.08), 0, 0.26 + 0.21), "fabric_rust2", puff=0.15)
        m.box((0.2, D, 0.04), (s * (W / 2 - 0.08), 0, 0.69), "walnut")
    cw = (W - 0.32) / seats
    for k in range(seats):
        x = -W / 2 + 0.16 + cw * (k + 0.5)
        cushion(m, (cw - 0.02, D - 0.24, 0.16), (x, -0.08, 0.34), "fabric_rust", puff=0.3)
        cushion(m, (cw - 0.04, 0.18, 0.42), (x, D / 2 - 0.24, 0.62), "fabric_rust", rot=(-12, 0, 0), puff=0.3)
    # throw over the left arm, two pillows
    m.board((-W / 2 + 0.05, -D / 2 + 0.05, 0.7), (-W / 2 + 0.05, D / 2 - 0.05, 0.7), 0.3, 0.03, "fabric_cream", up=(0, 0, 1))
    m.box((0.3, 0.03, 0.4), (-W / 2 + 0.05, -D / 2 + 0.05, 0.52), "fabric_cream")
    for k in range(3):
        m.box((0.31, 0.035, 0.03), (-W / 2 + 0.05, -D / 2 + 0.05, 0.38 + k * 0.12), "fabric_green")
    cushion(m, (0.36, 0.12, 0.34), (-W / 2 + 0.38, D / 2 - 0.36, 0.56), "fabric_mustard", rot=(-20, 0, 15))
    cushion(m, (0.36, 0.12, 0.34), (W / 2 - 0.38, D / 2 - 0.36, 0.56), "fabric_green", rot=(-20, 0, -12))
    m.col((W, D, 0.5), (0, 0, 0.25))
    for k in range(seats):
        m.anchor("sit_%d" % (k + 1), (-W / 2 + 0.16 + cw * (k + 0.5), -0.1, sh))
    m.save()


def armchair():
    m = P.Model("furn_armchair")
    W, D = 0.92, 0.9
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        for y in (-D / 2 + 0.08, D / 2 - 0.08):
            leg(m, x, y, 0.1, 0.07, "walnut", turned=True)
    m.box((W, D, 0.16), (0, 0, 0.18), "walnut2")
    m.box((W - 0.06, 0.2, 0.7), (0, D / 2 - 0.1, 0.26 + 0.35), "fabric_green2", jitter=0.003)
    cushion(m, (W - 0.12, 0.2, 0.2), (0, D / 2 - 0.1, 0.97), "fabric_green2", puff=0.4)              # wing top roll
    for s in (-1, 1):
        cushion(m, (0.16, D - 0.02, 0.44), (s * (W / 2 - 0.08), 0, 0.48), "fabric_green2", puff=0.15)
        m.box((0.2, D, 0.04), (s * (W / 2 - 0.08), 0, 0.71), "walnut")
        m.box((0.12, 0.22, 0.55), (s * (W / 2 - 0.1), D / 2 - 0.28, 0.82), "fabric_green2", rot=(0, 0, -s * 20))  # wings
    cushion(m, (W - 0.34, D - 0.26, 0.16), (0, -0.08, 0.34), "fabric_green", puff=0.3)
    cushion(m, (W - 0.38, 0.18, 0.46), (0, D / 2 - 0.25, 0.64), "fabric_green", rot=(-12, 0, 0), puff=0.3)
    # a knitted blanket hanging over the back
    m.box((0.5, 0.03, 0.5), (0.1, D / 2 + 0.02, 0.62), "fabric_rust", rot=(0, 0, 3))
    for k in range(4):
        m.box((0.51, 0.035, 0.03), (0.1, D / 2 + 0.02, 0.44 + k * 0.12), "fabric_cream")
    m.col((W, D, 0.5), (0, 0, 0.25))
    m.anchor("sit", (0, -0.1, 0.44))
    m.save()


def rug(name, kind):
    m = P.Model(name)
    if kind == "braided":
        # oval rag rug: concentric braided rings
        cols = ("fabric_rust", "fabric_cream", "fabric_green", "fabric_mustard", "fabric_rust2", "fabric_cream", "fabric_blue")
        n = len(cols)
        for i in range(n):
            f = 1.0 - i / n
            rx, ry = 1.0 * f, 0.68 * f
            ring = []
            for k in range(16):
                a = 2 * math.pi * k / 16
                ring.append((math.cos(a) * rx, math.sin(a) * ry, 0.012 + i * 0.0006))
            m.slab(ring, 0.012, cols[i])
    elif kind == "stripe":
        W, D = 2.0, 1.3
        cols = ("fabric_rust", "fabric_cream", "fabric_rust2", "fabric_mustard", "fabric_cream", "fabric_green", "fabric_cream", "fabric_mustard", "fabric_rust2", "fabric_cream", "fabric_rust")
        n = len(cols)
        for i, c in enumerate(cols):
            x0 = -W / 2 + W * i / n
            m.slab([(x0, -D / 2, 0.014), (x0 + W / n, -D / 2, 0.014), (x0 + W / n, D / 2, 0.014), (x0, D / 2, 0.014)], 0.014, c)
        for s in (-1, 1):
            for k in range(14):
                y = -D / 2 + 0.05 + k * (D - 0.1) / 13
                m.box((0.07, 0.02, 0.006), (s * (W / 2 + 0.035), y, 0.003), "fabric_cream")
    else:
        # patchwork: diamonds in a border
        W, D = 1.9, 1.3
        m.slab([(-W / 2, -D / 2, 0.012), (W / 2, -D / 2, 0.012), (W / 2, D / 2, 0.012), (-W / 2, D / 2, 0.012)], 0.012, "fabric_blue")
        m.slab([(-W / 2 + 0.12, -D / 2 + 0.12, 0.0135), (W / 2 - 0.12, -D / 2 + 0.12, 0.0135), (W / 2 - 0.12, D / 2 - 0.12, 0.0135), (-W / 2 + 0.12, D / 2 - 0.12, 0.0135)], 0.001, "fabric_cream")
        cols = ("fabric_rust", "fabric_mustard", "fabric_green", "fabric_rust2")
        k = 0
        for i in range(5):
            for j in range(3):
                cx, cy = -0.66 + i * 0.33, -0.33 + j * 0.33
                r = 0.15
                m.slab([(cx, cy - r, 0.0145), (cx + r, cy, 0.0145), (cx, cy + r, 0.0145), (cx - r, cy, 0.0145)], 0.001, cols[(i + j) % 4])
                k += 1
    m.save()


def floor_lamp():
    m = P.Model("furn_floor_lamp")
    m.cyl(0.18, 0.16, 0.04, (0, 0, 0), "walnut", seg=10)
    m.cyl(0.05, 0.04, 0.06, (0, 0, 0.04), "brass", seg=8)
    m.cyl(0.018, 0.018, 1.3, (0, 0, 0.1), "brass", seg=6)
    m.cyl(0.03, 0.03, 0.05, (0, 0, 0.75), "walnut", seg=6)
    m.cyl(0.02, 0.012, 0.08, (0, 0, 1.38), "brass", seg=6)
    m.part("light", origin=(0, 0, 1.38))
    m.cyl(0.25, 0.15, 0.28, (0, 0, 1.36), "glow_shade", seg=10, open_top=True)
    m.cyl(0.24, 0.14, 0.27, (0, 0, 1.365), "shade", seg=10, inside=True)
    m.cyl(0.255, 0.255, 0.02, (0, 0, 1.355), "fabric_rust", seg=10, open_top=True)
    m.part("body")
    m.box((0.015, 0.015, 0.25), (0.07, 0, 1.15), "chrome")                 # pull chain
    m.cyl(0.012, 0.012, 0.02, (0.07, 0, 1.02), "brass", seg=5)
    m.anchor("switch", (0, -0.5, 0))
    m.save()


def radio():
    m = P.Model("furn_radio")
    w, d, h = 0.36, 0.22, 0.4
    # cathedral radio: an arched wooden cabinet, cloth grille, dial and two knobs
    prof = [(-w / 2, 0.0), (w / 2, 0.0), (w / 2, h * 0.55)]
    for k in range(1, 8):
        a = math.pi * k / 8
        prof.append((math.cos(a) * w / 2, h * 0.55 + math.sin(a) * h * 0.45))
    prof.append((-w / 2, h * 0.55))
    m.prism(prof, d, (0, 0, 0), "walnut", side_m="walnut2")
    m.poly([(-w * 0.36, -d / 2 - 0.002, 0.17), (w * 0.36, -d / 2 - 0.002, 0.17), (w * 0.36, -d / 2 - 0.002, h * 0.55)] +
           [(math.cos(math.pi * k / 8) * w * 0.36, -d / 2 - 0.002, h * 0.55 + math.sin(math.pi * k / 8) * h * 0.33) for k in range(1, 8)] +
           [(-w * 0.36, -d / 2 - 0.002, h * 0.55)], "grille")
    for k in range(5):
        x = -w * 0.28 + k * w * 0.14
        m.box((0.012, 0.006, h * 0.45), (x, -d / 2 - 0.004, h * 0.55), "walnut2")
    m.part("dial", origin=(0, -d / 2 - 0.004, 0.1))
    m.box((0.12, 0.006, 0.05), (0, -d / 2 - 0.004, 0.1), "glow_dial")
    m.part("body")
    for x in (-0.12, 0.12):
        m.cyl(0.022, 0.02, 0.025, (x, -d / 2 - 0.0, 0.08), "walnut2", rot=(90, 0, 0), seg=8)
    m.box((w + 0.02, d + 0.02, 0.025), (0, 0, 0.0125), "walnut2")
    m.anchor("use", (0, -0.6, 0))
    m.save()


# ---------------------------------------------------------------- kitchen
def cook_stove():
    m = P.Model("furn_cook_stove")
    w, d, h = 1.1, 0.66, 0.82
    lh = 0.14
    for x in (-w / 2 + 0.07, w / 2 - 0.07):
        for y in (-d / 2 + 0.07, d / 2 - 0.07):
            m.box((0.07, 0.07, lh), (x, y, lh / 2), "cast_iron", taper=0.7)
    m.box((w, d, h - lh), (0, 0, lh + (h - lh) / 2), "cast_iron", top_m="cast_iron2")
    m.box((w + 0.04, d + 0.04, 0.04), (0, 0, h + 0.02), "cast_iron2")
    # cream enamel panels: firebox door (left), oven door (right), a towel rail
    for (x, ww) in ((-0.3, 0.34), (0.2, 0.52)):
        m.box((ww, 0.02, 0.4), (x, -d / 2 - 0.01, lh + 0.33), "enamel")
        m.box((ww - 0.06, 0.025, 0.04), (x, -d / 2 - 0.02, lh + 0.33), "enamel_green")
        m.cyl(0.012, 0.012, ww - 0.1, (x - (ww - 0.1) / 2, -d / 2 - 0.05, lh + 0.5), "chrome", rot=(0, 90, 0), seg=5)
    m.box((w - 0.1, 0.02, 0.1), (0, -d / 2 - 0.01, lh + 0.06), "cast_iron2")
    m.cyl(0.01, 0.01, w - 0.2, (-(w - 0.2) / 2, -d / 2 - 0.07, h - 0.04), "chrome", rot=(0, 90, 0), seg=5)
    m.box((0.18, 0.012, 0.22), (-0.2, -d / 2 - 0.08, h - 0.15), "fabric_cream", rot=(0, 0, 0))
    m.box((0.18, 0.013, 0.03), (-0.2, -d / 2 - 0.08, h - 0.2), "fabric_rust")
    m.part("fire", origin=(-0.3, -d / 2 - 0.025, lh + 0.33))
    m.box((0.14, 0.01, 0.06), (-0.3, -d / 2 - 0.026, lh + 0.25), "glow_fire")
    m.part("body")
    # hob plates and a pot, the warming shelf and the pipe
    for x in (-0.3, 0.0, 0.3):
        m.cyl(0.1, 0.1, 0.012, (x, -0.05, h + 0.04), "cast_iron2", seg=10)
    m.cyl(0.13, 0.12, 0.16, (0.0, -0.05, h + 0.052), "enamel_green", seg=10, open_top=True)
    m.cyl(0.12, 0.11, 0.15, (0.0, -0.05, h + 0.062), "cast_iron", seg=10, inside=True)
    m.cyl(0.11, 0.11, 0.004, (0.0, -0.05, h + 0.17), "fabric_mustard", seg=10)
    for s in (-1, 1):
        m.box((0.04, 0.04, 0.5), (s * 0.5, d / 2 - 0.05, h + 0.29), "cast_iron2")
    m.box((w - 0.04, 0.26, 0.04), (0, d / 2 - 0.1, h + 0.52), "cast_iron2")
    m.box((w - 0.04, 0.03, 0.2), (0, d / 2 - 0.02, h + 0.4), "enamel")
    m.cyl(0.075, 0.075, 2.3 - h - 0.54, (0.42, d / 2 - 0.12, h + 0.54), "cast_iron", seg=10)
    m.col((w, d, h), (0, 0, h / 2))
    m.anchor("use", (0, -0.85, 0))
    m.save()


def table():
    m = P.Model("furn_table")
    L, D, H = 1.6, 0.9, 0.76
    for k in range(5):
        y = -D / 2 + (k + 0.5) * D / 5
        m.box((L - 0.12, D / 5 - 0.008, 0.045), (0, y, H - 0.0225), ("maple", "maple2")[k % 2], jitter=0.002)
    for s in (-1, 1):
        m.box((0.08, D + 0.02, 0.05), (s * (L / 2 - 0.03), 0, H - 0.025), "maple2")        # breadboard ends
    for x in (-L / 2 + 0.12, L / 2 - 0.12):
        for y in (-D / 2 + 0.1, D / 2 - 0.1):
            leg(m, x, y, H - 0.045, 0.08, "walnut", turned=True)
    for y in (-D / 2 + 0.1, D / 2 - 0.1):
        m.box((L - 0.3, 0.03, 0.1), (0, y, H - 0.1), "walnut2")
    for x in (-L / 2 + 0.12, L / 2 - 0.12):
        m.box((0.03, D - 0.25, 0.1), (x, 0, H - 0.1), "walnut2")
    # a table runner, a candle in a holder and a bread board
    m.box((0.3, D - 0.1, 0.005), (0.0, 0, H + 0.003), "fabric_cream")
    m.box((0.31, 0.02, 0.006), (0.0, -0.2, H + 0.004), "fabric_rust")
    m.box((0.31, 0.02, 0.006), (0.0, 0.2, H + 0.004), "fabric_rust")
    m.cyl(0.05, 0.05, 0.015, (0.0, 0.05, H + 0.005), "brass", seg=8)
    m.cyl(0.02, 0.02, 0.14, (0.0, 0.05, H + 0.02), "fabric_cream", seg=6)
    m.col((L, D, H), (0, 0, H / 2))
    m.anchor("place_1", (0, -0.65, 0))
    m.anchor("place_2", (0, 0.65, 0))
    m.anchor("place_3", (-1.05, 0, 0))
    m.anchor("place_4", (1.05, 0, 0))
    m.save()


def chair():
    m = P.Model("furn_chair")
    W, D, sh = 0.46, 0.44, 0.45
    for x in (-W / 2 + 0.03, W / 2 - 0.03):
        leg(m, x, -D / 2 + 0.03, sh, 0.04, "walnut", turned=True)
        m.box((0.045, 0.045, 1.0), (x, D / 2 - 0.03, 0.5), "walnut", taper=0.8)
        m.cyl(0.03, 0.0, 0.05, (x, D / 2 - 0.03, 1.0), "walnut2", seg=6)
    for z in (0.15,):
        for x in (-W / 2 + 0.03, W / 2 - 0.03):
            m.board((x, -D / 2 + 0.03, z), (x, D / 2 - 0.03, z), 0.02, 0.02, "walnut2")
        m.board((-W / 2 + 0.03, -D / 2 + 0.03, z + 0.05), (W / 2 - 0.03, -D / 2 + 0.03, z + 0.05), 0.02, 0.02, "walnut2")
    # woven rush seat and three ladder slats
    m.box((W, D, 0.04), (0, 0, sh), "straw2", top_m="straw", jitter=0.002)
    for k in range(5):
        m.box((W - 0.02, 0.012, 0.004), (0, -D / 2 + 0.06 + k * 0.08, sh + 0.021), "straw2")
    for k in range(3):
        z = 0.62 + k * 0.13
        m.board((-W / 2 + 0.04, D / 2 - 0.02, z), (W / 2 - 0.04, D / 2 - 0.02, z), 0.07, 0.025, "walnut2", up=(0, 1, 0))
    cushion(m, (W - 0.08, D - 0.08, 0.05), (0, -0.01, sh + 0.045), "fabric_rust", puff=0.4)
    m.col((W, D, sh), (0, 0, sh / 2))
    m.anchor("sit", (0, -0.05, sh))
    m.save()


def pantry_shelf():
    m = P.Model("furn_pantry_shelf")
    W, D, H = 1.2, 0.4, 1.9
    for x in (-W / 2 + 0.02, W / 2 - 0.02):
        m.box((0.04, D, H), (x, 0, H / 2), "walnut2")
    m.box((W, 0.02, H), (0, D / 2 - 0.01, H / 2), "walnut")
    shelves = (0.08, 0.5, 0.92, 1.34, 1.76)
    for z in shelves:
        m.box((W - 0.04, D - 0.02, 0.03), (0, -0.01, z), "maple2")
        m.box((W - 0.04, 0.02, 0.06), (0, -D / 2 + 0.01, z + 0.04), "walnut")
    m.box((W + 0.06, D + 0.04, 0.04), (0, 0, H + 0.02), "walnut")
    # contents: jars of jam / pickles / honey, crocks, a flour sack, tins, a basket of eggs
    jar = lambda x, z, c, r=0.045, hh=0.13: (m.cyl(r, r * 0.9, hh, (x, -0.02, z), c, seg=8, cap_m="jar"),
                                              m.cyl(r * 1.1, r * 1.1, 0.03, (x, -0.02, z + hh), "fabric_cream", seg=8),
                                              m.box((r * 1.2, 0.004, hh * 0.35), (x, -0.02 - r * 0.92, z + hh * 0.45), "paper_light"))
    for k, c in enumerate(("jam", "jam", "pickle", "honey", "pickle")):
        jar(-0.45 + k * 0.11, 0.955, c)
    for k, c in enumerate(("honey", "jam", "honey")):
        jar(0.2 + k * 0.12, 1.375, c, 0.05, 0.16)
    for x in (-0.38, -0.12):
        m.cyl(0.11, 0.1, 0.3, (x, -0.02, 0.095), "crock", seg=10)
        m.cyl(0.112, 0.112, 0.03, (x, -0.02, 0.24), "crock_band", seg=10)
    from items_first import sack_geo
    sack_geo(m, (0.3, -0.02, 0.095), (0, 0, 90), L=0.4, W=0.28, H=0.22, band=False)
    for k in range(3):
        m.cyl(0.05, 0.05, 0.12, (-0.4 + k * 0.12, -0.02, 1.795), ("paint_red", "paint_blue", "paint_green")[k], seg=8, cap_m="steel")
    m.cyl(0.14, 0.12, 0.1, (0.35, -0.02, 0.535), "straw2", seg=10, open_top=True)
    for k in range(5):
        a = 2 * math.pi * k / 5
        m.rock((0.05, 0.04, 0.06), (0.35 + math.cos(a) * 0.06, -0.02 + math.sin(a) * 0.05, 0.6), "egg", seed=k, flat=0.0)
    m.ring(0.13, 0.008, (0.35, -0.02, 0.64), "straw2", seg=10, tseg=3, arc=180)
    m.box((0.4, 0.2, 0.06), (-0.25, -0.02, 0.56), "fabric_cream")             # folded cloths
    m.box((0.4, 0.2, 0.05), (-0.25, -0.02, 0.615), "fabric_rust")
    m.col((W, D, H), (0, 0, H / 2))
    m.anchor("use", (0, -0.75, 0))
    m.save()


# ---------------------------------------------------------------- bedroom
def single_bed():
    m = P.Model("furn_single_bed")
    W, L = 1.0, 2.05
    # head end at +Y (against the wall: the bed's back), foot end towards the room (-Y, the use side)
    for (y, hh) in ((L / 2 - 0.04, 1.05), (-L / 2 + 0.04, 0.62)):
        for x in (-W / 2 + 0.04, W / 2 - 0.04):
            m.box((0.07, 0.07, hh), (x, y, hh / 2), "walnut")
            m.cyl(0.045, 0.0, 0.07, (x, y, hh), "walnut2", seg=6)
        m.box((W - 0.06, 0.04, 0.08), (0, y, hh - 0.08), "walnut2")
        m.box((W - 0.06, 0.04, 0.06), (0, y, 0.38), "walnut2")
        n = 7 if hh > 1 else 5
        for k in range(n):
            x = -W / 2 + 0.1 + k * (W - 0.2) / (n - 1)
            m.box((0.025, 0.025, hh - 0.08 - 0.41), (x, y, (hh - 0.08 + 0.41) / 2), "walnut")
    for x in (-W / 2 + 0.04, W / 2 - 0.04):
        m.box((0.05, L - 0.1, 0.14), (x, 0, 0.3), "walnut2")
    # mattress, patchwork quilt folded back, pillow
    m.box((W - 0.1, L - 0.12, 0.16), (0, 0, 0.44), "fabric_cream", jitter=0.003)
    q0, q1 = -L / 2 + 0.06, L / 2 - 0.62
    cols = ("fabric_rust", "fabric_mustard", "fabric_green", "fabric_blue", "fabric_cream", "fabric_rust2")
    nx, ny = 4, 6
    for i in range(nx):
        for j in range(ny):
            x0 = -W / 2 + 0.02 + i * (W - 0.04) / nx
            y0 = q0 + j * (q1 - q0) / ny
            m.slab([(x0, y0, 0.535), (x0 + (W - 0.04) / nx, y0, 0.535), (x0 + (W - 0.04) / nx, y0 + (q1 - q0) / ny, 0.535), (x0, y0 + (q1 - q0) / ny, 0.535)], 0.012,
                   cols[(i * 2 + j * 3) % len(cols)])
    for s in (-1, 1):
        m.box((0.012, q1 - q0, 0.14), (s * (W / 2 - 0.01), (q0 + q1) / 2, 0.47), "fabric_rust2")
    m.board((-W / 2 + 0.02, q1 + 0.06, 0.56), (W / 2 - 0.02, q1 + 0.06, 0.56), 0.16, 0.05, "fabric_mustard", up=(0, 0, 1))
    cushion(m, (0.62, 0.36, 0.13), (0, L / 2 - 0.28, 0.58), "paper_light", puff=0.4)
    m.col((W, L, 0.55), (0, 0, 0.275))
    m.anchor("sleep", (0, 0.1, 0.55))
    m.anchor("use", (0.8, 0, 0))
    m.save()


def chest():
    m = P.Model("furn_chest")
    L, D, H = 1.0, 0.5, 0.48
    # painted blanket chest on bracket feet, with folk-painted panels and a lid on hinges
    for x in (-L / 2 + 0.07, L / 2 - 0.07):
        for y in (-D / 2 + 0.07, D / 2 - 0.07):
            m.box((0.12, 0.12, 0.07), (x, y, 0.035), "walnut", taper=0.8)
    m.box((L, D, H - 0.07), (0, 0, 0.07 + (H - 0.07) / 2), "fabric_blue", jitter=0.002)
    m.box((L + 0.03, D + 0.03, 0.05), (0, 0, 0.095), "walnut")
    for x in (-0.25, 0.25):
        m.box((0.36, 0.01, 0.24), (x, -D / 2 - 0.005, 0.28), "fabric_cream")
        m.box((0.3, 0.012, 0.18), (x, -D / 2 - 0.008, 0.28), "fabric_rust")
        for (dx, dz) in ((0, 0.05), (0.05, 0), (0, -0.05), (-0.05, 0)):
            m.box((0.045, 0.014, 0.045), (x + dx, -D / 2 - 0.01, 0.28 + dz), "fabric_mustard", rot=(0, 45, 0))
    m.box((0.06, 0.02, 0.08), (0, -D / 2 - 0.01, H - 0.06), "brass")
    m.part("lid", origin=(0, D / 2, H))
    m.box((L + 0.04, D + 0.04, 0.05), (0, 0, H + 0.025), "walnut", top_m="walnut2")
    m.box((L - 0.1, D - 0.1, 0.01), (0, 0, H + 0.055), "fabric_blue")
    m.part("body")
    for s in (-1, 1):
        m.box((0.03, 0.12, 0.04), (s * (L / 2 + 0.015), 0, H - 0.12), "cast_iron")
    m.col((L, D, H), (0, 0, H / 2))
    m.anchor("use", (0, -0.7, 0))
    m.save()


ALL = {"wood_stove": wood_stove, "sofa": sofa, "armchair": armchair,
       "rug_braided": lambda: rug("furn_rug_braided", "braided"), "rug_stripe": lambda: rug("furn_rug_stripe", "stripe"),
       "rug_patch": lambda: rug("furn_rug_patch", "patch"), "floor_lamp": floor_lamp, "radio": radio,
       "cook_stove": cook_stove, "table": table, "chair": chair, "pantry_shelf": pantry_shelf,
       "single_bed": single_bed, "chest": chest}

if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or list(ALL.keys())
    for nm in want:
        ALL[nm]()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            P.pics(key, cam)
