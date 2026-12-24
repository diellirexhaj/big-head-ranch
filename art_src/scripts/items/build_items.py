"""Big Head Ranch - hand-held items: tools, food (3 bite stages), fish & junk catches.
Run (from the project root):
  blender --background --factory-startup --python art_src/scripts/items/build_items.py [-- tools food fish | name ...]
Blender space: Z up, FRONT = +Y (exports to Godot -Z forward). Origin = hand grip point.
"""
import bpy, sys, os, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itemlib as I
from itemlib import F, P, sphere, rbox, cyl, cyl_between, lathe, tube, torus, lathe_m, slab, lobe

UP = [0, 1, 0]          # godot direction helpers for metadata
FWD = [0, 0, -1]


# ====================================================================== TOOLS
def hoe():
    o = []
    o += P.ctube([(0, 0, -0.36), (0.004, 0.002, 0.0), (-0.003, -0.002, 0.36), (0, 0, 0.70)],
                 [0.019, 0.018, 0.017, 0.016], 'wood', sides=10, n=3)
    o.append(sphere((0, 0, -0.372), (0.023, 0.023, 0.018), 'darkwood', 10, 6))
    o.append(cyl((0, 0, 0.695), 0.021, 0.07, 'darkmetal', 12, bevel=0.006))
    o += P.ctube([(0, 0, 0.72), (0, 0.03, 0.772), (0, 0.085, 0.772), (0, 0.112, 0.735)], 0.0115,
                 'darkmetal', sides=8, n=3)
    blade = P.soft_box((0, 0, 0), (0.19, 0.016, 0.112), 'metal', r=0.007, seg=2, cuts=(2, 0, 1),
                       fn=P.chain(P.taper(axis=2, scale_axes=(0,), amt=0.12), P.sag(0, 2, -0.006)))
    F.xform(blade, (0, 0.118, 0.676), (-14, 0, 0))
    o.append(blade)
    for sx in (-1, 1):
        o.append(sphere((sx * 0.018, 0.128, 0.712), 0.006, 'darkmetal', 6, 4))
    return o, (0, 0, 0)


def axe():
    o = []
    o += P.ctube([(0, 0, -0.24), (0, -0.008, 0.05), (0, 0.006, 0.32), (0, 0, 0.57)],
                 [0.019, 0.016, 0.017, 0.019], 'wood', sides=10, n=3)
    o.append(sphere((0, -0.004, -0.255), (0.024, 0.03, 0.02), 'darkwood', 10, 6))
    head = P.soft_box((0, 0, 0), (0.062, 0.17, 0.11), 'red', r=0.015, seg=2, cuts=(0, 2, 0),
                      fn=P.chain(P.taper(axis=1, scale_axes=(0,), amt=0.3),
                                 P.taper(axis=1, scale_axes=(2,), amt=-0.22)))
    F.xform(head, (0, 0.018, 0.515))
    o.append(head)
    bit = P.soft_box((0, 0, 0), (0.036, 0.06, 0.17), 'metal', r=0.009, seg=2, cuts=(0, 1, 3),
                     fn=lambda v, S: Vector((v.x * (1 - 0.55 * (2 * v.y / S.y + 1) / 2),
                                             v.y + 0.018 * (1 - (2 * v.z / S.z) ** 2), v.z)))
    F.xform(bit, (0, 0.125, 0.515))
    o.append(bit)
    poll = P.soft_box((0.0, -0.085, 0.515), (0.066, 0.04, 0.088), 'darkmetal', r=0.014, seg=2)
    o.append(poll)
    o.append(sphere((0, 0, 0.578), (0.016, 0.022, 0.01), 'darkwood', 8, 5))
    return o, (0, 0, 0)


def snow_shovel():
    o = []
    o += P.ctube([(0, 0, -0.29), (0, 0.003, 0.15), (0, -0.004, 0.62)], 0.018, 'wood', sides=10, n=3)
    # D-grip at the bottom
    for sx in (-1, 1):
        o += P.ctube([(0, 0, -0.27), (sx * 0.035, 0, -0.31), (sx * 0.058, 0, -0.37), (sx * 0.058, 0, -0.42)],
                     0.012, 'dark', sides=7, n=2, ends=False)
    o.append(cyl_between((-0.072, 0, -0.425), (0.072, 0, -0.425), 0.017, 'dark', 10))
    o.append(cyl((0, 0, -0.265), 0.023, 0.05, 'dark', 12, bevel=0.006))
    o.append(cyl((0, 0, 0.44), 0.024, 0.07, 'dark', 12, bevel=0.006))

    def scoop(v, S):
        u, w = 2 * v.x / S.x, 2 * v.z / S.z
        v.y += 0.055 * u ** 4 + 0.03 * (w + 1) ** 2 / 4 - 0.012
        return v
    blade = P.soft_box((0, 0, 0), (0.40, 0.02, 0.33), 'shovel', r=0.009, seg=1, cuts=(4, 0, 3), fn=scoop)
    F.xform(blade, (0, 0.022, 0.62))
    o.append(blade)
    # metal wear strip on the far (top) edge
    pts = []
    for k in range(7):
        x = -0.19 + 0.38 * k / 6
        pts.append((x, 0.022 + 0.055 * (2 * x / 0.4) ** 4 + 0.03 - 0.012, 0.785))
    o += P.ctube(pts, 0.011, 'metal', sides=6, n=2)
    # back bracket where the shaft meets the blade
    o.append(P.soft_box((0, -0.006, 0.53), (0.07, 0.022, 0.12), 'dark', r=0.008, seg=1))
    return o, (0, 0, 0)


def fishing_rod():
    o = []
    o.append(sphere((0, 0, -0.165), (0.023, 0.023, 0.016), 'dark', 10, 6))

    def cork_r(i, j, a):
        return 1.0 + (0.045 if j % 2 else 0.0)
    prof = [(0.0, -0.162)] + [(0.021 + 0.003 * math.sin(math.pi * k / 7), -0.16 + 0.19 * k / 7)
                              for k in range(8)] + [(0.0, 0.03)]
    o.append(lathe(prof, 'cork', 10, radial=cork_r))
    o.append(cyl((0, 0, 0.07), 0.016, 0.085, 'darkmetal', 10, bevel=0.004, bseg=1))
    o.append(lathe([(0, 0.11), (0.019, 0.11), (0.019, 0.13), (0.016, 0.18), (0.013, 0.2), (0, 0.205)], 'cork', 10))
    o += P.ctube([(0, 0, 0.19), (0, 0.004, 0.6), (0, 0.018, 1.0), (0, 0.05, 1.27)],
                 [0.011, 0.0085, 0.006, 0.0038], 'rod', sides=6, n=3)
    # guides on the reel side (+Y)
    for z, rr in ((0.42, 0.016), (0.68, 0.012), (0.93, 0.009), (1.15, 0.007)):
        yb = 0.018 * ((z - 0.2) / 0.8) ** 2
        ring = torus((0, 0, 0), rr, 0.0026, 'metal', 8, 3)
        F.xform(ring, (0, yb + 0.012 + rr, z), (0, 0, 0))
        o.append(ring)
        o.append(cyl_between((0, yb, z - 0.008), (0, yb + 0.012, z), 0.0022, 'metal', 4))
    o.append(sphere((0, 0.05, 1.272), 0.007, 'metal', 6, 4))
    # chunky reel hanging on the +Y side
    o.append(P.soft_box((0, 0.034, 0.07), (0.014, 0.04, 0.04), 'darkmetal', r=0.005, seg=1))
    o.append(sphere((0, 0.088, 0.06), (0.042, 0.04, 0.047), 'red', 12, 7))
    o.append(cyl((0, 0.088, 0.114), 0.037, 0.04, 'metal', 14, bevel=0.006, bseg=1))
    o.append(cyl((0, 0.088, 0.142), 0.027, 0.018, 'red', 12, bevel=0.005, bseg=1))
    o += P.ctube([(0.04, 0.088, 0.06), (0.064, 0.09, 0.05), (0.08, 0.09, 0.035)], 0.006, 'darkmetal',
                 sides=6, n=2)
    o.append(rbox((0.088, 0.094, 0.028), (0.03, 0.026, 0.034), 'cream', p=0.6, seg=10, ring=6))
    return o, (0, 0, 0)


def watering_can():
    o = []

    def wob(i, j, a):
        return 1 + 0.015 * math.sin(3 * a + j)
    body = lathe([(0, 0), (0.085, 0), (0.095, 0.012), (0.1, 0.06), (0.099, 0.13), (0.09, 0.172),
                  (0.065, 0.195), (0, 0.202)], 'cangreen', 16, radial=wob)
    F.xform(body, scale=(1, 0.88, 1))
    o.append(body)
    for z, R in ((0.012, 0.094), (0.15, 0.097)):
        t = torus((0, 0, z), R, 0.007, 'gold', 16, 4)
        F.xform(t, scale=(1, 0.88, 1))
        o.append(t)
    # filler opening on top
    o.append(F.xform(lathe_m([(0, 0.18), (0.04, 0.18), (0.042, 0.215), (0.036, 0.218), (0.034, 0.21), (0, 0.208)],
                             ['cangreen', 'cangreen', 'gold', 'gold', 'water'], 14), (0, -0.02, 0)))
    # top handle arch
    o += P.ctube([(0, -0.07, 0.17), (0, -0.07, 0.25), (0, -0.03, 0.302), (0, 0.03, 0.29), (0, 0.065, 0.18)],
                 0.0125, 'cangreen', sides=8, n=3)
    # spout + rose
    sp = [(0, 0.07, 0.045), (0, 0.15, 0.12), (0, 0.22, 0.21), (0, 0.255, 0.255)]
    o += P.ctube(sp, [0.024, 0.018, 0.014, 0.013], 'cangreen', sides=10, n=3, ends=False)
    o.append(sphere((0, 0.072, 0.045), 0.024, 'cangreen', 10, 6))
    d = (Vector(sp[3]) - Vector(sp[2])).normalized()
    rose = lathe([(0.0, -0.005), (0.014, -0.005), (0.03, 0.022), (0.036, 0.03), (0.034, 0.036), (0.0, 0.04)],
                 'gold', 14)
    I.axis_to(rose, Vector(sp[3]) - d * 0.006, d)
    o.append(rose)
    face_c = Vector(sp[3]) + d * 0.033
    q = Vector((0, 0, 1)).rotation_difference(d)
    for k in range(7):
        if k == 0:
            off = Vector((0, 0, 0))
        else:
            a = 2 * math.pi * k / 6
            off = Vector((math.cos(a) * 0.018, math.sin(a) * 0.018, 0))
        o.append(sphere(face_c + q @ off, 0.0042, 'dark', 5, 3))
    return o, (0, -0.03, 0.302)


def feed_bucket():
    o = []
    prof = [(0, 0), (0.08, 0), (0.086, 0.006), (0.11, 0.2), (0.112, 0.205), (0.106, 0.205),
            (0.084, 0.014), (0, 0.014)]
    o.append(lathe_m(prof, ['metal', 'metal', 'metal', 'metal', 'metal', 'darkmetal', 'darkmetal'], 20))
    for z in (0.065, 0.135):
        R = 0.086 + (0.11 - 0.086) * z / 0.2
        o.append(torus((0, 0, z), R + 0.001, 0.0045, 'darkmetal', 20, 4))
    o.append(torus((0, 0, 0.205), 0.109, 0.0085, 'metal', 20, 6))

    def lump(i, j, a):
        return 1 + 0.05 * math.sin(5 * a + 2 * j) * (j > 0)
    o.append(lathe([(0.104, 0.18), (0.1, 0.2), (0.08, 0.214), (0.045, 0.224), (0, 0.228)], 'feed', 16, radial=lump))
    rnd = random.Random(4)
    for k in range(7):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.01, 0.07)
        z = 0.228 - 0.35 * (r / 0.104) ** 2 * 0.06 - 0.002
        o.append(sphere((math.cos(a) * r, math.sin(a) * r, z + 0.004), (0.007, 0.005, 0.004), 'corn', 5, 3,
                        rot=(0, 0, math.degrees(a))))
    for sx in (-1, 1):
        o.append(sphere((sx * 0.111, 0, 0.18), (0.006, 0.016, 0.016), 'darkmetal', 8, 5))
    pts = [(math.cos(t) * 0.114, 0, 0.18 + 0.15 * math.sin(t)) for t in [math.pi * k / 10 for k in range(11)]]
    o.append(tube(pts, 0.0055, 'darkmetal', 6))
    o.append(cyl_between((-0.04, 0, 0.33), (0.04, 0, 0.33), 0.016, 'wood', 10, bevel=0.005))
    return o, (0, 0, 0.33)


def seed_pouch():
    o = []

    def wob(i, j, a):
        if j >= 8:
            return 1 + 0.16 * math.sin(7 * a)
        return 1 + 0.06 * math.sin(3 * a + j * 0.9)
    prof = [(0, 0.0), (0.035, 0.002), (0.058, 0.02), (0.067, 0.05), (0.064, 0.085), (0.05, 0.112),
            (0.032, 0.132), (0.022, 0.143), (0.026, 0.153), (0.04, 0.168), (0.044, 0.176), (0.03, 0.174),
            (0.0, 0.166)]
    sack = lathe(prof, 'cloth', 16, radial=wob)
    F.deform(sack, lambda v: Vector((v.x, v.y * 0.86, v.z)))
    o.append(sack)
    o.append(torus((0, 0, 0.144), 0.024, 0.0055, 'string', 14, 5))
    for sx, L in ((1, 0.05), (-1, 0.04)):
        a = Vector((sx * 0.012, 0.02, 0.144))
        b = Vector((sx * 0.026, 0.05, 0.144 - L * 0.6))
        c = Vector((sx * 0.024, 0.056, 0.144 - L))
        o.append(tube([a, b, c], [0.004, 0.0038, 0.0035], 'string', 5))
        o.append(sphere(c, 0.0065, 'string', 6, 4))
    o.append(sphere((0, 0.054, 0.058), (0.026, 0.006, 0.026), 'patch', 12, 6))
    o.append(P.ctube([(0, 0.06, 0.042), (0.002, 0.061, 0.06)], 0.0025, 'leafgreen', sides=5, n=1, ends=False)[0])
    for sx in (-1, 1):
        o.append(lobe((0.002, 0.061, 0.06), (sx * 0.8, 0.0, 0.6), 0.02, 0.013, 0.004, (0, 1, 0), 'leafgreen'))
    # a few stitches round the patch
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        o.append(sphere((math.cos(a) * 0.022, 0.06, 0.058 + math.sin(a) * 0.022), (0.004, 0.002, 0.0015),
                        'darkwood', 5, 3, rot=(0, -math.degrees(a) + 90, 0)))
    return o, (0, 0, 0.144)


# ====================================================================== FOOD
def cocoa_mug(stage):
    S = 1.1
    o = []
    prof = [(0, 0), (0.044, 0), (0.048, 0.003), (0.05, 0.012), (0.051, 0.05), (0.051, 0.058), (0.051, 0.072),
            (0.051, 0.08), (0.05, 0.106), (0.048, 0.112), (0.044, 0.112), (0.042, 0.106), (0.042, 0.012), (0, 0.012)]
    mats = ['red', 'red', 'red', 'red', 'white', 'white', 'white', 'red', 'red', 'red', 'white', 'white', 'white']
    mug = lathe_m([(r * S, z * S) for r, z in prof], mats, 20,
                  radial=lambda i, j, a: 1 + 0.012 * math.sin(2 * a + 0.5))
    o.append(mug)
    # holly on the white band, front (+Y)
    hy = 0.0515 * S
    for sx in (-1, 1):
        o.append(lobe((sx * 0.004, hy + 0.003, 0.068 * S), (sx, 0, 0.25), 0.024, 0.013, 0.004, (0, 1, 0), 'holly'))
    for dx, dz in ((0, 0.0745), (-0.006, 0.0700), (0.006, 0.0700)):
        o.append(sphere((dx, hy + 0.006, dz * S), 0.0045, 'red', 6, 4))
    # handle (loop centre = grip)
    hc = (0, -0.08 * S, 0.06 * S)
    h = torus((0, 0, 0), 0.025 * S, 0.0095 * S, 'red', 16, 6)
    F.xform(h, hc, (0, 90, 0))
    o.append(h)
    lvl = [0.098, 0.078, 0.058][stage] * S
    ri = 0.0425 * S
    o.append(lathe([(0, lvl - 0.004), (ri, lvl - 0.004), (ri, lvl), (0, lvl)], 'cocoa', 20))
    mallows = [((0.012, 0.014, 0.0), 'marshmallow', 15), ((-0.016, 0.006, 0.0), 'pinkmallow', -30),
               ((0.0, -0.016, 0.0), 'marshmallow', 50), ((-0.002, 0.004, 0.014), 'marshmallow', 70)]
    keep = [4, 2, 0][stage]
    for (x, y, dz), m, rz in mallows[:keep]:
        o.append(rbox((x * S, y * S, lvl + 0.006 + dz), (0.021, 0.021, 0.017), m, p=0.5, seg=10, ring=6,
                      rot=(18 if dz else 8, 10, rz)))
    return o, hc, None


def burger(stage):
    o = []
    seg = 16
    o.append(lathe([(0, 0), (0.056, 0), (0.063, 0.006), (0.066, 0.016), (0.064, 0.024), (0, 0.025)], 'bun', seg))
    o.append(lathe([(0, 0.022), (0.064, 0.022), (0.069, 0.03), (0.068, 0.041), (0.062, 0.047), (0, 0.048)],
                   'patty', seg, radial=lambda i, j, a: 1 + 0.025 * math.sin(5 * a + j)))
    cheese = P.soft_box((0, 0, 0), (0.112, 0.112, 0.006), 'cheese', r=0.0025, seg=1, cuts=(3, 3, 0),
                        fn=lambda v, S: Vector((v.x, v.y, v.z - 0.016 * max(0.0, (math.hypot(v.x, v.y) - 0.05) / 0.03) ** 2)))
    F.xform(cheese, (0, 0, 0.0505), (0, 0, 22))
    o.append(cheese)
    let = lathe([(0, 0.053), (0.07, 0.053), (0.075, 0.057), (0.07, 0.061), (0, 0.061)], 'lettuce', 18,
                radial=lambda i, j, a: 1 + 0.05 * math.sin(6 * a))
    F.deform(let, lambda v: Vector((v.x, v.y, v.z + 0.004 * math.sin(6 * math.atan2(v.y, v.x) + 1.0) *
                                    (math.hypot(v.x, v.y) / 0.07) ** 3)))
    o.append(let)
    o.append(lathe([(0, 0.058), (0.054, 0.058), (0.057, 0.063), (0.054, 0.068), (0, 0.068)], 'tomato', 16,
                   loc=(0.006, -0.004, 0)))
    top = [(0, 0.065), (0.064, 0.065), (0.068, 0.071), (0.066, 0.084), (0.058, 0.097), (0.042, 0.107),
           (0.022, 0.112), (0, 0.114)]
    o.append(lathe(top, 'bun', seg))
    rnd = random.Random(7)
    for k in range(7):
        a = 2 * math.pi * k / 7 + rnd.uniform(-0.3, 0.3)
        r = rnd.uniform(0.015, 0.048)
        z = 0.114 - 0.049 * (r / 0.064) ** 2.2 + 0.001
        tilt = math.degrees(math.atan2(r, 0.06))
        o.append(sphere((math.cos(a) * r, math.sin(a) * r, z), (0.0055, 0.0032, 0.0022), 'seed', 5, 3,
                        rot=(0, 0, math.degrees(a) + rnd.uniform(40, 140))))
    bites = [[], [dict(center=(0.01, 0.07, 0.06), R=0.036, teeth=5)],
             [dict(center=(0.01, 0.07, 0.06), R=0.036, teeth=5),
              dict(center=(-0.014, 0.034, 0.06), R=0.054, teeth=6, phase=0.3)]][stage]
    o = I.apply_bites(o, bites, {'bun': 'crumb', 'patty': 'meat'})
    return o, (0, -0.066, 0.056), {'bite_dir': FWD}


def sandwich(stage):
    out = round_outline = I.round_tri((-0.074, 0.0), (0.074, 0.0), (0.0, 0.112), 0.014, 4)
    to3 = lambda u, v, w: (u, w, v)
    o = []
    o.append(slab(round_outline, -0.033, -0.014, 'crumb', 'crust', 0.005, to3))
    c = sum([Vector(p) for p in round_outline], Vector((0, 0))) / len(round_outline)

    def scaled(k, wob=0.0, n=0, ph=0.0, off=(0, 0)):
        pts = []
        for i, p in enumerate(round_outline):
            p = Vector(p)
            d = p - c
            kk = k + (wob * math.sin(n * math.atan2(d.y, d.x) + ph) if n else 0)
            pts.append(c + d * kk + Vector(off))
        return pts
    o.append(slab(scaled(1.07, 0.035, 9), -0.015, -0.009, 'lettuce', 'lettuce', 0.002, to3))
    o.append(slab(scaled(1.03, 0.012, 5, 1.0), -0.0095, -0.002, 'ham', 'ham', 0.002, to3))
    ch = slab(scaled(0.97, off=(0.006, -0.004)), -0.0025, 0.0025, 'cheese', 'cheese', 0.0015, to3)
    o.append(ch)
    o.append(slab(round_outline, 0.002, 0.021, 'crumb', 'crust', 0.005, to3))
    bites = [[], [dict(center=(0.012, 0, 0.118), R=0.04, axis=(0, 1, 0), teeth=5)],
             [dict(center=(0.012, 0, 0.118), R=0.04, axis=(0, 1, 0), teeth=5),
              dict(center=(-0.012, 0, 0.088), R=0.058, axis=(0, 1, 0), teeth=6, phase=0.25)]][stage]
    o = I.apply_bites(o, bites, {'crumb': 'crumb'})
    return o, (0, -0.006, 0.006), {'bite_dir': UP}


def pie_slice(stage):
    o = []
    T = Vector((0, 0.13))
    R = 0.15
    arc = []
    for k in range(9):
        th = math.radians(-24 + 48 * k / 8)
        arc.append(T + R * Vector((math.sin(th), -math.cos(th))))
    outline = [T] + arc[::-1]
    # make CCW in (x, y)
    o.append(slab([Vector((p.x * 1.03, p.y)) for p in outline], 0.0, 0.01, 'crust', 'crust', 0.003))
    o.append(slab(outline, 0.007, 0.046, 'pumpkin', 'pumpkin', 0.004))
    pts, radii = [], []
    for k in range(9):
        th = math.radians(-23.5 + 47 * k / 8)
        p = T + (R - 0.011) * Vector((math.sin(th), -math.cos(th)))
        pts.append((p.x, p.y, 0.036))
        radii.append(0.0155 if k % 2 == 0 else 0.0135)
    rim = P.ctube(pts, radii, 'crust', sides=8, n=2, ends=False)[0]
    F.deform(rim, lambda v: Vector((v.x, v.y, max(v.z, 0.006))))
    o.append(rim)
    o.append(lathe([(0, 0), (0.021, 0), (0.023, 0.008), (0.016, 0.015), (0.017, 0.02), (0.01, 0.028),
                    (0.004, 0.036), (0, 0.04)], 'cream', 14, loc=(0, 0.035, 0.044),
                   radial=lambda i, j, a: 1 + 0.14 * math.sin(5 * a + j * 1.3)))
    for k, (x, y) in enumerate(((0.012, 0.08), (-0.01, 0.06), (0.006, 0.105), (-0.016, 0.03))):
        o.append(sphere((x, y, 0.0465), (0.003, 0.003, 0.001), 'darkbrown', 5, 3))
    bites = [[], [dict(center=(0.004, 0.14, 0.03), R=0.046, teeth=5)],
             [dict(center=(0.004, 0.14, 0.03), R=0.046, teeth=5),
              dict(center=(-0.006, 0.088, 0.03), R=0.062, teeth=6, phase=0.4)]][stage]
    o = I.apply_bites(o, bites, {'crust': 'crumb'})
    return o, (0, -0.02, 0.03), {'bite_dir': FWD}


def soup_bowl(stage):
    o = []
    prof = [(0, 0), (0.036, 0), (0.04, 0.004), (0.038, 0.01), (0.06, 0.025), (0.077, 0.05), (0.083, 0.066),
            (0.084, 0.071), (0.08, 0.075), (0.076, 0.071), (0.071, 0.054), (0.055, 0.03), (0.03, 0.017), (0, 0.015)]
    mats = ['bowl'] * 6 + ['white'] * 7
    o.append(lathe_m(prof, mats, 22, radial=lambda i, j, a: 1 + 0.01 * math.sin(3 * a)))
    inner = [(0.076, 0.071), (0.071, 0.054), (0.055, 0.03), (0.03, 0.017), (0.0, 0.015)]

    def r_at(z):
        for (r1, z1), (r2, z2) in zip(inner, inner[1:]):
            if z2 <= z <= z1:
                t = (z - z2) / (z1 - z2)
                return r2 + (r1 - r2) * t
        return 0.03
    lvl = [0.062, 0.045, 0.026][stage]
    rr = r_at(lvl) + 0.002
    o.append(lathe([(0, lvl - 0.004), (rr, lvl - 0.004), (rr, lvl), (0, lvl)], 'soup', 22))
    rnd = random.Random(3 + stage)
    nc, nh = [(4, 5), (2, 3), (1, 1)][stage]
    for k in range(nc):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.0, rr - 0.02)
        o.append(P.soft_box((math.cos(a) * r, math.sin(a) * r, lvl + 0.001), (0.013, 0.013, 0.01), 'carrot',
                            r=0.003, seg=1, rot=(rnd.uniform(-15, 15), 0, rnd.uniform(0, 90))))
    for k in range(nh):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.0, rr - 0.012)
        o.append(sphere((math.cos(a) * r, math.sin(a) * r, lvl + 0.0005), (0.006, 0.004, 0.0015), 'leafgreen',
                        6, 3, rot=(0, 0, rnd.uniform(0, 180))))
    # spoon resting in the bowl, handle out over the rim toward +X/-Y
    sp = Vector((0.012, 0.012, lvl + 0.002))
    sb = sphere((0, 0, 0), (0.017, 0.024, 0.006), 'metal', 12, 6)
    F.xform(sb, sp, (8, -6, 35))
    o.append(sb)
    hd = Vector((0.4, -0.55, 0.0)).normalized()
    a = sp + hd * 0.02
    o += P.ctube([a, Vector((0.055, -0.055, 0.079)), Vector((0.075, -0.09, 0.098))],
                 [0.0045, 0.004, 0.0065], 'metal', sides=6, n=3)
    return o, (0, 0, 0), {'bite_dir': UP}


def gingerbread_man(stage):
    o = []
    T = 0.0085
    head = sphere((0, 0, 0), (0.036, 0.034, T), 'ginger', 16, 6)
    F.xform(head, (0, 0, 0.122), (90, 0, 0))
    body = rbox((0, 0, 0), (0.07, 0.072, 2 * T), 'ginger', p=0.6, seg=16, ring=6)
    F.xform(body, (0, 0, 0.066), (90, 0, 0))
    o += [head, body]

    def limb(a, b, r=0.0145):
        parts = P.ctube([a, b], r, 'ginger', sides=8, n=1)
        for p in parts:
            F.deform(p, lambda v: Vector((v.x, v.y * T / r, v.z)))
        return parts
    o += limb((-0.024, 0, 0.084), (-0.064, 0, 0.076))       # left arm, relaxed
    o += limb((0.024, 0, 0.086), (0.06, 0, 0.108))          # right arm, waving
    o += limb((-0.012, 0, 0.045), (-0.03, 0, 0.012), 0.016)
    o += limb((0.012, 0, 0.045), (0.03, 0, 0.012), 0.016)
    fy = T * 0.95
    for sx in (-1, 1):
        I.cartoon_eye((sx * 0.012, fy, 0.131), (0, 1, 0), 0.0068, o, white='icing', seg=8, ring=5, mini=False,
                      sink=0.5)
        o.append(sphere((sx * 0.023, fy - 0.001, 0.116), (0.0055, 0.0015, 0.004), 'blush', 6, 3))
    o.append(P.ctube([(-0.013, fy, 0.114), (0, fy + 0.0005, 0.106), (0.013, fy, 0.114)], 0.0022, 'icing',
                     sides=5, n=3)[0])
    for z, m in ((0.084, 'red'), (0.066, 'leafgreen'), (0.048, 'red')):
        o.append(sphere((0, fy, z), (0.0065, 0.004, 0.0065), m, 7, 4))
    # icing squiggles at wrists and ankles
    for (cx, cz, ang) in ((-0.054, 0.0775, 90), (0.051, 0.1025, 58), (-0.027, 0.02, 20), (0.027, 0.02, -20)):
        d = Vector((math.cos(math.radians(ang)), 0, math.sin(math.radians(ang))))
        n = Vector((-d.z, 0, d.x))
        pts = [Vector((cx, fy - 0.0005, cz)) + d * (-0.011 + 0.0073 * k) + n * (0.003 if k % 2 else -0.003)
               for k in range(4)]
        o.append(tube(pts, 0.0019, 'icing', 4))
    bites = [[], [dict(center=(0.012, 0, 0.166), R=0.034, axis=(0, 1, 0), teeth=5)],
             [dict(center=(0.004, 0, 0.142), R=0.05, axis=(0, 1, 0), teeth=6),
              dict(center=(0.058, 0, 0.1), R=0.03, axis=(0, 1, 0), teeth=4, phase=0.2)]][stage]
    o = I.apply_bites(o, bites, {'ginger': 'cookie'})
    return o, (0, 0, 0.03), {'bite_dir': UP}


def carrot_snack(stage):
    o = []
    prof = [(0, -0.004), (0.016, 0.0), (0.025, 0.01), (0.027, 0.035), (0.025, 0.065), (0.021, 0.095),
            (0.015, 0.125), (0.009, 0.15), (0.004, 0.166), (0, 0.172)]
    body = lathe(prof, 'carrot', 12,
                 radial=lambda i, j, a: 1.0 - (0.07 if (j % 2 and 2 < j < 8) else 0.0) + 0.03 * math.sin(2 * a + j))
    F.deform(body, lambda v: Vector((v.x + 0.008 * math.sin(v.z * 14), v.y, v.z)))
    o.append(body)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        o.append(lobe((0, 0, 0.0), (math.cos(a) * 0.45, math.sin(a) * 0.45, -1), 0.055, 0.03, 0.009,
                      (-math.sin(a), math.cos(a), 0), 'leafgreen', fan=0.4))
    o.append(sphere((0, 0, -0.003), (0.012, 0.012, 0.008), 'leafgreen', 8, 4))
    bites = [[], [dict(center=(0.012, 0, 0.17), R=0.042, axis=(0, 1, 0), teeth=5)],
             [dict(center=(0.008, 0, 0.13), R=0.068, axis=(0, 1, 0), teeth=7, phase=0.15)]][stage]
    o = I.apply_bites(o, bites, {'carrot': 'carrotcut'})
    return o, (0, 0, 0.03), {'bite_dir': UP}


TOOLS = [
    ('hoe', hoe, 'Fist round the handle 1/3 up from the butt; blade on top, blade faces -Z', 'two_hands'),
    ('watering_can', watering_can, 'Fist round the top of the arched handle (origin on the handle bar); spout points -Z', 'one_hand_low'),
    ('axe', axe, 'Fist round the handle 1/3 up from the butt; head on top, cutting edge faces -Z', 'two_hands'),
    ('fishing_rod', fishing_rod, 'Fist round the cork just below the reel seat; tip at +Y, reel hangs on the -Z side', 'one_hand_up'),
    ('seed_pouch', seed_pouch, 'Pinch the gathered neck above the drawstring; bag hangs below', 'one_hand_low'),
    ('feed_bucket', feed_bucket, 'Fist round the wooden grip on the bail (origin = grip centre); bucket hangs below', 'one_hand_low'),
    ('snow_shovel', snow_shovel, 'Lead hand on the shaft 1/3 up (origin); D-grip at the bottom (y -0.42) for the 2nd hand; scoop on top facing -Z', 'two_hands'),
]

FOOD = [
    ('cocoa_mug', cocoa_mug, 'Fingers through the handle loop (origin = loop centre); mug body sits on the -Z side; sip from the top', 'one_hand_up'),
    ('burger', burger, 'Fingers on the back edge (+Z side) at mid height; bites come out of the -Z side', 'one_hand_up'),
    ('pie_slice', pie_slice, 'Pinch the rolled crust at the back (+Z); slice lies flat, tip points -Z and is bitten first', 'one_hand_up'),
    ('sandwich', sandwich, 'Pinch the bottom crust edge (origin); triangle stands upright, bitten from the top corner', 'one_hand_up'),
    ('soup_bowl', soup_bowl, 'Palm under the bowl foot (origin = bottom centre); spoon handle sticks out toward +X/+Z', 'one_hand_up'),
    ('gingerbread_man', gingerbread_man, 'Pinch the lower body between the legs; cookie upright, face toward -Z, head bitten first', 'one_hand_up'),
    ('carrot_snack', carrot_snack, 'Fist round the fat top end just above the leaves; tip points +Y and is bitten first', 'one_hand_up'),
]


def build_tools(names=None):
    for stem, fn, grip, hold in TOOLS:
        if names and stem not in names:
            continue
        parts, gp = fn()
        I.finish(parts, stem, 'tool', gp, grip, hold)


def build_food(names=None):
    for stem, fn, grip, hold in FOOD:
        if names and stem not in names:
            continue
        for st in range(3):
            res = fn(st)
            parts, gp = res[0], res[1]
            extra = dict(res[2] or {})
            extra['stage'] = st
            extra['stages'] = [stem + '.glb', stem + '_bite1.glb', stem + '_bite2.glb']
            if stem == 'cocoa_mug':
                extra['bite_dir'] = UP
            name = stem if st == 0 else '%s_bite%d' % (stem, st)
            I.finish(parts, name, 'food', gp, grip, hold, extra)


GROUPS = {'tools': build_tools, 'food': build_food}

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['tools', 'food', 'fish']
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    try:
        import build_fish
        GROUPS['fish'] = build_fish.build_fish
    except ImportError as e:
        print('[items] no fish module yet:', e)
    groups = [a for a in argv if a in GROUPS]
    names = [a for a in argv if a not in GROUPS]
    for g in groups:
        GROUPS[g]()
    if names:
        for g in GROUPS.values():
            g(names)
    I.write_json()
