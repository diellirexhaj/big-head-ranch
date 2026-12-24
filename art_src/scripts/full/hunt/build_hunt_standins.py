"""Big Head Ranch - hunt seat: STAND-IN models and icons (the art helpers replace the files at the same paths).
Cloth, string and brown paper only: nothing red, nothing gory.
Everything is written in GODOT axes (X width, Y up, Z length / front) and turned into Blender axes here
(Godot +Z = Blender -Y, Godot +Y = Blender +Z), so the exported Y-up .glb files sit in Godot exactly as written:
origin on the ground in the middle of the footprint (the knife: middle of the grip), real metres.
Run:
  blender -b --factory-startup -P art_src/scripts/full/hunt/build_hunt_standins.py
Outputs assets/models/full/hunt/*.glb, assets/icons/full/*.png (never overwrites an icon that is there),
shots/full/hunt_standins.png (contact sheet), and prints every exported file's box.
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'full', 'hunt')
ICONS = os.path.join(ROOT, 'assets', 'icons', 'full')
SHOTS = os.path.join(ROOT, 'shots', 'full')
TMP = os.path.join(SHOTS, '_hunt_tmp')
for d in (OUT, ICONS, SHOTS, TMP):
    os.makedirs(d, exist_ok=True)

PAL = {
    'cloth': '#e6dcc6', 'twine': '#8a6a44', 'hide_out': '#b08a5e', 'hide_in': '#e2d2b4',
    'fur_out': '#8a8f96', 'fur_in': '#d8d2c6', 'paper': '#b98d5a', 'string': '#e8dcc0', 'stamp': '#3a2a1c',
    'wood': '#a9763f', 'wood_table': '#94683a', 'wood_dark': '#3a2414', 'bone': '#e9dfc8', 'board': '#f3e3bf',
    'cut_board': '#ead9b5', 'straw': '#d9bf6a', 'iron': '#4a4e55', 'pennant': '#c9762f', 'paint': '#efe6d2',
    'grip': '#6b4a2b', 'brass': '#c9a24a', 'steel': '#cfd4d8', 'metal_dark': '#2f3338', 'glow': '#ffd98a',
}
ICON_OF = {'quarter': 'quarter', 'hide_roll': 'hide', 'pelt_roll': 'pelt', 'parcel': 'meat_parcel',
           'parcel_crate': 'parcel_crate', 'antlers': 'antlers', 'knife': 'knife', 'lantern': 'lantern'}

_mats = {}
PARTS = []
DONE = []      # (name, object)
SIZES = {}


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mat(name):
    if name in _mats:
        return _mats[name]
    h = PAL[name].lstrip('#')
    rgb = [_lin(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    b.inputs['Roughness'].default_value = 0.85
    if name in ('steel', 'brass', 'iron', 'metal_dark'):
        b.inputs['Metallic'].default_value = 0.6
        b.inputs['Roughness'].default_value = 0.45
    if name == 'glow':
        b.inputs['Emission Color'].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
        b.inputs['Emission Strength'].default_value = 1.5
    m.diffuse_color = (rgb[0], rgb[1], rgb[2], 1.0)
    _mats[name] = m
    return m


def g2b(v):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


def _obj(bm, m):
    me = bpy.data.meshes.new('part')
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(m))
    ob = bpy.data.objects.new('part', me)
    bpy.context.collection.objects.link(ob)
    PARTS.append(ob)
    return ob


def box(c, s, m, bevel=0.0, yaw=0.0, top_scale=None):
    """c = centre, s = size (Godot x, y, z). yaw = turn around Godot Y. top_scale = (kx, kz) taper of the top."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * s[0], v.co.y * s[2], v.co.z * s[1]))
        if top_scale and v.co.z > 0:
            v.co.x *= top_scale[0]
            v.co.y *= top_scale[1]
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES', profile=0.5)
    if yaw:
        bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(yaw, 3, 'Z'))
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=g2b(c))
    return _obj(bm, m)


def ball(c, r, m, seg=10, rings=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * r[0], v.co.y * r[2], v.co.z * r[1]))
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=g2b(c))
    return _obj(bm, m)


def cyl(c, r, length, axis, m, seg=14, r2=None, squash=None):
    """A cylinder (or cone when r2 is given) whose axis runs along Godot 'x', 'y' or 'z'.
    squash = (a, b): scales the two cross axes (an oval)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=length)
    if squash:
        for v in bm.verts:
            v.co.x *= squash[0]
            v.co.y *= squash[1]
    if axis == 'x':
        bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'))
    elif axis == 'z':
        bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'X'))
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=g2b(c))
    return _obj(bm, m)


def torus(c, R, r, axis, m, seg=14, mseg=5, arc=(0.0, 2 * math.pi)):
    """A ring around Godot axis 'x', 'y' or 'z'. arc = (from, to) angle for a part of a ring (a handle)."""
    bm = bmesh.new()
    full = abs((arc[1] - arc[0]) - 2 * math.pi) < 1e-4
    n = seg if full else seg + 1
    rows = []
    for i in range(n):
        a = arc[0] + (arc[1] - arc[0]) * i / (seg if not full else seg)
        row = []
        for j in range(mseg):
            b = 2 * math.pi * j / mseg
            rr = R + r * math.cos(b)
            # ring in the plane across the axis; u, v = the two other Godot axes
            u, v, w = rr * math.cos(a), rr * math.sin(a), r * math.sin(b)
            if axis == 'x':
                p = (w, v, u)      # ring in the Y-Z plane
            elif axis == 'y':
                p = (u, w, v)      # ring in the X-Z plane
            else:
                p = (u, v, w)      # ring in the X-Y plane
            row.append(bm.verts.new(g2b((c[0] + p[0], c[1] + p[1], c[2] + p[2]))))
        rows.append(row)
    cnt = n if full else n - 1
    for i in range(cnt):
        a_, b_ = rows[i], rows[(i + 1) % n]
        for j in range(mseg):
            bm.faces.new((a_[j], a_[(j + 1) % mseg], b_[(j + 1) % mseg], b_[j]))
    if not full:
        bm.faces.new(rows[0])
        bm.faces.new(list(reversed(rows[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return _obj(bm, m)


def tube(pts, radii, m, seg=6):
    """A bent tube through Godot points (antler beams and tines)."""
    bm = bmesh.new()
    P = [g2b(p) for p in pts]
    rows = []
    up = Vector((0, 0, 1))
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        side = t.cross(up)
        if side.length < 1e-3:
            side = t.cross(Vector((1, 0, 0)))
        side.normalize()
        up2 = side.cross(t).normalized()
        row = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            row.append(bm.verts.new(p + (side * math.cos(a) + up2 * math.sin(a)) * radii[i]))
        rows.append(row)
    for i in range(len(rows) - 1):
        for j in range(seg):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % seg], rows[i + 1][(j + 1) % seg], rows[i + 1][j]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return _obj(bm, m)


def prism(profile_zy, x0, x1, m):
    """A flat shape drawn in the Godot Z-Y plane (points (z, y)), given thickness from x0 to x1."""
    bm = bmesh.new()
    a = [bm.verts.new(g2b((x0, y, z))) for (z, y) in profile_zy]
    b = [bm.verts.new(g2b((x1, y, z))) for (z, y) in profile_zy]
    n = len(a)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return _obj(bm, m)


def prism_xy(profile_xy, z0, z1, m):
    """A flat shape drawn in the Godot X-Y plane (points (x, y)), given thickness from z0 to z1."""
    bm = bmesh.new()
    a = [bm.verts.new(g2b((x, y, z0))) for (x, y) in profile_xy]
    b = [bm.verts.new(g2b((x, y, z1))) for (x, y) in profile_xy]
    n = len(a)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return _obj(bm, m)


def shift(dx, dy, dz):
    """Move everything built so far for this model (Godot axes): to centre a footprint on the origin."""
    d = g2b((dx, dy, dz))
    for o in PARTS:
        for v in o.data.vertices:
            v.co += d


# ------------------------------------------------------------------ a soft bundle lying on the ground
def _section(hw, hh, n, k=1.0, e=2.5):
    """Cross-section of a bundle resting on the ground (bottom at y = 0): a soft rounded box. Points (x, y)."""
    out = []
    for j in range(n):
        a = 2 * math.pi * j / n
        cx, sy = math.cos(a), math.sin(a)
        x = hw * k * math.copysign(abs(cx) ** (2.0 / e), cx)
        y = hh + hh * k * math.copysign(abs(sy) ** (2.0 / e), sy)
        out.append((x, y))
    return out


def bundle(length, width, height, shape, m, ties, tie_m='twine', n=12, rows=11, tie_w=0.022, knot=True):
    """A cloth bundle along Godot Z, lying on the ground. shape(t) -> 0..1 thickness along it (t = 0 tail end,
    1 = head end at +Z). ties = list of t where a string goes round (the string follows the same section,
    so it never floats off the cloth)."""
    bm = bmesh.new()
    rings = []
    for i in range(rows):
        t = i / (rows - 1)
        s = shape(t)
        z = -length / 2 + length * t
        rings.append([bm.verts.new(g2b((x, y, z))) for (x, y) in _section(width / 2 * s, height / 2 * s, n)])
    for i in range(rows - 1):
        for j in range(n):
            bm.faces.new((rings[i][j], rings[i][(j + 1) % n], rings[i + 1][(j + 1) % n], rings[i + 1][j]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _obj(bm, m)
    for t in ties:
        s = shape(t)
        z = -length / 2 + length * t
        hw, hh = width / 2 * s, height / 2 * s
        bm = bmesh.new()
        loops = []
        for (dz, k) in ((-tie_w / 2, 0.97), (-tie_w / 2, 1.07), (tie_w / 2, 1.07), (tie_w / 2, 0.97)):
            # the string lies ON the ground too: keep its lowest points at y >= 0
            loops.append([bm.verts.new(g2b((x, max(y, 0.0), z + dz))) for (x, y) in _section(hw, hh, n, k)])
        for a in range(3):
            for j in range(n):
                bm.faces.new((loops[a][j], loops[a][(j + 1) % n], loops[a + 1][(j + 1) % n], loops[a + 1][j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        _obj(bm, tie_m)
        if knot:
            top = hh * 2 * 1.035
            ball((0.0, top + 0.004, z), (0.022, 0.014, 0.022), tie_m, 8, 5)
            box((0.03, top + 0.004, z + 0.012), (0.05, 0.008, 0.012), tie_m, 0.0, 0.5)
            box((-0.03, top + 0.004, z - 0.012), (0.05, 0.008, 0.012), tie_m, 0.0, 0.5)


def wrap_shape(t):
    # rounded ends, a little thicker towards the head end (+Z)
    return max(math.sin(math.pi * (0.07 + 0.86 * t)), 0.0) ** 0.42 * (0.84 + 0.16 * t)


def quarter_shape(t):
    return max(math.sin(math.pi * (0.08 + 0.84 * t)), 0.0) ** 0.5 * (0.62 + 0.38 * t)


# ------------------------------------------------------------------ the models
def build_wrap(length, width, height, n_ties):
    ts = [0.16 + 0.68 * i / (n_ties - 1) for i in range(n_ties)]
    # the real top of the shape is a little under `height` (the profile never reaches 1.0 at the thin end)
    bundle(length, width, height, wrap_shape, 'cloth', ts)
    # the cloth's folded-over end at the head end: a small tucked flap
    s = wrap_shape(0.93)
    box((0.0, height * s * 0.5, length / 2 - length * 0.045), (width * s * 0.5, height * s * 0.42, 0.03), 'cloth', 0.008)


def build_quarter():
    L = 0.54
    bundle(L, 0.3, 0.26, quarter_shape, 'cloth', [0.3, 0.68], tie_w=0.018)
    # a short loop of twine to carry it by, at the thick end
    s = quarter_shape(0.97)
    torus((0.0, 0.26 * s * 0.5 + 0.02, L / 2 + 0.012), 0.04, 0.008, 'x', 'twine', 10, 4)
    shift(0, 0, -0.03)      # bundle + loop = 0.6 long, centred on the origin


def build_roll(length, out_m, in_m):
    r = 0.11
    cy = r + 0.016          # the roll rests on its two twine ties
    cyl((0, cy, 0), r, length, 'x', out_m, 16)
    for sgn in (-1, 1):
        x = sgn * length / 2
        cyl((x + sgn * 0.001, cy, 0), r * 0.86, 0.004, 'x', in_m, 16)
        cyl((x + sgn * 0.002, cy, 0), r * 0.62, 0.004, 'x', out_m, 14)
        cyl((x + sgn * 0.003, cy, 0), r * 0.42, 0.004, 'x', in_m, 12)
        cyl((x + sgn * 0.004, cy, 0), r * 0.18, 0.004, 'x', out_m, 8)
    # the loose edge of the hide along the roll
    box((0, cy + r * 0.72, r * 0.62), (length * 0.98, 0.014, 0.05), out_m, 0.004)
    for x in (-length * 0.29, length * 0.29):
        torus((x, cy, 0), r + 0.006, 0.01, 'x', 'twine', 16, 4)
        ball((x, cy + r + 0.014, 0), (0.018, 0.012, 0.018), 'twine', 8, 5)


def parcel_at(c, s, stamp=True, yaw=0.0):
    """A brown paper parcel: c = bottom centre, s = size."""
    cy = c[1] + s[1] / 2
    box((c[0], cy, c[2]), s, 'paper', min(s) * 0.12, yaw)
    box((c[0], cy + 0.0015, c[2]), (0.012, s[1] + 0.003, s[2] + 0.005), 'string', 0.0, yaw)
    box((c[0], cy + 0.0015, c[2]), (s[0] + 0.005, s[1] + 0.003, 0.012), 'string', 0.0, yaw)
    ball((c[0], c[1] + s[1] + 0.006, c[2]), (0.014, 0.008, 0.014), 'string', 8, 4)
    if stamp:
        cyl((c[0] + s[0] * 0.27, c[1] + s[1] + 0.001, c[2] + s[2] * 0.24), 0.02, 0.004, 'y', 'stamp', 10)


def build_parcel():
    parcel_at((0, 0, 0), (0.24, 0.10, 0.16))


def build_parcel_crate():
    W, H, D = 0.5, 0.28, 0.38
    box((0, 0.01, 0), (W, 0.02, D), 'wood')
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((sx * (W / 2 - 0.016), H / 2, sz * (D / 2 - 0.016)), (0.032, H, 0.032), 'wood', 0.004)
    for y in (0.065, 0.15, 0.235):
        for sz in (-1, 1):
            box((0, y, sz * (D / 2 - 0.007)), (W, 0.06, 0.014), 'wood', 0.003)
        for sx in (-1, 1):
            box((sx * (W / 2 - 0.007), y, 0), (0.014, 0.06, D), 'wood', 0.003)
    # what is under the top row: more parcels, seen through the slats as brown paper
    box((0, 0.115, 0), (W - 0.05, 0.19, D - 0.05), 'paper')
    for ix in (-1, 0, 1):
        for sz in (-1, 1):
            parcel_at((ix * 0.148, 0.21, sz * 0.082), (0.135, 0.095, 0.15))


def antler(sx, base, k, m='bone'):
    """One antler: a beam that sweeps out and up with three tines. base = Godot point; k = size."""
    def P(x, y, z):
        return (base[0] + sx * x * k, base[1] + y * k, base[2] + z * k)
    beam = [P(0.02, 0.0, 0.0), P(0.07, 0.07, -0.03), P(0.16, 0.14, -0.04), P(0.22, 0.23, 0.0), P(0.235, 0.32, 0.06)]
    tube(beam, [0.022 * k, 0.02 * k, 0.017 * k, 0.013 * k, 0.006 * k], m)
    tube([P(0.05, 0.05, -0.02), P(0.06, 0.11, 0.07), P(0.055, 0.17, 0.13)], [0.014 * k, 0.011 * k, 0.005 * k], m, 5)
    tube([P(0.15, 0.13, -0.04), P(0.15, 0.21, 0.04), P(0.14, 0.28, 0.1)], [0.013 * k, 0.01 * k, 0.005 * k], m, 5)
    tube([P(0.21, 0.21, -0.01), P(0.25, 0.25, -0.07), P(0.265, 0.3, -0.1)], [0.011 * k, 0.009 * k, 0.004 * k], m, 5)


def build_antlers():
    cyl((0, 0.015, 0.02), 0.1, 0.03, 'y', 'wood', 14, squash=(1.35, 0.95))
    ball((0, 0.035, 0.02), (0.07, 0.03, 0.05), 'bone', 10, 5)
    for sx in (-1, 1):
        antler(sx, (sx * 0.02, 0.03, 0.02), 1.0)
    shift(0, 0, -0.035)     # footprint centred on the origin


def build_butcher_table():
    top_y = 0.9
    box((0, top_y - 0.04, 0), (1.8, 0.08, 0.9), 'wood_table', 0.012)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((sx * 0.8, (top_y - 0.08) / 2, sz * 0.36), (0.1, top_y - 0.08, 0.1), 'wood_table', 0.01)
        box((sx * 0.8, 0.76, 0), (0.05, 0.1, 0.62), 'wood_table')
    for sz in (-1, 1):
        box((0, 0.76, sz * 0.36), (1.5, 0.1, 0.05), 'wood_table')
    box((0, 0.25, 0), (1.62, 0.04, 0.74), 'wood_table', 0.006)
    # the clean cutting board in the middle: the meat goes here
    box((0.1, top_y + 0.015, 0), (1.0, 0.03, 0.6), 'cut_board', 0.008)
    # left end: brown paper on a holder, a spool of twine
    px, pz = -0.72, -0.14
    for dz in (-0.2, 0.2):
        box((px, top_y + 0.085, pz + dz), (0.07, 0.17, 0.022), 'wood_dark', 0.004)
    cyl((px, top_y + 0.115, pz), 0.012, 0.44, 'z', 'wood_dark', 8)
    cyl((px, top_y + 0.115, pz), 0.068, 0.34, 'z', 'paper', 14)
    box((px + 0.1, top_y + 0.004, pz), (0.2, 0.006, 0.33), 'paper')       # a sheet pulled out, ready
    sx_, sz_ = -0.74, 0.3
    cyl((sx_, top_y + 0.006, sz_), 0.062, 0.012, 'y', 'wood_dark', 12)
    cyl((sx_, top_y + 0.052, sz_), 0.048, 0.08, 'y', 'twine', 12)
    cyl((sx_, top_y + 0.098, sz_), 0.062, 0.012, 'y', 'wood_dark', 12)


def build_butcher_post():
    W, D = 2.6, 1.8
    for sz in (-1, 1):
        box((0, 0.07, sz * (D / 2 - 0.03)), (W, 0.14, 0.06), 'wood', 0.008)
    for sx in (-1, 1):
        box((sx * (W / 2 - 0.03), 0.07, 0), (0.06, 0.14, D - 0.12), 'wood', 0.008)
    # straw: a low bed with a slightly uneven top
    bm = bmesh.new()
    nx, nz = 11, 8
    sw, sd = W - 0.12, D - 0.12
    top = []
    for i in range(nx):
        row = []
        for j in range(nz):
            x = -sw / 2 + sw * i / (nx - 1)
            z = -sd / 2 + sd * j / (nz - 1)
            edge = i in (0, nx - 1) or j in (0, nz - 1)
            y = 0.085 if edge else 0.1 + 0.018 * math.sin(i * 2.3 + j * 1.7) * math.cos(i * 0.9 - j * 2.1)
            row.append(bm.verts.new(g2b((x, y, z))))
        top.append(row)
    for i in range(nx - 1):
        for j in range(nz - 1):
            bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    _obj(bm, 'straw')
    box((0, 0.045, 0), (sw, 0.09, sd), 'straw')
    # the post with its iron ring, at the -Z edge
    pz = -(D / 2 - 0.08)
    box((0, 0.75, pz), (0.16, 1.5, 0.16), 'wood_dark', 0.02)
    torus((0, 1.2, pz + 0.08 + 0.014), 0.07, 0.013, 'z', 'iron', 14, 5)
    box((0, 1.275, pz + 0.08 + 0.008), (0.05, 0.035, 0.03), 'iron', 0.004)


def build_sign(topper):
    cy = 1.6
    for sx in (-1, 1):
        box((sx * 0.6, 1.13, -0.07), (0.1, 2.26, 0.1), 'wood', 0.012)
    box((0, cy, 0), (1.5, 1.0, 0.05), 'board', 0.006)
    for sy in (-1, 1):
        box((0, cy + sy * 0.465, 0.004), (1.5, 0.07, 0.07), 'wood_dark', 0.008)
    for sx in (-1, 1):
        box((sx * 0.715, cy, 0.004), (0.07, 1.0, 0.07), 'wood_dark', 0.008)
    top = cy + 0.5
    if topper == 'paw':
        # a round top piece with a carved paw print: one pad and four toes
        cyl((0, top + 0.2, 0), 0.23, 0.04, 'z', 'board', 18)
        torus((0, top + 0.2, 0), 0.23, 0.016, 'z', 'wood_dark', 18, 4)
        cyl((0, top + 0.13, 0.012), 0.1, 0.04, 'z', 'wood_dark', 12, squash=(1.2, 0.85))
        for (x, y, r) in ((-0.135, 0.235, 0.045), (-0.048, 0.31, 0.048), (0.048, 0.31, 0.048), (0.135, 0.235, 0.045)):
            cyl((x, top + y, 0.012), r, 0.04, 'z', 'wood_dark', 10, squash=(0.85, 1.15))
    else:
        box((0, top + 0.03, 0), (0.22, 0.06, 0.07), 'wood_dark', 0.01)
        ball((0, top + 0.07, 0), (0.06, 0.035, 0.04), 'bone', 10, 5)
        for sx in (-1, 1):
            antler(sx, (sx * 0.02, top + 0.06, 0.0), 1.15)


def build_edge_post():
    box((0, 0.55, 0), (0.09, 1.1, 0.09), 'wood', 0.012, top_scale=(0.6, 0.6))
    box((0, 0.8, 0), (0.096, 0.08, 0.096), 'paint')
    prism_xy([(0.04, 1.03), (0.04, 0.89), (0.325, 0.96)], -0.006, 0.006, 'pennant')
    box((0.047, 0.96, 0), (0.014, 0.16, 0.02), 'wood_dark')


def build_knife():
    # origin = the middle of the grip; blade towards +Z, cutting edge down
    box((0, 0, 0), (0.022, 0.03, 0.108), 'grip', 0.007)
    ball((0, 0, -0.056), (0.012, 0.016, 0.008), 'brass', 8, 5)
    box((0, -0.002, 0.059), (0.026, 0.05, 0.01), 'brass', 0.003)
    prism([(0.064, 0.012), (0.165, 0.012), (0.202, 0.003), (0.185, -0.007), (0.15, -0.0135), (0.064, -0.014)],
          -0.0018, 0.0018, 'steel')


def build_lantern():
    cyl((0, 0.02, 0), 0.08, 0.04, 'y', 'metal_dark', 12)
    cyl((0, 0.048, 0), 0.062, 0.016, 'y', 'metal_dark', 12)
    ball((0, 0.128, 0), (0.056, 0.078, 0.056), 'glow', 10, 6)
    cyl((0, 0.224, 0), 0.076, 0.048, 'y', 'metal_dark', 12, r2=0.032)
    cyl((0, 0.259, 0), 0.03, 0.022, 'y', 'metal_dark', 10)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        box((0.068 * math.cos(a), 0.125, 0.068 * math.sin(a)), (0.008, 0.16, 0.008), 'metal_dark')
    for sx in (-1, 1):
        box((sx * 0.08, 0.232, 0), (0.014, 0.05, 0.012), 'metal_dark')
    torus((0, 0.252, 0), 0.084, 0.0045, 'z', 'metal_dark', 12, 4, arc=(0.0, math.pi))


MODELS = [
    ('wrap_small', lambda: build_wrap(1.05, 0.45, 0.34, 3)),
    ('wrap_medium', lambda: build_wrap(1.5, 0.6, 0.45, 4)),
    ('wrap_large', lambda: build_wrap(2.2, 0.85, 0.62, 5)),
    ('quarter', build_quarter),
    ('hide_roll', lambda: build_roll(0.62, 'hide_out', 'hide_in')),
    ('pelt_roll', lambda: build_roll(0.56, 'fur_out', 'fur_in')),
    ('parcel', build_parcel),
    ('parcel_crate', build_parcel_crate),
    ('antlers', build_antlers),
    ('butcher_table', build_butcher_table),
    ('butcher_post', build_butcher_post),
    ('sign_paw', lambda: build_sign('paw')),
    ('sign_antler', lambda: build_sign('antler')),
    ('edge_post', build_edge_post),
    ('knife', build_knife),
    ('lantern', build_lantern),
]


# ------------------------------------------------------------------ join, export, check
def finish(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in PARTS:
        o.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    PARTS.clear()
    path = os.path.join(OUT, name + '.glb')
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True)
    # read the file back and measure it, in Godot axes
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    bpy.context.view_layer.update()
    for o in new:
        if o.type != 'MESH':
            continue
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            g = Vector((w.x, w.z, -w.y))
            lo = Vector((min(lo.x, g.x), min(lo.y, g.y), min(lo.z, g.z)))
            hi = Vector((max(hi.x, g.x), max(hi.y, g.y), max(hi.z, g.z)))
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    SIZES[name] = (lo, hi)
    sz = hi - lo
    print('[standin] %-14s size x %.3f  y %.3f  z %.3f   box x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f' % (
        name, sz.x, sz.y, sz.z, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
    ob.hide_render = True
    ob.hide_viewport = True
    DONE.append((name, ob))


# ------------------------------------------------------------------ pictures
def setup_render():
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    try:
        sc.view_settings.view_transform = 'Standard'
    except Exception:
        pass
    w = bpy.data.worlds.new('w')
    w.use_nodes = True
    bg = w.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (0.9, 0.92, 1.0, 1.0)
    bg.inputs[1].default_value = 0.75
    sc.world = w
    for (rot, e) in (((math.radians(52), 0, math.radians(35)), 3.2), ((math.radians(60), 0, math.radians(-120)), 1.0)):
        ld = bpy.data.lights.new('sun', 'SUN')
        ld.energy = e
        lo = bpy.data.objects.new('sun', ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cam = bpy.data.objects.new('cam', cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, ob, path, px):
    sc = bpy.context.scene
    ob.hide_render = False
    corners = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    mid = sum(corners, Vector()) / 8.0
    d = Vector((0.85, -1.0, 0.72)).normalized()      # from the front right, a little above (front = Godot +Z)
    cam.matrix_world = Matrix.Translation(mid + d * 20.0) @ d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    ex = max(max(abs((inv @ c).x), abs((inv @ c).y)) for c in corners)
    cam.data.ortho_scale = ex * 2.0 * 1.12
    cam.data.clip_end = 100.0
    sc.render.resolution_x = px
    sc.render.resolution_y = px
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    ob.hide_render = True


def contact_sheet(paths, out, cell, cols):
    import numpy as np
    rows = (len(paths) + cols - 1) // cols
    sheet = np.zeros((rows * cell, cols * cell, 4), dtype=np.float32)
    sheet[:, :, 0], sheet[:, :, 1], sheet[:, :, 2], sheet[:, :, 3] = 0.80, 0.84, 0.88, 1.0
    for i, p in enumerate(paths):
        img = bpy.data.images.load(p)
        a = np.empty(cell * cell * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape((cell, cell, 4))
        r, c = i // cols, i % cols
        y0 = (rows - 1 - r) * cell          # pixel rows run bottom-up
        x0 = c * cell
        dst = sheet[y0:y0 + cell, x0:x0 + cell, :]
        al = a[:, :, 3:4]
        dst[:, :, :3] = dst[:, :, :3] * (1.0 - al) + a[:, :, :3] * al
        bpy.data.images.remove(img)
    for r in range(1, rows):
        sheet[r * cell - 1:r * cell + 1, :, :3] = 0.6
    for c in range(1, cols):
        sheet[:, c * cell - 1:c * cell + 1, :3] = 0.6
    o = bpy.data.images.new('sheet', cols * cell, rows * cell, alpha=True)
    o.pixels.foreach_set(sheet.ravel())
    o.filepath_raw = out
    o.file_format = 'PNG'
    o.save()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, fn in MODELS:
        fn()
        finish(name)
    cam = setup_render()
    for _, ob in DONE:
        ob.hide_viewport = False
    cell = 400
    paths = []
    for name, ob in DONE:
        p = os.path.join(TMP, name + '.png')
        shoot(cam, ob, p, cell)
        paths.append(p)
        if name in ICON_OF:
            ip = os.path.join(ICONS, ICON_OF[name] + '.png')
            if os.path.exists(ip) and not os.environ.get('HUNT_ICONS_REDO'):
                print('[standin] icon kept (already there): ' + ip)
            else:
                shoot(cam, ob, ip, 128)
                print('[standin] icon ' + ip)
    contact_sheet(paths, os.path.join(SHOTS, 'hunt_standins.png'), cell, 4)
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass
    try:
        os.rmdir(TMP)
    except OSError:
        pass
    print('[standin] DONE %d models' % len(DONE))


main()
