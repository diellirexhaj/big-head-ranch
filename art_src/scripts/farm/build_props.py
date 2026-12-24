"""Big Head Ranch - ranch props, v2 cartoon pass (chunky, soft, slightly wonky / hand-made).
Blender Z-up, props face -Y, origin at ground center (z=0) unless noted (wreath_door: back-center).
Run: blender --background --factory-startup --python build_props.py [-- name name ...]
"""
import bpy, bmesh, sys, os, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
from farmlib import sphere, rbox, cyl, lathe, tube, torus

LIMIT = 5000

# warmer, slightly more saturated cartoon palette (local to this script's process)
F.PALETTE.update({
    'wood': (0.80, 0.54, 0.31), 'darkwood': (0.55, 0.35, 0.21), 'woodcut': (0.97, 0.84, 0.60),
    'red': (0.90, 0.22, 0.20), 'darkred': (0.66, 0.13, 0.14),
    'hay': (0.98, 0.82, 0.38), 'straw': (0.88, 0.66, 0.27), 'twine': (0.64, 0.40, 0.22),
    'metal': (0.70, 0.76, 0.82), 'darkmetal': (0.40, 0.46, 0.54),
    'water': (0.34, 0.66, 0.95), 'glass': (0.80, 0.93, 0.98),
    'lampgreen': (0.16, 0.30, 0.27), 'snow': (0.95, 0.97, 1.0),
    'giftblue': (0.30, 0.55, 0.92), 'giftpurple': (0.62, 0.40, 0.82), 'giftgreen': (0.24, 0.66, 0.40),
    'mailblue': (0.33, 0.62, 0.93), 'scarf2': (0.98, 0.93, 0.80), 'coal': (0.10, 0.09, 0.11),
    'twig': (0.45, 0.28, 0.16), 'carrot': (1.0, 0.52, 0.12), 'hatgreen': (0.22, 0.60, 0.36),
    'pine': (0.20, 0.52, 0.32), 'pinedark': (0.12, 0.36, 0.24), 'leafgreen': (0.32, 0.64, 0.34),
    'envelope': (0.99, 0.97, 0.92),
})


# ================================================================== helpers
def soft_box(loc=(0, 0, 0), size=(1, 1, 1), m='wood', r=None, seg=2, rot=(0, 0, 0), cuts=(0, 0, 0),
             fn=None):
    """Box with big round bevels (smooth shaded). cuts=(nx, ny, nz) extra loops so fn can bend it.
    fn(v_local, size) -> v deforms in local (centered, unrotated) space."""
    if r is None:
        r = 0.3 * min(size)
    r = min(r, min(size) * 0.49)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=r, offset_type='OFFSET',
                    profile_type='SUPERELLIPSE', segments=seg, profile=0.5, affect='EDGES',
                    clamp_overlap=True)
    for ax in range(3):
        n = cuts[ax]
        h = size[ax] / 2 - r
        for k in range(n):
            c = -h + 2 * h * (k + 1) / (n + 1)
            co = Vector((0, 0, 0))
            co[ax] = c
            no = Vector((0, 0, 0))
            no[ax] = 1.0
            bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), dist=1e-5,
                                   plane_co=co, plane_no=no)
    if fn:
        S = Vector(size)
        for v in bm.verts:
            v.co = fn(v.co.copy(), S)
    ob = F.from_bm(bm, 'sbox', m, True)
    return F.xform(ob, loc, rot, 1)


def sag(axis=0, disp=2, amt=0.02, power=2):
    """Deform: displace along `disp` by -amt * (1 - |2u/L|^power) where u is coord on `axis`."""
    def f(v, S):
        u = min(abs(2 * v[axis] / S[axis]), 1.0)
        v[disp] -= amt * (1 - u ** power)
        return v
    return f


def chain(*fns):
    def f(v, S):
        for g in fns:
            v = g(v, S)
        return v
    return f


def barrel(amt=0.04, axis=2):
    """Bulge the two other axes outward around the middle of `axis`."""
    def f(v, S):
        u = min(abs(2 * v[axis] / S[axis]), 1.0)
        k = 1 + amt * (1 - u * u)
        for a in range(3):
            if a != axis:
                v[a] *= k
        return v
    return f


def taper(axis=2, scale_axes=(0, 1), amt=0.1):
    """Scale scale_axes by (1 - amt * u) with u in [-1, 1] along axis (positive end narrower)."""
    def f(v, S):
        u = 2 * v[axis] / S[axis]
        k = 1 - amt * u
        for a in scale_axes:
            v[a] *= k
        return v
    return f


def puff(axis=1, amt=0.01):
    """Pillow: push the faces on both sides of `axis` outward, more in the middle."""
    def f(v, S):
        o = [a for a in range(3) if a != axis]
        w = 1.0
        for a in o:
            w *= max(0.0, 1 - (2 * v[a] / S[a]) ** 2)
        v[axis] += math.copysign(amt * w, v[axis])
        return v
    return f


def smooth_path(pts, n=4):
    """Catmull-Rom resample of a polyline (n samples per span)."""
    P = [Vector(p) for p in pts]
    out = []
    for i in range(len(P) - 1):
        p0 = P[i - 1] if i > 0 else P[i] * 2 - P[i + 1]
        p1, p2 = P[i], P[i + 1]
        p3 = P[i + 2] if i + 2 < len(P) else P[i + 1] * 2 - P[i]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-1])
    return out


def ctube(pts, radii, m, sides=8, n=4, caps=True, ends=True):
    """Smooth tube through control points; radii per control point (or scalar). ends -> ball caps."""
    sp = smooth_path(pts, n)
    if isinstance(radii, (int, float)):
        rr = [radii] * len(sp)
    else:
        rr = []
        for j in range(len(sp)):
            f = j / n
            i = min(int(f), len(radii) - 2)
            t = f - i
            rr.append(radii[i] * (1 - t) + radii[i + 1] * t)
    o = [tube(sp, rr, m, sides, cap=caps)]
    if ends:
        for k in (0, -1):
            if rr[k] > 1e-4:
                o.append(sphere(sp[k], rr[k], m, sides, max(4, sides // 2)))
    return o


def loop_tube(pts, r, m, sides=8):
    """Closed tube along a planar loop."""
    P = [Vector(p) for p in pts]
    n = len(P)
    c = sum(P, Vector()) / n
    pn = (P[0] - c).cross(P[n // 4] - c).normalized()
    bm = bmesh.new()
    rings = []
    for k in range(n):
        t = (P[(k + 1) % n] - P[k - 1]).normalized()
        out = t.cross(pn).normalized()
        rings.append([bm.verts.new(P[k] + (out * math.cos(2 * math.pi * i / sides) +
                                           pn * math.sin(2 * math.pi * i / sides)) * r)
                      for i in range(sides)])
    for k in range(n):
        A, B = rings[k], rings[(k + 1) % n]
        for i in range(sides):
            bm.faces.new((A[i], A[(i + 1) % sides], B[(i + 1) % sides], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return F.from_bm(bm, 'loop', m, True)


def loft(section, L, m, n=10, pe=0.35, center=(0.0, 0.0)):
    """Closed convex section [(x, z), ...] lofted along Y (-L/2..L/2) with rounded pill ends."""
    cx, cz = center
    bm = bmesh.new()
    rings = []
    for k in range(n + 1):
        phi = -math.pi / 2 + math.pi * k / n
        s = abs(math.cos(phi)) ** pe
        y = L / 2 * math.copysign(abs(math.sin(phi)) ** pe, math.sin(phi))
        if s < 1e-4:
            rings.append([bm.verts.new((cx, y, cz))])
        else:
            rings.append([bm.verts.new((cx + (x - cx) * s, y, cz + (z - cz) * s)) for x, z in section])
    N = len(section)
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        if len(A) == 1:
            for i in range(N):
                bm.faces.new((A[0], B[i], B[(i + 1) % N]))
        elif len(B) == 1:
            for i in range(N):
                bm.faces.new((A[i], B[0], A[(i + 1) % N]))
        else:
            for i in range(N):
                bm.faces.new((A[i], A[(i + 1) % N], B[(i + 1) % N], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return F.from_bm(bm, 'loft', m, True)


def arch_section(w, hb, ht, n=20, pb=0.35):
    """Mailbox-style section: boxy rounded bottom (depth hb below 0), round arch top (height ht)."""
    a = w / 2
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        if s >= 0:
            pts.append((a * c, ht * s))
        else:
            pts.append((a * math.copysign(abs(c) ** pb, c), -hb * abs(s) ** pb))
    return pts


def round_post(x, y, h, r, m='darkwood', lean=(0.0, 0.0), bulge=0.06, seg=12, dome=0.9):
    """Fat round post with a soft domed top; slight barrel bulge; leans by lean*(z) offsets."""
    prof = [(0.0, 0.0), (r * 1.06, 0.0), (r * 1.07, h * 0.06), (r * (1 + bulge), h * 0.45)]
    top = h - r * dome
    prof.append((r * 1.0, top))
    for k in (1, 2, 3):
        a = math.radians(90 * k / 4)
        prof.append((r * math.cos(a), top + r * dome * math.sin(a)))
    prof.append((0.0, h))
    ob = lathe(prof, m, seg)
    F.deform(ob, lambda v: Vector((v.x + lean[0] * v.z + x, v.y + lean[1] * v.z + y, v.z)))
    return [ob]


def nail(p, r=0.013):
    return sphere(p, r, 'darkmetal', 6, 4)


def mound(x, y, r=0.1, h=0.035):
    return lathe([(r, 0.0), (r * 0.8, h * 0.55), (r * 0.45, h * 0.92), (0.0, h)], 'soil', 12, loc=(x, y, 0))


def prism(pts, y0, y1, m, angle=30):
    """Extrude a convex 2D polygon [(x, z), ...] along Y from y0 to y1."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = F.from_bm(bm, 'prism', m, True)
    F.sharp(ob, angle)
    return ob


def paint_where(ob, m, pred):
    me = ob.data
    names = [x.name for x in me.materials]
    if m not in names:
        me.materials.append(F.mat(m))
        names.append(m)
    idx = names.index(m)
    for p in me.polygons:
        if pred(p.center, p.normal):
            p.material_index = idx
    return ob


def disk_y(c, r, t, m, seg=16):
    """Flat round disc facing -Y (soft edge)."""
    return sphere(c, (r, t / 2, r), m, seg, 6)


def bow(c, s=1.0, m='red', facing=(0, -1, 0.0), tails=True):
    """Puffy ribbon bow (two loops + knot + tails) centred at c, front facing `facing`."""
    o = []
    c = Vector(c)
    for sx in (-1, 1):
        lp = sphere((0, 0, 0), (0.075 * s, 0.03 * s, 0.045 * s), m, 10, 6)
        F.xform(lp, (sx * 0.065 * s, 0, 0.012 * s), (0, -sx * 22, 0))
        o.append(lp)
        if tails:
            tl = soft_box((0, 0, 0), (0.035 * s, 0.018 * s, 0.11 * s), m, r=0.008 * s, seg=1)
            F.xform(tl, (sx * 0.035 * s, 0.004 * s, -0.06 * s), (0, -sx * 28, 0))
            o.append(tl)
    o.append(sphere((0, -0.006 * s, 0), (0.032 * s, 0.03 * s, 0.03 * s), m, 8, 6))
    q = Vector((0, -1, 0)).rotation_difference(Vector(facing).normalized())
    M = Matrix.Translation(c) @ q.to_matrix().to_4x4()
    for ob in o:
        ob.data.transform(M)
    return o


# ================================================================== fence
FENCE_POST_H = 1.08


def fence_post():
    return F.join(round_post(0, 0, FENCE_POST_H, 0.075, 'darkwood', lean=(0.012, 0.004), bulge=0.07,
                             seg=14), 'fence_post')


def fence_wood():
    rng = random.Random(11)
    o = round_post(-1.0, 0, FENCE_POST_H, 0.075, 'darkwood', lean=(-0.014, 0.006), seg=14)
    o += round_post(1.0, 0, FENCE_POST_H - 0.04, 0.075, 'darkwood', lean=(0.012, -0.004), seg=14)
    for i, (z, tilt, yaw) in enumerate(((0.30, 1.4, -0.6), (0.60, -1.0, 0.5), (0.90, 0.7, -0.3))):
        L = 2.1 + rng.uniform(-0.03, 0.05)
        o.append(soft_box((rng.uniform(-0.03, 0.03), 0, z), (L, 0.07, 0.15), 'wood', r=0.033, seg=2,
                          cuts=(5, 0, 0), rot=(0, tilt, yaw),
                          fn=chain(sag(0, 2, 0.022), sag(0, 1, -0.006))))
        for sx in (-1, 1):
            o.append(nail((sx * 1.0, -0.045, z + (0.02 if sx > 0 else -0.02) + sx * math.radians(tilt) * -1.0)))
        # a knot
        kx = rng.uniform(-0.6, 0.6)
        o.append(sphere((kx, -0.03, z + rng.uniform(-0.02, 0.02)), (0.022, 0.006, 0.014), 'darkwood', 8, 4))
    return F.join(o, 'fence_wood')


# ================================================================== sign post
SIGN = dict(w=1.2, h=0.62, t=0.07, cz=1.12, y=-0.10)


def sign_post():
    o = round_post(-0.54, 0.0, 1.50, 0.065, 'darkwood', lean=(-0.012, 0.0), seg=12)
    o += round_post(0.54, 0.0, 1.46, 0.065, 'darkwood', lean=(0.010, 0.0), seg=12)
    w, h, t, cz, y = SIGN['w'], SIGN['h'], SIGN['t'], SIGN['cz'], SIGN['y']
    board = soft_box((0, y, cz), (w, t, h), 'woodcut', r=0.035, seg=3, cuts=(4, 0, 2), rot=(0, 1.8, 0),
                     fn=chain(puff(1, 0.012), taper(2, (0,), 0.02)))
    o.append(board)
    fy = y - t / 2 - 0.012
    # chunky frame
    for sz in (-1, 1):
        o.append(soft_box((0, fy + 0.008, cz + sz * (h / 2 - 0.02)), (w + 0.06, 0.04, 0.07), 'darkwood',
                          r=0.018, seg=2, rot=(0, 1.8 + sz * 0.6, 0)))
    for sx in (-1, 1):
        o.append(soft_box((sx * (w / 2 - 0.01), fy + 0.008, cz), (0.07, 0.04, h + 0.02), 'darkwood',
                          r=0.018, seg=2, rot=(0, 1.8, 0)))
    for sx in (-1, 1):
        for sz in (-1, 1):
            o.append(nail((sx * (w / 2 - 0.01), fy - 0.016, cz + sz * (h / 2 - 0.02))))
    # little notice-board roof on top
    pitch = 27
    for s in (-1, 1):
        o.append(soft_box((0, -0.04 + s * 0.12, 1.585), (1.52, 0.27, 0.05), 'red', r=0.022, seg=2, cuts=(4, 0, 0),
                          rot=(-s * pitch, 0, 0),
                          fn=lambda v, S: Vector((v.x, v.y, v.z - 0.03 * abs(2 * v.x / S.x) ** 3))))
    o += ctube([(-0.77, -0.04, 1.625), (0, -0.04, 1.655), (0.77, -0.04, 1.625)], 0.035, 'darkred', 8, 3)
    for sx in (-0.54, 0.54):
        o.append(mound(sx, 0.0, 0.12, 0.04))
    return F.join(o, 'sign_post')


# ================================================================== mailbox (classic, cartoon-rounded)
def mailbox_body(L, w, hb, ht, m, n=12, sec=20):
    return loft(arch_section(w, hb, ht, sec), L, m, n=n, pe=0.28)


def mailbox():
    o = [soft_box((0, 0.02, 0.48), (0.11, 0.11, 0.96), 'wood', r=0.035, seg=2, cuts=(0, 0, 3),
                  fn=chain(taper(2, (0, 1), 0.08), lambda v, S: Vector((v.x + 0.012 * (v.z / S.z + 0.5) ** 2, v.y, v.z)))),
         soft_box((0.01, 0.0, 0.975), (0.25, 0.5, 0.045), 'darkwood', r=0.016, seg=2)]
    bz = 1.075
    body = mailbox_body(0.54, 0.29, 0.08, 0.16, 'red')
    F.deform(body, lambda v: Vector((v.x * (1 + 0.05 * max(0.0, 1 - (2 * v.y / 0.54) ** 2)), v.y, v.z)))
    F.xform(body, (0.0, 0.0, bz))
    o.append(body)
    # door plate on the front, slightly bigger rim
    door = loft(arch_section(0.31, 0.09, 0.175, 20), 0.04, 'darkred', n=6, pe=0.5)
    F.xform(door, (0.0, -0.27, bz))
    o.append(door)
    o.append(soft_box((0, -0.30, bz + 0.08), (0.07, 0.04, 0.03), 'dark', r=0.012, seg=1))
    # flag (raised) on +X side
    fx = 0.16
    o.append(cyl((fx, 0.11, bz), 0.026, 0.03, 'dark', 10, rot=(0, 90, 0)))
    o.append(soft_box((fx + 0.014, 0.11, bz + 0.14), (0.022, 0.035, 0.31), 'yellow', r=0.01, seg=1,
                      rot=(-8, 0, 0)))
    o.append(soft_box((fx + 0.014, 0.045, bz + 0.25), (0.02, 0.15, 0.11), 'yellow', r=0.015, seg=2,
                      rot=(-8, 0, 0)))
    o.append(mound(0, 0.02, 0.11, 0.035))
    return F.join(o, 'mailbox')


def mailbox_cartoon():
    """Extra-cartoon: bulgy blue box on a wobbly post, big flag up, letter peeking out."""
    o = []
    # wobbly post
    o += ctube([(0, 0.02, 0.0), (0.03, 0.02, 0.35), (-0.035, 0.02, 0.7), (0.0, 0.02, 1.0)],
               [0.06, 0.052, 0.05, 0.05], 'wood', sides=10, n=5, ends=False)
    o.append(lathe([(0.11, 0.0), (0.08, 0.03), (0.055, 0.06), (0.0, 0.07)], 'snow', 12, loc=(0, 0.02, 0)))
    o.append(soft_box((0, 0.0, 1.01), (0.27, 0.56, 0.05), 'darkwood', r=0.02, seg=2, rot=(0, -3, 0)))
    bz = 1.13
    BL = 0.66
    body = mailbox_body(BL, 0.40, 0.09, 0.24, 'mailblue', n=14, sec=22)
    F.deform(body, lambda v: Vector((v.x * (1 + 0.10 * max(0.0, 1 - (2 * v.y / BL) ** 2)),
                                     v.y, v.z * (1 + 0.07 * max(0.0, 1 - (2 * v.y / BL) ** 2)))))
    F.xform(body, (0.0, 0.0, bz), (0, -3, 0))
    o.append(body)
    door = loft(arch_section(0.42, 0.10, 0.26, 22), 0.045, 'white', n=6, pe=0.5)
    F.xform(door, (0.0, -BL / 2 - 0.005, bz), (0, -3, 0))
    o.append(door)
    o.append(sphere((0.0, -BL / 2 - 0.035, bz + 0.08), (0.04, 0.028, 0.04), 'red', 10, 6))
    # letter peeking out of the door top (envelope + heart seal)
    env = soft_box((0, 0, 0), (0.2, 0.012, 0.13), 'envelope', r=0.006, seg=1)
    F.xform(env, (0.04, -BL / 2 - 0.02, bz + 0.21), (12, 0, 14))
    o.append(env)
    o.append(sphere((0.045, -BL / 2 - 0.033, bz + 0.205), (0.02, 0.006, 0.018), 'red', 8, 4))
    # big flag up
    fx = 0.235
    o.append(cyl((fx, 0.12, bz + 0.01), 0.028, 0.035, 'dark', 10, rot=(0, 90, 0)))
    o += ctube([(fx + 0.015, 0.12, bz), (fx + 0.02, 0.11, bz + 0.18), (fx + 0.02, 0.10, bz + 0.36)],
               [0.016, 0.014, 0.014], 'red', sides=6, n=3)
    fl = soft_box((0, 0, 0), (0.022, 0.16, 0.11), 'red', r=0.02, seg=2, cuts=(0, 2, 0),
                  fn=lambda v, S: Vector((v.x + 0.012 * math.sin(v.y * 25), v.y, v.z)))
    F.xform(fl, (fx + 0.022, 0.02, bz + 0.32), (0, 0, -4))
    o.append(fl)
    return F.join(o, 'mailbox_cartoon')


# ================================================================== hay bale
def hay_bale():
    rng = random.Random(5)
    W, D, H = 0.92, 0.52, 0.46
    P = 0.42
    zc = H / 2

    def squash(v):
        # puffy: bulge sides a bit, sit flat on the ground, slight sag in the middle of the top
        u = v.x / (W / 2)
        z = v.z
        if z < 0.03:
            z = 0.03 - (0.03 - z) * 0.35
        z -= 0.018 * (1 - u * u) * max(0.0, (z - zc) / zc)
        return Vector((v.x, v.y * (1 + 0.04 * (1 - u * u)), max(z, 0.0)))

    b = rbox((0, 0, zc), (W, D, H), 'hay', p=P, seg=28, ring=16)
    F.deform(b, squash)
    o = [b]
    # twine loops following the superellipsoid cross-section
    a, bb, c = W / 2, D / 2, H / 2
    for x0 in (-0.22, 0.22):
        k = 1 - abs(x0 / a) ** (2 / P)
        pts = []
        for i in range(36):
            t = 2 * math.pi * i / 36
            ct, st = math.cos(t), math.sin(t)
            y = bb * k ** (P / 2) * math.copysign(abs(ct) ** P, ct)
            z = c * k ** (P / 2) * math.copysign(abs(st) ** P, st)
            n = Vector((0, y / bb, z / c)).normalized()
            p = squash(Vector((x0, y, z + zc))) + n * 0.008
            pts.append(p)
        o.append(loop_tube(pts, 0.014, 'twine', 6))
    # straw tufts on the ends (soft cone bunches) and loose strands on top
    for side in (-1, 1):
        for i in range(6):
            y = rng.uniform(-0.17, 0.17)
            z = rng.uniform(0.09, 0.38)
            base = Vector((side * (W / 2 - 0.035), y, z))
            d = Vector((side, rng.uniform(-0.5, 0.5), rng.uniform(-0.2, 0.6))).normalized()
            L = rng.uniform(0.06, 0.1)
            o.append(tube([base, base + d * L * 0.6, base + d * L + Vector((0, 0, -0.01))],
                          [0.018, 0.012, 0.0], rng.choice(('straw', 'hay')), 5))
    for i in range(9):
        base = Vector((rng.uniform(-0.36, 0.36), rng.uniform(-0.16, 0.16), H - 0.03))
        d = Vector((rng.uniform(-1, 1), rng.uniform(-0.6, 0.6), 0.25)).normalized()
        L = rng.uniform(0.08, 0.14)
        o.append(tube([base, base + d * L * 0.5 + Vector((0, 0, 0.02)), base + d * L],
                      [0.008, 0.007, 0.0], 'straw', 4))
    # few darker straw strokes on the front face for texture
    for i in range(7):
        x = rng.uniform(-0.38, 0.38)
        z = rng.uniform(0.1, 0.36)
        o.append(sphere((x, -D / 2 - 0.012, z), (0.05, 0.006, 0.006), 'straw', 6, 4,
                        rot=(0, rng.uniform(-25, 25), 0)))
    return F.join(o, 'hay_bale')


# ================================================================== feed trough
def feed_trough(full=False):
    rng = random.Random(21)
    o = []
    zb = 0.30
    Lt = 1.52
    o.append(soft_box((0, 0, zb), (Lt, 0.30, 0.06), 'wood', r=0.025, seg=2))
    for s in (-1, 1):
        o.append(soft_box((0, s * 0.19, zb + 0.13), (Lt + 0.06, 0.06, 0.29), 'wood', r=0.026, seg=2,
                          cuts=(4, 0, 0), rot=(-s * 16, s * 0.6, 0),
                          fn=chain(sag(0, 2, -0.012), puff(1, 0.006))))
    # end caps (tapered, a bit taller than the sides)
    for sx in (-1, 1):
        o.append(soft_box((sx * (Lt / 2 + 0.02), 0, zb + 0.13), (0.07, 0.52, 0.34), 'darkwood', r=0.03,
                          seg=2, fn=taper(2, (1,), -0.16), rot=(sx * 2.0, 0, 0)))
    # stubby splayed legs + crossbars
    for sx in (-1, 1):
        for sy in (-1, 1):
            lg = round_post(0, 0, 0.36, 0.042, 'darkwood', bulge=0.05, seg=10)[0]
            F.xform(lg, rot=(sy * 9, -sx * 7, 0))
            F.xform(lg, (sx * 0.62, sy * 0.11, -0.01))
            o.append(lg)
        o.append(soft_box((sx * 0.62, 0, 0.12), (0.05, 0.34, 0.055), 'darkwood', r=0.02, seg=2))
    # metal straps at the ends
    for sx in (-1, 1):
        o.append(soft_box((sx * 0.66, 0, zb + 0.29), (0.045, 0.52, 0.025), 'darkmetal', r=0.01, seg=1))
        for sy in (-1, 1):
            o.append(nail((sx * 0.66, sy * 0.24, zb + 0.30), 0.012))
    if full:
        f = rbox((0, 0, zb + 0.12), (1.46, 0.42, 0.22), 'feed', p=0.5, seg=24, ring=10)
        F.deform(f, lambda v: v + Vector((0, 0, 0.022 * math.sin(v.x * 6 + 0.5) * (v.z > zb + 0.12))))
        o.append(f)
        for i in range(12):
            o.append(sphere((rng.uniform(-0.62, 0.62), rng.uniform(-0.12, 0.12), zb + 0.235),
                            (0.032, 0.022, 0.014), rng.choice(('feed', 'gold', 'hay')), 6, 4,
                            rot=(0, 0, rng.uniform(0, 180))))
    return F.join(o, 'feed_trough_full' if full else 'feed_trough')


# ================================================================== water trough
def water_trough():
    # stadium-ish stock tank: squircle lathe, corrugation ridges, fat rolled rim
    prof = [(0.0, 0.0), (0.36, 0.0), (0.40, 0.025), (0.415, 0.08), (0.42, 0.12), (0.435, 0.14),
            (0.42, 0.16), (0.425, 0.25), (0.44, 0.27), (0.425, 0.29), (0.43, 0.39),
            (0.445, 0.405), (0.462, 0.432), (0.452, 0.462), (0.425, 0.468), (0.405, 0.448),
            (0.40, 0.40), (0.0, 0.40)]
    sx, sy = 1.74, 0.87
    sq = 3.2

    def rad(i, j, a):
        return 1.0 / (abs(math.cos(a)) ** sq + abs(math.sin(a)) ** sq) ** (1 / sq)
    t = lathe(prof, 'metal', 32, radial=rad)
    F.xform(t, scale=(sx, sy, 1))
    paint_where(t, 'water', lambda c, n: abs(c.z - 0.40) < 0.002 and n.z > 0.9)
    paint_where(t, 'darkmetal', lambda c, n: c.z > 0.425)
    o = [t]
    # cartoon water highlights
    o.append(sphere((-0.30, -0.08, 0.402), (0.16, 0.035, 0.004), 'glass', 10, 4, rot=(0, 0, -8)))
    o.append(sphere((-0.05, -0.12, 0.402), (0.05, 0.02, 0.004), 'glass', 8, 4, rot=(0, 0, -8)))
    o.append(sphere((0.38, 0.10, 0.402), (0.09, 0.025, 0.004), 'glass', 8, 4, rot=(0, 0, 12)))
    # drain plug
    o.append(cyl((0.735, 0, 0.07), 0.035, 0.05, 'darkmetal', 10, rot=(0, 90, 0), bevel=0.01))
    return F.join(o, 'water_trough')


# ================================================================== chicken coop
def chicken_coop():
    rng = random.Random(31)
    o = []
    W, D = 1.1, 0.9
    z0, z1 = 0.38, 1.06
    Hw = z1 - z0
    zc = (z0 + z1) / 2
    BUL = 0.035

    def bul(z):
        u = min(abs(2 * (z - zc) / Hw), 1.0)
        return 1 + BUL * (1 - u * u)
    # stilts + platform
    for sx in (-1, 1):
        for sy in (-1, 1):
            o += round_post(sx * 0.46, sy * 0.36, z0, 0.055, 'darkwood', lean=(sx * 0.03, sy * 0.02), seg=8)
    o.append(soft_box((0, 0, z0 - 0.035), (W + 0.12, D + 0.12, 0.07), 'darkwood', r=0.03, seg=2))
    # bulgy walls
    o.append(soft_box((0, 0, zc), (W, D, Hw), 'wood', r=0.06, seg=2, cuts=(0, 0, 2), fn=barrel(BUL, 2)))
    # lap siding (front/back/sides)
    rows = [z0 + 0.11, z0 + 0.27, z0 + 0.43, z0 + 0.59]
    for z in rows:
        k = bul(z)
        for s in (-1, 1):
            o.append(soft_box((rng.uniform(-0.01, 0.01), s * (D / 2 * k + 0.008), z), (W + 0.03, 0.028, 0.14),
                              'wood', r=0.012, seg=1, rot=(0, rng.uniform(-1.5, 1.5), 0)))
            o.append(soft_box((s * (W / 2 * k + 0.008), rng.uniform(-0.01, 0.01), z), (0.028, D + 0.03, 0.14),
                              'wood', r=0.012, seg=1, rot=(rng.uniform(-1.5, 1.5), 0, 0)))
    # corner trims
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(soft_box((sx * (W / 2 + 0.005), sy * (D / 2 + 0.005), zc), (0.075, 0.075, Hw + 0.02),
                              'darkwood', r=0.03, seg=2))
    # gables front/back (ridge runs along Y; gable triangle faces the front)
    pitch = math.radians(40)
    rise = (W / 2) * math.tan(pitch)
    for s in (-1, 1):
        o.append(prism([(-W / 2 - 0.02, z1 - 0.01), (W / 2 + 0.02, z1 - 0.01), (0, z1 + rise)],
                       s * (D / 2 - 0.03), s * (D / 2 + 0.01), 'wood', 30))
    # oversized floopy roof
    ov = 0.2
    run = W / 2 + ov
    slope = run / math.cos(pitch)
    Ly = D + 0.38
    th = 0.085
    for s in (-1, 1):
        cx = s * (run / 2 - 0.02)
        cz = z1 + rise - (run / 2) * math.tan(pitch) + th / 2 / math.cos(pitch) + 0.01
        o.append(soft_box((cx, 0, cz), (slope + 0.04, Ly, th), 'red', r=0.035, seg=2, cuts=(2, 4, 0),
                          rot=(0, s * math.degrees(pitch), 0),
                          fn=chain(lambda v, S: Vector((v.x, v.y, v.z + 0.03 * (1 - (2 * v.x / S.x) ** 2))),
                                   lambda v, S: Vector((v.x, v.y * (1 + 0.03 * (0.5 - v.x * s / S.x)),
                                                        v.z - 0.075 * abs(2 * v.y / S.y) ** 3)))))
        # (no shingle lines: they read as stray dashes at game distance)
        for k, f in enumerate(()):
            d = Vector((s * math.cos(pitch), 0, -math.sin(pitch)))
            top = Vector((0, 0, z1 + rise + th * 0.9))
            p = top + d * (slope * f) + Vector((-s * math.sin(pitch), 0, -math.cos(pitch))) * -0.045
            o.append(soft_box(p, (0.035, Ly - 0.1, 0.02), 'darkred', r=0.009, seg=1,
                              rot=(0, s * math.degrees(pitch), 0),
                              fn=lambda v, S: Vector((v.x, v.y, v.z - 0.045 * abs(2 * v.y / S.y) ** 4 + 0.02))))
    o += ctube([(0, -Ly / 2 - 0.02, z1 + rise + 0.05), (0, 0, z1 + rise + 0.075), (0, Ly / 2 + 0.02, z1 + rise + 0.05)],
               [0.055, 0.06, 0.055], 'darkred', sides=10, n=4)
    # gable round window
    gy = -D / 2 - 0.02
    gz = z1 + rise * 0.42
    o.append(disk_y((0, gy, gz), 0.085, 0.02, 'glass', 14))
    o.append(torus((0, gy - 0.006, gz), 0.095, 0.022, 'woodcut', 16, 5, rot=(90, 0, 0)))
    o.append(soft_box((0, gy - 0.012, gz), (0.02, 0.02, 0.17), 'woodcut', r=0.008, seg=1))
    o.append(soft_box((0, gy - 0.012, gz), (0.17, 0.02, 0.02), 'woodcut', r=0.008, seg=1))
    # arched door (centered)
    fy = -D / 2 * bul(z0 + 0.2) - 0.04
    dw, dh = 0.32, 0.40
    zd = z0 + 0.02
    o.append(soft_box((0, fy, zd + (dh - dw / 2) / 2), (dw, 0.02, dh - dw / 2), 'dark', r=0.008, seg=1))
    o.append(disk_y((0, fy, zd + dh - dw / 2), dw / 2, 0.02, 'dark', 16))
    o.append(torus((0, fy - 0.01, zd + dh - dw / 2), dw / 2 + 0.025, 0.024, 'woodcut', 16, 6, rot=(90, 0, 0),
                   arc=180))
    for s in (-1, 1):
        o.append(soft_box((s * (dw / 2 + 0.025), fy - 0.01, zd + (dh - dw / 2) / 2), (0.048, 0.035, dh - dw / 2 + 0.01),
                          'woodcut', r=0.014, seg=2))
    # little red heart above the door
    hz = zd + dh + 0.085
    for s in (-1, 1):
        o.append(sphere((s * 0.031, fy - 0.004, hz + 0.017), (0.042, 0.016, 0.042), 'red', 10, 6))
    hp = tube([(0, 0, 0.011), (0, 0, -0.031), (0, 0, -0.07)], [0.064, 0.042, 0.0], 'red', 10)
    F.xform(hp, (0, fy - 0.004, hz), scale=(1, 0.3, 1))
    o.append(hp)
    # side porthole window (-X)
    wx = -W / 2 * bul(0.78) - 0.03
    o.append(sphere((wx, 0.05, 0.78), (0.02, 0.1, 0.1), 'glass', 14, 6))
    o.append(torus((wx - 0.006, 0.05, 0.78), 0.11, 0.024, 'woodcut', 16, 5, rot=(0, 90, 0)))
    # ramp with slats
    top = Vector((0, fy - 0.03, z0 - 0.01))
    bot = Vector((0, -D / 2 - 0.66, 0.02))
    d = bot - top
    ang = math.degrees(math.atan2(-d.z, -d.y))
    mid = (top + bot) / 2
    o.append(soft_box(mid, (0.30, d.length, 0.035), 'woodcut', r=0.014, seg=2, rot=(ang, 0, 0), cuts=(0, 3, 0),
                      fn=sag(1, 2, 0.012)))
    nrm = Vector((0, -math.sin(math.radians(ang)), math.cos(math.radians(ang))))
    for i in range(4):
        p = top + d * (0.14 + 0.22 * i) + nrm * 0.026
        o.append(soft_box(p, (0.27, 0.03, 0.025), 'darkwood', r=0.01, seg=1, rot=(ang, 0, rng.uniform(-4, 4))))
    # nest box on +X side with its own little roof
    nx = W / 2 * bul(0.64) + 0.13
    o.append(soft_box((nx, 0.06, 0.64), (0.26, 0.5, 0.30), 'wood', r=0.04, seg=2, fn=barrel(0.03, 2)))
    o.append(soft_box((nx + 0.02, 0.06, 0.82), (0.36, 0.6, 0.06), 'red', r=0.025, seg=2, rot=(0, -14, 0),
                      cuts=(0, 3, 0), fn=sag(1, 2, -0.015)))
    return F.join(o, 'chicken_coop')


# ================================================================== ranch stand
def ranch_stand():
    rng = random.Random(41)
    o = []
    W = 2.2
    cy0, cy1 = -0.55, -0.05
    ch = 0.95
    cy = (cy0 + cy1) / 2
    o.append(soft_box((0, cy + 0.02, ch / 2), (W - 0.06, cy1 - cy0 - 0.04, ch - 0.03), 'darkwood', r=0.03, seg=1))
    n = 7
    pw = (W - 0.06) / n
    for i in range(n):
        x = -W / 2 + 0.03 + pw * (i + 0.5)
        h = ch - 0.07 + rng.uniform(-0.02, 0.03)
        o.append(soft_box((x, cy0 + 0.0, h / 2 + 0.01), (pw - 0.016, 0.045, h), 'wood', r=0.018, seg=2,
                          rot=(0, rng.uniform(-1.8, 1.8), 0)))
    for s in (-1, 1):
        o.append(soft_box((s * (W / 2 - 0.01), cy + 0.02, ch / 2), (0.045, cy1 - cy0 - 0.06, ch - 0.07), 'wood',
                          r=0.018, seg=1))
    o.append(soft_box((0, cy - 0.03, ch + 0.035), (W + 0.16, cy1 - cy0 + 0.14, 0.07), 'woodcut', r=0.03, seg=2,
                      cuts=(3, 0, 0), fn=sag(0, 2, 0.012), rot=(0, 0.6, 0)))
    # vendor side: a light shelf plank across the back of the counter
    o.append(soft_box((0, cy1 + 0.0, 0.55), (W - 0.2, 0.16, 0.045), 'woodcut', r=0.018, seg=1))
    # posts (round, domed) + side beams
    fz, bz = 1.94, 2.28
    PD = 0.07  # posts stop under the awning cloth
    for s in (-1, 1):
        o += round_post(s * 1.12, -0.5, fz - PD, 0.058, 'darkwood', lean=(s * 0.012, 0.0), seg=9)
        o += round_post(s * 1.12, 0.47, bz - PD, 0.058, 'darkwood', lean=(s * 0.010, 0.0), seg=9)
        a = Vector((s * 1.12 + s * 0.012 * (fz - 0.1), -0.5, fz - 0.1))
        b = Vector((s * 1.12 + s * 0.010 * (bz - 0.1), 0.47, bz - 0.1))
        o += ctube([a, (a + b) / 2 + Vector((0, 0, -0.02)), b], 0.036, 'darkwood', sides=6, n=2)
    o.append(soft_box((0, 0.47, bz - 0.11), (2.36, 0.08, 0.1), 'darkwood', r=0.035, seg=2, cuts=(4, 0, 0),
                      fn=sag(0, 2, 0.015)))
    # header board (blank, faces -Y) on two little hangers
    o.append(soft_box((0, 0.405, bz + 0.17), (1.46, 0.05, 0.32), 'woodcut', r=0.03, seg=2, rot=(0, -1.5, 0),
                      cuts=(2, 0, 0), fn=puff(1, 0.008)))
    o.append(soft_box((0, 0.44, bz + 0.17), (1.58, 0.04, 0.42), 'darkwood', r=0.03, seg=2, rot=(0, -1.5, 0)))
    for s in (-1, 1):
        o.append(soft_box((s * 0.6, 0.45, bz + 0.0), (0.07, 0.06, 0.2), 'darkwood', r=0.02, seg=1))
    # puffy striped awning, sagging like cloth, scalloped valance
    back = Vector((0, 0.56, bz - 0.04))
    front = Vector((0, -0.62, fz - 0.04))
    d = front - back
    ang = math.degrees(math.atan2(back.z - front.z, back.y - front.y))
    mid = (back + front) / 2 + Vector((0, 0, 0.045))
    stripes = 8
    sw = 2.46 / stripes
    for i in range(stripes):
        x = -1.23 + sw * (i + 0.5)
        m = 'red' if i % 2 == 0 else 'white'
        o.append(soft_box((x, mid.y, mid.z), (sw + 0.004, d.length + 0.04, 0.065), m, r=0.026, seg=1,
                          cuts=(0, 1, 0), rot=(ang, 0, 0), fn=chain(sag(1, 2, 0.045), puff(2, 0.01))))
        fz2 = front.z + 0.02
        o.append(soft_box((x, front.y - 0.02, fz2 - 0.06), (sw + 0.004, 0.03, 0.12), m, r=0.012, seg=1))
        o.append(sphere((x, front.y - 0.02, fz2 - 0.12), (sw / 2 - 0.004, 0.016, 0.075), m, 10, 4))
    # crates of produce
    for s, fruit in ((-1, 'red'), (1, 'orange')):
        cx = s * 0.8
        top = ch + 0.07
        o.append(soft_box((cx, cy - 0.03, top + 0.09), (0.44, 0.34, 0.18), 'wood', r=0.03, seg=1,
                          rot=(0, 0, s * 4)))
        o.append(soft_box((cx, cy - 0.03 - 0.176, top + 0.09), (0.40, 0.02, 0.05), 'darkwood', r=0.008, seg=1,
                          rot=(0, 0, s * 4)))
        for i in range(3):
            for j in range(2):
                fx = cx + (-0.12 + 0.12 * i) + rng.uniform(-0.012, 0.012)
                fy = cy - 0.03 + (-0.07 + 0.14 * j)
                o.append(sphere((fx, fy, top + 0.2 + 0.015 * ((i + j) % 2)), (0.07, 0.07, 0.062), fruit, 8, 5))
        o.append(sphere((cx, cy - 0.03, top + 0.27), (0.07, 0.07, 0.062), fruit, 8, 5))
        o.append(F.leaf((cx, cy - 0.03, top + 0.325), (0.3, -0.5, 1), 0.06, 0.035, 'leafgreen', thick=0.4))
    return F.join(o, 'ranch_stand')


# ================================================================== bench
def bench_cartoon():
    rng = random.Random(51)
    o = []
    L = 1.6
    sz = 0.44
    for i, y in enumerate((-0.17, -0.02, 0.13)):
        o.append(soft_box((rng.uniform(-0.02, 0.02), y, sz), (L + rng.uniform(-0.04, 0.04), 0.135, 0.055), 'wood',
                          r=0.025, seg=2, cuts=(5, 0, 0), rot=(0, rng.uniform(-1.2, 1.2), rng.uniform(-1, 1)),
                          fn=sag(0, 2, 0.02)))
    for i, z in enumerate((0.66, 0.84)):
        y = 0.24 + (z - 0.6) * 0.25
        o.append(soft_box((rng.uniform(-0.02, 0.02), y, z), (L + 0.04, 0.05, 0.14), 'wood', r=0.022, seg=2,
                          cuts=(5, 0, 0), rot=(-14, rng.uniform(-1.5, 1.5), 0),
                          fn=chain(sag(0, 1, -0.02), sag(0, 2, 0.01))))
    # curly cast-iron side frames
    for sx in (-0.68, 0.68):
        x = sx
        o += ctube([(x, -0.24, 0.04), (x, -0.22, 0.2), (x, -0.24, 0.40)], [0.034, 0.03, 0.03], 'lampgreen', 8, 3)
        o += ctube([(x, -0.26, 0.41), (x, 0.0, 0.40), (x, 0.2, 0.41)], 0.028, 'lampgreen', 8, 3)
        o += ctube([(x, 0.26, 0.04), (x, 0.22, 0.22), (x, 0.2, 0.41), (x, 0.26, 0.66), (x, 0.32, 0.9),
                    (x, 0.27, 0.98), (x, 0.22, 0.94), (x, 0.25, 0.9)],
                   [0.034, 0.03, 0.03, 0.03, 0.028, 0.024, 0.02, 0.018], 'lampgreen', 8, 4)
        # armrest with a curl into the front leg
        o += ctube([(x, 0.25, 0.62), (x, 0.05, 0.66), (x, -0.22, 0.64), (x, -0.30, 0.58), (x, -0.27, 0.52),
                    (x, -0.22, 0.55)], [0.03, 0.032, 0.03, 0.026, 0.022, 0.02], 'lampgreen', 8, 4)
        o += ctube([(x, -0.235, 0.41), (x, -0.25, 0.5), (x, -0.27, 0.6)], 0.026, 'lampgreen', 8, 2)
        for y in (-0.24, 0.26):
            o.append(sphere((x, y, 0.035), (0.055, 0.06, 0.035), 'lampgreen', 10, 5))
    return F.join(o, 'bench_cartoon')


# ================================================================== lamp post
def lamp_post_cartoon():
    o = []
    # flared base
    o.append(lathe([(0.0, 0.0), (0.25, 0.0), (0.265, 0.035), (0.24, 0.08), (0.17, 0.13), (0.13, 0.22),
                    (0.115, 0.32), (0.0, 0.33)], 'lampgreen', 16))
    o.append(torus((0, 0, 0.1), 0.2, 0.03, 'gold', 20, 6))
    # bendy post with a crook bending forward (-Y)
    ctrl = [(0, 0, 0.3), (0.09, 0.02, 1.0), (-0.09, -0.01, 1.8), (0.06, 0.0, 2.6), (0.0, 0, 3.25),
            (0.0, -0.10, 3.58), (0.0, -0.32, 3.70), (0.0, -0.54, 3.62), (0.0, -0.63, 3.46)]
    rads = [0.085, 0.07, 0.062, 0.056, 0.05, 0.047, 0.045, 0.042, 0.04]
    o += ctube(ctrl, rads, 'lampgreen', 10, 5)
    sp = smooth_path(ctrl, 5)
    # gold collars along the post
    for z in (0.9, 2.0):
        best = min(sp, key=lambda p: abs(p.z - z))
        o.append(torus((best.x, best.y, best.z), 0.075 if z < 1 else 0.068, 0.022, 'gold', 16, 6))
    # small curl decoration under the crook
    o += ctube([(0.0, -0.02, 3.05), (0.0, -0.18, 3.18), (0.0, -0.26, 3.36), (0.0, -0.2, 3.48), (0.0, -0.12, 3.42),
                (0.0, -0.14, 3.34)], [0.026, 0.024, 0.022, 0.02, 0.018, 0.016], 'lampgreen', 8, 4)
    # hanging lantern
    hx, hy, hz = 0.0, -0.63, 3.42
    n0 = len(o)
    o.append(lathe([(0.0, 3.40), (0.03, 3.40), (0.035, 3.37), (0.0, 3.36)], 'gold', 10, loc=(hx, hy, hz - 3.42)))
    cap = lathe([(0.0, 0.0), (0.2, 0.0), (0.21, 0.025), (0.17, 0.06), (0.09, 0.11), (0.04, 0.14), (0.0, 0.15)],
                'lampgreen', 16, loc=(hx, hy, hz - 0.21))
    o.append(cap)
    o.append(sphere((hx, hy, hz - 0.04), 0.03, 'gold', 8, 5))
    # glowing bulb body (material 'bulb')
    o.append(lathe([(0.0, -0.30), (0.08, -0.295), (0.14, -0.25), (0.165, -0.17), (0.155, -0.08), (0.12, -0.02),
                    (0.0, 0.0)], 'bulb', 16, loc=(hx, hy, hz - 0.2)))
    o.append(lathe([(0.0, 0.0), (0.1, 0.0), (0.11, 0.02), (0.07, 0.04), (0.0, 0.045)], 'lampgreen', 14,
                   loc=(hx, hy, hz - 0.53)))
    o.append(sphere((hx, hy, hz - 0.56), (0.035, 0.035, 0.045), 'gold', 8, 5))
    for ob in o[n0:]:  # cartoon-big lantern: scale about the hook
        ob.data.transform(Matrix.Translation((hx, hy, hz)) @ Matrix.Scale(1.22, 4) @ Matrix.Translation((-hx, -hy, -hz)))
    # festive red bow on the post
    p = min(sp, key=lambda q: abs(q.z - 2.2))
    o += bow((p.x, p.y - 0.06, p.z), 1.5, 'red')
    return F.join(o, 'lamp_post_cartoon')


# ================================================================== snowman
def snowman_cartoon():
    rng = random.Random(61)
    o = []

    def lumpy(ob, amt, seed, flat_z=None):
        r2 = random.Random(seed)
        ph = [r2.uniform(0, 6.28) for _ in range(4)]
        c = sum((v.co for v in ob.data.vertices), Vector()) / len(ob.data.vertices)

        def f(v):
            d = (v - c)
            n = d.normalized()
            k = 1 + amt * (math.sin(3 * n.x + ph[0]) * math.sin(2 * n.y + ph[1]) +
                           0.6 * math.sin(4 * n.z + ph[2]))
            v = c + d * k
            if flat_z is not None and v.z < flat_z:
                v.z = flat_z - (flat_z - v.z) * 0.25
            return v
        F.deform(ob, f)
        return ob
    body = sphere((0, 0, 0.35), (0.40, 0.38, 0.355), 'snow', 22, 12)
    lumpy(body, 0.025, 1, flat_z=0.04)
    F.deform(body, lambda v: Vector((v.x, v.y, max(v.z, 0.0))))
    o.append(body)
    HC = Vector((0, -0.01, 0.97))
    hr = (0.39, 0.37, 0.355)
    head = sphere(HC, hr, 'snow', 22, 12)
    lumpy(head, 0.018, 2)
    o.append(head)
    # coal eyes with shine dots
    for s in (-1, 1):
        d = Vector((s * math.sin(math.radians(24)), -math.cos(math.radians(24)), math.sin(math.radians(14))))
        sp = F.surface_point(HC, hr, d)
        q = Vector((0, -1, 0)).rotation_difference(d.normalized())
        e = sphere((0, 0, 0), (0.045, 0.03, 0.06), 'pupil', 12, 8)
        e.data.transform(Matrix.Translation(sp - d * 0.008) @ q.to_matrix().to_4x4())
        o.append(e)
        sh = sphere((0, 0, 0), (0.017, 0.01, 0.02), 'shine', 8, 5)
        sh.data.transform(Matrix.Translation(sp + d * 0.022 + Vector((s * -0.01, 0, 0.022))) @ q.to_matrix().to_4x4())
        o.append(sh)
        # brows (little coal flecks, raised and happy)
        bpts = []
        for yaw, pz in ((14, 0.585), (24, 0.60), (34, 0.50)):
            dd = Vector((s * math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), pz))
            bpts.append(F.surface_point(HC, hr, dd) + dd.normalized() * 0.004)
        o += ctube(bpts, [0.011, 0.014, 0.011], 'coal', 6, 3)
        # rosy cheeks
        cp = F.surface_point(HC, hr, Vector((s * math.sin(math.radians(42)), -math.cos(math.radians(42)), -0.12)))
        ck = sphere((0, 0, 0), (0.055, 0.012, 0.04), 'blush', 10, 5)
        q2 = Vector((0, -1, 0)).rotation_difference((cp - HC).normalized())
        ck.data.transform(Matrix.Translation(cp - (cp - HC).normalized() * 0.004) @ q2.to_matrix().to_4x4())
        o.append(ck)
    # carrot nose (long, bent down a bit), with groove rings
    np_ = F.surface_point(HC, hr, Vector((0, -1, 0.0)))
    nose = [np_ + Vector((0, 0.03, 0)), np_ + Vector((0.005, -0.12, -0.005)), np_ + Vector((0.02, -0.25, -0.03))]
    o.append(tube(smooth_path(nose, 3), [0.058, 0.052, 0.045, 0.04, 0.032, 0.022, 0.0], 'carrot', 10))
    # coal smile
    for i in range(5):
        a = math.radians(-28 + 14 * i)
        sd = Vector((math.sin(a), -math.cos(a), -0.40 - 0.15 * math.cos(a * 3.2)))
        o.append(sphere(F.surface_point(HC, hr, sd), 0.02, 'coal', 8, 5))
    # buttons
    for i, z in enumerate((0.28, 0.43, 0.57)):
        bp = F.surface_point((0, 0, 0.35), (0.40, 0.38, 0.355), Vector((0, -1, (z - 0.35) / 0.355 * 1.2)))
        o.append(sphere(bp, (0.035, 0.022, 0.035), 'coal', 8, 5))
    # scarf (lumpy wrap + hanging tail with stripes)
    sc = torus((0, -0.01, 0.68), 0.27, 0.065, 'red', 24, 8, scale=(1.0, 0.95, 0.85))
    F.deform(sc, lambda v: Vector((v.x, v.y, v.z + 0.02 * math.sin(math.atan2(v.y, v.x) * 2 + 0.6))))
    o.append(sc)
    tail = soft_box((0, 0, 0), (0.14, 0.05, 0.42), 'red', r=0.022, seg=2, cuts=(0, 0, 4),
                    fn=lambda v, S: Vector((v.x + 0.04 * (v.z / S.z - 0.5) ** 2 * 2, v.y - 0.05 * (0.5 - v.z / S.z) ** 2,
                                            v.z)))
    F.xform(tail, (0.17, -0.32, 0.5), (14, -8, 10))
    o.append(tail)
    for zz in (0.42, 0.52):
        st = soft_box((0, 0, 0), (0.145, 0.055, 0.035), 'scarf2', r=0.012, seg=1)
        F.xform(st, (0.17 + 0.04 * ((zz - 0.71) / 0.42) ** 2 * 2 + 0.015, -0.32 - 0.008, zz), (14, -8, 10))
        o.append(st)
    for i in range(4):
        x = 0.13 + 0.027 * i
        o.append(tube([(x + 0.035, -0.345, 0.29), (x + 0.035, -0.35, 0.24)], [0.01, 0.006], 'red', 4))
    # stick arms (left waving up, right down-ish), with twig fingers
    for s, pts in ((-1, [(-0.34, 0, 0.5), (-0.55, -0.02, 0.66), (-0.72, -0.04, 0.88)]),
                   (1, [(0.34, 0, 0.48), (0.56, -0.03, 0.50), (0.74, -0.06, 0.42)])):
        o += ctube(pts, [0.026, 0.022, 0.016], 'twig', 6, 3)
        tip = Vector(pts[-1])
        dirv = (tip - Vector(pts[-2])).normalized()
        for k, ang in enumerate((-35, 0, 40)):
            R = Matrix.Rotation(math.radians(ang), 3, Vector((0, 1, 0)))
            dd = R @ dirv
            o += ctube([tip - dirv * 0.01, tip + dd * 0.09], [0.013, 0.008], 'twig', 5, 2)
        side = Vector(pts[1])
        o += ctube([side, side + Vector((0, -0.02, 0.1)) + dirv * 0.04], [0.013, 0.008], 'twig', 5, 2)
    # cozy beanie with folded cuff and a big pompom, tilted
    hat = []
    hat.append(lathe([(0.0, 0.0), (0.29, 0.0), (0.285, 0.08), (0.25, 0.17), (0.17, 0.25), (0.08, 0.29), (0.0, 0.30)],
                     'hatgreen', 18))
    F.deform(hat[-1], lambda v: Vector((v.x, v.y, v.z + 0.05 * max(0.0, v.z - 0.1) / 0.2 * (v.x / 0.29 + 1) * 0.5)))
    hat.append(torus((0, 0, 0.02), 0.285, 0.05, 'white', 22, 8, scale=(1, 1, 0.85)))
    hat.append(sphere((0.05, 0.0, 0.36), 0.085, 'white', 12, 8))
    lumpy(hat[-1], 0.06, 3)
    for h_ in hat:
        F.xform(h_, rot=(-8, 16, 0))
        F.xform(h_, (HC.x + 0.02, HC.y + 0.01, HC.z + 0.20))
    o += hat
    ob = F.join(o, 'snowman_cartoon')
    mn, mx = F.bbox(ob)
    return F.xform(ob, (0, 0, -mn.z))


# ================================================================== gift pile
def gift(c, size, m, rib, rotz=0.0, tilt=(0, 0), bow_s=1.0, seg=14, ring=9, squash=0.0):
    W, D, H = size
    o = [rbox((0, 0, H / 2), (W, D, H), m, p=0.3, seg=seg, ring=ring)]
    rw = min(W, D) * 0.2
    o.append(rbox((0, 0, H / 2), (rw, D * 1.035, H * 1.035), rib, p=0.3, seg=10, ring=8))
    o.append(rbox((0, 0, H / 2), (W * 1.035, rw, H * 1.035), rib, p=0.3, seg=10, ring=8))
    if bow_s:
        bw = bow((0, 0, H + 0.025 * bow_s), bow_s * min(W, D) / 0.32, rib, facing=(0, -0.35, 1.0), tails=False)
        o += bw
    for ob in o:
        if squash:
            F.deform(ob, lambda v: Vector((v.x * (1 + squash * 0.5 * v.z / H), v.y * (1 + squash * 0.5 * v.z / H),
                                           v.z * (1 - squash * v.z / H * 0.3))))
        F.xform(ob, rot=(tilt[0], tilt[1], rotz))
        F.xform(ob, c)
    return o


def gift_pile():
    o = []
    o += gift((0.0, 0.08, 0.0), (0.52, 0.46, 0.40), 'red', 'gold', rotz=8, bow_s=0, squash=0.12)
    o += gift((0.02, 0.10, 0.385), (0.34, 0.34, 0.32), 'giftgreen', 'red', rotz=-18, tilt=(0, 3), bow_s=1.0)
    o += gift((-0.42, -0.14, 0.0), (0.34, 0.30, 0.26), 'giftblue', 'white', rotz=-24, tilt=(0, -4), bow_s=1.0)
    o += gift((0.40, -0.16, 0.0), (0.24, 0.24, 0.32), 'yellow', 'red', rotz=30, bow_s=0.9)
    o += gift((0.07, -0.34, 0.0), (0.2, 0.18, 0.16), 'giftpurple', 'gold', rotz=12, tilt=(4, 0), bow_s=0.8,
              seg=12, ring=8)
    return F.join(o, 'gift_pile')


# ================================================================== wreath (origin = back-centre, hangs facing -Y)
def wreath_door():
    """Puffy scalloped donut wreath. Origin = back-centre (hangs on a wall, faces -Y), ~0.6 m wide."""
    rng = random.Random(71)
    o = []
    R, r = 0.21, 0.085
    yc = -0.07
    seg, sides = 64, 10
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        out = Vector((math.cos(a), 0, math.sin(a)))
        c = out * R + Vector((0, yc, 0))
        b1 = (0.5 + 0.5 * math.cos(12 * a)) ** 0.7       # outer scallops
        b2 = (0.5 + 0.5 * math.cos(9 * a + 0.5)) ** 0.7  # inner scallops
        ring = []
        for j in range(sides):
            t = 2 * math.pi * j / sides
            d = out * math.cos(t) + Vector((0, -1, 0)) * math.sin(t)
            k = 1 + 0.42 * b1 * max(0.0, math.cos(t)) ** 1.5 + 0.22 * b2 * max(0.0, -math.cos(t)) ** 1.5                 + 0.12 * b1 * max(0.0, math.sin(t))
            v = c + d * r * k
            v.y = yc + (v.y - yc) * 0.8
            ring.append(bm.verts.new(v))
        rings.append(ring)
    for i in range(seg):
        A, B = rings[i], rings[(i + 1) % seg]
        for j in range(sides):
            bm.faces.new((A[j], A[(j + 1) % sides], B[(j + 1) % sides], B[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o.append(F.from_bm(bm, 'wreath', 'pine', True))
    # lighter leaf accents on the front
    for i in range(10):
        a = 2 * math.pi * (i + 0.5) / 10 + rng.uniform(-0.1, 0.1)
        p = Vector((math.cos(a) * (R + 0.02), yc - r * 0.8, math.sin(a) * (R + 0.02)))
        d = Vector((math.cos(a + 1.2), -0.25, math.sin(a + 1.2)))
        o.append(F.leaf(p, d, 0.085, 0.05, 'leafgreen', thick=0.35, seg=8, ring=5))
    # berry clusters
    for i in range(5):
        a = 2 * math.pi * i / 5 + 0.9
        p = Vector((math.cos(a) * (R - 0.01), yc - r * 0.95, math.sin(a) * (R - 0.01)))
        for k in range(3):
            q = p + Vector((0.026 * math.cos(k * 2.1), -0.004 * k, 0.026 * math.sin(k * 2.1)))
            o.append(sphere(q, 0.023, 'red', 8, 5))
    # little gold baubles
    for a in (math.radians(30), math.radians(150), math.radians(90)):
        o.append(sphere((math.cos(a) * (R + 0.04), yc - r * 0.9, math.sin(a) * (R + 0.04)), 0.032, 'gold', 10, 6))
    # big red bow at the bottom
    o += bow((0, yc - r - 0.02, -R - 0.03), 2.2, 'red', facing=(0, -1, 0))
    ob = F.join(o, 'wreath_door')
    mn, mx = F.bbox(ob)
    F.xform(ob, (0, -mx.y, 0))  # back-most point sits on the wall plane y=0
    return ob


BUILDERS = [
    ('fence_post', fence_post), ('fence_wood', fence_wood), ('sign_post', sign_post),
    ('mailbox', mailbox), ('mailbox_cartoon', mailbox_cartoon), ('hay_bale', hay_bale),
    ('feed_trough', lambda: feed_trough(False)), ('feed_trough_full', lambda: feed_trough(True)),
    ('water_trough', water_trough), ('chicken_coop', chicken_coop), ('ranch_stand', ranch_stand),
    ('bench_cartoon', bench_cartoon), ('lamp_post_cartoon', lamp_post_cartoon),
    ('snowman_cartoon', snowman_cartoon), ('gift_pile', gift_pile), ('wreath_door', wreath_door),
]

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [b[0] for b in BUILDERS]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    x = 0.0
    for name, fn in BUILDERS:
        if name not in argv:
            continue
        ob = fn()
        mn, mx = F.bbox(ob)
        F.finish(ob, 'props', name, layout_pos=(x - mn.x, 0, 0), limit=LIMIT)
        x += (mx.x - mn.x) + 0.6
    if len(argv) == len(BUILDERS):
        F.save_blend('props')
    sy = SIGN['y'] - SIGN['t'] / 2
    print('[farm] sign board front face: blender center (0, %.3f, %.3f) size %.2f x %.2f, normal -Y'
          % (sy, SIGN['cz'], SIGN['w'], SIGN['h']))
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
