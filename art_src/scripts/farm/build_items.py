"""Big Head Ranch - hand-held harvest / pickup items. Origin at bbox center.
Run: blender --background --python build_items.py
"""
import bpy, sys, os, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import build_crops as C
from farmlib import sphere, rbox, box, cyl, cyl_between, lathe, tube, torus
from build_crops import bleaf, place_z, dirv, frond, ear

LIMIT = 1200
POS = [0]


def done(parts, stem):
    ob = F.join(parts, stem)
    mn, mx = F.bbox(ob)
    F.set_pivot(ob, (mn + mx) / 2)
    i = POS[0]
    POS[0] += 1
    F.finish(ob, 'crops', stem, layout_pos=(i * 0.6, -3.0, 0.3), limit=LIMIT)


def lumpy(ob, amp, fx=31.0, fy=27.0, fz=23.0):
    F.deform(ob, lambda v: v + v.normalized() * amp * (math.sin(v.x * fx + 1.3) * math.cos(v.y * fy)
                                                        + 0.6 * math.sin(v.z * fz + 0.7)))
    return ob


def item_carrot():
    body = lathe([(0, 0), (0.008, 0.02), (0.017, 0.07), (0.027, 0.13), (0.036, 0.18), (0.038, 0.2),
                  (0.031, 0.215), (0, 0.22)], 'orange', 10,
                 radial=lambda i, j, a: 1.0 - 0.07 * (j % 2) * (1 if 1 < j < 6 else 0))
    F.deform(body, lambda v: Vector((v.x + 0.012 * math.sin(v.z * 12), v.y, v.z)))
    parts = [body]
    for k in range(4):
        az = k * math.pi / 2 + 0.6
        parts += frond(Vector((0, 0, 0.21)), az, math.radians(68), 0.12, 3, 0.9, 'green')
    done(parts, 'item_carrot')


def item_potato():
    p = sphere((0, 0, 0), (0.066, 0.048, 0.043), 'tan', 14, 9, rot=(0, 0, 15))
    lumpy(p, 0.0035)
    parts = [p]
    for d in ((0.6, -0.5, 0.5), (-0.5, -0.7, 0.3), (0.1, 0.6, 0.7), (-0.8, 0.2, -0.2), (0.9, 0.3, -0.1)):
        sp = F.surface_point((0, 0, 0), (0.066, 0.048, 0.043), d)
        parts.append(sphere(sp, 0.0055, 'brown', 6, 4))
    done(parts, 'item_potato')


def item_cabbage():
    parts = [sphere((0, 0, 0.1), (0.1, 0.1, 0.092), 'lightgreen', 14, 9)]
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.3
        parts.append(bleaf(Vector((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.012)), dirv(a, math.radians(62)),
                           0.17, 0.15, 'green', thick=0.14, curl=1.4, cup=0.7, seg=8, ring=5))
    done(parts, 'item_cabbage')


def item_wheat():
    random.seed(5)
    parts = []
    n = 11
    for k in range(n):
        a = k * C.GOLDEN
        rr = 0.012 + 0.012 * (k % 3)
        b = Vector((math.cos(a) * rr * 1.6, math.sin(a) * rr * 1.6, 0))
        m = Vector((math.cos(a) * rr * 0.7, math.sin(a) * rr * 0.7, 0.14))
        t = Vector((math.cos(a) * rr * 3.2, math.sin(a) * rr * 3.2, 0.33 + 0.03 * (k % 2)))
        parts.append(tube([b, m, t], [0.006, 0.0055, 0.005], 'gold', 4))
        d = (t - m).normalized()
        parts.append(ear(t - d * 0.006, d, 'gold', 1.15))
    parts.append(torus((0, 0, 0.14), 0.03, 0.011, 'red', 14, 6))
    # little bow knot on the band
    parts.append(sphere((0, -0.04, 0.14), (0.014, 0.01, 0.012), 'red', 8, 6))
    for s in (-1, 1):
        parts.append(bleaf((0, -0.04, 0.14), (s, -0.3, 0.2), 0.035, 0.022, 'red', thick=0.35, seg=6, ring=4,
                           up=(0, -1, 0)))
    done(parts, 'item_wheat')


def item_egg():
    done([lathe([(0, 0), (0.018, 0.006), (0.026, 0.022), (0.0275, 0.036), (0.023, 0.055), (0.013, 0.067),
                 (0, 0.071)], 'cream', 14)], 'item_egg')


def item_milk():
    b = lathe([(0, 0), (0.04, 0.0), (0.046, 0.008), (0.047, 0.03), (0.047, 0.11), (0.045, 0.13),
               (0.036, 0.152), (0.026, 0.172), (0.023, 0.188), (0.026, 0.192), (0.026, 0.198), (0, 0.199)],
              'milk', 16)
    F.sharp(b, 50)
    b.data.materials.append(F.mat('glass'))
    b.data.materials.append(F.mat('blue'))
    for p in b.data.polygons:
        if p.center.z > 0.138:
            p.material_index = 1
        elif 0.05 < p.center.z < 0.1:
            p.material_index = 2
    cap = cyl((0, 0, 0.203), 0.029, 0.016, 'red', 16, bevel=0.005, bseg=2)
    done([b, cap], 'item_milk')


def item_seed_bag():
    sack = rbox((0, 0, 0.075), (0.13, 0.07, 0.15), 'paper', p=0.35, seg=12, ring=10)
    F.deform(sack, lambda v: Vector((v.x, v.y * (1 - 0.35 * max(0, (v.z - 0.1) / 0.05)), v.z)))
    parts = [sack,
             box((0, 0, 0.152), (0.128, 0.05, 0.03), 'tan', bevel=0.008),
             box((0, -0.034, 0.072), (0.085, 0.008, 0.075), 'cream', bevel=0.003, bseg=1)]
    parts.append(tube([(0, -0.04, 0.045), (0, -0.041, 0.07), (0, -0.041, 0.088)], [0.004, 0.0035, 0.003],
                      'green', 5))
    for s in (-1, 1):
        parts.append(bleaf((0, -0.041, 0.086), (s, 0, 0.7), 0.03, 0.02, 'green', thick=0.4, seg=6, ring=4,
                           up=(0, -1, 0)))
    for x, z in ((-0.02, 0.04), (0.022, 0.045), (0.016, 0.03)):
        parts.append(sphere((x, -0.039, z), (0.004, 0.002, 0.0055), 'brown', 6, 4))
    done(parts, 'item_seed_bag')


def item_feed_bag():
    sack = rbox((0, 0, 0.19), (0.30, 0.18, 0.38), 'burlap', p=0.5, seg=16, ring=14)
    F.deform(sack, lambda v: Vector((v.x * (1 - 0.55 * max(0, (v.z - 0.27) / 0.11) ** 1.3),
                                     v.y * (1 - 0.5 * max(0, (v.z - 0.27) / 0.11) ** 1.3), v.z)))
    F.paint(sack, 'red', [((0, 0, 0.165), 0.0)])
    for p in sack.data.polygons:
        if 0.12 < p.center.z < 0.2:
            p.material_index = 1
    parts = [sack,
             lathe([(0.05, 0.36), (0.034, 0.395), (0.042, 0.42), (0.062, 0.445), (0.03, 0.455), (0, 0.45)],
                   'burlap', 10),
             torus((0, 0, 0.397), 0.037, 0.01, 'darkbrown', 14, 6)]
    done(parts, 'item_feed_bag')


def item_gift():
    S = 0.34
    parts = [box((0, 0, S / 2), (S, S, S), 'red', bevel=0.022, bseg=2),
             box((0, 0, S / 2), (S + 0.008, 0.07, S + 0.008), 'gold', bevel=0.006, bseg=1),
             box((0, 0, S / 2), (0.07, S + 0.008, S + 0.008), 'gold', bevel=0.006, bseg=1)]
    top = S + 0.004
    for s in (-1, 1):
        loop = torus((0, 0, 0), 0.05, 0.016, 'gold', 14, 6, rot=(90, 0, 0), scale=(1.0, 1.0, 0.75))
        F.xform(loop, (s * 0.048, 0, top + 0.035), (0, s * 35, s * 10))
        parts.append(loop)
        parts.append(bleaf((0, 0, top), (s * 0.5, -1, -0.15), 0.1, 0.045, 'gold', thick=0.25, curl=0.5,
                           seg=6, ring=4))
    parts.append(sphere((0, 0, top + 0.012), (0.026, 0.024, 0.02), 'gold', 10, 6))
    done(parts, 'item_gift')


def item_snowball():
    s = sphere((0, 0, 0), 0.06, 'snow', 14, 9)
    lumpy(s, 0.0022, 70, 60, 55)
    done([s], 'item_snowball')


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    for fn in (item_carrot, item_potato, item_cabbage, item_wheat, item_egg, item_milk, item_seed_bag,
               item_feed_bag, item_gift, item_snowball):
        fn()
    F.save_blend('items')
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
