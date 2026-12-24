"""Big Head Ranch - festive car details + garage upgrade parts (procedural, no AI art).

Usage:
  blender -b --factory-startup -P art_src/scripts/vehicles_kit/build_kits.py            (everything)
  blender -b --factory-startup -P art_src/scripts/vehicles_kit/build_kits.py -- antlers red_nose caps

Writes assets/models/vehicle_kits/<kit>.glb. Origin of every kit = its attach point.
Modelled in Blender axes (Z up, front -Y, left +X) -> exported glTF +Y up, front +Z.
Generic kits are modelled for a car whose body_width is 1.0 (see KITS.md / kits.json for scale rules).
Per-body kits (roof_snow_cap_<stem>, string_lights_roof_<stem>) are built from the real roof surface
in that body's native units and need no scaling.
"""
import bpy, bmesh, sys, os, math, json, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vkit as K  # noqa: E402
from vkit import F  # noqa: E402

AP_PATH = os.path.join(K.KIT_DIR, 'attach_points.json')


# ------------------------------------------------------------------ festive
def antlers():
    K.fresh()
    P = []
    for s in (-1, 1):
        bx = s * 0.5
        P.append(F.rbox((bx, 0.0, -0.025), (0.09, 0.17, 0.10), 'clip', p=0.4, seg=10, ring=6))
        beam = [(bx, 0.0, 0.0), (bx + s * 0.02, 0.015, 0.12), (bx + s * 0.06, 0.04, 0.24),
                (bx + s * 0.09, 0.06, 0.35), (bx + s * 0.075, 0.05, 0.45)]
        P.append(F.tube(beam, [0.068, 0.064, 0.058, 0.053, 0.048], 'plush', sides=8))
        P.append(F.sphere(beam[-1], 0.056, 'plushtip', 8, 6))
        t1 = [(bx + s * 0.035, 0.03, 0.18), (bx + s * 0.02, -0.04, 0.25), (bx - s * 0.005, -0.10, 0.29)]
        P.append(F.tube(t1, [0.048, 0.045, 0.042], 'plush', sides=7))
        P.append(F.sphere(t1[-1], 0.048, 'plushtip', 8, 5))
        t2 = [(bx + s * 0.08, 0.05, 0.31), (bx + s * 0.13, 0.015, 0.37), (bx + s * 0.17, -0.025, 0.40)]
        P.append(F.tube(t2, [0.044, 0.041, 0.038], 'plush', sides=7))
        P.append(F.sphere(t2[-1], 0.044, 'plushtip', 8, 5))
        # little red bow + gold jingle bell on the clip
        P.append(F.sphere((bx - 0.042, -0.06, 0.045), (0.048, 0.022, 0.034), 'red', 8, 5, rot=(0, 25, 0)))
        P.append(F.sphere((bx + 0.042, -0.06, 0.045), (0.048, 0.022, 0.034), 'red', 8, 5, rot=(0, -25, 0)))
        P.append(F.sphere((bx, -0.07, 0.045), 0.024, 'darkred', 7, 5))
        P.append(F.sphere((bx, -0.08, 0.0), 0.028, 'gold', 8, 5))
    K.export(P, 'antlers')


def red_nose():
    K.fresh(bulb_color=(0.95, 0.10, 0.09))
    P = [F.cyl((0, -0.012, 0), 0.075, 0.03, 'dark', 12, rot=(90, 0, 0), bevel=0.008),
         F.sphere((0, -0.115, 0), 0.15, 'bulb', 20, 12)]
    d = Vector((-0.42, -0.78, 0.46)).normalized()
    sh = F.sphere((0, 0, 0), (0.045, 0.028, 0.012), 'shine', 10, 6)
    K.orient(sh, Vector((0, -0.115, 0)) + d * 0.147, d)
    P.append(sh)
    sh2 = F.sphere((0, 0, 0), (0.016, 0.016, 0.006), 'shine', 8, 4)
    d2 = Vector((-0.18, -0.85, 0.30)).normalized()
    K.orient(sh2, Vector((0, -0.115, 0)) + d2 * 0.149, d2)
    P.append(sh2)
    K.export(P, 'red_nose')


def wreath_grille():
    K.fresh()
    P = []
    R = 0.15
    P.append(F.torus((0, -0.035, 0), R, 0.045, 'pine', 16, 5, rot=(90, 0, 0)))
    rnd = random.Random(7)
    for i in range(9):
        a = 2 * math.pi * i / 9 + 0.2
        p = (math.cos(a) * R, -0.055, math.sin(a) * R)
        P.append(F.sphere(p, (0.058, 0.032, 0.048), 'darkgreen' if i % 2 else 'green', 6, 4,
                          rot=(0, -(math.degrees(a) + 90), 0)))
    for i in range(6):
        a = 2 * math.pi * i / 6 + 0.55
        if math.sin(a) < -0.75:
            continue
        c = Vector((math.cos(a) * (R + 0.01), -0.095, math.sin(a) * (R + 0.01)))
        for k in range(2):
            o = Vector((rnd.uniform(-0.02, 0.02), 0, rnd.uniform(-0.02, 0.02)))
            P.append(F.sphere(c + o, 0.019, 'red', 6, 3))
    for a in (1.3, 2.9, 0.1):
        P.append(F.sphere((math.cos(a) * R * 0.92, -0.09, math.sin(a) * R * 0.92), 0.02, 'gold', 7, 5))
    # big red bow at the bottom
    z = -R
    P.append(F.sphere((-0.06, -0.1, z + 0.01), (0.065, 0.026, 0.042), 'red', 9, 6, rot=(0, 22, 0)))
    P.append(F.sphere((0.06, -0.1, z + 0.01), (0.065, 0.026, 0.042), 'red', 9, 6, rot=(0, -22, 0)))
    P.append(F.sphere((0, -0.11, z + 0.005), 0.03, 'darkred', 8, 5))
    P.append(F.box((-0.04, -0.1, z - 0.06), (0.035, 0.014, 0.1), 'red', bevel=0.005, bseg=1, rot=(0, -22, 0)))
    P.append(F.box((0.04, -0.1, z - 0.06), (0.035, 0.014, 0.1), 'red', bevel=0.005, bseg=1, rot=(0, 22, 0)))
    K.export(P, 'wreath_grille')


def _bow(P, top, m, rotz=0.0, size=1.0):
    c = math.cos(math.radians(rotz)); s = math.sin(math.radians(rotz))
    for sx in (-1, 1):
        off = Vector((sx * 0.04 * size * c, sx * 0.04 * size * s, 0.022 * size))
        P.append(F.sphere(Vector(top) + off, (0.045 * size, 0.022 * size, 0.03 * size), m, 6, 4,
                          rot=(0, -sx * 30, rotz)))
    P.append(F.sphere(Vector(top) + Vector((0, 0, 0.012 * size)), 0.022 * size, m, 6, 4))


def _present(P, c, size, mb, mr, rotz=0.0):
    x, y, z = c
    sx, sy, sz = size
    P.append(F.box((x, y, z + sz / 2), size, mb, bevel=0.025, bseg=1, rot=(0, 0, rotz)))
    P.append(F.box((x, y, z + sz / 2), (sx + 0.008, 0.04, sz + 0.008), mr, bevel=0.006, bseg=1, rot=(0, 0, rotz)))
    P.append(F.box((x, y, z + sz / 2), (0.04, sy + 0.008, sz + 0.008), mr, bevel=0.006, bseg=1, rot=(0, 0, rotz)))
    _bow(P, (x, y, z + sz + 0.004), mr, rotz)


def roof_rack_presents():
    K.fresh()
    P = []
    W, L, H = 0.36, 0.33, 0.07
    for sx in (-1, 1):
        P.append(F.tube([(sx * W, -L - 0.03, H), (sx * W, L + 0.03, H)], 0.022, 'darkmetal', sides=8))
        for sy in (-1, 1):
            P.append(F.sphere((sx * W, sy * (L + 0.03), H), 0.024, 'darkmetal', 6, 4))
            P.append(F.rbox((sx * W, sy * (L - 0.04), H / 2), (0.05, 0.08, H + 0.012), 'dark', p=0.45, seg=6, ring=4))
    for y in (-0.22, 0.0, 0.22):
        P.append(F.cyl_between((-W, y, H + 0.012), (W, y, H + 0.012), 0.016, 'darkmetal', 8))
    base = H + 0.028
    _present(P, (-0.15, 0.12, base), (0.30, 0.28, 0.22), 'red', 'ribbon', 0)
    _present(P, (0.16, 0.10, base), (0.26, 0.26, 0.26), 'green', 'red', 8)
    _present(P, (0.0, -0.20, base), (0.36, 0.20, 0.15), 'blue', 'white', -5)
    # tie-down strap over the two back presents
    strap = [(-W, 0.025, H + 0.01), (-0.31, 0.025, base + 0.225), (-0.01, 0.025, base + 0.24),
             (0.03, 0.025, base + 0.265), (0.29, 0.025, base + 0.265), (W, 0.025, H + 0.01)]
    P.append(F.tube(strap, 0.013, 'orange', sides=4))
    K.export(P, 'roof_rack_presents')


def _candy(ob, center, r, n=4, twist=1.4):
    me = ob.data
    me.materials.append(F.mat('red'))
    for p in me.polygons:
        c = p.center - Vector(center)
        phi = math.atan2(c.y, c.x)
        h = c.z / r
        if int(math.floor(phi / (2 * math.pi) * n * 2 + h * twist * 2)) % 2:
            p.material_index = 1
    return ob


def candy_antenna():
    K.fresh()
    P = [F.cyl((0, 0, 0.012), 0.042, 0.024, 'dark', 12, bevel=0.008),
         F.cyl((0, 0, 0.04), 0.014, 0.04, 'darkmetal', 8)]
    pts = [(0, 0.0, 0.05), (0, 0.01, 0.3), (0, 0.035, 0.55), (0, 0.07, 0.78)]
    P.append(F.tube(pts, [0.009, 0.008, 0.007, 0.006], 'darkmetal', sides=6))
    c = (0, 0.075, 0.835)
    ball = F.sphere(c, 0.062, 'white', 16, 10)
    _candy(ball, c, 0.062)
    P.append(ball)
    P.append(F.sphere((0, 0.075, 0.9), 0.016, 'green', 6, 4))
    K.export(P, 'candy_antenna')


# ------------------------------------------------------------------ upgrades
def hood_scoop():
    K.fresh()
    body = F.rbox((0, 0, 0.045), (0.34, 0.42, 0.13), 'dark', p=0.35, seg=16, ring=10)

    def wedge(v):
        if v.z <= -0.02:
            return v
        f = 0.5 + 0.5 * min(max((-v.y + 0.21) / 0.42, 0.0), 1.0)
        return Vector((v.x, v.y, -0.02 + (v.z + 0.02) * f))
    F.deform(body, wedge)
    P = [body,
         F.rbox((0, -0.198, 0.062), (0.30, 0.03, 0.085), 'chrome', p=0.35, seg=12, ring=6),
         F.rbox((0, -0.207, 0.064), (0.25, 0.03, 0.055), 'black', p=0.35, seg=12, ring=6)]
    for sx in (-1, 1):
        P.append(F.sphere((sx * 0.12, 0.13, 0.05), 0.014, 'chrome', 6, 4))
    K.export(P, 'hood_scoop')


def chrome_exhaust_twin():
    K.fresh()
    P = []
    for s in (-1, 1):
        x, z = s * 0.27, -0.08
        P.append(F.cyl_between((x, -0.25, z), (x, 0.10, z), 0.04, 'chrome', 12))
        tip = F.lathe([(0.042, 0.0), (0.06, 0.06), (0.064, 0.1), (0.052, 0.104)], 'chrome', 14)
        F.paint(tip, 'black', [((0, 0, 0.104), 0.049)])
        K.orient(tip, (x, 0.06, z), (0, 1, 0))
        P.append(tip)
        P.append(F.rbox((x, -0.06, z + 0.055), (0.03, 0.045, 0.08), 'darkmetal', p=0.45, seg=8, ring=6))
    K.export(P, 'chrome_exhaust_twin')


def snow_chain_ring():
    """Unit wheel: radius 1, axle along X, tread width 1 (x -0.5..0.5).
    Side rings hug the sidewalls (r 0.86), cross chains run over the tread."""
    K.fresh()
    P = []
    Rs, Rr = 0.86, 1.0
    for sx in (-0.5, 0.5):
        P.append(F.torus((sx, 0, 0), Rs, 0.045, 'chrome', 20, 4, rot=(0, 90, 0)))
    N = 8
    for i in range(N):
        a = 2 * math.pi * (i + 0.5) / N
        ca, sa = math.cos(a), math.sin(a)
        # short drop links from each side ring up to the tread
        for sx in (-1, 1):
            P.append(F.cyl_between((sx * 0.5, Rs * ca, Rs * sa), (sx * 0.4, (Rr + 0.01) * ca, (Rr + 0.01) * sa),
                                   0.03, 'chrome', 5))
        for k, xc in enumerate((-0.25, 0.0, 0.25)):
            link = F.torus((0, 0, 0), 0.085, 0.032, 'chrome', 6, 3, scale=(1.75, 1, 1))
            th = (a - math.pi / 2) if k % 2 == 0 else a
            link.data.transform(Matrix.Translation((xc, Rr * ca, Rr * sa)) @ Matrix.Rotation(th, 4, 'X'))
            P.append(link)
    K.export(P, 'snow_chain_ring')


def lift_kit_springs():
    """One coil-over spring, unit height (0..1 up), origin at its bottom centre."""
    K.fresh()
    turns, R, n = 5, 0.27, 10
    pts = []
    for i in range(turns * n + 1):
        a = 2 * math.pi * i / n
        pts.append((R * math.cos(a), R * math.sin(a), 0.1 + 0.8 * i / (turns * n)))
    P = [F.tube(pts, 0.06, 'red', sides=6),
         F.cyl((0, 0, 0.04), 0.35, 0.08, 'darkmetal', 14, bevel=0.015),
         F.cyl((0, 0, 0.96), 0.35, 0.08, 'darkmetal', 14, bevel=0.015),
         F.cyl((0, 0, 0.5), 0.075, 0.84, 'chrome', 10),
         F.cyl((0, 0, 0.3), 0.11, 0.36, 'yellow', 12, bevel=0.02)]
    K.export(P, 'lift_kit_springs')


def spoiler_wing():
    K.fresh()
    P = [F.rbox((0, 0.03, 0.245), (1.0, 0.24, 0.055), 'dark', p=0.32, seg=16, ring=8, rot=(10, 0, 0))]
    for sx in (-1, 1):
        P.append(F.rbox((sx * 0.5, 0.035, 0.235), (0.036, 0.30, 0.17), 'red', p=0.38, seg=10, ring=6))
        P.append(F.rbox((sx * 0.27, 0.0, 0.115), (0.045, 0.09, 0.25), 'darkmetal', p=0.4, seg=8, ring=6,
                        rot=(-12, 0, 0)))
        P.append(F.rbox((sx * 0.27, -0.01, 0.008), (0.08, 0.13, 0.025), 'darkmetal', p=0.4, seg=8, ring=4))
    P.append(F.box((0, 0.155, 0.275), (0.94, 0.012, 0.035), 'red', bevel=0.005, bseg=1, rot=(10, 0, 0)))
    K.export(P, 'spoiler_wing')


def roof_light_bar():
    K.fresh()
    P = [F.rbox((0, 0, 0.095), (0.86, 0.13, 0.1), 'dark', p=0.35, seg=16, ring=8)]
    for sx in (-1, 1):
        P.append(F.rbox((sx * 0.3, 0.0, 0.025), (0.06, 0.12, 0.06), 'darkmetal', p=0.45, seg=8, ring=6))
    for x in (-0.3, -0.1, 0.1, 0.3):
        P.append(F.cyl((x, -0.062, 0.095), 0.058, 0.03, 'chrome', 14, rot=(90, 0, 0)))
        P.append(F.sphere((x, -0.078, 0.095), (0.05, 0.022, 0.05), 'bulb', 12, 6))
    K.export(P, 'roof_light_bar')


def _arc(cx, cz, R, a0, a1, n, y):
    return [(cx + R * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y,
             cz + R * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def bullbar():
    K.fresh()
    P = []
    y = -0.11
    hoop = [(-0.22, -0.09, -0.06), (-0.22, y, 0.12)] + _arc(-0.09, 0.30, 0.13, 180, 90, 4, y) + \
        _arc(0.09, 0.30, 0.13, 90, 0, 4, y) + [(0.22, y, 0.12), (0.22, -0.09, -0.06)]
    P.append(F.tube(hoop, 0.032, 'dark', sides=8))
    low = [(-0.44, 0.0, 0.0), (-0.43, -0.06, 0.0), (-0.38, -0.105, 0.0), (0.38, -0.105, 0.0),
           (0.43, -0.06, 0.0), (0.44, 0.0, 0.0)]
    P.append(F.tube(low, 0.03, 'dark', sides=8))
    P.append(F.cyl_between((-0.22, y - 0.002, 0.2), (0.22, y - 0.002, 0.2), 0.026, 'dark', 8))
    for sx in (-1, 1):
        P.append(F.rbox((sx * 0.22, -0.04, 0.0), (0.06, 0.12, 0.075), 'darkmetal', p=0.45, seg=8, ring=6))
        P.append(F.sphere((sx * 0.22, y - 0.03, 0.2), 0.02, 'chrome', 6, 4))
    K.export(P, 'bullbar')


# ------------------------------------------------------------------ per-body (roof shaped)
def _roof_grid(stem, ap, bvh, hw, hl, nu, nv, k=0.3, drop=0.07, rise=None):
    """grid of (u, v, x, zn, surf_y) in native coords relative to roof_top x/z."""
    rt = ap['roof_top']
    G = []
    for j in range(nv):
        row = []
        v = -1 + 2 * j / (nv - 1)
        for i in range(nu):
            u = -1 + 2 * i / (nu - 1)
            x = u * hw * (1 - k + k * math.sqrt(1 - v * v / 2))
            zn = v * hl * (1 - k + k * math.sqrt(1 - u * u / 2))
            h = bvh.ray_cast(Vector((rt[0] + x, 10.0, rt[2] + zn)), Vector((0, -1, 0)))
            sy = h[0].y if h[0] else rt[1] - 0.05
            sy = max(sy, rt[1] - drop)
            if rise is not None:
                sy = min(sy, rt[1] + rise)
            row.append((u, v, x, zn, sy))
        G.append(row)
    return G


DROP = {'kart-oobi': 0.02, 'snowmobile': 0.05}
RISE = {'kart-oobi': 0.01}   # seat bolsters poke through instead of bending the cap into a tub


def snow_cap(stem, ap, bvh):
    K.fresh()
    a = ap[stem]
    rt = a['roof_top']
    w, l = a['roof_size']
    T = {'kart-oobi': 0.035, 'snowmobile': 0.045}.get(stem, 0.065)
    Tmin = 0.012
    hw, hl = w / 2 + 0.012, l / 2 + 0.015
    nu, nv = 13, 19
    G = _roof_grid(stem, a, bvh, hw, hl, nu, nv, drop=DROP.get(stem, 0.07), rise=RISE.get(stem))
    rnd = random.Random(stem)
    sc = min(hw, hl)
    bumps = [(rnd.uniform(-0.6, 0.6) * hw, rnd.uniform(-0.7, 0.7) * hl, rnd.uniform(0.3, 0.6) * T,
              rnd.uniform(0.35, 0.6) * sc) for _ in range(5)]

    def thick(u, v, x, zn):
        d = (abs(u) ** 6 + abs(v) ** 6) ** (1 / 6)
        t = Tmin + (T - Tmin) * max(0.0, 1 - d ** 5) ** 0.45
        lump = sum(b[2] * math.exp(-((x - b[0]) ** 2 + (zn - b[1]) ** 2) / (2 * b[3] ** 2)) for b in bumps)
        return t + lump * max(0.0, 1 - d ** 4)

    bm = bmesh.new()
    top = [[None] * nu for _ in range(nv)]
    for j in range(nv):
        for i in range(nu):
            u, v, x, zn, sy = G[j][i]
            top[j][i] = bm.verts.new((x, -zn, sy + thick(u, v, x, zn) - rt[1]))
    for j in range(nv - 1):
        for i in range(nu - 1):
            bm.faces.new((top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i]))
    # skirt: boundary ring pushed down into the roof
    ring = [top[0][i] for i in range(nu)] + [top[j][nu - 1] for j in range(1, nv)] + \
        [top[nv - 1][i] for i in range(nu - 2, -1, -1)] + [top[j][0] for j in range(nv - 2, 0, -1)]
    low = []
    for vtx in ring:
        c = vtx.co
        low.append(bm.verts.new((c.x * 1.01, c.y * 1.01, c.z - Tmin - 0.02)))
    n = len(ring)
    for i in range(n):
        bm.faces.new((ring[i], low[i], low[(i + 1) % n], ring[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    cap = F.from_bm(bm, 'cap', 'snow', True)
    # make sure normals point up
    if sum(p.normal.z for p in cap.data.polygons) < 0:
        F.recalc(cap)
    P = [cap]
    # soft drips over the front / rear edges and sides
    picks = [(nv - 1, int(nu * 0.28)), (nv - 1, int(nu * 0.7)), (0, int(nu * 0.4)),
             (int(nv * 0.45), 0), (int(nv * 0.65), nu - 1)]
    if stem == 'kart-oobi':
        picks = []
    ds = max(0.45, min(1.0, w / 0.93)) if stem not in ('kart-oobi',) else 0.4
    for j, i in picks:
        u, v, x, zn, sy = G[j][i]
        out = Vector((u if abs(u) > 0.99 else 0, -(v if abs(v) > 0.99 else 0), 0))
        p = Vector((x, -zn, sy - rt[1])) + out * 0.004 * ds + Vector((0, 0, -0.004 * ds))
        P.append(F.sphere(p, (0.045 * ds, 0.045 * ds, 0.05 * ds), 'snow', 9, 6))
    K.export(P, 'roof_snow_cap_' + stem)


def _loop_points(hw, hl, k=0.3, n=240):
    """closed rounded-rect boundary (u,v space walk) -> list of (x, zn) native."""
    pts = []
    side = n // 4
    for s in range(4):
        for i in range(side):
            t = -1 + 2 * i / side
            u, v = [(t, -1), (1, t), (-t, 1), (-1, -t)][s]
            x = u * hw * (1 - k + k * math.sqrt(1 - v * v / 2))
            zn = v * hl * (1 - k + k * math.sqrt(1 - u * u / 2))
            pts.append((x, zn))
    return pts


def _resample(pts, N):
    seg = [math.dist(pts[i], pts[(i + 1) % len(pts)]) for i in range(len(pts))]
    L = sum(seg)
    out, acc, i = [], 0.0, 0
    for k in range(N):
        target = L * k / N
        while acc + seg[i] < target:
            acc += seg[i]
            i += 1
        f = (target - acc) / seg[i]
        a, b = pts[i], pts[(i + 1) % len(pts)]
        out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    return out, L


def string_lights(stem, w, l, surf_fn, colors, sb=1.0):
    K.fresh()
    hw, hl = w / 2 + 0.004, l / 2 + 0.004
    loop = _loop_points(hw, hl)
    L0 = sum(math.dist(loop[i], loop[(i + 1) % len(loop)]) for i in range(len(loop)))
    N = max(12, min(26, int(round(L0 / (0.13 * max(sb, 0.6))))))
    st, L = _resample(loop, 2 * N)
    cable, bulbs = [], []
    for k, (x, zn) in enumerate(st):
        inner = surf_fn(x * 0.96, zn * 0.96)
        outward = Vector((x / hw, -zn / hl, 0))
        if outward.length < 1e-6:
            outward = Vector((1, 0, 0))
        outward.normalize()
        p = Vector((x, -zn, inner + 0.012 * sb))
        if k % 2:
            p += outward * 0.012 * sb + Vector((0, 0, -0.016 * sb))
        else:
            bulbs.append((p.copy(), outward))
        cable.append(p)
    cable.append(cable[0])
    P = [F.tube(cable, 0.0075 * sb, 'wire', sides=3, cap=False)]
    for i, (p, o) in enumerate(bulbs):
        d = (o * 0.85 + Vector((0, 0, -0.55))).normalized()
        sock = F.cyl((0, 0, 0), 0.011 * sb, 0.022 * sb, 'wire', 5, cap=False)
        K.orient(sock, p + d * 0.011 * sb, d)
        P.append(sock)
        b = F.sphere((0, 0, 0), (0.018 * sb, 0.018 * sb, 0.028 * sb), colors[i % len(colors)], 6, 3)
        K.orient(b, p + d * 0.04 * sb, d)
        P.append(b)
    K.export(P, stem)


def per_body(which=('caps', 'lights')):
    import attach_points as AP
    ap = json.load(open(AP_PATH))
    for stem in AP.SPEC:
        bvh, _, _ = AP.build(stem)
        a = ap[stem]
        rt = a['roof_top']
        if 'caps' in which:
            snow_cap(stem, ap, bvh)
        if 'lights' in which:
            w, l = a['roof_size']

            def surf(x, zn, rt=rt, bvh=bvh):
                h = bvh.ray_cast(Vector((rt[0] + x, 10.0, rt[2] + zn)), Vector((0, -1, 0)))
                return max(h[0].y if h[0] else rt[1], rt[1] - 0.07) - rt[1]
            sb = max(0.45, min(1.1, w / 0.93))
            string_lights('string_lights_roof_' + stem, w, l, surf,
                          ['bulb_red', 'bulb_gold', 'bulb_green', 'bulb_blue'], sb)


def generic_lights():
    string_lights('string_lights_roof', 1.0, 1.0, lambda x, z: 0.0, ['bulb'], 1.0)


KITS = {
    'antlers': antlers, 'red_nose': red_nose, 'wreath_grille': wreath_grille,
    'roof_rack_presents': roof_rack_presents, 'candy_antenna': candy_antenna,
    'string_lights_roof': generic_lights,
    'hood_scoop': hood_scoop, 'chrome_exhaust_twin': chrome_exhaust_twin, 'snow_chain_ring': snow_chain_ring,
    'lift_kit_springs': lift_kit_springs, 'spoiler_wing': spoiler_wing, 'roof_light_bar': roof_light_bar,
    'bullbar': bullbar,
    'caps': lambda: per_body(('caps',)), 'lights': lambda: per_body(('lights',)),
}

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else list(KITS)
    for name in argv:
        KITS[name]()
    print('\n'.join(['[kit-report]'] + K.REPORT))
