# Hollowbrook-only furniture (design 11.4) and the champion's belt: grandfather clock, gramophone, school desk,
# rocking horse, old shop sign, brass lantern, champion_belt. Same frame as the furniture (floor middle, use +Z).
#   blender -b -P art_src/scripts/props/hollowbrook.py -- [--pics]
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
P.NO_COLLIDERS = True
from mathutils import Vector
from furniture import leg
import ranch_small


def grandfather_clock():
    m = P.Model("furn_grandfather_clock")
    W, D = 0.52, 0.3
    m.box((W + 0.08, D + 0.06, 0.3), (0, 0, 0.15), "walnut")
    m.box((W - 0.06, D - 0.04, 1.2), (0, 0, 0.9), "walnut2", jitter=0.002)
    m.box((W - 0.2, 0.02, 0.9), (0, -D / 2 + 0.01, 0.95), "glass")
    m.board((0, -D / 2 + 0.03, 1.38), (0, -D / 2 + 0.03, 0.75), 0.012, 0.012, "brass")
    m.cyl(0.07, 0.07, 0.015, (0, -D / 2 + 0.03, 0.72), "brass", rot=(90, 0, 0), seg=12)
    m.box((W + 0.04, D + 0.04, 0.6), (0, 0, 1.8), "walnut", jitter=0.002)
    m.cyl(0.19, 0.19, 0.015, (0, -D / 2 - 0.02, 1.8), "paper_light", rot=(90, 0, 0), seg=16)
    m.ring(0.195, 0.012, (0, -D / 2 - 0.025, 1.8), "brass", seg=16, tseg=3)
    for k in range(12):
        a = 2 * math.pi * k / 12
        m.box((0.014, 0.004, 0.025), (math.cos(a) * 0.16, -D / 2 - 0.03, 1.8 + math.sin(a) * 0.16), "ink", rot=(0, -math.degrees(a) + 90, 0))
    m.box((0.01, 0.004, 0.12), (0.02, -D / 2 - 0.032, 1.84), "ink", rot=(0, -20, 0))
    m.box((0.01, 0.004, 0.09), (-0.03, -D / 2 - 0.032, 1.79), "ink", rot=(0, 60, 0))
    m.prism([(-0.36, 0.0), (0.36, 0.0), (0.2, 0.22), (-0.2, 0.22)], D + 0.06, (0, 0, 2.1), "walnut")
    for x in (-0.18, 0.0, 0.18):
        m.cyl(0.03, 0.0, 0.08, (x, 0, 2.32), "brass", seg=6)
    m.save()


def gramophone():
    m = P.Model("furn_gramophone")
    m.box((0.42, 0.42, 0.2), (0, 0, 0.1), "walnut", jitter=0.002)
    m.cyl(0.18, 0.18, 0.012, (0, 0, 0.2), "ink", seg=14)
    m.cyl(0.05, 0.05, 0.014, (0, 0, 0.205), "stamp_red", seg=10)
    m.board((0.15, 0.15, 0.22), (0.15, 0.15, 0.33), 0.03, 0.03, "brass")
    m.board((0.15, 0.15, 0.33), (0.0, 0.05, 0.25), 0.02, 0.02, "brass")
    # the horn: a flaring loft rising to the back-left
    rings = []
    for k, (r, f) in enumerate(((0.025, 0.0), (0.04, 0.25), (0.07, 0.5), (0.13, 0.75), (0.24, 1.0))):
        c = Vector((0.15, 0.15, 0.33)).lerp(Vector((-0.05, 0.25, 0.75)), f)
        ax = Vector((-0.2, 0.1, 0.42)).normalized()
        s = ax.cross(Vector((0, 0, 1))).normalized()
        u = ax.cross(s).normalized()
        rings.append([c + (s * math.cos(2 * math.pi * j / 10) + u * math.sin(2 * math.pi * j / 10)) * r for j in range(10)])
    m.loft(rings, "brass", cap_m="brass", cap_m2="hole")
    m.cyl(0.015, 0.015, 0.1, (0.21, -0.12, 0.12), "walnut2", rot=(0, 90, 0), seg=5)
    m.anchor("use", (0, -0.6, 0))
    m.save()


def school_desk():
    m = P.Model("furn_school_desk")
    # an iron-sided school desk with its bench seat in one piece, a slanted lid with an inkwell hole
    for x in (-0.38, 0.38):
        m.board((x, -0.35, 0.0), (x, -0.3, 0.42), 0.04, 0.04, "cast_iron", up=(1, 0, 0))
        m.board((x, 0.3, 0.0), (x, 0.25, 0.72), 0.04, 0.04, "cast_iron", up=(1, 0, 0))
        m.board((x, -0.35, 0.02), (x, 0.3, 0.02), 0.04, 0.04, "cast_iron", up=(1, 0, 0))
        m.ring(0.12, 0.012, (x, 0.0, 0.25), "cast_iron", seg=8, tseg=3, rot=(0, 0, 90))
    m.box((0.85, 0.28, 0.035), (0, -0.33, 0.42), "maple")
    m.box((0.85, 0.035, 0.25), (0, -0.48, 0.6), "maple", rot=(-10, 0, 0))
    m.box((0.85, 0.4, 0.035), (0, 0.18, 0.74), "maple2", rot=(10, 0, 0))
    m.box((0.85, 0.36, 0.14), (0, 0.2, 0.64), "walnut2")
    m.cyl(0.025, 0.025, 0.04, (0.3, 0.02, 0.77), "hole", seg=8)
    m.anchor("sit", (0, 0.42, -0.33))
    m.save()


def rocking_horse():
    m = P.Model("furn_rocking_horse")
    # two curved rockers, a carved wooden horse body with a painted saddle and a yarn mane
    for x in (-0.18, 0.18):
        pts = [(x, -0.55 + k * 0.183, 0.05 + 0.32 * ((k - 3) / 3.0) ** 2) for k in range(7)]
        for a, b in zip(pts[:-1], pts[1:]):
            m.board(a, b, 0.04, 0.05, "walnut", up=(0, 0, 1))
        m.board((x, -0.2, 0.08), (0, -0.15, 0.48), 0.04, 0.04, "walnut2", up=(1, 0, 0))
        m.board((x, 0.2, 0.08), (0, 0.15, 0.48), 0.04, 0.04, "walnut2", up=(1, 0, 0))
    m.box((0.18, 0.6, 0.2), (0, 0.0, 0.58), "paint_cream", jitter=0.003)
    m.board((0, -0.25, 0.62), (0, -0.4, 0.88), 0.12, 0.14, "paint_cream")
    m.box((0.12, 0.28, 0.13), (0, -0.48, 0.88), "paint_cream", rot=(-20, 0, 0))
    m.box((0.2, 0.22, 0.04), (0, 0.02, 0.69), "paint_red")
    m.box((0.04, 0.28, 0.06), (0, -0.27, 0.86), "fabric_rust", rot=(-50, 0, 0))
    for s in (-1, 1):
        m.box((0.03, 0.06, 0.06), (s * 0.04, -0.4, 1.0), "paint_cream")
        m.box((0.006, 0.02, 0.02), (s * 0.061, -0.53, 0.92), "ink")
    m.board((0, 0.3, 0.62), (0, 0.42, 0.42), 0.05, 0.05, "fabric_rust")
    m.board((-0.12, -0.35, 0.86), (0.12, -0.35, 0.86), 0.02, 0.02, "brass")
    m.save()


def shop_sign():
    m = P.Model("furn_old_shop_sign")
    # a weathered hanging shop sign on its wall bracket: "FEED & SEED" (wall at z = 0)
    m.board((0, 0.0, 2.4), (0, -0.95, 2.4), 0.05, 0.05, "cast_iron", up=(0, 0, 1))
    m.board((0, 0.0, 2.0), (0, -0.6, 2.38), 0.03, 0.03, "cast_iron", up=(1, 0, 0))
    for y in (-0.25, -0.8):
        m.board((0, y, 2.38), (0, y, 2.22), 0.01, 0.01, "cast_iron")
    with m.at((0, -0.52, 1.95)):
        m.box((0.05, 0.9, 0.5), (0, 0, 0), "paint_green", jitter=0.004)
        m.box((0.06, 0.94, 0.05), (0, 0, 0.25), "old_wood2")
        m.box((0.06, 0.94, 0.05), (0, 0, -0.25), "old_wood2")
        for s in (-1, 1):
            ranch_small.text_mesh(m, "FEED & SEED", 0.12, (s * 0.03, 0, 0), "paint_cream", depth=0.006, rot=(90, 0, 90 * s))
    m.save()


def brass_lantern():
    m = P.Model("furn_brass_lantern")
    # a square carriage lantern in brass with glass sides (glass glows) on a short stand
    m.cyl(0.1, 0.12, 0.04, (0, 0, 0), "brass", seg=8)
    m.box((0.18, 0.18, 0.04), (0, 0, 0.06), "brass")
    m.box((0.15, 0.15, 0.24), (0, 0, 0.2), "glow_shade")
    for x in (-0.08, 0.08):
        for y in (-0.08, 0.08):
            m.box((0.02, 0.02, 0.26), (x, y, 0.2), "brass")
    m.prism([(-0.12, 0.0), (0.12, 0.0), (0.0, 0.12)], 0.24, (0, 0, 0.33), "brass", side_m="copper")
    m.ring(0.05, 0.008, (0, 0, 0.48), "brass", seg=8, tseg=3)
    m.save()


def champion_belt():
    m = P.Model("champion_belt")
    # the boxing champion's belt lying flat: leather strap with a big brass plate and a star
    m.box((1.1, 0.12, 0.012), (0, 0, 0.006), "fabric_rust2")
    m.box((1.1, 0.03, 0.014), (0, -0.045, 0.007), "brass")
    m.box((1.1, 0.03, 0.014), (0, 0.045, 0.007), "brass")
    m.cyl(0.13, 0.13, 0.025, (0, 0, 0.0), "brass", seg=12)
    m.cyl(0.1, 0.1, 0.027, (0, 0, 0.0), "copper", seg=12)
    pts = [(math.cos(math.radians(90 + 36 * k)) * (0.07 if k % 2 == 0 else 0.03), math.sin(math.radians(90 + 36 * k)) * (0.07 if k % 2 == 0 else 0.03), 0.03) for k in range(10)]
    m.slab(pts, 0.006, "brass")
    for x in (-0.22, 0.22):
        m.box((0.12, 0.13, 0.02), (x, 0, 0.01), "brass")
    m.save()


ALL = {f.__name__: f for f in (grandfather_clock, gramophone, school_desk, rocking_horse, shop_sign, brass_lantern, champion_belt)}

if __name__ == "__main__":
    P.reset()
    for f in ALL.values():
        f()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            P.pics(key, cam)
