# Big Head Ranch - the six fish of the fishing, remade low poly and true to the species (no googly eyes, no smile):
#   fish_minnow, fish_perch, fish_trout, fish_rainbow, fish_pike, fish_golden
# Same files, size and convention as the old ones (art_src/scripts/items/build_fish.py), so the fishing code,
# the hand, the ice and the icons pick them up unchanged: Blender body along +Z (head up), origin = the tail base
# (where the hand holds it), back (dorsal side) +X, flanks face +-Y.  Godot: body up +Y, flanks face +-Z.
# Each fish: a faceted body (rings along the body), fins as thin two-sided plates, a small dark eye with one
# coloured ring, spots / bars / the stripe as small flat patches on the skin, two to five tones.
#   blender -b --factory-startup -P art_src/scripts/fish/fish.py -- [name ...] [--pics]
import bpy, bmesh, math, os, sys, random
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "animals"))
import quadlib as Q

OUT = os.path.join(ROOT, "assets", "models", "items")
ANG = [0, 34, 68, 100, 132, 160, 180, 200, 228, 260, 292, 326]      # round the body, 0 = the back (+X)
TS = [0.0, 0.05, 0.13, 0.24, 0.36, 0.48, 0.60, 0.70, 0.79, 0.86, 0.92, 0.965, 1.0]


class Mesh:
    def __init__(self):
        self.v, self.f = [], []

    def vert(self, p):
        self.v.append(Vector(p))
        return len(self.v) - 1

    def face(self, idx, tone):
        self.f.append((list(idx), tone))

    def to_object(self, name, pal):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.v], [], [f[0] for f in self.f])
        used = []
        for f in self.f:
            if f[1] not in used:
                used.append(f[1])
        for key in used:
            m = bpy.data.materials.new(key)
            m.use_nodes = True
            col = Q.lin(pal[key])
            for nd in m.node_tree.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    nd.inputs["Base Color"].default_value = col
                    nd.inputs["Roughness"].default_value = 0.6
            m.diffuse_color = col
            me.materials.append(m)
        for i, p in enumerate(me.polygons):
            p.material_index = used.index(self.f[i][1])
            p.use_smooth = False
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


class Fish:
    """The body: L long (tail base at z = 0, snout at z = L), H = half depth at the deepest, W = half width."""

    def __init__(self, sp):
        self.sp = sp
        self.L, self.H, self.W = sp["L"], sp["H"], sp["W"]

    def sh(self, t):
        sp = self.sp
        tm, pe = sp.get("tm", 0.52), sp.get("pe", 0.22)
        if t <= tm:
            return pe + (1.0 - pe) * math.sin(0.5 * math.pi * t / tm) ** sp.get("rise", 1.3)
        u = (t - tm) / (1.0 - tm)
        return max(0.0, 1.0 - u ** sp.get("nose", 2.0)) ** 0.5

    def hu(self, t):
        return self.H * self.sp.get("hump", 1.0) * self.sh(t) * (1.0 - self.sp.get("flat_snout", 0.0) * max(0.0, t - 0.82) * 3.0)

    def hd(self, t):
        return self.H * self.sp.get("belly", 1.0) * self.sh(t)

    def w(self, t):
        return max(1e-4, self.W * self.sh(t) ** self.sp.get("wexp", 0.7) * (1.0 + self.sp.get("wide_snout", 0.0) * max(0.0, t - 0.80) * 4.0))

    def pt(self, t, a, side=1.0):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        h = self.hu(t) if c >= 0 else self.hd(t)
        return Vector((h * c, self.w(t) * s, t * self.L))

    def nrm(self, t, a):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        h = self.hu(t) if c >= 0 else self.hd(t)
        return Vector((c / max(h, 1e-5), s / max(self.w(t), 1e-5), 0.0)).normalized()

    def region(self, am):
        """0 back .. 4 belly by the angle round the body (mirrored)."""
        a = am if am <= 180 else 360 - am
        for i, lim in enumerate((40, 78, 108, 150)):
            if a < lim:
                return i
        return 4


def build(name, sp):
    rnd = random.Random(sp.get("seed", 1))
    F = Fish(sp)
    m = Mesh()
    L = F.L
    tones = sp["tones"]            # [back, upper, flank, lower, belly]
    rings = []
    for t in TS:
        if t >= 1.0:
            rings.append([m.vert((F.hu(0.985) * 0.1 - F.hd(0.985) * 0.1, 0.0, L))])
            continue
        rings.append([m.vert(F.pt(t, a)) for a in ANG])
    n = len(ANG)
    for j in range(len(rings) - 1):
        a, b = rings[j], rings[j + 1]
        tmid = (TS[j] + TS[j + 1]) * 0.5
        for k in range(n):
            am = (ANG[k] + (ANG[(k + 1) % n] if k + 1 < n else 360)) * 0.5
            tone = tones[F.region(am)]
            for rule in sp.get("paint", []):
                if rule[0] <= tmid <= rule[1] and F.region(am) in rule[2]:
                    tone = rule[3]
            if len(b) == 1:
                m.face([a[k], a[(k + 1) % n], b[0]], tone)
            else:
                m.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], tone)
    m.face(rings[0][::-1], tones[2])             # the tail base, under the tail fin

    def patch(t, a, r, tone, sides=5, lift=0.0006, squash=1.0, rot=0.0):
        """A small flat patch on the skin (a spot, a bar, the eye ring)."""
        c = F.pt(t, a)
        nv = F.nrm(t, a)
        up = Vector((0.0, 0.0, 1.0))
        s1 = (up - nv * up.dot(nv)).normalized()
        s2 = nv.cross(s1).normalized()
        ids = []
        for i in range(sides):
            q = math.tau * i / sides + rot
            ids.append(m.vert(c + nv * lift + s1 * (r * math.cos(q)) + s2 * (r * squash * math.sin(q))))
        m.face(ids, tone)
        return c, nv

    # the eye: a ring, a dark centre that stands a little out
    for side in (1, -1):
        a = sp.get("a_eye", 62)
        a = a if side > 0 else 360 - a
        te, re = sp.get("t_eye", 0.885), sp.get("r_eye", 0.10) * F.H
        c, nv = patch(te, a, re * 1.35, "eye_ring", 7, lift=0.0008)
        ids = []
        q0 = c + nv * 0.0012
        for i in range(6):
            q = math.tau * i / 6
            s1 = (Vector((0, 0, 1)) - nv * nv.z).normalized()
            s2 = nv.cross(s1)
            ids.append(m.vert(q0 + s1 * re * math.cos(q) + s2 * re * math.sin(q)))
        tip = m.vert(q0 + nv * re * 0.45)
        for i in range(6):
            m.face([ids[i], ids[(i + 1) % 6], tip], "eye")
    # the mouth line and the gill cover edge
    for side in (1, -1):
        mouth = [(0.995, 172), (0.965, 158), (0.935, 150)]
        for (t1, a1), (t2, a2) in zip(mouth, mouth[1:]):
            aa1, aa2 = (a1, a2) if side > 0 else (360 - a1, 360 - a2)
            p1, p2 = F.pt(t1, aa1) + F.nrm(t1, aa1) * 0.0008, F.pt(t2, aa2) + F.nrm(t2, aa2) * 0.0008
            d = (p2 - p1)
            wv = F.nrm(t1, aa1).cross(d).normalized() * max(0.0012, 0.025 * F.H)
            i1, i2, i3, i4 = m.vert(p1 - wv), m.vert(p2 - wv), m.vert(p2 + wv), m.vert(p1 + wv)
            m.face([i1, i2, i3, i4], "mouth")
        gt = sp.get("t_gill", 0.80)
        for ga in (40, 70, 100, 130, 152):
            aa = ga if side > 0 else 360 - ga
            patch(gt + 0.004 * math.sin(math.radians(ga)), aa, max(0.0016, 0.035 * F.H), "gill", 4, lift=0.0007, squash=2.6, rot=0.0)
    # spots and bars
    for (kind, tone, count, tr, ar, r) in sp.get("marks", []):
        for side in (1, -1):
            if kind == "bars":
                for i in range(count):
                    t = tr[0] + (tr[1] - tr[0]) * (i + 0.5) / count
                    for a in range(ar[0], ar[1], 11):
                        aa = a if side > 0 else 360 - a
                        tt = t + 0.012 * math.sin(math.radians(a) * 1.5)     # a bar bends a little
                        patch(tt, aa, r * F.H, tone, 4, squash=1.7, rot=0.0)
                continue
            for i in range(count):
                t = rnd.uniform(*tr)
                a = rnd.uniform(*ar)
                aa = a if side > 0 else 360 - a
                rr = r * F.H * rnd.uniform(0.8, 1.2)
                patch(t, aa, rr, tone, 5 if kind == "spots" else 6, squash=0.6 if kind == "beans" else 1.0, rot=rnd.uniform(0, 3))

    # fins: thin two-sided plates
    th = max(0.0012, 0.012 * F.W)

    def plate(pts3, tone, thick=th, axis=Vector((0.0, 1.0, 0.0))):
        a = [m.vert(p + axis * thick) for p in pts3]
        b = [m.vert(p - axis * thick) for p in pts3]
        for i in range(1, len(pts3) - 1):
            m.face([a[0], a[i], a[i + 1]], tone)
            m.face([b[0], b[i + 1], b[i]], tone)
        k = len(pts3)
        for i in range(k):
            m.face([a[i], b[i], b[(i + 1) % k], a[(i + 1) % k]], tone)

    def edge_fin(t0, t1, height, dorsal, tone, shape=(0.0, 1.0, 0.75, 0.0), back=0.25):
        """A fin standing on the back (dorsal) or under the belly, from t0 to t1, `height` tall."""
        sgn = 1.0 if dorsal else -1.0
        hf = F.hu if dorsal else F.hd
        pts3 = []
        base0 = Vector((sgn * hf(t0) * 0.92, 0.0, t0 * L))
        base1 = Vector((sgn * hf(t1) * 0.92, 0.0, t1 * L))
        pts3.append(base0)
        nseg = len(shape) - 1
        for i, k in enumerate(shape):
            u = i / float(nseg)
            t = t1 + (t0 - t1) * u           # front to back along the top edge
            z = t * L - back * height * u
            x = sgn * (hf(t) * 0.92 + height * k)
            pts3.append(Vector((x, 0.0, z)))
        pts3.append(base1)
        # order round the outline: base back, top from back to front, base front
        outline = [base0] + list(reversed(pts3[1:-1])) + [base1]
        plate(outline, tone)

    tf = sp["tail"]                  # (length, spread, fork 0..1)
    tl, spread, fork = tf
    hu0, hd0 = F.hu(0.0), F.hd(0.0)
    tail = [Vector((hu0 * 0.9, 0.0, 0.004)), Vector((spread * F.H, 0.0, -tl)), Vector((spread * F.H * 0.15, 0.0, -tl * (1.0 - fork * 0.45))),
            Vector((-spread * F.H * 0.15, 0.0, -tl * (1.0 - fork * 0.45))), Vector((-spread * F.H, 0.0, -tl)), Vector((-hd0 * 0.9, 0.0, 0.004))]
    plate(tail, sp.get("fin_tail", sp.get("fin", "fin")))
    for (t0, t1, h, shape, tone) in sp.get("dorsal", []):
        edge_fin(t0, t1, h * F.H, True, tone, shape)
    for (t0, t1, h, shape, tone) in sp.get("anal", []):
        edge_fin(t0, t1, h * F.H, False, tone, shape)
    # adipose: a tiny round fin on the back near the tail (trout)
    if sp.get("adipose"):
        edge_fin(0.12, 0.19, 0.22 * F.H, True, sp.get("fin", "fin"), (0.0, 0.8, 0.6, 0.0))
    # pectoral and pelvic fins: small plates lying back along the flank / under the belly
    for side in (1, -1):
        tp, ap, lp = sp.get("pect", (0.74, 128, 0.32))
        aa = ap if side > 0 else 360 - ap
        base = F.pt(tp, aa)
        nv = F.nrm(tp, aa)
        ln = lp * F.H * 1.6
        out = (nv * 0.45 + Vector((0.0, 0.0, -1.0))).normalized()
        p = [base + Vector((0, 0, 0.004)), base + Vector((-0.25 * ln, 0, 0)), base + out * ln + Vector((-0.12 * ln, 0, 0)),
             base + out * ln * 0.9 + Vector((0.18 * ln, 0, 0))]
        plate(p, sp.get("fin_pect", sp.get("fin", "fin")), axis=nv)
        tv, lv = sp.get("pelvic", (0.55, 0.26))
        aa = 158 if side > 0 else 202
        base = F.pt(tv, aa)
        nv = F.nrm(tv, aa)
        ln = lv * F.H * 1.6
        out = (Vector((-0.5, side * 0.35, -1.0))).normalized()
        p = [base, base + out * ln, base + out * ln * 0.75 + Vector((0, 0, 0.3 * ln)), base + Vector((0, 0, 0.25 * ln))]
        plate(p, sp.get("fin_low", sp.get("fin", "fin")), axis=Vector((0, side, 0)))
    ob = m.to_object(name, sp["pal"])
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


# ---------------------------------------------------------------- the six fish (lengths as the old files)
FISH = {
    "fish_minnow": {"L": 0.150, "H": 0.026, "W": 0.014, "tm": 0.50, "pe": 0.30, "nose": 1.8, "seed": 2,
                    "pal": {"back": "#5d6047", "upper": "#8a8d72", "flank": "#b9bdb0", "lower": "#d4d6cc", "belly": "#ecebe2",
                            "stripe": "#3c3f33", "fin": "#a7a58c", "eye": "#141210", "eye_ring": "#9c9e8e", "mouth": "#3a3a32", "gill": "#8a8d72"},
                    "tones": ["back", "upper", "flank", "lower", "belly"],
                    "marks": [("spots", "stripe", 11, (0.10, 0.80), (86, 96), 0.10)],
                    "tail": (0.040, 1.25, 0.8), "dorsal": [(0.40, 0.56, 0.95, (0.0, 1.0, 0.6, 0.0), "fin")],
                    "anal": [(0.28, 0.40, 0.6, (0.0, 1.0, 0.5, 0.0), "fin")], "t_eye": 0.89, "r_eye": 0.15, "pect": (0.76, 125, 0.40)},
    "fish_perch": {"L": 0.230, "H": 0.050, "W": 0.024, "tm": 0.50, "pe": 0.22, "hump": 1.18, "belly": 0.88, "nose": 1.7, "seed": 4,
                   "pal": {"back": "#47522c", "upper": "#7c8a3f", "flank": "#b4b259", "lower": "#d8cf8e", "belly": "#efe8cc",
                           "bar": "#2f3820", "fin": "#a49a58", "red": "#cf6a32", "spine": "#6f7440", "spot": "#1c1d14",
                           "eye": "#131210", "eye_ring": "#c09a30", "mouth": "#3a3824", "gill": "#47522c"},
                   "tones": ["back", "upper", "flank", "lower", "belly"],
                   "marks": [("bars", "bar", 6, (0.16, 0.70), (12, 112), 0.10)],
                   "tail": (0.050, 1.05, 0.5), "fin": "fin", "fin_low": "red", "fin_pect": "fin",
                   "dorsal": [(0.46, 0.70, 0.95, (0.0, 1.0, 0.95, 0.85, 0.6, 0.0), "spine"), (0.20, 0.40, 0.75, (0.0, 1.0, 0.8, 0.0), "fin")],
                   "anal": [(0.22, 0.34, 0.55, (0.0, 1.0, 0.6, 0.0), "red")], "t_eye": 0.885, "r_eye": 0.13, "pelvic": (0.60, 0.32)},
    "fish_trout": {"L": 0.320, "H": 0.052, "W": 0.027, "tm": 0.54, "pe": 0.25, "nose": 1.9, "seed": 6,
                   "pal": {"back": "#4f5132", "upper": "#7d6f42", "flank": "#b69a5c", "lower": "#dcc58e", "belly": "#eee3c0",
                           "dark": "#2e2620", "red": "#b84a30", "halo": "#e8d8b0", "fin": "#8d7a52",
                           "eye": "#131110", "eye_ring": "#a8925a", "mouth": "#3a3024", "gill": "#6a5c38"},
                   "tones": ["back", "upper", "flank", "lower", "belly"],
                   "marks": [("spots", "dark", 16, (0.20, 0.86), (20, 96), 0.075), ("spots", "red", 5, (0.30, 0.72), (78, 104), 0.06)],
                   "tail": (0.060, 1.05, 0.25), "adipose": True,
                   "dorsal": [(0.46, 0.62, 0.85, (0.0, 1.0, 0.8, 0.0), "fin")],
                   "anal": [(0.20, 0.32, 0.6, (0.0, 1.0, 0.6, 0.0), "fin")], "t_eye": 0.89, "r_eye": 0.12},
    "fish_rainbow": {"L": 0.340, "H": 0.056, "W": 0.028, "tm": 0.54, "pe": 0.25, "nose": 1.9, "seed": 8,
                     "pal": {"back": "#465a46", "upper": "#7d8c76", "flank": "#c8c9c2", "lower": "#dcdcd6", "belly": "#f0eee8",
                             "stripe": "#d47e82", "dark": "#2a2c26", "fin": "#8e9686", "eye": "#131210", "eye_ring": "#a6a99a",
                             "mouth": "#3a3a32", "gill": "#c47076"},
                     "tones": ["back", "upper", "flank", "lower", "belly"],
                     "paint": [(0.06, 0.93, [2], "stripe")],
                     "marks": [("spots", "dark", 22, (0.05, 0.85), (8, 70), 0.06)],
                     "tail": (0.064, 1.05, 0.22), "adipose": True,
                     "dorsal": [(0.46, 0.62, 0.85, (0.0, 1.0, 0.8, 0.0), "fin")],
                     "anal": [(0.20, 0.32, 0.6, (0.0, 1.0, 0.6, 0.0), "fin")], "t_eye": 0.89, "r_eye": 0.12},
    "fish_pike": {"L": 0.500, "H": 0.050, "W": 0.032, "tm": 0.42, "pe": 0.42, "rise": 1.0, "nose": 3.2, "wexp": 0.4,
                  "flat_snout": 0.55, "wide_snout": 0.05, "seed": 10,
                  "pal": {"back": "#3e4a2a", "upper": "#5e6e38", "flank": "#7e8a48", "lower": "#c8c38c", "belly": "#efe9cf",
                          "bean": "#cfcb8e", "fin": "#6f6a3a", "fin2": "#9a6a34", "eye": "#131210", "eye_ring": "#d8bf50",
                          "mouth": "#2e3020", "gill": "#3e4a2a"},
                  "tones": ["back", "upper", "flank", "lower", "belly"],
                  "marks": [("beans", "bean", 26, (0.10, 0.74), (40, 120), 0.13)],
                  "tail": (0.080, 1.25, 0.35), "fin_tail": "fin2",
                  "dorsal": [(0.08, 0.24, 0.95, (0.0, 1.0, 0.85, 0.0), "fin2")],
                  "anal": [(0.07, 0.22, 0.85, (0.0, 1.0, 0.8, 0.0), "fin2")], "t_eye": 0.86, "r_eye": 0.15, "a_eye": 50,
                  "t_gill": 0.76, "pect": (0.72, 140, 0.30), "pelvic": (0.45, 0.30)},
    "fish_golden": {"L": 0.220, "H": 0.072, "W": 0.032, "tm": 0.44, "pe": 0.24, "hump": 1.12, "belly": 0.95, "nose": 1.6, "seed": 12,
                    "pal": {"back": "#c06c14", "upper": "#e08c1c", "flank": "#f0a830", "lower": "#f6c654", "belly": "#f9e09a",
                            "fin": "#e8901e", "fin2": "#f4b443", "scale": "#ffd77a", "eye": "#141110", "eye_ring": "#d8a848",
                            "mouth": "#8a4a14", "gill": "#c86e18"},
                    "tones": ["back", "upper", "flank", "lower", "belly"],
                    "marks": [("spots", "scale", 12, (0.20, 0.75), (40, 120), 0.045)],
                    "tail": (0.075, 1.25, 0.55), "fin_tail": "fin2",
                    "dorsal": [(0.30, 0.66, 0.70, (0.0, 1.0, 0.9, 0.8, 0.6, 0.0), "fin")],
                    "anal": [(0.20, 0.30, 0.5, (0.0, 1.0, 0.6, 0.0), "fin")], "t_eye": 0.87, "r_eye": 0.11, "pect": (0.74, 128, 0.36)},
}


def export(ob, name):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_animations=False, export_materials="EXPORT")
    xs = [v.co.x for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[fish] %s: %d tris, length %.3f (tail tip %.3f .. snout %.3f), depth %.3f -> %s" % (name, tris, max(zs) - min(zs), min(zs), max(zs), max(xs) - min(xs), path))


def pictures(obs):
    fr = os.path.join(ROOT, "shots", "full", "fish_frames")
    os.makedirs(fr, exist_ok=True)
    open(os.path.join(fr, ".gdignore"), "w").close()
    cam = Q.studio()
    for (name, ob) in obs:
        for (n2, o2) in obs:
            o2.hide_render = o2 is not ob
        ob.rotation_euler = (0.0, math.radians(-90), 0.0)     # lying on its side, head toward -X... for the flank views
        ob.location = (0.0, 0.0, 0.0)
        bpy.context.view_layer.update()
        zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
        ob.location.z = -min(zs)
        L = FISH[name]["L"]
        mid = (-L * 0.42, 0.0, 0.03)
        for vn, d in {"flank": (0.0, -1.0, 0.05), "quarter": (0.5, -0.8, 0.45), "top": (0.02, -0.05, 1.0), "head": (-0.7, -0.6, 0.25)}.items():
            Q.shoot(cam, os.path.join(fr, "%s_%s.png" % (name, vn)), mid if vn != "head" else (-L * 0.85, 0.0, 0.03), d,
                    (3.0 if vn != "head" else 1.5) * L * 1.15, (640, 420))
    # all six in a row on the ground beside a boot-sized reference (the farmer)
    x = 0.0
    for (name, ob) in obs:
        ob.hide_render = False
        L = FISH[name]["L"]
        ob.rotation_euler = (math.radians(90), 0.0, math.radians(90))    # lying on its side, head toward +X
        ob.location = (0.0, x, 0.0)
        bpy.context.view_layer.update()
        zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
        xs = [(ob.matrix_world @ v.co).x for v in ob.data.vertices]
        ob.location.z -= min(zs)
        ob.location.x -= (max(xs) + min(xs)) * 0.5
        x += 0.16
    bpy.context.view_layer.update()
    Q.shoot(cam, os.path.join(fr, "family_top.png"), (0.0, x * 0.5 - 0.08, 0.0), (0.25, -0.30, 1.0), 2.4, (1200, 900))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [a for a in args if not a.startswith("--")] or list(FISH.keys())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = []
    for nm in names:
        ob = build(nm, FISH[nm])
        if "--noexport" not in args:
            export(ob, nm)
        obs.append((nm, ob))
    if "--pics" in args:
        pictures(obs)


if __name__ == "__main__":
    main()
