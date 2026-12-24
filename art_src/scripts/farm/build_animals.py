"""Big Head Ranch - segmented farm animals, v2 cartoon pass (body / head / leg + sockets json).
Blender Z-up, animals face -Y. Run:
  blender --background --factory-startup --python build_animals.py [-- chicken cow ...]
Outputs assets/models/animals/<animal>_{body,head,leg}.glb + <animal>_sockets.json

Style: oversized round heads, big glossy eyes (eye white + `pupil` cap + `shine` dot),
tiny stubby legs, round squishy bodies, rosy cheeks, smooth soft shading.
Head origin = neck joint, leg origin = hip (leg hangs down to z = -leg_length).
"""
import bpy, bmesh, sys, os, json, math, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import farmlib as F
importlib.reload(F)
from farmlib import sphere, rbox, box, cyl, cyl_between, lathe, tube, torus, leaf

LIMIT = 4000
F.PALETTE.update({
    'chestnut': (0.72, 0.43, 0.24),
    'goat': (0.97, 0.95, 0.90),
    'pink': (1.00, 0.74, 0.78),
    'darkpink': (0.95, 0.52, 0.62),
    'cowpink': (1.00, 0.70, 0.74),
    'beak': (1.00, 0.72, 0.20),
    'legorange': (1.00, 0.62, 0.20),
    'comb': (0.95, 0.22, 0.25),
    'brown': (0.58, 0.36, 0.20),
    'darkbrown': (0.36, 0.22, 0.13),
    'turkeyhead': (0.58, 0.80, 0.98),
    'hoof': (0.33, 0.25, 0.22),
    'horn': (0.98, 0.91, 0.74),
    'black': (0.16, 0.15, 0.17),
    'fan_red': (0.92, 0.27, 0.22), 'fan_orange': (1.00, 0.56, 0.18),
    'fan_yellow': (1.00, 0.82, 0.30), 'fan_cream': (0.99, 0.92, 0.72),
    'tan': (0.82, 0.62, 0.40),
})


# ------------------------------------------------------------------ geometry helpers
def bvh_of(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


def qbox(loc=(0, 0, 0), size=(1, 1, 1), m='white', p=1.0, n=6, rot=(0, 0, 0)):
    """Rounded box / ellipsoid from a spherified cube (even tessellation, no poles).
    p=1 ellipsoid, p<1 boxier. tris = 12*n*n."""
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


def fan(base, R0, spread, lobes, cols, thick=0.035, cup=0.05, tilt=-15, per=6, depth=0.2, yaw=0.0):
    """Scalloped cartoon tail fan in the X-Z plane (front faces -Y), one rounded lobe per feather,
    feathers alternate cols. Swept closed cross-section -> soft rounded rim."""
    A = math.radians(spread)
    M = lobes * per + 1
    fs = (0.0, 0.5, 1.0)
    bm = bmesh.new()
    loops = []
    for i in range(M):
        th = -A + 2 * A * i / (M - 1)
        u = (i % per) / per
        R = R0 * (1 - depth + depth * math.sin(math.pi * u) ** 0.4)
        loop = []
        for side, seq in ((-1, fs), (1, (1.0, 0.0))):
            for f in seq:
                th_f = thick * (1 - 0.65 * f * f)
                y = -cup * f * f + side * th_f / 2
                loop.append(bm.verts.new((math.sin(th) * R * f, y, math.cos(th) * R * f)))
        loops.append(loop)
    n = len(loops[0])
    mats = []
    for i in range(M - 1):
        A_, B_ = loops[i], loops[i + 1]
        for k in range(n):
            f = bm.faces.new((A_[k], A_[(k + 1) % n], B_[(k + 1) % n], B_[k]))
            mats.append((f, (i // per) % len(cols)))
    bm.faces.new(loops[0])
    bm.faces.new(list(reversed(loops[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f, mi in mats:
        f.material_index = mi
    ob = F.from_bm(bm, 'fan', cols[0], True)
    for c in cols[1:]:
        ob.data.materials.append(F.mat(c))
    ob.data.transform(Matrix.Translation(Vector(base)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z') @
                      Matrix.Rotation(math.radians(tilt), 4, 'X'))
    ob.data.update()
    return ob


def hit(bvh, C, d):
    """Ray from far outside towards C along -d; returns (point, outward normal)."""
    C, d = Vector(C), Vector(d).normalized()
    loc, nor, _, _ = bvh.ray_cast(C + d * 5.0, -d)
    if loc is None:
        return C + d * 0.1, d
    if nor.dot(d) < 0:
        nor = -nor
    return loc, nor.normalized()


def ydir(yaw, pitch, s=1):
    y, p = math.radians(yaw), math.radians(pitch)
    return Vector((s * math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))


def face_to(ob, pos, n):
    """Mesh built at origin facing local -Y gets moved to pos with -Y aligned to n."""
    q = Vector((0, -1, 0)).rotation_difference(Vector(n).normalized())
    ob.data.transform(Matrix.Translation(Vector(pos)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


def axis_to(ob, pos, n):
    """Mesh built along local +Z gets moved to pos with +Z aligned to n."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(n).normalized())
    ob.data.transform(Matrix.Translation(Vector(pos)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


def rotate_toward(v, w, ang):
    """Rotate unit vector v toward w by ang radians."""
    v, w = Vector(v).normalized(), Vector(w).normalized()
    ax = v.cross(w)
    if ax.length < 1e-6:
        return v
    return (Matrix.Rotation(ang, 3, ax.normalized()) @ v).normalized()


def sphere_cap(R, ang, m, seg=12, steps=3):
    """Lens-shaped cap of a sphere of radius R around +Z, half-angle ang (radians), closed back."""
    prof = [(0.0, R * math.cos(ang) - R * 0.04)]
    for k in range(steps + 1):
        t = ang * (1 - k / steps)
        prof.append((R * math.sin(t), R * math.cos(t)))
    prof[-1] = (0.0, R)
    return lathe(prof, m, seg)


def eye(bvh, C, yaw, pitch, s, er, out, pupil=0.58, sink=0.42, look=(0, -1, 0.0), rim=None,
        rim_r=0.085, white='eyewhite', seg=12, ring=8, mini_shine=True, rim_seg=12):
    """Big glossy cartoon eye: white ball, pupil cap (material 'pupil'), shine dot ('shine')."""
    P, N = hit(bvh, C, ydir(yaw, pitch, s))
    ec = P - N * er * sink
    out.append(sphere(ec, er, white, seg, ring))
    lk = (Vector(look).normalized() * 0.55 + N * 0.45).normalized()
    ang = math.asin(min(pupil, 0.95))
    cap = sphere_cap(er * 1.012, ang, 'pupil', 10, 3)
    axis_to(cap, ec, lk)
    out.append(cap)
    # shine: up and toward the outside of the face
    side = Vector((s, 0, 0))
    sd = rotate_toward(lk, (Vector((0, 0, 1)) + side * 0.6).normalized(), ang * 0.48)
    out.append(sphere(ec + sd * er * 1.03, er * 0.21, 'shine', 6, 4))
    if mini_shine:
        sd2 = rotate_toward(lk, (Vector((0, 0, -1)) - side * 0.5).normalized(), ang * 0.55)
        out.append(sphere(ec + sd2 * er * 1.02, er * 0.09, 'shine', 5, 3))
    if rim:
        rr = math.sqrt(max(er * er - (er * sink) ** 2, 1e-8))
        t = torus((0, 0, 0), rr * 1.01, er * rim_r, rim, rim_seg, 3)
        axis_to(t, P - N * er * rim_r * 0.4, N)
        out.append(t)
    return ec, N


def lashes(ec, N, er, s, out, m='black', n=3, sink=0.4):
    """Little curly eyelashes on the upper-outer rim of an eye (ec, N from eye())."""
    up = (Vector((0, 0, 1)) - N * N.z).normalized()
    sd = N.cross(up).normalized()
    if sd.x * s < 0:
        sd = -sd
    rr = math.sqrt(max(1 - sink * sink, 0.05))
    for k in range(n):
        ph = math.radians(28 + 26 * k)
        r = up * math.cos(ph) + sd * math.sin(ph)
        base = ec + N * er * sink * 1.02 + r * er * rr * 0.99
        d = (r * 0.85 + N * 0.35).normalized()
        L = er * (0.5 if k == 1 else 0.42)
        out.append(tube([base, base + d * L * 0.6, base + d * L + up * L * 0.25],
                        [er * 0.075, er * 0.06, er * 0.02], m, 5))


def eyes(bvh, C, yaw, pitch, er, out, **kw):
    looks = kw.pop('looks', None)
    res = []
    for i, s in enumerate((-1, 1)):
        k = dict(kw)
        if looks:
            k['look'] = looks[i]
        res.append(eye(bvh, C, yaw, pitch, s, er, out, **k))
    return res


def cheeks(bvh, C, yaw, pitch, rc, out, m='blush', aspect=0.72):
    for s in (-1, 1):
        P, N = hit(bvh, C, ydir(yaw, pitch, s))
        ch = sphere((0, 0, 0), (rc, rc * 0.28, rc * aspect), m, 10, 5)
        face_to(ch, P - N * rc * 0.12, N)
        out.append(ch)


def brow(bvh, C, yaw0, yaw1, pitch0, pitch1, s, r, out, m='black', lift=0.012):
    pts = []
    for k in range(4):
        t = k / 3
        yaw = yaw0 + (yaw1 - yaw0) * t
        pitch = pitch0 + (pitch1 - pitch0) * t + math.sin(t * math.pi) * 3.0
        P, N = hit(bvh, C, ydir(yaw, pitch, s))
        pts.append(P + N * lift)
    out.append(tube(pts, [r * 0.7, r, r, r * 0.7], m, 6))
    for p, rr in ((pts[0], r * 0.7), (pts[-1], r * 0.7)):
        out.append(sphere(p, rr, m, 6, 3))


def decal(target, C, P, r, m, wob=0.22, rings=3, seg=12, off=0.008, seed=0, aspect=1.0):
    """Smooth irregular patch shell projected radially (from C) onto target's surface."""
    C, P = Vector(C), Vector(P)
    bvh = bvh_of(target)
    n = (P - C).normalized()
    u = n.cross(Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))).normalized()
    v = n.cross(u)
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.283) for _ in range(3)]

    def k(a):
        return 1 + wob * (0.6 * math.sin(2 * a + ph[0]) + 0.45 * math.sin(3 * a + ph[1]) +
                          0.3 * math.sin(5 * a + ph[2])) / 1.35

    def proj(Q):
        d = (Q - C).normalized()
        h = bvh.ray_cast(C + d * 10.0, -d)
        if h[0] is None:
            return Q
        nn = h[1] if h[1].dot(d) > 0 else -h[1]
        return h[0] + nn * off

    bm = bmesh.new()
    center = bm.verts.new(proj(P))
    rings_v = []
    for i in range(1, rings + 1):
        f = i / rings
        ring = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            rr = r * f * (k(a) if i == rings else (1 + (k(a) - 1) * f))
            Q = P + (u * math.cos(a) * aspect + v * math.sin(a)) * rr
            ring.append(bm.verts.new(proj(Q)))
        rings_v.append(ring)
    for j in range(seg):
        bm.faces.new((center, rings_v[0][j], rings_v[0][(j + 1) % seg]))
    for i in range(rings - 1):
        A, B = rings_v[i], rings_v[i + 1]
        for j in range(seg):
            bm.faces.new((A[j], B[j], B[(j + 1) % seg], A[(j + 1) % seg]))
    bm.normal_update()
    if sum((f.normal.dot(f.calc_center_median() - C) for f in bm.faces)) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return F.from_bm(bm, 'decal', m, True)


def drop(objs, dz):
    for o in objs:
        F.xform(o, loc=(0, 0, dz))
    return objs


def paint_below(ob, m, z):
    me = ob.data
    names = [x.name for x in me.materials]
    if m not in names:
        me.materials.append(F.mat(m))
        names.append(m)
    idx = names.index(m)
    for p in me.polygons:
        if p.center.z < z:
            p.material_index = idx
    return ob


def stubby_leg(L, r, m, hoof='hoof', hoof_h=0.05, flare=1.14, seg=12, bulge=1.12):
    """One smooth lathe: domed top hidden in the body, chubby leg, soft flared hoof at z=-L."""
    hb = hoof_h
    prof = [(0.0, -L), (r * flare * 0.8, -L), (r * flare, -L + hb * 0.4),
            (r * flare * 0.97, -L + hb), (r * 0.98, -L + hb + 0.006), (r * 1.02, -L + hb + (L - hb) * 0.45),
            (r * bulge * 1.02, -0.0), (r * bulge * 0.75, r * 0.6), (0.0, r * 0.8)]
    ob = lathe(prof, m, seg)
    paint_below(ob, hoof, -L + hb + 0.003)
    return [ob]


def bird_leg(L, r, m='legorange', toe=0.055, toe_r=0.013):
    o = [tube([(0, 0, 0.02), (0, 0, -L + toe_r)], [r, r * 1.05], m, 7)]
    ank = Vector((0, 0, -L + toe_r))
    o.append(sphere(ank, toe_r * 1.35, m, 8, 5))
    for a in (-40, 0, 40):
        d = Vector((math.sin(math.radians(a)), -math.cos(math.radians(a)), 0))
        tip = ank + d * toe
        o.append(tube([ank, tip], [toe_r, toe_r * 1.1], m, 6, cap=False))
        o.append(sphere(tip, toe_r * 1.12, m, 6, 4))
    tip = ank + Vector((0, 1, 0)) * toe * 0.5
    o.append(tube([ank, tip], [toe_r, toe_r * 0.95], m, 6, cap=False))
    o.append(sphere(tip, toe_r * 0.98, m, 6, 4))
    # make sure nothing pokes below the ground plane
    for ob in o:
        F.deform(ob, lambda v: Vector((v.x, v.y, max(v.z, -L))))
    return o


def build(name, body, head, leg, neck, hips, L):
    """body/head/leg: lists of objects in assembled world space (leg built at origin)."""
    b = F.join(body, name + '_body')
    F.set_pivot(b, (0, 0, 0))
    h = F.join(head, name + '_head')
    F.set_pivot(h, neck)
    l = F.join(leg, name + '_leg')
    F.set_pivot(l, (0, 0, 0))
    pts = []
    for ob, off in [(b, Vector()), (h, Vector(neck))] + [(l, Vector(p)) for p in hips]:
        mn, mx = F.bbox(ob)
        pts += [mn + off, mx + off]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    lmn, lmx = F.bbox(l)
    sockets = {
        'head': F.blender_to_godot(neck),
        'legs': [F.blender_to_godot(p) for p in hips],
        'leg_length': round(L, 4),
        'size': [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)],
    }
    assert abs(lmn.z + L) < 0.004, (name, 'leg bottom', lmn.z, L)
    for p in hips:
        assert abs(p[2] - L) < 1e-6, (name, 'hip height != leg length')
    F.finish(b, 'animals', name + '_body', limit=LIMIT)
    F.finish(h, 'animals', name + '_head', limit=LIMIT)
    F.finish(l, 'animals', name + '_leg', limit=LIMIT)
    total = F.tris(b) + F.tris(h) + F.tris(l) * len(hips)
    F.REPORT.append('%s TOTAL assembled tris=%d %s' % (name, total, '!!! OVER' if total > LIMIT else 'ok'))
    with open(os.path.join(F.OUT['animals'], name + '_sockets.json'), 'w') as f:
        json.dump(sockets, f, indent=1)
    F.REPORT.append('%s sockets %s' % (name, json.dumps(sockets)))
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    obs = [b, h, l]
    for p in hips[1:]:
        c = l.copy()
        bpy.context.scene.collection.objects.link(c)
        c.location = p
        obs.append(c)
    for ob in obs:
        for cc in list(ob.users_collection):
            cc.objects.unlink(ob)
        col.objects.link(ob)
    h.location = neck
    l.location = hips[0]
    return sockets


# ------------------------------------------------------------------ chicken: a round ball with a tiny comb
def chicken():
    L = 0.07
    BC = Vector((0, 0.03, 0.215))
    body = [qbox(BC, (0.31, 0.33, 0.30), 'white', 1.0, 6)]
    for s in (-1, 1):  # little flappy wings sticking out like hands
        w = sphere((0, 0, 0), (0.032, 0.085, 0.062), 'white', 10, 6)
        F.xform(w, (s * 0.152, 0.05, 0.215), (-28, s * -20, s * -14))
        body.append(w)
    for a, ln in ((-34, 0.1), (0, 0.125), (34, 0.1)):  # tail puff feathers
        d = Vector((math.sin(math.radians(a)) * 0.7, 0.55, 1.0))
        body.append(leaf((a / 700.0, 0.13, 0.29), d, ln, 0.072, 'white', thick=0.6, curl=-0.6, seg=8, ring=6))
    neck = (0, -0.05, 0.30)
    HC = Vector((0, -0.08, 0.44))
    hr = (0.135, 0.127, 0.13)
    hd = qbox(HC, (hr[0] * 2, hr[1] * 2, hr[2] * 2), 'white', 1.0, 6)
    head = [sphere(neck, 0.07, 'white', 8, 5), hd]
    bvh = bvh_of(hd)
    # tiny comb: three little red bobbles
    for dy, dz, r in ((-0.045, -0.012, 0.024), (-0.005, 0.0, 0.031), (0.037, -0.014, 0.022)):
        head.append(sphere((0, HC.y + dy, HC.z + hr[2] + dz), (r * 0.75, r, r), 'comb', 8, 6))
    # beak: small soft cone
    P, N = hit(bvh, HC, ydir(0, -10))
    bk = lathe([(0, 0), (0.036, 0.0), (0.034, 0.018), (0.02, 0.04), (0.0, 0.052)], 'beak', 12)
    F.xform(bk, scale=(1.0, 0.8, 1.0))
    axis_to(bk, P - N * 0.012, (N + Vector((0, 0, -0.25))).normalized())
    head.append(bk)
    P2, N2 = hit(bvh, HC, ydir(0, -32))
    head.append(sphere(P2 + N2 * 0.005 + Vector((0, 0, -0.012)), (0.016, 0.014, 0.028), 'comb', 8, 5))
    eyes(bvh, HC, 31, 17, 0.05, head, pupil=0.6, sink=0.4, rim='black', rim_r=0.07)
    cheeks(bvh, HC, 58, -6, 0.03, head)
    leg = bird_leg(L, 0.012, 'legorange', toe=0.05, toe_r=0.011)
    hips = [(-0.055, 0.03, L), (0.055, 0.03, L)]
    return build('chicken', body, head, leg, neck, hips, L)


# ------------------------------------------------------------------ pig: a jellybean with a big head
def pig():
    L = 0.12
    BC = Vector((0, 0.06, 0.325))
    bod = qbox(BC, (0.47, 0.72, 0.43), 'pink', 0.85, 7)
    # jellybean: gentle arch of the back, belly tucked in the middle
    F.deform(bod, lambda v: v + Vector((0, 0, -0.035 * ((v.y - BC.y) / 0.36) ** 2 +
                                        (0.02 if v.z < BC.z else 0.0) * (1 - ((v.y - BC.y) / 0.36) ** 2))))
    body = [bod]
    pts = []
    for i in range(14):  # curly tail
        t = i / 13.0
        a = t * math.pi * 3.4
        pts.append((0.035 * math.sin(a) * (1 - 0.3 * t), 0.40 + t * 0.07, 0.40 + 0.035 * math.cos(a) * (1 - 0.3 * t)))
    body.append(tube(pts, [0.017] * 13 + [0.012], 'pink', 6))
    body.append(sphere(pts[-1], 0.013, 'pink', 6, 4))
    neck = (0, -0.20, 0.36)
    HC = Vector((0, -0.35, 0.46))
    hr = (0.22, 0.195, 0.205)
    hd = qbox(HC, (hr[0] * 2, hr[1] * 2, hr[2] * 2), 'pink', 1.0, 7)
    head = [sphere(neck, (0.15, 0.12, 0.14), 'pink', 10, 6), hd]
    bvh = bvh_of(hd)
    # big flat soft snout
    P, N = hit(bvh, HC, ydir(0, -14))
    sn = lathe([(0, 0), (0.085, 0.0), (0.098, 0.014), (0.1, 0.05), (0.09, 0.077), (0.0, 0.088)], 'darkpink', 18)
    F.xform(sn, scale=(1.0, 0.82, 1.0))
    sn_dir = (N + Vector((0, -0.4, 0))).normalized()
    axis_to(sn, P - sn_dir * 0.035, sn_dir)
    head.append(sn)
    front = P - sn_dir * 0.035 + sn_dir * 0.088
    q = Vector((0, 0, 1)).rotation_difference(sn_dir)
    for s in (-1, 1):
        no = sphere((0, 0, 0), (0.016, 0.03, 0.009), 'black', 8, 5)
        no.data.transform(Matrix.Translation(front + q @ Vector((s * 0.034, 0.0, 0.004)) - sn_dir * 0.004) @
                          q.to_matrix().to_4x4())
        head.append(no)
        # big floppy ears folding forward over the brow
        head.append(leaf((s * 0.12, -0.30, 0.6), (s * 0.6, -0.55, 0.65), 0.2, 0.16, 'pink',
                         thick=0.3, curl=1.7, seg=10, ring=6))
    eyes(bvh, HC, 26, 20, 0.058, head, pupil=0.6, sink=0.42)
    sm = []
    for k in range(5):  # little smile under the snout
        P, N = hit(bvh, HC, ydir(-20 + 10 * k, -38 - 5 * math.sin(k / 4 * math.pi)))
        sm.append(P + N * 0.003)
    head.append(tube(sm, [0.006, 0.008, 0.009, 0.008, 0.006], 'darkpink', 5))
    cheeks(bvh, HC, 52, -6, 0.05, head)
    hips = [(-0.13, -0.15, L), (0.13, -0.15, L), (-0.13, 0.26, L), (0.13, 0.26, L)]
    leg = stubby_leg(L, 0.058, 'pink', 'hoof', 0.04, seg=12, bulge=1.1)
    return build('pig', body, head, leg, neck, hips, L)


# ------------------------------------------------------------------ cow: chunky with a huge pink snout
def cow():
    L = 0.30  # authored height; dropped to stubbier legs at the end
    BC = Vector((0, 0.10, 0.62))
    bod = qbox(BC, (0.80, 1.10, 0.66), 'white', 0.62, 6)
    body = [bod]
    for i, (P, r) in enumerate([((0.40, 0.30, 0.70), 0.23), ((0.39, -0.26, 0.58), 0.13),
                                ((-0.40, -0.04, 0.72), 0.22), ((-0.12, 0.42, 0.95), 0.2),
                                ((0.16, -0.16, 0.95), 0.14)]):
        body.append(decal(bod, BC, P, r, 'black', seed=i + 3, seg=16, rings=3 if r > 0.18 else 2, off=0.012))
    body.append(sphere((0, 0.40, 0.31), (0.14, 0.13, 0.085), 'cowpink', 10, 5))
    for sx in (-0.055, 0.055):
        for sy in (0.35, 0.45):
            body.append(lathe([(0, 0), (0.017, 0.004), (0.016, 0.035), (0.0, 0.05)], 'cowpink', 6,
                              loc=(sx, sy, 0.285), rot=(180, 0, 0)))
    tl = [(0, 0.64, 0.86), (0, 0.72, 0.82), (0, 0.765, 0.68), (0, 0.76, 0.54)]
    body.append(tube(tl, [0.024, 0.021, 0.019, 0.017], 'white', 6))
    body.append(sphere((0, 0.765, 0.49), (0.045, 0.045, 0.075), 'black', 8, 5))
    neck = (0, -0.40, 0.86)
    HC = Vector((0, -0.66, 1.02))
    hd = qbox(HC, (0.58, 0.50, 0.52), 'white', 0.72, 6)
    head = [sphere(neck, (0.22, 0.2, 0.2), 'white', 6, 4), hd]
    head.append(decal(hd, HC, (0.17, -0.86, 1.15), 0.13, 'black', seed=11, wob=0.18, seg=14, rings=2,
                      off=0.008))
    bvh = bvh_of(hd)
    # huge pink muzzle
    MC = Vector((0, -0.88, 0.875))
    mz = qbox(MC, (0.57, 0.34, 0.31), 'cowpink', 0.7, 5)
    head.append(mz)
    mb = bvh_of(mz)
    for s in (-1, 1):
        P, N = hit(mb, MC, ydir(s * 22, 8))
        no = sphere((0, 0, 0), (0.032, 0.014, 0.044), 'black', 8, 5)
        face_to(no, P - N * 0.004, N)
        head.append(no)
    sm = []
    for k in range(5):
        P, N = hit(mb, MC, ydir(-24 + 12 * k, -22 - 6 * math.sin(k / 4 * math.pi)))
        sm.append(P + N * 0.004)
    head.append(tube(sm, [0.008, 0.01, 0.011, 0.01, 0.008], 'black', 5))
    for s in (-1, 1):
        # floppy ears and stubby horns
        head.append(leaf((s * 0.26, -0.6, 1.13), (s * 1.0, 0.05, -0.55), 0.22, 0.13, 'white',
                         thick=0.55, curl=0.6, seg=8, ring=6))
        head.append(tube([(s * 0.14, -0.62, 1.22), (s * 0.19, -0.63, 1.29), (s * 0.235, -0.65, 1.32)],
                         [0.042, 0.034, 0.024], 'horn', 7))
        head.append(sphere((s * 0.235, -0.65, 1.32), 0.024, 'horn', 6, 3))
    for a, ln in ((-25, 0.09), (5, 0.11), (30, 0.085)):  # hair tuft
        head.append(leaf((0, -0.66 + a / 600, 1.26), (math.sin(math.radians(a)) * 0.5, -0.6, 1.0), ln, 0.06,
                         'black', thick=0.5, curl=-1.0, seg=6, ring=3))
    for s, (ec, N) in zip((-1, 1), eyes(bvh, HC, 27, 17, 0.082, head, pupil=0.58, sink=0.4, rim='black',
                                          rim_r=0.06, rim_seg=16, mini_shine=False)):
        lashes(ec, N, 0.082, s, head)
    cheeks(bvh, HC, 52, -8, 0.056, head)
    dz = -0.05
    drop(body + head, dz)
    neck = (neck[0], neck[1], neck[2] + dz)
    L = L + dz
    hips = [(-0.23, -0.28, L), (0.23, -0.28, L), (-0.23, 0.46, L), (0.23, 0.46, L)]
    leg = stubby_leg(L, 0.1, 'white', 'hoof', 0.07, seg=10, bulge=1.1)
    return build('cow', body, head, leg, neck, hips, L)


# ------------------------------------------------------------------ goat: goofy beard + buck teeth
def goat():
    L = 0.22
    BC = Vector((0, 0.05, 0.43))
    bod = qbox(BC, (0.46, 0.70, 0.44), 'goat', 0.78, 6)
    body = [bod, leaf((0, 0.38, 0.58), (0, 0.5, 1.0), 0.12, 0.07, 'goat', thick=0.55, curl=-0.6, seg=8, ring=5)]
    neck = (0, -0.26, 0.58)
    HC = Vector((0, -0.42, 0.79))
    hd = qbox(HC, (0.34, 0.36, 0.35), 'chestnut', 0.88, 6)
    head = [sphere((0, -0.29, 0.62), (0.1, 0.11, 0.11), 'goat', 10, 6), hd]
    bvh = bvh_of(hd)
    MC = Vector((0, -0.6, 0.715))
    mz = qbox(MC, (0.21, 0.22, 0.18), 'goat', 0.85, 5)
    head.append(mz)
    mb = bvh_of(mz)
    P, N = hit(mb, MC, ydir(0, 18))
    head.append(face_to(sphere((0, 0, 0), (0.04, 0.016, 0.025), 'darkpink', 10, 6), P - N * 0.004, N))
    # goofy buck teeth
    P, N = hit(mb, MC, ydir(0, -38))
    for s in (-1, 1):
        head.append(box(P + Vector((s * 0.017, -0.008, -0.028)), (0.03, 0.016, 0.042), 'eyewhite', bevel=0.007,
                        bseg=2, angle=80))
    # long floppy beard
    head.append(tube([(0, -0.6, 0.66), (0, -0.62, 0.58), (0, -0.61, 0.5), (0.0, -0.57, 0.43), (0.02, -0.52, 0.4)],
                     [0.055, 0.05, 0.04, 0.026, 0.0], 'goat', 8))
    for s in (-1, 1):
        head.append(tube([(s * 0.07, -0.43, 0.94), (s * 0.085, -0.38, 1.03), (s * 0.095, -0.30, 1.07),
                          (s * 0.10, -0.24, 1.05), (s * 0.105, -0.22, 1.01)], [0.035, 0.03, 0.022, 0.014, 0.0],
                         'horn', 8))
        head.append(leaf((s * 0.155, -0.40, 0.84), (s * 1.0, 0.15, -0.5), 0.19, 0.085, 'chestnut',
                         thick=0.35, curl=0.3, seg=10, ring=6))
    # goofy: one eye bigger, pupils wandering, one brow way up
    eye(bvh, HC, 30, 15, -1, 0.066, head, pupil=0.52, sink=0.36, look=(-0.35, -1, 0.3))
    eye(bvh, HC, 30, 14, 1, 0.057, head, pupil=0.52, sink=0.36, look=(-0.15, -1, -0.2))
    brow(bvh, HC, 16, 44, 42, 38, -1, 0.012, head, m='darkbrown', lift=0.01)
    brow(bvh, HC, 16, 42, 27, 31, 1, 0.012, head, m='darkbrown', lift=0.01)
    dz = -0.04
    drop(body + head, dz)
    neck = (neck[0], neck[1], neck[2] + dz)
    L = L + dz
    hips = [(-0.13, -0.19, L), (0.13, -0.19, L), (-0.13, 0.28, L), (0.13, 0.28, L)]
    leg = stubby_leg(L, 0.052, 'goat', 'hoof', 0.045, seg=10, bulge=1.12)
    return build('goat', body, head, leg, neck, hips, L)


# ------------------------------------------------------------------ turkey: over-the-top tail fan
def turkey():
    L = 0.12
    BC = Vector((0, 0.03, 0.30))
    bod = qbox(BC, (0.4, 0.44, 0.38), 'brown', 1.0, 5)
    body = [bod, decal(bod, BC, (0, -0.2, 0.25), 0.15, 'tan', wob=0.12, seg=14, rings=2, off=0.006, aspect=0.85)]
    for s in (-1, 1):
        w = sphere((0, 0, 0), (0.04, 0.14, 0.1), 'darkbrown', 8, 6)
        F.xform(w, (s * 0.19, 0.06, 0.3), (-18, s * 6, 0))
        body.append(w)
    base = Vector((0, 0.13, 0.31))
    body.append(fan(base + Vector((0, 0.06, 0)), 0.6, 84, 8, ('fan_red', 'fan_orange'), thick=0.045, cup=0.06,
                    tilt=-16, per=8))
    body.append(fan(base + Vector((0, 0.025, 0)), 0.47, 79, 7, ('fan_yellow', 'fan_cream'), thick=0.045,
                    cup=0.05, tilt=-14, per=7))
    body.append(fan(base + Vector((0, -0.01, 0)), 0.34, 72, 5, ('darkbrown', 'tan'), thick=0.045, cup=0.04,
                    tilt=-12))
    neck = (0, -0.13, 0.40)
    HC = Vector((0, -0.215, 0.62))
    hr = (0.135, 0.128, 0.138)
    hd = qbox(HC, (hr[0] * 2, hr[1] * 2, hr[2] * 2), 'turkeyhead', 1.0, 5)
    head = [sphere(neck, (0.08, 0.075, 0.075), 'brown', 8, 5),
            tube([neck, (0, -0.18, 0.47), (0, -0.2, 0.53)], [0.055, 0.05, 0.06], 'turkeyhead', 8), hd]
    bvh = bvh_of(hd)
    P, N = hit(bvh, HC, ydir(0, -6))
    bk = lathe([(0, 0), (0.034, 0.0), (0.032, 0.018), (0.016, 0.04), (0.0, 0.05)], 'beak', 10)
    axis_to(bk, P - N * 0.012, (N + Vector((0, 0, -0.2))).normalized())
    head.append(bk)
    # giant floppy snood dangling over the beak
    P, N = hit(bvh, HC, ydir(0, 12))
    sp = [P + N * 0.005, P + N * 0.04 + Vector((0.004, 0, 0.0)), P + N * 0.065 + Vector((0.012, 0, -0.045)),
          P + N * 0.06 + Vector((0.02, 0, -0.1)), P + N * 0.05 + Vector((0.024, 0, -0.14))]
    head.append(tube(sp, [0.018, 0.02, 0.022, 0.024, 0.024], 'comb', 7))
    head.append(sphere(sp[-1], 0.026, 'comb', 8, 5))
    # wattle under the chin
    head.append(sphere((0, -0.29, 0.5), (0.032, 0.03, 0.052), 'comb', 8, 5))
    head.append(sphere((0, -0.255, 0.46), (0.034, 0.028, 0.04), 'comb', 8, 5))
    eyes(bvh, HC, 31, 15, 0.056, head, pupil=0.58, sink=0.38)
    for s in (-1, 1):
        brow(bvh, HC, 14, 44, 33, 41, s, 0.011, head, m='black', lift=0.008)
    hips = [(-0.07, 0.04, L), (0.07, 0.04, L)]
    leg = bird_leg(L, 0.014, 'legorange', toe=0.06, toe_r=0.012)
    return build('turkey', body, head, leg, neck, hips, L)


ALL = ['chicken', 'pig', 'cow', 'turkey', 'goat']

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ALL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    for n in argv:
        globals()[n]()
    if argv == ALL:
        F.save_blend('animals')
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
