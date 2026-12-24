# Big Head Ranch - the bloodless pieces of butchering, by script (Blender 5.2, no AI, no downloads):
#   wrap_small / wrap_medium / wrap_large   the cloth-wrapped carcass after skinning (one shape, three sizes)
#   quarter                                 one quarter, wrapped in cloth and tied with string
#   hide_roll                               a rolled hide (deer, boar, farm animals)
#   pelt_roll, pelt_dog_roll                a rolled wolf pelt and a rolled wild-dog pelt (the tail hangs out)
#   antlers                                 the buck's own antlers on a small board
# They replace the hunt seat's stand-ins at the SAME paths, sizes, origins and facings
# (docs/full/ART_MANIFEST.md): origin on the ground in the middle, real metres, Godot +Z = Blender -Y.
# Cloth, twine, paper, fur: nothing red.
#   blender -b --factory-startup -P art_src/scripts/hunt/game_props.py -- [name ...] [--pics]
# Writes assets/models/full/hunt/<name>.glb and, with --pics, shots/full/art_hunt_<name>.png (four views
# and one picture beside a person and the doe).
import bpy, bmesh, math, os, sys, random
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "animals"))
import quadlib as Q

OUT = os.path.join(ROOT, "assets", "models", "full", "hunt")
X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))

PAL = {
    "cloth": "#efe5cc", "cloth2": "#ddd0b0", "cloth_dark": "#c4b48e", "twine": "#8a6a44", "twine_dark": "#6f5334",
    "tag": "#c9a36a", "ink": "#3b2a20",
    "hide": "#a47a52", "hide_dark": "#6f513a", "hide_in": "#e3d3b6", "hide_white": "#f1e8d6",
    "wolf": "#6f736f", "wolf_dark": "#3f4240", "wolf_light": "#b9b6aa", "wolf_in": "#ddd5c4",
    "dog": "#a0794c", "dog_dark": "#4a3828", "dog_light": "#d9c6a0", "dog_in": "#e0d2b8",
    "hare": "#8c7660", "hare_dark": "#5f4f40", "hare_light": "#efe9df", "hare_in": "#e6d9c8",
    "horn": "#d2bc8c", "bone": "#e9dfc8", "wood": "#8f6238", "wood_dark": "#6b4827", "iron": "#4a4e55",
}


class Mesh:
    """Vertices and flat faces with a tone each."""

    def __init__(self):
        self.v = []
        self.f = []

    def vert(self, p):
        self.v.append(Vector(p))
        return len(self.v) - 1

    def face(self, idx, mat):
        self.f.append((list(idx), mat))

    def loft(self, rings, mat_fn):
        """Quads between rings of the same count; mat_fn(span, side) -> tone."""
        for j in range(len(rings) - 1):
            a, b = rings[j], rings[j + 1]
            n = len(a)
            for k in range(n):
                self.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], mat_fn(j, k))

    def fan(self, ring, mat, apex=None):
        c = Vector((0.0, 0.0, 0.0))
        for i in ring:
            c += self.v[i]
        ci = self.vert(apex if apex is not None else c / len(ring))
        n = len(ring)
        for k in range(n):
            self.face([ring[k], ring[(k + 1) % n], ci], mat if isinstance(mat, str) else mat(k))
        return ci

    def tube(self, pts, r, sides, mat, closed=False, binormal=None, caps=True, squash=1.0):
        """A rope or stick through points. binormal: fixed side direction (for flat loops, no twist).
        r may be one number or one per point."""
        n = len(pts)
        P = [Vector(p) for p in pts]
        rings = []
        nrm = None
        for i in range(n):
            if closed:
                t = (P[(i + 1) % n] - P[(i - 1) % n]).normalized()
            else:
                t = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
            if binormal is not None:
                b = Vector(binormal)
                b = (b - t * b.dot(t)).normalized()
                nv = t.cross(b).normalized()
            else:
                if nrm is None:
                    ref = Z if abs(t.dot(Z)) < 0.9 else X
                    nrm = (ref - t * ref.dot(t)).normalized()
                else:
                    nrm = (nrm - t * nrm.dot(t)).normalized()
                nv = nrm
                b = t.cross(nv).normalized()
            ri = r[i] if isinstance(r, (list, tuple)) else r
            ring = []
            for k in range(sides):
                a = math.tau * (k + 0.5) / sides
                ring.append(self.vert(P[i] + nv * (ri * math.cos(a)) + b * (ri * squash * math.sin(a))))
            rings.append(ring)
        m = (lambda j, k: mat) if isinstance(mat, str) else mat
        self.loft(rings + ([rings[0]] if closed else []), m)
        if caps and not closed:
            self.fan(rings[0], m(0, 0))
            self.fan(rings[-1], m(n - 2, 0))
        return rings

    def box(self, c, s, mat, yaw=0.0):
        cx, cy, cz = c
        hx, hy, hz = s[0] * 0.5, s[1] * 0.5, s[2] * 0.5
        ca, sa = math.cos(yaw), math.sin(yaw)
        ids = []
        for dz in (-hz, hz):
            for (dx, dy) in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)):
                ids.append(self.vert((cx + dx * ca - dy * sa, cy + dx * sa + dy * ca, cz + dz)))
        for q in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            self.face([ids[i] for i in q], mat)

    def to_object(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.v], [], [f[0] for f in self.f])
        used = []
        for f in self.f:
            if f[1] not in used:
                used.append(f[1])
        for key in used:
            m = bpy.data.materials.new(key)
            m.use_nodes = True
            col = Q.lin(PAL[key])
            for nd in m.node_tree.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    nd.inputs["Base Color"].default_value = col
                    nd.inputs["Roughness"].default_value = 0.9
            m.diffuse_color = col
            me.materials.append(m)
        for i, p in enumerate(me.polygons):
            p.material_index = used.index(self.f[i][1])
            p.use_smooth = False
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        me.update()
        return ob


def interp(tab, u):
    for i in range(len(tab) - 1):
        (a, va), (b, vb) = tab[i], tab[i + 1]
        if a <= u <= b:
            return va + (vb - va) * (u - a) / max(b - a, 1e-9)
    return tab[-1][1] if u > tab[-1][0] else tab[0][1]


# ---------------------------------------------------------------- the cloth-wrapped carcass
# the cross-section of the bundle (x across, z up, both -1..1 / 0..1): flat on the ground, high on the side
# of the back, a lower shoulder on the side where the folded legs lie under the cloth
OUTLINE = [(-1.00, 0.12), (-0.97, 0.40), (-0.76, 0.64), (-0.36, 0.86), (0.12, 1.00), (0.56, 0.95), (0.88, 0.72), (1.00, 0.38),
           (0.96, 0.10), (0.70, 0.0), (0.0, 0.0), (-0.74, 0.0)]
# how wide the bundle is along its length, from the rump end (0) to the tied neck (1)
ENVELOPE = [(0.0, 0.50), (0.05, 0.78), (0.16, 0.95), (0.28, 0.93), (0.44, 0.76), (0.64, 1.0), (0.78, 0.93), (0.88, 0.60), (0.94, 0.31), (0.962, 0.18)]


def build_wrap(name, L, W, H, ropes, seed):
    """One cloth-wrapped carcass: L long (Blender Y, neck end at -Y), W wide, H high, tied with `ropes` ropes."""
    rnd = random.Random(seed)
    m = Mesh()
    k = (L / 1.5) ** 0.5                         # thickness of rope and folds grows slower than the bundle
    rr = 0.011 * k                               # rope radius
    WB = W * 0.74                                # the body; the wrapped legs lie beside it inside the same box
    X0 = (W - WB) * 0.5
    Wc, Hc = WB * 0.5 - rr * 1.6, H - rr * 2.2   # the cloth itself, so the box with ropes is W x H
    Lc = L - 0.02
    rope_u = [0.15 + i * (0.69 / (ropes - 1)) for i in range(ropes)]
    us = [0.0, 0.05]
    kinds = ["end", "end"]
    prev = 0.05
    for ru in rope_u:
        us += [(prev + ru) * 0.5, ru]
        kinds += ["bulge", "rope"]
        prev = ru
    us += [0.895, 0.94, 0.962]
    kinds += ["bulge", "neck", "tie"]
    rings, tops, rope_rings = [], [], []
    for (u, kind) in zip(us, kinds):
        s = interp(ENVELOPE, u)
        if kind == "rope":
            s *= 0.925
        elif kind == "bulge":
            s *= 1.0 + rnd.uniform(0.0, 0.04)
        y = Lc * 0.5 - u * Lc
        lift = Hc * 0.26 * max(0.0, (u - 0.86) / 0.10) ** 1.5 if u > 0.86 else 0.0   # the tied neck is held off the ground
        sh = s if u < 0.86 else s * (1.0 - 0.25 * (u - 0.86) / 0.10)
        ox = X0 + rnd.uniform(-0.012, 0.012) * W
        ring = []
        for i, (px, pz) in enumerate(OUTLINE):
            wob = 1.0 + (rnd.uniform(-0.03, 0.03) if kind != "rope" else 0.0)
            base = 1.0 if pz > 0.0 else (1.0 if u < 0.86 else 1.0 - 0.5 * (u - 0.86) / 0.10)
            ring.append(m.vert((ox + px * Wc * s * wob * base, y, lift + pz * Hc * sh * wob)))
        rings.append(ring)
        tops.append((u, kind, ring[4]))
        if kind == "rope":
            rope_rings.append(ring)

    def tone(j, side):
        if side in (8, 9, 10, 11):
            return "cloth_dark" if side in (9, 10) else "cloth2"
        if side == 5 or (side == 1 and j % 3 == 1):
            return "cloth2"                      # the overlapping edge of the cloth runs along the top
        return "cloth"
    m.loft(rings, tone)
    # rump end: a folded, tucked end
    c0 = Vector((0.0, 0.0, 0.0))
    for i in rings[0]:
        c0 += m.v[i]
    c0 /= len(rings[0])
    m.fan(rings[0], lambda kk: "cloth2" if kk % 2 else "cloth", apex=c0 + Y * (0.035 * k) - Z * (c0.z * 0.25))
    # neck end: the cloth is gathered, tied, and stands out in a tuft
    tie = rings[-1]
    ct = Vector((0.0, 0.0, 0.0))
    for i in tie:
        ct += m.v[i]
    ct /= len(tie)
    tuft = []
    for i, vi in enumerate(tie):
        d = m.v[vi] - ct
        f = (2.1 if i % 2 == 0 else 1.45) * rnd.uniform(0.92, 1.1)
        tuft.append(m.vert(ct + d * f - Y * (0.050 * k * (1.0 if i % 2 == 0 else 0.72))))
    m.loft([tie, tuft], lambda j, s_: "cloth" if s_ % 2 == 0 else "cloth2")
    m.fan(tuft, "cloth_dark", apex=ct - Y * (0.012 * k))
    # ropes round the bundle, sunk into the cloth
    for ring in rope_rings:
        c = Vector((0.0, 0.0, 0.0))
        for i in ring:
            c += m.v[i]
        c /= len(ring)
        pts = []
        for i in ring:
            d = m.v[i] - c
            d.y = 0.0
            pts.append(m.v[i] + d.normalized() * (rr * 0.75))
        m.tube(pts, rr, 4, "twine", closed=True, binormal=Y)
    # the tie at the neck: two turns
    pts = []
    for i in tie:
        d = m.v[i] - ct
        d.y = 0.0
        pts.append(m.v[i] + d.normalized() * (rr * 0.8) + Y * (0.004 * k))
    m.tube(pts, rr * 1.15, 4, "twine", closed=True, binormal=Y)
    # one rope along the top from the first to the last rope, knotted at every crossing
    first = min(i for i, t in enumerate(tops) if t[1] == "rope")
    last = max(i for i, t in enumerate(tops) if t[1] == "rope")
    line = [m.v[tops[i][2]] + Z * (rr * (1.5 if tops[i][1] == "rope" else 0.9)) for i in range(first, last + 1)]
    m.tube(line, rr * 0.9, 4, "twine", closed=False)
    for i in range(first, last + 1):
        if tops[i][1] == "rope":
            p = m.v[tops[i][2]] + Z * (rr * 1.6)
            m.box((p.x, p.y, p.z), (rr * 3.4, rr * 3.0, rr * 2.4), "twine_dark", yaw=0.6)
    # the legs: folded, wrapped in the same cloth and tied together at the feet, lying against the belly
    lr = 0.100 * W + 0.008
    xin = X0 - Wc * 0.62
    xout = -W * 0.5 + lr * 1.05
    feet = []
    for (ua, ub, seedk) in ((0.70, 0.545, 1.0), (0.22, 0.455, 0.92)):
        ya, yb = Lc * 0.5 - ua * Lc, Lc * 0.5 - ub * Lc
        A_ = Vector((xin, ya, lr * 1.5))
        B_ = Vector((xout, yb, lr * 0.80))
        pts, rad = [], []
        for (tt, kr, zz) in ((0.0, 1.30, 1.4), (0.30, 1.15, 1.15), (0.58, 1.0, 1.0), (0.82, 0.90, 0.88), (0.93, 0.60, 0.80), (1.0, 0.84, 0.82)):
            q = A_ + (B_ - A_) * tt
            pts.append(Vector((q.x, q.y + math.sin(math.pi * tt) * 0.02 * (1 if ua > 0.5 else -1), lr * zz * seedk)))
            rad.append(lr * kr * seedk)
        m.tube(pts, rad, 7, lambda j, s_: "cloth_dark" if s_ in (3,) else ("cloth2" if (s_ + j) % 3 == 0 else "cloth"), closed=False, squash=0.92)
        tie_p = pts[4]
        d = (pts[5] - pts[3]).normalized()
        ring_pts = []
        for i in range(7):
            a = math.tau * i / 7.0
            side = d.cross(Z).normalized()
            up = side.cross(d).normalized()
            ring_pts.append(tie_p + side * (rad[4] * 1.12 * math.cos(a)) + up * (rad[4] * 1.12 * math.sin(a)))
        m.tube(ring_pts, rr * 0.9, 4, "twine", closed=True, binormal=d)
        feet.append(pts[5])
    m.tube([feet[0], (feet[0] + feet[1]) * 0.5 + Z * 0.01, feet[1]], rr * 0.8, 4, "twine", closed=False)
    # a paper tag on a string at the neck
    tw, tl = 0.058 * k, 0.095 * k
    p0 = ct + Z * (H * 0.05) + X * (Wc * 0.20)
    tp = Vector((ct.x + Wc * 0.42, ct.y + 0.085 * k, 0.012 * k + 0.0))
    m.tube([p0, (p0 + tp) * 0.5 + Z * 0.02 * k, tp + Z * 0.004], rr * 0.45, 3, "twine_dark", closed=False)
    m.box((tp.x + tl * 0.30, tp.y + tl * 0.30, 0.005 * k), (tw, tl, 0.008 * k), "tag", yaw=-0.75)
    m.box((tp.x + tl * 0.34, tp.y + tl * 0.34, 0.0095 * k), (tw * 0.42, tl * 0.30, 0.003 * k), "ink", yaw=-0.75)
    return m.to_object(name)


# ---------------------------------------------------------------- one quarter: cloth, string, a loop to carry it
def build_quarter(name="quarter", L=0.60, W=0.27, H=0.24, seed=7):
    """Thick end with the twine loop at -Y (Godot +Z), the shank end tied at +Y."""
    rnd = random.Random(seed)
    m = Mesh()
    ks = L / 0.60                                # a smaller bundle gets thinner string and a smaller loop
    rr = 0.0065 * ks ** 0.6
    R = H * 0.5 - rr * 1.2
    prof = [(0.0, 0.50), (0.05, 0.84), (0.17, 1.0), (0.30, 0.93), (0.40, 0.97), (0.52, 0.80), (0.63, 0.74), (0.74, 0.50), (0.84, 0.38), (0.90, 0.24), (0.925, 0.17)]
    ropes = (0.30, 0.52, 0.74)
    n = 8
    rings, rope_rings, tops = [], [], []
    Lc = L - 0.05
    for (u, s) in prof:
        y = -L * 0.5 + 0.012 + u * Lc
        rope = any(abs(u - r) < 1e-6 for r in ropes)
        s2 = s * (0.94 if rope else 1.0)
        cz = R * s2 * 0.96 + (R * 0.10 if u > 0.86 else 0.0)
        ring = []
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            wob = 1.0 + (0.0 if rope else rnd.uniform(-0.035, 0.035))
            x = math.sin(a) * R * s2 * (W / H) * wob * (1.0 + 0.10 * math.cos(a))
            z = cz + math.cos(a) * R * s2 * wob
            ring.append(m.vert((x, y, max(z, 0.0))))
        rings.append(ring)
        tops.append((u, rope, ring[0], ring[n - 1]))
        if rope:
            rope_rings.append(ring)
    m.loft(rings, lambda j, s_: "cloth_dark" if s_ in (3, 4) else ("cloth2" if s_ in (2, 5) or (s_ == 0 and j % 2) else "cloth"))
    c0 = sum((m.v[i] for i in rings[0]), Vector((0.0, 0.0, 0.0))) / n
    m.fan(rings[0], lambda kk: "cloth2" if kk % 2 else "cloth", apex=c0 - Y * 0.012)
    tie = rings[-1]
    ct = sum((m.v[i] for i in tie), Vector((0.0, 0.0, 0.0))) / n
    tuft = []
    for i, vi in enumerate(tie):
        d = m.v[vi] - ct
        tuft.append(m.vert(ct + d * ((2.0 if i % 2 == 0 else 1.4) * rnd.uniform(0.92, 1.1)) + Y * (0.036 if i % 2 == 0 else 0.026)))
    m.loft([tie, tuft], lambda j, s_: "cloth" if s_ % 2 == 0 else "cloth2")
    m.fan(tuft, "cloth_dark", apex=ct + Y * 0.008)
    for ring in rope_rings + [tie]:
        c = sum((m.v[i] for i in ring), Vector((0.0, 0.0, 0.0))) / n
        pts = []
        for i in ring:
            d = m.v[i] - c
            d.y = 0.0
            pts.append(m.v[i] + d.normalized() * (rr * 0.7))
        m.tube(pts, rr, 4, "twine", closed=True, binormal=Y)
    # strings along it (a net): over the top and down both sides, and the loop at the thick end
    for side in (0, 2, n - 2):
        line = []
        for j, ring in enumerate(rings):
            if 1 <= j <= len(rings) - 1:
                c = sum((m.v[i] for i in ring), Vector((0.0, 0.0, 0.0))) / n
                p = (m.v[ring[side]] + m.v[ring[(side - 1) % n]]) * 0.5
                d = p - c
                d.y = 0.0
                line.append(p + d.normalized() * (rr * 1.3))
        m.tube(line, rr * 0.85, 4, "twine", closed=False)
    top = (m.v[rings[2][0]] + m.v[rings[2][n - 1]]) * 0.5
    loop = []
    for i in range(9):
        a = math.pi * (i / 8.0)
        loop.append(Vector((0.0, top.y - (0.012 + 0.050 * math.sin(a) * 0.9 + 0.02) * ks, top.z - (0.02 - 0.062 * math.sin(a)) * ks)) + X * (0.034 * ks * math.cos(a)))
    m.tube(loop, rr * 0.95, 4, "twine", closed=False)
    for (u, rope, a, b) in tops:
        if rope:
            p = (m.v[a] + m.v[b]) * 0.5 + Z * (rr * 1.5)
            m.box((p.x, p.y, p.z), (rr * 3.2, rr * 3.0, rr * 2.2), "twine_dark", yaw=0.5)
    return m.to_object(name)


# ---------------------------------------------------------------- rolled hide and pelts
def build_roll(name, L, W, H, tones, tail=None, seed=5):
    """A skin rolled up hair-out along X (L long), W deep, H high, tied twice. The ends show the spiral of
    layers (flesh side pale, hair dark); the free edge stands as a step along the outside with the belly's paler
    hair beside it; two leg flaps lie on the roll. tones = (hair, hair_dark, hair_light, flesh).
    tail: None, "bushy" (wolf: hangs out of one end and lies on the ground) or "thin" (dog)."""
    rnd = random.Random(seed)
    hair, dark, light, flesh = tones
    m = Mesh()
    rr = 0.006
    tail_w = {"bushy": 0.075, "thin": 0.036}.get(tail, 0.0)
    R0 = min(W, H) * 0.5 - rr * 0.4               # outer radius at the free edge (the tail lies beside it)
    turns = 2.6
    n = 14                                          # facets around
    xs = [-L * 0.5 + 0.004, -L * 0.5 + 0.08 * L, -0.27 * L, -0.245 * L, -0.22 * L, 0.0, 0.22 * L, 0.245 * L, 0.27 * L, L * 0.5 - 0.08 * L, L * 0.5 - 0.004]
    band = {3, 7}
    # the outside: one turn of the spiral r = R0 * (0.86 .. 1.0), the step where the free edge lies
    def r_at(i, x):
        u = i / float(n)
        r = R0 * (0.86 + 0.14 * u)
        sag = 1.0 - 0.05 * (abs(x) / (L * 0.5)) ** 2    # a little thinner at the ends
        return r * sag
    rings = []
    for j, x in enumerate(xs):
        ring = []
        for i in range(n + 1):                      # i = n duplicates angle 0 at the full radius: the step
            a = math.tau * i / n - math.pi * 0.62
            r = r_at(i, x) * (0.965 if j in band else 1.0) * (1.0 + (rnd.uniform(-0.02, 0.02) if j not in band else 0.0))
            ring.append(m.vert((x, math.cos(a) * r, R0 + math.sin(a) * r)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        a, b = rings[j], rings[j + 1]
        for i in range(n):
            tone = hair
            if i >= n - 2:
                tone = light                        # belly hair next to the free edge
            elif i in (3, 4):
                tone = dark                         # the darker back hair on top
            m.face([a[i], a[i + 1], b[i + 1], b[i]], tone)
        # the step: the free edge, flesh side showing a sliver
        m.face([a[n], a[0], b[0], b[n]], flesh)
    # the ends: the spiral seen end-on, as rings of layers (flesh, hair edge, flesh ...), a little hollow
    for j, sgn in ((0, -1.0), (len(xs) - 1, 1.0)):
        outer = rings[j]
        x = xs[j]
        prev = outer
        layers = 4
        for k in range(1, layers + 1):
            f = 1.0 - k / float(layers + 0.6)
            ring = []
            for i in range(n + 1):
                p = m.v[outer[i]]
                c = Vector((x, 0.0, R0))
                d = p - c
                d.x = 0.0
                ring.append(m.vert(c + d * f + X * (sgn * (-0.012 * k + rnd.uniform(-0.004, 0.004)))))
            for i in range(n):
                m.face([prev[i], prev[i + 1], ring[i + 1], ring[i]], flesh if k % 2 == 1 else dark)
            m.face([prev[n], prev[0], ring[0], ring[n]], flesh if k % 2 == 1 else dark)
            prev = ring
        m.fan(prev[:n], dark)
    # two leg flaps lying on the roll near the ends, out of the free edge
    for x0 in (-L * 0.5 + 0.10, L * 0.5 - 0.12):
        a0 = -math.pi * 0.62
        p0 = Vector((x0, math.cos(a0) * R0, R0 + math.sin(a0) * R0))
        tip = Vector((x0 + 0.02, math.cos(a0 + 0.9) * R0 * 1.03, R0 + math.sin(a0 + 0.9) * R0 * 1.03))
        q0 = Vector((x0 + 0.075, math.cos(a0) * R0, R0 + math.sin(a0) * R0))
        i0, i1, i2 = m.vert(p0 + Y * 0.004), m.vert(q0 + Y * 0.004), m.vert(tip)
        m.face([i0, i1, i2], hair)
        m.face([i2, i1, i0], flesh)
    # ties
    for jx in sorted(band):
        ring = rings[jx]
        c = Vector((xs[jx], 0.0, R0))
        pts = []
        for i in range(n):
            d = m.v[ring[i]] - c
            d.x = 0.0
            pts.append(m.v[ring[i]] + d.normalized() * rr * 0.6)
        m.tube(pts, rr, 4, "twine", closed=True, binormal=X)
        top = m.v[ring[4]] + Vector((0.0, 0.0, rr * 1.4))
        m.box((top.x, top.y, top.z), (rr * 3.0, rr * 3.4, rr * 2.0), "twine_dark", yaw=0.4)
    # the tail
    if tail:
        x_end = L * 0.5 - 0.05
        side = -1.0                                  # lies along the front (Godot +Z) side, on the ground
        y0 = side * (R0 * 0.80)
        if tail == "bushy":
            pts = [(x_end, y0, R0 * 0.55), (x_end + 0.03, y0 + side * 0.035, 0.07), (x_end - 0.04, y0 + side * 0.050, 0.040),
                   (x_end - 0.17, y0 + side * 0.052, 0.034), (x_end - 0.30, y0 + side * 0.046, 0.028), (x_end - 0.37, y0 + side * 0.040, 0.020)]
            rad = [0.026, 0.040, 0.046, 0.044, 0.034, 0.0]
            mats = lambda j, k: dark if j >= 4 else (light if k in (2, 3) else hair)
        else:
            pts = [(x_end, y0, R0 * 0.5), (x_end + 0.03, y0 + side * 0.02, 0.05), (x_end - 0.02, y0 + side * 0.03, 0.022),
                   (x_end - 0.12, y0 + side * 0.03, 0.020), (x_end - 0.20, y0 + side * 0.015, 0.016)]
            rad = [0.013, 0.016, 0.017, 0.014, 0.0]
            mats = lambda j, k: light if j >= 3 else hair
        rings2 = []
        P = [Vector(p) for p in pts]
        for i, p in enumerate(P):
            if rad[i] <= 0.0:
                rings2.append(None)
                continue
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            s = (Z - t * Z.dot(t)).normalized()
            b = t.cross(s).normalized()
            rings2.append([m.vert(p + s * rad[i] * 0.95 * math.cos(math.tau * (k + 0.5) / 6) + b * rad[i] * math.sin(math.tau * (k + 0.5) / 6)) for k in range(6)])
        for j in range(len(P) - 1):
            a, b2 = rings2[j], rings2[j + 1]
            if b2 is None:
                tip = m.vert(P[j + 1])
                for k in range(6):
                    m.face([a[k], a[(k + 1) % 6], tip], mats(j, k))
            else:
                for k in range(6):
                    m.face([a[k], a[(k + 1) % 6], b2[(k + 1) % 6], b2[k]], mats(j, k))
        m.fan(rings2[0], hair)
    return m.to_object(name)


# ---------------------------------------------------------------- antlers
def build_antlers(name="antlers"):
    """The buck's own antlers (the numbers of deer.py, so the item matches the animal) on the skull cap,
    screwed to a small oval board that lies on the ground. Tines lean to Godot +Z (Blender -Y)."""
    sys.path.insert(0, os.path.join(HERE, "..", "animals"))
    import importlib
    deer = importlib.import_module("deer")
    m = Mesh()
    base = Vector((0.0, -0.548, 1.290))           # between the antler roots on the doe's head
    s = 0.88
    lift = 0.075                                    # board + skull cap
    tilt = math.radians(-22)                        # the rack leans back a little on the board
    def tf(p):
        v = (Vector(p) - base) * s
        y, z = v.y * math.cos(tilt) - v.z * math.sin(tilt), v.y * math.sin(tilt) + v.z * math.cos(tilt)
        return Vector((v.x, y, z + lift))
    for t in deer.ANTLERS:
        pts = t["pts"]
        for mir in (1.0, -1.0):
            P = [tf((d["p"][0] * mir, d["p"][1], d["p"][2])) for d in pts]
            r = [max(d["rf"] * s * 0.95, 0.0) for d in pts]
            r[-1] = 0.0
            # tube with a pointed tip
            rings = []
            for i in range(len(P) - 1):
                tt = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
                ref = X if abs(tt.dot(X)) < 0.9 else Y
                nv = (ref - tt * ref.dot(tt)).normalized()
                bv = tt.cross(nv).normalized()
                sides = t.get("sides", 5)
                rings.append([m.vert(P[i] + nv * r[i] * math.cos(math.tau * k / sides) + bv * r[i] * math.sin(math.tau * k / sides)) for k in range(sides)])
            m.loft(rings, lambda j, k: "horn" if j < len(rings) - 2 or k % 2 else "bone")
            tip = m.vert(P[-1])
            last = rings[-1]
            for k in range(len(last)):
                m.face([last[k], last[(k + 1) % len(last)], tip], "bone")
            m.fan(rings[0], "horn")
            # the burr: a rough ring at the root
            if t is deer.ANTLERS[0]:
                c = P[0]
                m.tube([c + Vector((math.cos(a) * 0.026, math.sin(a) * 0.026, 0.004)) for a in [math.tau * k / 7 for k in range(7)]],
                       0.009, 4, "horn", closed=True, binormal=Z)
    # skull cap with hair, and the board
    cap = []
    for k in range(10):
        a = math.tau * k / 10
        cap.append(m.vert((math.cos(a) * 0.075, math.sin(a) * 0.055 - 0.005, 0.032)))
    m.fan(cap, lambda k: "hide" if k % 3 else "hide_dark", apex=Vector((0.0, -0.01, 0.085)))
    low = [m.vert((m.v[i].x * 1.1, m.v[i].y * 1.1, 0.030)) for i in cap]
    m.loft([low, cap], lambda j, k: "hide_dark")
    board = []
    top = []
    for k in range(14):
        a = math.tau * k / 14
        board.append(m.vert((math.cos(a) * 0.13, math.sin(a) * 0.10, 0.0)))
        top.append(m.vert((math.cos(a) * 0.125, math.sin(a) * 0.095, 0.030)))
    m.loft([board, top], lambda j, k: "wood_dark" if k % 2 else "wood")
    m.fan(top, "wood")
    m.fan(board[::-1], "wood_dark")
    return m.to_object(name)


# ---------------------------------------------------------------- pictures
def export(ob, name):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_animations=False, export_materials="EXPORT")
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[hunt] %s: %d tris, box (Godot x, y, z) %.2f, %.2f, %.2f  centre x %.3f z %.3f  lowest %.3f -> %s" % (
        name, tris, max(xs) - min(xs), max(zs) - min(zs), max(ys) - min(ys), (max(xs) + min(xs)) * 0.5, -(max(ys) + min(ys)) * 0.5, min(zs), path))


def centre(ob):
    """Origin on the ground in the middle of the footprint."""
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    off = Vector(((max(xs) + min(xs)) * 0.5, (max(ys) + min(ys)) * 0.5, min(zs)))
    for v in ob.data.vertices:
        v.co -= off
    ob.data.update()


def find_file(rel):
    for r in (ROOT,):
        p = os.path.join(r, rel)
        if os.path.exists(p):
            return p
    return os.path.join(ROOT, rel)


def neighbour(rel, h, at):
    path = find_file(rel)
    if not os.path.exists(path):
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            o.hide_render = True
    bpy.context.view_layer.update()
    lo, hi = 1e9, -1e9
    for o in new:
        if o.type == "MESH" and not o.hide_render:
            for v in o.data.vertices:
                z = (o.matrix_world @ v.co).z
                lo, hi = min(lo, z), max(hi, z)
    s = h / max(hi - lo, 1e-6)
    for r in [o for o in new if o.parent is None]:
        r.scale = [c * s for c in r.scale]
        r.location = (at[0], at[1], -lo * s)
    for o in new:
        if o.type == "MESH":
            for mm in o.data.materials:
                if mm and mm.node_tree:
                    for nd in mm.node_tree.nodes:
                        if nd.type == "BSDF_PRINCIPLED":
                            mm.diffuse_color = nd.inputs["Base Color"].default_value[:]


def pictures(obs):
    """obs: [(name, object)] built in this run. One sheet per prop (four views) and one family picture."""
    fr = os.path.join(ROOT, "shots", "full", "hunt_frames")
    os.makedirs(fr, exist_ok=True)
    open(os.path.join(fr, ".gdignore"), "w").close()
    cam = Q.studio()
    for (name, ob) in obs:
        for (n2, o2) in obs:
            o2.hide_render = o2 is not ob
        ys = [v.co.y for v in ob.data.vertices]
        zs = [v.co.z for v in ob.data.vertices]
        xs = [v.co.x for v in ob.data.vertices]
        size = max(max(ys) - min(ys), max(xs) - min(xs), max(zs) - min(zs))
        mid = (0.0, 0.0, max(zs) * 0.42)
        for vn, d in {"q_front": (0.75, -0.72, 0.48), "side": (1, 0, 0.12), "q_back": (-0.7, 0.78, 0.5), "top": (0.02, -0.04, 1.0)}.items():
            Q.shoot(cam, os.path.join(fr, "%s_%s.png" % (name, vn)), mid, d, 3.3 * size, (640, 480))
    # all of them in a row beside a person and the doe
    row = 0.0
    for (name, ob) in obs:
        ob.hide_render = False
        xs = [v.co.x for v in ob.data.vertices]
        ob.location = (0.0, row, 0.0)
        ys = [v.co.y for v in ob.data.vertices]
        row += (max(ys) - min(ys)) * 0.5 + 0.35
        ob.location.y = row
        row += (max(ys) - min(ys)) * 0.5
    neighbour("assets/models/toon/people/farmer.glb", 1.75, (0.0, -1.0))
    neighbour("assets/models/toon/ranch/doe.glb", 1.46, (0.0, -2.4))
    bpy.context.view_layer.update()
    c = ((row - 2.4) * 0.5 - 0.3)
    span = row + 3.4
    Q.shoot(cam, os.path.join(fr, "family_q.png"), (0.0, c, 0.5), (1, -0.35, 0.42), span * 2.25, (1700, 640))
    Q.shoot(cam, os.path.join(fr, "family_side.png"), (0.0, c, 0.6), (1, 0, 0.08), span * 2.25, (1700, 520))


BUILDERS = {
    "wrap_small": lambda: build_wrap("wrap_small", 1.05, 0.44, 0.34, 3, 11),
    "wrap_medium": lambda: build_wrap("wrap_medium", 1.50, 0.59, 0.45, 4, 23),
    "wrap_large": lambda: build_wrap("wrap_large", 2.20, 0.84, 0.61, 5, 37),
    "quarter": lambda: build_quarter(),
    "hare_dressed": lambda: build_quarter("hare_dressed", L=0.36, W=0.13, H=0.11, seed=19),
    "hide_roll": lambda: build_roll("hide_roll", 0.63, 0.25, 0.26, ("hide", "hide_dark", "hide_white", "hide_in"), None, 5),
    "pelt_roll": lambda: build_roll("pelt_roll", 0.57, 0.25, 0.26, ("wolf", "wolf_dark", "wolf_light", "wolf_in"), "bushy", 9),
    "pelt_dog_roll": lambda: build_roll("pelt_dog_roll", 0.50, 0.22, 0.22, ("dog", "dog_dark", "dog_light", "dog_in"), "thin", 13),
    "antlers": lambda: build_antlers(),
    "pelt_hare_roll": lambda: build_roll("pelt_hare_roll", 0.30, 0.11, 0.11, ("hare", "hare_dark", "hare_light", "hare_in"), None, 17),
}


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [a for a in args if not a.startswith("--")] or list(BUILDERS.keys())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = []
    for nm in names:
        ob = BUILDERS[nm]()
        centre(ob)
        if "--noexport" not in args:
            export(ob, nm)
        obs.append((nm, ob))
    if "--pics" in args:
        pictures(obs)


if __name__ == "__main__":
    main()
