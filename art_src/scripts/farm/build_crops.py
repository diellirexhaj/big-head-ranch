"""Big Head Ranch - crops v2 ("cartoon garden"): 4 growth stages, soil plots, Christmas tree crop.
Blender Z-up, faces -Y, origin at ground center (z=0 = ground level the plot node sits on).
Soft, puffy, slightly wobbly shapes; smooth shading only (quad-sphere blobs, smooth revolves); plain
Principled base colours.
Run:
  blender --background --factory-startup --python art_src/scripts/farm/build_crops.py
"""
import bpy, bmesh, sys, os, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
from farmlib import sphere, rbox, box, cyl, cyl_between, lathe, tube

LIMIT = 1000
GOLDEN = math.radians(137.5)

F.PALETTE.update({
    'leaf': (0.38, 0.76, 0.28),        # bright cartoon green
    'leaflight': (0.60, 0.87, 0.36),
    'leafdark': (0.22, 0.57, 0.25),
    'potleaf': (0.27, 0.62, 0.30),
    'potleaf2': (0.40, 0.72, 0.32),
    'cabbage': (0.74, 0.92, 0.52),
    'cabbageout': (0.47, 0.78, 0.36),
    'carrot': (1.00, 0.55, 0.13),
    'potato': (0.84, 0.66, 0.42),
    'wheatgreen': (0.56, 0.80, 0.33),
    'wheatgold': (0.99, 0.79, 0.31),
    'wheatgold2': (0.90, 0.64, 0.23),
    'tree': (0.21, 0.62, 0.40),
    'treedark': (0.12, 0.43, 0.31),
    'bark': (0.55, 0.35, 0.21),
    'woodcut': (0.95, 0.82, 0.60),
    'soil': (0.50, 0.33, 0.21),
    'soil_wet': (0.30, 0.19, 0.13),
    'soil_hi': (0.58, 0.40, 0.26),
    'soil_wet_hi': (0.36, 0.23, 0.16),
})


# ------------------------------------------------------------------ local helpers
def orient(d, up=(0, 0, 1)):
    """Matrix mapping local +Y -> d, local +Z -> 'up' projected perpendicular to d."""
    y = Vector(d).normalized()
    u = Vector(up)
    if abs(y.dot(u.normalized())) > 0.97:
        u = Vector((0, -1, 0))
    z = (u - y * u.dot(y)).normalized()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed().to_4x4()


def dirv(az, el):
    return Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))




def unit_sphere_bm(seg, ring):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1.0)
    return bm


def qbox(loc=(0, 0, 0), size=(1, 1, 1), m='white', p=1.0, n=6, rot=(0, 0, 0)):
    """Rounded box / ellipsoid from a spherified cube (even tessellation, no poles).
    p=1 ellipsoid, p<1 boxier. tris = 12*n*n.  (copied from build_animals.py)"""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=n - 1, use_grid_fill=True)
    for v in bm.verts:
        x, y, z = v.co
        sx = x * math.sqrt(max(0.0, 1 - y * y / 2 - z * z / 2 + y * y * z * z / 3))
        sy = y * math.sqrt(max(0.0, 1 - z * z / 2 - x * x / 2 + z * z * x * x / 3))
        sz = z * math.sqrt(max(0.0, 1 - x * x / 2 - y * y / 2 + x * x * y * y / 3))
        v.co = Vector([math.copysign(abs(c) ** p, c) for c in (sx, sy, sz)])
    ob = F.from_bm(bm, 'qbox', m, True)
    return F.xform(ob, loc, rot, (size[0] / 2, size[1] / 2, size[2] / 2))


def qblob(c, r, m, n=3, rot=(0, 0, 0)):
    """Smooth soft ellipsoid (quad sphere). r scalar or (rx, ry, rz)."""
    rx, ry, rz = r if isinstance(r, (tuple, list)) else (r, r, r)
    return qbox(c, (2 * rx, 2 * ry, 2 * rz), m, 1.0, n, rot)


def pleaf(base, d, L, W, m='leaf', thick=0.3, curl=0.0, cup=0.0, seg=12, ring=4,
          up=(0, 0, 1), roundness=1.0):
    """Soft leaf from base along d (length L, width W). The outline is the sphere's equator, so
    'seg' controls outline smoothness; ring=3/4 is enough for a thin leaf.
    curl>0 droops the tip away from 'up', cup>0 lifts the edges, roundness>1 = fatter tip."""
    bm = unit_sphere_bm(seg, ring)
    for v in bm.verts:
        x, y, z = v.co
        t01 = (y + 1) / 2
        wk = 1.0 + (roundness - 1.0) * (t01 - 0.5)
        v.co = Vector((x * W / 2 * wk, (y + 1) * L / 2, z * max(W * thick / 2, 0.002)))
    for v in bm.verts:
        x, y, z = v.co
        z = z + cup * (x / (W / 2)) ** 2 * W * 0.35
        if abs(curl) > 1e-4:
            R = L / curl
            th = y / R
            sp = Vector((0, R * math.sin(th), -R * (1 - math.cos(th))))
            N = Vector((0, math.sin(th), math.cos(th)))
            v.co = Vector((x, 0, 0)) + sp + N * z
        else:
            v.co = Vector((x, y, z))
    ob = F.from_bm(bm, 'pleaf', m, True)
    ob.data.transform(Matrix.Translation(Vector(base)) @ orient(d, up))
    return ob


def place_z(ob, p, d):
    """Map an object built along +Z at origin onto point p, axis d."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(d).normalized())
    ob.data.transform(Matrix.Translation(Vector(p)) @ q.to_matrix().to_4x4())
    return ob


def curve_pts(base, d, length, side, bend=0.15, n=3):
    base = Vector(base)
    d = Vector(d).normalized()
    side = Vector(side)
    return [base + d * length * (k / (n - 1)) + side * length * bend * (k / (n - 1)) ** 2 for k in range(n)]


def lean(ob, ax=0.0, ay=0.0, h=1.0):
    """Soft cartoon lean: offset grows with (z/h)^2."""
    F.deform(ob, lambda v: Vector((v.x + ax * (max(v.z, 0) / h) ** 2,
                                   v.y + ay * (max(v.z, 0) / h) ** 2, v.z)))
    return ob


POS = [0]


# v2.1 readability: young sprouts are scaled up so they read inside a 2.2x-scaled soil plot
SPROUT_SCALE = {0: 1.3, 1: 1.12}


def done(ob, stem):
    if not stem.startswith(('xmas', 'soil')) and stem[-2] == '_' and stem[-1].isdigit():
        k = SPROUT_SCALE.get(int(stem[-1]), 1.0)
        if k != 1.0:
            F.xform(ob, scale=k)
    i = POS[0]
    POS[0] += 1
    F.finish(ob, 'crops', stem, layout_pos=((i % 6) * 1.2, (i // 6) * 1.2, 0), limit=LIMIT)


# ------------------------------------------------------------------ soil plots
def soil_plot(stem, m, mh):
    """Soft raised bed: rounded slab, two puffy side rows and a lumpy planting-hole rim in the
    middle (the crop grows out of the centre, where the soil is lowest)."""
    rnd = random.Random(7)
    parts = []
    slab = rbox((0, 0, 0.0), (1.0, 1.0, 0.07), m, p=0.35, seg=24, ring=6)
    F.deform(slab, lambda v: Vector((v.x, v.y, max(v.z, 0.0) * (1.0 + 0.12 * math.sin(v.x * 11 + 1) *
                                                                   math.sin(v.y * 9 + 2)))))
    parts.append(slab)
    for x in (-0.335, 0.335):
        r = rbox((x, 0, 0.035), (0.23, 0.88, 0.09), mh, p=0.8, seg=14, ring=7)
        F.deform(r, lambda v, x=x: Vector((v.x + 0.016 * math.sin(v.y * 8 + x * 6), v.y,
                                           max(v.z, 0.0) * (1.0 + 0.12 * math.sin(v.y * 13 + x)))))
        parts.append(r)
    hill = lathe([(0.06, 0.0), (0.09, 0.04), (0.14, 0.062), (0.20, 0.05), (0.26, 0.02)], mh, 16,
                 radial=lambda i, j, a: 1.0 + 0.10 * math.sin(3 * a + 1.3) * (j in (1, 2, 3)) +
                 0.05 * math.sin(5 * a))
    F.deform(hill, lambda v: Vector((v.x, v.y, v.z * (1.0 + 0.22 * math.sin(math.atan2(v.y, v.x) * 3 + 0.5) +
                                                       0.10 * math.sin(math.atan2(v.y, v.x) * 5 + 2.0)))))
    parts.append(hill)
    for x, y in ((-0.14, -0.36), (0.16, 0.34), (0.12, -0.40), (-0.17, 0.30)):
        parts.append(qblob((x + rnd.uniform(-0.02, 0.02), y, 0.03), (0.035, 0.028, 0.022), mh, 2,
                           rot=(0, 0, rnd.uniform(0, 180))))
    ob = F.join(parts, stem)
    done(ob, stem)


# ------------------------------------------------------------------ carrot
def carrot(stage):
    """Stems topped with big smooth puffs; stage 3 shows a fat orange shoulder."""
    rnd = random.Random(31 + stage)
    n, length, puff, s_rad = [(2, 0.085, 0.10, 0.010), (3, 0.11, 0.12, 0.012),
                              (4, 0.13, 0.14, 0.013), (5, 0.15, 0.16, 0.015)][stage]
    parts = []
    base_z = 0.03 if stage < 2 else 0.06
    top_z = [0.0, 0.0, 0.085, 0.14][stage]
    for k in range(n):
        az = k * 2 * math.pi / n + 0.5 + rnd.uniform(-0.25, 0.25)
        el = math.radians(62 + rnd.uniform(-6, 8))
        L = length * rnd.uniform(0.9, 1.08)
        d = dirv(az, el)
        out = Vector((math.cos(az), math.sin(az), 0))
        base = Vector((math.cos(az) * 0.012, math.sin(az) * 0.012, base_z + top_z * 0.8))
        pts = curve_pts(base, d, L, out - Vector((0, 0, 0.5)), bend=0.2)
        parts.append(tube(pts, [s_rad, s_rad * 0.88, s_rad * 0.8], 'leafdark', 6))
        tg = (pts[-1] - pts[-2]).normalized()
        P = puff * rnd.uniform(0.92, 1.08)
        # one fat, smooth, slightly squashed puff per stem (quad sphere = soft silhouette)
        q = qblob((0, 0, 0), (P * 0.62, P * 0.55, P * 0.5), 'leaf' if k % 2 == 0 else 'leaflight', 3)
        q.data.transform(Matrix.Translation(pts[-1] + tg * P * 0.3) @ orient(tg + Vector((0, 0, 0.6))) @
                         Matrix.Rotation(rnd.uniform(-0.4, 0.4), 4, 'Y'))
        parts.append(q)
    if stage >= 2:
        prof = ([(0.0, -0.02), (0.038, 0.0), (0.045, 0.04), (0.04, 0.07), (0.022, 0.086), (0.0, 0.09)]
                if stage == 2 else
                [(0.0, -0.08), (0.03, -0.07), (0.058, -0.03), (0.076, 0.025), (0.082, 0.07), (0.074, 0.105),
                 (0.048, 0.132), (0.0, 0.142)])
        parts.append(lathe(prof, 'carrot', 14, radial=lambda i, j, a: 1.0 + 0.035 * math.sin(3 * a + j)))
    parts.append(qblob((0, 0, base_z + top_z * 0.85), (0.022 + 0.004 * stage, 0.022 + 0.004 * stage, 0.016),
                       'leafdark', 2))
    ob = F.join(parts, 'carrot_%d' % stage)
    lean(ob, 0.012 * stage, -0.008 * stage, 0.3)
    done(ob, 'carrot_%d' % stage)


# ------------------------------------------------------------------ potato
def potato(stage):
    """Soft round leafy bush of a few big smooth blobs; stage 3 flowers + a potato peeking out."""
    rnd = random.Random(11 + stage)
    parts = []
    if stage == 0:
        parts.append(tube([(0, 0, 0.0), (0.004, 0, 0.07), (0.012, 0, 0.115)], [0.012, 0.011, 0.01],
                          'leafdark', 6))
        for a, el, L in ((0.3, 20, 0.105), (0.3 + math.pi, 24, 0.1), (1.9, 66, 0.08)):
            parts.append(pleaf((0.012, 0, 0.112), dirv(a, math.radians(el)), L, L * 0.9, 'potleaf2',
                               thick=0.4, curl=0.5, cup=0.35, seg=14, ring=4, roundness=1.5))
    else:
        # (azimuth, radial offset, z, radius)
        cfg = {1: [(0.0, 0.0, 0.12, 0.10), (0.6, 0.09, 0.075, 0.08), (3.4, 0.09, 0.075, 0.08)],
               2: [(0.0, 0.0, 0.19, 0.135)] + [(a, 0.15, 0.105, 0.11) for a in (0.3, 1.9, 3.5, 5.0)],
               3: [(0.0, 0.0, 0.25, 0.155)] + [(a, 0.19, 0.13, 0.13) for a in (0.1, 1.7, 3.3, 4.8)]}[stage]
        tops = []
        for i, (a, rr, z, r) in enumerate(cfg):
            c = Vector((math.cos(a) * rr, math.sin(a) * rr, z))
            r *= rnd.uniform(0.94, 1.06)
            m = 'potleaf2' if i == 0 else ('potleaf' if i % 2 else 'potleaf2')
            parts.append(qblob(c, (r, r * 0.96, r * 0.82), m, 3,
                               rot=(rnd.uniform(-10, 10), rnd.uniform(-10, 10), rnd.uniform(0, 90))))
            tops.append(c + Vector((0, 0, r * 0.8)))
        for a in (0.9, 3.0, 5.0):
            parts.append(tube([(0, 0, 0.0), (math.cos(a) * 0.04, math.sin(a) * 0.04, cfg[0][2] * 0.5)],
                              [0.014 + 0.003 * stage, 0.012], 'leafdark', 6, cap=False))
        if stage == 3:
            for i, p in enumerate([tops[0] + Vector((0.03, -0.04, -0.005)), tops[2], tops[4]]):
                p = Vector(p) + Vector((0, 0, 0.004))
                fwd = Vector((p.x, p.y, 0.9)).normalized() if p.xy.length > 0.05 else Vector((0.1, -0.2, 1)).normalized()
                petals = lathe([(0, -0.008), (0.06, 0.002), (0.03, 0.014), (0, 0.016)], 'white', 15,
                               radial=lambda i, j, a: 0.72 + 0.28 * math.cos(5 * a))
                place_z(petals, p, fwd)
                parts.append(petals)
                parts.append(sphere(p + fwd * 0.014, 0.022, 'yellow', 6, 4))
            # a potato peeking out of the soil at the front
            parts.append(qblob((0.08, -0.30, 0.055), (0.088, 0.066, 0.06), 'potato', 3, rot=(8, -10, 25)))
    ob = F.join(parts, 'potato_%d' % stage)
    if stage == 0:  # sprouts a touch bigger so they read in a 2+ m plot
        F.xform(ob, scale=1.2)
    lean(ob, -0.01 * stage, 0.006 * stage, 0.3)
    done(ob, 'potato_%d' % stage)


# ------------------------------------------------------------------ cabbage
def cabbage(stage):
    """A ball of soft cupped leaves."""
    rnd = random.Random(41 + stage)
    parts = []

    def outer(k, n, L, W, el, curl, base_z=0.02, m='cabbageout', r0=0.0, cup=0.8):
        a = k * 2 * math.pi / n + rnd.uniform(-0.12, 0.12) + 0.3
        b = Vector((math.cos(a) * r0, math.sin(a) * r0, base_z))
        return pleaf(b, dirv(a, math.radians(el + rnd.uniform(-5, 5))), L * rnd.uniform(0.92, 1.06),
                     W, m, thick=0.22, curl=curl, cup=cup, seg=14, ring=4, roundness=1.6)

    def wrap(k, n, r0, z0, L, W, el=72, curl=1.4):
        a = k * 2 * math.pi / n + 0.6
        return pleaf((math.cos(a) * r0, math.sin(a) * r0, z0), dirv(a + 0.35, math.radians(el)),
                     L, W, 'cabbage', thick=0.1, curl=curl, cup=0.65, seg=14, ring=4, roundness=1.2)

    if stage == 0:
        parts.append(tube([(0, 0, 0.0), (0, 0.004, 0.09)], [0.013, 0.011], 'leafdark', 6))
        for a in (0.4, 0.4 + math.pi):
            parts.append(pleaf((0, 0.004, 0.086), dirv(a, math.radians(30)), 0.11, 0.11, 'cabbageout',
                               thick=0.3, curl=0.4, cup=0.55, seg=14, ring=4, roundness=1.6))
        parts.append(qblob((0, 0.004, 0.095), 0.022, 'cabbage', 2))
    elif stage == 1:
        for k in range(5):
            parts.append(outer(k, 5, 0.19, 0.17, 46, 0.95))
        parts.append(qblob((0, 0, 0.07), 0.065, 'cabbage', 3))
    elif stage == 2:
        for k in range(6):
            parts.append(outer(k, 6, 0.25, 0.23, 44, 1.1))
        parts.append(qblob((0, 0, 0.13), (0.13, 0.13, 0.12), 'cabbage', 4))
        for k in range(3):
            parts.append(wrap(k, 3, 0.06, 0.035, 0.19, 0.21))
    else:
        parts.append(qblob((0, 0, 0.19), (0.19, 0.19, 0.175), 'cabbage', 4))
        for k in range(3):
            parts.append(wrap(k, 3, 0.10, 0.04, 0.30, 0.31))
        for k in range(6):
            parts.append(outer(k, 6, 0.30, 0.28, 38, 1.15, base_z=0.03, r0=0.05))
    ob = F.join(parts, 'cabbage_%d' % stage)
    if stage == 0:
        F.xform(ob, scale=1.2)
    done(ob, 'cabbage_%d' % stage)


# ------------------------------------------------------------------ wheat
def ear(tip, d, m, s=1.0):
    """Fat soft grain head: a rounded capsule with gentle kernel rings."""
    prof = [(0.0, 0.0), (0.019, 0.006), (0.029, 0.026), (0.033, 0.055), (0.032, 0.085), (0.027, 0.112),
            (0.016, 0.132), (0.0, 0.14)]
    prof = [(r * s, z * s) for r, z in prof]
    # braided look: each ring bulges on two opposite sides, alternating 90 deg ring to ring (soft, no points)
    e = lathe(prof, m, 8, radial=lambda i, j, a: 1.0 + 0.30 * max(0.0, math.cos(2 * a + math.pi * (j % 2)))
              * (1 < j < len(prof) - 1))
    return place_z(e, tip, d)


def blade(base, az, el, L, W, m, curl):
    return pleaf(base, dirv(az, el), L, W, m, thick=0.45, curl=curl, cup=0.25, seg=12, ring=3,
                 roundness=1.25)


def wheat(stage):
    rnd = random.Random(21 + stage)
    parts = []
    m = 'wheatgold' if stage == 3 else 'wheatgreen'
    mb = 'wheatgold2' if stage == 3 else 'leaf'
    nb, bl, bw = [(5, 0.13, 0.058), (7, 0.2, 0.062), (6, 0.21, 0.06), (4, 0.19, 0.06)][stage]
    for k in range(nb):
        a = k * GOLDEN + 0.2
        el = math.radians(rnd.uniform(52, 70))
        parts.append(blade((math.cos(a) * 0.02, math.sin(a) * 0.02, 0.02), a, el,
                           bl * rnd.uniform(0.88, 1.08), bw, mb, rnd.uniform(0.9, 1.3)))
    if stage >= 2:
        H = 0.46 if stage == 2 else 0.58
        n = 5 if stage == 2 else 6
        for k in range(n):
            a = k * 2 * math.pi / n + rnd.uniform(-0.3, 0.3)
            r0 = 0.02 + 0.015 * (k % 2)
            lean_a = math.radians(5 + 5 * (k % 3))
            h = H * rnd.uniform(0.85, 1.0)
            b = Vector((math.cos(a) * r0, math.sin(a) * r0, 0.0))
            out = Vector((math.cos(a), math.sin(a), 0))
            d = Vector((math.cos(a) * math.sin(lean_a), math.sin(a) * math.sin(lean_a), math.cos(lean_a)))
            nod = 0.10 if stage == 3 else 0.05
            pts = [b + d * h * t + out * h * nod * t ** 2.2 for t in (0, 0.45, 0.8, 1.0)]
            parts.append(tube(pts, [0.015, 0.014, 0.013, 0.012], m, 5, cap=False))
            tg = (pts[-1] - pts[-2]).normalized()
            if stage == 3:  # heavy golden ears nod outward
                tg = (tg + out * 0.75 - Vector((0, 0, 0.1))).normalized()
            parts.append(ear(pts[-1] - tg * 0.014, tg, m, 1.4 if stage == 3 else 1.1))
    ob = F.join(parts, 'wheat_%d' % stage)
    if stage == 0:
        F.xform(ob, scale=1.2)
    lean(ob, 0.015 * stage, 0.0, 0.6)
    done(ob, 'wheat_%d' % stage)


# ------------------------------------------------------------------ christmas tree
def tier(zb, h, r, lobes=5, seg=24, amp=0.09, droop=0.02, rot=0.0, top=False, m='tree', md='treedark'):
    """Soft 'gumdrop' pine tier: revolved, rim scalloped by a gentle sine wave (no notches),
    lobes droop softly, smooth shading. z from ~zb-droop to zb+h. top=True adds a round dome cap."""
    # (radius fraction, height fraction, scallop weight, droop weight)
    # v2.1: extra convex 'shoulder' ring so tier sides bulge like a gumdrop instead of a straight cone
    prof = [(0.84, 0.0, 1.0, 1.0), (1.0, 0.15, 1.0, 0.7), (0.91, 0.34, 0.6, 0.3), (0.64, 0.6, 0.2, 0.1)]
    if top:
        prof = [(0.84, 0.0, 1.0, 1.0), (1.0, 0.14, 1.0, 0.7), (0.9, 0.32, 0.6, 0.3), (0.66, 0.54, 0.2, 0.1),
                (0.34, 0.8, 0.0, 0.0)]
    bm = bmesh.new()
    under = bm.verts.new((0, 0, zb + h * 0.22))
    rings = []
    for rf, hf, sw, dw in prof:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg + rot
            w = 0.5 + 0.5 * math.cos(lobes * (a - rot))          # 1 at lobe centre, 0 between lobes
            k = 1.0 - amp * sw * (1.0 - w)
            zz = zb + h * hf - droop * dw * w + droop * 0.25 * dw * (1 - w)
            ring.append(bm.verts.new((math.cos(a) * r * rf * k, math.sin(a) * r * rf * k, zz)))
        rings.append(ring)
    topv = bm.verts.new((0, 0, zb + h * (1.0 if top else 0.95)))
    for i in range(seg):
        j = (i + 1) % seg
        bm.faces.new((under, rings[0][j], rings[0][i]))
        for q in range(len(rings) - 1):
            A, B = rings[q], rings[q + 1]
            bm.faces.new((A[i], A[j], B[j], B[i]))
        bm.faces.new((rings[-1][i], rings[-1][j], topv))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = F.from_bm(bm, 'tier', m, True)
    ob.data.materials.append(F.mat(md))
    for p in ob.data.polygons:
        if p.normal.z < -0.2:
            p.material_index = 1
    return ob


TREES = {  # height, tiers, base radius, trunk visible, trunk radius, radius falloff, lobes, segs per tier, tip
    0: (0.30, 2, 0.15, 0.05, 0.026, 0.38, 4, (20, 18), False),
    1: (0.80, 3, 0.29, 0.10, 0.045, 0.50, 4, (24, 22, 20), True),
    2: (1.40, 4, 0.36, 0.16, 0.060, 0.58, 4, (22, 22, 20, 18), True),
    3: (2.00, 5, 0.40, 0.20, 0.074, 0.62, 4, (20, 20, 20, 18, 16), True),
}


def tree_parts(stage, cut=False):
    H, n, R, th, tr, fall, lobes, segs, has_tip = TREES[stage]
    rnd = random.Random(51 + stage)
    parts = []
    z0 = -0.06 if cut else -0.01
    # trunk: fat soft stump with a little root flare (peeks out under the bottom tier)
    trunk_top = th + 0.12 * H
    trunk = lathe([(0.0, z0), (tr * 1.4, z0), (tr * 1.15, z0 + 0.03), (tr, z0 + 0.07 + 0.015 * stage),
                   (tr * 0.88, trunk_top), (0.0, trunk_top)], 'bark', 10)
    if cut:
        trunk.data.materials.append(F.mat('woodcut'))
        for p in trunk.data.polygons:
            if p.normal.z < -0.9:
                p.material_index = 1
    parts.append(trunk)
    rs = [R * (1 - fall * (i / max(n - 1, 1))) for i in range(n)]
    hs0 = [1.0 * r for r in rs]
    hs0[-1] *= 1.12
    ss0 = [0.66 * h for h in hs0]
    tipH = 0.05 * H if has_tip else 0.0
    total0 = sum(ss0[:-1]) + hs0[-1]
    c = (H - tipH - th) / total0
    zb = th
    for i in range(n):
        h = hs0[i] * c
        lb = lobes + (1 if i % 2 else 0)  # alternate 4/5 lobes so tiers don't line up
        last = i == n - 1
        t = tier(zb, h, rs[i], lobes=lb, seg=segs[i], amp=0.10, droop=0.05 * rs[i] / 0.4 + 0.008,
                 rot=rnd.uniform(0, 6.28), top=last)
        # wobble: tiny tilt + offset per tier, around the tier centre
        tilt = Matrix.Rotation(math.radians(rnd.uniform(-4, 4)), 4, 'X') @ \
            Matrix.Rotation(math.radians(rnd.uniform(-4, 4)), 4, 'Y')
        pivot = Vector((0, 0, zb + h * 0.3))
        off = Vector((rnd.uniform(-1, 1) * 0.025 * rs[i], rnd.uniform(-1, 1) * 0.025 * rs[i], 0))
        t.data.transform(Matrix.Translation(pivot + off) @ tilt @ Matrix.Translation(-pivot))
        parts.append(t)
        if not last:
            zb += ss0[i] * c
    top_z = zb + hs0[-1] * c
    if has_tip:
        # floppy Santa-hat tip: fat soft cone that flops over, with a round pom-pom
        a = rnd.uniform(0, 6.28)
        side = Vector((math.cos(a), math.sin(a), 0))
        tl = 0.11 * H
        base = Vector((0, 0, top_z - 0.5 * tl))
        pts = [base,
               base + Vector((0, 0, tl * 0.45)) + side * tl * 0.02,
               base + Vector((0, 0, tl * 0.8)) + side * tl * 0.12,
               base + Vector((0, 0, tl * 0.98)) + side * tl * 0.32,
               base + Vector((0, 0, tl * 0.92)) + side * tl * 0.52]
        rr = rs[-1] * 0.5
        parts.append(tube(pts, [rr, rr * 0.8, rr * 0.6, rr * 0.46, rr * 0.4], 'tree', 8))
        parts.append(qblob(pts[-1] + side * rr * 0.12, rr * 0.55, 'tree', 2))
    return parts


def xmas_tree(stage):
    ob = F.join(tree_parts(stage), 'xmas_tree_%d' % stage)
    lean(ob, 0.03 * stage / 3, -0.02 * stage / 3, TREES[stage][0])
    done(ob, 'xmas_tree_%d' % stage)


def xmas_tree_cut():
    ob = F.join(tree_parts(3, cut=True), 'xmas_tree_cut')
    lean(ob, 0.03, -0.02, TREES[3][0])
    F.xform(ob, rot=(90, 0, 0))  # apex -> -Y, trunk -> +Y
    mn, mx = F.bbox(ob)
    F.set_pivot(ob, (mn + mx) / 2)
    done(ob, 'xmas_tree_cut')


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    soil_plot('soil_plot', 'soil', 'soil_hi')
    soil_plot('soil_plot_wet', 'soil_wet', 'soil_wet_hi')
    for s in range(4):
        carrot(s)
    for s in range(4):
        potato(s)
    for s in range(4):
        cabbage(s)
    for s in range(4):
        wheat(s)
    for s in range(4):
        xmas_tree(s)
    xmas_tree_cut()
    F.save_blend('crops')
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
