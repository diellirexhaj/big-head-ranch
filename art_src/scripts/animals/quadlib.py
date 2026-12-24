# Big Head Ranch - four-legged animals built from anatomy, by script (Blender 5.2, no AI, no downloads).
#
# One animal = one SPEC (a python dict in its own file, see goat.py):
#   trunk    stations along the spine from rump to nose (centre, tilt, half height, half width):
#            the side silhouette is drawn by these numbers the way a modeller traces a side photo
#   legs     joint stations from the shoulder / hip mass down to the pastern; cloven hooves are added
#   parts    horns, ears, eyes, beard, tail (small lofts)
#   bones    the same names as the Quaternius animal pack (Body, Torso, Neck.., Head, FrontUpperLeg.L ..)
#            so the game's animated-body code drives it like the pack cow
#   paint    which facets get which of the two or three coat tones
# The library lofts flat-shaded rings, skins every vertex from its station, keys the clips
# (Idle, Idle_2, Idle_Headlow, Walk, Gallop, Eating, Rest, Death, Carcass) with a small leg IK and
# writes ONE skinned GLB with all clips.
import bpy, math, os, sys
from mathutils import Vector, Quaternion, Matrix

X = Vector((1.0, 0.0, 0.0))
ANG = [80.0, 48.0, 14.0, -20.0, -54.0, -80.0]      # half ring, top to bottom -> 12 sides


def lin(hexcol):
    h = hexcol.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], 1.0)


class Build:
    def __init__(self, spec):
        self.spec = spec
        self.v = []          # Vector
        self.w = []          # {bone: weight}
        self.f = []          # (indices, material name)
        self.mats = list(spec["palette"].keys())

    def vert(self, co, weights):
        self.v.append(Vector(co))
        self.w.append(dict(weights))
        return len(self.v) - 1

    def face(self, idx, mat):
        self.f.append((list(idx), mat))

    # ---- trunk: rump -> belly -> chest -> neck -> head as ONE skin ----
    def trunk(self):
        sp = self.spec
        st = sp["trunk"]
        rings = []
        for s in st:
            cy, cz, tilt, hh, w = s["c"][0], s["c"][1], math.radians(s.get("tilt", 0.0)), s["hh"], s["w"]
            pear, e = s.get("pear", 0.0), s.get("e", 2.0)
            u = Vector((0.0, math.sin(tilt), math.cos(tilt)))
            c = Vector((0.0, cy, cz))
            half = []
            for a in ANG:
                ar = math.radians(a)
                ca, sa = math.cos(ar), math.sin(ar)
                x = w * (abs(ca) ** (2.0 / e)) * (1.0 + pear * (-sa))
                vv = hh * math.copysign(abs(sa) ** (2.0 / e), sa)
                half.append((x, vv))
            ring = []
            for (x, vv) in half:                       # right side, top -> bottom
                ring.append(self.vert(c + X * x + u * vv, s["wt"]))
            for (x, vv) in reversed(half):             # left side, bottom -> top
                ring.append(self.vert(c - X * x + u * vv, s["wt"]))
            rings.append(ring)
        n = 12
        for j in range(len(rings) - 1):
            for k in range(n):
                row = "spine" if k == 11 else ("belly" if k == 5 else (k if k < 5 else 10 - k))
                mat = self._paint(j, row)
                a, b = rings[j], rings[j + 1]
                self.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], mat)
        for (ring, s, mat) in ((rings[0], st[0], sp.get("rump_mat", "coat")), (rings[-1], st[-1], sp.get("nose_mat", "muzzle"))):
            c = Vector((0.0, 0.0, 0.0))
            for i in ring:
                c += self.v[i]
            ci = self.vert(c / len(ring), s["wt"])
            for k in range(n):
                self.face([ring[k], ring[(k + 1) % n], ci], mat)

    def _paint(self, span, row):
        mat = "coat"
        for (a, b, rows, m) in self.spec.get("paint", []):
            if a <= span <= b and row in rows:
                mat = m
        return mat

    # ---- a tube through points: legs, horns, tail, beard ----
    def tube(self, pts, sides, mats, mirror=1.0, cap_start=False, cap_end=True, tip=False):
        """pts: list of dicts {p:(x,y,z), rf: fore-aft radius, rs: side radius, wt:{...}}; mats: one per span."""
        P = [Vector((d["p"][0] * mirror, d["p"][1], d["p"][2])) for d in pts]
        rings = []
        last = len(P) - 1
        for i, d in enumerate(pts):
            if tip and i == last:
                rings.append([self.vert(P[i], d["wt"])])
                continue
            t = (P[min(i + 1, last)] - P[max(i - 1, 0)]).normalized()
            if "t" in d:
                t = Vector((d["t"][0] * mirror, d["t"][1], d["t"][2])).normalized()
            S = (X - t * X.dot(t)).normalized()
            F = t.cross(S).normalized()
            ring = []
            for k in range(sides):
                a = math.tau * k / sides
                ring.append(self.vert(P[i] + F * (d["rf"] * math.cos(a)) + S * (d["rs"] * math.sin(a)), d["wt"]))
            rings.append(ring)
        for j in range(len(rings) - 1):
            a, b = rings[j], rings[j + 1]
            m = mats[min(j, len(mats) - 1)]
            for k in range(sides):
                if len(b) == 1:
                    self.face([a[k], a[(k + 1) % sides], b[0]], m)
                else:
                    self.face([a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]], m)
        for (do, ring, d, m) in ((cap_start, rings[0], pts[0], mats[0]), (cap_end and not tip, rings[-1], pts[-1], mats[-1])):
            if do and len(ring) > 1:
                c = Vector((0.0, 0.0, 0.0))
                for i in ring:
                    c += self.v[i]
                ci = self.vert(c / len(ring), d["wt"])
                for k in range(sides):
                    self.face([ring[k], ring[(k + 1) % sides], ci], m)
        return rings

    def hoof(self, x, y, ztop, wt, mirror, s=1.0, ly=1.0):
        """Cloven hoof: two toes with a gap, longer in front, sloped wall. s = size, ly = length against that
        (a pig trotter is short for its width)."""
        for side in (-1.0, 1.0):
            cx = (x + side * 0.0135 * s) * mirror
            top = [(-0.0105, -0.026), (0.0105, -0.026), (0.0105, 0.020), (-0.0105, 0.020)]
            bot = [(-0.0125, -0.046), (0.0125, -0.046), (0.0125, 0.022), (-0.0125, 0.022)]
            tip_in = side * 0.004 * s                  # toes point a little apart at the front
            a = [self.vert((cx + px * s + (tip_in * mirror if py < 0 else 0.0), y + py * s * ly, ztop), wt) for (px, py) in top]
            b = [self.vert((cx + px * s + (tip_in * 1.6 * mirror if py < 0 else 0.0), y + py * s * ly, 0.0), wt) for (px, py) in bot]
            for k in range(4):
                self.face([a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]], "hoof")
            self.face([a[3], a[2], a[1], a[0]], "hoof")
            self.face([b[0], b[1], b[2], b[3]], "hoof")

    def solid_hoof(self, x, y, ztop, wt, mirror, s=1.0):
        """A horse's hoof: one rounded wall (8 sides), wider at the ground, the toe sloping forward."""
        cx = x * mirror
        top, bot = [], []
        for k in range(8):
            a_ = math.tau * k / 8.0
            ca, sa = math.cos(a_), math.sin(a_)
            top.append(self.vert((cx + 0.020 * s * ca, y + 0.020 * s * sa - 0.004 * s, ztop), wt))
            fwd = 0.012 * s if sa < 0 else 0.0                # the toe reaches forward at the ground
            bot.append(self.vert((cx + 0.026 * s * ca, y + 0.026 * s * sa - fwd, 0.0), wt))
        for k in range(8):
            self.face([top[k], top[(k + 1) % 8], bot[(k + 1) % 8], bot[k]], "hoof")
        self.face(list(reversed(top)), "hoof")
        self.face(bot, "hoof")

    def ear(self, base, tip, hh, th, wt, mirror, mat_out="coat", mat_in="coat", droop=0.0, wide=None, at=0.42):
        """A leaf: base point, tip point, a ring of four between them. wide = the direction the blade is
        broad in (default straight up: an ear that sticks out sideways like the goat's); give it for an
        ear that stands up (pig). at = where along the ear the blade is broadest."""
        b = Vector((base[0] * mirror, base[1], base[2]))
        t = Vector((tip[0] * mirror, tip[1], tip[2]))
        ax = (t - b)
        mid = b + ax * at + Vector((0, 0, droop))
        up = Vector((0.0, 0.0, 1.0))
        if wide is not None:
            up = Vector((wide[0] * mirror, wide[1], wide[2]))
            up = (up - ax.normalized() * up.dot(ax.normalized())).normalized()
        fw = ax.normalized().cross(up).normalized()
        ib = self.vert(b, wt)
        it = self.vert(t, wt)
        r = [self.vert(mid + up * hh, wt), self.vert(mid + fw * th, wt), self.vert(mid - up * hh * 0.8, wt), self.vert(mid - fw * th, wt)]
        for k in range(4):
            front = (fw.dot(self.v[r[k]] - mid) + fw.dot(self.v[r[(k + 1) % 4]] - mid)) * (1.0 if fw.y < 0 else -1.0)
            m = mat_in if front > 0 else mat_out
            self.face([ib, r[k], r[(k + 1) % 4]], m)
            self.face([it, r[(k + 1) % 4], r[k]], m)

    def blade_ear(self, base, tip, hh, th, wt, mirror, mat_out="coat", mat_in="coat", wide=(1.0, 0.0, 0.0), at=0.4,
                  bw=0.04, cup=0.015, flop=0.0):
        """A standing ear with a broad base (pig, cow, dog): a cupped blade, darker inside. base = the middle
        of the edge on the skull, bw = half that edge, hh = half width at its broadest (at), th = thickness,
        cup = how hollow the inside is, flop = how far the tip nods forward. wide = the way the blade is broad."""
        b = Vector((base[0] * mirror, base[1], base[2]))
        t = Vector((tip[0] * mirror, tip[1], tip[2]))
        L = (t - b).length
        a = (t - b).normalized()
        w = Vector((wide[0] * mirror, wide[1], wide[2]))
        w = (w - a * w.dot(a)).normalized()
        f = a.cross(w).normalized()
        if f.y > 0:                                   # f = the side the hollow faces: the front
            f = -f
        m1, m2 = b + a * (at * L), b + a * (0.78 * L) + f * (flop * 0.35)
        o = [self.vert(p, wt) for p in (b - w * bw, b + w * bw, m1 + w * hh, m2 + w * hh * 0.55, t + f * flop,
                                        m2 - w * hh * 0.55, m1 - w * hh)]
        bl, br, mr, ur, tp, ul, ml = o
        for (off, mat, flip) in ((0.0, mat_in, False), (th, mat_out, True)):
            c1 = self.vert(m1 - f * (cup + off), wt)
            c2 = self.vert(m2 - f * (cup * 0.6 + off * 0.8), wt)
            for q in ([bl, br, c1], [br, mr, c1], [ml, bl, c1], [mr, ur, c2, c1], [ul, ml, c1, c2], [ur, tp, c2], [tp, ul, c2]):
                self.face(list(reversed(q)) if flip else q, mat)

    def stud(self, c, n, r, depth, mat, wt, mirror, sides=4, tall=1.0):
        """A small low pyramid on a surface (nostril, dew claw pad, spot): c centre, n the way it faces."""
        cc = Vector((c[0] * mirror, c[1], c[2]))
        nn = Vector((n[0] * mirror, n[1], n[2])).normalized()
        ref = X if abs(nn.x) < 0.9 else Vector((0.0, 0.0, 1.0))
        a1 = (ref - nn * ref.dot(nn)).normalized()
        a2 = nn.cross(a1).normalized()
        ring = []
        for k in range(sides):
            a = math.tau * (k + 0.5) / sides
            ring.append(self.vert(cc + a1 * (r * math.cos(a)) + a2 * (r * tall * math.sin(a)), wt))
        top = self.vert(cc + nn * depth, wt)
        for k in range(sides):
            self.face([ring[k], ring[(k + 1) % sides], top], mat)

    def eye(self, c, r, depth, wt, mirror, pupil="bar"):
        cx = c[0] * mirror
        sgn = 1.0 if cx > 0 else -1.0
        ring = []
        for k in range(6):
            a = math.tau * k / 6.0
            ring.append(self.vert((cx, c[1] + r * math.cos(a), c[2] + r * 0.82 * math.sin(a)), wt))
        top = self.vert((cx + sgn * depth, c[1], c[2]), wt)
        for k in range(6):
            self.face([ring[k], ring[(k + 1) % 6], top], "eye")
        # a dark lid line around the eye so it reads from across the pen
        rim = []
        for k in range(6):
            a = math.tau * k / 6.0
            rim.append(self.vert((cx - sgn * depth * 0.25, c[1] + r * 1.42 * math.cos(a), c[2] + r * 1.22 * math.sin(a)), wt))
        for k in range(6):
            self.face([rim[k], rim[(k + 1) % 6], ring[(k + 1) % 6], ring[k]], "pupil")
        if pupil != "bar":                             # "none": a plain small eye inside its lid line
            return
        # the goat's level pupil: a small dark bar, a hair proud of the eye
        px = cx + sgn * depth * 0.52
        bar = [self.vert((px, c[1] - r * 0.62, c[2]), wt), self.vert((px, c[1], c[2] + r * 0.24), wt),
               self.vert((px, c[1] + r * 0.62, c[2]), wt), self.vert((px, c[1], c[2] - r * 0.24), wt)]
        tip = self.vert((cx + sgn * depth * 1.22, c[1], c[2]), wt)
        for k in range(4):
            self.face([bar[k], bar[(k + 1) % 4], tip], "pupil")

    # ---- mesh object ----
    def to_object(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.v], [], [f[0] for f in self.f])
        pal = self.spec["palette"]
        names = self.spec.get("mat_names", {})
        for key in self.mats:
            m = bpy.data.materials.new(names.get(key, key))
            m.use_nodes = True
            col = lin(pal[key])
            for nd in m.node_tree.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    nd.inputs["Base Color"].default_value = col
                    nd.inputs["Roughness"].default_value = 0.9
            m.diffuse_color = col
            me.materials.append(m)
        for i, p in enumerate(me.polygons):
            p.material_index = self.mats.index(self.f[i][1])
            p.use_smooth = False
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        # outward normals: every island is closed or nearly so
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        me.update()
        bones = set()
        for d in self.w:
            bones.update(d.keys())
        for b in sorted(bones):
            ob.vertex_groups.new(name=b)
        for i, d in enumerate(self.w):
            tot = sum(d.values()) or 1.0
            for b, wv in d.items():
                ob.vertex_groups[b].add([i], wv / tot, "REPLACE")
        return ob


def mirror_name(n, mirror):
    return n.replace(".L", ".R") if mirror < 0 else n


def mirror_wt(wt, mirror):
    return {mirror_name(k, mirror): v for k, v in wt.items()}


def build_mesh(spec):
    b = Build(spec)
    b.trunk()
    for leg in spec["legs"]:
        for mirror in (1.0, -1.0):
            pts = [dict(d, wt=mirror_wt(d["wt"], mirror)) for d in leg["pts"]]
            b.tube(pts, 8, leg["mats"], mirror=mirror, cap_start=False, cap_end=True)
            last = leg["pts"][-1]
            if leg.get("solid"):
                b.solid_hoof(last["p"][0], last["p"][1], last["p"][2], mirror_wt(last["wt"], mirror), mirror, leg.get("hoof", 1.0))
            else:
                b.hoof(last["p"][0], last["p"][1], last["p"][2], mirror_wt(last["wt"], mirror), mirror, leg.get("hoof", 1.0), leg.get("hoof_len", 1.0))
    for t in spec.get("tubes", []):
        for mirror in ((1.0, -1.0) if t.get("pair") else (1.0,)):
            pts = [dict(d, wt=mirror_wt(d["wt"], mirror)) for d in t["pts"]]
            b.tube(pts, t.get("sides", 5), t["mats"], mirror=mirror, cap_start=t.get("cap_start", False), tip=True)
    for e in spec.get("ears", []):
        for mirror in (1.0, -1.0):
            if e.get("shape") == "blade":
                b.blade_ear(e["base"], e["tip"], e["hh"], e["th"], mirror_wt(e["wt"], mirror), mirror,
                            mat_out=e.get("mat_out", "coat"), mat_in=e.get("mat_in", "coat"), wide=e.get("wide", (1.0, 0.0, 0.0)),
                            at=e.get("at", 0.4), bw=e.get("bw", 0.04), cup=e.get("cup", 0.015), flop=e.get("flop", 0.0))
                continue
            b.ear(e["base"], e["tip"], e["hh"], e["th"], mirror_wt(e["wt"], mirror), mirror, droop=e.get("droop", 0.0),
                  mat_out=e.get("mat_out", "coat"), mat_in=e.get("mat_in", "coat"), wide=e.get("wide"), at=e.get("at", 0.42))
    for e in spec.get("eyes", []):
        for mirror in (1.0, -1.0):
            b.eye(e["c"], e["r"], e["depth"], e["wt"], mirror, e.get("pupil", "bar"))
    for s in spec.get("studs", []):
        for mirror in ((1.0, -1.0) if s.get("pair", True) else (1.0,)):
            b.stud(s["c"], s["n"], s["r"], s["depth"], s.get("mat", "pupil"), mirror_wt(s["wt"], mirror), mirror,
                   s.get("sides", 4), s.get("tall", 1.0))
    return b.to_object(spec["name"].capitalize())


# ---------------------------------------------------------------- rig
def build_rig(spec, mesh_ob):
    ad = bpy.data.armatures.new("AnimalArmature")
    arm = bpy.data.objects.new("AnimalArmature", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for (name, parent, head, tail) in spec["bones"]:
        for mirror in ((1.0, -1.0) if name.endswith(".L") else (1.0,)):
            nm = mirror_name(name, mirror)
            eb = ad.edit_bones.new(nm)
            eb.head = (head[0] * mirror, head[1], head[2])
            eb.tail = (tail[0] * mirror, tail[1], tail[2])
            if parent:
                eb.parent = made[mirror_name(parent, mirror)]
            eb.use_connect = False
            made[nm] = eb
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh_ob.parent = arm
    md = mesh_ob.modifiers.new("Armature", "ARMATURE")
    md.object = arm
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


class Rig2D:
    """Side-view kinematics of the rest pose: every joint as (y, z). Angles are turns about +X:
    positive lowers the front (the animal faces -Y) and swings a hanging leg backwards."""

    def __init__(self, spec, arm):
        self.spec = spec
        self.arm = arm
        self.rest = {}
        self.q = {}
        for b in arm.data.bones:
            self.rest[b.name] = (Vector((b.head_local.y, b.head_local.z)), Vector((b.tail_local.y, b.tail_local.z)))
            self.q[b.name] = b.matrix_local.to_quaternion()
        self.contact = spec["contact"]          # ground contact point of the front / back hoof (y)

    def local_q(self, bone, world_q):
        qb = self.q[bone]
        return qb.inverted() @ world_q @ qb

    def local_x(self, bone, ang):
        return self.local_q(bone, Quaternion(X, ang))


def rot2(v, a):
    c, s = math.cos(a), math.sin(a)
    return Vector((v.x * c - v.y * s, v.x * s + v.y * c))


def ang2(v):
    return math.atan2(v.y, v.x)


def wrap(a):
    while a > math.pi:
        a -= math.tau
    while a < -math.pi:
        a += math.tau
    return a


def ik2(p0, p1r, p2r, p0r, target):
    """Two-bone IK in the side plane. p0r/p1r/p2r: rest joints; p0: where the top joint is now.
    Returns the world turn of the upper and of the lower segment (knee kept to the front)."""
    a = (p1r - p0r).length
    b = (p2r - p1r).length
    d = target - p0
    dist = max(abs(a - b) + 1e-4, min(d.length, (a + b) * 0.9995))
    ft = ang2(d)
    al = math.acos(max(-1.0, min(1.0, (a * a + dist * dist - b * b) / (2.0 * a * dist))))
    best = None
    for sgn in (-1.0, 1.0):
        fa = ft + sgn * al
        k = p0 + Vector((math.cos(fa), math.sin(fa))) * a
        if best is None or k.x < best[1].x:
            best = (fa, k)
    fa, k = best
    end = p0 + Vector((math.cos(ft), math.sin(ft))) * dist
    fb = ang2(end - k)
    return wrap(fa - ang2(p1r - p0r)), wrap(fb - ang2(p2r - p1r))


def pose(rig, c):
    """c: controls. Returns {bone: (quat, loc or None)}."""
    R = rig.rest
    out = {}
    pitch = c.get("pitch", 0.0)
    off = Vector((c.get("dy", 0.0), c.get("dz", 0.0)))
    roll = c.get("roll", 0.0)
    pb = R["Body"][0]
    qbody = Quaternion((0.0, 1.0, 0.0), roll) @ Quaternion(X, pitch) @ Quaternion((0.0, 0.0, 1.0), c.get("yaw", 0.0))
    loc = Vector((c.get("dx", 0.0), off.x, off.y))
    out["Body"] = (rig.local_q("Body", qbody), rig.q["Body"].inverted() @ loc)
    tau = c.get("torso", 0.0)
    beta = c.get("back", 0.0)
    out["Torso"] = (rig.local_q("Torso", Quaternion(X, tau) @ Quaternion((0.0, 0.0, 1.0), c.get("torso_yaw", 0.0))), None)
    out["Back"] = (rig.local_q("Back", Quaternion(X, beta) @ Quaternion((0.0, 0.0, 1.0), c.get("back_yaw", 0.0))), None)

    def carried(parent, world, p):
        pv = pb + off + rot2(R[parent][0] - pb, pitch)
        return pv + rot2(p - R[parent][0], world)

    n1, n2, hd = c.get("neck1", 0.0), c.get("neck2", 0.0), c.get("head", 0.0)
    nyaw, hyaw, htilt = c.get("neck_yaw", 0.0), c.get("head_yaw", 0.0), c.get("head_tilt", 0.0)
    out["Neck1"] = (rig.local_q("Neck1", Quaternion((0.0, 0.0, 1.0), nyaw * 0.5) @ Quaternion(X, n1)), None)
    out["Neck2"] = (rig.local_q("Neck2", Quaternion((0.0, 0.0, 1.0), nyaw * 0.5) @ Quaternion(X, n2)), None)
    out["Head"] = (rig.local_q("Head", Quaternion((0.0, 0.0, 1.0), hyaw) @ Quaternion((0.0, 1.0, 0.0), htilt) @ Quaternion(X, hd)), None)
    for side in ("L", "R"):
        sg = 1.0 if side == "L" else -1.0
        e = c.get("ear" + side, 0.0)
        out["Ear." + side] = (rig.local_q("Ear." + side, Quaternion((0.0, 1.0, 0.0), sg * e) @ Quaternion((0.0, 0.0, 1.0), -sg * c.get("ear_back", 0.0))), None)
    out["Tail1"] = (rig.local_q("Tail1", Quaternion((0.0, 0.0, 1.0), c.get("tail_wag", 0.0)) @ Quaternion(X, c.get("tail", 0.0))), None)

    for side in ("L", "R"):
        # front leg: shoulder -> knee (carpus) -> hoof
        up, lo, ft = "FrontUpperLeg." + side, "FrontLowerLeg." + side, "FrontFoot." + side
        wpar = pitch + tau
        leg = c["F" + side]
        if leg[0] == "ik":
            p0 = carried("Torso", wpar, R[up][0])
            p2r = Vector((rig.contact["front"], 0.0))
            da, db = ik2(p0, R[lo][0], p2r, R[up][0], Vector((leg[1], leg[2])))
            foot_w = leg[3] if len(leg) > 3 else 0.0
            out[up] = (rig.local_x(up, da - wpar), None)
            out[lo] = (rig.local_x(lo, db - da), None)
            out[ft] = (rig.local_x(ft, foot_w - db), None)
        else:
            out[up] = (rig.local_x(up, leg[1]), None)
            out[lo] = (rig.local_x(lo, leg[2]), None)
            out[ft] = (rig.local_x(ft, leg[3]), None)
        # hind leg: hip -> stifle -> (hock, rigid in the solve) -> hoof
        th, ga, ca, hf = "BackLeg." + side, "BackUpperLeg." + side, "BackLowerLeg." + side, "BackFoot." + side
        wpar = pitch + beta
        leg = c["H" + side]
        if leg[0] == "ik":
            p0 = carried("Back", wpar, R[th][0])
            p2r = Vector((rig.contact["back"], 0.0))
            da, db = ik2(p0, R[ga][0], p2r, R[th][0], Vector((leg[1], leg[2])))
            hock = leg[3] if len(leg) > 3 else 0.0
            foot_w = leg[4] if len(leg) > 4 else 0.0
            out[th] = (rig.local_x(th, da - wpar), None)
            out[ga] = (rig.local_x(ga, db - da), None)
            out[ca] = (rig.local_x(ca, hock), None)
            out[hf] = (rig.local_x(hf, foot_w - db - hock), None)
        else:
            out[th] = (rig.local_x(th, leg[1]), None)
            out[ga] = (rig.local_x(ga, leg[2]), None)
            out[ca] = (rig.local_x(ca, leg[3]), None)
            out[hf] = (rig.local_x(hf, leg[4]), None)
    return out


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def step_target(rest_y, phase, stride, lift, stance):
    """Foot path through one step: on the ground from front to back, then lifted forward again.
    Returns (y, z, 0..1 swing amount)."""
    p = phase % 1.0
    if p < stance:
        u = p / stance
        return rest_y - stride * 0.5 + stride * u, 0.0, 0.0
    s = (p - stance) / (1.0 - stance)
    return rest_y + stride * 0.5 - stride * smooth(s), lift * math.sin(math.pi * s) ** 0.9, math.sin(math.pi * s)


def stand(rig, c=None, fl=0.0, fr=0.0, hl=0.0, hr=0.0):
    c = dict(c or {})
    c.setdefault("FL", ("ik", rig.contact["front"] + fl, 0.0))
    c.setdefault("FR", ("ik", rig.contact["front"] + fr, 0.0))
    c.setdefault("HL", ("ik", rig.contact["back"] + hl, 0.0))
    c.setdefault("HR", ("ik", rig.contact["back"] + hr, 0.0))
    return c


def clip_walk(rig, t, g):
    c = {}
    ph = g["phases"]
    for key, kind in (("FL", "front"), ("FR", "front"), ("HL", "back"), ("HR", "back")):
        y, z, sw = step_target(rig.contact[kind], t + ph[key], g["stride"], g["lift_f"] if kind == "front" else g["lift_b"], g["stance"])
        if kind == "front":
            c[key] = ("ik", y, z, 0.75 * sw)
        else:
            c[key] = ("ik", y, z, -0.55 * sw, 0.5 * sw)
    bob = math.cos(math.tau * 2.0 * t + g.get("bob_ph", 0.0))
    c["dz"] = -g["drop"] + g["bob"] * bob
    c["pitch"] = g.get("pitch", 0.0) + 0.012 * math.sin(math.tau * 2.0 * t)
    c["dx"] = 0.006 * math.sin(math.tau * t)
    c["back_yaw"] = 0.035 * math.sin(math.tau * t)
    c["torso_yaw"] = -0.03 * math.sin(math.tau * t)
    nod = math.sin(math.tau * 2.0 * t + 0.6)
    c["neck1"] = g.get("neck", 0.0) + g["nod"] * nod
    c["neck2"] = g.get("neck", 0.0) * 0.5
    c["head"] = -g["nod"] * 0.8 * nod - g.get("neck", 0.0) * 1.2
    c["tail_wag"] = 0.25 * math.sin(math.tau * t)
    c["tail"] = 0.08 * math.sin(math.tau * 2.0 * t)
    c["earL"] = 0.06 * nod
    c["earR"] = 0.06 * nod
    return c


def bump(t, a, b):
    """0 outside a..b, a smooth hill inside."""
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


def clip_idle(rig, t, look=0.0, low=0.0):
    br = math.sin(math.tau * 2.0 * t)
    c = {"dz": 0.003 * br, "neck1": 0.02 * br + low * 0.55, "neck2": low * 0.35, "head": -0.02 * br - low * 0.35,
         "head_yaw": 0.10 * math.sin(math.tau * t) + look * math.sin(math.tau * t),
         "neck_yaw": look * 0.7 * math.sin(math.tau * t),
         "earL": 0.5 * bump(t, 0.30, 0.38) + 0.4 * bump(t, 0.40, 0.46), "earR": 0.5 * bump(t, 0.70, 0.78),
         "tail_wag": 0.5 * math.sin(math.tau * 6.0 * t) * bump(t, 0.1, 0.35) + 0.4 * math.sin(math.tau * 6.0 * t) * bump(t, 0.6, 0.8),
         "dx": 0.004 * math.sin(math.tau * t)}
    return stand(rig, c)


def clip_eat(rig, t, g):
    # down (0..0.14), graze with small bites, up (0.80..0.94), a look around, loop
    k = smooth(t / 0.14) if t < 0.5 else 1.0 - smooth((t - 0.80) / 0.14)
    bite = math.sin(math.tau * 9.0 * t) * k
    chew = math.sin(math.tau * 14.0 * t) * (1.0 - k)
    c = {"torso": g["torso"] * k, "dz": -g.get("dz", 0.012) * k, "pitch": g.get("pitch", 0.0) * k,
         "neck1": g["neck1"] * k + 0.03 * bite, "neck2": g["neck2"] * k + 0.04 * bite, "head": g["head"] * k + 0.06 * bite + 0.015 * chew,
         "head_yaw": 0.12 * math.sin(math.tau * 2.0 * t) * k, "neck_yaw": 0.16 * math.sin(math.tau * 1.0 * t) * k,
         "tail_wag": 0.45 * math.sin(math.tau * 8.0 * t) * bump(t, 0.3, 0.6),
         "earL": 0.35 * bump(t, 0.52, 0.60), "earR": 0.35 * bump(t, 0.22, 0.30), "ear_back": 0.15 * k}
    st = g.get("step", 1.0)                         # how far the front feet spread while the head is down
    return stand(rig, c, fl=-0.075 * k * st, fr=0.06 * k * st)


def clip_rest(rig, t, g):
    br = math.sin(math.tau * t)
    c = {"dz": -g["down"] + 0.004 * br, "neck1": g.get("neck1", 0.10) + 0.015 * br, "head": g.get("head", -0.10),
         "pitch": g.get("pitch", 0.0), "neck2": g.get("neck2", 0.0),
         "head_yaw": 0.08 * math.sin(math.tau * t), "earL": 0.3 * bump(t, 0.4, 0.5), "tail_wag": 0.3 * math.sin(math.tau * 5 * t) * bump(t, 0.6, 0.8)}
    R = rig.rest
    sh = R["FrontUpperLeg.L"][0]
    c["FL"] = ("ik", sh.x + g["front_fold"][0], g["front_fold"][1], 0.0)
    c["FR"] = ("ik", sh.x + g["front_fold"][0] + 0.03, g["front_fold"][1], 0.0)
    c["HL"] = ("fk",) + tuple(g["hind_fold"])
    c["HR"] = ("fk",) + tuple(g["hind_fold"])
    return c


def clip_death(rig, t, g):
    k = smooth(t)
    k2 = smooth(max(0.0, (t - 0.25) / 0.75))
    c = {"roll": g["roll"] * k2, "dz": -g["down"] * k2 - 0.05 * math.sin(math.pi * min(1.0, t / 0.3)) * (1.0 - k2),
         "dx": g.get("dx", 0.0) * k2, "neck1": 0.5 * k, "neck2": 0.25 * k, "head": -0.2 * k, "tail": 0.6 * k, "ear_back": 0.3 * k}
    fl = g["legs"]
    for key in ("FL", "FR"):
        c[key] = ("fk", fl[0] * k, fl[1] * k, fl[2] * k)
    for key in ("HL", "HR"):
        c[key] = ("fk", fl[3] * k, fl[4] * k, fl[5] * k, fl[6] * k)
    return c


def key_clip(arm, rig, name, frames, fn):
    ad = arm.animation_data or arm.animation_data_create()
    act = bpy.data.actions.new(name)
    slot = None
    try:
        slot = act.slots.new(id_type="OBJECT", name=arm.name)
    except Exception:
        slot = None
    ad.action = act
    if slot is not None:
        try:
            ad.action_slot = slot
        except Exception:
            pass
    for f in range(frames + 1):
        t = (f / float(frames)) if frames > 0 else 0.0
        p = pose(rig, fn(t))
        for bone, (q, loc) in p.items():
            pbone = arm.pose.bones[bone]
            pbone.rotation_quaternion = q
            pbone.keyframe_insert("rotation_quaternion", frame=f)
            if loc is not None:
                pbone.location = loc
                pbone.keyframe_insert("location", frame=f)
    tr = ad.nla_tracks.new()
    tr.name = name
    stp = tr.strips.new(name, 0, act)
    try:
        if slot is not None:
            stp.action_slot = slot
    except Exception:
        pass
    tr.mute = True
    ad.action = None
    return act


def build_clips(spec, arm):
    rig = Rig2D(spec, arm)
    A = spec["anim"]
    acts = {}
    acts["Idle"] = key_clip(arm, rig, "Idle", 80, lambda t: clip_idle(rig, t))
    acts["Idle_2"] = key_clip(arm, rig, "Idle_2", 80, lambda t: clip_idle(rig, t, look=0.45))
    acts["Idle_Headlow"] = key_clip(arm, rig, "Idle_Headlow", 80, lambda t: clip_idle(rig, t, low=A.get("headlow", 1.0)))
    acts["Walk"] = key_clip(arm, rig, "Walk", A["walk"]["frames"], lambda t: clip_walk(rig, t, A["walk"]))
    acts["Gallop"] = key_clip(arm, rig, "Gallop", A["trot"]["frames"], lambda t: clip_walk(rig, t, A["trot"]))
    acts["Eating"] = key_clip(arm, rig, "Eating", 144, lambda t: clip_eat(rig, t, A["eat"]))
    acts["Rest"] = key_clip(arm, rig, "Rest", 80, lambda t: clip_rest(rig, t, A["rest"]))
    acts["Death"] = key_clip(arm, rig, "Death", 24, lambda t: clip_death(rig, t, A["death"]))
    acts["Carcass"] = key_clip(arm, rig, "Carcass", 1, lambda t: clip_death(rig, 1.0, A["death"]))
    return rig, acts


def set_pose(arm, rig, c):
    for bone, (q, loc) in pose(rig, c).items():
        pbone = arm.pose.bones[bone]
        pbone.rotation_quaternion = q
        pbone.location = loc if loc is not None else Vector((0.0, 0.0, 0.0))
    bpy.context.view_layer.update()


def export_glb(arm, mesh_ob, path, extra=()):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for pbone in arm.pose.bones:
        pbone.rotation_quaternion = Quaternion()
        pbone.location = Vector((0.0, 0.0, 0.0))
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh_ob.select_set(True)
    for o in extra:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="NLA_TRACKS", export_yup=True, export_apply=False,
                              export_skins=True, export_materials="EXPORT")
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True


# ---------------------------------------------------------------- pictures (Workbench, flat facets, ink outline)
def studio(bg="#e9e2d0"):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.show_object_outline = True
    sh.object_outline_color = (0.10, 0.09, 0.14)
    sc.display.light_direction = (0.35, 0.45, 0.82)
    sc.display.render_aa = "16"
    w = bpy.data.worlds.new("W")
    w.color = lin(bg)[:3]
    sc.world = w
    sc.view_settings.view_transform = "Standard"
    me = bpy.data.meshes.new("Ground")
    s = 30.0
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    m = bpy.data.materials.new("ground")
    m.diffuse_color = lin(bg)
    me.materials.append(m)
    g = bpy.data.objects.new("Ground", me)
    sc.collection.objects.link(g)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 85.0
    return cam


def shoot(cam, path, look_at, direction, dist, size=(640, 560)):
    sc = bpy.context.scene
    d = Vector(direction).normalized()
    cam.location = Vector(look_at) + d * dist
    cam.rotation_euler = (Vector(look_at) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- coats (colour sets on the same model)
# spec["coats"] = {"black": {"coat": "#3a3331", "light": "#4a4240"}, ...}: palette keys to change on top of
# spec["palette"]; the base coat is called spec.get("coat_name", "base"). The game recolours by MATERIAL
# name (spec["mat_names"]), so coat_table() is what the game's table is copied from.
def coat_names(spec):
    return [spec.get("coat_name", "base")] + list(spec.get("coats", {}).keys())


def coat_colours(spec, variant=None):
    """{palette key: "#hex"} of one coat (None or the base name = the base palette)."""
    pal = dict(spec["palette"])
    if variant and variant != spec.get("coat_name", "base"):
        pal.update(spec.get("coats", {})[variant])
    return pal


def coat_table(spec):
    """{coat name: {material name: "#hex"}} - only the materials that differ from the base."""
    names = spec.get("mat_names", {})
    out = {}
    for v in coat_names(spec)[1:]:
        out[v] = {names.get(k, k): c for k, c in spec["coats"][v].items()}
    return out


def set_coat(spec, ob, variant=None):
    """Paint the built mesh in one coat (materials are in palette order)."""
    pal = coat_colours(spec, variant)
    for i, key in enumerate(spec["palette"].keys()):
        if i >= len(ob.data.materials) or ob.data.materials[i] is None:
            continue
        m = ob.data.materials[i]
        col = lin(pal[key])
        if m.node_tree:
            for nd in m.node_tree.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    nd.inputs["Base Color"].default_value = col
        m.diffuse_color = col


def coat_pictures(spec, ob, cam, fr, mid, k, extra=()):
    """One front-quarter picture per coat (coat_<i>.png) + coats.txt with their names, base first.
    Nothing is written when the spec has no coats."""
    if not spec.get("coats"):
        return
    names = coat_names(spec)
    for i, v in enumerate(names):
        set_coat(spec, ob, v)
        for o in extra:
            _paint_extra(o, coat_colours(spec, v))
        shoot(cam, os.path.join(fr, "coat_%d.png" % i), mid, (0.72, -0.78, 0.30), 6.2 * k, (640, 560))
    set_coat(spec, ob, None)
    for o in extra:
        _paint_extra(o, coat_colours(spec, None))
    with open(os.path.join(fr, "coats.txt"), "w") as f:
        f.write("\n".join(names) + "\n")


# ---------------------------------------------------------------- one call per animal file
ROOT =os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))


def run(spec):
    """Build, export (assets/models/toon/ranch/<name>.glb) and, with --pics, render the picture frames."""
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    name = spec["name"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    ob = build_mesh(spec)
    arm = build_rig(spec, ob)
    extra = []
    if spec.get("fleece"):
        fl = build_fleece(spec)
        fl.parent = arm
        md = fl.modifiers.new("Armature", "ARMATURE")
        md.object = arm
        extra.append(fl)
    rig, acts = build_clips(spec, arm)
    tris = sum(len(p.vertices) - 2 for o in [ob] + extra for p in o.data.polygons)
    zs = [v.co.z for o in [ob] + extra for v in o.data.vertices]
    print("[%s] tris %d verts %d height %.3f clips %s" % (name, tris, len(ob.data.vertices), max(zs) - min(zs), ",".join(sorted(acts.keys()))))
    out = os.path.join(ROOT, "assets", "models", "toon", "ranch", name + ".glb")
    if "--noexport" not in args:
        export_glb(arm, ob, out, extra)
        print("[%s] wrote %s" % (name, out))
    if "--pics" in args:
        pictures(spec, ob, arm, rig, extra)


def pictures(spec, ob, arm, rig, extra=()):
    """The standard proof frames of an animal, framed by its own size (the goat is 1.23 m tall)."""
    name = spec["name"]
    fr = os.path.join(ROOT, "shots", "full", name + "_frames")
    os.makedirs(fr, exist_ok=True)
    open(os.path.join(fr, ".gdignore"), "w").close()       # keeps Godot from importing the frames
    cam = studio()
    A = spec["anim"]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    k = max(max(zs) - min(zs), (max(ys) - min(ys)) * 0.95) / 1.233
    cy = (max(ys) + min(ys)) * 0.5
    mid = (0.0, cy, max(zs) * 0.47)
    hb = arm.data.bones["Head"]
    head_c = (hb.head_local + hb.tail_local) * 0.5
    set_pose(arm, rig, clip_idle(rig, 0.0))
    views = {"side_l": (1, 0, 0.06), "front": (0.0, -1, 0.08), "back": (0.0, 1, 0.10), "side_r": (-1, 0, 0.06),
             "q_front": (0.72, -0.78, 0.30), "q_back": (0.78, 0.72, 0.34), "top": (0.02, -0.05, 1.0)}
    for vn, d in views.items():
        shoot(cam, os.path.join(fr, "turn_%s.png" % vn), mid, d, 6.2 * k, (720, 640))
    coat_pictures(spec, ob, cam, fr, mid, k, extra)
    for o in extra:                                # the shorn animal: its fleece off
        o.hide_render = True
    if extra:
        shoot(cam, os.path.join(fr, "shorn.png"), mid, (0.72, -0.78, 0.30), 6.2 * k, (720, 640))
        shoot(cam, os.path.join(fr, "shorn_side.png"), mid, (1, 0, 0.06), 6.2 * k, (720, 640))
    for o in extra:
        o.hide_render = False
    shoot(cam, os.path.join(fr, "head.png"), (0.0, head_c.y, head_c.z + 0.06 * k), (0.7, -0.75, 0.15), 2.4 * k, (720, 640))
    shoot(cam, os.path.join(fr, "feet.png"), (0.0, cy + 0.1 * k, 0.16 * k), (0.8, -0.6, 0.18), 3.4 * k, (900, 420))
    for i in range(8):
        set_pose(arm, rig, clip_walk(rig, i / 8.0, A["walk"]))
        shoot(cam, os.path.join(fr, "walk_%d.png" % i), mid, (1, 0, 0.04), 6.2 * k, (520, 520))
    for i in range(6):
        set_pose(arm, rig, clip_walk(rig, i / 6.0, A["trot"]))
        shoot(cam, os.path.join(fr, "trot_%d.png" % i), mid, (1, 0, 0.04), 6.2 * k, (520, 520))
    for i, t in enumerate((0.0, 0.07, 0.20, 0.45)):
        set_pose(arm, rig, clip_eat(rig, t, A["eat"]))
        shoot(cam, os.path.join(fr, "eat_%d.png" % i), (0.0, cy - 0.05 * k, mid[2] * 0.86), (1, -0.25, 0.06), 6.4 * k, (560, 520))
    set_pose(arm, rig, clip_rest(rig, 0.0, A["rest"]))
    shoot(cam, os.path.join(fr, "rest.png"), (0.0, cy, mid[2] * 0.6), (0.8, -0.6, 0.25), 6.2 * k, (640, 480))
    set_pose(arm, rig, clip_death(rig, 1.0, A["death"]))
    shoot(cam, os.path.join(fr, "carcass.png"), (0.3 * k, cy, 0.15 * k), (0.5, -0.7, 0.55), 6.6 * k, (640, 480))
    set_pose(arm, rig, clip_idle(rig, 0.0))
    # between pack animals at their sizes in the game
    lineup = spec.get("lineup", [("cow", 1.55, -2.0), ("deer", 1.45, 2.0)])
    who = [("our " if nm.endswith(".glb") else "pack ") + os.path.splitext(os.path.basename(nm))[0] for (nm, h, py) in lineup]
    with open(os.path.join(fr, "lineup.txt"), "w") as f:      # the title of the comparison sheet
        f.write("%s  -  NEW %s  -  %s, at their sizes in the game" % (who[0], name, "  -  ".join(who[1:])))
    for (nm, h, py) in lineup:
        before = set(bpy.data.objects)
        path = os.path.join(ROOT, nm) if nm.endswith(".glb") else os.path.join(ROOT, "assets", "models", "toon", "animals", nm + ".glb")
        if not os.path.exists(path):
            print("[%s] lineup model missing, left out: %s" % (name, path))
            continue
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        roots = [o for o in new if o.parent is None]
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
        for r in roots:
            r.scale = [c * s for c in r.scale]
            r.location.y += py
            r.location.z -= lo * s
        for o in new:
            if o.type == "MESH":
                for m in o.data.materials:
                    if m and m.node_tree:
                        for nd in m.node_tree.nodes:
                            if nd.type == "BSDF_PRINCIPLED":
                                m.diffuse_color = nd.inputs["Base Color"].default_value[:]
    bpy.context.view_layer.update()
    shoot(cam, os.path.join(fr, "lineup_side.png"), (0.0, -0.5, 0.75), (1, 0, 0.05), 17.0, (1500, 560))
    shoot(cam, os.path.join(fr, "lineup_q.png"), (0.0, -0.5, 0.75), (1, -0.45, 0.25), 17.5, (1500, 640))


# ---------------------------------------------------------------- a fleece (sheep): its own mesh "Fleece"
# spec["fleece"] = {"span": (first station, last station), "thick": [one per covered station], "sub": 2,
#   "side": 1.0 (extra thickness on the sides), "shorn": 0.010 (thickness after shearing), "lump": 0.018,
#   "legs": [(leg index, how many top stations, thickness)], "key": "wool"}. The mesh is skinned like the
#   body and has the shape key "Shorn" (the fleece pulled in to a thin coat): the game turns that key and
#   hides the mesh when the sheep is shorn.
def _paint_extra(o, pal):
    for m in o.data.materials:
        if m is None or not m.get("pal_key"):
            continue
        col = lin(pal[m["pal_key"]])
        if m.node_tree:
            for nd in m.node_tree.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    nd.inputs["Base Color"].default_value = col
        m.diffuse_color = col


def _lerp_st(a, b, u):
    wt = {}
    for k_, v in a["wt"].items():
        wt[k_] = wt.get(k_, 0.0) + v * (1.0 - u)
    for k_, v in b["wt"].items():
        wt[k_] = wt.get(k_, 0.0) + v * u

    def f(key, d=0.0):
        return a.get(key, d) * (1.0 - u) + b.get(key, d) * u
    return {"c": (a["c"][0] * (1 - u) + b["c"][0] * u, a["c"][1] * (1 - u) + b["c"][1] * u),
            "tilt": f("tilt"), "hh": f("hh"), "w": f("w"), "pear": f("pear"), "e": f("e", 2.0), "wt": wt}


def _fleece_verts(spec, extra_fn):
    F = spec["fleece"]
    st = spec["trunk"]
    i0, i1 = F["span"]
    sub = F.get("sub", 2)
    th = F["thick"]
    rows = []
    for i in range(i0, i1 + 1):
        steps = sub if i < i1 else 1
        for k_ in range(steps):
            u = k_ / float(sub)
            s_ = _lerp_st(st[i], st[min(i + 1, i1)], u)
            t = th[i - i0] * (1.0 - u) + th[min(i + 1, i1) - i0] * u
            add = extra_fn(t)
            s_["hh"] += add
            s_["w"] += add * F.get("side", 1.0)
            rows.append(s_)
    key = F.get("key", "wool")
    mini = {"palette": {"coat": spec["palette"][key]}, "trunk": rows, "paint": [],
            "rump_mat": "coat", "nose_mat": "coat", "mat_names": {"coat": spec.get("mat_names", {}).get(key, "Wool")}}
    b = Build(mini)
    b.trunk()
    for (li, n, t) in F.get("legs", []):
        leg = spec["legs"][li]
        for mirror in (1.0, -1.0):
            pts = []
            for d in leg["pts"][:n]:
                add = extra_fn(t)
                pts.append(dict(d, rf=d["rf"] + add, rs=d["rs"] + add, wt=mirror_wt(d["wt"], mirror)))
            b.tube(pts, 8, ["coat"], mirror=mirror, cap_start=True, cap_end=True)
    return b


def build_fleece(spec):
    F = spec["fleece"]
    full = _fleece_verts(spec, lambda t: t)
    thin = _fleece_verts(spec, lambda t: F.get("shorn", 0.010))
    ob = full.to_object("Fleece")
    own = ob.data.materials[0]
    same = bpy.data.materials.get(own.name.split(".")[0])     # share the body's "Wool" material (one name to recolour)
    if same is not None and same != own:
        ob.data.materials[0] = same
        bpy.data.materials.remove(own)
    ob.data.materials[0]["pal_key"] = F.get("key", "wool")
    me = ob.data
    me.update()
    lump = F.get("lump", 0.018)
    for i, v in enumerate(me.vertices):          # lumpy wool: every vertex in or out a little along its normal
        r = ((i * 7919 + 17) % 101) / 100.0 * 2.0 - 1.0
        v.co = v.co + v.normal * lump * r
    ob.shape_key_add(name="Basis")
    sk = ob.shape_key_add(name="Shorn")
    for i, v in enumerate(thin.v):
        sk.data[i].co = v
    ob.data.shape_keys.use_relative = True
    sk.relative_key = ob.data.shape_keys.key_blocks["Basis"]
    sk.value = 0.0
    ob.active_shape_key_index = 0
    print("[fleece] keys", ob.data.shape_keys.use_relative, [(k.name, k.value) for k in ob.data.shape_keys.key_blocks])
    return ob


# ---------------------------------------------------------------- a young one from its parent's numbers
def young(spec, name, size=0.56, legs=1.16, body=0.86, short=0.84, head=1.20, elbow=0.50, horn=0.20, drop_tubes=(1,)):
    """Never a shrunk parent: longer legs under a shallower, shorter body, a bigger head with a short
    muzzle, horn buds, no beard, bigger eyes and ears. `size` = its height against the parent's.
    elbow = the height (parent, metres) where the leg leaves the body; drop_tubes = tubes to leave out
    (the goat's beard is tube 1). Look at the pictures and adjust the numbers like for any animal."""
    import copy
    y = copy.deepcopy(spec)
    y["name"] = name

    def zmap(z):
        return z * legs if z <= elbow else elbow * legs + (z - elbow) * body

    def bm(p):                                   # a body point (x, y, z)
        return (p[0] * 0.92, p[1] * short, zmap(p[2]))

    hb = [b for b in spec["bones"] if b[0] == "Head"][0]
    piv = bm(hb[2])

    def hm(p):                                   # a head point: grown round the poll
        q = bm(p)
        return (q[0] * head, piv[1] + (q[1] - piv[1]) * head, piv[2] + (q[2] - piv[2]) * head)

    def fin(q):
        return (q[0] * size, q[1] * size, q[2] * size)

    def is_head(wt):
        return all(k in ("Head", "Ear.L", "Ear.R") for k in wt)

    st = y["trunk"]
    first_head = min(i for i, s in enumerate(st) if is_head(s["wt"]))
    brow = st[first_head + 1]["c"]
    for i, s in enumerate(st):
        c = (0.0, s["c"][0], s["c"][1])
        if is_head(s["wt"]):
            if i > first_head + 1:               # shorter muzzle: pull the face in toward the brow
                c = (0.0, brow[0] + (c[1] - brow[0]) * 0.78, brow[1] + (c[2] - brow[1]) * 0.86)
            q = hm(c)
            s["hh"] *= body * head * size * 1.08
            s["w"] *= 0.92 * head * size * 1.05
        else:
            q = bm(c)
            s["hh"] *= body * size
            s["w"] *= 0.92 * size
        s["c"] = (q[1] * size, q[2] * size)
    for leg in y["legs"]:
        for d in leg["pts"]:
            d["p"] = fin(bm(d["p"]))
            d["rf"] *= size * 1.06
            d["rs"] *= size * 1.06
        leg["hoof"] = size * 1.1
    tubes = []
    for i, t in enumerate(y.get("tubes", [])):
        if i in drop_tubes:
            continue
        headed = is_head(t["pts"][0]["wt"])
        base = t["pts"][0]["p"]
        for d in t["pts"]:
            p0 = d["p"]
            if headed and horn < 1.0:            # horn buds
                p0 = tuple(base[j] + (p0[j] - base[j]) * horn for j in range(3))
                d["rf"] *= 0.7
                d["rs"] *= 0.7
            d["p"] = fin(hm(p0) if headed else bm(p0))
            d["rf"] *= size
            d["rs"] *= size
        tubes.append(t)
    y["tubes"] = tubes
    for e in y.get("ears", []):
        e["base"] = fin(hm(e["base"]))
        e["tip"] = fin(hm(e["tip"]))
        e["hh"] *= size * 1.25
        e["th"] *= size * 1.25
        for key in ("bw", "cup", "flop"):
            if key in e:
                e[key] *= size * 1.25
        e["droop"] = e.get("droop", 0.0) * size
    for e in y.get("eyes", []):
        q = hm(e["c"])
        e["c"] = fin((q[0] * 0.985, q[1], q[2]))
        e["r"] *= size * 1.3
        e["depth"] *= size * 1.3
    for s in y.get("studs", []):
        if is_head(s["wt"]):                     # on the face: follows the shortened muzzle like the trunk does
            c = s["c"]
            c = (c[0], brow[0] + (c[1] - brow[0]) * 0.78, brow[1] + (c[2] - brow[1]) * 0.86)
            s["c"] = fin(hm(c))
        else:
            s["c"] = fin(bm(s["c"]))
        s["r"] *= size * head
        s["depth"] *= size
    bones = []
    for (nm, par, h, t) in y["bones"]:
        headed = nm.startswith("Ear")
        bones.append((nm, par, fin(hm(h) if headed else bm(h)), fin(hm(t) if (headed or nm == "Head") else bm(t))))
    y["bones"] = bones
    y["contact"] = {k: v * short * size for k, v in spec["contact"].items()}
    A = y["anim"]
    for g in ("walk", "trot"):
        A[g]["stride"] *= size * short * 1.1
        A[g]["lift_f"] *= size * legs
        A[g]["lift_b"] *= size * legs
        A[g]["drop"] *= size
        A[g]["bob"] *= size
    belly = min(s["c"][1] - s["hh"] for s in st if not is_head(s["wt"]))
    A["rest"]["down"] = belly - 0.03 * size
    A["rest"]["front_fold"] = (A["rest"]["front_fold"][0] * size, A["rest"]["front_fold"][1] * size)
    body_z = [b for b in bones if b[0] == "Body"][0][2][2]
    A["death"]["down"] = body_z - max(s["w"] for s in st) - 0.004
    return y
