"""Big Head Ranch - the four-seat tourer ("Meadowlark Tourer": our own design, a classic high-wing
strut-braced touring aircraft on a tricycle gear, two seats in front, a bench for two behind).

Run headless:
  blender -b -P art_src/scripts/planes/build_tourer.py              (build + export + check + renders)
  blender -b -P art_src/scripts/planes/build_tourer.py -- norender  (build + export + check)
  blender -b -P art_src/scripts/planes/build_tourer.py -- render    (renders only, from the GLB)

Output: assets/models/planes/tourer.glb, renders in art_src/renders/planes/tourer_*.png.
See planelib.py for the conventions and the list of named parts.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import planelib as P  # noqa: E402
V = P.V

GLB = os.path.join(P.GLB_DIR, 'tourer.glb')
V.PALETTE['paint'] = (0.23, 0.35, 0.68)     # calm ink blue, light enough to read against snow

# ------------------------------------------------------------------ numbers (metres)
CHORD = 1.62
LE_Y = -0.4536           # leading edge; the centre of gravity (y = 0) is at 28 % chord
WING_Z0 = 2.02
INC = 2.5
DIH = 1.5
TIP_S = 5.06             # the rounded tip adds 0.44 -> span 11.0
HINGE = 0.76
FLAP = (0.80, 2.60)
AIL = (2.68, 5.00)
STRUT_S = 2.90
WHEEL = (1.15, 0.45, 0.22)
WHEEL_R = 0.22
NOSEWHEEL = (0.0, -1.75, 0.19)
NOSEWHEEL_R = 0.19
HUB = (0.0, -2.20, 1.12)
PROP_R = 0.90
SEAT_Z = 0.92
SEATS = [(0.36, -0.20, SEAT_Z), (-0.36, -0.20, SEAT_Z), (0.36, 0.75, SEAT_Z), (-0.36, 0.75, SEAT_Z)]
EYE0 = (0.36, -0.30, 1.71)
WALL = 0.03
N = 12
REG = 'BHR-2'            # fictional registration

# fuselage stations: y, belly z, half width, sill z, roof-corner z, roof z, half widths at the corner / shoulder
ST = [
    dict(y=-1.25, zb=0.66, hw=0.60, zs=1.22, zc=1.34, zr=1.39, hwc=0.56, hwr=0.36),   # 0 firewall
    dict(y=-1.00, zb=0.62, hw=0.68, zs=1.26, zc=1.37, zr=1.42, hwc=0.64, hwr=0.42),   # 1 windscreen base / door front
    dict(y=-0.45, zb=0.60, hw=0.72, zs=1.28, zc=2.00, zr=2.05, hwc=0.66, hwr=0.44),   # 2 wing leading edge
    dict(y=0.50, zb=0.60, hw=0.72, zs=1.28, zc=1.96, zr=2.01, hwc=0.66, hwr=0.44),    # 3 door rear
    dict(y=1.40, zb=0.64, hw=0.68, zs=1.28, zc=1.93, zr=1.98, hwc=0.60, hwr=0.40),    # 4 rear side window end
    dict(y=1.95, zb=0.72, hw=0.58, zs=1.30, zc=1.58, zr=1.64, hwc=0.44, hwr=0.26),    # 5 cabin rear wall
    dict(y=3.00, zb=0.90, hw=0.38, zs=1.32, zc=1.52, zr=1.57, hwc=0.28, hwr=0.15),
    dict(y=4.10, zb=1.06, hw=0.20, zs=1.34, zc=1.47, zr=1.51, hwc=0.14, hwr=0.07, cb=0.06),
    dict(y=5.05, zb=1.18, hw=0.045, zs=1.36, zc=1.43, zr=1.45, hwc=0.035, hwr=0.02, cb=0.04),  # 8 tail post
]
CAB0, CAB1 = 0, 5        # the lined cabin runs between these stations
COWL = [
    dict(y=-2.10, zb=0.88, hw=0.42, zs=1.15, zc=1.30, zr=1.35, hwc=0.36, hwr=0.23, cb=0.10),
    dict(y=-1.85, zb=0.78, hw=0.54, zs=1.19, zc=1.325, zr=1.375, hwc=0.48, hwr=0.31, cb=0.10),
    dict(y=-1.25, zb=0.652, hw=0.608, zs=1.22, zc=1.348, zr=1.398, hwc=0.568, hwr=0.365),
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
            return 'glass'          # windscreen, wrapping round to the quarter lights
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
    if j == 3 and i in (3, 8):
        return 'glass'              # rear side windows
    if j == 4 and 3 <= i <= 8:
        return 'glass'              # rear window, wrapping round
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
    bm.faces.ensure_lookup_table()
    probe = None
    for fc in bm.faces:
        c = fc.calc_center_median()
        if fc.material_index == 0 and abs(c.x) < 0.25 and c.z < 1.0 and 2.2 < c.y < 2.9:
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
    return Vector((p.x, 0.0, max(p.z - 1.35, 0.0) * 1.2)).normalized() if (abs(p.x) > 0.02 or p.z > 1.4) else Vector((0, 0, 1))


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
            if j == 4 and 4 <= i <= 7:
                hint = Vector((0, 0.7, 0.7))
            glass_quad(bm, pts, hint)
    return P.obj_from_bm(bm, 'glass', 'glass', False)


def band_z(y):
    """Cheat line: level along the nose and cabin, then sweeping up and thinning towards the tail."""
    k = max(0.0, (y - 1.95) / 3.1)
    k2 = max(0.0, (-1.25 - y) / 0.9)
    zc = 1.02 + k * 0.22
    hh = 0.055 - k * 0.04 - k2 * 0.03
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
    fy = Vector((0, 0.026, 0))
    dz = Vector((0, 0, -0.02))
    parts.append(P.rod(G[2][hi_i] + fy, G[2][top_i] + fy + dz, 0.02, 'paint', 6))
    parts.append(P.rod(G[3][hi_i] - fy, G[3][top_i] - fy + dz, 0.02, 'paint', 6))
    parts.append(P.rod(G[2][top_i] + fy + dz, G[3][top_i] - fy + dz, 0.02, 'paint', 6))
    # handle
    hp = O[2][hi_i].lerp(O[3][hi_i], 0.80)
    parts.append(V.box((hp.x + side * 0.012, hp.y, hp.z - 0.13), (0.022, 0.12, 0.03), 'trim', bevel=0.006))
    ob = V.join(parts, 'door_l' if side > 0 else 'door_r')
    V.sharp(ob, 30)
    hinge = Vector((O[1][lo_i].x, O[1][lo_i].y, 0.98))
    return P.set_origin(ob, hinge)


def build():
    V.reset()
    fixed = []
    moving = []
    HZ = HUB[2]

    # ---------------- fuselage shell, lining, cowl
    fixed.append(build_hull())
    CR = [ring_pts(st) for st in COWL]
    for f, y in ((0.93, -2.16), (0.78, -2.19)):       # rounded nose bowl
        CR.insert(0, [Vector((p.x * f, y, HZ + (p.z - HZ) * f)) for p in CR[-3]])
    fixed.append(P.loft(CR, 'paint', name='cowl', angle=28))
    bm = bmesh.new()
    for sx, lo_i, hi_i in ((1, 2, 3), (-1, 10, 9)):
        band_quads(bm, CR, 2, 4, lo_i, hi_i, sx)
        band_quads(bm, O, 0, 1, lo_i, hi_i, sx)
        band_quads(bm, O, 3, 8, lo_i, hi_i, sx)
    fixed.append(P.obj_from_bm(bm, 'band', 'trim', False))
    # nose: two round cooling inlets, landing light, spinner back plate, exhaust
    for sx in (1, -1):
        fixed.append(V.cyl((sx * 0.205, -2.186, HZ + 0.075), 0.082, 0.03, 'dark', seg=14, rot=(90, 0, 0)))
    fixed.append(V.cyl((0, -2.175, HZ - 0.175), 0.058, 0.03, 'dark', seg=12, rot=(90, 0, 0)))
    fixed.append(V.cyl((0, -2.182, HZ - 0.175), 0.044, 0.02, 'lamp', seg=12, rot=(90, 0, 0)))
    fixed.append(V.cyl((0, -2.198, HZ), 0.115, 0.03, 'dark', seg=14, rot=(90, 0, 0)))
    ex_a, ex_b = Vector((-0.27, -1.72, 0.84)), Vector((-0.29, -1.50, 0.70))
    fixed.append(V.tube([ex_a, ex_a.lerp(ex_b, 0.45) + Vector((0, 0, -0.02)), ex_b], 0.034, 'metal', sides=8))
    fixed.append(V.cyl_between(ex_b + (ex_a - ex_b).normalized() * 0.005, ex_b + (ex_b - ex_a).normalized() * 0.004,
                               0.026, 'dark', seg=8))

    # ---------------- cabin pillars
    for a, b, r in ((O[1][4], O[2][4], 0.024), (O[1][8], O[2][8], 0.024)):   # no centre post: a clear windscreen
        fixed.append(P.rod(a, b, r, 'dark', 6))
    fy = Vector((0, 0.026, 0))
    for hi_i, top_i in ((3, 4), (9, 8)):
        fixed.append(P.rod(G[2][hi_i] - fy, G[2][top_i] - fy, 0.022, 'dark', 6))      # between quarter light and door
        fixed.append(P.rod(G[3][hi_i] + fy, G[3][top_i] + fy, 0.024, 'dark', 6))      # behind the door
        fixed.append(P.rod(G[4][hi_i], G[4][top_i], 0.024, 'dark', 6))                # rear pillar
        fixed.append(P.rod(G[4][top_i], G[5][top_i], 0.018, 'dark', 6))               # rear window side
    fixed.append(P.rod(G[4][4], G[4][8], 0.016, 'dark', 6))

    # ---------------- wing (runs right across the cabin roof)
    front = P.af_section(0.0, HINGE - 0.008)
    full = P.af_section(0.0, 1.0)
    surf, hinge_ct = P.surface_section(HINGE)
    for side in (1, -1):
        M = P.wing_matrix(side, LE_Y, WING_Z0, INC, DIH)
        tag = 'l' if side > 0 else 'r'
        for s0, s1 in ((0.0, FLAP[0] - 0.01), (FLAP[1] + 0.01, AIL[0] - 0.01), (AIL[1] + 0.01, TIP_S)):
            fixed.append(P.wing_prism(full, s0, s1, M, side, CHORD))
        for s0, s1 in ((FLAP[0] - 0.01, FLAP[1] + 0.01), (AIL[0] - 0.01, AIL[1] + 0.01)):
            fixed.append(P.wing_prism(front, s0, s1, M, side, CHORD))
        fixed.append(P.wing_tip(TIP_S, M, side, CHORD))
        for nm, (s0, s1) in (('flap', FLAP), ('aileron', AIL)):
            moving.append(P.wing_prism(surf, s0, s1, M, side, CHORD, 'paint', '%s_%s' % (nm, tag),
                                       pivot=((s0 + s1) / 2, hinge_ct[0], hinge_ct[1])))
        # one lift strut each side
        foot = Vector((side * 0.705, 0.02, 0.70))
        w_f = P.wing_point(M, side, CHORD, STRUT_S, 0.33, 0.0)
        fixed.append(P.strut(foot, w_f + Vector((0, 0, 0.01)), 0.13, 0.042, 'paint'))
        fixed.append(V.box(tuple(foot), (0.07, 0.18, 0.08), 'dark', bevel=0.015))
        fixed.append(V.box(tuple(w_f), (0.08, 0.14, 0.03), 'dark', bevel=0.008))
        # fuel cap, nav light, step
        cap = P.wing_point(M, side, CHORD, 1.15, 0.30, P.af_up(0.30))
        fixed.append(V.cyl(tuple(cap + Vector((0, 0, 0.006))), 0.05, 0.022, 'metal', seg=10))
        nav = P.wing_point(M, side, CHORD, TIP_S + 0.42, 0.40, 0.045)
        fixed.append(V.ball(tuple(nav), 0.04, 'nav_red' if side > 0 else 'nav_green', seg=8, ring=5))
        fixed.append(P.rod((side * 0.66, 0.12, 0.66), (side * 0.80, 0.12, 0.44), 0.014, 'metal', 6))
        fixed.append(V.box((side * 0.84, 0.12, 0.43), (0.16, 0.12, 0.02), 'dark', bevel=0.005))
    ML = P.wing_matrix(1, LE_Y, WING_Z0, INC, DIH)
    pt = P.wing_point(ML, 1, CHORD, 3.60, 0.20, 0.0)
    fixed.append(V.tube([pt + Vector((0, 0, 0.01)), pt + Vector((0, 0, -0.10)), pt + Vector((0, -0.05, -0.13)),
                         pt + Vector((0, -0.30, -0.13))], 0.011, 'metal', sides=6))

    # registration (our own, fictional): big on the left wing, small on the fin
    font = os.path.join(P.ROOT, 'assets', 'fonts', 'fredoka', 'Fredoka-Bold-Static.ttf')

    def on_wing(u, v):
        cc = (0.99 - v) / CHORD
        return ML @ Vector((4.65 - u, cc * CHORD, P.af_up(cc) * CHORD + 0.008))
    fixed.append(P.lettering(REG, font, 0.62, on_wing, 'trim', cuts=1, hint=(0, 0, 1)))
    for sx in (1, -1):
        def on_fin(u, v, sx=sx):
            return Vector((sx * 0.0305, (4.52 + u) if sx > 0 else (5.00 - u), 1.98 + v))
        fixed.append(P.lettering(REG, font, 0.125, on_fin, 'trim', cuts=0, hint=(sx, 0, 0)))

    # ---------------- tail: rectangular tailplane, swept fin with a dorsal fillet
    TZ = 1.42
    EH = 5.00
    half = [(0.0, 4.26), (0.20, 4.28), (1.60, 4.40), (1.70, 4.48)]
    stab = half + [(1.70, EH), (-1.70, EH)] + [(-x, y) for x, y in reversed(half[1:])]
    fixed.append(P.plate(stab, 0.06, Matrix.Translation((0, 0, TZ)), 'paint', 0.014))
    el = [(0.10, EH - 0.02), (1.70, EH - 0.02), (1.72, EH + 0.10), (1.66, EH + 0.40), (0.30, EH + 0.46), (0.12, EH + 0.30)]
    el_parts = []
    for sx in (1, -1):
        pts = [(sx * x, y - EH) for x, y in el]
        if sx < 0:
            pts = list(reversed(pts))
        el_parts.append(P.plate(pts, 0.046, None, 'paint', 0.012))
    el_parts.append(V.cyl((0, -0.012, 0), 0.016, 0.24, 'paint', seg=6, rot=(0, 90, 0)))
    elev = V.join(el_parts, 'elevator')
    V.sharp(elev, 35)
    elev.location = (0, EH, TZ)
    moving.append(elev)
    YZ = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    RHY = 5.08
    fin = [(3.20, 1.52), (4.25, 1.72), (4.52, 2.10), (4.76, 2.52), (4.95, 2.68), (RHY, 2.70), (RHY, 1.40), (4.30, 1.44)]
    fixed.append(P.plate(fin, 0.056, YZ, 'paint', 0.013))
    RH = (0.0, RHY, 1.95)
    rud = [(RHY - 0.02, 2.70), (5.30, 2.725), (5.50, 2.67), (5.62, 2.50), (5.66, 2.20), (5.64, 1.70), (5.54, 1.36),
           (5.38, 1.22), (RHY - 0.02, 1.20)]
    rudder = P.plate([(y - RH[1], z - RH[2]) for y, z in rud], 0.046, YZ, 'paint', 0.012, name='rudder')
    rudder.location = RH
    moving.append(rudder)
    fixed.append(P.rod((0, 1.20, 2.06), (0, 1.42, 2.40), 0.008, 'dark', 5))      # aerial

    # ---------------- landing gear: sprung steel main legs, nose leg with a fork
    wheels = []
    for sx in (1, -1):
        top = Vector((sx * 0.50, WHEEL[1], 0.66))
        axle = Vector((sx * (WHEEL[0] - 0.10), WHEEL[1], WHEEL[2] + 0.02))
        fixed.append(P.strut(top, axle, 0.17, 0.036, 'paint'))
        fixed.append(V.cyl_between(axle - Vector((sx * 0.02, 0, 0.02)), (sx * (WHEEL[0] - 0.02), WHEEL[1], WHEEL[2]),
                                   0.03, 'metal', seg=8))
        fixed.append(V.cyl((sx * (WHEEL[0] - 0.085), WHEEL[1], WHEEL[2]), 0.085, 0.02, 'metal', seg=12, rot=(0, 90, 0)))
        wheels.append(P.tundra_wheel('wheel-front-left' if sx > 0 else 'wheel-front-right',
                                     (sx * WHEEL[0], WHEEL[1], WHEEL[2]), WHEEL_R, 0.16, rim_r=0.105, seg=16, bolts=5))
    nw = Vector(NOSEWHEEL)
    leg_top = Vector((0, -1.48, 0.80))
    leg_bot = Vector((0, nw.y + 0.03, nw.z + 0.21))
    fixed.append(P.rod(leg_top, leg_bot, 0.034, 'metal', 8))
    fixed.append(V.cyl_between(leg_top.lerp(leg_bot, 0.05), leg_top.lerp(leg_bot, 0.45), 0.048, 'paint', seg=8))
    fixed.append(V.box((0, nw.y + 0.02, nw.z + 0.215), (0.19, 0.09, 0.04), 'metal', bevel=0.01))
    for sx in (1, -1):
        fixed.append(V.box((sx * 0.085, nw.y + 0.01, nw.z + 0.10), (0.018, 0.07, 0.24), 'metal', bevel=0.004))
    fixed.append(V.cyl((0, nw.y, nw.z), 0.016, 0.19, 'metal', seg=6, rot=(0, 90, 0)))
    nwheel = P.tundra_wheel('wheel-nose', (0.0001, nw.y, nw.z), NOSEWHEEL_R, 0.12, rim_r=0.09, seg=14, bolts=3)
    nwheel.location = nw
    wheels.append(nwheel)

    # ---------------- cockpit
    fixed.append(V.box((0, 0.15, 0.69), (1.00, 2.60, 0.03), 'wood', bevel=0.006))   # inside the lining, clear of the belly skin
    for k, (sx_, sy, sz) in enumerate(SEATS):
        back_h = 0.58 if k < 2 else 0.54
        fixed.append(V.box((sx_, sy - 0.03, sz - 0.05), (0.50, 0.48, 0.10), 'seat', bevel=0.03, bseg=2))
        fixed.append(V.box((sx_, sy + 0.265, sz + 0.25), (0.48, 0.085, back_h), 'seat', bevel=0.03, bseg=2, rot=(-10, 0, 0)))
        for dx in (-0.2, 0.2):
            for dy in (-0.20, 0.16):
                fixed.append(P.rod((sx_ + dx, sy + dy, sz - 0.09), (sx_ + dx, sy + dy, 0.67), 0.012, 'metal', 5))
    # the rear bench reads as one seat
    fixed.append(V.box((0, SEATS[2][1] - 0.03, SEAT_Z - 0.06), (0.26, 0.46, 0.08), 'seat', bevel=0.02))
    # instrument panel right across the cabin + glare shield
    PY = -0.93
    PZ = 1.14
    fixed.append(V.box((0, PY, PZ), (1.28, 0.03, 0.42), 'dark', bevel=0.008))
    fixed.append(V.box((0, PY - 0.03, PZ + 0.225), (1.20, 0.14, 0.024), 'dark', bevel=0.008))   # stays inside the windscreen base
    needles = []
    px = SEATS[0][0]
    dials = [(px + 0.17, PZ + 0.10, 0.062, 'needle_speed', -40), (px, PZ + 0.10, 0.062, 'needle_alt', 25),
             (px - 0.17, PZ + 0.10, 0.062, 'needle_rpm', -110), (px + 0.17, PZ - 0.05, 0.050, None, 60),
             (px, PZ - 0.05, 0.050, None, -150), (px - 0.17, PZ - 0.05, 0.050, None, 130),
             (-0.28, PZ + 0.09, 0.050, None, 40), (-0.44, PZ + 0.09, 0.050, None, -70)]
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
    bm = bmesh.new()
    for x, z, r, nm, ang in dials:
        n_t = 12 if r > 0.055 else 8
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
    # radio stack in the middle, switches, throttle knob
    fixed.append(V.box((0.0, PY + 0.02, PZ + 0.03), (0.22, 0.02, 0.26), 'panel', bevel=0.006))
    for k in range(3):
        fixed.append(V.box((0.0, PY + 0.032, PZ + 0.12 - k * 0.085), (0.18, 0.008, 0.05), 'dial', bevel=0.004))
    for k in range(6):
        fixed.append(V.box((px - 0.15 + k * 0.06, PY + 0.02, PZ - 0.155), (0.018, 0.02, 0.03), 'metal', bevel=0.004))
    fixed.append(P.rod((0.0, PY + 0.02, PZ - 0.15), (0.0, PY + 0.12, PZ - 0.14), 0.009, 'metal', 5))
    fixed.append(V.ball((0.0, PY + 0.135, PZ - 0.138), 0.03, 'trim', seg=8, ring=5))
    # two yokes: control wheels on columns out of the panel (the pilot's one moves)
    yokes = []
    for sx_, nm in ((SEATS[0][0], 'yoke'), (SEATS[1][0], 'yoke_r')):
        pv = Vector((sx_, PY + 0.02, PZ - 0.06))
        hub = pv + Vector((0, 0.26, 0.0))
        parts = [P.rod(pv, hub, 0.016, 'metal', 6),
                 V.box(tuple(hub), (0.30, 0.035, 0.04), 'dark', bevel=0.01),
                 V.box(tuple(hub + Vector((0.15, 0.0, 0.06))), (0.04, 0.04, 0.15), 'dark', bevel=0.012),
                 V.box(tuple(hub + Vector((-0.15, 0.0, 0.06))), (0.04, 0.04, 0.15), 'dark', bevel=0.012)]
        yk = V.join(parts, nm)
        V.sharp(yk, 40)
        P.set_origin(yk, pv)
        yokes.append(yk)
    for sx_ in (SEATS[0][0], SEATS[1][0]):
        for dx in (-0.1, 0.1):
            fixed.append(V.box((sx_ + dx, -1.10, 0.78), (0.09, 0.02, 0.11), 'metal', bevel=0.006, rot=(-20, 0, 0)))

    # ---------------- named parts
    body = V.join(fixed, 'body')
    V.sharp(body, 30)
    glass = build_glass()
    door_l = build_door(1)
    door_r = build_door(-1)
    prop, disc = P.propeller('prop', HUB, PROP_R)
    disc.name = 'prop_disc'
    disc.data.name = 'prop_disc'
    empties = [P.empty('seat_%d' % k, s) for k, s in enumerate(SEATS)]
    empties += [P.empty('eye_0', EYE0), P.empty('exhaust', tuple(ex_b))]
    objs = [body, glass, prop, disc, door_l, door_r] + yokes + moving + wheels + needles + empties
    for o in objs:
        if o.type == 'MESH':
            print('[tourer] %-18s tris=%d' % (o.name, V.tris(o)))
    print('[tourer] total tris=%d' % sum(V.tris(o) for o in objs if o.type == 'MESH'))
    return objs


# ------------------------------------------------------------------ renders
def renders():
    R = P.RENDER_DIR
    c = (0.0, 1.2, 1.2)
    hide = ('prop_disc',)
    res = (960, 640)
    P.render_dir(GLB, os.path.join(R, 'tourer_front34.png'), (0.9, -1.25, 0.42), c, 16.0, 50, res=res, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'tourer_rear34.png'), (-0.85, 1.2, 0.75), c, 16.5, 50, res=res, hide=hide)
    P.render_dir(GLB, os.path.join(R, 'tourer_left.png'), (1.0, 0.0, 0.06), c, 17.0, 50, res=(960, 512), hide=hide)
    P.render_dir(GLB, os.path.join(R, 'tourer_top.png'), (0.25, -0.35, 1.0), (0, 1.0, 1.0), 19.0, 50, res=res, hide=hide)
    P.render_look(GLB, os.path.join(R, 'tourer_cabin.png'), (2.6, -2.0, 1.9), (0.0, 0.1, 1.2), 45, res=res, hide=hide)
    P.render_look(GLB, os.path.join(R, 'tourer_pilot.png'), EYE0, (EYE0[0] - 0.25, EYE0[1] - 2.0, EYE0[2] - 0.42), 21,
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
        rot('door_l', 'Z', -70)
        rot('door_r', 'Z', 70)
    P.render_dir(GLB, os.path.join(R, 'tourer_posed.png'), (0.75, 1.2, 0.6), c, 16.0, 50, res=res, pose=pose)


def main():
    argv = P.args()
    if 'render' not in argv:
        objs = build()
        P.export_glb(objs, GLB)
        P.check_glb(GLB)
    if 'norender' not in argv:
        renders()


main()
