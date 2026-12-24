"""Big Head Ranch - new ranch species (sheep, duck, rabbit, ...). Same family and part layout as
build_animals.py (body / head / leg + sockets json, big head, glossy eyes, stubby legs), plus an
optional extra part per animal (the sheep's wool coat) that the game can show, hide or scale.
Blender Z-up, animals face -Y. Run:
  blender --background --factory-startup --python build_animals2.py [-- sheep duck rabbit]
  ... -- babies          (young versions of all seven species: <animal>_baby_*.glb)
  ... -- chicken_baby    (one of them)
Outputs assets/models/animals/<animal>_{body,head,leg}.glb (+ <animal>_coat.glb) + <animal>_sockets.json
"""
import bpy, sys, os, json, math, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_animals as A
F = A.F
from farmlib import sphere, box, cyl, lathe, tube, torus, leaf
from build_animals import (qbox, bvh_of, hit, ydir, face_to, axis_to, eye, eyes, cheeks, brow, decal,
                           stubby_leg, bird_leg, lashes, drop)

F.PALETTE.update({
    'wool': (0.98, 0.93, 0.80),
    'woolshort': (0.97, 0.87, 0.78),
    'sheepface': (0.30, 0.26, 0.28),
    'sheepmuzzle': (0.47, 0.41, 0.42),
    'duck': (1.00, 0.86, 0.30),
    'duckwing': (0.98, 0.76, 0.20),
    'bill': (1.00, 0.56, 0.16),
    'bunny': (0.80, 0.66, 0.52),
    'bunnylight': (0.99, 0.96, 0.90),
    'earpink': (1.00, 0.72, 0.76),
})


# ------------------------------------------------------------------ helpers
def fluff(C, radii, n, r0, r1, m='wool', seed=1, skip=None, seg=11, ring=6, push=0.55):
    """Cloud of soft balls sitting on an ellipsoid (Fibonacci spiral, deterministic)."""
    rnd = random.Random(seed)
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        rr = math.sqrt(max(0.0, 1 - z * z))
        a = i * ga
        d = Vector((math.cos(a) * rr, math.sin(a) * rr, z))
        r = rnd.uniform(r0, r1)
        if skip and skip(d):
            continue
        P = Vector(C) + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2]))
        # centre a bit inside the surface: reads as a soft bump, not a grape
        out.append(sphere(P - d * r * (1 - push), r, m, seg, ring))
    return out


def extra(name, key, objs, pivot, body_back=None):
    """Optional extra part (pivot = its own centre) exported as <name>_<key>.glb + socket entry."""
    if BABY is not None:   # the baby's extra part follows the reshaped body
        name += '_baby'
        recolour(objs, BABY.get('recolour', {}))
        for o in objs:
            o.data.transform(BABY_XF)
            o.data.update()
        pivot = tuple(BABY_XF @ Vector(pivot))
        if body_back is not None:
            body_back = (BABY_XF @ Vector((0, body_back, 0))).y
    stem = '%s_%s' % (name, key)
    ob = F.join(objs, stem)
    mn, mx = F.bbox(ob)
    F.set_pivot(ob, pivot)
    F.finish(ob, 'animals', stem, limit=A.LIMIT)
    p = os.path.join(F.OUT['animals'], name + '_sockets.json')
    with open(p) as f:
        s = json.load(f)
    s[key] = F.blender_to_godot(pivot)
    s['size'][0] = round(max(s['size'][0], mx.x - mn.x), 3)
    if body_back is not None and mx.y > body_back:
        s['size'][2] = round(s['size'][2] + mx.y - body_back, 3)
    with open(p, 'w') as f:
        json.dump(s, f, indent=1)
    F.REPORT.append('%s sockets %s' % (name, json.dumps(s)))
    ob.location = pivot
    return ob


# ------------------------------------------------------------------ sheep: a walking cloud with a dark face
def sheep():
    L = 0.18
    BC = Vector((0, 0.05, 0.36))
    # the shorn sheep underneath (what you see right after shearing)
    bod = qbox(BC, (0.40, 0.62, 0.39), 'woolshort', 0.8, 6)
    body = [bod, leaf((0, 0.33, 0.43), (0, 0.8, -0.45), 0.10, 0.06, 'woolshort', thick=0.6, curl=0.4,
                      seg=8, ring=5)]
    body_back = max(F.bbox(o)[1].y for o in body)
    # the wool coat: a cloud
    CC = Vector((0, 0.06, 0.41))
    cr = (0.262, 0.365, 0.245)
    coat = [qbox(CC, (cr[0] * 2, cr[1] * 2, cr[2] * 2), 'wool', 1.0, 6)]
    coat += fluff(CC, cr, 30, 0.098, 0.132, 'wool', seed=7, skip=lambda d: d.z < -0.5)
    coat.append(sphere((0, 0.455, 0.47), 0.078, 'wool', 9, 5))  # tail puff
    for x, y, z, r in ((0, -0.21, 0.585, 0.105), (-0.1, -0.235, 0.545, 0.098), (0.1, -0.235, 0.545, 0.098)):
        coat.append(sphere((x, y, z), r, 'wool', 9, 5))  # woolly collar behind the head
    neck = (0, -0.25, 0.50)
    HC = Vector((0, -0.40, 0.63))
    hd = qbox(HC, (0.30, 0.31, 0.29), 'sheepface', 0.95, 6)
    head = [sphere(neck, (0.105, 0.11, 0.11), 'woolshort', 9, 5), hd]
    bvh = bvh_of(hd)
    MC = Vector((0, -0.535, 0.582))
    mz = qbox(MC, (0.205, 0.17, 0.155), 'sheepmuzzle', 0.9, 5)
    head.append(mz)
    mb = bvh_of(mz)
    P, N = hit(mb, MC, ydir(0, 24))
    head.append(face_to(sphere((0, 0, 0), (0.036, 0.015, 0.023), 'darkpink', 10, 6), P - N * 0.004, N))
    P2, N2 = hit(mb, MC, ydir(0, -8))
    head.append(tube([P - N * 0.002 + Vector((0, 0, -0.012)), P2 + N2 * 0.003], [0.005, 0.005], 'sheepface', 5))
    sm = []
    for k in range(5):  # little smile
        Pk, Nk = hit(mb, MC, ydir(-26 + 13 * k, -10 - 9 * math.sin(k / 4 * math.pi)))
        sm.append(Pk + Nk * 0.003)
    head.append(tube(sm, [0.005, 0.0065, 0.007, 0.0065, 0.005], 'sheepface', 5))
    for s in (-1, 1):  # ears sticking out sideways, a little droopy
        head.append(leaf((s * 0.135, -0.385, 0.675), (s * 1.0, 0.05, -0.16), 0.17, 0.09, 'sheepface',
                         thick=0.42, curl=0.4, seg=10, ring=6))
    # wool cap
    for x, y, z, r in ((0, -0.385, 0.775, 0.092), (-0.078, -0.37, 0.752, 0.07), (0.078, -0.37, 0.752, 0.07),
                       (0, -0.455, 0.772, 0.058), (0, -0.305, 0.74, 0.082)):
        head.append(sphere((x, y, z), r, 'wool', 9, 5))
    eyes(bvh, HC, 28, 11, 0.056, head, pupil=0.6, sink=0.4)
    cheeks(bvh, HC, 57, -14, 0.034, head)
    hips = [(-0.10, -0.12, L), (0.10, -0.12, L), (-0.10, 0.24, L), (0.10, 0.24, L)]
    leg = stubby_leg(L, 0.05, 'sheepface', 'black', 0.045, seg=10, bulge=1.12)
    s = A.build('sheep', body, head, leg, neck, hips, L)
    extra('sheep', 'coat', coat, CC, body_back)
    return s


# ------------------------------------------------------------------ duck: a yellow bath duck on orange paddles
def duck_leg(L, r=0.013, m='bill'):
    """Short leg + one flat webbed paddle (pivot at the hip, sole at z=-L)."""
    o = [tube([(0, 0, 0.02), (0, 0, -L + 0.012)], [r, r * 1.1], m, 7)]
    o.append(sphere((0, 0, -L + 0.014), r * 1.5, m, 8, 5))
    web = sphere((0, 0, 0), (0.05, 0.05, 0.011), m, 12, 6)

    def paddle(v):  # narrow heel, three soft toe points at the front
        t = (0.05 - v.y) / 0.10          # 0 = heel, 1 = toe end
        w = 0.42 + 0.72 * t
        a = v.x / 0.05
        scallop = 1.0 + 0.16 * math.cos(a * math.pi * 2.0) * max(0.0, t - 0.5) * 2.0
        return Vector((v.x * w, (v.y - 0.05) * scallop + 0.05, v.z))
    F.deform(web, paddle)
    F.xform(web, (0, -0.032, -L + 0.009))
    o.append(web)
    for ob in o:
        F.deform(ob, lambda v: Vector((v.x, v.y, max(v.z, -L))))
    return o


def duck():
    L = 0.065
    BC = Vector((0, 0.045, 0.205))
    bod = qbox(BC, (0.30, 0.40, 0.27), 'duck', 1.0, 6)

    def boat(v):  # chest forward and low, back end lifting into the tail
        t = (v.y - BC.y) / 0.20
        up = 0.055 * max(0.0, t) ** 2 - 0.012 * max(0.0, -t)
        return Vector((v.x * (1.0 - 0.16 * max(0.0, t)), v.y, v.z + up))
    F.deform(bod, boat)
    body = [bod]
    for s in (-1, 1):  # folded wings, a shade deeper yellow
        w = sphere((0, 0, 0), (0.03, 0.125, 0.075), 'duckwing', 10, 6)
        F.xform(w, (s * 0.142, 0.07, 0.225), (-14, s * -8, s * -9))
        body.append(w)
        body.append(leaf((s * 0.135, 0.14, 0.235), (s * 0.12, 0.9, 0.42), 0.10, 0.07, 'duckwing',
                         thick=0.5, curl=-0.3, seg=8, ring=5))
    # the cheeky up-turned tail
    body.append(leaf((0, 0.20, 0.265), (0, 0.62, 0.78), 0.125, 0.10, 'duck', thick=0.62, curl=-0.5,
                     seg=9, ring=6))
    for a in (-1, 1):
        body.append(leaf((a * 0.035, 0.20, 0.26), (a * 0.35, 0.62, 0.62), 0.095, 0.075, 'duck',
                         thick=0.6, curl=-0.4, seg=8, ring=5))
    neck = (0, -0.075, 0.30)
    HC = Vector((0, -0.105, 0.435))
    hr = (0.132, 0.126, 0.127)
    hd = qbox(HC, (hr[0] * 2, hr[1] * 2, hr[2] * 2), 'duck', 1.0, 6)
    head = [sphere(neck, (0.075, 0.075, 0.07), 'duck', 9, 5), hd]
    bvh = bvh_of(hd)
    # flat spoon bill, a little wider at the tip, with a soft smile line between the halves
    BL = Vector((0, HC.y - 0.158, HC.z - 0.034))
    for dz, sz, col, ln in ((0.008, 0.030, 'bill', 0.150), (-0.014, 0.020, 'duckwing', 0.118)):
        b = qbox((0, 0, 0), (0.118, ln, sz), col, 0.85, 5)

        def spoon(v, ln=ln):
            t = (ln / 2 - v.y) / ln       # 0 = at the face, 1 = tip
            return Vector((v.x * (0.80 + 0.36 * t), v.y, v.z + 0.016 * t * t))
        F.deform(b, spoon)
        F.xform(b, (BL.x, BL.y + (0.150 - ln) / 2, BL.z + dz))
        head.append(b)
    for s in (-1, 1):  # nostrils
        head.append(sphere((s * 0.02, BL.y - 0.012, BL.z + 0.0235), (0.0065, 0.009, 0.004), 'black', 6, 4))
    # three little feathers on top
    for a, ln in ((-28, 0.05), (0, 0.068), (28, 0.05)):
        d = Vector((math.sin(math.radians(a)) * 0.6, 0.35, 1.0))
        head.append(leaf((a / 1400.0, HC.y + 0.01, HC.z + hr[2] - 0.012), d, ln, 0.03, 'duckwing',
                         thick=0.7, curl=0.5, seg=7, ring=5))
    eyes(bvh, HC, 33, 15, 0.05, head, pupil=0.6, sink=0.4, rim='black', rim_r=0.07)
    cheeks(bvh, HC, 60, -9, 0.03, head)
    leg = duck_leg(L)
    hips = [(-0.062, 0.035, L), (0.062, 0.035, L)]
    return A.build('duck', body, head, leg, neck, hips, L)


# ------------------------------------------------------------------ babies
# A baby is the adult builder run again with its parts reshaped before export: adult-only parts
# dropped (comb, horns, udder, big tail fan...), downy colours and fluff, the body shorter and
# rounder, the legs shorter and thinner, the head kept big, and the whole animal brought to a
# newborn's height. Files: <kind>_baby_{body,head,leg}.glb + <kind>_baby_sockets.json (+ _coat),
# the same layout as the adults, so the game builds a baby exactly like an adult.
F.PALETTE.update({
    'chick': (1.00, 0.88, 0.42),
    'duckling': (1.00, 0.92, 0.52),
    'poult': (0.84, 0.66, 0.40),
    'poultlight': (0.95, 0.83, 0.60),
    'lambwool': (1.00, 0.98, 0.92),
})
BABY = None      # the spec while a baby is being built
BABY_XF = None   # body reshaping of the baby just built (an extra part such as the coat follows it)


def mats(ob):
    return [m.name for m in ob.data.materials if m]


def recolour(objs, table):
    for ob in objs:
        for i, m in enumerate(ob.data.materials):
            if m and m.name in table:
                ob.data.materials[i] = F.mat(table[m.name])


def _drop(objs, test):
    """Remove the parts for which test(index, object) is true."""
    keep = []
    for i, ob in enumerate(objs):
        if test(i, ob):
            bpy.data.objects.remove(ob, do_unlink=True)
        else:
            keep.append(ob)
    return keep


def _ell(ob):
    mn, mx = F.bbox(ob)
    return (mn + mx) / 2, (mx - mn) / 2


def _down(body, m, n=14, k=0.36, seed=3, skip=None):
    """Downy fluff: soft bumps all over the main body ball."""
    C, r = _ell(body[0])
    rr = min(r.x, r.y, r.z)
    return fluff(C, r, n, rr * k, rr * k * 1.25, m, seed=seed,
                 skip=skip or (lambda d: d.z < -0.4), seg=8, ring=5, push=0.42)


def _tuft(head, m, n=3, ln=0.06):
    """A few soft feathers / hairs standing up on top of the head ball (head[1])."""
    C, r = _ell(head[1])
    out = []
    for i in range(n):
        a = (i - (n - 1) / 2.0) * 30
        d = Vector((math.sin(math.radians(a)) * 0.6, 0.3, 1.0))
        out.append(leaf((a / 1400.0, C.y + 0.01, C.z + r.z - 0.014), d, ln * (1.0 if a == 0 else 0.75), 0.032,
                        m, thick=0.7, curl=0.5, seg=7, ring=5))
    return out


def _baby_chicken(body, head):
    body = _drop(body, lambda i, o: i in (3, 4, 5))            # no tail feathers yet
    head = _drop(head, lambda i, o: 'comb' in mats(o))         # no comb, no wattle
    body += _down(body, 'chick')
    head += _tuft(head, 'chick')
    return body, head


def _baby_duck(body, head):
    body = _drop(body, lambda i, o: i in (2, 4, 6, 7))         # no wing tips, one tail feather
    head = _drop(head, lambda i, o: i in (6, 8))               # one head feather
    body += _down(body, 'duckling', seed=5)
    return body, head


def _baby_turkey(body, head):
    body = _drop(body, lambda i, o: i in (4, 5))               # the two big colourful fans come with age
    M = Matrix.Translation((0, 0.12, 0.31)) @ Matrix.Scale(0.62, 4) @ Matrix.Translation((0, -0.12, -0.31))
    body[-1].data.transform(M)                                 # a first little brown fan
    body[-1].data.update()
    head = _drop(head, lambda i, o: 'comb' in mats(o))         # no snood, no wattle
    for o in head[1:]:                                         # short neck: the head sits on the shoulders
        o.data.transform(Matrix.Translation((0, 0.025, -0.075)))
        o.data.update()
    body += _down(body, 'poult', n=12, seed=9, skip=lambda d: d.z < -0.4 or d.y < -0.35 or d.y > 0.6)
    head += _tuft(head, 'poultlight', n=3, ln=0.05)
    return body, head


def _baby_goat(body, head):
    def beard_or_horn(i, o):
        if 'horn' in mats(o):
            return True
        mn, mx = F.bbox(o)
        return 'goat' in mats(o) and mx.z - mn.z > 0.2 and mx.x - mn.x < 0.14
    return body, _drop(head, beard_or_horn)


def _baby_cow(body, head):
    body = _drop(body, lambda i, o: 'cowpink' in mats(o))      # no udder
    head = _drop(head, lambda i, o: 'horn' in mats(o))         # no horns
    return body, head


# body = (wide, long, high) of the adult body; head / leg = share of the adult's; height = how tall
# the newborn stands next to its parent (top of head to top of head)
BABIES = {
    'chicken': dict(body=(0.74, 0.70, 0.70), head=0.90, leg=0.60, leg_thick=0.85, height=0.52,
                    pre=_baby_chicken, recolour={'white': 'chick'}),
    'duck': dict(body=(0.74, 0.68, 0.70), head=0.90, leg=0.62, leg_thick=0.85, height=0.52,
                 pre=_baby_duck, recolour={'duck': 'duckling'}),
    'turkey': dict(body=(0.72, 0.70, 0.68), head=0.92, leg=0.55, leg_thick=0.85, height=0.52,
                   pre=_baby_turkey, recolour={'brown': 'poult', 'turkeyhead': 'poultlight'}),
    'pig': dict(body=(0.74, 0.62, 0.72), head=0.84, leg=0.72, leg_thick=0.80, height=0.60),
    'sheep': dict(body=(0.74, 0.62, 0.72), head=0.84, leg=0.75, leg_thick=0.80, height=0.60,
                  recolour={'wool': 'lambwool'}),
    'goat': dict(body=(0.72, 0.60, 0.70), head=0.84, leg=0.75, leg_thick=0.80, height=0.60, pre=_baby_goat),
    'cow': dict(body=(0.70, 0.58, 0.68), head=0.80, leg=0.75, leg_thick=0.78, height=0.56, pre=_baby_cow),
}


def _baby_build(adult_build):
    def build(name, body, head, leg, neck, hips, L):
        global BABY_XF
        sp = BABY
        adult_top = max(F.bbox(o)[1].z for o in body + head)
        if 'pre' in sp:
            body, head = sp['pre'](body, head)
        recolour(body + head + leg, sp.get('recolour', {}))
        head_top = max(F.bbox(o)[1].z for o in head)
        hy = sum(p[1] for p in hips) / len(hips)
        P = Vector((0, hy, L))
        bs = sp['body']
        L1 = L * sp['leg']
        # body rounder and shorter about the hip plane, then lowered onto the shorter legs
        Mb = (Matrix.Translation((0, 0, L1 - L)) @ Matrix.Translation(P) @
              Matrix.Diagonal((bs[0], bs[1], bs[2], 1.0)) @ Matrix.Translation(-P))
        n0 = Vector(neck)
        n1 = Mb @ n0
        # head stays big, riding on the moved neck
        Mh = Matrix.Translation(n1) @ Matrix.Scale(sp['head'], 4) @ Matrix.Translation(-n0)
        g = sp['height'] * head_top / (Mh @ Vector((0, 0, head_top))).z
        G = Matrix.Scale(g, 4)
        Mb = G @ Mb
        Mh = G @ Mh
        Ml = Matrix.Diagonal((sp['leg_thick'] * g, sp['leg_thick'] * g, sp['leg'] * g, 1.0))
        for objs, M in ((body, Mb), (head, Mh), (leg, Ml)):
            for o in objs:
                o.data.transform(M)
                o.data.update()
        L2 = L1 * g
        neck2 = tuple(G @ n1)
        hips2 = [(p[0] * bs[0] * g, (hy + (p[1] - hy) * bs[1]) * g, L2) for p in hips]
        BABY_XF = Mb
        s = adult_build(name + '_baby', body, head, leg, neck2, hips2, L2)
        pth = os.path.join(F.OUT['animals'], name + '_baby_sockets.json')
        s['adult_height'] = round(adult_top, 3)
        s['baby_height'] = s['size'][1]
        with open(pth, 'w') as f:
            json.dump(s, f, indent=1)
        return s
    return build


def baby(kind):
    """Build the young version of one species: `-- chicken_baby`, or `-- babies` for all."""
    global BABY
    fn = globals().get(kind) or getattr(A, kind)
    orig = A.build
    BABY = BABIES[kind]
    A.build = _baby_build(orig)
    try:
        return fn()
    finally:
        A.build = orig
        BABY = None


ALL = ['sheep', 'duck']

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ALL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    if 'babies' in argv:
        argv = [a for a in argv if a != 'babies'] + [k + '_baby' for k in BABIES]
    for n in argv:
        if n.endswith('_baby'):
            baby(n[:-5])
        else:
            globals()[n]()
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
