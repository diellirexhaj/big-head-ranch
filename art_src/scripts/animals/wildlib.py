# Big Head Ranch - game and predators (deer, wolf, wild dog, boar, hare, fox, bear) on top of quadlib.
#
# quadlib.py stays as it is (the farm animals use it). This file adds what the animals of the wild need:
#   mesh    paws, cupped ears with a pale inside, eyes that can close (bones Eye.L / Eye.R), tails with a
#           white underside, antlers (branching tubes), coat patches on one side only
#   clips   Alert (head up, ears turning one after the other), a bounding Gallop with a moment in the air,
#           Rest with the head up, Death that ends lying flat on the side with closed eyes (= Carcass),
#           and for predators Stalk (low creeping walk), Attack (the lunge), Howl / Bark
#   proof   the standard picture frames plus strips of the new clips
# One animal = one SPEC dict in its own file (see deer.py), ending with  wildlib.run(SPEC).
import bpy, math, os, sys
from mathutils import Vector, Quaternion

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from quadlib import X, smooth, bump

Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
ROOT = Q.ROOT
EXTRA_ROOTS = [ROOT]                          # where the pack models for the comparison pictures are looked for


# ---------------------------------------------------------------- mesh
class WBuild(Q.Build):
    def __init__(self, spec):
        super().__init__(spec)
        self.trunk_verts = []
        self.body_verts = []

    def trunk(self):
        sp = self.spec
        st = sp["trunk"]
        n0 = len(self.v)
        rings = []
        for s in st:
            cy, cz, tilt, hh, w = s["c"][0], s["c"][1], math.radians(s.get("tilt", 0.0)), s["hh"], s["w"]
            pear, e = s.get("pear", 0.0), s.get("e", 2.0)
            u = Vector((0.0, math.sin(tilt), math.cos(tilt)))
            c = Vector((0.0, cy, cz))
            half = []
            for a in Q.ANG:
                ar = math.radians(a)
                ca, sa = math.cos(ar), math.sin(ar)
                x = w * (abs(ca) ** (2.0 / e)) * (1.0 + pear * (-sa))
                vv = hh * math.copysign(abs(sa) ** (2.0 / e), sa)
                half.append((x, vv))
            ring = []
            for (x, vv) in half:
                ring.append(self.vert(c + X * x + u * vv, s["wt"]))
            for (x, vv) in reversed(half):
                ring.append(self.vert(c - X * x + u * vv, s["wt"]))
            rings.append(ring)
        n = 12
        for j in range(len(rings) - 1):
            for k in range(n):
                row = "spine" if k == 11 else ("belly" if k == 5 else (k if k < 5 else 10 - k))
                side = "+" if k < 5 else "-"
                mat = self._paint2(j, row, side)
                a, b = rings[j], rings[j + 1]
                self.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], mat)
        for (ring, s, mat) in ((rings[0], st[0], sp.get("rump_mat", "coat")), (rings[-1], st[-1], sp.get("nose_mat", "muzzle"))):
            c = Vector((0.0, 0.0, 0.0))
            for i in ring:
                c += self.v[i]
            ci = self.vert(c / len(ring), s["wt"])
            for k in range(n):
                self.face([ring[k], ring[(k + 1) % n], ci], mat)
        self.trunk_verts = list(range(n0, len(self.v)))
        self.body_verts = [i for i in self.trunk_verts if not any(k in ("Head", "Neck2") for k in self.w[i])]

    def _paint2(self, span, row, side):
        """paint rows: (first span, last span, rows, tone) or (.., tone, "+" / "-") for one side only (+ = its left)."""
        mat = "coat"
        for ent in self.spec.get("paint", []):
            a, b, rows, m = ent[0], ent[1], ent[2], ent[3]
            if a <= span <= b and row in rows and (len(ent) < 5 or ent[4] == side or row in ("spine", "belly")):
                mat = m
        return mat

    def tube(self, pts, sides, mats, mirror=1.0, cap_start=False, cap_end=True, tip=False, fmats=None):
        """quadlib's tube; fmats = (tone of the facets on the +F side, tone of the others, threshold) paints
        around the tube instead of along it (a tail with a white underside)."""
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
            S = (X - t * X.dot(t))
            if S.length < 1e-4:
                S = Y - t * Y.dot(t)
            S = S.normalized()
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
                mk = m
                if fmats is not None and (len(fmats) < 4 or j >= fmats[3]):
                    mk = fmats[0] if math.cos(math.tau * (k + 0.5) / sides) > fmats[2] else fmats[1]
                if len(b) == 1:
                    self.face([a[k], a[(k + 1) % sides], b[0]], mk)
                else:
                    self.face([a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]], mk)
        for (do, ring, d, m) in ((cap_start, rings[0], pts[0], mats[0]), (cap_end and not tip, rings[-1], pts[-1], mats[-1])):
            if do and len(ring) > 1:
                c = Vector((0.0, 0.0, 0.0))
                for i in ring:
                    c += self.v[i]
                ci = self.vert(c / len(ring), d["wt"])
                for k in range(sides):
                    self.face([ring[k], ring[(k + 1) % sides], ci], m)
        return rings

    def paw(self, x, y, ztop, wt, mirror, L=0.085, W=0.034, mat="paw", heel=0.030):
        """A paw: narrow heel, wide knuckles, low toes; lies on the ground in front of the wrist."""
        cx = x * mirror
        secs = [(heel, W * 0.62, ztop * 0.95), (-0.012, W * 0.96, ztop * 1.06), (-L * 0.60, W * 1.0, ztop * 0.70), (-L, W * 0.70, ztop * 0.26)]
        rings = []
        for (dy, hw, zt) in secs:
            rings.append([self.vert((cx - hw, y + dy, zt), wt), self.vert((cx + hw, y + dy, zt), wt),
                          self.vert((cx + hw * 1.04, y + dy, 0.0), wt), self.vert((cx - hw * 1.04, y + dy, 0.0), wt)])
        for j in range(len(rings) - 1):
            a, b = rings[j], rings[j + 1]
            for k in range(4):
                self.face([a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]], mat)
        self.face(rings[0][::-1], mat)
        self.face(rings[-1], mat)

    def ear2(self, e, mirror):
        """A cupped ear: two pale facets inside, two coat facets behind, a point at the tip.
        base, tip; W = half width; D = thickness front to back; face = the way the open side looks."""
        wt = Q.mirror_wt(e["wt"], mirror)
        b = Vector((e["base"][0] * mirror, e["base"][1], e["base"][2]))
        t = Vector((e["tip"][0] * mirror, e["tip"][1], e["tip"][2]))
        ax = t - b
        axn = ax.normalized()
        f = Vector((e["face"][0] * mirror, e["face"][1], e["face"][2]))
        f = (f - axn * f.dot(axn)).normalized()
        wd = axn.cross(f).normalized()
        W, D = e["W"], e.get("D", e["W"] * 0.5)
        prof = e.get("prof", [(0.0, 0.40), (0.20, 0.84), (0.48, 1.0), (0.78, 0.62), (1.0, 0.0)])
        mo, mi, mt = e.get("mat_out", "coat"), e.get("mat_in", "light"), e.get("mat_tip")
        rows = []
        for (u, k) in prof:
            c = b + ax * u - f * (e.get("lean", 0.0) * math.sin(math.pi * u) * ax.length)
            if k <= 0.0:
                rows.append([self.vert(c, wt)])
            else:
                rows.append([self.vert(c + wd * (W * k) + f * (D * k * 0.45), wt), self.vert(c + f * (D * k * 0.02), wt),
                             self.vert(c - wd * (W * k) + f * (D * k * 0.45), wt), self.vert(c - f * (D * k), wt)])
        for j in range(len(rows) - 1):
            a, bb = rows[j], rows[j + 1]
            tipspan = mt is not None and j == len(rows) - 2
            for k in range(4):
                m = (mi if k < 2 else mo)
                if tipspan:
                    m = mt
                if len(bb) == 1:
                    self.face([a[k], a[(k + 1) % 4], bb[0]], m)
                else:
                    self.face([a[k], a[(k + 1) % 4], bb[(k + 1) % 4], bb[k]], m)
        self.face([rows[0][3], rows[0][2], rows[0][1], rows[0][0]], mo)

    def eye2(self, e, mirror):
        """A small dark eye with a lid line; all of it hangs on the bone Eye.L / Eye.R so it can close."""
        side = "L" if mirror > 0 else "R"
        wt = {"Eye." + side: 1.0}
        c, r, depth = e["c"], e["r"], e["depth"]
        cx = c[0] * mirror
        sgn = 1.0 if cx > 0 else -1.0
        fw = e.get("fwd", 0.0)                      # > 0: the eye looks a little forward (predators)
        n = 6

        def pt(dx, dy, dz):
            # dx = out of the head, dy = along the head (+ = back), dz = up; turned forward by fw
            return (cx + sgn * (dx * math.cos(fw) + dy * math.sin(fw)), c[1] + dy * math.cos(fw) - dx * math.sin(fw), c[2] + dz)
        ring = []
        rim = []
        for k in range(n):
            a = math.tau * k / n
            ring.append(self.vert(pt(0.0, r * math.cos(a), r * e.get("tall", 0.84) * math.sin(a)), wt))
            rim.append(self.vert(pt(-depth * 0.3, r * 1.42 * math.cos(a), r * 1.24 * e.get("tall", 0.84) * math.sin(a)), wt))
        top = self.vert(pt(depth, 0.0, 0.0), wt)
        for k in range(n):
            self.face([ring[k], ring[(k + 1) % n], top], e.get("mat", "pupil"))
            self.face([rim[k], rim[(k + 1) % n], ring[(k + 1) % n], ring[k]], e.get("rim", "pupil"))
        if e.get("pupil"):
            q = e.get("pupil_r", 0.42) * r
            bar = [self.vert(pt(depth * 0.56, -q, 0.0), wt), self.vert(pt(depth * 0.56, 0.0, q), wt),
                   self.vert(pt(depth * 0.56, q, 0.0), wt), self.vert(pt(depth * 0.56, 0.0, -q), wt)]
            tp = self.vert(pt(depth * 1.2, 0.0, 0.0), wt)
            for k in range(4):
                self.face([bar[k], bar[(k + 1) % 4], tp], "pupil")


def build_mesh(spec):
    b = WBuild(spec)
    b.trunk()
    for leg in spec["legs"]:
        for mirror in (1.0, -1.0):
            pts = [dict(d, wt=Q.mirror_wt(d["wt"], mirror)) for d in leg["pts"]]
            b.tube(pts, leg.get("sides", 8), leg["mats"], mirror=mirror, cap_start=False, cap_end=True)
            last = leg["pts"][-1]
            wt = Q.mirror_wt(last["wt"], mirror)
            if leg.get("foot", "hoof") == "paw":
                b.paw(last["p"][0], last["p"][1], last["p"][2], wt, mirror, **leg.get("paw", {}))
            else:
                b.hoof(last["p"][0], last["p"][1], last["p"][2], wt, mirror, leg.get("hoof", 1.0))
    b.body_verts += list(range(len(b.trunk_verts), len(b.v)))          # body and legs (not the head): what lies on the ground
    for t in spec.get("tubes", []):
        for mirror in ((1.0, -1.0) if t.get("pair") else (1.0,)):
            pts = [dict(d, wt=Q.mirror_wt(d["wt"], mirror)) for d in t["pts"]]
            b.tube(pts, t.get("sides", 5), t["mats"], mirror=mirror, cap_start=t.get("cap_start", False),
                   tip=t.get("tip", True), fmats=t.get("fmats"))
    for e in spec.get("ears", []):
        for mirror in (1.0, -1.0):
            if "W" in e:
                b.ear2(e, mirror)
            else:
                b.ear(e["base"], e["tip"], e["hh"], e["th"], Q.mirror_wt(e["wt"], mirror), mirror, droop=e.get("droop", 0.0))
    for e in spec.get("eyes", []):
        for mirror in (1.0, -1.0):
            b.eye2(e, mirror)
    return b.to_object(spec["name"].capitalize()), b


def full_bones(spec):
    """The spec's bones plus the eye bones (at the eye, pointing up: squashing them closes the eye)."""
    bones = list(spec["bones"])
    names = [b[0] for b in bones]
    if spec.get("eyes") and "Eye.L" not in names:
        c = spec["eyes"][0]["c"]
        bones.append(("Eye.L", "Head", (c[0], c[1], c[2]), (c[0], c[1], c[2] + 0.03)))
    return bones


# ---------------------------------------------------------------- pose: quadlib's, plus ears, eyes, tail tip, legs out
def wpose(rig, c):
    out = {}
    for bone, (q, loc) in Q.pose(rig, c).items():
        out[bone] = [q, loc, None]
    for side in ("L", "R"):
        sg = 1.0 if side == "L" else -1.0
        nm = "Ear." + side
        if nm in rig.q:
            back = c.get("ear_back", 0.0) + c.get("ear%s_back" % side, 0.0)
            outw = c.get("ear_out", 0.0) + c.get("ear%s_out" % side, 0.0) + 0.5 * c.get("ear" + side, 0.0)
            turn = c.get("ear_turn", 0.0) + c.get("ear%s_turn" % side, 0.0)
            wq = Quaternion(X, -back) @ Quaternion(Y, sg * outw)
            out[nm] = [rig.local_q(nm, wq) @ Quaternion(Y, sg * turn), None, None]
        nm = "Eye." + side
        if nm in rig.q:
            k = max(0.0, min(1.0, c.get("blink", 0.0)))
            out[nm] = [Quaternion(), None, Vector((1.0, 1.0 - 0.93 * k, 1.0))]
        # a leg let fall sideways (the upper legs of an animal lying on its side)
        for nm, key in (("FrontUpperLeg." + side, "splay_f" + side), ("BackLeg." + side, "splay_h" + side)):
            a = c.get(key, 0.0)
            if a != 0.0 and nm in out:
                out[nm][0] = rig.local_q(nm, Quaternion(Y, a)) @ out[nm][0]
    for i, nm in enumerate(("Tail2", "Tail3")):
        if nm in rig.q:
            out[nm] = [rig.local_q(nm, Quaternion(Z, c.get("tail_wag", 0.0) * 0.7) @ Quaternion(X, c.get("tail%d" % (i + 2), c.get("tail", 0.0) * 0.6))), None, None]
    return out


def set_pose(arm, rig, c):
    for bone, (q, loc, scl) in wpose(rig, c).items():
        pb = arm.pose.bones[bone]
        pb.rotation_quaternion = q
        pb.location = loc if loc is not None else Vector((0.0, 0.0, 0.0))
        pb.scale = scl if scl is not None else Vector((1.0, 1.0, 1.0))
    bpy.context.view_layer.update()


def posed_min_z(arm, ob, rig, c, verts=None):
    """Lowest point of the skinned mesh (or of some of its vertices) in a pose."""
    set_pose(arm, rig, c)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    mw = ev.matrix_world
    if verts is None:
        z = min((mw @ v.co).z for v in me.vertices)
    else:
        z = min((mw @ me.vertices[i].co).z for i in verts)
    ev.to_mesh_clear()
    return z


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
    prev = {}
    for f in range(frames + 1):
        t = (f / float(frames)) if frames > 0 else 0.0
        for bone, (q, loc, scl) in wpose(rig, fn(t)).items():
            pb = arm.pose.bones[bone]
            if bone in prev and prev[bone].dot(q) < 0.0:
                q = -q
            prev[bone] = q.copy()
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if loc is not None:
                pb.location = loc
                pb.keyframe_insert("location", frame=f)
            if scl is not None:
                pb.scale = scl
                pb.keyframe_insert("scale", frame=f)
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


# ---------------------------------------------------------------- clips
def hold(t, a, b, ramp=0.06):
    """0 before a, 1 between, 0 after b; eased over `ramp`."""
    return smooth((t - a) / ramp) - smooth((t - b) / ramp)


def blinks(t, at=(0.31, 0.74)):
    return max(bump(t, a, a + 0.045) for a in at)


def w_idle(rig, t, A, look=0.0, low=0.0):
    g = A.get("idle", {})
    c = Q.clip_idle(rig, t, look=look, low=low)
    c["blink"] = blinks(t)
    c["tail"] = g.get("tail", 0.0)
    c["tail_wag"] = c["tail_wag"] * g.get("wag", 1.0)
    c["earL_turn"] = 0.5 * bump(t, 0.10, 0.24)
    c["earR_turn"] = 0.6 * bump(t, 0.55, 0.70)
    c["ear_back"] = g.get("ear_back", 0.0)
    return c


def w_alert(rig, t, A):
    """Frozen, head high; the ears work one after the other; a look to the other side; deer stamp a forefoot
    and half lift the tail."""
    g = A["alert"]
    up = g.get("up", 0.2)
    br = math.sin(math.tau * 3.0 * t)
    look = g.get("look", 0.3)
    turn = hold(t, 0.26, 0.72, 0.07)
    yaw = look * (1.0 - 2.0 * turn)
    c = {"dz": 0.002 * br, "dy": g.get("dy", 0.0), "pitch": g.get("pitch", 0.0),
         "neck1": -up + 0.006 * br, "neck2": -up * g.get("up2", 0.6), "head": up * g.get("level", 1.25) + g.get("head", 0.0),
         "neck_yaw": yaw * 0.9, "head_yaw": yaw * 0.6,
         "ear_back": g.get("ear_back", -0.05),
         "earL_turn": 1.5 * bump(t, 0.06, 0.20) + 1.2 * bump(t, 0.54, 0.66),
         "earR_turn": 1.5 * bump(t, 0.38, 0.52) + 1.0 * bump(t, 0.84, 0.95),
         "earL_out": 0.25 * bump(t, 0.06, 0.20), "earR_out": 0.25 * bump(t, 0.38, 0.52),
         "tail": g.get("tail", 0.0) + g.get("tail_flick", 0.0) * (bump(t, 0.60, 0.70) + bump(t, 0.86, 0.96)),
         "tail_wag": g.get("tail_wag", 0.0) * math.sin(math.tau * 6.0 * t) * bump(t, 0.58, 0.98),
         "blink": bump(t, 0.47, 0.51)}
    c = Q.stand(rig, c)
    if g.get("stamp", 0.0) > 0.0:
        s = bump(t, 0.60, 0.69)
        c["FL"] = ("ik", rig.contact["front"] - 0.03 * s, g["stamp"] * s, 0.5 * s)
    return c


def w_bound(rig, t, A):
    """The bounding gallop: both hind feet push, the body flies stretched, the forefeet land and push,
    the legs gather under the body in the air. The spine bends and the body rocks with it."""
    g = A["gallop"]
    c = {}
    ph = g.get("phases", {"HL": 0.0, "HR": 0.93, "FL": 0.55, "FR": 0.47})
    for key, kind in (("FL", "front"), ("FR", "front"), ("HL", "back"), ("HR", "back")):
        y, z, sw = Q.step_target(rig.contact[kind] + g.get("shift_" + kind, 0.0), t + ph[key], g["stride"],
                                 g["lift_f"] if kind == "front" else g["lift_b"], g["stance"])
        if kind == "front":
            c[key] = ("ik", y, z, g.get("curl_f", 1.1) * sw)
        else:
            c[key] = ("ik", y, z, g.get("hock", -0.5) * sw, g.get("curl_b", 0.7) * sw)
    th = g["stance"] * 0.5                              # middle of the hind push
    rock = math.cos(math.tau * (t - th))                # +1 hind push, -1 fore push
    c["pitch"] = -g["pitch"] * rock
    c["dz"] = -g["drop"] + g["bob"] * math.cos(math.tau * 2.0 * (t - th - 0.25))
    gather = math.cos(math.tau * (t - th - 0.75))       # +1 in the air with the legs gathered
    c["torso"] = g["flex"] * gather
    c["back"] = -g["flex"] * gather * 1.2
    nk = g.get("neck", 0.2)
    c["neck1"] = nk + g["pitch"] * rock * 0.7
    c["neck2"] = nk * 0.3
    c["head"] = -nk * 1.1 + g["pitch"] * rock * 0.3
    c["tail"] = g.get("tail", 0.0) + 0.12 * rock
    c["tail_wag"] = g.get("tail_wag", 0.0) * math.sin(math.tau * t)
    c["ear_back"] = g.get("ear_back", 0.45)
    return c


def w_stalk(rig, t, A):
    """Predators: the creeping walk. Body low, head lower than the back and dead level, tail still."""
    g = A["stalk"]
    c = Q.clip_walk(rig, t, g)
    c["neck1"] = g["neck1"] + 0.015 * math.sin(math.tau * 2.0 * t)
    c["neck2"] = g.get("neck2", 0.0)
    c["head"] = g["head"]
    c["tail"] = g.get("tail", 0.0)
    c["tail_wag"] = 0.04 * math.sin(math.tau * t)
    c["ear_back"] = g.get("ear_back", -0.1)
    c["earL"] = 0.0
    c["earR"] = 0.0
    c["pitch"] = g.get("pitch", 0.03)
    return c


def w_lunge(rig, t, A):
    """Predators: the lunge. Sinks back on the haunches, springs up and forward with the forelegs
    reaching, lands on them, gathers itself. The hind feet stay where they are (the game moves the animal)."""
    g = A["lunge"]
    crouch = smooth(t / 0.18) * (1.0 - smooth((t - 0.20) / 0.12))
    fly = smooth((t - 0.20) / 0.20) * (1.0 - smooth((t - 0.50) / 0.30))
    land = bump(t, 0.50, 0.86)
    c = {"dy": g["back"] * crouch - g["reach"] * fly, "dz": -g["sink"] * crouch + g["rise"] * fly - 0.03 * land,
         "pitch": 0.10 * crouch - g["rear"] * fly + 0.10 * land,
         "back": -0.10 * crouch + 0.06 * fly, "torso": -0.06 * fly,
         "neck1": 0.25 * crouch - g.get("neck_fly", 0.30) * fly + 0.10 * land, "neck2": -0.10 * fly,
         "head": -0.10 * crouch - g.get("head_fly", 0.05) * fly + 0.25 * bump(t, 0.40, 0.62),
         "ear_back": 0.5 * fly + 0.2 * crouch, "tail": g.get("tail", 0.0) + 0.3 * fly, "tail_wag": 0.0}
    c = Q.stand(rig, c)
    fr = rig.contact["front"]
    air = hold(t, 0.22, 0.52, 0.06)
    back = smooth((t - 0.62) / 0.30)
    for i, key in enumerate(("FL", "FR")):
        lead = 0.05 * i
        y = fr - (g["reach"] + 0.16 + lead) * smooth((t - 0.22) / 0.20) * (1.0 - back)
        step = bump(t, 0.66 + 0.10 * i, 0.86 + 0.10 * i)
        z = g["paw_up"] * math.sin(math.pi * min(1.0, max(0.0, (t - 0.22) / 0.30))) ** 0.8 * (1.0 if t < 0.52 else 0.0) + 0.06 * step
        c[key] = ("ik", y, z, -0.5 * air + 0.5 * step)
    return c


def w_howl(rig, t, A):
    g = A["howl"]
    k = hold(t, 0.10, 0.84, 0.14)
    sway = math.sin(math.tau * 2.0 * t)
    c = {"neck1": -g["neck1"] * k, "neck2": -g["neck2"] * k, "head": -g["head"] * k + 0.03 * sway * k,
         "pitch": -0.05 * k, "dz": -0.01 * k, "ear_back": 0.7 * k, "tail": g.get("tail", 0.0) + 0.15 * k,
         "head_yaw": 0.06 * sway * k, "blink": 0.75 * hold(t, 0.22, 0.76, 0.08)}
    return Q.stand(rig, c)


def w_bark(rig, t, A):
    g = A.get("bark", {})
    jerk = sum(bump(t, a, a + 0.13) for a in (0.08, 0.30, 0.44, 0.70))
    c = {"neck1": -0.10 - 0.16 * jerk, "head": 0.05 - 0.22 * jerk, "dy": -0.02 * jerk, "pitch": -0.03 * jerk,
         "dz": 0.012 * jerk, "tail": g.get("tail", 0.0), "tail_wag": 0.25 * math.sin(math.tau * 5.0 * t),
         "ear_back": 0.15 * jerk, "FL": ("ik", rig.contact["front"] - 0.05, 0.0), "FR": ("ik", rig.contact["front"] + 0.02, 0.0)}
    return Q.stand(rig, c)


def w_hit(rig, t, A):
    """Hit by a shot: a jolt back and to the side, ears flat, a stagger, square again (the game backs it off)."""
    j = bump(t, 0.0, 0.55)
    s = bump(t, 0.25, 0.95)
    c = {"dy": 0.06 * j, "dz": -0.02 * s, "pitch": -0.08 * j, "roll": 0.05 * s, "torso": -0.06 * j,
         "neck1": -0.20 * j, "head": 0.10 * j, "head_yaw": 0.35 * j, "neck_yaw": 0.25 * j, "ear_back": 0.9 * j,
         "tail": A.get("idle", {}).get("tail", 0.0), "blink": bump(t, 0.05, 0.40)}
    return Q.stand(rig, c, fl=0.04 * j, fr=-0.03 * s)


def w_eat(rig, t, A):
    """Head down to the ground (the forelegs step apart, the chest sinks a little), bites, up again, a look."""
    g = A["eat"]
    k = smooth(t / 0.14) if t < 0.5 else 1.0 - smooth((t - 0.80) / 0.14)
    bite = math.sin(math.tau * 9.0 * t) * k
    chew = math.sin(math.tau * 14.0 * t) * (1.0 - k)
    c = {"torso": g["torso"] * k, "dz": -g.get("dz", 0.012) * k,
         "neck1": g["neck1"] * k + 0.03 * bite, "neck2": g["neck2"] * k + 0.04 * bite, "head": g["head"] * k + 0.06 * bite + 0.015 * chew,
         "head_yaw": 0.12 * math.sin(math.tau * 2.0 * t) * k, "neck_yaw": 0.16 * math.sin(math.tau * 1.0 * t) * k,
         "tail": A.get("idle", {}).get("tail", 0.0),
         "tail_wag": g.get("wag", 0.45) * math.sin(math.tau * 8.0 * t) * bump(t, 0.3, 0.6),
         "earL_turn": 1.0 * bump(t, 0.50, 0.62), "earR_turn": 1.0 * bump(t, 0.20, 0.32), "ear_back": 0.15 * k,
         "blink": bump(t, 0.60, 0.64)}
    return Q.stand(rig, c, fl=-g.get("step", 0.075) * k, fr=g.get("step", 0.075) * 0.8 * k)


def w_rest(rig, t, A):
    """Lying on the chest, legs folded, head up and watching (deer) or down on the paws (g["head_down"])."""
    g = A["rest"]
    br = math.sin(math.tau * t)
    c = {"dz": -g["down"] + 0.004 * br, "pitch": g.get("pitch", 0.0), "roll": g.get("roll", 0.0),
         "neck1": g.get("neck1", 0.05) + 0.012 * br, "neck2": g.get("neck2", 0.0), "head": g.get("head", -0.05),
         "head_yaw": g.get("look", 0.25) * math.sin(math.tau * t), "neck_yaw": g.get("look", 0.25) * 0.6 * math.sin(math.tau * t),
         "earL_turn": 1.2 * bump(t, 0.15, 0.30), "earR_turn": 1.2 * bump(t, 0.60, 0.75),
         "tail": g.get("tail", 0.0), "tail_wag": 0.3 * math.sin(math.tau * 5 * t) * bump(t, 0.4, 0.55),
         "blink": max(blinks(t, (0.2, 0.5)), g.get("doze", 0.0) * hold(t, 0.62, 0.92, 0.08))}
    sh = rig.rest["FrontUpperLeg.L"][0]
    ff = g["front_fold"]
    c["FL"] = ("ik", sh.x + ff[0], ff[1], ff[2] if len(ff) > 2 else 0.0)
    c["FR"] = ("ik", sh.x + ff[0] + g.get("front_gap", 0.04), ff[1], ff[2] if len(ff) > 2 else 0.0)
    c["HL"] = ("fk",) + tuple(g["hind_fold"])
    c["HR"] = ("fk",) + tuple(g.get("hind_fold_r", g["hind_fold"]))
    # folded legs lie a little out from under the body so they can be seen
    c["splay_fL"], c["splay_fR"] = -g.get("splay_f", 0.0), g.get("splay_f", 0.0)
    c["splay_hL"], c["splay_hR"] = -g.get("splay_h", 0.0), g.get("splay_h", 0.0)
    return c


def w_death(rig, t, A):
    """Falls: the forelegs give way, it rolls onto its side, the neck and legs go slack, the eyes close.
    No blood, nothing dramatic. The last picture is the carcass."""
    g = A["death"]
    k = smooth(t / 0.85)
    k2 = smooth((t - 0.18) / 0.62)
    k3 = smooth((t - 0.55) / 0.45)
    c = {"roll": g["roll"] * k2, "dz": -g["down"] * k2 - 0.05 * bump(t, 0.0, 0.3) * (1.0 - k2),
         "dx": g.get("dx", 0.0) * k2, "pitch": 0.10 * bump(t, 0.0, 0.5),
         "neck1": g.get("neck1", 0.5) * k, "neck2": g.get("neck2", 0.25) * k, "head": g.get("head", -0.2) * k,
         "neck_yaw": g.get("neck_yaw", 0.0) * k3, "head_yaw": g.get("head_yaw", 0.0) * k3, "head_tilt": g.get("head_tilt", 0.0) * k3,
         "tail": g.get("tail", 0.3) * k, "ear_back": g.get("ear_back", 0.3) * k, "blink": smooth((t - 0.45) / 0.4),
         "back_yaw": g.get("back_yaw", 0.0) * k3}
    fl = g["legs"]
    up = g.get("legs_up", fl)                       # the legs of the upper side may lie a little differently
    sgn = 1.0 if g["roll"] > 0 else -1.0
    low, top = ("L", "R") if sgn > 0 else ("R", "L")
    c["F" + low] = ("fk", fl[0] * k, fl[1] * k, fl[2] * k)
    c["H" + low] = ("fk", fl[3] * k, fl[4] * k, fl[5] * k, fl[6] * k)
    c["F" + top] = ("fk", up[0] * k, up[1] * k, up[2] * k)
    c["H" + top] = ("fk", up[3] * k, up[4] * k, up[5] * k, up[6] * k)
    c["splay_f" + top] = -sgn * g.get("drop_f", 0.25) * k3
    c["splay_h" + top] = -sgn * g.get("drop_h", 0.25) * k3
    return c


def clip_table(spec, rig):
    """name -> (pictures, function of t). The order is the order in the file."""
    A = spec["anim"]
    T = [("Idle", 80, lambda t: w_idle(rig, t, A)),
         ("Idle_2", 80, lambda t: w_idle(rig, t, A, look=0.45)),
         ("Idle_Headlow", 80, lambda t: w_idle(rig, t, A, low=1.0)),
         ("Alert", 80, lambda t: w_alert(rig, t, A)),
         ("Walk", A["walk"]["frames"], lambda t: Q.clip_walk(rig, t, A["walk"])),
         ("Gallop", A["gallop"]["frames"], lambda t: w_bound(rig, t, A)),
         ("Eating", 144, lambda t: w_eat(rig, t, A)),
         ("Rest", 80, lambda t: w_rest(rig, t, A)),
         ("Hit", 16, lambda t: w_hit(rig, t, A)),
         ("Death", 24, lambda t: w_death(rig, t, A)),
         ("Carcass", 1, lambda t: w_death(rig, 1.0, A))]
    if "stalk" in A:
        T.append(("Stalk", A["stalk"]["frames"], lambda t: w_stalk(rig, t, A)))
    if "lunge" in A:
        T.append(("Attack", A["lunge"].get("frames", 28), lambda t: w_lunge(rig, t, A)))
    if "howl" in A:
        T.append(("Howl", 96, lambda t: w_howl(rig, t, A)))
    if "bark" in A:
        T.append(("Bark", 40, lambda t: w_bark(rig, t, A)))
    return T


def nose_z(rig, c):
    """Height of the nose (tail of the Head bone) in the side view for the controls c."""
    R = rig.rest
    pb = R["Body"][0]
    off = Vector((c.get("dy", 0.0), c.get("dz", 0.0)))
    pitch = c.get("pitch", 0.0)
    a = pitch + c.get("torso", 0.0)
    p = pb + off + Q.rot2(R["Torso"][0] - pb, pitch)
    p = p + Q.rot2(R["Neck1"][0] - R["Torso"][0], a)
    a += c.get("neck1", 0.0)
    p = p + Q.rot2(R["Neck2"][0] - R["Neck1"][0], a)
    a += c.get("neck2", 0.0)
    p = p + Q.rot2(R["Head"][0] - R["Neck2"][0], a)
    a += c.get("head", 0.0)
    p = p + Q.rot2(R["Head"][1] - R["Head"][0], a)
    return p.y


def settle(spec, arm, ob, rig, build):
    """Numbers the pose itself decides: how far the neck must swing for the mouth to reach the ground,
    how far the body sinks to lie on its belly and on its side."""
    A = spec["anim"]
    e = A["eat"]
    if e.get("auto", True):
        lo, hi = 0.2, 2.6
        for _ in range(30):
            mid = (lo + hi) * 0.5
            z = nose_z(rig, {"torso": e["torso"], "dz": -e.get("dz", 0.012), "neck1": mid, "neck2": e["neck2"], "head": e["head"]})
            if z > e.get("nose", 0.035):
                lo = mid
            else:
                hi = mid
        e["neck1"] = (lo + hi) * 0.5
    r = A["rest"]
    r["down"] = 0.0
    r["down"] = posed_min_z(arm, ob, rig, w_rest(rig, 0.0, A), build.trunk_verts) - r.get("belly", 0.006)
    legs_z = posed_min_z(arm, ob, rig, w_rest(rig, 0.0, A))
    d = A["death"]
    d["down"] = 0.0
    d["down"] = posed_min_z(arm, ob, rig, w_death(rig, 1.0, A), build.body_verts) + d.get("sink", 0.004)
    # antlers (or a big head) may not go into the ground: the head is propped up on them, as little as it takes
    prop = d.get("prop", {"neck_yaw": 0.0, "head_yaw": 0.0})
    base = {k: d.get(k, 0.0) for k in prop}
    for i in range(21):
        k = i / 20.0
        for key, v in prop.items():
            d[key] = base[key] * (1.0 - k) + v * k
        if posed_min_z(arm, ob, rig, w_death(rig, 1.0, A)) > -0.012:
            break
    print("[%s] settle: head propped %.2f" % (spec["name"], k))
    print("[%s] settle: eat neck1 %.3f, rest down %.3f (lowest point then %.3f), carcass down %.3f" % (spec["name"], e["neck1"], r["down"], legs_z, d["down"]))
    set_pose(arm, rig, w_idle(rig, 0.0, A))


def build_clips(spec, arm, ob, build):
    rig = Q.Rig2D(spec, arm)
    settle(spec, arm, ob, rig, build)
    acts = {}
    for (name, frames, fn) in clip_table(spec, rig):
        acts[name] = key_clip(arm, rig, name, frames, fn)
    return rig, acts


def export_glb(arm, mesh_ob, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for pb in arm.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh_ob.select_set(True)
    bpy.context.view_layer.objects.active = arm
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="NLA_TRACKS", export_yup=True, export_apply=False,
                              export_skins=True, export_materials="EXPORT")
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True


# ---------------------------------------------------------------- pictures
def find_file(rel):
    for r in EXTRA_ROOTS:
        p = os.path.join(r, rel)
        if os.path.exists(p):
            return p
    return os.path.join(ROOT, rel)


def add_neighbours(spec):
    """Pack animals (and a person) beside it at their sizes in the game: (file, height, place along the row)."""
    for (nm, h, py) in spec.get("lineup", []):
        before = set(bpy.data.objects)
        rel = nm if nm.endswith(".glb") else os.path.join("assets", "models", "toon", "animals", nm + ".glb")
        path = find_file(rel)
        if not os.path.exists(path):
            print("[%s] lineup: %s not found" % (spec["name"], path))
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


def pictures(spec, ob, arm, rig, quick=False):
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
    mid = (0.0, cy, max(zs) * 0.47)
    hb = arm.data.bones["Head"]
    head_c = (hb.head_local + hb.tail_local) * 0.5
    S = lambda *a: Q.shoot(cam, *a)
    P = lambda n: os.path.join(fr, n + ".png")
    set_pose(arm, rig, w_idle(rig, 0.0, A))
    views = {"side_l": (1, 0, 0.06), "q_front": (0.72, -0.78, 0.30), "front": (0.0, -1, 0.08), "side_r": (-1, 0, 0.06),
             "q_back": (0.78, 0.72, 0.34), "back": (0.0, 1, 0.10), "top": (0.02, -0.05, 1.0)}
    for vn, d in views.items():
        S(P("turn_" + vn), mid, d, 6.2 * k, (720, 640))
        if quick and vn == "front":
            break
    S(P("head"), (0.0, head_c.y, head_c.z + 0.06 * k), (0.7, -0.75, 0.15), 2.6 * k, (720, 640))
    set_pose(arm, rig, w_rest(rig, 0.0, A))
    S(P("rest"), (0.0, cy, mid[2] * 0.6), (0.8, -0.6, 0.25), 6.2 * k, (640, 480))
    set_pose(arm, rig, w_death(rig, 1.0, A))
    S(P("carcass"), (0.3 * k, cy, 0.15 * k), (0.5, -0.7, 0.55), 6.6 * k, (640, 480))
    if quick:
        for i, t in enumerate((0.1, 0.45)):
            set_pose(arm, rig, w_alert(rig, t, A))
            S(P("alert_%d" % i), mid, (1, -0.35, 0.06), 6.2 * k, (520, 520))
        for i in range(6):
            set_pose(arm, rig, w_bound(rig, i / 6.0, A))
            S(P("gallop_%d" % i), mid, (1, 0, 0.04), 7.4 * k, (620, 520))
        return
    S(P("feet"), (0.0, cy + 0.1 * k, 0.16 * k), (0.8, -0.6, 0.18), 3.4 * k, (900, 420))
    S(P("carcass_low"), (0.0, cy, 0.12 * k), (1.0, -0.25, 0.10), 6.6 * k, (640, 400))
    set_pose(arm, rig, w_rest(rig, 0.0, A))
    S(P("rest_side"), (0.0, cy, mid[2] * 0.6), (1, 0, 0.05), 6.2 * k, (640, 480))
    for i in range(8):
        set_pose(arm, rig, Q.clip_walk(rig, i / 8.0, A["walk"]))
        S(P("walk_%d" % i), mid, (1, 0, 0.04), 6.2 * k, (520, 520))
    for i in range(8):
        set_pose(arm, rig, w_bound(rig, i / 8.0, A))
        S(P("gallop_%d" % i), mid, (1, 0, 0.04), 7.4 * k, (620, 520))
    for i, t in enumerate((0.0, 0.07, 0.20, 0.45)):
        set_pose(arm, rig, w_eat(rig, t, A))
        S(P("eat_%d" % i), (0.0, cy - 0.05 * k, mid[2] * 0.86), (1, -0.25, 0.06), 6.4 * k, (560, 520))
    for i, t in enumerate((0.0, 0.13, 0.45, 0.60, 0.645, 0.90)):
        set_pose(arm, rig, w_alert(rig, t, A))
        S(P("alert_%d" % i), mid, (1, -0.45, 0.08), 6.2 * k, (520, 520))
    for i, t in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
        set_pose(arm, rig, w_death(rig, t, A))
        S(P("death_%d" % i), (0.2 * k, cy, mid[2] * 0.7), (0.8, -0.6, 0.3), 7.0 * k, (520, 440))
    if "stalk" in A:
        for i in range(6):
            set_pose(arm, rig, w_stalk(rig, i / 6.0, A))
            S(P("stalk_%d" % i), mid, (1, -0.2, 0.05), 6.2 * k, (560, 480))
    if "lunge" in A:
        for i, t in enumerate((0.0, 0.18, 0.30, 0.42, 0.56, 0.80)):
            set_pose(arm, rig, w_lunge(rig, t, A))
            S(P("lunge_%d" % i), (0.0, cy - 0.15, mid[2] * 1.1), (1, -0.2, 0.05), 7.4 * k, (620, 520))
    if "howl" in A:
        for i, t in enumerate((0.0, 0.2, 0.5)):
            set_pose(arm, rig, w_howl(rig, t, A))
            S(P("howl_%d" % i), (0.0, cy, mid[2] * 1.15), (1, -0.3, 0.05), 6.8 * k, (520, 560))
    if "bark" in A:
        for i, t in enumerate((0.0, 0.14, 0.36)):
            set_pose(arm, rig, w_bark(rig, t, A))
            S(P("bark_%d" % i), mid, (1, -0.3, 0.05), 6.2 * k, (520, 520))
    # far away, small in the picture: what a hunter sees at a hundred metres through a scope
    set_pose(arm, rig, w_alert(rig, 0.45, A))
    S(P("far"), (0.0, cy, mid[2]), (1, -0.3, 0.03), 17.0 * k, (520, 400))
    S(P("far2"), (0.0, cy, mid[2]), (0.25, -1, 0.03), 17.0 * k, (520, 400))
    set_pose(arm, rig, w_idle(rig, 0.0, A))
    add_neighbours(spec)
    lw = spec.get("lineup_view", (0.0, -0.3, 0.80, 19.0))
    S(P("lineup_side"), (lw[0], lw[1], lw[2]), (1, 0, 0.05), lw[3], (1600, 600))
    S(P("lineup_q"), (lw[0], lw[1], lw[2]), (1, -0.45, 0.25), lw[3] * 1.03, (1600, 680))


def run(spec):
    """Build, export (assets/models/toon/ranch/<name>.glb) and, with --pics, render the picture frames
    (--quick: only a few of them, for a fast look while the numbers are being changed)."""
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    name = spec["name"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    spec = dict(spec)
    spec["bones"] = full_bones(spec)
    ob, build = build_mesh(spec)
    arm = Q.build_rig(spec, ob)
    rig, acts = build_clips(spec, arm, ob, build)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    zs = [v.co.z for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    xs = [v.co.x for v in ob.data.vertices]
    print("[%s] tris %d verts %d bones %d height %.3f length %.3f width %.3f clips %s" % (
        name, tris, len(ob.data.vertices), len(arm.data.bones), max(zs) - min(zs), max(ys) - min(ys), max(xs) - min(xs), ",".join(acts.keys())))
    out = os.path.join(ROOT, spec.get("out", os.path.join("assets", "models", "toon", "ranch", name + ".glb")))
    if "--noexport" not in args:
        export_glb(arm, ob, out)
        print("[%s] wrote %s" % (name, out))
    if "--pics" in args or "--quick" in args:
        pictures(spec, ob, arm, rig, quick="--quick" in args)
    return ob, arm, rig


# ---------------------------------------------------------------- the same animal at another size
def scaled(spec, s, name=None):
    """Every length of a spec times s (a buck from a doe, a big boar from a boar). Angles stay."""
    import copy
    y = copy.deepcopy(spec)
    if name:
        y["name"] = name

    def m(p):
        return tuple(v * s for v in p)
    for st in y["trunk"]:
        st["c"] = m(st["c"])
        st["hh"] *= s
        st["w"] *= s
    for leg in y["legs"]:
        for d in leg["pts"]:
            d["p"] = m(d["p"])
            d["rf"] *= s
            d["rs"] *= s
        leg["hoof"] = leg.get("hoof", 1.0) * s
        for key in ("L", "W", "heel"):
            if key in leg.get("paw", {}):
                leg["paw"][key] *= s
    for t in y.get("tubes", []):
        for d in t["pts"]:
            d["p"] = m(d["p"])
            d["rf"] *= s
            d["rs"] *= s
    for e in y.get("ears", []):
        e["base"] = m(e["base"])
        e["tip"] = m(e["tip"])
        for key in ("W", "D", "hh", "th", "droop"):
            if key in e:
                e[key] *= s
    for e in y.get("eyes", []):
        e["c"] = m(e["c"])
        e["r"] *= s
        e["depth"] *= s
    y["bones"] = [(n, p, m(h), m(t)) for (n, p, h, t) in y["bones"]]
    y["contact"] = {k: v * s for k, v in y["contact"].items()}
    A = y["anim"]
    for gname in ("walk", "gallop", "stalk"):
        if gname in A:
            for key in ("stride", "lift_f", "lift_b", "drop", "bob"):
                A[gname][key] *= s
    ff = A["rest"]["front_fold"]
    A["rest"]["front_fold"] = (ff[0] * s, ff[1] * s) + tuple(ff[2:])
    if "stamp" in A.get("alert", {}):
        A["alert"]["stamp"] *= s
    for key in ("back", "reach", "sink", "rise", "paw_up"):
        if key in A.get("lunge", {}):
            A["lunge"][key] *= s
    return y
