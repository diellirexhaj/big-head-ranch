"""Shared helpers for Big Head Ranch hand-held items (Blender 5.2, headless).

Builds on ../farm/farmlib.py (palette, primitives, export) and ../farm/build_props.py (soft_box, ctube...).
Blender space: Z up, item FRONT faces +Y.  Exported with +Y up, so Blender Z -> Godot +Y and
Blender +Y -> Godot -Z (forward).  Every item's origin is the hand grip point.
"""
import bpy, bmesh, sys, os, math, random, json
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'farm'))
import farmlib as F
import build_props as P
from farmlib import sphere, rbox, cyl, cyl_between, lathe, tube, torus

OUT_DIR = os.path.join(F.ROOT, 'assets', 'models', 'items')
RENDER_DIR = os.path.join(F.ROOT, 'art_src', 'renders', 'items')
for d in (OUT_DIR, RENDER_DIR):
    os.makedirs(d, exist_ok=True)
F.OUT['items'] = OUT_DIR
LIMIT = 1500

# sRGB picks (process-local additions; build_props already warmed wood/red/metal etc.)
F.PALETTE.update({
    # tools
    'cork': (0.86, 0.66, 0.44), 'rod': (0.20, 0.44, 0.80), 'cangreen': (0.30, 0.66, 0.44),
    'shovel': (0.30, 0.58, 0.95), 'cloth': (0.80, 0.66, 0.46), 'patch': (0.99, 0.94, 0.80),
    'feed': (0.90, 0.70, 0.34), 'corn': (1.0, 0.82, 0.28), 'string': (0.90, 0.24, 0.22),
    # food
    'cocoa': (0.50, 0.29, 0.17), 'marshmallow': (1.0, 0.98, 0.95), 'pinkmallow': (1.0, 0.80, 0.84),
    'bun': (0.94, 0.62, 0.28), 'crumb': (1.0, 0.92, 0.72), 'patty': (0.46, 0.26, 0.15),
    'meat': (0.66, 0.40, 0.27), 'cheese': (1.0, 0.80, 0.22), 'lettuce': (0.50, 0.82, 0.30),
    'tomato': (0.95, 0.30, 0.24), 'seed': (1.0, 0.96, 0.84), 'crust': (0.86, 0.58, 0.30),
    'pumpkin': (0.96, 0.56, 0.20), 'cream': (1.0, 0.98, 0.94), 'ham': (0.99, 0.66, 0.68),
    'bowl': (0.36, 0.60, 0.93), 'soup': (0.99, 0.64, 0.25), 'ginger': (0.78, 0.46, 0.22),
    'cookie': (0.95, 0.74, 0.46), 'icing': (1.0, 1.0, 1.0), 'carrot': (1.0, 0.53, 0.12),
    'carrotcut': (1.0, 0.76, 0.44), 'leafgreen': (0.32, 0.66, 0.34), 'holly': (0.18, 0.55, 0.30),
    # fish
    'minnow': (0.56, 0.72, 0.92), 'minnowback': (0.30, 0.46, 0.74), 'silver': (0.86, 0.90, 0.95),
    'perch': (0.90, 0.80, 0.34), 'perchstripe': (0.30, 0.46, 0.22), 'perchback': (0.48, 0.60, 0.28),
    'trout': (0.66, 0.66, 0.44), 'troutback': (0.44, 0.48, 0.30), 'troutbelly': (0.98, 0.92, 0.78),
    'pike': (0.38, 0.60, 0.30), 'pikeback': (0.22, 0.40, 0.22), 'pikespot': (0.90, 0.92, 0.58),
    'rainbow': (0.62, 0.74, 0.52), 'rainbowback': (0.36, 0.52, 0.36), 'stripe': (0.98, 0.48, 0.60),
    'goldfish': (1.0, 0.74, 0.18), 'goldbelly': (1.0, 0.90, 0.50), 'goldfin': (1.0, 0.54, 0.14),
    'bell': (0.98, 0.84, 0.32), 'fin': (0.80, 0.86, 0.94), 'lips': (0.96, 0.52, 0.56),
    'mouth': (0.40, 0.10, 0.14), 'teeth': (1.0, 1.0, 0.97),
    # junk
    'mitten': (0.86, 0.22, 0.24), 'boot': (0.50, 0.33, 0.21), 'sole': (0.20, 0.18, 0.18),
    'fleece': (0.98, 0.94, 0.86), 'seaweed': (0.30, 0.56, 0.28), 'water': (0.40, 0.70, 0.96),
})


# ================================================================ geometry helpers
def lathe_m(profile, mats, seg=16, radial=None, smooth=True, name='lm'):
    """Lathe around Z with a material per profile band (mats: str or list of len(profile)-1)."""
    if isinstance(mats, str):
        mats = [mats] * (len(profile) - 1)
    uniq = []
    for m in mats:
        if m not in uniq:
            uniq.append(m)
    bm = bmesh.new()
    rings = []
    for j, (r, z) in enumerate(profile):
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
            continue
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            k = radial(i, j, a) if radial else 1.0
            ring.append(bm.verts.new((math.cos(a) * r * k, math.sin(a) * r * k, z)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        mi = uniq.index(mats[j])
        if len(A) == 1 and len(B) == 1:
            continue
        if len(A) == 1:
            fs = [bm.faces.new((A[0], B[i], B[(i + 1) % seg])) for i in range(seg)]
        elif len(B) == 1:
            fs = [bm.faces.new((A[i], B[0], A[(i + 1) % seg])) for i in range(seg)]
        else:
            fs = [bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i])) for i in range(seg)]
        for f in fs:
            f.material_index = mi
    if len(rings[0]) > 1:
        f = bm.faces.new(list(reversed(rings[0])))
        f.material_index = uniq.index(mats[0])
    if len(rings[-1]) > 1:
        f = bm.faces.new(rings[-1])
        f.material_index = uniq.index(mats[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for m in uniq:
        me.materials.append(F.mat(m))
    if smooth:
        me.shade_smooth()
    return ob


def slab(outline, w0, w1, face_m, rim_m, bev=0.004, to3d=None, name='slab'):
    """Extrude a convex-ish 2D outline [(u, v)] between w0..w1 with bevelled rims.
    to3d(u, v, w) -> (x, y, z). Caps get face_m, sides + bevels get rim_m."""
    if to3d is None:
        to3d = lambda u, v, w: (u, v, w)
    O = [Vector(p) for p in outline]
    c = sum(O, Vector((0, 0))) / len(O)

    def ins(p, d):
        dv = p - c
        L = dv.length
        return c + dv * max(0.0, 1 - d / max(L, 1e-6))
    loops = [([ins(p, bev) for p in O], w0), (O, w0 + bev), (O, w1 - bev), ([ins(p, bev) for p in O], w1)]
    bm = bmesh.new()
    vs = [[bm.verts.new(to3d(p.x, p.y, w)) for p in lp] for lp, w in loops]
    n = len(O)
    caps = [bm.faces.new(list(reversed(vs[0]))), bm.faces.new(vs[3])]
    side = []
    for j in range(3):
        A, B = vs[j], vs[j + 1]
        for i in range(n):
            side.append(bm.faces.new((A[i], A[(i + 1) % n], B[(i + 1) % n], B[i])))
    for f in caps:
        f.material_index = 0
    for f in side:
        f.material_index = 1 if rim_m != face_m else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(F.mat(face_m))
    if rim_m != face_m:
        me.materials.append(F.mat(rim_m))
    me.shade_smooth()
    F.sharp(ob, 50)
    return ob


def round_tri(A, B, C, rc, n=4):
    """Rounded triangle outline (CCW verts A, B, C as 2D tuples), corner radius rc."""
    A, B, C = Vector(A), Vector(B), Vector(C)
    a, b, c = (B - C).length, (A - C).length, (A - B).length
    I = (A * a + B * b + C * c) / (a + b + c)
    s = (a + b + c) / 2
    area = abs((B - A).x * (C - A).y - (B - A).y * (C - A).x) / 2
    rin = area / s
    k = (rin - rc) / rin
    S = [I + (Pt - I) * k for Pt in (A, B, C)]
    pts = []
    for i in range(3):
        Pt, Pp, Pn = S[i], S[i - 1], S[(i + 1) % 3]
        e1 = (Pt - Pp).normalized()
        e2 = (Pn - Pt).normalized()
        n1 = Vector((e1.y, -e1.x))
        n2 = Vector((e2.y, -e2.x))
        a1, a2 = math.atan2(n1.y, n1.x), math.atan2(n2.y, n2.x)
        while a2 < a1:
            a2 += 2 * math.pi
        for kk in range(n + 1):
            t = a1 + (a2 - a1) * kk / n
            pts.append(Pt + rc * Vector((math.cos(t), math.sin(t))))
    return pts


def axis_to(ob, pos, n):
    q = Vector((0, 0, 1)).rotation_difference(Vector(n).normalized())
    ob.data.transform(Matrix.Translation(Vector(pos)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


def rotate_toward(v, w, ang):
    v, w = Vector(v).normalized(), Vector(w).normalized()
    ax = v.cross(w)
    if ax.length < 1e-6:
        return v
    return (Matrix.Rotation(ang, 3, ax.normalized()) @ v).normalized()


def sphere_cap(R, ang, m, seg=10, steps=3):
    prof = [(0.0, R * math.cos(ang) - R * 0.04)]
    for k in range(steps + 1):
        t = ang * (1 - k / steps)
        prof.append((R * math.sin(t), R * math.cos(t)))
    prof[-1] = (0.0, R)
    return lathe(prof, m, seg)


def cartoon_eye(P_, N, er, out, look=None, sink=0.42, pupil=0.6, white='eyewhite', seg=10, ring=6,
                up=(0, 0, 1), mini=True):
    """Same eye recipe as the v2 animals: white ball + 'pupil' cap + 'shine' dots."""
    N = Vector(N).normalized()
    ec = Vector(P_) - N * er * sink
    out.append(sphere(ec, er, white, seg, ring))
    lk = N if look is None else (Vector(look).normalized() * 0.5 + N * 0.5).normalized()
    ang = math.asin(min(pupil, 0.95))
    cap = sphere_cap(er * 1.012, ang, 'pupil', 10, 3)
    axis_to(cap, ec, lk)
    out.append(cap)
    upv = Vector(up).normalized()
    sd = rotate_toward(lk, upv, ang * 0.5)
    out.append(sphere(ec + sd * er * 1.03, er * 0.22, 'shine', 6, 4))
    if mini:
        sd2 = rotate_toward(lk, -upv, ang * 0.55)
        out.append(sphere(ec + sd2 * er * 1.02, er * 0.1, 'shine', 5, 3))
    return ec


def lobe(base, d, L, Wd, T, nrm, m, seg=8, ring=4, fan=0.55):
    """Soft flat fin lobe from base along d (length L, max width Wd, thickness T), flat normal ~nrm."""
    d = Vector(d).normalized()
    nrm = Vector(nrm)
    nrm = (nrm - d * nrm.dot(d)).normalized()
    side = d.cross(nrm).normalized()
    ob = sphere((0, 0, 0), (Wd / 2, L / 2, T / 2), m, seg, ring)

    def f(v):
        u = (v.y + L / 2) / L  # 0 at base .. 1 at tip
        return Vector((v.x * (fan + (1 - fan) * u), v.y + L / 2, v.z))
    F.deform(ob, f)
    M = Matrix((side, d, nrm)).transposed().to_4x4()
    ob.data.transform(Matrix.Translation(Vector(base)) @ M)
    ob.data.update()
    return ob


# ================================================================ bites
def bite_cutter(center, R, axis=(0, 0, 1), depth=0.6, teeth=5, tooth=0.12, m='crumb', seg=40, phase=0.0):
    """Scalloped round cutter prism (cartoon bite): bumps out = scallops in the food, cusps = points."""
    bm = bmesh.new()
    pts = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        r = R * (1 + tooth * abs(math.sin(teeth * (a + phase))))
        pts.append((math.cos(a) * r, math.sin(a) * r))
    A = [bm.verts.new((x, y, -depth / 2)) for x, y in pts]
    B = [bm.verts.new((x, y, depth / 2)) for x, y in pts]
    bm.faces.new(list(reversed(A)))
    bm.faces.new(B)
    for i in range(seg):
        bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = F.from_bm(bm, 'cutter', m, True)
    axis_to(ob, center, axis)
    return ob


def _overlap(a, b):
    (amn, amx), (bmn, bmx) = F.bbox(a), F.bbox(b)
    return all(amn[i] <= bmx[i] and bmn[i] <= amx[i] for i in range(3))


def apply_bites(parts, bites, cutmat=None, default_cut=None):
    """Boolean-subtract scalloped bites from each part (exact solver). The new cut faces get
    cutmat[part's first material] (or default_cut, or the part's own material)."""
    cutmat = cutmat or {}
    out = []
    for ob in parts:
        if not bites:
            out.append(ob)
            continue
        m0 = ob.data.materials[0].name if ob.data.materials else 'white'
        cm = cutmat.get(m0, default_cut or m0)
        cutters = [bite_cutter(m=cm, **b) for b in bites]
        hit = [c for c in cutters if _overlap(ob, c)]
        for c in hit:
            mod = ob.modifiers.new('bite', 'BOOLEAN')
            mod.operation = 'DIFFERENCE'
            try:
                mod.solver = 'EXACT'
            except Exception:
                pass
            mod.object = c
            try:
                mod.material_mode = 'TRANSFER'
            except Exception:
                pass
        if hit:
            F.apply_mods(ob)
            F.sharp(ob, 48)
        for c in cutters:
            me = c.data
            bpy.data.objects.remove(c, do_unlink=True)
            bpy.data.meshes.remove(me)
        if len(ob.data.polygons) == 0:
            me = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            bpy.data.meshes.remove(me)
            continue
        out.append(ob)
    return out


# ================================================================ export / registry
ITEMS = {}


def godot_aabb(ob):
    mn, mx = F.bbox(ob)
    return [round(mn.x, 4), round(mn.z, 4), round(-mx.y, 4)], [round(mx.x, 4), round(mx.z, 4), round(-mn.y, 4)]


def finish(parts, stem, kind, grip_pt, grip, hold, extra=None):
    """Join parts, move origin to grip_pt (Blender coords), export GLB, record metadata."""
    parts = [p for p in parts if p is not None]
    ob = F.join(parts, stem)
    F.set_pivot(ob, grip_pt)
    path = os.path.join(OUT_DIR, stem + '.glb')
    F.export_glb(ob, path)
    gmn, gmx = godot_aabb(ob)
    size = [round(gmx[i] - gmn[i], 3) for i in range(3)]
    t = F.tris(ob)
    mats = [m.name for m in ob.data.materials]
    rec = {'file': stem + '.glb', 'kind': kind, 'size': size, 'grip': grip, 'hold_hint': hold,
           'tris': t, 'aabb_min': gmn, 'aabb_max': gmx, 'materials': mats}
    if extra:
        rec.update(extra)
    ITEMS[stem] = rec
    flag = '  !!! OVER %d' % LIMIT if t > LIMIT else ''
    print('[items] %-22s tris=%5d size=(%.3f, %.3f, %.3f) godot%s' % (stem, t, *size, flag))
    me = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me)
    return rec


def write_json():
    p = os.path.join(OUT_DIR, 'items.json')
    data = {}
    if os.path.exists(p):
        try:
            data = json.load(open(p))
        except Exception:
            data = {}
    items = data.get('items', {})
    items.update(ITEMS)
    order = {'tool': 0, 'food': 1, 'fish': 2}
    items = dict(sorted(items.items(), key=lambda kv: (order.get(kv[1]['kind'], 9), kv[0])))
    data = {
        '_conventions': {
            'axes': 'Godot: +Y up, -Z forward (front / working side / bite side faces -Z unless bite_dir says otherwise), metres',
            'origin': 'origin = the point the hand grips; attach the item root to the hand bone at the grip and rotate only',
            'long_tools': 'handle along +Y, working end at the top (+Y), blade / scoop / reel faces -Z',
            'fish': 'held by the tail end (origin at the narrow tail base), body points +Y (head up), flanks face +-Z',
            'food_stages': '<name>.glb (whole) -> <name>_bite1.glb -> <name>_bite2.glb, same origin and orientation',
            'character_note': 'character parts face +Z in Godot; rotate items 180 deg about Y if the hand faces +Z',
            'emissive': "no item uses the 'bulb' material",
        },
        'items': items,
    }
    with open(p, 'w') as fh:
        json.dump(data, fh, indent=1)
    print('[items] wrote', p, len(items), 'items')
