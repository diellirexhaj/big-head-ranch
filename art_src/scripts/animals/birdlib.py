# Big Head Ranch - farm birds built from anatomy, by script (Blender 5.2, no AI, no downloads).
#
# The two-legged sister of quadlib.py (same idea, same picture set, same export). One bird = one SPEC dict
# in its own file (see hen.py), ending with  birdlib.run(SPEC).
#   trunk    stations from the tail root to the beak base, each drawn from the two points a side photo gives
#            (top line and under line, see st()): a teardrop body with the breast low and forward, the back
#            sloping up to the tail, a neck that makes an S, a small wedge head - ONE skin, no seams
#   beak     a split wedge (upper mandible a little longer and hooked, lower one under it)
#   plates   comb, wattles, ear lobes, folded wings (two overlapping plates with a feather step at the back
#            edge), tail feathers (a tent for a hen, sickles for a rooster, a fan for a turkey): flat, faceted
#   legs     a feathered drumstick, a scaly shank, three toes forward and one back
#   bones    Body, Torso, Neck1, Neck2, Head, Wing.L/R, Tail1, Leg.L/R, Shank.L/R, Foot.L/R and the pack's
#            stride markers IKBackLeg.L/R under the feet (the game measures the stride from them)
#   clips    Idle, Idle_2, Idle_Headlow, Walk (the head holds still while the body moves, then snaps forward),
#            Gallop (a run with the wings half out), Eating (peck, peck, look), Rest (sitting, legs gone),
#            Death, Carcass - the same names the game plays on the pack animals
# Rebuild one bird:  tools/art_animal_build.sh hen   (Blender build + proof frames + sheets)
import bpy, math, os, sys
from mathutils import Vector, Quaternion

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from quadlib import X, smooth, bump, lin

Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
ROOT = Q.ROOT


def st(top, bot, w, wt, pear=0.0, e=2.2):
    """A trunk station from a side photo: its top point and its under point (y, z), and the half width."""
    dy, dz = top[0] - bot[0], top[1] - bot[1]
    return {"c": ((top[0] + bot[0]) * 0.5, (top[1] + bot[1]) * 0.5), "tilt": math.degrees(math.atan2(dy, dz)),
            "hh": math.hypot(dy, dz) * 0.5, "w": w, "pear": pear, "e": e, "wt": wt}


def mw(wt, mirror):
    return Q.mirror_wt(wt, mirror)


# ---------------------------------------------------------------- mesh
class BBuild(Q.Build):
    def plate(self, pts, n, th, bulge, wt, mat, mirror=1.0, mid=0.55, mat_in=None, wts=None):
        """A thin faceted plate (comb, wattle, wing, feather): pts = its outline (left side, x > 0),
        n = the way its outer face looks, th = thickness, bulge = how far its middle stands out.
        wts = one weight dict per outline point (else wt for all)."""
        P = [Vector((p[0] * mirror, p[1], p[2])) for p in pts]
        N = Vector((n[0] * mirror, n[1], n[2])).normalized()
        cen = Vector((0.0, 0.0, 0.0))
        for p in P:
            cen += p
        cen /= len(P)
        W = [mw(w, mirror) for w in wts] if wts else [mw(wt, mirror)] * len(P)
        wc = mw(wt, mirror)
        o = [self.vert(P[i], W[i]) for i in range(len(P))]
        m = [self.vert(cen + (P[i] - cen) * mid + N * bulge * 0.8, W[i]) for i in range(len(P))]
        c = self.vert(cen + N * bulge, wc)
        inn = [self.vert(P[i] - N * th, W[i]) for i in range(len(P))]
        ci = self.vert(cen - N * (th + bulge * 0.3), wc)
        k = len(P)
        mi = mat_in or mat
        for i in range(k):
            j = (i + 1) % k
            self.face([o[i], o[j], m[j], m[i]], mat)
            self.face([m[i], m[j], c], mat)
            self.face([inn[j], inn[i], ci], mi)
            self.face([o[i], inn[i], inn[j], o[j]], mi)

    def beak(self, base, tip, w, h, wt, mat, hook=0.25, lower=0.55):
        """A split wedge: upper mandible from a square base on the face to a tip that hooks down a little,
        a lower mandible under it, shorter. base / tip = (y, z) on the middle line, w / h = half width / height."""
        b = Vector((0.0, base[0], base[1]))
        t = Vector((0.0, tip[0], tip[1]))
        ax = (t - b)
        L = ax.length
        d = ax.normalized()
        up = Vector((0.0, -d.z, d.y)) if d.y < 0 else Vector((0.0, d.z, -d.y))
        if up.z < 0:
            up = -up
        # upper: base ring of 4 (top, right, bottom, left), a mid ring, the tip
        r0 = [b + up * h, b + X * w + up * h * 0.1, b - up * h * 0.15, b - X * w + up * h * 0.1]
        mid = b + d * L * 0.55 + up * (h * 0.35)
        r1 = [mid + up * h * 0.45, mid + X * w * 0.55 - up * h * 0.05, mid - up * h * 0.25, mid - X * w * 0.55 - up * h * 0.05]
        tipv = t - up * (h * hook)
        a = [self.vert(p, wt) for p in r0]
        m = [self.vert(p, wt) for p in r1]
        tp = self.vert(tipv, wt)
        for i in range(4):
            j = (i + 1) % 4
            self.face([a[i], a[j], m[j], m[i]], mat)
            self.face([m[i], m[j], tp], mat)
        self.face([a[3], a[2], a[1], a[0]], mat)
        # lower mandible under the upper one
        lb = b - up * h * 0.45
        lt = b + d * L * lower - up * h * 0.55
        l0 = [lb + up * h * 0.25, lb + X * w * 0.8, lb - up * h * 0.35, lb - X * w * 0.8]
        la = [self.vert(p, wt) for p in l0]
        lp = self.vert(lt, wt)
        for i in range(4):
            j = (i + 1) % 4
            self.face([la[i], la[j], lp], mat)
        self.face([la[3], la[2], la[1], la[0]], mat)

    def bird_eye(self, c, r, depth, wt, mirror, rim_mat="pupil", rim=1.45):
        """A round bird eye: iris cone, a black pupil proud of it, a lid / bare-skin ring around."""
        cx = c[0] * mirror
        sg = 1.0 if cx > 0 else -1.0
        ring = [self.vert((cx, c[1] + r * math.cos(math.tau * k / 6), c[2] + r * math.sin(math.tau * k / 6)), wt) for k in range(6)]
        top = self.vert((cx + sg * depth, c[1], c[2]), wt)
        pr = [self.vert((cx + sg * depth * 0.72, c[1] + r * 0.48 * math.cos(math.tau * (k + 0.5) / 5), c[2] + r * 0.48 * math.sin(math.tau * (k + 0.5) / 5)), wt) for k in range(5)]
        ptop = self.vert((cx + sg * depth * 1.25, c[1], c[2]), wt)
        for k in range(6):
            self.face([ring[k], ring[(k + 1) % 6], top], "eye")
        for k in range(5):
            self.face([pr[k], pr[(k + 1) % 5], ptop], "pupil")
        rr = [self.vert((cx - sg * depth * 0.3, c[1] + r * rim * math.cos(math.tau * k / 6), c[2] + r * rim * math.sin(math.tau * k / 6)), wt) for k in range(6)]
        for k in range(6):
            self.face([rr[k], rr[(k + 1) % 6], ring[(k + 1) % 6], ring[k]], rim_mat)

    def feather(self, base, d, s_hint, L, w, th, wt, mat, mirror, wts=None, shape="leaf"):
        """One feather as a plate: base point, direction d, s_hint = the way the vane is broad."""
        b = Vector(base)
        dd = Vector(d).normalized()
        s = Vector(s_hint)
        s = (s - dd * s.dot(dd)).normalized()
        n = dd.cross(s).normalized()
        if shape == "round":          # a broad rounded tip (turkey fan, duck tail)
            prof = [(0.0, -0.30), (0.30, -0.48), (0.70, -0.50), (0.92, -0.32), (1.0, 0.0), (0.92, 0.32), (0.70, 0.50), (0.30, 0.48), (0.0, 0.30)]
        else:
            prof = [(0.0, -0.28), (0.35, -0.50), (0.78, -0.42), (1.0, 0.0), (0.78, 0.42), (0.35, 0.50), (0.0, 0.28)]
        pts = [b + dd * (L * u) + s * (w * v) for (u, v) in prof]
        self.plate([tuple(p) for p in pts], tuple(n), th, th * 0.8, wt, mat, mirror, mid=0.5, wts=wts)


def build_mesh(spec):
    b = BBuild(spec)
    b.trunk()
    # a few facets of the coat in a second, near tone: the pack's per-facet colour play, and the
    # speckled coat (the game recolours "Main_Speck")
    sp = spec.get("speck")
    if sp:
        for i, (idx, m) in enumerate(b.f):
            if m in sp["on"] and (i * 7919 + 13) % 97 < sp.get("pct", 22):
                b.f[i] = (idx, "speck")
    bk = spec.get("beak")
    if bk:                                       # a duck's bill is a flat tube instead (see duck.py)
        b.beak(bk["base"], bk["tip"], bk["w"], bk["h"], {"Head": 1}, bk.get("mat", "beak"), bk.get("hook", 0.25), bk.get("lower", 0.55))
    for leg in spec["legs"]:
        for mirror in (1.0, -1.0):
            pts = [dict(d, wt=mw(d["wt"], mirror)) for d in leg["pts"]]
            b.tube(pts, leg.get("sides", 6), leg["mats"], mirror=mirror, cap_start=False, cap_end=True)
            for toe in leg["toes"]:
                tp = [dict(d, wt=mw(d["wt"], mirror)) for d in toe["pts"]]
                b.tube(tp, 4, [leg.get("toe_mat", "leg")], mirror=mirror, tip=True)
    for t in spec.get("tubes", []):
        for mirror in ((1.0, -1.0) if t.get("pair") else (1.0,)):
            pts = [dict(d, wt=mw(d["wt"], mirror)) for d in t["pts"]]
            b.tube(pts, t.get("sides", 5), t["mats"], mirror=mirror, cap_start=t.get("cap_start", False), tip=t.get("tip", True))
    for p in spec.get("plates", []):
        for mirror in ((1.0, -1.0) if p.get("pair") else (1.0,)):
            b.plate(p["pts"], p["n"], p["th"], p.get("bulge", 0.0), p["wt"], p["mat"], mirror, p.get("mid", 0.55),
                    p.get("mat_in"), p.get("wts"))
    for f in spec.get("feathers", []):
        for mirror in ((1.0, -1.0) if f.get("pair", True) else (1.0,)):
            b.feather(f["base"], f["d"], f["s"], f["L"], f["w"], f.get("th", 0.004), f["wt"], f["mat"], mirror, shape=f.get("shape", "leaf"))
    for e in spec.get("eyes", []):
        for mirror in (1.0, -1.0):
            b.bird_eye(e["c"], e["r"], e["depth"], e["wt"], mirror, e.get("rim_mat", "pupil"), e.get("rim", 1.45))
    for s in spec.get("studs", []):
        for mirror in ((1.0, -1.0) if s.get("pair", True) else (1.0,)):
            b.stud(s["c"], s["n"], s["r"], s["depth"], s.get("mat", "pupil"), mw(s["wt"], mirror), mirror,
                   s.get("sides", 4), s.get("tall", 1.0))
    return b.to_object(spec["name"].capitalize())


def tent(base, n, L, w, elev, roof, splay=0.10, mat="tail", wt=None, step=0.004, Ls=None):
    """A hen's tail: n feathers a side standing up and back like a pitched roof. elev = (lowest, highest)
    angle above the horizontal (deg), roof = how far each side leans out from upright (deg)."""
    wt = wt or {"Tail1": 1}
    out = []
    for i in range(n):
        u = i / max(1, n - 1)
        e = math.radians(elev[0] + (elev[1] - elev[0]) * u)
        rf = math.radians(roof)
        # in the roof's plane: the higher a feather stands, the further its tip leans in to the ridge
        d = (-math.sin(e) * math.tan(rf) + splay * (0.6 + 0.4 * u), math.cos(e), math.sin(e))
        nrm = Vector((math.cos(rf), 0.0, math.sin(rf)))
        s = Vector(d).normalized().cross(nrm)
        bx = (base[0] + step * (n - i), base[1] + 0.006 * i, base[2] + 0.004 * i)
        out.append({"base": bx, "d": d, "s": tuple(s), "L": (Ls[i] if Ls else L), "w": w, "mat": mat, "wt": wt})
    return out


def remap(spec, f, s, name):
    """A copy of a bird spec with every point moved by f((x, y, z)) -> (x, y, z) and every size times s:
    a rooster from the hen, a chick from ... - then the parts that differ are swapped by hand."""
    import copy
    y = copy.deepcopy(spec)
    y["name"] = name

    def F(p):
        return tuple(f(tuple(p)))
    for t in y["trunk"]:
        q = F((0.0, t["c"][0], t["c"][1]))
        t["c"] = (q[1], q[2])
        t["hh"] *= s
        t["w"] *= s
    bk = y.get("beak") or {"base": (0, 0), "tip": (0, 0), "w": 0, "h": 0}
    bk["base"] = F((0.0,) + tuple(bk["base"]))[1:]
    bk["tip"] = F((0.0,) + tuple(bk["tip"]))[1:]
    bk["w"] *= s
    bk["h"] *= s
    for leg in y["legs"]:
        for d in leg["pts"]:
            d["p"] = F(d["p"])
            d["rf"] *= s
            d["rs"] *= s
        for toe in leg["toes"]:
            for d in toe["pts"]:
                d["p"] = F(d["p"])
                d["rf"] *= s
                d["rs"] *= s
    for p in y.get("plates", []):
        p["pts"] = [F(q) for q in p["pts"]]
        p["th"] *= s
        p["bulge"] = p.get("bulge", 0.0) * s
    for fe in y.get("feathers", []):
        fe["base"] = F(fe["base"])
        fe["L"] *= s
        fe["w"] *= s
        fe["th"] = fe.get("th", 0.004) * s
    for t in y.get("tubes", []):
        for d in t["pts"]:
            d["p"] = F(d["p"])
            d["rf"] *= s
            d["rs"] *= s
    for e in y.get("eyes", []):
        e["c"] = F(e["c"])
        e["r"] *= s
        e["depth"] *= s
    for e in y.get("studs", []):
        e["c"] = F(e["c"])
        e["r"] *= s
        e["depth"] *= s
    y["bones"] = [(n, p, F(h), F(t)) for (n, p, h, t) in y["bones"]]
    A = y["anim"]
    for g in ("walk", "run"):
        for k in ("stride", "lift", "drop", "bob", "bob_head"):
            if k in A[g]:
                A[g][k] *= s
    A["eat"]["reach"] = A["eat"].get("reach", 0.0) * s
    A["eat"]["dz"] = A["eat"].get("dz", 0.0) * s
    A["rest"]["down"] *= s
    A["rest"]["sink"] = A["rest"].get("sink", 0.0) * s
    A["death"]["down"] *= s
    return y


# ---------------------------------------------------------------- rig
def build_rig(spec, mesh_ob):
    return Q.build_rig(spec, mesh_ob)


def ik2b(p0, p1r, p2r, p0r, target, back=True):
    """Two-bone IK in the side plane, middle joint kept to the BACK (a bird's hock) or the front."""
    a = (p1r - p0r).length
    b = (p2r - p1r).length
    d = target - p0
    dist = max(abs(a - b) + 1e-4, min(d.length, (a + b) * 0.9995))
    ft = Q.ang2(d)
    al = math.acos(max(-1.0, min(1.0, (a * a + dist * dist - b * b) / (2.0 * a * dist))))
    best = None
    for sgn in (-1.0, 1.0):
        fa = ft + sgn * al
        k = p0 + Vector((math.cos(fa), math.sin(fa))) * a
        if best is None or ((k.x > best[1].x) if back else (k.x < best[1].x)):
            best = (fa, k)
    fa, k = best
    end = p0 + Vector((math.cos(ft), math.sin(ft))) * dist
    fb = Q.ang2(end - k)
    return Q.wrap(fa - Q.ang2(p1r - p0r)), Q.wrap(fb - Q.ang2(p2r - p1r))


def pose(rig, c):
    """c: controls -> {bone: (quat, loc or None)}. Turns are about +X (positive lowers the front)."""
    R = rig.rest
    out = {}
    pitch = c.get("pitch", 0.0)
    off = Vector((c.get("dy", 0.0), c.get("dz", 0.0)))
    pb = R["Body"][0]
    qbody = Quaternion(Y, c.get("roll", 0.0)) @ Quaternion(X, pitch) @ Quaternion(Z, c.get("yaw", 0.0))
    out["Body"] = (rig.local_q("Body", qbody), rig.q["Body"].inverted() @ Vector((c.get("dx", 0.0), off.x, off.y)))
    out["Torso"] = (rig.local_q("Torso", Quaternion(X, c.get("torso", 0.0))), None)
    nyaw = c.get("neck_yaw", 0.0)
    out["Neck1"] = (rig.local_q("Neck1", Quaternion(Z, nyaw * 0.5) @ Quaternion(X, c.get("neck1", 0.0))), None)
    out["Neck2"] = (rig.local_q("Neck2", Quaternion(Z, nyaw * 0.5) @ Quaternion(X, c.get("neck2", 0.0))), None)
    hq = Quaternion(Z, c.get("head_yaw", 0.0)) @ Quaternion(Y, c.get("head_tilt", 0.0)) @ Quaternion(X, c.get("head", 0.0))
    hl = Vector((0.0, c.get("head_dy", 0.0), c.get("head_dz", 0.0)))
    out["Head"] = (rig.local_q("Head", hq), rig.q["Head"].inverted() @ hl if hl.length > 1e-6 else None)
    out["Tail1"] = (rig.local_q("Tail1", Quaternion(Z, c.get("tail_wag", 0.0)) @ Quaternion(X, c.get("tail", 0.0))), None)
    for side in ("L", "R"):
        sg = 1.0 if side == "L" else -1.0
        wo = c.get("wing" + side, c.get("wing", 0.0))          # open: the lower edge swings out and up
        wf = c.get("wing_fwd", 0.0)
        out["Wing." + side] = (rig.local_q("Wing." + side, Quaternion(Z, sg * wf) @ Quaternion(Y, -sg * wo)), None)
        lg, sh, ft = "Leg." + side, "Shank." + side, "Foot." + side
        leg = c[side]
        wpar = pitch
        if leg[0] == "ik":
            p0 = pb + off + Q.rot2(R[lg][0] - pb, pitch)
            da, db = ik2b(p0, R[sh][0], R[ft][0], R[lg][0], Vector((leg[1], leg[2])), back=True)
            foot_w = leg[3] if len(leg) > 3 else 0.0
            out[lg] = (rig.local_x(lg, da - wpar), None)
            out[sh] = (rig.local_x(sh, db - da), None)
            out[ft] = (rig.local_x(ft, foot_w - db), None)
        else:
            out[lg] = (rig.local_x(lg, leg[1]), None)
            out[sh] = (rig.local_x(sh, leg[2]), None)
            out[ft] = (rig.local_x(ft, leg[3]), None)
    return out


def foot_rest(rig):
    """(y, z) of the ankle (the Foot bone's head) in the rest pose."""
    return rig.rest["Foot.L"][0]


def stand2(rig, c, fl=0.0, fr=0.0):
    c = dict(c)
    a = foot_rest(rig)
    c.setdefault("L", ("ik", a.x + fl, a.y, 0.0))
    c.setdefault("R", ("ik", a.x + fr, a.y, 0.0))
    return c


class BRig(Q.Rig2D):
    def __init__(self, spec, arm):
        Q.Rig2D.__init__(self, spec, arm)


# ---------------------------------------------------------------- clips
def step2(rest_y, phase, stride, lift, stance):
    return Q.step_target(rest_y, phase, stride, lift, stance)


def head_hold(t, g, steps=2):
    """The bird's head bob: through most of each step the head stays put in the world (it slides back
    against the walking body), then it snaps forward. Returns the head's offset along the body (y)."""
    T = (t * steps) % 1.0
    hold = g.get("hold", 0.72)
    amp = g.get("bob_head", 0.03)
    if T < hold:
        u = T / hold
        return amp * (u - 0.5)                    # slides back (+y) at walking speed
    u = (T - hold) / (1.0 - hold)
    return amp * (0.5 - smooth(u))                # snaps forward


def clip_walk(rig, t, g):
    a = foot_rest(rig)
    c = {}
    for side, ph in (("L", 0.0), ("R", 0.5)):
        y, z, sw = step2(a.x, t + ph, g["stride"], g["lift"], g["stance"])
        c[side] = ("ik", y, a.y + z, -0.5 * sw)              # the toes curl as the foot comes forward
    bob = math.cos(math.tau * 2.0 * t)
    c["dz"] = -g["drop"] + g["bob"] * bob
    c["roll"] = g.get("waddle", 0.03) * math.sin(math.tau * t)
    c["yaw"] = g.get("yaw", 0.03) * math.sin(math.tau * t)
    c["pitch"] = g.get("pitch", 0.0)
    c["dx"] = g.get("sway", 0.004) * math.sin(math.tau * t)
    hy = head_hold(t, g)
    c["head_dy"] = hy
    c["head_dz"] = -0.25 * abs(hy)
    c["neck1"] = g.get("neck", 0.0)
    c["head"] = -g.get("neck", 0.0) - g.get("pitch", 0.0)
    c["tail"] = 0.04 * math.sin(math.tau * 2.0 * t)
    c["tail_wag"] = 0.06 * math.sin(math.tau * t)
    c["wing"] = g.get("wing", 0.0) + g.get("flap", 0.0) * (0.5 + 0.5 * math.sin(math.tau * 2.0 * t))
    return c


def clip_idle(rig, t, look=0.0, low=0.0):
    # a bird's head moves in quick turns between holds, not in smooth sweeps
    def snap(u, n):
        k = u * n
        return (math.floor(k) + smooth((k % 1.0) * 4.0)) / n
    turns = [0.0, 0.35, -0.2, 0.5, -0.45, 0.0]
    s = snap(t, len(turns) - 1) * (len(turns) - 1)
    i = min(int(s), len(turns) - 2)
    yaw = turns[i] + (turns[i + 1] - turns[i]) * (s - i)
    br = math.sin(math.tau * 3.0 * t)
    c = {"dz": 0.002 * br - low * 0.02, "neck1": low * 0.55, "neck2": -low * 0.25, "head": -low * 0.4,
         "head_dz": -low * 0.035, "head_dy": low * 0.02,
         "head_yaw": (0.25 + look) * yaw, "head_tilt": look * 0.5 * math.sin(math.tau * 2.0 * t) * bump(t, 0.2, 0.8),
         "neck_yaw": look * 0.4 * yaw, "tail_wag": 0.10 * math.sin(math.tau * 4.0 * t) * bump(t, 0.6, 0.85),
         "wing": low * 0.04}
    return stand2(rig, c)


def clip_eat(rig, t, g):
    # down (0..0.12), peck, peck, peck, up (0.70..0.82), a look round, loop
    k = smooth(t / 0.12) if t < 0.5 else 1.0 - smooth((t - 0.70) / 0.12)
    pk = 0.0
    for p0 in g.get("pecks", (0.18, 0.32, 0.48)):
        pk = max(pk, bump(t, p0, p0 + 0.08))
    c = {"pitch": g["pitch"] * k, "dz": -g.get("dz", 0.01) * k, "torso": g.get("torso", 0.0) * k,
         "neck1": g["neck1"] * k + g.get("peck_n", 0.25) * pk, "neck2": g["neck2"] * k + g.get("peck_n", 0.25) * 0.5 * pk,
         "head": g["head"] * k, "head_dy": -g.get("reach", 0.02) * k - 0.02 * pk, "head_dz": -0.01 * pk,
         "head_yaw": 0.35 * bump(t, 0.84, 0.95) - 0.3 * bump(t, 0.95, 1.0), "tail": g.get("tail", 0.0) * k,
         "tail_wag": 0.12 * math.sin(math.tau * 6.0 * t) * bump(t, 0.5, 0.7)}
    return stand2(rig, c, fl=-0.012 * k, fr=0.010 * k)


def clip_rest(rig, t, g):
    br = math.sin(math.tau * t)
    c = {"dz": -g["down"] + 0.002 * br, "neck1": g.get("neck1", 0.25), "neck2": g.get("neck2", -0.15), "head": g.get("head", -0.1),
         "head_dz": -g.get("sink", 0.02), "head_yaw": 0.15 * bump(t, 0.3, 0.6), "wing": 0.05,
         "tail": g.get("tail", -0.1)}
    for side in ("L", "R"):
        c[side] = ("fk",) + tuple(g["fold"])
    return c


def clip_death(rig, t, g):
    k = smooth(t)
    k2 = smooth(max(0.0, (t - 0.2) / 0.8))
    c = {"roll": g["roll"] * k2, "dz": -g["down"] * k2 + 0.02 * math.sin(math.pi * min(1.0, t / 0.25)) * (1.0 - k2),
         "dx": g.get("dx", 0.0) * k2, "neck1": 0.6 * k, "neck2": 0.5 * k, "head": 0.3 * k,
         "wing": 0.25 * k, "tail": 0.15 * k}
    for side in ("L", "R"):
        c[side] = ("fk",) + tuple(v * k for v in g["legs"])
    return c


def key_clip(arm, rig, name, frames, fn):
    """quadlib's keyer with the bird pose."""
    old = Q.pose
    Q.pose = pose
    try:
        return Q.key_clip(arm, rig, name, frames, fn)
    finally:
        Q.pose = old


def build_clips(spec, arm):
    rig = BRig(spec, arm)
    A = spec["anim"]
    acts = {}
    acts["Idle"] = key_clip(arm, rig, "Idle", 80, lambda t: clip_idle(rig, t))
    acts["Idle_2"] = key_clip(arm, rig, "Idle_2", 80, lambda t: clip_idle(rig, t, look=0.35))
    acts["Idle_Headlow"] = key_clip(arm, rig, "Idle_Headlow", 80, lambda t: clip_idle(rig, t, low=1.0))
    acts["Walk"] = key_clip(arm, rig, "Walk", A["walk"]["frames"], lambda t: clip_walk(rig, t, A["walk"]))
    acts["Gallop"] = key_clip(arm, rig, "Gallop", A["run"]["frames"], lambda t: clip_walk(rig, t, A["run"]))
    acts["Eating"] = key_clip(arm, rig, "Eating", 96, lambda t: clip_eat(rig, t, A["eat"]))
    acts["Rest"] = key_clip(arm, rig, "Rest", 80, lambda t: clip_rest(rig, t, A["rest"]))
    acts["Death"] = key_clip(arm, rig, "Death", 24, lambda t: clip_death(rig, t, A["death"]))
    acts["Carcass"] = key_clip(arm, rig, "Carcass", 1, lambda t: clip_death(rig, 1.0, A["death"]))
    return rig, acts


def set_pose(arm, rig, c):
    for bone, (q, loc) in pose(rig, c).items():
        pb = arm.pose.bones[bone]
        pb.rotation_quaternion = q
        pb.location = loc if loc is not None else Vector((0.0, 0.0, 0.0))
    bpy.context.view_layer.update()


# ---------------------------------------------------------------- one call per bird file
def run(spec):
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    name = spec["name"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    ob = build_mesh(spec)
    arm = build_rig(spec, ob)
    rig, acts = build_clips(spec, arm)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    zs = [v.co.z for v in ob.data.vertices]
    print("[%s] tris %d verts %d height %.3f clips %s" % (name, tris, len(ob.data.vertices), max(zs) - min(zs), ",".join(sorted(acts.keys()))))
    out = os.path.join(ROOT, "assets", "models", "toon", "ranch", name + ".glb")
    if "--noexport" not in args:
        Q.export_glb(arm, ob, out)
        print("[%s] wrote %s" % (name, out))
    if "--pics" in args:
        pictures(spec, ob, arm, rig, quick="--quick" in args)


def _import_lineup(nm, h, py, px=0.0):
    before = set(bpy.data.objects)
    path = os.path.join(ROOT, nm) if nm.endswith(".glb") else os.path.join(ROOT, "assets", "models", "toon", "animals", nm + ".glb")
    if not os.path.exists(path):
        print("lineup model missing:", path)
        return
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
        r.scale = [cc * s for cc in r.scale]
        r.location.y += py
        r.location.x += px
        r.location.z -= lo * s
    for o in new:
        if o.type == "MESH":
            for m in o.data.materials:
                if m and m.node_tree:
                    for nd in m.node_tree.nodes:
                        if nd.type == "BSDF_PRINCIPLED":
                            m.diffuse_color = nd.inputs["Base Color"].default_value[:]


def pictures(spec, ob, arm, rig, quick=False):
    """The standard proof frames (same names as quadlib's, so tools/art_animal_sheets.py lays them out)."""
    name = spec["name"]
    fr = os.path.join(ROOT, "shots", "full", name + "_frames")
    os.makedirs(fr, exist_ok=True)
    open(os.path.join(fr, ".gdignore"), "w").close()
    cam = Q.studio()
    A = spec["anim"]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    k = max(max(zs) - min(zs), (max(ys) - min(ys)) * 0.95) / 1.233
    cy = (max(ys) + min(ys)) * 0.5
    mid = (0.0, cy, max(zs) * 0.50)
    hb = arm.data.bones["Head"]
    head_c = (hb.head_local + hb.tail_local) * 0.5
    sh = Q.shoot
    set_pose(arm, rig, clip_idle(rig, 0.0))
    views = {"side_l": (1, 0, 0.06), "front": (0.0, -1, 0.08), "back": (0.0, 1, 0.10), "side_r": (-1, 0, 0.06),
             "q_front": (0.72, -0.78, 0.30), "q_back": (0.78, 0.72, 0.34), "top": (0.02, -0.05, 1.0)}
    for vn, d in views.items():
        sh(cam, os.path.join(fr, "turn_%s.png" % vn), mid, d, 6.2 * k, (720, 640))
    if quick:
        return
    Q.coat_pictures(spec, ob, cam, fr, mid, k)
    sh(cam, os.path.join(fr, "head.png"), (0.0, head_c.y - 0.01 * k, head_c.z + 0.02 * k), (0.75, -0.62, 0.18), 2.4 * k, (720, 640))
    sh(cam, os.path.join(fr, "feet.png"), (0.0, cy, 0.12 * k), (0.8, -0.6, 0.18), 3.4 * k, (900, 420))
    for i in range(8):
        set_pose(arm, rig, clip_walk(rig, i / 8.0, A["walk"]))
        sh(cam, os.path.join(fr, "walk_%d.png" % i), mid, (1, 0, 0.04), 6.2 * k, (520, 520))
    for i in range(6):
        set_pose(arm, rig, clip_walk(rig, i / 6.0, A["run"]))
        sh(cam, os.path.join(fr, "trot_%d.png" % i), mid, (1, 0, 0.04), 6.2 * k, (520, 520))
    for i, t in enumerate((0.0, 0.10, 0.22, 0.88)):
        set_pose(arm, rig, clip_eat(rig, t, A["eat"]))
        sh(cam, os.path.join(fr, "eat_%d.png" % i), (0.0, cy - 0.05 * k, mid[2] * 0.86), (1, -0.25, 0.06), 6.4 * k, (560, 520))
    set_pose(arm, rig, clip_rest(rig, 0.0, A["rest"]))
    sh(cam, os.path.join(fr, "rest.png"), (0.0, cy, mid[2] * 0.6), (0.8, -0.6, 0.25), 6.2 * k, (640, 480))
    set_pose(arm, rig, clip_death(rig, 1.0, A["death"]))
    sh(cam, os.path.join(fr, "carcass.png"), (0.15 * k, cy, 0.15 * k), (0.5, -0.7, 0.55), 6.6 * k, (640, 480))
    set_pose(arm, rig, clip_idle(rig, 0.0))
    with open(os.path.join(fr, "gait.txt"), "w") as f:
        f.write("run")
    # beside its neighbours at their sizes in the game
    lineup = spec.get("lineup", [])
    who = [os.path.splitext(os.path.basename(nm))[0] for (nm, h, py) in lineup]
    with open(os.path.join(fr, "lineup.txt"), "w") as f:
        f.write("NEW %s beside %s, at their sizes in the game" % (name, ", ".join(who)))
    for (nm, h, py) in lineup:
        _import_lineup(nm, h, py)
    bpy.context.view_layer.update()
    L = spec.get("lineup_cam", (0.0, 0.45, 8.0))
    sh(cam, os.path.join(fr, "lineup_side.png"), (0.0, L[0], L[1]), (1, 0, 0.05), L[2], (1500, 560))
    sh(cam, os.path.join(fr, "lineup_q.png"), (0.0, L[0], L[1]), (1, -0.45, 0.25), L[2] * 1.03, (1500, 640))
