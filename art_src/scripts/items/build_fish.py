"""REPLACED (art2 seat, 2026-11-11): the six fish now come from art_src/scripts/fish/fish.py (same files, size, origin).
Do not run the fish group of build_items.py: it would put the old cartoon fish back.

Big Head Ranch - caught fish + junk, shown in the hand.
Blender space: body along +Z (head up), origin = tail base (grip), dorsal side +X, flanks face +-Y
(Godot: body up +Y, flanks face +-Z).  Imported by build_items.py (group 'fish').
"""
import bpy, sys, os, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itemlib as I
from itemlib import F, P, sphere, rbox, cyl, cyl_between, lathe, tube, torus, lathe_m, lobe


class Body:
    """Cartoon fish body: elliptic sections (dorsal half-height hu, ventral hd, half-thickness w)."""

    def __init__(s, L, H, W, tm=0.55, pe=0.22, nose=1.0, hump=1.0, belly=0.9, bend=0.02, wexp=0.7,
                 n=16, angles=None):
        s.L, s.H, s.W, s.tm, s.pe, s.nose = L, H, W, tm, pe, nose
        s.hump, s.belly, s.bend, s.wexp = hump, belly, bend, wexp
        s.ts = [1 - (1 - i / n) ** 1.35 for i in range(n)]
        s.angles = [math.radians(a) for a in angles] if angles else [2 * math.pi * i / 12 for i in range(12)]

    def sh(s, t):
        if t >= s.tm:
            u = (t - s.tm) / (1 - s.tm)
            return max(0.0, 1 - u * u) ** (0.5 * s.nose)
        u = max(t, 0.0) / s.tm
        return s.pe + (1 - s.pe) * math.sin(u * math.pi / 2) ** 1.4

    def hu(s, t):
        return s.H * s.hump * s.sh(t)

    def hd(s, t):
        return s.H * s.belly * s.sh(t)

    def w(s, t):
        return s.W * max(s.sh(t), 1e-4) ** s.wexp

    def xc(s, t):
        return s.bend * s.L * math.sin(math.pi * t)

    def pt(s, t, a, side=1):
        c = math.cos(a)
        h = s.hu(t) if c >= 0 else s.hd(t)
        return Vector((s.xc(t) + h * c, side * s.w(t) * math.sin(a), t * s.L))

    def nrm(s, t, a, side=1):
        c = math.cos(a)
        h = s.hu(t) if c >= 0 else s.hd(t)
        return Vector((c / max(h, 1e-5), side * math.sin(a) / max(s.w(t), 1e-5), 0)).normalized()

    def on_flank(s, t, dx, side=1, lift=0.0008):
        """Surface point at height dx (dorsal +) on the flank."""
        h = s.hu(t) if dx >= 0 else s.hd(t)
        k = max(0.0, 1 - (dx / max(h, 1e-5)) ** 2)
        return Vector((s.xc(t) + dx, side * (s.w(t) * math.sqrt(k) + lift), t * s.L))

    def build(s, m):
        import bmesh
        bm = bmesh.new()
        rings = [[bm.verts.new((s.xc(0), 0, -0.035 * s.L))]]
        for t in s.ts:
            rings.append([bm.verts.new(s.pt(t, a)) for a in s.angles])
        rings.append([bm.verts.new((s.xc(1), 0, s.L))])
        N = len(s.angles)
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
        return F.from_bm(bm, 'fishbody', m, True)

    def ta(s, c):
        """(t, angle_deg) of a point near the body surface."""
        t = min(max(c.z / s.L, 0.0), 1.0)
        dx = c.x - s.xc(t)
        h = s.hu(t) if dx >= 0 else s.hd(t)
        return t, math.degrees(math.atan2(abs(c.y) / max(s.w(t), 1e-5), dx / max(h, 1e-5)))

    def ring_index(s, t):
        j = 0
        for k, tt in enumerate(s.ts):
            if t >= tt:
                j = k
        return j


def fish(B, mats, er=0.4, tail=1.0, dorsal=((0.55, 0.22, 0.12),), pect=0.14, lips=True, gill=True, smile=False,
         t_eye=0.82, a_eye=55, tail_spread=0.8, fin_t=0.3):
    """Generic cartoon fish. Returns parts list and the body object (for painting)."""
    o = []
    body = B.build(mats['body'])
    if mats.get('back'):
        P.paint_where(body, mats['back'], lambda c, n: B.ta(c)[1] < 60)
    if mats.get('belly'):
        P.paint_where(body, mats['belly'], lambda c, n: B.ta(c)[1] > 118)
    o.append(body)
    L, H, W = B.L, B.H, B.W
    T = max(0.006, fin_t * W)
    fm = mats.get('fin', 'fin')
    # tail fin below the grip
    base = Vector((B.xc(0), 0, -0.02 * L))
    for sx in (-1, 1):
        o.append(lobe(base, (sx * tail_spread, 0, -1), 0.27 * L * tail, 0.2 * L * tail, T, (0, 1, 0), fm,
                      fan=0.35))
    o.append(lobe(base, (0, 0, -1), 0.15 * L * tail, 0.1 * L, T, (0, 1, 0), fm, fan=0.5))
    # dorsal fin lobes (t, length, width as fractions of L)
    dm = mats.get('dorsal', fm)
    for t, ln, wd in dorsal:
        b = B.pt(t, 0) - Vector((0.25 * B.hu(t), 0, 0))
        o.append(lobe(b, (1, 0, -0.6), ln * L, wd * L, T, (0, 1, 0), dm, fan=0.45))
    # anal fin
    b = B.pt(0.27, math.pi) + Vector((0.25 * B.hd(0.27), 0, 0))
    o.append(lobe(b, (-1, 0, -0.7), 0.11 * L, 0.07 * L, T, (0, 1, 0), mats.get('lower', fm), fan=0.5))
    # pectoral fins
    for side in (-1, 1):
        b = B.pt(0.66, math.radians(115), side) - B.nrm(0.66, math.radians(115), side) * 0.25 * W
        o.append(lobe(b, (-0.35, side * 0.55, -0.8), pect * L, 0.075 * L, T * 0.9, (1, 0, 0.2),
                      mats.get('lower', fm), fan=0.5))
    # eyes: one small plain dark eye a side (full-version art rule: no whites, no shine, no googly)
    eer = er * H * 0.36
    for side in (-1, 1):
        a = math.radians(a_eye)
        Pp = B.pt(t_eye, a, side)
        N = B.nrm(t_eye, a, side)
        o.append(sphere(Pp - N * eer * 0.5, eer, 'pupil', 8, 5))
    # gill arcs
    if gill:
        for side in (-1, 1):
            pts = []
            for k in range(5):
                sgm = -1 + 2 * k / 4
                tt = 0.69 - 0.035 * (1 - sgm * sgm)
                pts.append(B.on_flank(tt, (sgm * 0.5 + 0.0) * B.hu(tt) if sgm > 0 else sgm * 0.5 * B.hd(tt), side))
            o.append(tube(pts, max(0.0018, 0.03 * H), mats.get('gill', mats.get('back', 'dark')), 4))
    # lips + smile
    if lips:
        o.append(sphere((B.xc(1) - 0.02 * H, 0, L - 0.006 * L), (0.16 * H, 0.75 * W, 0.07 * H), 'lips', 8, 5))
    if smile:
        for side in (-1, 1):
            pts = [B.on_flank(t, dx * H, side, 0.0012) for t, dx in ((0.985, -0.02), (0.955, -0.05), (0.925, 0.0),
                                                                    (0.905, 0.09))]
            o.append(tube(pts, max(0.0018, 0.032 * H), 'mouth', 4))
    return o, body


def speckles(B, o, n, m, rng, tr=(0.25, 0.85), ar=(25, 110), r=0.006, seed=1, both=True):
    rnd = random.Random(seed)
    for side in ((-1, 1) if both else (1,)):
        for k in range(n):
            t = rnd.uniform(*tr)
            a = math.radians(rnd.uniform(*ar))
            Pp = B.pt(t, a, side)
            N = B.nrm(t, a, side)
            sp = sphere((0, 0, 0), (r * rnd.uniform(0.8, 1.2), r * rnd.uniform(0.7, 1.0), r * 0.35), m, 5, 3)
            I.axis_to(sp, Pp + N * r * 0.05, N)
            o.append(sp)


def fish_minnow():
    B = Body(0.15, 0.03, 0.016, tm=0.55, pe=0.26, bend=0.03)
    o, body = fish(B, {'body': 'minnow', 'back': 'minnowback', 'belly': 'silver', 'fin': 'fin',
                       'gill': 'minnowback'}, er=0.56, dorsal=((0.5, 0.2, 0.11),), pect=0.16, t_eye=0.8, a_eye=50)
    return o


def fish_perch():
    B = Body(0.23, 0.056, 0.027, tm=0.5, pe=0.2, hump=1.15, belly=0.85, bend=0.025)
    o, body = fish(B, {'body': 'perch', 'back': 'perchback', 'belly': 'troutbelly', 'fin': 'goldfin',
                       'dorsal': 'perchback', 'lower': 'goldfin', 'gill': 'perchback'},
                   er=0.42, dorsal=((0.62, 0.17, 0.12), (0.4, 0.15, 0.1)), t_eye=0.8)

    def stripe(c, n):
        t, a = B.ta(c)
        return a < 120 and B.ring_index(t) in (2, 4, 6, 8) and 0.12 < t < 0.68
    P.paint_where(body, 'perchstripe', stripe)
    return o


def fish_trout():
    B = Body(0.32, 0.057, 0.029, tm=0.55, pe=0.24, bend=0.025, n=14)
    o, body = fish(B, {'body': 'trout', 'back': 'troutback', 'belly': 'troutbelly', 'fin': 'tan',
                       'gill': 'troutback'}, er=0.4, dorsal=((0.55, 0.15, 0.1),), t_eye=0.82)
    speckles(B, o, 4, 'darkbrown', None, r=0.006, seed=3)
    speckles(B, o, 1, 'red', None, tr=(0.3, 0.7), ar=(70, 100), r=0.005, seed=9)
    return o


def fish_rainbow():
    B = Body(0.34, 0.06, 0.03, tm=0.55, pe=0.24, bend=0.025, n=15,
             angles=[0, 40, 72, 108, 140, 180, 220, 252, 288, 320])
    o, body = fish(B, {'body': 'rainbow', 'back': 'rainbowback', 'belly': 'silver', 'fin': 'fin',
                       'gill': 'stripe'}, er=0.38, dorsal=((0.55, 0.15, 0.1),), t_eye=0.82)
    P.paint_where(body, 'stripe', lambda c, n: 72 < B.ta(c)[1] < 108 and 0.04 < c.z / B.L < 0.93)
    speckles(B, o, 4, 'dark', None, tr=(0.15, 0.75), ar=(15, 65), r=0.0045, seed=5)
    return o


def fish_pike():
    B = Body(0.50, 0.068, 0.04, tm=0.6, pe=0.36, nose=1.8, hump=0.95, belly=0.95, bend=0.02, wexp=0.45, n=16)
    o, body = fish(B, {'body': 'pike', 'back': 'pikeback', 'belly': 'troutbelly', 'fin': 'pikeback',
                       'gill': 'pikeback'}, er=0.5, dorsal=((0.2, 0.13, 0.08),), pect=0.1, lips=False,
                   smile=False, t_eye=0.8, a_eye=40, tail=0.75)
    speckles(B, o, 4, 'pikespot', None, tr=(0.15, 0.62), ar=(45, 115), r=0.0085, seed=11)
    # long toothy grin
    for side in (-1, 1):
        line = [(0.997, -0.06), (0.97, -0.2), (0.93, -0.22), (0.89, -0.1), (0.87, 0.12)]
        pts = [B.on_flank(t, dx * B.H, side, 0.001) for t, dx in line]
        o.append(tube(pts, 0.0042, 'mouth', 5))
        for t, dx in ((0.972, -0.2), (0.952, -0.21), (0.932, -0.22), (0.912, -0.17), (0.893, -0.11)):
            b = B.on_flank(t, dx * B.H + 0.0045, side, 0.002)
            tooth = cyl((0, 0, 0), 0.0045, 0.012, 'teeth', 4, r2=0.0)
            I.axis_to(tooth, b + Vector((-0.004, 0, 0)), (-1, side * 0.35, 0))
            o.append(tooth)
    return o


def fish_golden():
    B = Body(0.22, 0.085, 0.042, tm=0.45, pe=0.2, hump=1.08, belly=1.0, bend=0.03, nose=0.9, n=14)
    o, body = fish(B, {'body': 'goldfish', 'back': 'goldfin', 'belly': 'goldbelly', 'fin': 'goldfin',
                       'gill': 'goldfin'}, er=0.34, tail=1.35, dorsal=((0.55, 0.28, 0.16),), pect=0.18,
                   t_eye=0.8, tail_spread=0.95, gill=False)
    # shiny glints
    for side in (-1, 1):
        for t, a, r in ((0.55, 50, 0.012),):
            Pp, N = B.pt(t, math.radians(a), side), B.nrm(t, math.radians(a), side)
            g = sphere((0, 0, 0), (r * 0.45, r, r * 0.2), 'shine', 5, 3)
            I.axis_to(g, Pp, N)
            o.append(g)
    # jingle bell hanging off the dorsal fin tip
    t = 0.55
    b = B.pt(t, 0) - Vector((0.25 * B.hu(t), 0, 0))
    d = Vector((1, 0, -0.6)).normalized()
    tip = b + d * 0.28 * B.L * 0.9
    bc = tip + Vector((0.006, 0, -0.03))
    o.append(torus((0, 0, 0), 0.006, 0.0018, 'bell', 6, 3))
    F.xform(o[-1], tip + Vector((0.003, 0, -0.008)), (90, 0, 0))
    o.append(sphere(bc, 0.017, 'bell', 10, 6))
    o.append(P.soft_box((0, 0, 0), (0.024, 0.004, 0.0035), 'dark', r=0.0015, seg=1))
    F.xform(o[-1], bc + Vector((0, 0, -0.008)), (0, 0, 90))
    o.append(sphere(bc + Vector((0, 0, -0.013)), 0.0035, 'dark', 5, 3))
    kc = tip + Vector((0.004, 0.0, -0.002))
    for sy in (-1, 1):
        o.append(sphere(kc + Vector((0, sy * 0.009, 0.002)), (0.004, 0.009, 0.006), 'red', 6, 3,
                        rot=(sy * 20, 0, 0)))
    o.append(sphere(kc, 0.0045, 'red', 6, 3))
    return o


def junk_mitten():
    o = []
    cuff = lathe([(0, -0.02), (0.04, -0.02), (0.043, -0.012), (0.043, 0.03), (0.04, 0.04), (0, 0.038)], 'fleece', 16,
                 radial=lambda i, j, a: 1 + 0.07 * (i % 2))
    F.xform(cuff, scale=(1, 0.62, 1))
    o.append(cuff)

    def droop(v, S):
        z = v.z
        k = max(0.0, (z + 0.02) / 0.09)
        v.x += 0.045 * k * k
        v.z -= 0.012 * k * k
        v.y *= 1 - 0.1 * k
        return v
    hand = P.soft_box((0, 0, 0), (0.10, 0.048, 0.13), 'mitten', r=0.024, seg=2, cuts=(1, 0, 4), fn=droop)
    F.xform(hand, (0, 0, 0.095))
    P.paint_where(hand, 'white', lambda c, n: 0.07 < c.z < 0.092)
    o.append(hand)
    th = P.ctube([(-0.04, 0, 0.075), (-0.066, 0, 0.1), (-0.07, 0, 0.122)], [0.019, 0.017, 0.015], 'mitten',
                 sides=8, n=2)
    for p in th:
        F.deform(p, lambda v: Vector((v.x, v.y * 0.75, v.z)))
    o += th
    # snowflake stitch on the front
    for k in range(3):
        a = math.pi * k / 3
        d = Vector((math.cos(a), 0, math.sin(a))) * 0.014
        c = Vector((0.004, 0.026, 0.12))
        o.append(tube([c - d, c + d], 0.0022, 'white', 4))
    # seaweed draped over + drips
    o += P.ctube([(-0.02, 0.03, 0.14), (0.01, 0.034, 0.165), (0.04, 0.03, 0.17), (0.07, 0.012, 0.15),
                  (0.08, 0.0, 0.11)], 0.0045, 'seaweed', sides=5, n=2)
    o.append(lobe((0.08, 0.0, 0.112), (0.15, 0.1, -1), 0.04, 0.02, 0.004, (0, 1, 0), 'seaweed'))
    for p, r in (((0.088, 0.0, 0.05), 0.007), ((0.06, 0.012, 0.03), 0.005)):
        dr = sphere(p, (r, r, r * 1.4), 'water', 8, 6)
        F.deform(dr, lambda v, p=p, r=r: Vector((p[0] + (v.x - p[0]) * (1 - max(0, v.z - p[2]) / (r * 1.6)),
                                                 p[1] + (v.y - p[1]) * (1 - max(0, v.z - p[2]) / (r * 1.6)), v.z)))
        o.append(dr)
    return o


def junk_boot():
    o = []
    # built upright (sole at z=0, toe toward +Y), then flipped upside down
    o.append(rbox((0, 0.05, 0.045), (0.112, 0.25, 0.09), 'sole', p=0.5, seg=16, ring=8))
    for k in range(5):
        o.append(P.soft_box((0, -0.04 + 0.045 * k, 0.0035), (0.094, 0.016, 0.012), 'sole', r=0.0045, seg=1))
    o.append(lathe([(0, 0.05), (0.052, 0.05), (0.055, 0.12), (0.054, 0.2), (0.056, 0.255), (0, 0.255)], 'boot', 14))
    F.xform(o[-1], scale=(1, 1.1, 1))
    up = rbox((0, 0.08, 0.085), (0.096, 0.18, 0.08), 'boot', p=0.55, seg=14, ring=8)
    o.append(up)
    cuff = torus((0, 0, 0.258), 0.056, 0.02, 'fleece', 14, 6)
    F.xform(cuff, scale=(1, 1.1, 1))
    o.append(cuff)
    o.append(lathe([(0, 0.255), (0.046, 0.255), (0.046, 0.262), (0, 0.262)], 'dark', 14))
    F.xform(o[-1], scale=(1, 1.1, 1))
    for z in (0.135, 0.17, 0.205):
        for sx in (-1, 1):
            o.append(tube([(sx * 0.024, 0.062, z), (-sx * 0.024, 0.062, z + 0.03)], 0.0035, 'fleece', 4))
    o.append(P.soft_box((0.0, 0.16, 0.1), (0.05, 0.02, 0.04), 'tan', r=0.006, seg=1, rot=(35, 0, 12)))
    # flip: rotate 180 deg about Y (sole goes up, toe stays +Y)
    for p in o:
        F.xform(p, rot=(0, 180, 0))
        F.xform(p, rot=(0, 0, -90))
    # seaweed + drips hanging below the opening, where it is held
    o += P.ctube([(0.04, -0.03, -0.2), (0.065, -0.04, -0.24), (0.07, -0.05, -0.29)], 0.0045, 'seaweed', sides=5, n=2)
    o.append(lobe((0.07, -0.05, -0.288), (0.2, 0.0, -1), 0.04, 0.022, 0.004, (0, 1, 0), 'seaweed'))
    for p, r in (((-0.02, -0.03, -0.29), 0.007), ((0.035, 0.0, -0.285), 0.005)):
        o.append(sphere(p, (r, r, r * 1.3), 'water', 8, 6))
    return o, (0, 0, -0.258)


FISH = [
    ('fish_minnow', fish_minnow, 'Pinch the tail base (origin); fish hangs/points up +Y'),
    ('fish_perch', fish_perch, 'Pinch the tail base (origin); fish points up +Y'),
    ('fish_trout', fish_trout, 'Fist round the tail base (origin); fish points up +Y'),
    ('fish_rainbow', fish_rainbow, 'Fist round the tail base (origin); fish points up +Y'),
    ('fish_pike', fish_pike, 'Fist round the tail base (origin); long fish points up +Y (0.6 m: show off with 2 hands)'),
    ('fish_golden', fish_golden, 'Fist round the tail base (origin); round carp points up +Y, bell on the dorsal fin'),
]


def build_fish(names=None):
    for stem, fn, grip in FISH:
        if names and stem not in names:
            continue
        parts = fn()
        hold = 'two_hands' if stem == 'fish_pike' else 'one_hand_up'
        I.finish(parts, stem, 'fish', (0, 0, 0), grip, hold, {'bite_dir': None})
    if not names or 'junk_mitten' in names:
        I.finish(junk_mitten(), 'junk_mitten', 'fish', (0, 0, 0.0),
                 'Pinch the ribbed cuff (origin); soggy mitten flops up +Y', 'one_hand_up', {'junk': True})
    if not names or 'junk_boot' in names:
        parts, gp = junk_boot()
        I.finish(parts, 'junk_boot', 'fish', gp,
                 'Fist round the fleece cuff (origin); boot is upside down, sole up +Y, toe toward +X',
                 'one_hand_up', {'junk': True})
