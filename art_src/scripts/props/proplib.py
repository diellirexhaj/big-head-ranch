# Big Head Ranch - props and buildings by script (Blender 5.2; no AI, no downloads).
#
# One model = one function that calls the builder below; the numbers are real metres.
# Blender axes while building: X right, -Y = FRONT (becomes +Z in Godot), Z up; origin on the ground.
# Look: low poly, flat facets, 2-8 flat colours from the shared table PAL, a little hand-made wobble
# (jitter) so boards and logs are never machine-straight. Broken = grey weathered wood, dark holes,
# split ends, things askew. Mended = fresh pale planks nailed across, things straight.
#
#   m = Model("cabin_broken")             # a model (one GLB)
#   m.part("roof")                        # further parts = separate meshes in the same GLB (doors, ramps)
#   with m.at((x, y, z), (rx, ry, rz)):   # a moved / turned frame for a sub-assembly (degrees)
#   m.box / board / log / cyl / rock / mound / slab / poly
#   m.col(size, at)                       # a collision box (Godot import: "-convcolonly" node)
#   m.save()                              # -> assets/models/full/art/<name>.glb (or out=...)
#   pics([...])                           # proof frames -> shots/full/<name>_frames/ (then tools/art_prop_sheets.py)
import bpy, bmesh, math, os, random, sys
from contextlib import contextmanager
from mathutils import Vector, Matrix, Euler

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
ART = os.path.join(ROOT, "assets", "models", "full", "art")
SHOTS = os.path.join(ROOT, "shots", "full")


def lin(hexcol):
    h = hexcol.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], 1.0)


# ---------------------------------------------------------------- the shared colour table (sRGB)
# names starting with "in_" are INDOOR surfaces (floors, inner walls): the game gives them no snow.
# names starting with "glow" are emissive (lamp glass, lit star).
PAL = {
    # weathered (broken) wood: grey-browns
    "old_wood": "#857261", "old_wood2": "#76655a", "old_wood3": "#958372", "old_dark": "#5e4f45",
    # logs of the cabin (warm brown), their cut ends, chinking
    "log": "#8b5e3c", "log2": "#7a5234", "log_end": "#c9a070", "chink": "#cdbfa6",
    # fresh pine (mended, new planks) - matches the items seat's plank #cfa56b
    "new_wood": "#d6ad72", "new_wood2": "#c99d63", "new_end": "#e8cc98",
    # roofs
    "shingle": "#5f4b40", "shingle2": "#6e584a", "shingle3": "#55443a", "tin": "#8c8f93", "tin_rust": "#9a5a3a",
    # barn
    "red_faded": "#94574a", "red_faded2": "#80493f",
    "barn_red": "#9c3b2e", "barn_red2": "#8a3328", "trim": "#eee5d2", "barn_roof": "#4f5254", "barn_roof2": "#5c5f61",
    # stone, earth, snow
    "stone": "#8f9198", "stone2": "#787a82", "stone3": "#a39f9a", "mortar": "#b9b2a6",
    "earth": "#6b5440", "snow": "#eef1f4", "snow2": "#dfe5ea",
    # metal
    "iron": "#45464b", "iron2": "#5d5f66", "rust": "#8b4a2c", "steel": "#a3adb6", "brass": "#c49a3c", "copper": "#b06a3e",
    # holes and inside darkness
    "hole": "#241e1b",
    # doors, paint
    "door": "#7a4c30", "paint_green": "#56715a", "green2": "#4c6450", "paint_cream": "#e9dfc6", "paint_blue": "#4f6f86", "paint_red": "#a5432f",
    # glass
    "wire": "#8d8a80", "water": "#6fa8d6", "water_dark": "#4f86b4", "milk": "#f6f1e4", "fuel_red": "#b6432f",
    "glass": "#9fbcc6", "glow": "#ffd27a", "glow_warm": "#ffb85a",
    # cloth, sack, straw, plants
    "cloth": "#eee3cd", "canvas": "#c8b48a", "sack": "#dcc691", "sack_band": "#b2543f", "wool_red": "#a8473a",
    "wool_green": "#5e7a52", "wool_cream": "#e6dcc4", "straw": "#dcb95a", "straw2": "#c7a24a",
    "bramble": "#5b3c40", "bramble2": "#47302f", "leaf_dead": "#8d6b3e", "leaf_dead2": "#7a5a36", "leaf_green": "#556b3a",
    "berry": "#3a2342", "twine": "#8b6b3d", "rope": "#b89a68", "paper": "#b98c5a", "paper_light": "#e8dcc0",
    "ink": "#2f2b2a", "red": "#b6432f", "egg": "#f3e6cf", "egg_brown": "#c98f5e", "feather": "#f1ece0",
    "feather_brown": "#a8673a", "comb": "#c8322a", "beak": "#e3a33a", "can_red": "#b23a2a", "bark": "#6d4b31",
    "heart": "#b88a58", "galv": "#b4bcc2", "galv2": "#959ea6", "steel2": "#7d868e", "cooler_blue": "#3f6f8f",
    "cooler_white": "#e8e6df", "meat_paper": "#c69a66", "stamp_red": "#a8382c", "board": "#e2c8a0", "blood": "#6e2b26",
    # indoor
    "walnut": "#7f5234", "walnut2": "#946140", "maple": "#c39a68", "maple2": "#b08758",
    "fabric_rust": "#9a4a35", "fabric_rust2": "#84402f", "fabric_green": "#55704f", "fabric_green2": "#4a6145",
    "fabric_cream": "#e8dcc2", "fabric_blue": "#4e6a86", "fabric_mustard": "#c79a3a", "cast_iron": "#3b3b3f",
    "cast_iron2": "#4a4a50", "chrome": "#c9ced2", "enamel": "#e6dcc3", "enamel_green": "#6f8f74", "shade": "#efdcb2",
    "glow_shade": "#ffe0a0", "glow_fire": "#ff9a3c", "glow_dial": "#ffd98a", "grille": "#b49a6e", "jar": "#c9d6c8",
    "jam": "#8f2f3a", "pickle": "#7f8f3a", "honey": "#d79a2c", "crock": "#d9cdb5", "crock_band": "#4f6b86",
    "in_earth": "#7d6650", "in_straw": "#d8b75e", "in_board": "#8a7362",
    "in_floor": "#a07850", "in_floor2": "#8e6a46", "in_floor3": "#b08658", "in_wall": "#b9925f",
}

_MATS = {}
NO_COLLIDERS = False


def mat(name):
    if name in _MATS:
        return _MATS[name]
    hexcol = PAL.get(name) or (PAL.get(name[3:]) if name.startswith("in_") else None) or "#cc00cc"
    col = lin(hexcol)
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    m.diffuse_color = col
    if m.node_tree:
        b = m.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = col
            b.inputs["Roughness"].default_value = 0.9
            if name.startswith("glow"):
                b.inputs["Emission Color"].default_value = col
                b.inputs["Emission Strength"].default_value = 2.0
    _MATS[name] = m
    return m


def deg(r):
    return Euler((math.radians(r[0]), math.radians(r[1]), math.radians(r[2])), "XYZ").to_matrix().to_4x4()


def _free(name):
    """Earlier models keep their objects for the pictures: move an old holder of this name aside so the new
    GLB gets the clean node name (Godot reads suffixes like -convcolonly from it)."""
    old = bpy.data.objects.get(name)
    if old is not None:
        old.name = name + "~" + str(len(bpy.data.objects))
    return name


class Part:
    def __init__(self, name, origin):
        self.name = name
        self.origin = Vector(origin)
        self.v = []
        self.f = []            # (idx tuple, mat name)


class Model:
    def __init__(self, name, out=None, seed=None):
        self.name = name
        self.out = out or ART
        self.parts = []
        self.stack = [Matrix.Identity(4)]
        self.rnd = random.Random(seed if seed is not None else sum(ord(c) * (i + 1) for i, c in enumerate(name)))
        self.cols = []
        self.anchors = {}
        self.part("body")

    # ---- structure
    def part(self, name, origin=(0.0, 0.0, 0.0)):
        for p in self.parts:
            if p.name == name:
                self.cur = p
                return p
        p = Part(name, origin)
        self.parts.append(p)
        self.cur = p
        return p

    @contextmanager
    def at(self, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0), scale=1.0):
        mm = Matrix.Translation(Vector(loc)) @ deg(rot) @ Matrix.Scale(scale, 4)
        self.stack.append(self.stack[-1] @ mm)
        try:
            yield
        finally:
            self.stack.pop()

    def anchor(self, name, at):
        self.anchors[name] = tuple(round(c, 3) for c in (self.stack[-1] @ Vector(at)))

    def _emit(self, verts, faces, m, jitter=0.0):
        mw = self.stack[-1]
        base = len(self.cur.v)
        for co in verts:
            p = mw @ Vector(co)
            if jitter > 0.0:
                p += Vector((self.rnd.uniform(-jitter, jitter), self.rnd.uniform(-jitter, jitter), self.rnd.uniform(-jitter, jitter)))
            self.cur.v.append(p)
        for fc in faces:
            if isinstance(fc[0], (tuple, list)):
                idx, mm = fc
            else:
                idx, mm = fc, m
            self.cur.f.append((tuple(base + i for i in idx), mm))

    # ---- primitives
    def box(self, size, at, m, rot=(0, 0, 0), jitter=0.0, taper=1.0, end_m=None, top_m=None):
        """A box centred at `at`. taper < 1 shrinks the top. end_m colours the +-X faces, top_m the top."""
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        t = taper
        vs = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
              (-sx * t, -sy * t, sz), (sx * t, -sy * t, sz), (sx * t, sy * t, sz), (-sx * t, sy * t, sz)]
        R = deg(rot)
        vs = [Vector(at) + (R @ Vector(v)) for v in vs]
        e = end_m or m
        tm = top_m or m
        fs = [((0, 3, 2, 1), m), ((4, 5, 6, 7), tm), ((0, 1, 5, 4), m), ((2, 3, 7, 6), m), ((1, 2, 6, 5), e), ((3, 0, 4, 7), e)]
        self._emit(vs, fs, m, jitter)

    def board(self, a, b, w, t, m, up=(0, 0, 1), jitter=0.0, brk=(0.0, 0.0), end_m=None, twist=0.0):
        """A plank from point a to point b (centre line), width w across `up`-perpendicular, thickness t along up.
        brk = (a_end, b_end): splinter that end by up to that many metres (a broken, jagged end)."""
        a, b = Vector(a), Vector(b)
        ax = b - a
        L = ax.length
        if L < 1e-6:
            return
        ax.normalize()
        u = Vector(up)
        side = ax.cross(u)
        if side.length < 1e-6:
            side = ax.cross(Vector((0, 1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0)))
        side.normalize()
        u = side.cross(ax).normalized()
        if twist:
            q = Matrix.Rotation(math.radians(twist), 3, ax)
            side, u = q @ side, q @ u
        hw, ht = w * 0.5, t * 0.5
        r = self.rnd
        def end(p, sgn, brk_len):
            out = []
            for (s1, s2) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                off = 0.0
                if brk_len > 0.0:
                    off = r.uniform(0.0, brk_len) * (1 if s1 > 0 else 0.35)
                out.append(p + side * (s1 * hw) + u * (s2 * ht) - ax * sgn * off)
            return out
        va = end(a, -1, brk[0])
        vb = end(b, 1, brk[1])
        vs = va + vb
        e = end_m or m
        fs = [((0, 1, 2, 3), e), ((7, 6, 5, 4), e), ((0, 4, 5, 1), m), ((1, 5, 6, 2), m), ((2, 6, 7, 3), m), ((3, 7, 4, 0), m)]
        self._emit(vs, fs, m, jitter)

    def log(self, a, b, r, m, end_m=None, seg=7, jitter=0.0, r2=None, rot0=0.0):
        """A round log (seg-sided prism) from a to b, radius r (r2 at b), cut ends coloured end_m."""
        a, b = Vector(a), Vector(b)
        ax = (b - a)
        if ax.length < 1e-6:
            return
        ax.normalize()
        ref = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((1, 0, 0))
        s = ax.cross(ref).normalized()
        u = ax.cross(s).normalized()          # (s, u, ax) right-handed: faces wind outward (the game culls back faces)
        r2 = r if r2 is None else r2
        vs = []
        for (p, rr) in ((a, r), (b, r2)):
            for k in range(seg):
                ang = rot0 + 2 * math.pi * k / seg
                k2 = 1.0 + self.rnd.uniform(-0.06, 0.06)
                vs.append(p + (s * math.cos(ang) + u * math.sin(ang)) * rr * k2)
        e = end_m or m
        fs = []
        for k in range(seg):
            k1 = (k + 1) % seg
            fs.append(((k, k1, seg + k1, seg + k), m))
        fs.append((tuple(reversed(range(seg))), e))
        fs.append((tuple(range(seg, 2 * seg)), e))
        self._emit(vs, fs, m, jitter)

    def cyl(self, r1, r2, h, at, m, seg=8, rot=(0, 0, 0), cap_m=None, bot_m=None, jitter=0.0, open_top=False, inside=False):
        """Upright cylinder / cone, bottom centre at `at` (before rot). open_top: no top cap.
        inside: faces point inward and no caps (the inner wall of a bucket, a pot, a well)."""
        R = deg(rot)
        vs = []
        for (z, rr) in ((0.0, r1), (h, r2)):
            for k in range(seg):
                ang = 2 * math.pi * k / seg
                vs.append(Vector(at) + R @ Vector((math.cos(ang) * rr, math.sin(ang) * rr, z)))
        fs = []
        for k in range(seg):
            k1 = (k + 1) % seg
            fs.append(((seg + k, seg + k1, k1, k) if inside else (k, k1, seg + k1, seg + k), m))
        if not inside:
            fs.append((tuple(reversed(range(seg))), bot_m or m))
            if r2 > 1e-5 and not open_top:
                fs.append((tuple(range(seg, 2 * seg)), cap_m or m))
        self._emit(vs, fs, m, jitter)

    def ring(self, R, r, at, m, seg=12, tseg=5, rot=(0, 0, 0), arc=360.0):
        """A torus (wire handle, hoop, wheel tyre). R main radius, r tube radius; in the XZ plane before rot."""
        Rm = deg(rot)
        vs, fs = [], []
        full = arc >= 359.9
        n = seg if full else seg + 1
        for i in range(n):
            a = math.radians(arc) * i / seg
            c = Vector((math.cos(a) * R, 0.0, math.sin(a) * R))
            d = Vector((math.cos(a), 0.0, math.sin(a)))
            for j in range(tseg):
                b = 2 * math.pi * j / tseg
                p = c + d * (math.cos(b) * r) + Vector((0, 1, 0)) * (math.sin(b) * r)
                vs.append(Vector(at) + Rm @ p)
        for i in range(seg if full else seg):
            i1 = (i + 1) % n
            for j in range(tseg):
                j1 = (j + 1) % tseg
                fs.append(((i * tseg + j1, i1 * tseg + j1, i1 * tseg + j, i * tseg + j), m))   # outward winding
        self._emit(vs, fs, m)

    def rock(self, size, at, m, seed=1, flat=0.25, m2=None):
        """A faceted stone (icosphere 1, pushed about), flat bottom, centre of the bottom at `at`."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.5)
        rnd = random.Random(seed)
        vs = []
        for v in bm.verts:
            p = v.co * (0.84 + rnd.random() * 0.3)
            p = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
            vs.append(p)
        lo = min(p.z for p in vs)
        cut = lo + size[2] * flat
        vs = [Vector((p.x, p.y, max(p.z, cut) - cut)) for p in vs]
        idx = {v: i for i, v in enumerate(bm.verts)}
        fs = []
        for i, f in enumerate(bm.faces):
            mm = m2 if (m2 and i % 3 == 0) else m
            fs.append((tuple(idx[v] for v in f.verts), mm))
        bm.free()
        self._emit([Vector(at) + p for p in vs], fs, m)

    def mound(self, size, at, m, seed=3, seg=9, rings=3, rough=0.12):
        """A low dome (snow drift, earth, hay heap): ellipse size[0] x size[1], height size[2]."""
        rnd = random.Random(seed)
        vs, fs = [], []
        for i in range(rings):
            t = i / rings
            z = math.sin(t * math.pi * 0.5)
            rr = math.cos(t * math.pi * 0.5)
            for k in range(seg):
                a = 2 * math.pi * (k + 0.5 * i) / seg
                j = 1.0 + rnd.uniform(-rough, rough)
                vs.append(Vector((math.cos(a) * rr * size[0] * 0.5 * j, math.sin(a) * rr * size[1] * 0.5 * j,
                                  z * size[2] * (1.0 + rnd.uniform(-rough, rough) * 0.5) if i else 0.0)))
        vs.append(Vector((0, 0, size[2])))
        top = len(vs) - 1
        for i in range(rings - 1):
            for k in range(seg):
                k1 = (k + 1) % seg
                fs.append(((i * seg + k, i * seg + k1, (i + 1) * seg + k1, (i + 1) * seg + k), m))
        for k in range(seg):
            fs.append((((rings - 1) * seg + k, (rings - 1) * seg + (k + 1) % seg, top), m))
        fs.append((tuple(reversed(range(seg))), m))
        self._emit([Vector(at) + p for p in vs], fs, m)

    def slab(self, pts, thick, m, side_m=None, bot_m=None, jitter=0.0):
        """A flat plate from 3+ corner points (counter-clockwise seen from the top side), thickness along -normal."""
        P = [Vector(p) for p in pts]
        n = Vector((0.0, 0.0, 0.0))          # Newell's normal: robust for any (slightly folded) polygon
        for i in range(len(P)):
            a, b = P[i], P[(i + 1) % len(P)]
            n.x += (a.y - b.y) * (a.z + b.z)
            n.y += (a.z - b.z) * (a.x + b.x)
            n.z += (a.x - b.x) * (a.y + b.y)
        n.normalize()
        Q = [p - n * thick for p in P]
        k = len(P)
        vs = P + Q
        fs = [(tuple(range(k)), m), (tuple(reversed(range(k, 2 * k))), bot_m or m)]
        for i in range(k):
            i1 = (i + 1) % k
            fs.append(((i, k + i, k + i1, i1), side_m or m))
        self._emit(vs, fs, m, jitter)

    def poly(self, pts, m, faces=None):
        """Raw polygon(s) from points (one face when faces is None)."""
        if faces is None:
            faces = [tuple(range(len(pts)))]
        self._emit([Vector(p) for p in pts], [(f, m) for f in faces], m)

    def prism(self, profile, depth, at, m, rot=(0, 0, 0), side_m=None, jitter=0.0):
        """Extrude a 2D profile [(x, z)...] (counter-clockwise, seen from -Y) by depth along +Y; centred on y."""
        R = deg(rot)
        k = len(profile)
        vs = []
        for y in (-depth * 0.5, depth * 0.5):
            for (x, z) in profile:
                vs.append(Vector(at) + R @ Vector((x, y, z)))
        fs = [(tuple(range(k)), side_m or m), (tuple(reversed(range(k, 2 * k))), side_m or m)]
        for i in range(k):
            i1 = (i + 1) % k
            fs.append(((i1, i, k + i, k + i1), m))
        self._emit(vs, fs, m, jitter)

    def strip(self, a, b, w, h, m, n):
        """A cheap batten / rib: three faces (front and two sides) standing h out of a surface with normal n,
        running from a to b, width w. 6 triangles."""
        a, b, n = Vector(a), Vector(b), Vector(n).normalized()
        ax = (b - a).normalized()
        s = ax.cross(n).normalized() * (w * 0.5)
        up = n * h
        vs = [a - s, a + s, b + s, b - s, a - s + up, a + s + up, b + s + up, b - s + up]
        fs = [((4, 5, 6, 7), m), ((0, 4, 7, 3), m), ((1, 2, 6, 5), m)]
        self._emit(vs, fs, m)

    def loft(self, rings, m, cap_m=None, cap_m2=None, mats=None, jitter=0.0):
        """Rings of equal point counts (lists of 3D points, in order round the shape) joined into one skin;
        both ends capped. mats(j, k) -> colour name per side face (j = ring gap, k = side) if given."""
        n = len(rings[0])
        vs = [Vector(p) for r in rings for p in r]
        fs = []
        for j in range(len(rings) - 1):
            for k in range(n):
                k1 = (k + 1) % n
                mm = mats(j, k) if mats else m
                fs.append(((j * n + k, j * n + k1, (j + 1) * n + k1, (j + 1) * n + k), mm))
        fs.append((tuple(reversed(range(n))), cap_m or m))
        last = (len(rings) - 1) * n
        fs.append((tuple(range(last, last + n)), cap_m2 or cap_m or m))
        self._emit(vs, fs, m, jitter)

    def indoor(self, inside, parts=("body",), keep=("glass", "hole", "water"), merge=None):
        """Faces whose centre lies inside a roofed room take the in_ twin of their colour, so the game's
        snow (which falls on every up-facing surface) stays off inner log walls, beams and shelves.
        inside(Vector) -> bool decides what is indoors."""
        n = 0
        for p in self.parts:
            if p.name not in parts:
                continue
            new = []
            for (idx, mm) in p.f:
                if not mm.startswith(("in_", "glow")) and mm not in keep:
                    c = sum((p.v[i] for i in idx), Vector((0.0, 0.0, 0.0))) / len(idx)
                    if inside(c):
                        mm = "in_" + (merge or {}).get(mm, mm)
                        n += 1
                new.append((idx, mm))
            p.f = new
        return n

    def col(self, size, at, rot=(0, 0, 0)):
        if NO_COLLIDERS:          # things that are carried or towed get no static colliders of their own
            return
        mw = self.stack[-1] @ Matrix.Translation(Vector(at)) @ deg(rot)
        self.cols.append((Vector(size), mw))

    # ---- output
    def tris(self):
        return sum(sum(len(i) - 2 for (i, _m) in p.f) for p in self.parts)

    def bounds(self):
        pts = [v for p in self.parts for v in p.v]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        return lo, hi

    def build_objects(self, coll):
        objs = []
        for p in self.parts:
            if not p.f:
                continue
            me = bpy.data.meshes.new(self.name + "_" + p.name)
            names = []
            for (_i, mm) in p.f:
                if mm not in names:
                    names.append(mm)
            verts = [tuple(v - p.origin) for v in p.v]
            me.from_pydata(verts, [], [i for (i, _m) in p.f])
            for nm in names:
                me.materials.append(mat(nm))
            for poly, (_i, mm) in zip(me.polygons, p.f):
                poly.material_index = names.index(mm)
                poly.use_smooth = False
            me.validate(clean_customdata=False)
            me.update()
            ob = bpy.data.objects.new(_free(p.name if len(self.parts) > 1 else self.name), me)
            ob.location = p.origin
            coll.objects.link(ob)
            objs.append(ob)
        for i, (size, mw) in enumerate(self.cols):
            me = bpy.data.meshes.new("col%d" % i)
            sx, sy, sz = size * 0.5
            me.from_pydata([(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
                            (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)], [],
                           [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)])
            ob = bpy.data.objects.new(_free("col%02d-convcolonly" % i), me)
            ob.matrix_world = mw
            ob.hide_render = True
            coll.objects.link(ob)
            objs.append(ob)
        return objs

    def save(self, keep=True):
        os.makedirs(self.out, exist_ok=True)
        coll = bpy.data.collections.new(self.name)
        bpy.context.scene.collection.children.link(coll)
        objs = self.build_objects(coll)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        path = os.path.join(self.out, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                                  export_yup=True, export_animations=False, export_cameras=False,
                                  export_lights=False, export_materials="EXPORT")
        lo, hi = self.bounds()
        d = hi - lo
        nm = len({mm for p in self.parts for (_i, mm) in p.f})
        print("[prop] %-26s tris=%5d colours=%2d size x=%.2f up=%.2f deep=%.2f parts=%d cols=%d -> %s" % (
            self.name, self.tris(), nm, d.x, d.z, d.y, len([p for p in self.parts if p.f]), len(self.cols),
            os.path.relpath(path, ROOT).replace("\\", "/")))
        if self.anchors:
            print("[prop] %s anchors (Godot x, y, z): %s" % (self.name, ", ".join(
                "%s=(%.2f, %.2f, %.2f)" % (k, v[0], v[2], -v[1]) for k, v in self.anchors.items())))
        for o in [o for o in objs if "colonly" in o.name]:
            o.hide_set(True)
        coll.hide_render = True
        key = self.name
        if os.path.basename(self.out) not in ("art", "items"):
            key = self.name + "@" + os.path.basename(self.out)
        REG[key] = (coll, self)
        return coll


REG = {}


# ---------------------------------------------------------------- proof pictures (Workbench: flat, cavity, outline)
def studio(bg="#e9e2d0"):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    sh.shadow_intensity = 0.3
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.show_object_outline = True
    sh.object_outline_color = (0.10, 0.09, 0.14)
    sc.display.light_direction = (0.35, 0.45, 0.82)
    sc.display.render_aa = "8"
    w = bpy.data.worlds.new("W")
    w.color = lin(bg)[:3]
    sc.world = w
    sc.view_settings.view_transform = "Standard"
    me = bpy.data.meshes.new("Ground")
    s = 80.0
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    gm = bpy.data.materials.new("ground_pic")
    gm.diffuse_color = lin("#f2ece0")
    me.materials.append(gm)
    g = bpy.data.objects.new("Ground", me)
    sc.collection.objects.link(g)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


_PERSON = []


def person():
    """The game's Quaternius farmer, scaled to 1.80 m, for size checks (hidden unless asked)."""
    if _PERSON:
        return _PERSON[0]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "models", "toon", "people", "farmer.glb"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH":
            for mm in o.data.materials:
                if mm and mm.node_tree:
                    for nd in mm.node_tree.nodes:
                        if nd.type == "BSDF_PRINCIPLED" and not nd.inputs["Base Color"].is_linked:
                            mm.diffuse_color = nd.inputs["Base Color"].default_value[:]
    root = bpy.data.objects.new("PersonRoot", None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in new if o.type == "MESH" for c in o.bound_box]
    h = max(p.z for p in pts) - min(p.z for p in pts)
    root.scale = (1.8 / h,) * 3
    root["objs"] = [o.name for o in new]
    _PERSON.append(root)
    show_person(False)
    return root


def show_person(on, at=(0, 0, 0), face=(0.0, -1.0)):
    if not _PERSON:
        return
    root = _PERSON[0]
    root.location = at
    root.rotation_euler = (0.0, 0.0, math.atan2(face[0], -face[1]))
    for nm in root["objs"]:
        o = bpy.data.objects.get(nm)
        if o:
            o.hide_render = not on


def _shoot(cam, path, look, direction, dist, size, lens=50.0, ortho=0.0):
    sc = bpy.context.scene
    d = Vector(direction).normalized()
    cam.data.type = "ORTHO" if ortho > 0 else "PERSP"
    if ortho > 0:
        cam.data.ortho_scale = ortho
    cam.data.lens = lens
    cam.data.clip_end = 500.0
    cam.location = Vector(look) + d * dist
    cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


VIEWS = [("front34", (0.8, -1.0, 0.55)), ("front", (0.0, -1.0, 0.18)), ("side", (1.0, 0.0, 0.16)),
         ("back34", (-0.8, 1.0, 0.6)), ("top", (0.35, -0.5, 1.7))]


def only(names):
    for k, (coll, _m) in REG.items():
        coll.hide_render = k not in names


def pics(name, cam, fit=None, extra=None, person_side=1.0, size=(560, 440), hide_parts=()):
    """Frames for the standard sheet: five views + one next to a 1.80 m person (+ extra shots).
    fit = (centre, radius) to share one framing between models (stages that must line up)."""
    coll, m = REG[name]
    only([name])
    for o in coll.objects:
        o.hide_render = "colonly" in o.name or any(o.name.startswith(h) for h in hide_parts)
    lo, hi = m.bounds()
    if fit is None:
        c = (lo + hi) * 0.5
        rad = max((hi - lo).length * 0.5, 0.15)
    else:
        c, rad = Vector(fit[0]), fit[1]
    fr = os.path.join(SHOTS, name + "_frames")
    os.makedirs(fr, exist_ok=True)
    half = math.atan(18.0 * size[1] / size[0] / 50.0)
    dist = rad / math.sin(half) * 1.02
    show_person(False)
    for vn, d in VIEWS:
        _shoot(cam, os.path.join(fr, vn + ".png"), c, d, dist, size)
    # next to a person, orthographic from the front-quarter so heights compare truly
    px = hi.x + 0.55 if person_side > 0 else lo.x - 0.55
    show_person(True, (px, (lo.y + hi.y) * 0.5, 0.0), (0.4, -1.0))
    top = max(hi.z, 1.8)
    look = Vector(((min(lo.x, px - 0.3) + max(hi.x, px + 0.3)) * 0.5, (lo.y + hi.y) * 0.5, top * 0.5))
    span = max(max(hi.x, px + 0.3) - min(lo.x, px - 0.3), top * size[0] / size[1]) * 1.15
    _shoot(cam, os.path.join(fr, "vs.png"), look, (0.12, -1.0, 0.08), 60.0, size, ortho=span)
    show_person(False)
    for (vn, look, d, dist, kw) in (extra or []):
        if kw.get("person"):
            show_person(True, kw["person"], kw.get("face", (0.0, -1.0)))
        hp = kw.get("hide", ())
        for o in coll.objects:
            o.hide_render = "colonly" in o.name or any(o.name.startswith(h) for h in hp)
        _shoot(cam, os.path.join(fr, vn + ".png"), look, d, dist, kw.get("size", size), kw.get("lens", 50.0))
        show_person(False)
    for o in coll.objects:
        o.hide_render = "colonly" in o.name
    print("[prop] pictures -> %s" % os.path.relpath(fr, ROOT))


def lineup(names, cam, tag, fit, views=(("front34", (0.8, -1.0, 0.55)),), size=(560, 440), hide_parts=()):
    """The same camera for several models (stages, broken vs mended): shots/full/<tag>_frames/<view>_<name>.png"""
    fr = os.path.join(SHOTS, tag + "_frames")
    os.makedirs(fr, exist_ok=True)
    c, rad = Vector(fit[0]), fit[1]
    half = math.atan(18.0 * size[1] / size[0] / 50.0)
    dist = rad / math.sin(half) * 1.02
    for nm in names:
        only([nm])
        coll, _m = REG[nm]
        for o in coll.objects:
            o.hide_render = "colonly" in o.name or any(o.name.startswith(h) for h in hide_parts)
        for vn, d in views:
            _shoot(cam, os.path.join(fr, "%s__%s.png" % (vn, nm)), c, d, dist, size)
        for o in coll.objects:
            o.hide_render = "colonly" in o.name


def args():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MATS.clear()
    REG.clear()
    _PERSON.clear()
