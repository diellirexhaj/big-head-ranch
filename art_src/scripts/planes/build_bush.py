"""Big Head Ranch - the bush plane ("Bramble Snowgoose": our own design, a classic high-wing tandem
two-seat taildragger on big soft tyres).

Run headless:
  blender -b -P art_src/scripts/planes/build_bush.py              (build + export + check + renders)
  blender -b -P art_src/scripts/planes/build_bush.py -- norender  (build + export + check)
  blender -b -P art_src/scripts/planes/build_bush.py -- render    (renders only, from the GLB)

Output: assets/models/planes/bush.glb, renders in art_src/renders/planes/bush_*.png.
See planelib.py for the conventions and the list of named parts.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import planelib as P  # noqa: E402
V = P.V

GLB = os.path.join(P.GLB_DIR, 'bush.glb')

# ------------------------------------------------------------------ numbers (metres)
CHORD = 1.6
LE_Y = -0.448            # leading edge; the centre of gravity (y = 0) is at 28 % chord
WING_Z0 = 2.095          # flat bottom of the section at the leading edge, on the centre line
INC = 2.5
DIH = 1.5
ROOT_S = 0.40
TIP_S = 4.90             # the rounded tip adds 0.44
HINGE = 0.76
FLAP = (0.49, 2.29)
AIL = (2.37, 4.79)
STRUT_S = 2.95
WHEEL = (0.95, -0.55, 0.38)
WHEEL_R = 0.38
TAILWHEEL = (0.0, 3.95, 0.995)
TAILWHEEL_R = 0.12
HUB = (0.0, -2.07, 1.25)
PROP_R = 0.95
SEAT0 = (0.0, -0.15, 1.04)
SEAT1 = (0.0, 0.75, 1.02)
EYE0 = (0.0, -0.25, 1.83)
WALL = 0.03
N = 12
REG = 'BHR-1'            # fictional registration

# fuselage stations: y, belly z, half width, sill z, roof-corner z, roof z, half widths at the corner / shoulder
ST = [
    dict(y=-1.15, zb=0.80, hw=0.42, zs=1.36, zc=1.50, zr=1.55, hwc=0.39, hwr=0.25),   # 0 firewall
    dict(y=-0.95, zb=0.74, hw=0.46, zs=1.40, zc=1.51, zr=1.56, hwc=0.43, hwr=0.27),   # 1 windscreen base / door front
    dict(y=-0.45, zb=0.70, hw=0.48, zs=1.40, zc=2.08, zr=2.14, hwc=0.44, hwr=0.27),   # 2 wing leading edge
    dict(y=0.45, zb=0.70, hw=0.48, zs=1.40, zc=2.01, zr=2.07, hwc=0.44, hwr=0.27),    # 3 door rear
    dict(y=1.15, zb=0.76, hw=0.45, zs=1.40, zc=1.97, zr=2.03, hwc=0.40, hwr=0.25),    # 4 wing trailing edge
    dict(y=1.85, zb=0.90, hw=0.38, zs=1.40, zc=1.86, zr=1.94, hwc=0.30, hwr=0.17),    # 5 cabin rear wall
    dict(y=2.75, zb=1.06, hw=0.26, zs=1.42, zc=1.74, zr=1.81, hwc=0.19, hwr=0.10),
    dict(y=3.50, zb=1.19, hw=0.15, zs=1.44, zc=1.66, zr=1.71, hwc=0.10, hwr=0.05, cb=0.06),
    dict(y=4.15, zb=1.30, hw=0.035, zs=1.46, zc=1.60, zr=1.63, hwc=0.03, hwr=0.015, cb=0.04),  # 8 tail post
]
CAB0, CAB1 = 0, 5        # the lined cabin runs between these stations
COWL = [
    dict(y=-1.97, zb=1.00, hw=0.36, zs=1.31, zc=1.45, zr=1.50, hwc=0.315, hwr=0.20, cb=0.08),
    dict(y=-1.75, zb=0.95, hw=0.40, zs=1.34, zc=1.485, zr=1.535, hwc=0.36, hwr=0.23, cb=0.09),
    dict(y=-1.15, zb=0.792, hw=0.428, zs=1.36, zc=1.508, zr=1.558, hwc=0.398, hwr=0.255),
]
_IN = [(0, 1), (-0.4, 1), (-1, 0.5), (-1, 0), (-1, -0.5), (-0.4, -1), (0, -1)]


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
    """What the fuselage skin is between station j and j+1, segment i (0 belly .. 6 roof, mirrored)."""
    if j == 1:
        if 3 <= i <= 8:
            return 'glass'
        if i == 2:
            return 'door_l'
        if i == 9:
            return 'door_r'
    if j == 2:
        if i == 2:
            return 'door_l'
        if i == 9:
            return 'door_r'
        if i == 3:
            return 'win_l'
        if i == 8:
            return 'win_r'
        if i in (5, 6):
            return 'open'
    if j == 3:
        if i in (3, 8):
            return 'glass'
        if i in (5, 6):
            return 'open'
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
            k = cell_kind(j, i)
            if k == 'solid':
                quad(vo[j][i], vo[j][i2], vo[j + 1][i2], vo[j + 1][i], 0)
                if cab:
                    quad(vi[j][i], vi[j + 1][i], vi[j + 1][i2], vi[j][i2], 1)
                continue
            if not cab:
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
    f = bm.faces.new(vo[0])
    f.material_index = 0
    f = bm.faces.new(list(reversed(vo[-1])))
    f.material_index = 0
    f = bm.faces.new(list(reversed(vi[CAB0])))
    f.material_index = 1
    f = bm.faces.new(vi[CAB1])
    f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # make sure "out" really is out: test one belly face
    bm.faces.ensure_lookup_table()
    probe = None
    for fc in bm.faces:
        c = fc.calc_center_median()
        if fc.material_index == 0 and abs(c.x) < 0.25 and c.z < 1.15 and 2.0 < c.y < 2.6:
            probe = fc
            break
    if probe is not None and probe.normal.z > 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return P.obj_from_bm(bm, 'hull', ['paint', 'floor', 'dark'], True, 28)


def glass_quad(bm, pts, out_hint):
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.dot(out_hint) < 0:
        f.normal_flip()
    return f


def out_dir(p):
    return Vector((p.x, 0.0, max(p.z - 1.45, 0.0) * 1.2)).normalized() if (abs(p.x) > 0.02 or p.z > 1.5) else Vector((0, 0, 1))


def build_glass():
    bm = bmesh.new()
    for j in range(CAB0, CAB1):
        for i in range(N):
            if cell_kind(j, i) != 'glass':
                continue
            i2 = (i + 1) % N
            pts = [G[j][i], G[j][i2], G[j + 1][i2], G[j + 1][i]]
            c = sum(pts, Vector()) / 4
            hint = out_dir(c)
            if j == 1 and 4 <= i <= 7:
                hint = Vector((0, -0.7, 0.7))
            glass_quad(bm, pts, hint)
    # skylight between the wing roots, on the top contour of the section
    M0 = P.wing_matrix(1, LE_Y, WING_Z0, INC, 0.0)
    cs = [0.12, 0.28, 0.42, 0.58, 0.68]
    for a, b in zip(cs[:-1], cs[1:]):
        pts = [M0 @ Vector((s, c * CHORD, (P.af_up(c) - 0.004) * CHORD)) for s, c in
               ((-ROOT_S, a), (ROOT_S, a), (ROOT_S, b), (-ROOT_S, b))]
        glass_quad(bm, pts, Vector((0, 0, 1)))
    return P.obj_from_bm(bm, 'glass', 'glass', False)


def band_z(y):
    """Cheat line: level along the nose and cabin, then sweeping up and thinning towards the tail."""
    k = max(0.0, (y - 1.15) / 3.0)
    k2 = max(0.0, (-1.15 - y) / 0.82)
    zc = 1.17 + k * 0.23
    hh = 0.05 - k * 0.038 - k2 * 0.032
    return zc - hh, zc + hh


def side_x(ring, lo_i, hi_i, z):
    a, b = ring[lo_i], ring[hi_i]
    t = min(max((z - a.z) / max(b.z - a.z, 1e-6), 0.0), 1.0)
    return a.x + (b.x - a.x) * t


def band_quads(bm, rings, j0, j1, lo_i, hi_i, sx, off=0.006, mi=0):
    """A ribbon just proud of the fuselage side."""
    for j in range(j0, j1):
        pts = []
        for jj, top in ((j, 0), (j + 1, 0), (j + 1, 1), (j, 1)):
            y = rings[jj][0].y
            z = band_z(y)[top]
            pts.append(Vector((side_x(rings[jj], lo_i, hi_i, z) + sx * off, y, z)))
        vs = [bm.verts.new(p) for p in pts]
        f = bm.faces.new(vs)
        f.material_index = mi
        f.normal_update()
        if f.normal.x * sx < 0:
            f.normal_flip()


def build_door(side):
    """side = +1 left (+X), -1 right. Lower slab + framed window, origin on the front hinge line."""
    seg = 2 if side > 0 else 9          # lower side cell
    win = 3 if side > 0 else 8          # window cell
    lo_i, hi_i = (2, 3) if side > 0 else (10, 9)      # ring indices bottom / sill of the side panel
    top_i = 4 if side > 0 else 8                      # roof-corner index
    bm = bmesh.new()
    vo = {(j, i): bm.verts.new(O[j][i]) for j in (1, 2, 3) for i in (lo_i, hi_i)}
    vi = {(j, i): bm.verts.new(I[j][i]) for j in (1, 2, 3) for i in (lo_i, hi_i)}
    for j in (1, 2):
        f = bm.faces.new((vo[(j, lo_i)], vo[(j, hi_i)], vo[(j + 1, hi_i)], vo[(j + 1, lo_i)]))
        f.material_index = 0
        f = bm.faces.new((vi[(j, lo_i)], vi[(j + 1, lo_i)], vi[(j + 1, hi_i)], vi[(j, hi_i)]))
        f.material_index = 1
        for i in (lo_i, hi_i):          # bottom and top edges
            f = bm.faces.new((vo[(j, i)], vo[(j + 1, i)], vi[(j + 1, i)], vi[(j, i)]))
            f.material_index = 1
    for j in (1, 3):                    # front and rear edges
        f = bm.faces.new((vo[(j, lo_i)], vo[(j, hi_i)], vi[(j, hi_i)], vi[(j, lo_i)]))
        f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    for fc in bm.faces:
        if fc.material_index == 0:
            if fc.normal.x * side < 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
            break
    band_quads(bm, O, 1, 3, lo_i, hi_i, side, mi=3)
    # window glass
    a, b, c, d = G[2][hi_i], G[3][hi_i], G[3][top_i], G[2][top_i]
    gf = glass_quad(bm, [a, b, c, d], Vector((side, 0, 0.2)))
    gf.material_index = 4
    slab = P.obj_from_bm(bm, 'door', ['paint', 'floor', 'dark', 'trim', 'glass'], True, 28)
    parts = [slab]
    # window frame (rides with the door)
    fy = Vector((0, 0.024, 0))
    dz = Vector((0, 0, -0.02))
    parts.append(P.rod(G[2][hi_i] + fy, G[2][top_i] + fy + dz, 0.019, 'paint', 6))
    parts.append(P.rod(G[3][hi_i] - fy, G[3][top_i] - fy + dz, 0.019, 'paint', 6))
    parts.append(P.rod(G[2][top_i] + fy + dz, G[3][top_i] - fy + dz, 0.019, 'paint', 6))
    # handle
    hp = O[2][lo_i].lerp(O[3][lo_i], 0.80)
    parts.append(V.box((hp.x + side * 0.012, hp.y, 1.27), (0.022, 0.11, 0.028), 'trim', bevel=0.006))
    ob = V.join(parts, 'door_l' if side > 0 else 'door_r')
    V.sharp(ob, 30)
    hinge = Vector((O[1][lo_i].x, O[1][lo_i].y, 1.10))
    return P.set_origin(ob, hinge)


def build():
    V.reset()
    fixed = []
    moving = []

    # ---------------- fuselage shell, lining, cowl
    fixed.append(build_hull())
    CR = [ring_pts(st) for st in COWL]
    for f, y in ((0.94, -2.035), (0.80, -2.065)):       # rounded nose bowl
        CR.insert(0, [Vector((p.x * f, y, 1.25 + (p.z - 1.25) * f)) for p in CR[-3]])
    cowl = P.loft(CR, 'paint', name='cowl', angle=28)
    fixed.append(cowl)
    # cheat line along the sides (the door carries its own piece)
    bm = bmesh.new()
    for sx, lo_i, hi_i in ((1, 2, 3), (-1, 10, 9)):
        band_quads(bm, CR, 2, 4, lo_i, hi_i, sx)
        band_quads(bm, O, 0, 1, lo_i, hi_i, sx)
        band_quads(bm, O, 3, 8, lo_i, hi_i, sx)
    fixed.append(P.obj_from_bm(bm, 'band', 'trim', False))
    # nose: cooling inlets, chin intake, spinner back plate, exhaust
    for sx in (1, -1):
        fixed.append(V.box((sx * 0.172, -2.055, 1.335), (0.15, 0.03, 0.10), 'dark', bevel=0.02, bseg=2))
    fixed.append(V.box((0, -1.96, 1.01), (0.22, 0.24, 0.09), 'paint', bevel=0.025))
    fixed.append(V.box((0, -2.075, 1.012), (0.17, 0.03, 0.055), 'dark', bevel=0.012))
    fixed.append(V.cyl((0, -2.068, 1.25), 0.115, 0.03, 'dark', seg=14, rot=(90, 0, 0)))
    ex_a, ex_b = Vector((-0.21, -1.56, 1.00)), Vector((-0.235, -1.36, 0.84))
    fixed.append(V.tube([ex_a, ex_a.lerp(ex_b, 0.45) + Vector((0, 0, -0.02)), ex_b], 0.034, 'metal', sides=8))
    fixed.append(V.cyl_between(ex_b + (ex_a - ex_b).normalized() * 0.005, ex_b + (ex_b - ex_a).normalized() * 0.004,
                               0.026, 'dark', seg=8))

    # ---------------- cabin frame (steel tube look)
    for a, b, r in ((O[1][4], O[2][4], 0.021), (O[1][8], O[2][8], 0.021), (O[1][5], O[2][5], 0.010),
                    (O[1][7], O[2][7], 0.010)):
        fixed.append(P.rod(a, b, r, 'dark', 6))
    fy = Vector((0, 0.024, 0))
    for hi_i, top_i in ((3, 4), (9, 8)):
        fixed.append(P.rod(G[2][hi_i] - fy, G[2][top_i] - fy, 0.02, 'dark', 6))      # between quarter light and door
        fixed.append(P.rod(G[3][hi_i] + fy, G[3][top_i] + fy, 0.022, 'dark', 6))     # behind the door

    # ---------------- wing
    front = P.af_section(0.0, HINGE - 0.008)
    full = P.af_section(0.0, 1.0)
    surf, hinge_ct = P.surface_section(HINGE)
    for side in (1, -1):
        M = P.wing_matrix(side, LE_Y, WING_Z0, INC, DIH)
        tag = 'l' if side > 0 else 'r'
        for s0, s1 in ((ROOT_S, FLAP[0] - 0.01), (FLAP[1] + 0.01, AIL[0] - 0.01), (AIL[1] + 0.01, TIP_S)):
            fixed.append(P.wing_prism(full, s0, s1, M, side, CHORD))
        for s0, s1 in ((FLAP[0] - 0.01, FLAP[1] + 0.01), (AIL[0] - 0.01, AIL[1] + 0.01)):
            fixed.append(P.wing_prism(front, s0, s1, M, side, CHORD))
        fixed.append(P.wing_tip(TIP_S, M, side, CHORD))
        for nm, (s0, s1) in (('flap', FLAP), ('aileron', AIL)):
            moving.append(P.wing_prism(surf, s0, s1, M, side, CHORD, 'paint', '%s_%s' % (nm, tag),
                                       pivot=((s0 + s1) / 2, hinge_ct[0], hinge_ct[1])))
        # lift struts (a V from one fitting on the lower longeron) + jury struts
        foot = Vector((side * 0.475, 0.02, 0.80))
        w_f = P.wing_point(M, side, CHORD, STRUT_S, 0.25, 0.0)
        w_r = P.wing_point(M, side, CHORD, STRUT_S, 0.70, 0.0)
        fixed.append(P.strut(foot, w_f + Vector((0, 0, 0.01)), 0.095, 0.034, 'paint'))
        fixed.append(P.strut(foot, w_r + Vector((0, 0, 0.01)), 0.085, 0.030, 'paint'))
        fixed.append(V.box(tuple(foot), (0.06, 0.16, 0.07), 'dark', bevel=0.015))
        for wpt, cfrac in ((w_f, 0.25), (w_r, 0.70)):
            mid = foot.lerp(wpt, 0.56)
            s_mid = abs(mid.x)
            top = P.wing_point(M, side, CHORD, s_mid + 0.02, cfrac, 0.0)
            fixed.append(P.rod(mid, top + Vector((0, 0, 0.01)), 0.013, 'paint', 6))
            fixed.append(V.box(tuple(wpt), (0.07, 0.10, 0.03), 'dark', bevel=0.008))
        # fuel cap, nav light
        cap = P.wing_point(M, side, CHORD, 0.95, 0.30, P.af_up(0.30))
        fixed.append(V.cyl(tuple(cap + Vector((0, 0, 0.006))), 0.05, 0.022, 'metal', seg=10))
        nav = P.wing_point(M, side, CHORD, TIP_S + 0.42, 0.40, 0.045)
        fixed.append(V.ball(tuple(nav), 0.04, 'nav_red' if side > 0 else 'nav_green', seg=8, ring=5))
    M0 = P.wing_matrix(1, LE_Y, WING_Z0, INC, 0.0)
    fixed.append(P.wing_prism(P.af_section(0.0, 0.12), -ROOT_S, ROOT_S, M0, 1, CHORD))
    fixed.append(P.wing_prism(P.af_section(0.68, 1.0), -ROOT_S, ROOT_S, M0, 1, CHORD))
    ML = P.wing_matrix(1, LE_Y, WING_Z0, INC, DIH)
    # landing light in the left leading edge, pitot under the left wing
    ll = P.wing_point(ML, 1, CHORD, 4.05, 0.004, 0.036)
    fixed.append(V.cyl(tuple(ll + Vector((0, 0.004, 0))), 0.052, 0.03, 'dark', seg=10, rot=(90, 0, 0)))
    fixed.append(V.cyl(tuple(ll + Vector((0, -0.004, 0))), 0.038, 0.02, 'lamp', seg=10, rot=(90, 0, 0)))
    pt = P.wing_point(ML, 1, CHORD, 3.45, 0.20, 0.0)
    fixed.append(V.tube([pt + Vector((0, 0, 0.01)), pt + Vector((0, 0, -0.10)), pt + Vector((0, -0.05, -0.13)),
                         pt + Vector((0, -0.30, -0.13))], 0.011, 'metal', sides=6))

    # registration (our own, fictional): big on the left wing, small on the fin
    font = os.path.join(P.ROOT, 'assets', 'fonts', 'fredoka', 'Fredoka-Bold-Static.ttf')

    def on_wing(u, v):
        cc = (0.99 - v) / CHORD
        return ML @ Vector((4.50 - u, cc * CHORD, P.af_up(cc) * CHORD + 0.008))
    fixed.append(P.lettering(REG, font, 0.62, on_wing, 'trim', cuts=1, hint=(0, 0, 1)))
    for sx in (1, -1):
        def on_fin(u, v, sx=sx):
            return Vector((sx * 0.0285, (3.70 + u) if sx > 0 else (4.125 - u), 1.87 + v))
        fixed.append(P.lettering(REG, font, 0.112, on_fin, 'trim', cuts=0, hint=(sx, 0, 0)))

    # ---------------- tail
    TZ = 1.565
    half = [(0.0, 3.20), (0.10, 3.215), (0.55, 3.33), (1.00, 3.52), (1.32, 3.73), (1.455, 3.90)]
    stab = half + [(1.47, 3.945), (-1.47, 3.945)] + [(-x, y) for x, y in reversed(half[1:])]
    fixed.append(P.plate(stab, 0.056, Matrix.Translation((0, 0, TZ)), 'paint', 0.014))
    EH = 3.945
    el = [(0.07, 3.925), (1.47, 3.925), (1.485, 4.03), (1.42, 4.20), (1.22, 4.36), (0.90, 4.43), (0.28, 4.43),
          (0.13, 4.30), (0.07, 4.06)]
    el_parts = []
    for sx in (1, -1):
        pts = [(sx * x, y - EH) for x, y in el]
        if sx < 0:
            pts = list(reversed(pts))
        el_parts.append(P.plate(pts, 0.044, None, 'paint', 0.012))
    # torque tube joining the halves (inside the fuselage)
    el_parts.append(V.cyl((0, -0.012, 0), 0.016, 0.18, 'paint', seg=6, rot=(0, 90, 0)))
    elev = V.join(el_parts, 'elevator')
    V.sharp(elev, 35)
    elev.location = (0, EH, TZ)
    moving.append(elev)
    YZ = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    fin = [(3.12, 1.66), (3.40, 1.84), (3.62, 2.12), (3.82, 2.40), (4.00, 2.58), (4.13, 2.64), (4.157, 2.64),
           (4.157, 1.60)]
    fixed.append(P.plate(fin, 0.05, YZ, 'paint', 0.013))
    RH = (0.0, 4.157, 1.95)
    rud = [(4.137, 2.64), (4.30, 2.665), (4.46, 2.58), (4.57, 2.38), (4.62, 2.10), (4.61, 1.82), (4.53, 1.55),
           (4.40, 1.36), (4.25, 1.28), (4.137, 1.28)]
    rudder = P.plate([(y - RH[1], z - RH[2]) for y, z in rud], 0.044, YZ, 'paint', 0.012, name='rudder')
    rudder.location = RH
    moving.append(rudder)
    for sx in (1, -1):
        fixed.append(P.rod((sx * 0.026, 3.90, 2.36), (sx * 0.95, 3.78, TZ + 0.03), 0.009, 'metal', 5))
        fixed.append(P.rod((sx * 0.95, 3.78, TZ - 0.03), (sx * 0.05, 3.88, 1.27), 0.009, 'metal', 5))
    fixed.append(P.rod((0, 1.55, 1.97), (0, 1.72, 2.32), 0.008, 'dark', 5))      # aerial

    # ---------------- landing gear
    wheels = []
    for sx in (1, -1):
        axle = Vector((sx * 0.84, WHEEL[1], WHEEL[2]))
        f_top = Vector((sx * 0.44, -0.93, 0.80))
        r_top = Vector((sx * 0.44, -0.10, 0.765))
        fixed.append(P.tri_plate(f_top, r_top, axle, 0.034, 'paint'))
        fixed.append(P.rod(f_top, axle, 0.030, 'paint', 8))
        fixed.append(P.rod(r_top, axle, 0.030, 'paint', 8))
        fixed.append(P.rod(axle + Vector((-sx * 0.02, 0, 0.03)), (sx * 0.07, WHEEL[1], 0.70), 0.022, 'dark', 6))
        fixed.append(V.box((sx * 0.30, WHEEL[1], 0.615), (0.20, 0.07, 0.07), 'dark', bevel=0.02, rot=(0, -sx * 28, 0)))
        fixed.append(V.cyl_between(axle - Vector((sx * 0.03, 0, 0)), (sx * (WHEEL[0] - 0.02), WHEEL[1], WHEEL[2]),
                                   0.034, 'metal', seg=8))
        fixed.append(V.cyl((sx * 0.80, WHEEL[1], WHEEL[2]), 0.10, 0.02, 'metal', seg=12, rot=(0, 90, 0)))
        wheels.append(P.tundra_wheel('wheel-front-left' if sx > 0 else 'wheel-front-right',
                                     (sx * WHEEL[0], WHEEL[1], WHEEL[2]), WHEEL_R, 0.30))
    # boot step on the left gear leg
    fixed.append(P.rod((0.60, -0.52, 0.64), (0.60, -0.30, 0.60), 0.013, 'metal', 6))
    fixed.append(V.box((0.60, -0.24, 0.60), (0.13, 0.12, 0.018), 'dark', bevel=0.005))
    # tailwheel on a leaf spring
    tw = Vector(TAILWHEEL)
    fixed.append(V.sweep([(3.42, 1.17), (3.62, 1.14), (3.80, 1.085), (3.92, 1.04)], 0.0, V.rrect(0.07, 0.016, 6), 'dark'))
    for sx in (1, -1):
        fixed.append(V.box((sx * 0.034, 3.935, 1.02), (0.008, 0.05, 0.10), 'metal', bevel=0.002))
    twheel = P.tundra_wheel('wheel-tail', (0.0001, tw.y, tw.z), TAILWHEEL_R, 0.055, rim_r=0.055, seg=12, bolts=3)
    twheel.location = tw
    wheels.append(twheel)

    # ---------------- cockpit
    fixed.append(V.box((0, 0.135, 0.79), (0.78, 2.13, 0.03), 'wood', bevel=0.006))
    for (sy, sz), back_h in (((SEAT0[1], SEAT0[2]), 0.56), ((SEAT1[1], SEAT1[2]), 0.52)):
        fixed.append(V.box((0, sy - 0.03, sz - 0.05), (0.46, 0.46, 0.10), 'seat', bevel=0.03, bseg=2))
        fixed.append(V.box((0, sy + 0.255, sz + 0.24), (0.44, 0.085, back_h), 'seat', bevel=0.03, bseg=2, rot=(-10, 0, 0)))
        for sx in (1, -1):
            for dy in (-0.20, 0.16):
                fixed.append(P.rod((sx * 0.19, sy + dy, sz - 0.09), (sx * 0.19, sy + dy, 0.78), 0.012, 'metal', 5))
    # instrument panel + glare shield
    PY = -0.90
    fixed.append(V.box((0, PY, 1.32), (0.84, 0.03, 0.40), 'dark', bevel=0.008))
    fixed.append(V.box((0, PY - 0.02, 1.512), (0.85, 0.10, 0.022), 'dark', bevel=0.008))
    needles = []
    dials = [(0.215, 1.405, 0.062, 'needle_speed', -40), (0.0, 1.405, 0.062, 'needle_alt', 25),
             (-0.215, 1.405, 0.062, 'needle_rpm', -110), (0.215, 1.258, 0.048, None, 60), (0.0, 1.258, 0.048, None, -150),
             (-0.215, 1.258, 0.048, None, 130)]
    for x, z, r, nm, ang in dials:
        fixed.append(V.cyl((x, PY + 0.018, z), r, 0.02, 'dark', seg=12, rot=(90, 0, 0)))
        fixed.append(V.cyl((x, PY + 0.020, z), r * 0.82, 0.022, 'dial', seg=12, rot=(90, 0, 0)))
        fixed.append(V.cyl((x, PY + 0.031, z), r * 0.14, 0.008, 'dark', seg=6, rot=(90, 0, 0)))
        nd = V.box((0, 0, r * 0.34), (r * 0.11, 0.005, r * 0.74), 'needle' if nm else 'nav_red', bevel=0.0)
        if nm:
            nd.name = nm
            nd.data.name = nm
            nd.location = (x, PY + 0.0345, z)
            needles.append(nd)
        else:
            nd.data.transform(Matrix.Translation((x, PY + 0.0345, z)) @ Matrix.Rotation(math.radians(ang), 4, 'Y'))
            nd.data.update()
            fixed.append(nd)
    # tick marks on the dial faces, a little compass on the glare shield
    bm = bmesh.new()
    for x, z, r, nm, ang in dials:
        n_t = 12 if r > 0.05 else 8
        for t in range(n_t):
            a = 2 * math.pi * t / n_t
            d = Vector((math.sin(a), 0, math.cos(a)))
            q = Vector((math.cos(a), 0, -math.sin(a))) * (r * 0.035)
            c = Vector((x, PY + 0.0316, z))
            vs = [bm.verts.new(c + d * r * 0.56 - q), bm.verts.new(c + d * r * 0.56 + q),
                  bm.verts.new(c + d * r * 0.76 + q), bm.verts.new(c + d * r * 0.76 - q)]
            f = bm.faces.new(vs)
            f.normal_update()
            if f.normal.y < 0:
                f.normal_flip()
    fixed.append(P.obj_from_bm(bm, 'ticks', 'dark', False))
    fixed.append(V.box((0, PY - 0.02, 1.551), (0.078, 0.06, 0.056), 'dark', bevel=0.016, bseg=2))
    fixed.append(V.cyl((0, PY + 0.011, 1.551), 0.021, 0.006, 'dial', seg=10, rot=(90, 0, 0)))
    for k in range(5):
        fixed.append(V.box((-0.12 + k * 0.06, PY + 0.02, 1.165), (0.018, 0.02, 0.03), 'metal', bevel=0.004))
    # control sticks (the pilot's one moves), throttle, rudder pedals
    pivot = Vector((0.0, -0.53, 0.80))
    stick = [P.rod(pivot, pivot + Vector((0, 0.03, 0.40)), 0.014, 'metal', 6),
             V.cyl_between(pivot + Vector((0, 0.03, 0.39)), pivot + Vector((0, 0.04, 0.52)), 0.023, 'dark', seg=8, bevel=0.006),
             V.cyl(tuple(pivot + Vector((0, 0, 0.02))), 0.045, 0.05, 'dark', seg=8, r2=0.02)]
    yoke = V.join(stick, 'yoke')
    V.sharp(yoke, 40)
    P.set_origin(yoke, pivot)
    p2 = Vector((0.0, 0.40, 0.80))
    fixed.append(P.rod(p2, p2 + Vector((0, 0.02, 0.34)), 0.013, 'metal', 6))
    fixed.append(V.cyl_between(p2 + Vector((0, 0.02, 0.33)), p2 + Vector((0, 0.03, 0.44)), 0.021, 'dark', seg=8))
    fixed.append(V.box((0.415, -0.58, 1.30), (0.04, 0.20, 0.05), 'dark', bevel=0.01))
    fixed.append(P.rod((0.40, -0.62, 1.31), (0.385, -0.66, 1.385), 0.008, 'metal', 5))
    fixed.append(V.ball((0.385, -0.66, 1.395), 0.026, 'trim', seg=8, ring=5))
    for sx in (1, -1):
        fixed.append(V.box((sx * 0.13, -1.04, 0.93), (0.10, 0.02, 0.12), 'metal', bevel=0.006, rot=(-20, 0, 0)))
        fixed.append(P.rod((sx * 0.13, -1.05, 0.88), (sx * 0.13, -1.07, 0.78), 0.01, 'dark', 5))

    # ---------------- named parts
    body = V.join(fixed, 'body')
    V.sharp(body, 30)
    glass = build_glass()
    door_l = build_door(1)
    door_r = build_door(-1)
    prop, disc = P.propeller('prop', HUB, PROP_R)
    disc.name = 'prop_disc'
    disc.data.name = 'prop_disc'
    empties = [P.empty('seat_0', SEAT0), P.empty('seat_1', SEAT1), P.empty('eye_0', EYE0),
               P.empty('exhaust', tuple(ex_b))]
    objs = [body, glass, prop, disc, door_l, door_r, yoke] + moving + wheels + needles + empties
    for o in objs:
        if o.type == 'MESH':
            print('[bush] %-18s tris=%d' % (o.name, V.tris(o)))
    print('[bush] total tris=%d' % sum(V.tris(o) for o in objs if o.type == 'MESH'))
    return objs


# ------------------------------------------------------------------ renders
def renders():
    R = P.RENDER_DIR
    c = (0.0, 1.0, 1.25)
    hide = ('prop_disc',)
    P.render_dir(GLB, os.path.join(R, 'bush_front34.png'), (0.9, -1.25, 0.42), c, 14.5, 50, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_rear34.png'), (-0.85, 1.2, 0.75), c, 15.0, 50, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_left.png'), (1.0, 0.0, 0.06), c, 15.5, 50, res=(1200, 640), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_right.png'), (-1.0, 0.0, 0.06), c, 15.5, 50, res=(1200, 640), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_front.png'), (0.0, -1.0, 0.08), (0, 0, 1.3), 17.0, 50, res=(1200, 640), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_back.png'), (0.0, 1.0, 0.10), (0, 0, 1.3), 17.0, 50, res=(1200, 640), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'bush_top.png'), (0.25, -0.35, 1.0), (0, 0.8, 1.0), 17.5, 50, hide=hide)
    P.render_look(GLB, os.path.join(R, 'bush_nose.png'), (2.6, -4.0, 1.25), (0.2, -1.2, 1.0), 45, hide=hide)
    P.render_look(GLB, os.path.join(R, 'bush_low.png'), (3.6, 4.6, 0.35), (0.0, 1.2, 1.25), 40, hide=hide)
    P.render_look(GLB, os.path.join(R, 'bush_panel.png'), (0.0, 0.05, 1.62), (0.0, -0.9, 1.33), 30, hide=hide)
    P.render_look(GLB, os.path.join(R, 'bush_cabin.png'), (2.3, -1.7, 2.0), (0.0, -0.1, 1.35), 45, hide=hide)
    P.render_look(GLB, os.path.join(R, 'bush_pilot.png'), EYE0, (EYE0[0], EYE0[1] - 2.0, EYE0[2] - 0.30), 23.5, hide=hide)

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
        rot('door_l', 'Z', -70)
        rot('door_r', 'Z', 70)
    P.render_dir(GLB, os.path.join(R, 'bush_posed.png'), (0.75, 1.2, 0.6), c, 14.5, 50, pose=pose)


def main():
    argv = P.args()
    if 'render' not in argv:
        objs = build()
        P.export_glb(objs, GLB)
        P.check_glb(GLB)
    if 'norender' not in argv:
        renders()


main()
