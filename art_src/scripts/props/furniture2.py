# The SHOULD furniture of design 11.4 (cozy interiors beyond the 12 MUST pieces), same warm cabin style, and the
# shed's wheelbarrow. Blender 5.2:
#   blender -b -P art_src/scripts/props/furniture2.py -- [--pics] [names...]
# Out: assets/models/full/art/furn_<name>.glb (floor middle, use side +Z in Godot, back to the wall),
#      assets/models/full/art/wheelbarrow.glb (wheel at +Z, handles at -Z; node `wheel` turns about X).
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
P.NO_COLLIDERS = True
from mathutils import Vector
from furniture import leg, cushion
from items_first import plank_geo, log_geo


def rocking_chair():
    m = P.Model("furn_rocking_chair")
    W, sh = 0.52, 0.44
    for x in (-W / 2 + 0.03, W / 2 - 0.03):
        pts = []
        for k in range(7):
            t = -0.42 + k * 0.14
            pts.append((x, t * 1.1, 0.04 + 0.35 * t * t))
        for a, b in zip(pts[:-1], pts[1:]):
            m.board(a, b, 0.035, 0.04, "walnut", up=(0, 0, 1))
        m.box((0.04, 0.04, sh - 0.06), (x, -0.18, (sh + 0.06) / 2), "walnut")
        m.box((0.04, 0.04, 1.08), (x, 0.2, 0.58), "walnut", rot=(-10, 0, 0))
        m.cyl(0.03, 0.0, 0.05, (x, 0.29, 1.1), "walnut2", seg=6)
        m.board((x, -0.22, 0.66), (x, 0.18, 0.68), 0.05, 0.03, "walnut2")              # arm
    m.box((W, 0.46, 0.04), (0, -0.02, sh), "straw2", top_m="straw")
    for k in range(5):
        x = -W / 2 + 0.08 + k * (W - 0.16) / 4
        m.box((0.03, 0.02, 0.5), (x, 0.24, 0.78), "walnut2", rot=(-10, 0, 0))
    m.box((W - 0.04, 0.03, 0.06), (0, 0.29, 1.05), "walnut2", rot=(-10, 0, 0))
    cushion(m, (W - 0.08, 0.38, 0.06), (0, -0.03, sh + 0.05), "fabric_green", puff=0.4)
    m.box((0.45, 0.03, 0.5), (0.0, 0.23, 0.7), "fabric_rust", rot=(-10, 0, 4))           # a knitted throw
    m.anchor("sit", (0, -0.05, sh))
    m.save()


def coffee_table():
    m = P.Model("furn_coffee_table")
    L, D, H = 1.1, 0.6, 0.42
    for k in range(3):
        y = -D / 2 + (k + 0.5) * D / 3
        m.box((L, D / 3 - 0.008, 0.04), (0, y, H - 0.02), ("maple", "maple2")[k % 2])
    for x in (-L / 2 + 0.08, L / 2 - 0.08):
        for y in (-D / 2 + 0.08, D / 2 - 0.08):
            leg(m, x, y, H - 0.04, 0.06, "walnut")
    m.box((L - 0.2, D - 0.2, 0.025), (0, 0, 0.12), "walnut2")
    m.cyl(0.05, 0.045, 0.1, (0.25, 0.05, H), "enamel_green", seg=8)                    # a mug and a book
    m.box((0.22, 0.16, 0.04), (-0.2, -0.04, H + 0.02), "fabric_rust", rot=(0, 0, 12))
    m.save()


def bookshelf():
    m = P.Model("furn_bookshelf")
    W, D, H = 1.0, 0.32, 1.8
    for x in (-W / 2 + 0.02, W / 2 - 0.02):
        m.box((0.04, D, H), (x, 0, H / 2), "walnut")
    m.box((W, 0.02, H), (0, D / 2 - 0.01, H / 2), "walnut2")
    r = __import__("random").Random(4)
    cols = ("fabric_rust", "fabric_green", "fabric_blue", "fabric_mustard", "walnut2", "fabric_cream", "fabric_rust2")
    for i, z in enumerate((0.06, 0.48, 0.9, 1.32, 1.74)):
        m.box((W - 0.04, D - 0.02, 0.03), (0, -0.01, z), "walnut2")
        if z > 1.7:
            continue
        x = -W / 2 + 0.06
        while x < W / 2 - 0.12:
            if r.random() < 0.12:
                x += 0.1
                continue
            bw = r.uniform(0.03, 0.06)
            bh = r.uniform(0.24, 0.34)
            lean = r.uniform(-4, 4) if r.random() < 0.2 else 0.0
            m.box((bw, 0.2, bh), (x + bw / 2, -0.03, z + 0.015 + bh / 2), cols[r.randrange(len(cols))], rot=(0, lean, 0))
            x += bw + 0.004
    m.box((W + 0.04, D + 0.02, 0.04), (0, 0, H + 0.02), "walnut")
    m.anchor("use", (0, -0.7, 0))
    m.save()


def wall_clock():
    m = P.Model("furn_wall_clock")
    # hangs on a wall: origin at the wall point under it (back face at z = 0 in Godot), 0.4 wide
    with m.at((0, -0.06, 1.6)):
        m.box((0.36, 0.1, 0.62), (0, 0, 0), "walnut", jitter=0.002)
        m.prism([(-0.2, 0.31), (0.2, 0.31), (0.0, 0.42)], 0.1, (0, 0, 0), "walnut2")
        m.cyl(0.14, 0.14, 0.012, (0, -0.05, 0.14), "paper_light", rot=(90, 0, 0), seg=14)
        m.ring(0.145, 0.01, (0, -0.058, 0.14), "brass", seg=14, tseg=3, rot=(0, 0, 0))
        for k in range(12):
            a = 2 * math.pi * k / 12
            m.box((0.012, 0.004, 0.02), (math.cos(a) * 0.115, -0.062, 0.14 + math.sin(a) * 0.115), "ink", rot=(0, -math.degrees(a) + 90, 0))
        m.box((0.008, 0.004, 0.08), (0.0, -0.064, 0.17), "ink")
        m.box((0.06, 0.004, 0.008), (0.03, -0.064, 0.14), "ink")
        m.box((0.24, 0.01, 0.3), (0, -0.05, -0.16), "glass")
        m.board((0, -0.04, 0.02), (0, -0.04, -0.22), 0.01, 0.01, "brass")
        m.cyl(0.045, 0.045, 0.01, (0, -0.045, -0.24), "brass", rot=(90, 0, 0), seg=10)
    m.save()


def firewood_rack():
    m = P.Model("furn_firewood_rack")
    W, D, H = 0.9, 0.4, 0.75
    for x in (-W / 2, W / 2):
        m.board((x, -D / 2, 0.02), (x, -D / 2, H), 0.04, 0.04, "cast_iron", up=(0, 1, 0))
        m.board((x, D / 2, 0.02), (x, D / 2, H), 0.04, 0.04, "cast_iron", up=(0, 1, 0))
        m.board((x, -D / 2, 0.06), (x, D / 2, 0.06), 0.04, 0.04, "cast_iron")
        m.ring(0.12, 0.01, (x, 0, H), "cast_iron", seg=8, tseg=3, rot=(0, 0, 90), arc=180)
    for y in (-D / 2, D / 2):
        m.board((-W / 2, y, 0.06), (W / 2, y, 0.06), 0.04, 0.04, "cast_iron")
    r = __import__("random").Random(2)
    for j in range(3):
        for i in range(4 - j):
            y = (i - (3 - j) / 2) * 0.1
            m.log((-W / 2 + 0.05, y, 0.13 + j * 0.09), (W / 2 - 0.05, y + r.uniform(-0.02, 0.02), 0.13 + j * 0.09), 0.048, "bark", "log_end", seg=6)
    m.save()


def potted_fir():
    m = P.Model("furn_potted_fir")
    m.cyl(0.18, 0.22, 0.3, (0, 0, 0), "crock", seg=10, cap_m="earth")
    m.cyl(0.225, 0.225, 0.05, (0, 0, 0.27), "crock_band", seg=10)
    m.cyl(0.03, 0.03, 0.2, (0, 0, 0.3), "bark", seg=5)
    for k, (z, r) in enumerate(((0.42, 0.36), (0.72, 0.28), (0.98, 0.2), (1.2, 0.12))):
        m.cyl(r, 0.0, 0.42 - k * 0.04, (0, 0, z), ("leaf_green", "fabric_green2")[k % 2], seg=8, jitter=0.01)
    m.save()


def christmas_tree():
    m = P.Model("furn_christmas_tree")
    # a decorated fir in a wooden tub: tiers, a star, baubles and a few presents
    m.cyl(0.3, 0.34, 0.32, (0, 0, 0), "walnut2", seg=10, cap_m="earth")
    for z in (0.08, 0.24):
        m.cyl(0.345, 0.345, 0.04, (0, 0, z), "cast_iron", seg=10)
    m.cyl(0.05, 0.05, 0.3, (0, 0, 0.3), "bark", seg=6)
    tiers = ((0.5, 0.8), (0.9, 0.65), (1.25, 0.5), (1.58, 0.36), (1.86, 0.22))
    for k, (z, r) in enumerate(tiers):
        m.cyl(r, 0.0, 0.62 - k * 0.06, (0, 0, z), ("leaf_green", "fabric_green2")[k % 2], seg=9, jitter=0.012)
    r2 = __import__("random").Random(9)
    for k in range(18):
        t = r2.randrange(len(tiers))
        z, r = tiers[t]
        a = r2.uniform(0, 2 * math.pi)
        rr = r * 0.8
        m.rock((0.08, 0.08, 0.08), (math.cos(a) * rr, math.sin(a) * rr, z + 0.05), ("paint_red", "brass", "paint_blue", "glow_dial")[k % 4], seed=k, flat=0.0)
    star = [(math.cos(math.radians(90 + 36 * k)) * (0.16 if k % 2 == 0 else 0.07), math.sin(math.radians(90 + 36 * k)) * (0.16 if k % 2 == 0 else 0.07)) for k in range(10)]
    m.prism(star, 0.04, (0, 0, 2.38), "glow_dial", rot=(0, 0, 0))
    for (x, y, s, c, b) in ((0.5, -0.35, 0.3, "paint_red", "paper_light"), (-0.45, -0.4, 0.24, "fabric_green", "stamp_red"), (0.1, -0.6, 0.2, "paint_blue", "brass")):
        m.box((s, s, s * 0.8), (x, y, s * 0.4), c, rot=(0, 0, 20 * x))
        m.box((s + 0.01, 0.04, s * 0.8 + 0.01), (x, y, s * 0.4), b, rot=(0, 0, 20 * x))
    m.save()


def stockings():
    m = P.Model("furn_stockings")
    # three stockings hanging from a mantel board (on a wall: back at z = 0)
    m.box((1.2, 0.18, 0.06), (0, -0.09, 1.3), "walnut")
    for k, (x, c) in enumerate(((-0.4, "fabric_rust"), (0.0, "fabric_green"), (0.4, "fabric_rust2"))):
        with m.at((x, -0.12, 1.27)):
            m.cyl(0.01, 0.01, 0.06, (0, 0, -0.06), "brass", seg=5)
            m.box((0.14, 0.05, 0.08), (0, 0, -0.1), "fabric_cream")
            m.box((0.12, 0.05, 0.28), (0, 0, -0.28), c)
            m.box((0.2, 0.05, 0.1), (0.04, 0, -0.45), c)
            m.box((0.05, 0.052, 0.06), (0.1, 0, -0.46), "fabric_cream")
    m.save()


def counter_sink():
    m = P.Model("furn_counter_sink")
    W, D, H = 1.4, 0.62, 0.9
    m.box((W, D - 0.04, H - 0.04), (0, 0.02, (H - 0.04) / 2), "enamel_green", jitter=0.002)
    for x in (-0.35, 0.35):
        m.box((0.62, 0.02, 0.7), (x, -D / 2 + 0.02, 0.43), "enamel")
        m.box((0.12, 0.03, 0.03), (x + (0.2 if x < 0 else -0.2), -D / 2, 0.7), "brass")
    m.box((W + 0.04, D + 0.02, 0.05), (0, 0, H - 0.025), "maple")
    # deep sink on the left, a pump tap, a drying rack and a jug on the right
    m.box((0.56, 0.42, 0.02), (-0.33, 0.0, H + 0.002), "cast_iron2")
    m.box((0.48, 0.34, 0.02), (-0.33, 0.0, H + 0.004), "hole")
    m.cyl(0.03, 0.03, 0.3, (-0.33, 0.25, H), "copper", seg=6)
    m.board((-0.33, 0.25, H + 0.28), (-0.33, 0.08, H + 0.22), 0.04, 0.04, "copper")
    m.board((-0.33, 0.28, H + 0.28), (-0.2, 0.42, H + 0.45), 0.025, 0.025, "cast_iron")
    m.cyl(0.07, 0.06, 0.22, (0.4, 0.1, H), "crock", seg=8)
    m.cyl(0.072, 0.072, 0.03, (0.4, 0.1, H + 0.12), "crock_band", seg=8)
    for k in range(4):
        m.box((0.02, 0.02, 0.18), (0.05 + k * 0.06, 0.15, H + 0.09), "walnut2")
    m.box((0.32, 0.22, 0.02), (0.14, 0.05, H + 0.01), "walnut2")
    m.box((0.6, 0.012, 0.3), (-0.33, -D / 2 - 0.005, 0.5), "fabric_cream")             # a curtain under the sink
    m.box((0.6, 0.013, 0.04), (-0.33, -D / 2 - 0.006, 0.4), "fabric_rust")
    m.anchor("use", (0, -0.75, 0))
    m.save()


def cold_box():
    m = P.Model("furn_cold_box")
    W, D, H = 0.9, 0.62, 1.3
    m.box((W, D, H), (0, 0, H / 2), "walnut2", jitter=0.002)
    for z in (0.35, 0.95):
        m.box((W - 0.12, 0.02, 0.48), (0, -D / 2 - 0.01, z), "walnut")
        m.box((0.05, 0.03, 0.14), (W / 2 - 0.12, -D / 2 - 0.025, z), "chrome")
        for s in (-1, 1):
            m.box((0.04, 0.025, 0.06), (-W / 2 + 0.06, -D / 2 - 0.015, z + s * 0.16), "chrome")
    m.box((W + 0.04, D + 0.04, 0.05), (0, 0, H + 0.025), "walnut")
    m.box((0.25, 0.012, 0.08), (0, -D / 2 - 0.006, H - 0.08), "brass")
    m.anchor("use", (0, -0.75, 0))
    m.save()


def double_bed():
    m = P.Model("furn_double_bed")
    W, L = 1.5, 2.1
    for (y, hh) in ((L / 2 - 0.04, 1.15), (-L / 2 + 0.04, 0.65)):
        for x in (-W / 2 + 0.05, W / 2 - 0.05):
            m.box((0.09, 0.09, hh), (x, y, hh / 2), "walnut")
            m.cyl(0.055, 0.0, 0.08, (x, y, hh), "walnut2", seg=6)
        m.box((W - 0.1, 0.05, hh - 0.42), (0, y, (hh + 0.42) / 2), "walnut2")
        for k in range(3):
            m.box((0.3, 0.06, 0.012), (-0.45 + k * 0.45, y - (0.03 if y < 0 else -0.03) * -1, (hh + 0.42) / 2), "walnut")
    for x in (-W / 2 + 0.05, W / 2 - 0.05):
        m.box((0.06, L - 0.1, 0.16), (x, 0, 0.3), "walnut2")
    m.box((W - 0.12, L - 0.14, 0.18), (0, 0, 0.46), "fabric_cream", jitter=0.003)
    cols = ("fabric_rust", "fabric_cream", "fabric_green", "fabric_mustard")
    for i in range(6):
        for j in range(7):
            x0 = -W / 2 + 0.02 + i * (W - 0.04) / 6
            y0 = -L / 2 + 0.06 + j * (L - 0.75) / 7
            m.slab([(x0, y0, 0.565), (x0 + (W - 0.04) / 6, y0, 0.565), (x0 + (W - 0.04) / 6, y0 + (L - 0.75) / 7, 0.565), (x0, y0 + (L - 0.75) / 7, 0.565)], 0.012, cols[(i + j) % 4])
    for s in (-1, 1):
        m.box((0.012, L - 0.75, 0.16), (s * (W / 2 - 0.01), -0.31, 0.49), "fabric_rust2")
        cushion(m, (0.56, 0.36, 0.13), (s * 0.33, L / 2 - 0.3, 0.6), "paper_light", puff=0.4)
    m.anchor("sleep_1", (-0.35, 0.1, 0.57))
    m.anchor("sleep_2", (0.35, 0.1, 0.57))
    m.save()


def bunk_bed():
    m = P.Model("furn_bunk_bed")
    W, L, H = 1.0, 2.05, 1.85
    for x in (-W / 2 + 0.04, W / 2 - 0.04):
        for y in (-L / 2 + 0.04, L / 2 - 0.04):
            m.box((0.08, 0.08, H), (x, y, H / 2), "maple2")
    for z in (0.32, 1.25):
        for x in (-W / 2 + 0.04, W / 2 - 0.04):
            m.box((0.05, L - 0.1, 0.14), (x, 0, z), "maple")
        for y in (-L / 2 + 0.04, L / 2 - 0.04):
            m.box((W - 0.08, 0.05, 0.14), (0, y, z), "maple")
        m.box((W - 0.12, L - 0.14, 0.14), (0, 0, z + 0.12), "fabric_cream")
        m.box((W - 0.1, L - 0.7, 0.04), (0, -0.28, z + 0.21), "fabric_blue" if z < 1 else "fabric_rust")
        cushion(m, (0.6, 0.34, 0.12), (0, L / 2 - 0.28, z + 0.25), "paper_light", puff=0.4)
    m.box((W - 0.1, 0.04, 0.2), (0, -L / 2 + 0.04, 1.62), "maple")
    m.box((0.05, L * 0.6, 0.06), (W / 2 - 0.04, 0.2, 1.6), "maple")                  # guard rail
    for k in range(5):
        z = 0.3 + k * 0.3
        m.box((0.04, 0.4, 0.035), (W / 2 + 0.02, -0.5, z), "maple2")
    for y in (-0.7, -0.3):
        m.box((0.04, 0.04, 1.65), (W / 2 + 0.02, y, 0.82), "maple")
    m.anchor("sleep_low", (0, 0.1, 0.48))
    m.anchor("sleep_high", (0, 0.1, 1.41))
    m.anchor("ladder", (0.9, 0.5, 0))
    m.save()


def nightstand():
    m = P.Model("furn_nightstand")
    W, D, H = 0.48, 0.4, 0.58
    for x in (-W / 2 + 0.03, W / 2 - 0.03):
        for y in (-D / 2 + 0.03, D / 2 - 0.03):
            leg(m, x, y, H, 0.045, "walnut", turned=True)
    m.box((W - 0.04, D - 0.04, 0.2), (0, 0, H - 0.14), "walnut2")
    m.box((W - 0.1, 0.02, 0.14), (0, -D / 2 + 0.01, H - 0.14), "maple2")
    m.cyl(0.02, 0.02, 0.03, (0, -D / 2 - 0.01, H - 0.14), "brass", rot=(90, 0, 0), seg=6)
    m.box((W + 0.02, D + 0.02, 0.03), (0, 0, H + 0.015), "walnut")
    m.box((W - 0.08, D - 0.08, 0.02), (0, 0, 0.12), "walnut2")
    # a candle lamp on it (node `light`)
    m.cyl(0.06, 0.05, 0.03, (0.08, 0.02, H + 0.03), "brass", seg=8)
    m.part("light", origin=(0.08, 0.02, H + 0.06))
    m.cyl(0.035, 0.03, 0.12, (0.08, 0.02, H + 0.06), "glow_shade", seg=8)
    m.part("body")
    m.save()


def wardrobe():
    m = P.Model("furn_wardrobe")
    W, D, H = 1.1, 0.58, 2.0
    m.box((W, D, H - 0.1), (0, 0, 0.1 + (H - 0.1) / 2), "walnut2", jitter=0.002)
    for x in (-W / 2 + 0.06, W / 2 - 0.06):
        m.box((0.1, D, 0.1), (x, 0, 0.05), "walnut")
    for s in (-1, 1):
        m.box((W / 2 - 0.06, 0.02, H - 0.45), (s * (W / 4), -D / 2 - 0.01, 0.95), "walnut")
        m.box((W / 2 - 0.18, 0.025, H - 0.75), (s * (W / 4), -D / 2 - 0.02, 0.95), "maple2")
        m.box((0.03, 0.04, 0.16), (s * 0.06, -D / 2 - 0.03, 1.0), "brass")
    m.box((W - 0.06, 0.02, 0.24), (0, -D / 2 - 0.01, 0.3), "walnut")
    m.box((0.12, 0.03, 0.03), (0, -D / 2 - 0.03, 0.3), "brass")
    m.box((W + 0.08, D + 0.06, 0.08), (0, 0, H + 0.04), "walnut")
    m.prism([(-0.3, 0.0), (0.3, 0.0), (0.0, 0.14)], 0.04, (0, -D / 2, H + 0.08), "walnut")
    m.anchor("use", (0, -0.8, 0))
    m.save()


def bedside_lamp():
    m = P.Model("furn_bedside_lamp")
    m.cyl(0.08, 0.07, 0.03, (0, 0, 0), "brass", seg=8)
    m.cyl(0.05, 0.035, 0.2, (0, 0, 0.03), "crock", seg=8)
    m.cyl(0.012, 0.012, 0.08, (0, 0, 0.23), "brass", seg=5)
    m.part("light", origin=(0, 0, 0.26))
    m.cyl(0.12, 0.07, 0.15, (0, 0, 0.26), "glow_shade", seg=8, open_top=True)
    m.cyl(0.115, 0.065, 0.145, (0, 0, 0.262), "shade", seg=8, inside=True)
    m.part("body")
    m.save()


def bench():
    m = P.Model("furn_bench")
    L, D, H = 1.5, 0.34, 0.45
    for k in range(2):
        m.box((L, D / 2 - 0.01, 0.05), (0, (k - 0.5) * D / 2, H - 0.025), ("old_wood", "old_wood3")[k])
    for x in (-L / 2 + 0.15, L / 2 - 0.15):
        m.prism([(-0.15, 0.0), (0.15, 0.0), (0.11, H - 0.05), (-0.11, H - 0.05)], 0.05, (x, 0, 0), "old_wood2", rot=(0, 0, 90))
    m.box((L - 0.3, 0.04, 0.08), (0, 0, 0.2), "old_wood2")
    m.anchor("sit_1", (-0.4, -0.15, H))
    m.anchor("sit_2", (0.4, -0.15, H))
    m.save()


def porch_swing():
    m = P.Model("furn_porch_swing")
    L, H = 1.5, 2.4
    # a slatted swing seat hanging on chains from a frame (A-frame stand so it can stand anywhere)
    for x in (-L / 2 - 0.25, L / 2 + 0.25):
        m.board((x, -0.6, 0.0), (x, 0.0, H), 0.08, 0.08, "old_wood2", up=(1, 0, 0))
        m.board((x, 0.6, 0.0), (x, 0.0, H), 0.08, 0.08, "old_wood2", up=(1, 0, 0))
    m.board((-L / 2 - 0.35, 0.0, H + 0.02), (L / 2 + 0.35, 0.0, H + 0.02), 0.12, 0.12, "old_wood")
    m.part("seat", origin=(0, 0, H))
    sz = 0.48
    for k in range(5):
        m.box((L, 0.08, 0.035), (0, -0.2 + k * 0.1, sz), ("new_wood", "new_wood2")[k % 2])
    for k in range(4):
        m.box((L, 0.035, 0.08), (0, 0.24, sz + 0.12 + k * 0.11), ("new_wood2", "new_wood")[k % 2], rot=(-12, 0, 0))
    for x in (-L / 2 + 0.03, L / 2 - 0.03):
        m.box((0.05, 0.46, 0.05), (x, 0.0, sz + 0.25), "new_wood2")
        m.box((0.05, 0.05, 0.28), (x, -0.2, sz + 0.12), "new_wood2")
        for (y0, y1) in ((-0.2, -0.05), (0.22, 0.05)):
            m.board((x, y0, sz + 0.02), (x, y1 * 0.2, H - 0.04), 0.012, 0.012, "iron")
    cushion(m, (L - 0.1, 0.4, 0.06), (0, 0.0, sz + 0.05), "fabric_rust", puff=0.4)
    m.part("body")
    m.anchor("sit_1", (-0.35, -0.1, sz))
    m.anchor("sit_2", (0.35, -0.1, sz))
    m.save()


def coat_hooks():
    m = P.Model("furn_coat_hooks")
    # a peg rail on the wall with a coat, a scarf and a hat (back at z = 0)
    m.box((1.0, 0.04, 0.12), (0, -0.02, 1.65), "walnut")
    for k in range(4):
        x = -0.36 + k * 0.24
        m.cyl(0.018, 0.022, 0.1, (x, -0.04, 1.63), "walnut2", rot=(-80, 0, 0), seg=6)
    m.box((0.42, 0.12, 0.8), (-0.36, -0.12, 1.18), "fabric_green2", taper=0.75)          # coat
    m.box((0.12, 0.13, 0.3), (-0.36, -0.13, 1.45), "fabric_green")
    m.box((0.08, 0.05, 0.7), (-0.12, -0.08, 1.3), "fabric_rust")                        # scarf
    m.box((0.085, 0.055, 0.04), (-0.12, -0.08, 1.0), "fabric_cream")
    m.cyl(0.18, 0.18, 0.02, (0.12, -0.12, 1.55), "walnut2", rot=(80, 0, 0), seg=10)     # a hat
    m.cyl(0.1, 0.09, 0.12, (0.12, -0.14, 1.55), "walnut2", rot=(80, 0, 0), seg=10)
    m.save()


def welcome_mat():
    m = P.Model("furn_welcome_mat")
    m.slab([(-0.4, -0.25, 0.015), (0.4, -0.25, 0.015), (0.4, 0.25, 0.015), (-0.4, 0.25, 0.015)], 0.015, "straw2", side_m="straw")
    m.slab([(-0.33, -0.18, 0.017), (0.33, -0.18, 0.017), (0.33, 0.18, 0.017), (-0.33, 0.18, 0.017)], 0.001, "straw")
    pts = [(math.cos(math.radians(90 + 36 * k)) * (0.1 if k % 2 == 0 else 0.045), math.sin(math.radians(90 + 36 * k)) * (0.1 if k % 2 == 0 else 0.045), 0.0185) for k in range(10)]
    m.slab(pts, 0.001, "fabric_rust")
    m.save()


def dog_bed():
    m = P.Model("furn_dog_bed")
    rings = []
    for (r, z) in ((0.42, 0.0), (0.46, 0.08), (0.42, 0.2), (0.33, 0.22), (0.3, 0.1)):
        rings.append([(math.cos(2 * math.pi * k / 14) * r * 1.25, math.sin(2 * math.pi * k / 14) * r, z) for k in range(14)])
    m.loft(rings, "fabric_rust", cap_m="fabric_rust", cap_m2="fabric_cream")
    m.cyl(0.36, 0.36, 0.1, (0, 0, 0.0), "fabric_cream", seg=14)
    m.box((0.3, 0.12, 0.05), (0.1, 0.0, 0.12), "fabric_green", rot=(0, 0, 30))
    m.save()


def workbench():
    m = P.Model("furn_workbench")
    L, D, H = 1.8, 0.7, 0.9
    for k in range(4):
        y = -D / 2 + (k + 0.5) * D / 4
        m.box((L, D / 4 - 0.008, 0.07), (0, y, H - 0.035), ("old_wood", "old_wood3")[k % 2])
    for x in (-L / 2 + 0.1, L / 2 - 0.1):
        for y in (-D / 2 + 0.08, D / 2 - 0.08):
            m.box((0.09, 0.09, H - 0.07), (x, y, (H - 0.07) / 2), "old_wood2")
        m.box((0.07, D - 0.1, 0.07), (x, 0, 0.2), "old_wood2")
    m.box((L - 0.2, D - 0.15, 0.03), (0, 0, 0.22), "old_wood3")
    # vice, a mallet, a saw on the back board, a pegboard of tools
    m.box((0.2, 0.12, 0.12), (L / 2 - 0.2, -D / 2 - 0.02, H - 0.06), "iron")
    m.cyl(0.012, 0.012, 0.24, (L / 2 - 0.32, -D / 2 - 0.12, H - 0.06), "steel2", rot=(0, 90, 0), seg=5)
    m.box((L, 0.04, 0.7), (0, D / 2 - 0.02, H + 0.35), "old_wood2")
    for k, (x, c) in enumerate(((-0.6, "steel"), (-0.3, "walnut"), (0.0, "steel"), (0.3, "cast_iron"))):
        m.box((0.05, 0.03, 0.3), (x, D / 2 - 0.05, H + 0.35), c)
    m.box((0.6, 0.02, 0.16), (0.6, D / 2 - 0.05, H + 0.45), "steel")
    m.box((0.12, 0.08, 0.08), (-0.4, -0.1, H + 0.04), "walnut2")
    m.anchor("use", (0, -0.75, 0))
    m.save()


def desk():
    m = P.Model("furn_desk")
    L, D, H = 1.3, 0.65, 0.76
    m.box((L, D, 0.04), (0, 0, H - 0.02), "walnut")
    for s in (-1, 1):
        m.box((0.42, D - 0.04, H - 0.04), (s * (L / 2 - 0.23), 0, (H - 0.04) / 2), "walnut2")
        for k in range(3):
            z = 0.12 + k * 0.22
            m.box((0.38, 0.02, 0.18), (s * (L / 2 - 0.23), -D / 2 - 0.0, z), "walnut")
            m.cyl(0.015, 0.015, 0.02, (s * (L / 2 - 0.23), -D / 2 - 0.02, z), "brass", rot=(90, 0, 0), seg=6)
    # the ranch ledger open on it, an inkwell and a brass lamp
    m.box((0.42, 0.3, 0.02), (0.0, -0.05, H + 0.01), "paper_light")
    m.box((0.01, 0.3, 0.025), (0.0, -0.05, H + 0.012), "walnut2")
    m.cyl(0.03, 0.03, 0.05, (0.35, 0.1, H), "ink", seg=6)
    m.cyl(0.07, 0.06, 0.03, (-0.45, 0.15, H), "brass", seg=8)
    m.cyl(0.01, 0.01, 0.3, (-0.45, 0.15, H + 0.03), "brass", seg=5)
    m.part("light", origin=(-0.45, 0.15, H + 0.33))
    m.cyl(0.12, 0.05, 0.1, (-0.45, 0.15, H + 0.28), "glow_shade", seg=8, open_top=True)
    m.part("body")
    m.anchor("use", (0, -0.65, 0))
    m.save()


def map_board():
    m = P.Model("furn_map_board")
    # a cork board on the wall with the valley map and pins (back at z = 0, hangs at 1.0 .. 1.9)
    with m.at((0, -0.03, 1.45)):
        m.box((1.3, 0.04, 0.9), (0, 0, 0), "walnut")
        m.box((1.2, 0.045, 0.8), (0, -0.005, 0), "maple2")
        m.box((1.0, 0.05, 0.66), (0, -0.008, 0.0), "paper_light")
        for (x, z, c) in ((-0.3, 0.1, "leaf_green"), (0.15, -0.12, "fabric_blue"), (0.25, 0.18, "leaf_green"), (-0.1, -0.2, "fabric_mustard")):
            m.box((0.3, 0.052, 0.2), (x, -0.009, z), c, rot=(0, 20 * x, 0))
        m.board((-0.4, -0.04, -0.25), (0.42, -0.04, 0.27), 0.01, 0.005, "ink", up=(0, -1, 0))
        for k, (x, z, c) in enumerate(((-0.35, 0.2, "red"), (0.1, -0.05, "red"), (0.38, 0.22, "brass"), (-0.2, -0.22, "paint_blue"), (0.3, -0.25, "red"))):
            m.cyl(0.018, 0.018, 0.04, (x, -0.03, z), c, rot=(90, 0, 0), seg=6)
        m.box((0.12, 0.052, 0.09), (0.45, -0.01, -0.3), "paper")
    m.save()


def wash_stand():
    m = P.Model("furn_wash_stand")
    W, D, H = 0.7, 0.45, 0.8
    for x in (-W / 2 + 0.03, W / 2 - 0.03):
        for y in (-D / 2 + 0.03, D / 2 - 0.03):
            leg(m, x, y, H, 0.045, "walnut", turned=True)
    m.box((W, D, 0.03), (0, 0, H), "maple")
    m.box((W - 0.06, D - 0.06, 0.02), (0, 0, 0.2), "walnut2")
    m.box((W, 0.03, 0.2), (0, D / 2 - 0.015, H + 0.1), "walnut2")
    m.cyl(0.2, 0.12, 0.09, (0, -0.02, H + 0.015), "enamel", seg=12, open_top=True)
    m.cyl(0.19, 0.11, 0.085, (0, -0.02, H + 0.02), "enamel", seg=12, inside=True)
    m.cyl(0.17, 0.17, 0.004, (0, -0.02, H + 0.07), "water", seg=12)
    m.cyl(0.07, 0.09, 0.22, (0.22, 0.08, 0.22), "enamel", seg=8)
    m.box((0.4, 0.012, 0.3), (0, -D / 2 - 0.01, H - 0.12), "fabric_cream")
    m.anchor("use", (0, -0.6, 0))
    m.save()


def bathtub():
    m = P.Model("furn_bathtub")
    L, W, H = 1.6, 0.75, 0.6
    rings = []
    for (sx, sy, z) in ((0.88, 0.8, 0.12), (1.0, 1.0, H), (0.94, 0.9, H)):
        rings.append([(math.cos(2 * math.pi * k / 16) * L / 2 * sx, math.sin(2 * math.pi * k / 16) * W / 2 * sy, z) for k in range(16)])
    m.loft(rings[:2], "enamel", cap_m="enamel", cap_m2="enamel")
    m.slab([(math.cos(2 * math.pi * k / 16) * L / 2 * 0.9, math.sin(2 * math.pi * k / 16) * W / 2 * 0.85, H - 0.04) for k in range(16)], 0.02, "water")
    for (x, y) in ((-0.55, -0.22), (0.55, -0.22), (-0.55, 0.22), (0.55, 0.22)):
        m.cyl(0.05, 0.04, 0.14, (x, y, 0.0), "brass", seg=6)
    m.cyl(0.02, 0.02, 0.25, (L / 2 - 0.12, 0, H), "brass", seg=6)
    m.board((L / 2 - 0.12, 0, H + 0.24), (L / 2 - 0.25, 0, H + 0.2), 0.03, 0.03, "brass")
    m.anchor("use", (0, -0.7, 0))
    m.save()


def wheelbarrow():
    m = P.Model("wheelbarrow")
    # wooden tray on a steel frame, one spoked wheel at the front (+Z), two handles and legs at the back
    m.part("wheel", origin=(0, -0.68, 0.2))
    with m.at((0, -0.68, 0.2), (0, 90, 0)):
        m.cyl(0.2, 0.2, 0.07, (0, 0, -0.035), "iron", seg=12)
        m.cyl(0.14, 0.14, 0.074, (0, 0, -0.037), "paint_red", seg=12)
        m.cyl(0.04, 0.04, 0.1, (0, 0, -0.05), "steel2", seg=6)
    m.part("body")
    for s in (-1, 1):
        m.board((s * 0.06, -0.68, 0.2), (s * 0.3, 0.75, 0.62), 0.04, 0.04, "steel2", up=(0, 0, 1))
        m.cyl(0.02, 0.022, 0.16, (s * 0.31, 0.72, 0.6), "walnut", rot=(-75, 0, 0), seg=6)
        m.board((s * 0.25, 0.3, 0.42), (s * 0.27, 0.36, 0.0), 0.04, 0.04, "steel2", up=(1, 0, 0))
        m.box((0.08, 0.05, 0.02), (s * 0.27, 0.37, 0.01), "steel2")
    tray = [(-0.32, -0.45, 0.45), (0.32, -0.45, 0.45), (0.38, 0.35, 0.62), (-0.38, 0.35, 0.62)]
    floor = [(-0.22, -0.3, 0.32), (0.22, -0.3, 0.32), (0.25, 0.3, 0.42), (-0.25, 0.3, 0.42)]
    m.slab(floor, 0.02, "old_wood2")
    for (a, b, c, d) in ((floor[0], floor[1], tray[1], tray[0]), (floor[1], floor[2], tray[2], tray[1]), (floor[2], floor[3], tray[3], tray[2]), (floor[3], floor[0], tray[0], tray[3])):
        m.slab([d, c, b, a], 0.025, "old_wood", side_m="old_dark", bot_m="old_wood3")
    m.anchor("load", (0, 0.0, 0.5))
    m.anchor("handles", (0, 0.85, 0))
    m.save()


ALL = {f.__name__: f for f in (rocking_chair, coffee_table, bookshelf, wall_clock, firewood_rack, potted_fir, christmas_tree,
                               stockings, counter_sink, cold_box, double_bed, bunk_bed, nightstand, wardrobe, bedside_lamp,
                               bench, porch_swing, coat_hooks, welcome_mat, dog_bed, workbench, desk, map_board, wash_stand,
                               bathtub, wheelbarrow)}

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
