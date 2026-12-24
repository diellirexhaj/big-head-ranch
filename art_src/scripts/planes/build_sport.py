"""Big Head Ranch - the sport plane ("Firefly Sport": our own design, a small quick low-wing two-seater,
seats in tandem under one long bubble canopy, tapered wing, tricycle gear with wheel fairings).

Run headless:
  blender -b -P art_src/scripts/planes/build_sport.py              (build + export + check + renders)
  blender -b -P art_src/scripts/planes/build_sport.py -- norender  (build + export + check)
  blender -b -P art_src/scripts/planes/build_sport.py -- render    (renders only, from the GLB)

Output: assets/models/planes/sport.glb, renders in art_src/renders/planes/sport_*.png.
Named parts as in planelib.py; this plane has no doors but a `canopy` (origin on the top of the windscreen
bow, hinge = local X, + angle = the rear lifts up).
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import planelib as P  # noqa: E402
V = P.V

GLB = os.path.join(P.GLB_DIR, 'sport.glb')
V.PALETTE['paint'] = (0.85, 0.59, 0.17)       # warm golden yellow (the player can repaint this slot)

# ------------------------------------------------------------------ numbers (metres)
ROOT_C, TIP_C = 1.45, 0.85
ROOT_LE, TIP_LE = -0.45, -0.25          # leading edge at the centre line / at the tip station
WING_Z0 = 0.52
INC, DIH = 1.5, 5.0
ROOT_S, TIP_S = 0.40, 3.45              # the rounded tip adds 0.35
HINGE = 0.76
FLAP = (0.50, 1.85)
AIL = (1.93, 3.35)
WHEEL = (1.0, 0.40, 0.19)
WHEEL_R = 0.19
NOSEWHEEL = (0.0, -1.45, 0.16)
NOSEWHEEL_R = 0.16
HUB = (0.0, -1.98, 0.97)
PROP_R = 0.78
SEATS = [(0.0, -0.05, 0.80), (0.0, 0.90, 0.80)]
EYE0 = (0.0, -0.15, 1.59)
WALL = 0.03
N = 12
REG = 'BHR-3'

# fuselage stations: y, belly z, half width, sill z, canopy/roof corner z, top z, half widths at corner / shoulder
ST = [
    dict(y=-1.05, zb=0.52, hw=0.40, zs=1.16, zc=1.30, zr=1.35, hwc=0.34, hwr=0.20),   # 0 firewall
    dict(y=-0.72, zb=0.50, hw=0.43, zs=1.20, zc=1.33, zr=1.38, hwc=0.36, hwr=0.21),   # 1 windscreen base (cockpit front)
    dict(y=-0.22, zb=0.50, hw=0.44, zs=1.22, zc=1.72, zr=1.86, hwc=0.36, hwr=0.20),   # 2 windscreen bow
    dict(y=0.45, zb=0.50, hw=0.44, zs=1.22, zc=1.78, zr=1.93, hwc=0.36, hwr=0.20),    # 3 canopy top
    dict(y=1.15, zb=0.52, hw=0.43, zs=1.22, zc=1.72, zr=1.86, hwc=0.33, hwr=0.18),    # 4
    dict(y=1.75, zb=0.58, hw=0.38, zs=1.22, zc=1.48, zr=1.56, hwc=0.27, hwr=0.14),    # 5 canopy rear (cockpit rear wall)
    dict(y=2.50, zb=0.74, hw=0.25, zs=1.20, zc=1.36, zr=1.40, hwc=0.17, hwr=0.09),
    dict(y=3.20, zb=0.88, hw=0.13, zs=1.18, zc=1.27, zr=1.30, hwc=0.09, hwr=0.045, cb=0.06),
    dict(y=3.75, zb=0.98, hw=0.035, zs=1.16, zc=1.21, zr=1.23, hwc=0.03, hwr=0.015, cb=0.04),  # 8 tail post
]
CAB0, CAB1 = 1, 5
COWL = [
    dict(y=-1.94, zb=0.80, hw=0.20, zs=1.00, zc=1.10, zr=1.14, hwc=0.17, hwr=0.10, cb=0.06),
    dict(y=-1.74, zb=0.66, hw=0.30, zs=1.04, zc=1.20, zr=1.25, hwc=0.26, hwr=0.15, cb=0.08),
    dict(y=-1.05, zb=0.512, hw=0.408, zs=1.16, zc=1.308, zr=1.358, hwc=0.348, hwr=0.205),
]
_IN = [(0, 1), (-0.4, 1), (-1, 0.5), (-1, 0), (-1, -0.5), (-0.4, -1), (0, -1)]


def chord(s):
    return P.lerp(ROOT_C, TIP_C, s / TIP_S)


def le(s):
    """Leading edge in the wing frame (0 at the centre line)."""
    return P.lerp(0.0, TIP_LE - ROOT_LE, s / TIP_S)


def ring_pts(st):
    hw, zb, cb = st['hw'], st['zb'], st.get('cb', 0.10)
    r = [(0, zb), (st.get('hwb', hw * 0.70), zb), (hw, zb + cb), (st.get('hws', hw), st['zs']),
         (st['hwc'], st['zc']), (st['hwr'], st['zr']), (0, st['zr'])]
    full = r + [(-x, z) for x, z in reversed(r[1:6])]
    return [Vector((x, st['y'], z)) for x, z in full]


def inset(ring, w, dy=0.0):
    out = []
    for k, p in enumerate(ring):
        if k <= 6:
            dx, dz = _IN[k]
            sx = 1
        else:
            dx, dz = _IN[12 - k]
            sx = -1
        out.append(Vector((p.x + sx * dx * w, p.y + dy, p.z + dz * w)))
    return out


def cell_kind(j, i):
    """Skin between station j and j+1, segment i (0 belly .. 6 top, mirrored)."""
    if CAB0 <= j < CAB1 and 3 <= i <= 8:
        return 'glass' if j == CAB0 else 'canopy'
    return 'solid'


O = [ring_pts(st) for st in ST]
I = {j: inset(O[j], WALL, WALL if j == CAB0 else (-WALL if j == CAB1 else 0.0)) for j in range(CAB0, CAB1 + 1)}
G = {j: [(O[j][i] + I[j][i]) / 2 for i in range(N)] for j in I}


def build_hull():
    bm = bmesh.new()
    vo = [[bm.verts.new(p) for p in ring] for ring in O]
    vi = {j: [bm.verts.new(p) for p in I[j]] for j in I}

    def quad(a, b, c, d, mi):
        f = bm.faces.new((a, b, c, d))
        f.material_index = mi

    for j in range(len(ST) - 1):
        cab = CAB0 <= j < CAB1
        for i in range(N):
            i2 = (i + 1) % N
            if cell_kind(j, i) == 'solid':
                quad(vo[j][i], vo[j][i2], vo[j + 1][i2], vo[j + 1][i], 0)
                if cab:
                    quad(vi[j][i], vi[j + 1][i], vi[j + 1][i2], vi[j][i2], 1)
                continue
            # an opening: rim strips to every solid neighbour
            if cell_kind(j, (i - 1) % N) == 'solid':
                quad(vo[j][i], vo[j + 1][i], vi[j + 1][i], vi[j][i], 2)
            if cell_kind(j, i2) == 'solid':
                quad(vo[j][i2], vo[j + 1][i2], vi[j + 1][i2], vi[j][i2], 2)
            if j - 1 >= 0 and cell_kind(j - 1, i) == 'solid':
                quad(vo[j][i], vo[j][i2], vi[j][i2], vi[j][i], 2)
            if j + 1 < len(ST) - 1 and cell_kind(j + 1, i) == 'solid':
                quad(vo[j + 1][i], vo[j + 1][i2], vi[j + 1][i2], vi[j + 1][i], 2)
    bm.faces.new(vo[0]).material_index = 0
    bm.faces.new(list(reversed(vo[-1]))).material_index = 0
    bm.faces.new(list(reversed(vi[CAB0]))).material_index = 1
    bm.faces.new(vi[CAB1]).material_index = 1
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    for fc in bm.faces:
        c = fc.calc_center_median()
        if fc.material_index == 0 and abs(c.x) < 0.2 and c.z < 0.80 and 1.8 < c.y < 2.5:
            if fc.normal.z > 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
            break
    return P.obj_from_bm(bm, 'hull', ['paint', 'floor', 'dark'], True, 28)


def glass_quad(bm, pts, out_hint, mi=0):
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    f.material_index = mi
    f.normal_update()
    if f.normal.dot(out_hint) < 0:
        f.normal_flip()
    return f


def out_dir(p):
    return Vector((p.x, 0.0, max(p.z - 1.25, 0.0) * 1.3 + 0.05)).normalized()


def glass_rows(bm, j0, j1, mi=0):
    for j in range(j0, j1):
        for i in range(3, 9):
            i2 = i + 1
            pts = [G[j][i], G[j][i2], G[j + 1][i2], G[j + 1][i]]
            c = sum(pts, Vector()) / 4
            hint = out_dir(c)
            if j == CAB0:
                hint = (hint + Vector((0, -0.8, 0.3))).normalized()
            glass_quad(bm, pts, hint, mi)


def band_z(y):
    k = max(0.0, (y - 1.2) / 2.55)
    k2 = max(0.0, (-1.05 - y) / 0.9)
    zc = 0.95 + k * 0.14
    hh = 0.045 - k * 0.035 - k2 * 0.028
    return zc - hh, zc + hh


def side_x(ring, lo_i, hi_i, z):
    a, b = ring[lo_i], ring[hi_i]
    t = min(max((z - a.z) / max(b.z - a.z, 1e-6), 0.0), 1.0)
    return a.x + (b.x - a.x) * t


def band_quads(bm, rings, j0, j1, lo_i, hi_i, sx, off=0.006):
    for j in range(j0, j1):
        pts = []
        for jj, top in ((j, 0), (j + 1, 0), (j + 1, 1), (j, 1)):
            y = rings[jj][0].y
            z = band_z(y)[top]
            pts.append(Vector((side_x(rings[jj], lo_i, hi_i, z) + sx * off, y, z)))
        f = bm.faces.new([bm.verts.new(p) for p in pts])
        f.normal_update()
        if f.normal.x * sx < 0:
            f.normal_flip()


# ------------------------------------------------------------------ tapered wing
def wpt(side, s, c, t):
    """Wing frame point at span s, chord fraction c, thickness fraction t."""
    ch = chord(s)
    return Vector((side * s, le(s) + c * ch, t * ch))


def taper_prism(poly, s0, s1, M, side, m='paint', name='wingpart', hinge_ct=None):
    """Closed prism of a section polygon between two span stations of the tapered wing. With hinge_ct =
    (c, t) the part becomes its own object: origin at mid hinge, local X along the hinge line."""
    bm = bmesh.new()
    L = Matrix.Identity(4)
    if hinge_ct is not None:
        h0 = wpt(side, s0, hinge_ct[0], hinge_ct[1])
        h1 = wpt(side, s1, hinge_ct[0], hinge_ct[1])
        x = ((h1 - h0) * side).normalized()
        z = Vector((0, 0, 1))
        z = (z - x * z.dot(x)).normalized()
        y = z.cross(x).normalized()
        o = (h0 + h1) / 2
        L = Matrix(((x.x, y.x, z.x, o.x), (x.y, y.y, z.y, o.y), (x.z, y.z, z.z, o.z), (0, 0, 0, 1)))
    Li = L.inverted()
    A = [bm.verts.new(Li @ wpt(side, s0, c, t)) for c, t in poly]
    B = [bm.verts.new(Li @ wpt(side, s1, c, t)) for c, t in poly]
    n = len(poly)
    for i in range(n):
        bm.faces.new((A[i], A[(i + 1) % n], B[(i + 1) % n], B[i]))
    bm.faces.new(A)
    bm.faces.new(list(reversed(B)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if hinge_ct is None:
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
        return P.obj_from_bm(bm, name, m, True, 32)
    ob = P.obj_from_bm(bm, name, m, True, 32)
    ob.matrix_world = M @ L
    return ob


def taper_tip(M, side, m='trim'):
    poly = P.af_section(0.0, 1.0)
    ch = chord(TIP_S)
    rings = []
    for ds, f in ((0.0, 1.0), (0.11, 0.965), (0.21, 0.87), (0.29, 0.70), (0.35, 0.44)):
        rings.append([M @ Vector((side * (TIP_S + ds), le(TIP_S) + (0.42 + (c - 0.42) * f) * ch,
                                  (0.05 + (t - 0.05) * (0.35 + 0.65 * f)) * ch)) for c, t in poly])
    return P.loft(rings, m, name='tip', angle=32)


def pant(center, r, half_w=0.085):
    """Streamlined wheel fairing: the tyre shows below it."""
    cx, cy, cz = center
    rings = []
    for dy, f in ((-1.75, 0.14), (-1.3, 0.62), (-0.55, 0.96), (0.3, 1.0), (1.3, 0.62), (2.35, 0.10)):
        zc = cz + r * 0.42 - (1.0 - f) * r * 0.10
        rings.append([Vector((cx + math.cos(2 * math.pi * k / 8) * half_w * f, cy + dy * r,
                              zc + math.sin(2 * math.pi * k / 8) * r * 0.86 * f)) for k in range(8)])
    return P.loft(rings, 'paint', name='pant', angle=40)


def build():
    V.reset()
    fixed = []
    moving = []
    HZ = HUB[2]

    # ---------------- fuselage, cowl, cheat line, anti-glare panel
    fixed.append(build_hull())
    CR = [ring_pts(st) for st in COWL]
    for f, y in ((0.90, -1.962), (0.70, -1.985)):
        CR.insert(0, [Vector((p.x * f, y, HZ + (p.z - HZ) * f)) for p in CR[-3]])
    fixed.append(P.loft(CR, 'paint', name='cowl', angle=28))
    bm = bmesh.new()
    for sx, lo_i, hi_i in ((1, 2, 3), (-1, 10, 9)):
        band_quads(bm, CR, 2, 4, lo_i, hi_i, sx)
        band_quads(bm, O, 0, 8, lo_i, hi_i, sx)
    fixed.append(P.obj_from_bm(bm, 'band', 'trim', False))
    bm = bmesh.new()
    up = Vector((0, 0, 0.006))
    for rings, j0, j1 in ((CR, 2, 4), (O, 0, 1)):
        for j in range(j0, j1):
            for i in (5, 6):
                glass_quad(bm, [rings[j][i] + up, rings[j][i + 1] + up, rings[j + 1][i + 1] + up, rings[j + 1][i] + up],
                           Vector((0, 0, 1)))
    fixed.append(P.obj_from_bm(bm, 'antiglare', 'dark', False))
    for sx in (1, -1):
        fixed.append(V.cyl((sx * 0.105, -1.972, HZ + 0.02), 0.045, 0.03, 'dark', seg=10, rot=(90, 0, 0)))
        ea = Vector((sx * 0.20, -1.52, 0.66))
        eb = Vector((sx * 0.21, -1.30, 0.58))
        fixed.append(V.tube([ea, eb], 0.026, 'metal', sides=8))
        fixed.append(V.cyl_between(eb + (ea - eb).normalized() * 0.004, eb + (eb - ea).normalized() * 0.004, 0.019, 'dark', seg=8))
    fixed.append(V.cyl((0, -1.992, HZ), 0.125, 0.03, 'dark', seg=14, rot=(90, 0, 0)))
    fixed.append(V.cyl((0, -1.965, HZ - 0.13), 0.035, 0.03, 'lamp', seg=10, rot=(90, 0, 0)))

    # ---------------- fixed windscreen: glass + frame bow (inside the canopy's own bow)
    bm = bmesh.new()
    glass_rows(bm, CAB0, CAB0 + 1)
    glass = P.obj_from_bm(bm, 'glass', 'glass', False)
    fy = Vector((0, -0.028, 0))
    for i in range(3, 9):
        fixed.append(P.rod(G[2][i] + fy, G[2][i + 1] + fy, 0.021, 'dark', 6))
    for i in (4, 8):
        fixed.append(P.rod(G[1][i], G[2][i] + fy, 0.016, 'dark', 6))

    # ---------------- canopy: glass + frame, hinged on top of the windscreen bow
    cparts = []
    bm = bmesh.new()
    glass_rows(bm, CAB0 + 1, CAB1, 1)
    cparts.append(P.obj_from_bm(bm, 'canopy_glass', ['paint', 'glass'], False))
    for j in (2, 5):
        for i in range(3, 9):
            cparts.append(P.rod(G[j][i], G[j][i + 1], 0.022, 'paint', 6))
    for i in range(3, 9):
        cparts.append(P.rod(G[4][i], G[4][i + 1], 0.013, 'paint', 5))
    for j in range(2, 5):
        for i in (3, 9):
            cparts.append(P.rod(G[j][i], G[j + 1][i], 0.022, 'paint', 6))
    cparts.append(V.box((0.455, 0.9, 1.25), (0.02, 0.10, 0.03), 'trim', bevel=0.005))      # handle
    canopy = V.join(cparts, 'canopy')
    P.set_origin(canopy, (0.0, ST[2]['y'], ST[2]['zr'] - 0.015))

    # ---------------- wing (low, tapered, 5 deg dihedral)
    front = P.af_section(0.0, HINGE - 0.008)
    full = P.af_section(0.0, 1.0)
    surf, hinge_ct = P.surface_section(HINGE)
    for side in (1, -1):
        M = P.wing_matrix(side, ROOT_LE, WING_Z0, INC, DIH)
        tag = 'l' if side > 0 else 'r'
        for s0, s1 in ((0.0, FLAP[0] - 0.01), (FLAP[1] + 0.01, AIL[0] - 0.01), (AIL[1] + 0.01, TIP_S)):
            fixed.append(taper_prism(full, s0, s1, M, side))
        for s0, s1 in ((FLAP[0] - 0.01, FLAP[1] + 0.01), (AIL[0] - 0.01, AIL[1] + 0.01)):
            fixed.append(taper_prism(front, s0, s1, M, side))
        fixed.append(taper_tip(M, side))
        for nm, (s0, s1) in (('flap', FLAP), ('aileron', AIL)):
            moving.append(taper_prism(surf, s0, s1, M, side, 'paint', '%s_%s' % (nm, tag), hinge_ct=hinge_ct))
        nav = M @ wpt(side, TIP_S + 0.33, 0.42, 0.05)
        fixed.append(V.ball(tuple(nav), 0.035, 'nav_red' if side > 0 else 'nav_green', seg=8, ring=5))
        cap = M @ wpt(side, 1.0, 0.30, P.af_up(0.30))
        fixed.append(V.cyl(tuple(cap + Vector((0, 0, 0.005))), 0.045, 0.02, 'metal', seg=10))
        # walkway + step behind the wing root
        wk = M @ wpt(side, 0.62, 0.62, P.af_up(0.62))
        fixed.append(V.box(tuple(wk + Vector((0, 0, 0.004))), (0.26, 0.50, 0.008), 'dark', bevel=0.0, rot=(-6, -side * DIH, 0)))
        fixed.append(P.rod((side * 0.36, 1.25, 0.60), (side * 0.50, 1.25, 0.42), 0.012, 'metal', 6))
        fixed.append(V.box((side * 0.54, 1.25, 0.41), (0.14, 0.10, 0.018), 'dark', bevel=0.004))
    ML = P.wing_matrix(1, ROOT_LE, WING_Z0, INC, DIH)
    pt = ML @ wpt(1, 2.6, 0.22, 0.0)
    fixed.append(V.tube([pt + Vector((0, 0, 0.01)), pt + Vector((0, 0, -0.08)), pt + Vector((0, -0.04, -0.10)),
                         pt + Vector((0, -0.26, -0.10))], 0.010, 'metal', sides=6))

    # registration (our own, fictional)
    font = os.path.join(P.ROOT, 'assets', 'fonts', 'fredoka', 'Fredoka-Bold-Static.ttf')
    try:
        def on_wing(u, v):
            s = 3.15 - u
            ch = chord(s)
            cc = 0.70 - v / ch
            return ML @ Vector((s, le(s) + cc * ch, P.af_up(cc) * ch + 0.007))
        fixed.append(P.lettering(REG, font, 0.40, on_wing, 'trim', cuts=1, hint=(0, 0, 1)))
        for sx in (1, -1):
            def on_fin(u, v, sx=sx):
                return Vector((sx * 0.029, (3.22 + u) if sx > 0 else (3.66 - u), 1.62 + v))
            fixed.append(P.lettering(REG, font, 0.11, on_fin, 'trim', cuts=0, hint=(sx, 0, 0)))
    except Exception as e:
        print('[sport] lettering skipped:', e)

    # ---------------- tail
    TZ = 1.20
    EH = 3.60
    half = [(0.0, 2.95), (0.15, 2.97), (1.15, 3.20), (1.25, 3.30)]
    stab = half + [(1.25, EH), (-1.25, EH)] + [(-x, y) for x, y in reversed(half[1:])]
    fixed.append(P.plate(stab, 0.055, Matrix.Translation((0, 0, TZ)), 'paint', 0.013))
    el = [(0.08, EH - 0.02), (1.25, EH - 0.02), (1.27, EH + 0.08), (1.20, EH + 0.28), (0.25, EH + 0.34), (0.10, EH + 0.22)]
    el_parts = []
    for sx in (1, -1):
        pts = [(sx * x, y - EH) for x, y in el]
        if sx < 0:
            pts = list(reversed(pts))
        el_parts.append(P.plate(pts, 0.042, None, 'paint', 0.011))
    el_parts.append(V.cyl((0, -0.012, 0), 0.015, 0.20, 'paint', seg=6, rot=(0, 90, 0)))
    elev = V.join(el_parts, 'elevator')
    V.sharp(elev, 35)
    elev.location = (0, EH, TZ)
    moving.append(elev)
    YZ = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    RHY = 3.75
    fin = [(2.55, 1.36), (3.15, 1.48), (3.42, 1.80), (3.60, 2.06), (3.70, 2.12), (RHY, 2.13), (RHY, 1.24), (3.20, 1.27)]
    fixed.append(P.plate(fin, 0.054, YZ, 'paint', 0.013))
    RH = (0.0, RHY, 1.58)
    rud = [(RHY - 0.02, 2.13), (3.90, 2.15), (4.03, 2.09), (4.10, 1.94), (4.12, 1.60), (4.07, 1.22), (3.96, 1.04),
           (RHY - 0.02, 1.02)]
    rudder = P.plate([(y - RH[1], z - RH[2]) for y, z in rud], 0.044, YZ, 'paint', 0.011, name='rudder')
    rudder.location = RH
    moving.append(rudder)

    # ---------------- landing gear with wheel fairings
    wheels = []
    for sx in (1, -1):
        top = Vector((sx * 0.38, WHEEL[1], 0.56))
        axle = Vector((sx * (WHEEL[0] - 0.02), WHEEL[1], WHEEL[2] + 0.17))
        fixed.append(P.strut(top, axle, 0.15, 0.034, 'paint'))
        fixed.append(pant((sx * WHEEL[0], WHEEL[1], WHEEL[2]), WHEEL_R))
        wheels.append(P.tundra_wheel('wheel-front-left' if sx > 0 else 'wheel-front-right',
                                     (sx * WHEEL[0], WHEEL[1], WHEEL[2]), WHEEL_R, 0.10, rim_r=0.09, seg=10, bolts=0))
    nw = Vector(NOSEWHEEL)
    fixed.append(P.strut(Vector((0, -1.28, 0.62)), Vector((0, nw.y + 0.02, nw.z + 0.16)), 0.10, 0.034, 'paint'))
    fixed.append(pant(tuple(nw), NOSEWHEEL_R, 0.075))
    nwheel = P.tundra_wheel('wheel-nose', (0.0001, nw.y, nw.z), NOSEWHEEL_R, 0.09, rim_r=0.075, seg=10, bolts=0)
    nwheel.location = nw
    wheels.append(nwheel)

    # ---------------- cockpit
    fixed.append(V.box((0, 0.52, 0.705), (0.78, 2.40, 0.03), 'floor', bevel=0.004))      # floor above the wing
    for sx_, sy, sz in SEATS:
        fixed.append(V.box((sx_, sy - 0.03, sz - 0.045), (0.46, 0.46, 0.09), 'seat', bevel=0.03, bseg=2))
        fixed.append(V.box((sx_, sy + 0.265, sz + 0.27), (0.44, 0.08, 0.60), 'seat', bevel=0.03, bseg=2, rot=(-12, 0, 0)))
    PY = -0.655
    PZ = 1.14
    fixed.append(V.box((0, PY, PZ), (0.74, 0.03, 0.36), 'panel', bevel=0.008))
    fixed.append(V.box((0, PY - 0.02, PZ + 0.19), (0.74, 0.12, 0.022), 'dark', bevel=0.006))     # glare shield
    needles = []
    dials = [(0.16, PZ + 0.075, 0.058, 'needle_speed'), (0.0, PZ + 0.075, 0.058, 'needle_alt'),
             (-0.16, PZ + 0.075, 0.058, 'needle_rpm'), (0.16, PZ - 0.07, 0.048, None), (0.0, PZ - 0.07, 0.048, None),
             (-0.16, PZ - 0.07, 0.048, None)]
    angs = [60, -150, 130]
    bm = bmesh.new()
    for k, (x, z, r, nm) in enumerate(dials):
        fixed.append(V.cyl((x, PY + 0.018, z), r, 0.02, 'dark', seg=12, rot=(90, 0, 0)))
        fixed.append(V.cyl((x, PY + 0.020, z), r * 0.82, 0.022, 'dial', seg=12, rot=(90, 0, 0)))
        nd = V.box((0, 0, r * 0.34), (r * 0.11, 0.005, r * 0.74), 'needle', bevel=0.0)
        if nm:
            nd.name = nm
            nd.data.name = nm
            nd.location = (x, PY + 0.0345, z)
            needles.append(nd)
        else:
            nd.data.transform(Matrix.Translation((x, PY + 0.0345, z)) @ Matrix.Rotation(math.radians(angs[k - 3]), 4, 'Y'))
            nd.data.update()
            fixed.append(nd)
        for t in range(8):
            a = 2 * math.pi * t / 8
            d = Vector((math.sin(a), 0, math.cos(a)))
            q = Vector((math.cos(a), 0, -math.sin(a))) * (r * 0.035)
            c = Vector((x, PY + 0.0316, z))
            f = bm.faces.new([bm.verts.new(c + d * r * 0.56 - q), bm.verts.new(c + d * r * 0.56 + q),
                              bm.verts.new(c + d * r * 0.76 + q), bm.verts.new(c + d * r * 0.76 - q)])
            f.normal_update()
            if f.normal.y < 0:
                f.normal_flip()
    fixed.append(P.obj_from_bm(bm, 'ticks', 'dark', False))
    for k in range(5):
        fixed.append(V.box((-0.12 + k * 0.06, PY + 0.02, PZ - 0.15), (0.018, 0.02, 0.026), 'metal', bevel=0.004))
    # throttle on the left wall, pedals
    fixed.append(V.box((0.385, -0.36, 1.02), (0.03, 0.22, 0.05), 'dark', bevel=0.008))
    fixed.append(P.rod((0.37, -0.40, 1.03), (0.36, -0.42, 1.12), 0.008, 'metal', 5))
    fixed.append(V.ball((0.36, -0.42, 1.13), 0.026, 'trim', seg=8, ring=5))
    for dx in (-0.11, 0.11):
        fixed.append(V.box((dx, -0.64, 0.82), (0.09, 0.02, 0.11), 'metal', bevel=0.006, rot=(-20, 0, 0)))
    # the stick
    pv = Vector((0.0, -0.33, 0.72))
    stick = V.join([P.rod(pv, pv + Vector((0, 0.02, 0.36)), 0.013, 'metal', 6),
                    V.cyl(tuple(pv + Vector((0, 0.02, 0.41))), 0.022, 0.11, 'dark', seg=8),
                    V.cyl(tuple(pv + Vector((0, 0, 0.02))), 0.035, 0.04, 'dark', seg=8)], 'yoke')
    V.sharp(stick, 40)
    P.set_origin(stick, pv)

    # ---------------- named parts
    body = V.join(fixed, 'body')
    V.sharp(body, 30)
    prop, disc = P.propeller('prop', HUB, PROP_R, spinner_r=0.125, spinner_len=0.30)
    disc.name = 'prop_disc'
    disc.data.name = 'prop_disc'
    empties = [P.empty('seat_%d' % k, s) for k, s in enumerate(SEATS)]
    empties += [P.empty('eye_0', EYE0), P.empty('exhaust', (-0.21, -1.30, 0.58))]
    objs = [body, glass, canopy, prop, disc, stick] + moving + wheels + needles + empties
    for o in objs:
        if o.type == 'MESH':
            print('[sport] %-18s tris=%d' % (o.name, V.tris(o)))
    print('[sport] total tris=%d' % sum(V.tris(o) for o in objs if o.type == 'MESH'))
    return objs


# ------------------------------------------------------------------ renders
def renders():
    R = P.RENDER_DIR
    c = (0.0, 0.9, 0.9)
    hide = ('prop_disc',)
    res = (960, 640)
    P.render_dir(GLB, os.path.join(R, 'sport_front34.png'), (0.9, -1.25, 0.45), c, 12.0, 50, res=res, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'sport_rear34.png'), (-0.85, 1.2, 0.75), c, 12.5, 50, res=res, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'sport_left.png'), (1.0, 0.0, 0.06), c, 13.0, 50, res=(960, 512), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'sport_top.png'), (0.25, -0.35, 1.0), (0, 0.8, 0.8), 14.0, 50, res=res, hide=hide)
    P.render_look(GLB, os.path.join(R, 'sport_cabin.png'), (2.2, -1.5, 2.1), (0.0, 0.3, 1.1), 45, res=res, hide=hide)
    P.render_look(GLB, os.path.join(R, 'sport_pilot.png'), EYE0, (EYE0[0], EYE0[1] - 2.0, EYE0[2] - 0.55), 18,
                  res=res, hide=hide)

    def pose(objs):
        def rot(name, axis, deg):
            o = objs.get(name)
            if o:
                o.rotation_mode = 'QUATERNION'
                o.rotation_quaternion = o.rotation_quaternion @ Matrix.Rotation(math.radians(deg), 4, axis).to_quaternion()
        rot('aileron_l', 'X', 22)
        rot('aileron_r', 'X', -22)
        rot('flap_l', 'X', -28)
        rot('flap_r', 'X', -28)
        rot('elevator', 'X', 22)
        rot('rudder', 'Z', 24)
        rot('canopy', 'X', 50)
    P.render_dir(GLB, os.path.join(R, 'sport_posed.png'), (0.75, 1.2, 0.6), c, 12.0, 50, res=res, pose=pose)


def main():
    argv = P.args()
    if 'render' not in argv:
        objs = build()
        P.export_glb(objs, GLB)
        P.check_glb(GLB)
    if 'norender' not in argv:
        renders()


main()
