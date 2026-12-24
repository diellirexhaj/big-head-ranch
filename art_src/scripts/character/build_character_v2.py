"""Big Head Ranch - player character builder v2 ("plush / vinyl toy" quality pass).

Run headless (from the project root):
  blender --background --factory-startup --python art_src/scripts/character/build_character_v2.py -- [--no-render] [--no-export] [--only=front,34,...]

Supersedes build_character.py (v1). Builds every part procedurally (bmesh), exports one GLB per part to
assets/models/character/ (same names / pivots / material slots as v1 + new parts), writes sockets.json,
assembles preview characters in art_src/character/character_v2.blend and renders toon-shaded previews to
art_src/renders/character/v2_*.png.

Conventions (Blender): Z up, character faces -Y, character LEFT = +X, feet on z = 0.
Every part mesh has its origin at its pivot. GLB export is +Y up, so Blender (x, y, z) -> Godot (x, z, -y):
the character faces +Z in Godot and its left is still +X.
"""
import sys
import os
import math
import json
import random
import time
import importlib

import bpy
import bmesh
from mathutils import Vector as V, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import charlib  # noqa: E402
importlib.reload(charlib)
from charlib import (MB, MATS, TAU, loft, ellipsoid, lathe, capsule, sweep, ring_tube, shell_patch,  # noqa: E402
                     se, catmull, lerp, smooth_keys, tri_count, bvh_from_mb, cast_out, hex_lin, fix_normals,
                     make_material)

PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_GLB = os.path.join(PROJECT, "assets", "models", "character")
OUT_BLEND = os.path.join(PROJECT, "art_src", "character", "character_v2.blend")
OUT_REN = os.path.join(PROJECT, "art_src", "renders", "character")

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DO_RENDER = "--no-render" not in ARGV
DO_EXPORT = "--no-export" not in ARGV
ONLY_RENDER = []
for a in ARGV:
    if a.startswith("--only="):
        ONLY_RENDER += a.split("=", 1)[1].split(",")
FAST = "--fast" in ARGV

T0 = time.time()


def log(*a):
    print("[char2 %6.1fs]" % (time.time() - T0), *a, flush=True)


# ============================================================== palette / materials
# Preview + GLB default colours. Slot names are what Godot maps (CharacterRig._colors); defaults below mirror the
# game's own defaults so the renders show what players will see.
PALETTE = {
    "skin": "#F6C9A2", "hair": "#5A3A22", "shirt": "#C0392B", "pants": "#3D6FB6", "shoes": "#ECF0F1",
    "hat": "#C0392B", "accent": "#F3E6C8", "accent2": "#C0392B", "white": "#FBFBF8", "dark": "#2A2730",
    "pupil": "#1D1A26", "glass": "#BFE6F5", "red": "#D23A35",
    # v2 additions
    "iris": "#3C6FB8", "shine": "#FFFFFF", "blush": "#F4978E", "tongue": "#E8707E",
}


def make_materials():
    for name, col in PALETTE.items():
        if name == "glass":
            MATS[name] = make_material(name, col, rough=0.08, alpha=0.35, spec=0.6)
        elif name in ("pupil", "white", "iris", "shine"):
            MATS[name] = make_material(name, col, rough=0.2, spec=0.5)
        else:
            MATS[name] = make_material(name, col, rough=0.75)
    return MATS


def finish(mb, name, pivot, coll):
    bm = mb.bm
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    # drop any degenerate faces produced by pole fans on zero-radius rings
    bad = [f for f in bm.faces if f.calc_area() < 1e-12]
    if bad:
        bmesh.ops.delete(bm, geom=bad, context="FACES")
    fix_normals(bm)
    pv = V(pivot)
    for v in bm.verts:
        v.co -= pv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mb.mats:
        me.materials.append(MATS[m])
    for p in me.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    return obj


# ============================================================== skeleton / layout (Blender coords)
PELVIS = V((0, 0, 0.52))
NECK = V((0, 0, 0.90))
SHOULDER = V((0.18, 0, 0.835))
ELBOW = SHOULDER + V((0, 0, -0.19))
WRIST = ELBOW + V((0, 0, -0.175))
HIP = V((0.078, 0, 0.52))
KNEE = HIP + V((0, 0, -0.21))
ANKLE = KNEE + V((0, 0, -0.20))

HEAD_C = NECK + V((0, 0, 0.285))
HEAD_R = V((0.305, 0.272, 0.282))
HC = HEAD_C.z

EYE_X, EYE_Z = 0.103, HC - 0.018
ES = (0.074, 0.036, 0.087)    # sclera radii: x, depth, z (eye-local)
EYE_OUT = 0.013               # how far the eye front stands proud of the skin
BROW_X, BROW_Z = 0.106, HC + 0.098
MOUTH_Z = HC - 0.152
NOSE_Z = HC - 0.078
MUST_Z = HC - 0.116
BLUSH_X, BLUSH_Z = 0.172, HC - 0.108


def mirror_x(v):
    return V((-v.x, v.y, v.z))


def vec3(s):
    return V((s, s, s))


# ============================================================== analytic head surface
# Star-shaped implicit head: radius along direction d = ellipsoid radius * (1 + soft bumps).
_CHEEKS = [V((sx * 0.62, -0.62, -0.48)).normalized() for sx in (1, -1)]
_FORE = V((0, -0.5, 0.86)).normalized()
_BACK = V((0, 0.85, 0.25)).normalized()
_CHIN = V((0, -0.62, -0.78)).normalized()
_JAWS = [V((sx * 0.75, -0.1, -0.66)).normalized() for sx in (1, -1)]


def rho(d):
    base = 1.0 / math.sqrt((d.x / HEAD_R.x) ** 2 + (d.y / HEAD_R.y) ** 2 + (d.z / HEAD_R.z) ** 2)
    k = 0.0
    for c in _CHEEKS:
        k += 0.062 * math.exp(-(1 - d.dot(c)) / 0.075)
    k += 0.012 * math.exp(-(1 - d.dot(_FORE)) / 0.14)
    k += 0.028 * math.exp(-(1 - d.dot(_BACK)) / 0.30)
    k += 0.018 * math.exp(-(1 - d.dot(_CHIN)) / 0.05)
    for c in _JAWS:
        k -= 0.03 * math.exp(-(1 - d.dot(c)) / 0.10)
    return base * (1 + k)


def sph(th, ph):
    """Direction for polar angle th (0 = up) and azimuth ph (0 = front/-Y, +pi/2 = character left/+X)."""
    return V((math.sin(th) * math.sin(ph), -math.sin(th) * math.cos(ph), math.cos(th)))


def head_surf(d, off=0.0):
    d = V(d).normalized()
    return HEAD_C + d * (rho(d) + off)


def head_F(q):
    d = q - HEAD_C
    L = d.length
    if L < 1e-9:
        return -1.0
    return L - rho(d / L)


def head_grad(q, e=1e-4):
    g = V((head_F(q + V((e, 0, 0))) - head_F(q - V((e, 0, 0))),
           head_F(q + V((0, e, 0))) - head_F(q - V((0, e, 0))),
           head_F(q + V((0, 0, e))) - head_F(q - V((0, 0, e)))))
    return g.normalized()


def head_dir(d, off=0.0):
    p = head_surf(d)
    n = head_grad(p)
    return p + n * off, n


def head_front(x, z, off=0.0):
    """Point on the front of the head with given x, z (+ offset along the normal) and the normal."""
    a, b = HEAD_C.y - 0.8, HEAD_C.y
    for _ in range(46):
        m = 0.5 * (a + b)
        if head_F(V((x, m, z))) > 0:
            a = m
        else:
            b = m
    p = V((x, 0.5 * (a + b), z))
    n = head_grad(p)
    return p + n * off, n


def frame_rot(n, roll=0.0):
    """Rotation whose local -Y points along outward normal n (local X ~ world X, Z ~ up)."""
    Y = -V(n).normalized()
    if abs(Y.z) < 0.85:
        Z = (V((0, 0, 1)) - Y * Y.z).normalized()
        X = Y.cross(Z)
    else:
        X = (V((1, 0, 0)) - Y * Y.x).normalized()
        Z = X.cross(Y)
    if roll:
        R = Matrix.Rotation(roll, 3, Y)
        X, Z = R @ X, R @ Z
    return Matrix((X, Y, Z)).transposed()


def wrap_ph(ph):
    return abs(((ph + math.pi) % TAU) - math.pi)


def keyfn(keys):
    return lambda ph: smooth_keys(keys, wrap_ph(ph))


def solve_th(ph, off_fn, zfun):
    """Polar angle where the offset head shell at azimuth ph crosses z = zfun(p)."""
    a, b = 1e-3, math.pi - 1e-3
    for _ in range(40):
        m = 0.5 * (a + b)
        p = head_surf(sph(m, ph), off_fn(m, ph))
        if p.z - zfun(p) > 0:
            a = m
        else:
            b = m
    return 0.5 * (a + b)


# ============================================================== generic soft builders
def lens(mb, outline, center, mapf, th_top, th_bot, mat, ts=(0.34, 0.62, 0.8, 0.91, 0.97, 1.0), p=3.0,
         eps=0.0012, bulge=None, flat=False):
    """Closed, soft-edged thin solid lying on a surface (decals, patches, brims, pockets...).
    outline: list of (u, v) around the shape; center: (u, v) it is star-shaped from.
    mapf(u, v) -> (point, outward normal). Thickness profile (1 - t^p)^(1/p) gives a rounded rim."""
    tops, bots = [], []
    for t in ts:
        f = max(0.0, 1 - t ** p) ** (1.0 / p)
        b = bulge(t) if bulge else 1.0
        top, bot = [], []
        for (u, v) in outline:
            P, N = mapf(center[0] + (u - center[0]) * t, center[1] + (v - center[1]) * t)
            top.append(P + N * (th_top * f * b + eps))
            bot.append(P - N * (th_bot * f - eps * 0.5))
        tops.append(top)
        bots.append(bot)
    rings = tops if flat else tops + list(reversed(bots[:-1]))
    P0, N0 = mapf(*center)
    b0 = bulge(0.0) if bulge else 1.0
    loft(mb, rings, mat, pole0=P0 + N0 * (th_top * b0 + eps), pole1=P0 - N0 * th_bot)


def ellipse_outline(rx, rz, n=20, cx=0.0, cz=0.0, e=2.0, rot=0.0):
    out = []
    for k in range(n):
        a = TAU * k / n
        x, z = se(a, e)
        x, z = x * rx, z * rz
        if rot:
            x, z = x * math.cos(rot) - z * math.sin(rot), x * math.sin(rot) + z * math.cos(rot)
        out.append((cx + x, cz + z))
    return out


def tuft(mb, root, n, d, length, width, thick, bend=0.0, mat="hair", segs=6, npts=5, sink=0.55, side=None,
         prof=((0.0, 0.8), (0.22, 1.0), (0.5, 0.86), (0.78, 0.55), (1.0, 0.2))):
    """Chunky, rounded hair clump: a flattened, tapering tube from the scalp along d.
    bend > 0 lifts the tip away from the surface (flip), < 0 curls it in. side: optional sideways sweep vector."""
    n = V(n).normalized()
    d = V(d).normalized()
    base = root - n * thick * sink
    pts, hints, radii = [], [], []
    for k in range(npts):
        t = k / (npts - 1)
        p = base + d * (length * t) + n * (bend * length * t * t)
        if side is not None:
            p = p + V(side) * (length * t * t)
        w = smooth_keys(list(prof), t)
        pts.append(p)
        hints.append(n)
        radii.append((thick * (0.6 + 0.4 * w), width * w))
    sweep(mb, pts, radii, segs, mat, hints=hints, round_ends=0.95)


def fluffy_ball(mb, c, r, segs, rings, mat, amp=0.07, freq=5, rot=None, seed=0):
    rot = rot if rot is not None else Matrix.Identity(3)
    c = V(c)
    rr = r if isinstance(r, (tuple, list, V)) else (r, r, r)
    out = []
    ph0 = seed * 0.37
    for i in range(1, rings):
        th = math.pi * i / rings
        ring = []
        for j in range(segs):
            ph = TAU * j / segs
            bump = 1 + amp * math.sin(freq * th + ph0) * math.sin(freq * ph + 0.5 * th)
            p = V((rr[0] * math.sin(th) * math.sin(ph), -rr[1] * math.sin(th) * math.cos(ph), rr[2] * math.cos(th))) * bump
            ring.append(c + rot @ p)
        out.append(ring)
    loft(mb, out, mat, pole0=c + rot @ V((0, 0, rr[2])), pole1=c + rot @ V((0, 0, -rr[2])))


def densify(points, radii, per=3):
    keys = [(i,) + tuple(p) + tuple(r if isinstance(r, (tuple, list)) else (r, r))
            for i, (p, r) in enumerate(zip(points, radii))]
    P, Rr = [], []
    n = len(points)
    for k in range((n - 1) * per + 1):
        x = k / per
        v = catmull(keys, x)
        P.append(V(v[0:3]))
        Rr.append((v[3], v[4]))
    return P, Rr


def shell(mb, off_fn, thmax_fn, segs, rings, mat, inner_off=-0.010, edge="taper", mod=None, edge_frac=0.4):
    """Head-hugging shell (hair caps, hat crowns) from the top pole down to th <= thmax(ph).
    edge='taper' tucks softly into the scalp (hair); 'lip' gives a rounded thick rim (hats)."""
    phs = [TAU * j / segs for j in range(segs)]
    tm = [thmax_fn(ph) for ph in phs]
    R = []
    for i in range(1, rings + 1):
        f = i / rings
        ring = []
        for ph, t in zip(phs, tm):
            th = t * f
            o = off_fn(th, ph)
            if edge == "taper" and i == rings:
                o = o * edge_frac
            p = head_surf(sph(th, ph), o)
            if mod:
                p = mod(p, th, ph, f)
            ring.append(p)
        R.append(ring)
    if edge == "lip":
        R.append([head_surf(sph(t * 1.012, ph), 0.5 * (off_fn(t, ph) + inner_off)) for ph, t in zip(phs, tm)])
    else:
        R.append([head_surf(sph(t * 1.01, ph), off_fn(t, ph) * edge_frac * 0.35) for ph, t in zip(phs, tm)])
    R.append([head_surf(sph(t * 0.985, ph), inner_off) for ph, t in zip(phs, tm)])
    R.append([head_surf(sph(t * 0.5, ph), inner_off) for ph, t in zip(phs, tm)])
    top = head_surf(V((0, 0, 1)), off_fn(0.0, 0.0))
    if mod:
        top = mod(top, 0.0, 0.0, 0.0)
    loft(mb, R, mat, pole0=top, pole1=head_surf(V((0, 0, 1)), inner_off))
    return tm


def param_normal(f, u, v, hint, e=1e-3):
    du = f(u + e, v) - f(u - e, v)
    dv = f(u, v + e) - f(u, v - e)
    n = du.cross(dv)
    if n.length < 1e-12:
        return V(hint).normalized()
    n.normalize()
    if n.dot(V(hint)) < 0:
        n = -n
    return n


# ============================================================== HEAD
def build_head(C):
    mb = MB()
    segs, rings = 30, 18
    R = []
    for i in range(1, rings):
        th = math.pi * i / rings
        R.append([head_surf(sph(th, TAU * j / segs)) for j in range(segs)])
    loft(mb, R, "skin", pole0=head_surf(V((0, 0, 1))), pole1=head_surf(V((0, 0, -1))))
    # tiny button nose
    p, n = head_front(0, NOSE_Z)
    ellipsoid(mb, p + n * 0.006, (0.021, 0.016, 0.017), 10, 6, "skin", rot=frame_rot(n))
    # small round ears with a soft inner dip (two overlapping blobs)
    for sx in (1, -1):
        p, n = head_dir(V((sx, 0.10, -0.10)))
        rot = frame_rot(n) @ Matrix.Rotation(sx * 0.15, 3, "Z")
        ellipsoid(mb, p + n * 0.004, (0.034, 0.024, 0.046), 10, 6, "skin", rot=rot)
    return finish(mb, "head", NECK, C)


# ============================================================== EYES
def eye_frame():
    p, n = head_front(EYE_X, EYE_Z)
    nh = V((n.x, n.y, 0)).normalized()
    yaw = math.atan2(nh.x, -nh.y)
    c = p + nh * (EYE_OUT - ES[1])
    return c, Matrix.Rotation(yaw, 3, "Z"), yaw


def eye_map(c, rot, grow=0.0):
    rx, ry, rz = ES[0] + grow, ES[1] + grow, ES[2] + grow

    def f(a, b):
        s = max(0.0, 1 - a * a - b * b)
        loc = V((a * rx, -ry * math.sqrt(s), b * rz))
        nl = V((loc.x / rx ** 2, loc.y / ry ** 2, loc.z / rz ** 2)).normalized()
        return c + rot @ loc, (rot @ nl).normalized()
    return f


def eye_rim_s(c, rot, ang):
    """Normalized radius where the sclera meets the head skin along eye-local angle ang."""
    f = eye_map(c, rot)
    a, b = 0.3, 0.999
    for _ in range(30):
        m = 0.5 * (a + b)
        q, _ = f(math.cos(ang) * m, math.sin(ang) * m)
        if head_F(q) > 0:
            a = m
        else:
            b = m
    return 0.5 * (a + b)


IRIS_C = (-0.09, -0.05)
IRIS_R = (0.50, 0.50)
PUPIL_R = (0.255, 0.27)


def build_eye(C):
    c, rot, yaw = eye_frame()
    mb = MB()
    ellipsoid(mb, c, ES, 16, 10, "white", rot=rot)
    f = eye_map(c, rot)
    ic = IRIS_C
    ets = (0.5, 0.82, 0.95, 1.0)
    lens(mb, ellipse_outline(IRIS_R[0], IRIS_R[1], 18, *ic), ic, f, 0.0016, 0.002, "iris", p=4.0, eps=0.0008,
         ts=ets, flat=True)
    lens(mb, ellipse_outline(PUPIL_R[0], PUPIL_R[1], 14, ic[0] - 0.01, ic[1] - 0.01), (ic[0] - 0.01, ic[1] - 0.01),
         f, 0.0026, 0.001, "pupil", p=4.0, eps=0.0012, ts=ets, flat=True)
    # glossy highlights: one big dot up-and-out, one small dot low-in
    hc = (ic[0] + 0.21, ic[1] + 0.22)
    lens(mb, ellipse_outline(0.14, 0.135, 12, *hc), hc, f, 0.0034, 0.001, "shine", p=3.0, eps=0.0016, ts=ets,
         flat=True)
    hc2 = (ic[0] - 0.17, ic[1] - 0.2)
    lens(mb, ellipse_outline(0.065, 0.06, 8, *hc2), hc2, f, 0.003, 0.001, "shine", p=3.0, eps=0.0016,
         ts=(0.6, 1.0), flat=True)
    # soft upper lid line, thicker toward the outer corner with a tiny flick
    pts, hints, radii = [], [], []
    angs = [math.radians(a) for a in (8, 26, 48, 72, 96, 120, 142, 160)]
    for k, ang in enumerate(angs):
        s = eye_rim_s(c, rot, ang) - 0.035
        q, nq = f(math.cos(ang) * s, math.sin(ang) * s)
        pts.append(q + nq * 0.0015)
        hints.append(nq)
        t = k / (len(angs) - 1)
        w = lerp(0.0062, 0.0032, t)
        radii.append((0.0032, w))
    # flick at the outer corner
    q0 = pts[0]
    out_dir = (rot @ V((1, 0, 0.55))).normalized()
    pts.insert(0, q0 + out_dir * 0.012 + hints[0] * 0.001)
    hints.insert(0, hints[0])
    radii.insert(0, (0.0026, 0.0034))
    sweep(mb, pts, radii, 6, "dark", hints=hints, round_ends=0.9)
    return finish(mb, "eye", c, C), c, yaw


def build_brow(C):
    mb = MB()
    pts, hints, radii = [], [], []
    n_ = 7
    for k in range(n_):
        t = -1 + 2 * k / (n_ - 1)  # -1 = inner (toward nose), +1 = outer
        x = BROW_X + t * 0.030
        z = BROW_Z + 0.009 * (1 - t * t) - 0.002 * t
        p, n = head_front(x, z, 0.0075)
        pts.append(p)
        hints.append(n)
        tp = smooth_keys([(-1.0, 0.85), (-0.5, 1.0), (0.3, 0.9), (1.0, 0.62)], t)
        radii.append((0.0085 * tp, 0.0135 * tp))
    sweep(mb, pts, radii, 8, "hair", hints=hints, round_ends=1.0)
    center = pts[n_ // 2]
    return finish(mb, "brow", center, C), center


def build_blush(C):
    mb = MB()
    p0, n0 = head_front(BLUSH_X, BLUSH_Z)
    mapf = lambda u, v: head_front(BLUSH_X + u, BLUSH_Z + v)  # noqa: E731
    lens(mb, ellipse_outline(0.036, 0.022, 14, rot=0.12), (0, 0), mapf, 0.0022, 0.004, "blush", p=2.2, eps=0.0022,
         ts=(0.5, 0.82, 1.0), flat=True)
    return finish(mb, "blush", p0, C), p0


# ============================================================== MOUTHS
def mouth_center():
    return head_front(0, MOUTH_Z)[0]


def mouth_map(u, v):
    return head_front(u, MOUTH_Z + v)


def build_mouth(kind, C):
    mb = MB()
    if kind in ("smile", "flat"):
        pts, hints, radii = [], [], []
        npt = 11 if kind == "smile" else 7
        for k in range(npt):
            t = -1 + 2 * k / (npt - 1)
            if kind == "smile":
                x, z = t * 0.033, MOUTH_Z - 0.006 + 0.013 * t * t + 0.004 * t ** 4
            else:
                x, z = t * 0.024, MOUTH_Z + 0.0015 * math.sin(t * math.pi)
            p, n = head_front(x, z, 0.0034)
            pts.append(p)
            hints.append(n)
            tp = 1 - 0.38 * t * t
            radii.append((0.0045 * tp, 0.0072 * tp))
        sweep(mb, pts, radii, 6, "dark", hints=hints, round_ends=1.0)
    elif kind == "open":
        lens(mb, ellipse_outline(0.022, 0.027, 20, 0, -0.004, e=2.2), (0, -0.004), mouth_map, 0.003, 0.005, "dark",
             p=5.0, eps=0.0018, ts=(0.5, 0.82, 0.95, 1.0), flat=True)
        lens(mb, ellipse_outline(0.014, 0.0085, 12, 0, -0.019), (0, -0.019), mouth_map, 0.0046, 0.001, "tongue",
             p=3.0, eps=0.002, ts=(0.5, 0.85, 1.0), flat=True)
    elif kind == "grin":
        W = 0.043
        out = []
        n = 26
        for k in range(n):
            a = TAU * k / n
            x = W * math.cos(a)
            u = x / W
            if math.sin(a) >= 0:  # upper edge: gentle smile curve
                z = 0.003 + 0.011 * u * u + 0.004 * math.sin(a) * (1 - u * u)
            else:                  # lower edge: deep round D
                z = 0.003 + 0.011 * u * u - 0.034 * (abs(math.sin(a)) ** 0.9) * (1 - 0.25 * u * u)
            out.append((x, z))
        cen = (0, -0.008)
        lens(mb, out, cen, mouth_map, 0.003, 0.005, "dark", p=5.0, eps=0.0018, ts=(0.5, 0.82, 0.95, 1.0), flat=True)
        # upper teeth strip
        teeth = []
        m = 16
        for k in range(m):
            a = TAU * k / m
            u = 0.82 * math.cos(a)
            x = W * u
            ztop = 0.003 + 0.011 * u * u + 0.0025 * (1 - u * u) - 0.0015
            zb = ztop - 0.0105 * (1 - 0.35 * u * u)
            z = ztop if math.sin(a) >= 0 else zb
            if abs(math.sin(a)) < 1e-6:
                z = 0.5 * (ztop + zb)
            teeth.append((x, z))
        tc = (0, 0.003 + 0.0025 - 0.0015 - 0.005)
        lens(mb, teeth, tc, mouth_map, 0.0045, 0.001, "white", p=4.0, eps=0.0022, ts=(0.5, 0.85, 1.0), flat=True)
        lens(mb, ellipse_outline(0.019, 0.009, 12, 0, -0.022), (0, -0.022), mouth_map, 0.0046, 0.001, "tongue",
             p=3.0, eps=0.002, ts=(0.5, 0.85, 1.0), flat=True)
    return finish(mb, "mouth_" + kind, mouth_center(), C)


# ============================================================== HAIR
# hairline polar angle (from the top) by |azimuth|: front (0) .. back (pi)
TH_SPIKY = keyfn([(0, 0.98), (0.55, 1.08), (1.15, 1.36), (1.6, 1.52), (2.3, 1.95), (math.pi, 2.12)])
TH_SHORT = keyfn([(0, 0.95), (0.55, 1.06), (1.15, 1.34), (1.6, 1.5), (2.3, 1.96), (math.pi, 2.15)])
TH_LONG = keyfn([(0, 0.92), (0.5, 1.04), (1.0, 1.3), (1.6, 1.55), (2.3, 2.0), (math.pi, 2.2)])
TH_TIGHT = keyfn([(0, 0.96), (0.55, 1.06), (1.15, 1.34), (1.6, 1.5), (2.3, 1.9), (math.pi, 2.05)])


def cap_rim_z(p):
    return HC + 0.098 - 0.13 * p.y


def build_hair_spiky(C):
    mb = MB()
    rnd = random.Random(7)
    off = 0.016
    shell(mb, lambda th, ph: off, TH_SPIKY, 24, 8, "hair")
    SP = ((0.0, 1.0), (0.3, 0.84), (0.6, 0.56), (0.85, 0.3), (1.0, 0.13))
    # fat rounded spikes around the sides and back, poking out under the cap band
    N = 12
    for k in range(N):
        ph = math.radians(lerp(60, 300, k / (N - 1))) + rnd.uniform(-0.05, 0.05)
        th_rim = solve_th(ph, cap_off, cap_rim_z)  # emerge just below a cap's band so caps never get poked
        th = min(TH_SPIKY(ph) - 0.07, th_rim + 0.1) + rnd.uniform(-0.02, 0.02)
        root, n = head_dir(sph(th, ph), off)
        back = max(0.0, -math.cos(ph))
        d = (n * (0.95 - 0.3 * back) + V((0, 0, -0.7 - 0.3 * back)) + rand_tan(rnd, n) * 0.25).normalized()
        tuft(mb, root, n, d, rnd.uniform(0.07, 0.088), rnd.uniform(0.05, 0.058), 0.036, bend=-0.05, prof=SP,
             sink=0.55)
    # fringe: chunky points swept toward the character's left, ending above the brows
    for i, ph in enumerate((-0.5, -0.2, 0.1, 0.4)):
        th = 0.8 + rnd.uniform(-0.03, 0.03)
        root, n = head_dir(sph(th, ph), off)
        d = (V((0.35, 0, -1)) + n * 0.45).normalized()
        tuft(mb, root, n, d, 0.07 + 0.008 * (i % 2), 0.058, 0.03, bend=0.1, prof=SP, sink=0.55)
    # top: soft spikes lying back (they stay inside a cap)
    for k in range(7):
        ph = TAU * k / 7 + rnd.uniform(-0.15, 0.15)
        th = rnd.uniform(0.3, 0.8)
        root, n = head_dir(sph(th, ph), off)
        t = V((0, 1, 0.1)) + V((rnd.uniform(-0.4, 0.4), 0, 0))
        t = (t - n * t.dot(n)).normalized()
        tuft(mb, root, n, (t + n * 0.3).normalized(), rnd.uniform(0.08, 0.095), 0.06, 0.028, bend=0.0, sink=0.6,
             prof=SP)
    return finish(mb, "hair_spiky", NECK, C)


def rand_tan(rnd, n):
    t = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
    return t - n * t.dot(n)


def bangs(mb, off, phs=(-0.42, -0.12, 0.18), th=0.62, length=0.1, width=0.062, sweep_x=0.25):
    for ph in phs:
        root, n = head_dir(sph(th, ph), off)
        d = V((sweep_x, -0.15, -1)).normalized()
        d = (d - n * d.dot(n)).normalized()
        tuft(mb, root, n, d, length, width, 0.026, bend=-0.08, sink=0.8)


def build_hair_short(C):
    mb = MB()
    off = 0.022
    base = TH_SHORT

    def thm(ph):  # side part on the character's left
        a = ((ph + math.pi) % TAU) - math.pi
        return base(ph) - 0.06 * math.exp(-((a - 0.62) / 0.28) ** 2)

    def offf(th, ph):
        a = ((ph + math.pi) % TAU) - math.pi
        # swoop volume over the right side of the forehead
        bump = 0.012 * math.exp(-((a + 0.2) / 0.6) ** 2) * math.exp(-((th - 0.78) / 0.32) ** 2)
        bump += 0.006 * math.exp(-((a - 0.1) / 1.3) ** 2) * math.sin(min(th / 1.1, 1.0) * math.pi)
        return off + bump
    shell(mb, offf, thm, 30, 10, "hair")
    # swoopy front lock (kept low so beanies / caps cover it)
    root, n = head_dir(sph(0.6, 0.45), off)
    tuft(mb, root, n, (V((-0.9, -0.35, -0.35)) - n * 0.1).normalized(), 0.15, 0.062, 0.024, bend=0.06, sink=0.95)
    # sideburn tufts
    for sx in (1, -1):
        root, n = head_dir(sph(1.4, sx * 1.42), off * 0.6)
        tuft(mb, root, n, V((0, -0.2, -1)), 0.05, 0.03, 0.016, bend=0.2, sink=0.6)
    return finish(mb, "hair_short", NECK, C)


def build_hair_long(C):
    mb = MB()
    rnd = random.Random(3)
    off = 0.024
    shell(mb, lambda th, ph: off, TH_LONG, 28, 10, "hair")
    # chunky locks around the sides/back hanging to the shoulders, tips flipping outward
    N = 11
    for k in range(N):
        ph = math.radians(lerp(66, 294, k / (N - 1)))
        back = -math.cos(ph)
        th = 1.0 + 0.4 * max(0.0, back)
        root, n = head_dir(sph(th, ph), off * 0.7)
        out = V((math.sin(ph), -math.cos(ph), 0))
        z_end = HC - 0.33 + 0.02 * math.sin(k * 1.7)
        pts = []
        for t in (0.0, 0.25, 0.5, 0.72, 0.88, 1.0):
            z = lerp(root.z, z_end, t)
            dd = V((math.sin(ph), -math.cos(ph), 0))
            # follow the head (with its cheeks) then hang straight, flipping out at the tip
            hp = head_surf((V((dd.x, dd.y, 0)) * 0.95 + V((0, 0, (z - HC) / 0.3))).normalized())
            r_xy = max((V((hp.x, hp.y, 0))).length, 0.26) + off + 0.012
            r_xy += 0.045 * max(0.0, t - 0.7) ** 1.5 * 6
            pts.append(V((dd.x * r_xy, HEAD_C.y + dd.y * r_xy, z)))
        pts[0] = root - n * 0.01
        w = 0.1 if abs(back) < 0.8 else 0.112
        radii = [(0.024, w * 0.8), (0.03, w), (0.032, w), (0.03, w * 0.95), (0.024, w * 0.75), (0.014, w * 0.42)]
        hints = [(p - V((0, HEAD_C.y, p.z))).normalized() for p in pts]
        P, Rr = densify(pts, radii, 2)
        H = [(p - V((0, HEAD_C.y, p.z))).normalized() for p in P]
        sweep(mb, P, Rr, 8, "hair", hints=H, round_ends=0.9)
    # bangs: soft rounded clumps
    for i, ph in enumerate((-0.48, -0.17, 0.14, 0.45)):
        root, n = head_dir(sph(0.62, ph), off)
        d = (V((0.12 * (1 if ph > 0 else -1), -0.2, -1))).normalized()
        d = (d - n * d.dot(n)).normalized()
        tuft(mb, root, n, d, 0.13, 0.066, 0.024, bend=-0.17, sink=0.85)
    return finish(mb, "hair_long", NECK, C)


def hair_tie(mb, center, axis, R=0.036, r=0.012, mat="accent", n=14):
    axis = V(axis).normalized()
    u = (V((1, 0, 0)) - axis * axis.x).normalized()
    w = axis.cross(u)
    cs = [center + (u * math.cos(TAU * k / n) + w * math.sin(TAU * k / n)) * R for k in range(n)]
    outs = [(c - center).normalized() for c in cs]
    ring_tube(mb, cs, outs, [axis] * n, r, r * 1.15, 7, mat)


def build_hair_ponytail(C):
    mb = MB()
    off = 0.018
    shell(mb, lambda th, ph: off, TH_TIGHT, 28, 9, "hair")
    p, n = head_dir(sph(0.95, math.pi), off)
    # bouncy tail: out, up-and-over, then down with a flicked tip; split into a big lock + two small ones
    main = [p - n * 0.012, p + n * 0.035, p + n * 0.08 + V((0, 0.02, 0.02)), V((0, p.y + 0.12, p.z - 0.07)),
            V((0, p.y + 0.12, p.z - 0.17)), V((0, p.y + 0.085, p.z - 0.25)), V((0, p.y + 0.11, p.z - 0.30))]
    rad = [0.032, 0.045, 0.058, 0.062, 0.052, 0.034, 0.012]
    P, Rr = densify(main, [(r * 0.85, r) for r in rad], 2)
    sweep(mb, P, Rr, 10, "hair", up0=V((1, 0, 0)), round_ends=0.9)
    for sx in (1, -1):
        side = [main[2], main[3] + V((sx * 0.03, 0.01, 0)), main[4] + V((sx * 0.05, 0.0, 0.0)),
                main[5] + V((sx * 0.06, 0.02, 0.02)), main[5] + V((sx * 0.085, 0.05, 0.0))]
        rr = [0.03, 0.036, 0.03, 0.02, 0.008]
        P, Rr = densify(side, [(r * 0.8, r) for r in rr], 2)
        sweep(mb, P, Rr, 8, "hair", up0=V((1, 0, 0)), round_ends=0.9)
    hair_tie(mb, p + n * 0.03, n, R=0.04, r=0.014)
    bangs(mb, off, phs=(-0.45, -0.15, 0.15, 0.45), sweep_x=0.3, length=0.135, th=0.66)
    return finish(mb, "hair_ponytail", NECK, C)


def build_hair_bun(C):
    mb = MB()
    off = 0.018
    shell(mb, lambda th, ph: off, TH_TIGHT, 28, 9, "hair")
    p, n = head_dir(sph(0.45, math.pi), off)
    c = p + n * 0.072
    fluffy_ball(mb, c, (0.085, 0.082, 0.078), 16, 10, "hair", amp=0.05, freq=4, rot=frame_rot(-n))
    hair_tie(mb, p + n * 0.012, n, R=0.05, r=0.012)
    bangs(mb, off, phs=(-0.4, -0.1, 0.2), sweep_x=-0.3, length=0.09)
    # loose wisps at the temples
    for sx in (1, -1):
        root, nn = head_dir(sph(1.1, sx * 1.05), off)
        tuft(mb, root, nn, V((sx * 0.1, -0.25, -1)), 0.1, 0.03, 0.016, bend=0.25, sink=0.7)
    return finish(mb, "hair_bun", NECK, C)


def fib_dirs(n):
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(max(0.0, 1 - z * z))
        out.append(V((math.cos(ga * i) * r, math.sin(ga * i) * r, z)))
    return out


def build_hair_curly(C):
    """Bubbly curls. Curls on top stay flat enough to sit inside hats; the ring below the hat line is puffy."""
    mb = MB()
    rnd = random.Random(5)
    off = 0.014
    thm = keyfn([(0, 0.9), (0.6, 1.04), (1.2, 1.36), (1.6, 1.55), (2.3, 1.95), (math.pi, 2.12)])
    shell(mb, lambda th, ph: off, thm, 26, 9, "hair")
    for d in fib_dirs(84):
        if d.z < -0.9:
            continue
        th = math.acos(max(-1, min(1, d.z)))
        ph = math.atan2(d.x, -d.y)
        if th > thm(ph) - 0.04:
            continue
        p, n = head_dir(d, off)
        low = p.z < min(cap_rim_z(p), beanie_rim_z(p), santa_rim_z(p)) - 0.005
        if low:
            r = (rnd.uniform(0.04, 0.05), rnd.uniform(0.036, 0.044), 0.03)
            c = p + n * 0.012
        else:
            r = (rnd.uniform(0.042, 0.05), rnd.uniform(0.04, 0.048), 0.017)
            c = p + n * 0.006
        rot = frame_rot(n) @ Matrix.Rotation(rnd.uniform(0, math.pi), 3, "Y")
        ellipsoid(mb, c, (r[0], r[2], r[1]), 9, 5, "hair", rot=rot)
    return finish(mb, "hair_curly", NECK, C)


def build_hair_mohawk(C):
    mb = MB()
    off = 0.006
    shell(mb, lambda th, ph: off, TH_TIGHT, 26, 8, "hair")
    # one soft crest from the forehead to the nape with a scalloped, swept-back top edge
    NS, NH, SPIKES = 44, 6, 6
    O, I = [], []
    for k in range(NS):
        s = k / (NS - 1)
        th = lerp(-0.85, 1.95, s)
        ph = 0.0 if th < 0 else math.pi
        base, n = head_dir(sph(abs(th), ph), off - 0.004)
        back = (V((0, 1, 0)) - n * n.y).normalized()
        env = math.sin(math.pi * min(1.0, 0.08 + 0.92 * s)) ** 0.7
        wave = (0.5 + 0.5 * math.cos(TAU * SPIKES * s)) ** 1.6
        H = (0.045 + 0.1 * env) * (0.66 + 0.34 * wave) + 0.012
        orow, irow = [], []
        for j in range(NH):
            hh = j / (NH - 1)
            q = base + (n * 0.85 + back * (0.35 + 0.35 * hh)) * (H * hh)
            w = 0.038 * (1 - 0.55 * hh ** 1.5) * max(0.3, 0.5 + 0.5 * math.sin(math.pi * min(1.0, 0.04 + 0.94 * s)))
            orow.append(q + V((w, 0, 0)))
            irow.append(q - V((w, 0, 0)))
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "hair")
    return finish(mb, "hair_mohawk", NECK, C)


# ============================================================== HATS
CAP_IN = 0.013


def cap_off(th, ph):
    # puffy crown: fuller in the middle, structured front panel
    a = ((ph + math.pi) % TAU) - math.pi
    base = 0.046 + 0.024 * math.sin(min(th / 1.25, 1.0) * math.pi) ** 1.2
    front = 0.012 * math.exp(-(a / 0.7) ** 2) * math.exp(-((th - 0.7) / 0.35) ** 2)
    return base + front


def build_hat_cap(C):
    mb = MB()
    thr = lambda ph: solve_th(ph, cap_off, cap_rim_z)  # noqa: E731
    shell(mb, cap_off, thr, 34, 10, "hat", inner_off=CAP_IN, edge="lip")
    top = head_surf(V((0, 0, 1)), cap_off(0, 0))
    ellipsoid(mb, top + V((0, 0, 0.002)), (0.024, 0.024, 0.013), 8, 4, "hat")
    # curved, soft-edged brim
    PH = 1.2
    L0 = 0.18

    def brim(u, v):
        ph = u * PH
        th = solve_th(ph, cap_off, cap_rim_z)
        root = head_surf(sph(th * 0.985, ph), cap_off(th, ph) * 0.55)
        o = V((math.sin(ph), -math.cos(ph), 0))
        L = L0 * max(0.0, 1 - u * u) ** 0.6 + 0.012
        return root + o * ((L + 0.012) * v) + V((0, 0, -0.07 * v * v - 0.05 * u * u * v + 0.004 * v))
    cache = {}

    def mapf(u, v):
        key = (round(u, 6), round(v, 6))
        if key not in cache:
            cache[key] = (brim(u, v), param_normal(brim, u, v, V((0, 0, 1))))
        return cache[key]
    outline = []
    nu = 12
    for k in range(nu + 1):
        outline.append((-1 + 2 * k / nu, 1.0))
    for k in range(1, 4):
        outline.append((1.0, 1 - k / 4))
    for k in range(nu + 1):
        outline.append((1 - 2 * k / nu, 0.0))
    for k in range(1, 4):
        outline.append((-1.0, k / 4))
    outline.reverse()
    lens(mb, outline, (0.0, 0.42), mapf, 0.0085, 0.0085, "accent", ts=(0.45, 0.8, 0.94, 1.0), p=5.0, eps=0.0)
    # round ranch patch on the front panel
    TH0, RR = 1.0, 0.37

    def crown(u, v):
        th = TH0 - v / RR
        ph = u / (RR * math.sin(TH0))
        p = head_surf(sph(th, ph), cap_off(th, ph))
        return p, (p - HEAD_C).normalized()
    lens(mb, ellipse_outline(0.062, 0.036, 20, e=3.6), (0, 0), crown, 0.004, 0.006, "accent", ts=(0.5, 0.85, 1.0), p=4.0,
         eps=0.0012, flat=True)
    return finish(mb, "hat_cap", NECK, C)


def build_hat_cowboy(C):
    mb = MB()
    base_z = HC + 0.115
    tilt = lambda y: -0.07 * y  # noqa: E731
    # crown profile (radius scale, height): straight-ish soft sides, rounded shoulder, then the top
    prof = [(1.0, 0.0), (0.99, 0.06), (0.965, 0.12), (0.925, 0.175), (0.87, 0.215), (0.78, 0.24),
            (0.6, 0.252), (0.36, 0.256), (0.14, 0.256)]
    RX, RY = 0.322, 0.298
    segs = 30
    rings = []
    for sc, zr in prof:
        ring = []
        top = min(1.0, max(0.0, (zr - 0.17) / 0.07))
        for j in range(segs):
            ph = TAU * j / segs
            x, y = RX * sc * math.sin(ph), -RY * sc * math.cos(ph)
            if y < 0:  # pinched front
                x *= 1 - 0.2 * top * (-y / RY) ** 1.5
            # long cattleman crease front-to-back + two soft front dents
            zz = zr - 0.07 * top * math.exp(-(x / 0.075) ** 2) * (1 - 0.35 * max(0.0, -y / RY))
            zz -= 0.028 * top * math.exp(-((abs(x) - 0.1) / 0.05) ** 2) * max(0.0, -y / RY) ** 2
            ring.append(V((x, HEAD_C.y + y, base_z + zz + tilt(y))))
        rings.append(ring)
    loft(mb, rings, "hat", pole0=V((0, HEAD_C.y, base_z - 0.07)), pole1=V((0, HEAD_C.y, base_z + 0.256 - 0.07)))
    n = 40
    secs = []
    for k in range(n):
        ph = TAU * k / n
        s_, c_ = math.sin(ph), math.cos(ph)
        sec = []
        for j in range(10):
            a = TAU * j / 10
            s = 0.5 - 0.5 * math.cos(a)
            dz = 0.011 * math.sin(a) * (1 - 0.35 * s)
            rx, ry = lerp(0.29, 0.53, s), lerp(0.27, 0.49, s)
            x, y = rx * s_, -ry * c_
            z = base_z + 0.012 + tilt(y) + 0.14 * (s ** 2.4) * (s_ ** 2) - 0.035 * s * (c_ ** 2)
            z += 0.012 * s * math.sin(ph * 2 + 0.6) * (c_ ** 2)
            sec.append(V((x, HEAD_C.y + y, z + dz)))
        secs.append(sec)
    loft(mb, secs, "hat", loop=True)
    secs = []
    for k in range(n):
        ph = TAU * k / n
        s_, c_ = math.sin(ph), math.cos(ph)

        def bb(dr, z):
            rx, ry = 0.322 + dr, 0.298 + dr
            y = -ry * c_
            return V((rx * s_, HEAD_C.y + y, base_z + z + tilt(y)))
        secs.append([bb(-0.01, 0.016), bb(0.006, 0.016), bb(0.011, 0.026), bb(0.011, 0.05), bb(0.006, 0.06),
                     bb(-0.01, 0.06)])
    loft(mb, secs, "dark", loop=True)
    return finish(mb, "hat_cowboy", NECK, C)


def beanie_rim_z(p):
    return HC + 0.075 - 0.10 * p.y


def beanie_off(th, ph):
    return 0.047 + 0.036 * max(0.0, 1 - th / 0.9) ** 1.6 + 0.0042 * math.cos(ph * 22) * min(1.0, th / 0.35)


def build_hat_beanie(C):
    mb = MB()
    thr = lambda ph: solve_th(ph, beanie_off, beanie_rim_z)  # noqa: E731
    shell(mb, beanie_off, thr, 44, 10, "hat", inner_off=CAP_IN, edge="lip")
    # folded, ribbed cuff
    n = 44
    secs = []
    for k in range(n):
        ph = TAU * k / n
        offc = lambda th, ph_: 0.068  # noqa: E731
        tb = solve_th(ph, offc, lambda p: beanie_rim_z(p) - 0.014)
        tt = solve_th(ph, offc, lambda p: beanie_rim_z(p) + 0.075)
        rib = 0.004 * math.cos(ph * 22)
        cp = lambda th, o: head_surf(sph(th, ph), o)  # noqa: E731
        secs.append([cp(tb * 0.99, CAP_IN), cp(tb, 0.052 + rib), cp(lerp(tb, tt, 0.15), 0.068 + rib),
                     cp(lerp(tb, tt, 0.5), 0.072 + rib), cp(lerp(tb, tt, 0.85), 0.068 + rib), cp(tt, 0.054 + rib),
                     cp(tt * 1.01, 0.036)])
    loft(mb, secs, "hat", loop=True)
    top = head_surf(V((0, 0, 1)), beanie_off(0, 0))
    fluffy_ball(mb, top + V((0, 0.004, 0.05)), 0.066, 16, 10, "accent", amp=0.09, freq=6)
    return finish(mb, "hat_beanie", NECK, C)


def santa_rim_z(p):
    return HC + 0.112 - 0.12 * p.y


SANTA_TIP = {}


def fluffy_ring(mb, rim_fn, off, ro, ru, n, mat, amp=0.18, lumps=13):
    pn = V((0, 0.12, 1)).normalized()
    cs, outs, ros, rus = [], [], [], []
    for k in range(n):
        ph = TAU * k / n
        th = solve_th(ph, lambda a, b: off, rim_fn)
        p = head_surf(sph(th, ph), off)
        o = head_grad(head_surf(sph(th, ph)))
        o = (o - pn * o.dot(pn)).normalized()
        cs.append(p + o * 0.012)
        outs.append(o)
        bump = 1 + amp * math.sin(ph * lumps) * 0.6 + amp * 0.4 * math.sin(ph * lumps * 2 + 1.3)
        ros.append(ro * bump)
        rus.append(ru * (1 + (bump - 1) * 0.7))
    ring_tube(mb, cs, outs, [pn] * n, ros, rus, 10, mat)
    return cs, pn


def build_hat_santa(C):
    mb = MB()
    cs, pn = fluffy_ring(mb, santa_rim_z, 0.03, 0.046, 0.05, 40, "white", amp=0.12)
    rim_c = sum(cs, V()) / len(cs)
    pts = [rim_c, rim_c + pn * 0.1, rim_c + V((0.01, 0.03, 0.17)), rim_c + V((0.07, 0.065, 0.24)),
           rim_c + V((0.17, 0.09, 0.255)), rim_c + V((0.26, 0.11, 0.21)), rim_c + V((0.31, 0.12, 0.13)),
           rim_c + V((0.32, 0.12, 0.07))]
    rad = [(0.322, 0.298), (0.298, 0.275), (0.218, 0.203), (0.145, 0.135), (0.1, 0.095), (0.068, 0.066),
           (0.042, 0.042), (0.02, 0.02)]
    P, Rr = densify(pts, rad, 3)
    sweep(mb, P, Rr, 18, "red", up0=V((1, 0, 0)), round_ends=0.4)
    SANTA_TIP["tip"] = P[-1] + (P[-1] - P[-2]).normalized() * 0.006
    return finish(mb, "hat_santa", NECK, C)


def build_hat_santa_pompom(C):
    tip = SANTA_TIP["tip"]
    mb = MB()
    fluffy_ball(mb, tip + V((0, 0, -0.04)), 0.058, 16, 10, "white", amp=0.1, freq=6)
    return finish(mb, "hat_santa_pompom", tip, C), tip


def build_hat_elf(C):
    mb = MB()
    cs, pn = fluffy_ring(mb, santa_rim_z, 0.028, 0.032, 0.036, 40, "red", amp=0.0)
    rim_c = sum(cs, V()) / len(cs)
    # pointed flaps hanging off the band
    TRI = ((0.0, 1.0), (0.35, 0.8), (0.7, 0.42), (1.0, 0.12))
    for k in range(9):
        ph = TAU * (k + 0.5) / 9
        th = solve_th(ph, lambda a, b: 0.03, santa_rim_z)
        p, n = head_dir(sph(th - 0.02, ph), 0.05)
        d = V((0, 0, -1)) - n * (-n.z)
        d = (d.normalized() + n * 0.35).normalized()
        tuft(mb, p, n, d, 0.058, 0.05, 0.011, bend=0.15, mat="red", sink=0.0, prof=TRI)
    # tall cone that leans back and curls at the tip
    pts = [rim_c, rim_c + pn * 0.09, rim_c + V((0.0, 0.03, 0.2)), rim_c + V((0.0, 0.08, 0.31)),
           rim_c + V((0.0, 0.16, 0.37)), rim_c + V((0.0, 0.24, 0.36)), rim_c + V((0.0, 0.28, 0.31)),
           rim_c + V((0.0, 0.26, 0.265))]
    rad = [(0.318, 0.295), (0.285, 0.262), (0.175, 0.165), (0.1, 0.095), (0.06, 0.058), (0.038, 0.036),
           (0.024, 0.024), (0.014, 0.014)]
    P, Rr = densify(pts, rad, 3)
    sweep(mb, P, Rr, 16, "hat", up0=V((1, 0, 0)), round_ends=0.4)
    tip = P[-1] + (P[-1] - P[-2]).normalized() * 0.01
    ellipsoid(mb, tip + V((0, 0, -0.025)), (0.028, 0.028, 0.028), 12, 8, "accent")
    capsule(mb, tip + V((-0.012, 0, -0.03)), tip + V((0.012, 0, -0.03)), 0.006, 0.006, 6, "dark", cap_rings=2)
    return finish(mb, "hat_elf", NECK, C)


def build_hat_antlers(C):
    mb = MB()
    # headband ear-to-ear over the top
    pts, hints, radii = [], [], []
    N = 15
    for k in range(N):
        a = lerp(-1.62, 1.62, k / (N - 1))
        d = V((math.sin(a), 0.06, math.cos(a))).normalized()
        p, n = head_dir(d, 0.03)
        pts.append(p)
        hints.append(n)
        radii.append((0.011, 0.02))
    sweep(mb, pts, radii, 8, "red", hints=hints, round_ends=0.8)
    for sx in (1, -1):
        a = sx * 0.5
        d = V((math.sin(a), 0.06, math.cos(a))).normalized()
        base, n = head_dir(d, 0.032)
        # main beam: up, out, then back
        out = V((sx, 0, 0))
        beam = [base - n * 0.01, base + n * 0.05 + out * 0.01, base + n * 0.11 + out * 0.045 + V((0, 0.01, 0)),
                base + n * 0.17 + out * 0.07 + V((0, 0.03, 0)), base + n * 0.22 + out * 0.06 + V((0, 0.07, 0))]
        rr = [0.026, 0.024, 0.022, 0.019, 0.015]
        P, Rr = densify(beam, rr, 2)
        sweep(mb, P, Rr, 10, "hat", up0=V((0, 1, 0)), round_ends=1.0)
        # tines: front-out and front-up
        for (s, dv, L, r) in ((0.35, V((sx * 0.8, -0.4, 0.5)), 0.065, 0.016), (0.68, V((sx * 0.1, -0.55, 0.85)), 0.07, 0.015)):
            q = P[int(s * (len(P) - 1))]
            dv = dv.normalized()
            t_pts = [q, q + dv * L * 0.5, q + dv * L + V((0, 0, 0.012))]
            P2, R2 = densify(t_pts, [r, r * 0.95, r * 0.82], 2)
            sweep(mb, P2, R2, 8, "hat", up0=V((0, 1, 0)), round_ends=1.0)
        # little felt reindeer ear below the antler
        ep, en = head_dir(V((math.sin(sx * 0.95), 0.08, math.cos(sx * 0.95))).normalized(), 0.04)
        rot = frame_rot(en, roll=sx * 0.9)
        ellipsoid(mb, ep + en * 0.012 + V((sx * 0.02, 0, 0)), (0.024, 0.011, 0.05), 10, 6, "hat", rot=rot)
    return finish(mb, "hat_antlers", NECK, C)


# ============================================================== FACIAL HAIR + GLASSES
def stache_lobe(mb, sx, scale=1.0, curl=0.0, mat="hair"):
    pts, hints, radii = [], [], []
    keys = [(0.004, MUST_Z + 0.002, 0.012, 0.016), (0.022, MUST_Z - 0.0, 0.015, 0.021),
            (0.045, MUST_Z - 0.008, 0.014, 0.02), (0.064, MUST_Z - 0.016, 0.011, 0.015),
            (0.075, MUST_Z - 0.016 + curl * 0.5, 0.008, 0.011)]
    for x, z, ra, rb in keys:
        p, n = head_front(sx * x * scale, z, ra * 0.55)
        pts.append(p)
        hints.append(n)
        radii.append((ra, rb))
    P, Rr = densify(pts, radii, 2)
    H = [head_front(p.x, p.z)[1] for p in P]
    sweep(mb, P, Rr, 10, mat, hints=H, round_ends=1.0)


def build_mustache_classic(C):
    mb = MB()
    for sx in (1, -1):
        stache_lobe(mb, sx)
    return finish(mb, "mustache_classic", NECK, C)


def build_mustache_handlebar(C):
    mb = MB()
    half = [(0.0, MUST_Z + 0.002), (0.03, MUST_Z - 0.002), (0.06, MUST_Z - 0.008), (0.09, MUST_Z - 0.008),
            (0.112, MUST_Z + 0.002), (0.12, MUST_Z + 0.018), (0.112, MUST_Z + 0.03), (0.098, MUST_Z + 0.028),
            (0.095, MUST_Z + 0.018)]
    rad = [0.018, 0.017, 0.014, 0.011, 0.0095, 0.0085, 0.0075, 0.0068, 0.006]
    xs = [(-x, z) for x, z in reversed(half[1:])] + half
    rs = list(reversed(rad[1:])) + rad
    pts, rr = [], []
    for (x, z), r in zip(xs, rs):
        p, n = head_front(x, z, r * 0.55)
        pts.append(p)
        rr.append((r * 0.8, r))
    P, Rr = densify(pts, rr, 2)
    H = [head_front(p.x, p.z)[1] for p in P]
    sweep(mb, P, Rr, 8, "hair", hints=H, round_ends=1.0)
    return finish(mb, "mustache_handlebar", NECK, C)


def build_beard_full(C):
    """Fluffy cloud beard framing the mouth (+ a puffy mustache so the look is complete on its own)."""
    mb = MB()
    nphi, rows, PHM = 23, 9, 1.75
    O, I = [], []
    for i in range(rows):
        v = i / (rows - 1)
        orow, irow = [], []
        for k in range(nphi):
            ph = lerp(-PHM, PHM, k / (nphi - 1))
            a = abs(ph) / PHM
            # top edge: under the mouth in front, up to the sideburns at the sides
            zt = smooth_keys([(0.0, -0.188), (0.25, -0.17), (0.45, -0.1), (0.75, -0.02), (1.0, 0.02)], a)
            zb = smooth_keys([(0.0, -0.36), (0.3, -0.33), (0.6, -0.24), (0.85, -0.12), (1.0, -0.05)], a)
            zb += 0.014 * math.cos(ph * 9.0) * (1 - a)  # scalloped cloud edge
            z = lerp(zt, zb, v)
            d = V((math.sin(ph), -math.cos(ph), 0))
            # base point on (or below) the head, pushed out in a fluffy dome
            dd = (d * 0.9 + V((0, 0, z / 0.28))).normalized()
            hp = head_surf(dd)
            if z < -0.27:  # below the head: hang freely in front of the neck
                hp = V((hp.x, hp.y - 0.02, HC + z))
            ramp = min(1.0, v * 3.0)
            ramp = ramp * ramp * (3 - 2 * ramp)
            fl = (0.006 + 0.034 * ramp * (1 - 0.6 * v ** 3)) * (1 - 0.7 * a ** 3)
            fl += 0.005 * math.sin(ph * 7 + v * 5) * ramp
            n = (hp - HEAD_C)
            n = V((n.x, n.y, n.z * 0.3)).normalized()
            orow.append(hp + n * fl)
            irow.append(hp - n * 0.014)
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "hair")
    for sx in (1, -1):
        stache_lobe(mb, sx, scale=1.08, curl=0.01)
    return finish(mb, "beard_full", NECK, C)


def build_glasses(C):
    mb = MB()
    ec, rot, yaw = eye_frame()
    ring_r = 0.083
    inner_pts = {}
    for sx in (1, -1):
        g_yaw = sx * yaw * 0.55
        grot = Matrix.Rotation(g_yaw, 3, "Z")
        eyec = V((sx * ec.x, ec.y, ec.z))
        erot = Matrix.Rotation(sx * yaw, 3, "Z")
        c = eyec + erot @ V((0, -(ES[1] + 0.03), 0))
        u = grot @ V((1, 0, 0))
        w = V((0, 0, 1))
        fwd = grot @ V((0, -1, 0))
        n = 24
        cs = [c + (u * math.cos(TAU * k / n) + w * math.sin(TAU * k / n) * 1.0) * ring_r for k in range(n)]
        outs = [(q - c).normalized() for q in cs]
        ring_tube(mb, cs, outs, [fwd] * n, 0.0105, 0.0085, 8, "dark")
        # no opaque lens (it would hide the eyes in the toon shader): a cartoon glint stroke instead
        g0 = c + fwd * 0.002 + (u * -0.035 + w * 0.045) * 1.0
        g1 = c + fwd * 0.002 + (u * -0.005 + w * 0.06) * 1.0
        g2 = c + fwd * 0.002 + (u * 0.035 + w * 0.042) * 1.0
        sweep(mb, [g0, (g0 + g1) * 0.5 + fwd * 0.001, g1, (g1 + g2) * 0.5 + fwd * 0.001, g2],
              [(0.002, 0.003), (0.002, 0.0048), (0.002, 0.0055), (0.002, 0.0048), (0.002, 0.003)], 6, "shine",
              hints=[fwd] * 5, round_ends=1.0)
        outer = c + u * sx * ring_r
        inner_pts[sx] = c - u * sx * ring_r
        ear, en = head_dir(V((sx, 0.12, -0.04)), -0.002)
        tp = [outer + fwd * 0.004, outer + u * sx * 0.014 + fwd * -0.02, ear + V((0, -0.07, 0.014)) + en * 0.014, ear]
        P, Rr = densify(tp, [0.0065] * len(tp), 2)
        sweep(mb, P, Rr, 6, "dark", up0=V((0, 0, 1)))
    a, b = inner_pts[-1], inner_pts[1]
    mid = (a + b) * 0.5 + V((0, -0.012, 0.012))
    sweep(mb, [a + (mid - a) * -0.05, (a + mid) * 0.5 + V((0, 0, 0.007)), mid, (b + mid) * 0.5 + V((0, 0, 0.007)),
               b + (mid - b) * -0.05], [0.0075] * 5, 6, "dark", up0=V((0, -1, 0)))
    return finish(mb, "glasses", NECK, C)


# ============================================================== BODY-SPACE PARTS
# torso keys: z, rx, ry, cy   (bean: soft belly forward, sloping shoulders)
TORSO_A = [
    (0.452, 0.04, 0.035, 0.0), (0.462, 0.10, 0.08, 0.0), (0.485, 0.138, 0.106, -0.002),
    (0.53, 0.158, 0.122, -0.006), (0.59, 0.164, 0.128, -0.012), (0.65, 0.158, 0.125, -0.011),
    (0.71, 0.148, 0.117, -0.006), (0.77, 0.138, 0.107, -0.002), (0.815, 0.131, 0.098, 0.002),
    (0.85, 0.117, 0.088, 0.003), (0.873, 0.088, 0.07, 0.002), (0.888, 0.05, 0.042, 0.0)]
# preset B: pear - softer, a bit fuller low, narrower sloping shoulders
TORSO_B = [
    (0.452, 0.045, 0.038, 0.0), (0.462, 0.11, 0.085, 0.0), (0.485, 0.148, 0.112, -0.002),
    (0.525, 0.163, 0.124, -0.005), (0.575, 0.162, 0.125, -0.008), (0.635, 0.15, 0.119, -0.008),
    (0.70, 0.136, 0.11, -0.005), (0.76, 0.128, 0.104, -0.002), (0.805, 0.122, 0.097, 0.001),
    (0.843, 0.108, 0.086, 0.003), (0.869, 0.082, 0.068, 0.002), (0.886, 0.046, 0.04, 0.0)]
Z_ST = [0.462, 0.47, 0.485, 0.505, 0.53, 0.56, 0.595, 0.65, 0.71, 0.765, 0.795, 0.815, 0.835,
        0.852, 0.866, 0.877, 0.885]
WAIST_Z = 0.655
BIB_TOP = 0.79


def torso_rings(keys, zs, e, segs, grow=0.0):
    rings = []
    for z in zs:
        rx, ry, cy = catmull(keys, z)
        ring = []
        for j in range(segs):
            sx, sy = se(TAU * j / segs, e)
            ring.append(V((sx * (rx + grow), cy + sy * (ry + grow), z)))
        rings.append(ring)
    return rings


def torso_bvh(keys, zs, e, grow=0.0, bot=0.452, top=0.892):
    tmp = MB()
    loft(tmp, torso_rings(keys, zs, e, 72, grow), "shirt", pole0=V((0, 0, bot)), pole1=V((0, 0, top)))
    return bvh_from_mb(tmp), tmp


def neck_stub(mb):
    capsule(mb, V((0, 0, 0.84)), V((0, 0, 0.95)), 0.052, 0.05, 12, "skin", cap_rings=2)


def collar_ring(mb, z, R, ro, ru, mat, n=16, segs=5):
    cs = [V((R * math.sin(TAU * k / n), -R * math.cos(TAU * k / n) + 0.002, z)) for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, ro, ru, segs, mat)


def torso_map(bvh, dirv=V((0, -1, 0))):
    def f(x, z):
        hit, n = cast_out(bvh, V((x, 0.0, z)), dirv)
        return hit, n
    return f


def overalls_on(mb, bvh, keys):
    front = torso_map(bvh)
    # waistband (pants) hides the shirt/pants seam
    n = 24
    zc = WAIST_Z
    rx, ry, cy = catmull(keys, zc)
    cs, outs = [], []
    for k in range(n):
        a = TAU * k / n
        hit, nn = cast_out(bvh, V((0, cy, zc)), V((math.sin(a), -math.cos(a), 0)))
        cs.append(hit + nn * 0.002)
        outs.append(V((nn.x, nn.y, 0)).normalized())
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.008, 0.014, 5, "pants")
    # bib: soft rounded-corner panel
    zb0, zb1 = WAIST_Z - 0.03, BIB_TOP
    zc = 0.5 * (zb0 + zb1)
    hz = 0.5 * (zb1 - zb0)
    out = []
    for k in range(28):
        a = TAU * k / 28
        sx_, sz_ = se(a, 4.2)
        w = 0.112 if sz_ < 0 else lerp(0.112, 0.098, sz_)
        out.append((sx_ * w, zc + sz_ * hz))
    lens(mb, out, (0, zc), front, 0.009, 0.006, "pants", ts=(0.5, 0.85, 0.96, 1.0), p=6.0, eps=0.0, flat=True)
    # front pocket with a rolled hem
    pz = BIB_TOP - 0.068
    pout = []
    for k in range(22):
        a = TAU * k / 22
        sx_, sz_ = se(a, 3.6)
        pout.append((sx_ * 0.055, pz + sz_ * (0.04 if sz_ < 0 else 0.03)))
    lens(mb, pout, (0, pz), front, 0.0155, 0.002, "pants", ts=(0.5, 0.85, 0.96, 1.0), p=6.0, eps=0.0, flat=True)
    hem = []
    hh = []
    for k in range(7):
        x = lerp(-0.05, 0.05, k / 6)
        p_, n_ = front(x, pz + 0.03)
        hem.append(p_ + n_ * 0.0155)
        hh.append(n_)
    sweep(mb, hem, [(0.004, 0.0055)] * len(hem), 6, "pants", hints=hh, round_ends=1.0)
    # chunky straps over the shoulders to the back of the waistband
    for sx in (1, -1):
        X0 = sx * 0.082
        pts, hints = [], []
        for k in range(12):
            a = math.radians(lerp(40, 205, k / 11))
            d = V((0, -math.cos(a), math.sin(a)))
            hit, nn = cast_out(bvh, V((X0 + sx * 0.012 * math.sin(a * 0.5), 0, 0.705)), d)
            pts.append(hit + nn * 0.011)
            hints.append(nn)
        sweep(mb, pts, [(0.0075, 0.02)] * len(pts), 6, "pants", hints=hints, round_ends=0.6)
        hit, nn = front(X0, BIB_TOP - 0.012)
        ellipsoid(mb, hit + nn * 0.02, (0.02, 0.008, 0.02), 10, 5, "accent", rot=frame_rot(nn))
        # side buttons on the waistband
        hit, nn = cast_out(bvh, V((0, -0.005, WAIST_Z)), V((sx * 0.94, -0.34, 0)))
        ellipsoid(mb, hit + nn * 0.014, (0.012, 0.006, 0.012), 8, 4, "accent", rot=frame_rot(nn))
        # back pocket on the seat
        back = torso_map(bvh, V((0, 1, 0)))
        bpo = []
        for k in range(14):
            a = TAU * k / 14
            px, pz = se(a, 3.4)
            bpo.append((sx * 0.066 + px * 0.042, 0.575 + pz * (0.036 if pz < 0 else 0.03)))
        lens(mb, bpo, (sx * 0.066, 0.575), back, 0.007, 0.003, "pants", ts=(0.55, 0.9, 1.0), p=6.0, eps=0.0,
             flat=True)


def build_torso_overalls(name, keys, e, C):
    mb = MB()
    loft(mb, torso_rings(keys, Z_ST, e, 28), lambda c: "pants" if c.z < WAIST_Z else "shirt",
         pole0=V((0, 0, 0.452)), pole1=V((0, 0, 0.892)))
    bvh, tmp = torso_bvh(keys, Z_ST, e)
    neck_stub(mb)
    collar_ring(mb, 0.874, 0.06, 0.012, 0.011, "shirt")
    overalls_on(mb, bvh, keys)
    tmp.bm.free()
    return finish(mb, name, PELVIS, C)


def build_torso_sweater(C):
    mb = MB()
    keys, e = TORSO_A, 2.2
    zp = [0.462, 0.47, 0.485, 0.505, 0.53, 0.56, 0.59, 0.62]
    loft(mb, torso_rings(keys, zp, e, 28), "pants", pole0=V((0, 0, 0.452)), pole1=V((0, 0, 0.66)))
    G = 0.014
    zs = [0.585, 0.6, 0.625, 0.655, 0.69, 0.725, 0.76, 0.79, 0.815, 0.838, 0.856, 0.87, 0.881, 0.888]
    loft(mb, torso_rings(keys, zs, e, 30, G), "shirt", pole0=V((0, 0, 0.578)), pole1=V((0, 0, 0.9)))
    # ribbed hem roll
    n = 26
    hr = torso_rings(keys, [0.592], e, n, G + 0.003)[0]
    outs = [V((p.x, p.y, 0)).normalized() for p in hr]
    ring_tube(mb, hr, outs, [V((0, 0, 1))] * n, 0.012, 0.017, 5, "shirt")
    neck_stub(mb)
    collar_ring(mb, 0.878, 0.066, 0.021, 0.02, "shirt", n=18, segs=6)
    bvh, tmp = torso_bvh(keys, zs, e, G, bot=0.578, top=0.9)
    # festive band (white) with a red zig-zag and white snow dots
    K = 48
    for (z0, z1, mat) in ((0.712, 0.768, "white"),):
        O, I = [], []
        for k in range(K + 1):
            a = TAU * k / K
            orow, irow = [], []
            for z in (z0, z0 + 0.008, z1 - 0.008, z1):
                hit, nn = cast_out(bvh, V((0, 0, z)), V((math.cos(a), math.sin(a), 0)))
                edge = z in (z0, z1)
                irow.append(hit - nn * 0.002)
                orow.append(hit + nn * (0.0015 if edge else 0.0045))
            O.append(orow)
            I.append(irow)
        shell_patch(mb, O, I, mat)
    O, I = [], []
    for k in range(K + 1):
        a = TAU * k / K
        t = (a / TAU * 12) % 1.0
        tri = 1 - 4 * abs(t - 0.5)
        zc = 0.74 + 0.014 * tri
        orow, irow = [], []
        for dz in (-0.0055, 0.0055):
            hit, nn = cast_out(bvh, V((0, 0, zc + dz)), V((math.cos(a), math.sin(a), 0)))
            irow.append(hit + nn * 0.002)
            orow.append(hit + nn * 0.0072)
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "red")
    for row, z in enumerate((0.672, 0.81)):
        for k in range(11):
            a = TAU * (k + 0.5 * row) / 11
            hit, nn = cast_out(bvh, V((0, 0, z)), V((math.cos(a), math.sin(a), 0)))
            ellipsoid(mb, hit + nn * 0.002, (0.011, 0.0055, 0.011), 6, 4, "white", rot=frame_rot(nn))
    tmp.bm.free()
    return finish(mb, "torso_sweater", PELVIS, C)


def build_scarf(C):
    mb = MB()
    n = 30
    Rx, Ry, zc, cy = 0.098, 0.09, 0.872, 0.003
    cs, outs = [], []
    for k in range(n):
        ph = TAU * k / n
        cs.append(V((Rx * math.sin(ph), cy - Ry * math.cos(ph), zc - 0.01 * math.cos(ph))))
        outs.append(V((math.sin(ph) / Rx, -math.cos(ph) / Ry, 0)).normalized())

    def stripe(c):
        ph = math.atan2(c.x, -(c.y - cy)) % TAU
        return "accent2" if (ph / TAU * 8) % 1.0 < 0.32 else "accent"
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.034, 0.032, 10, stripe)
    pts = [V((0.045, -0.095, 0.866)), V((0.06, -0.128, 0.838)), V((0.068, -0.148, 0.79)),
           V((0.072, -0.152, 0.74)), V((0.078, -0.15, 0.695))]
    P, Rr = densify(pts, [(0.012, 0.032)] * 4 + [(0.012, 0.034)], 3)

    def stripe2(c):
        return "accent2" if int((0.88 - c.z) / 0.034) % 2 == 1 else "accent"
    sweep(mb, P, Rr, 8, stripe2, hints=[V((0, -1, 0))] * len(P), round_ends=0.3)
    # little fringe at the end
    for k in range(4):
        x = lerp(-0.022, 0.022, k / 3)
        q = P[-1] + V((x, 0, -0.008))
        capsule(mb, q, q + V((0, -0.004, -0.028)), 0.005, 0.004, 5, "accent", cap_rings=2)
    return finish(mb, "scarf", PELVIS, C)


ARM_R0, ARM_R1, ARM_R2 = 0.027, 0.026, 0.023


def build_upper_arm(C):
    mb = MB()
    capsule(mb, SHOULDER, ELBOW, ARM_R0, ARM_R1, 10, "skin", cap_rings=2, cap_rings1=4, mid=2)
    # puffy T-shirt sleeve with a rolled cuff
    prof = [(-0.054, 0.0), (-0.05, 0.022), (-0.04, 0.036), (-0.024, 0.047), (-0.004, 0.053), (0.02, 0.055),
            (0.045, 0.053), (0.064, 0.05), (0.072, 0.048), (0.074, 0.043), (0.07, 0.038), (0.04, 0.034), (0.0, 0.0)]
    lathe(mb, SHOULDER, V((0, 0, -1)), prof, 12, "shirt", sx=1.0, sy=0.92)
    n = 12
    c0 = SHOULDER + V((0, 0, -0.07))
    cs = [c0 + V((0.046 * math.sin(TAU * k / n), -0.046 * 0.92 * math.cos(TAU * k / n), 0)) for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.0085, 0.0095, 5, "shirt")
    return finish(mb, "upper_arm", SHOULDER, C)


def build_lower_arm(C):
    mb = MB()
    capsule(mb, ELBOW, WRIST, ARM_R1, ARM_R2, 10, "skin", cap_rings=3, mid=2)
    return finish(mb, "lower_arm", ELBOW, C)


def build_hand(C):
    """Small mitten: soft paddle + a distinct thumb pointing forward."""
    mb = MB()
    c = WRIST + V((0, 0.002, -0.046))
    rings = []
    segs = 14
    for zr, rx, ry in ((0.034, 0.016, 0.02), (0.026, 0.022, 0.03), (0.012, 0.025, 0.036), (-0.006, 0.026, 0.039),
                       (-0.022, 0.025, 0.038), (-0.034, 0.021, 0.033), (-0.043, 0.014, 0.023)):
        ring = []
        for j in range(segs):
            sx, sy = se(TAU * j / segs, 2.5)
            ring.append(c + V((sx * rx, sy * ry, zr)))
        rings.append(ring)
    loft(mb, rings, "skin", pole0=c + V((0, 0, 0.04)), pole1=c + V((0, 0, -0.049)))
    t0 = WRIST + V((0.0, -0.022, -0.03))
    t1 = WRIST + V((0.0, -0.05, -0.052))
    capsule(mb, t0, t1, 0.0135, 0.0125, 10, "skin", cap_rings=3)
    return finish(mb, "hand", WRIST, C)


LEG_R0, LEG_R1, LEG_R2 = 0.046, 0.041, 0.038


def build_upper_leg(C):
    mb = MB()
    capsule(mb, HIP, KNEE, LEG_R0, LEG_R1, 12, "pants", cap_rings=3, mid=2)
    return finish(mb, "upper_leg", HIP, C)


def build_lower_leg(C):
    mb = MB()
    capsule(mb, KNEE, ANKLE + V((0, 0, 0.01)), LEG_R1, LEG_R2, 12, "pants", cap_rings=3, mid=2)
    n = 16
    c0 = ANKLE + V((0, 0, 0.042))
    cs = [c0 + V((0.045 * math.sin(TAU * k / n), -0.045 * math.cos(TAU * k / n), 0)) for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.013, 0.019, 7, "pants")
    return finish(mb, "lower_leg", KNEE, C)


# shoe stations: s (heel->toe), half width, top z (rel. ankle)
SHOE_ST = [(0.0, 0.043, -0.03), (0.07, 0.053, 0.01), (0.2, 0.059, 0.018), (0.36, 0.063, 0.003),
           (0.52, 0.067, -0.014), (0.68, 0.069, -0.026), (0.82, 0.067, -0.034), (0.93, 0.057, -0.04),
           (1.0, 0.038, -0.045)]
Y_HEEL, Y_TOE = 0.07, -0.17
SOLE_TOP = -0.076
GROUND = -ANKLE.z


def build_shoe(C):
    A = ANKLE
    mb = MB()
    rings = []
    for s, w, zt in SHOE_ST:
        y = lerp(Y_HEEL, Y_TOE, s)
        zc, hz = (SOLE_TOP + zt) / 2, (zt - SOLE_TOP) / 2
        ring = []
        for j in range(16):
            cx, cz = se(TAU * j / 16, 2.8)
            ring.append(A + V((cx * w, y, zc + cz * hz)))
        rings.append(ring)
    loft(mb, rings, "shoes", pole0=A + V((0, Y_HEEL + 0.01, -0.048)), pole1=A + V((0, Y_TOE - 0.01, -0.066)))
    # thick, soft gum sole (accent = cream in game: reads against white shoes and snow)
    rings = []
    for s, w, zt in SHOE_ST[::2]:
        y = lerp(Y_HEEL + 0.012, Y_TOE - 0.014, s)
        ring = []
        for j in range(10):
            cx, cz = se(TAU * j / 10, 3.2)
            ring.append(A + V((cx * (w + 0.009), y, GROUND + 0.019 + cz * 0.019)))
        rings.append(ring)
    loft(mb, rings, "accent", pole0=A + V((0, Y_HEEL + 0.022, GROUND + 0.019)),
         pole1=A + V((0, Y_TOE - 0.024, GROUND + 0.019)))
    # rubber toe cap
    ellipsoid(mb, A + V((0, Y_TOE + 0.036, -0.059)), (0.06, 0.045, 0.029), 10, 6, "white")
    # padded collar
    n = 14
    c0 = A + V((0, 0.012, 0.006))
    cs = [c0 + V((0.047 * math.sin(TAU * k / n), -0.05 * math.cos(TAU * k / n), -0.012 * math.cos(TAU * k / n)))
          for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.012, 0.013, 5, "shoes")
    # chunky laces
    for y in (-0.035, -0.07):
        s = (Y_HEEL - y) / (Y_HEEL - Y_TOE)
        zt = catmull([(k[0], k[2]) for k in SHOE_ST], s)[0]
        capsule(mb, A + V((-0.028, y, zt + 0.0)), A + V((0.028, y, zt + 0.0)), 0.0085, 0.0085, 6, "white",
                cap_rings=2)
    return finish(mb, "shoe", A, C)


# ============================================================== build all
def new_coll(name, parent=None):
    c = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(c)
    return c


def build_all():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_materials()
    parts_c = new_coll("Parts (exported, at origin)")
    P = {}
    piv = {}

    def add(obj, pivot):
        P[obj.name] = obj
        piv[obj.name] = V(pivot)
        log("built", obj.name, tri_count(obj), "tris")

    add(build_head(parts_c), NECK)
    eye, eye_c, eye_yaw = build_eye(parts_c)
    add(eye, eye_c)
    brow, brow_c = build_brow(parts_c)
    add(brow, brow_c)
    bl, bl_c = build_blush(parts_c)
    add(bl, bl_c)
    for k in ("smile", "open", "flat", "grin"):
        add(build_mouth(k, parts_c), mouth_center())
    for fn in (build_hair_spiky, build_hair_short, build_hair_long, build_hair_ponytail, build_hair_bun,
               build_hair_curly, build_hair_mohawk,
               build_hat_cap, build_hat_cowboy, build_hat_beanie, build_hat_santa, build_hat_elf, build_hat_antlers,
               build_mustache_classic, build_mustache_handlebar, build_beard_full, build_glasses):
        add(fn(parts_c), NECK)
    pom, tip = build_hat_santa_pompom(parts_c)
    add(pom, tip)
    add(build_torso_overalls("torso_tee_overalls", TORSO_A, 2.2, parts_c), PELVIS)
    add(build_torso_overalls("torso_b_tee_overalls", TORSO_B, 2.0, parts_c), PELVIS)
    add(build_torso_sweater(parts_c), PELVIS)
    add(build_scarf(parts_c), PELVIS)
    add(build_upper_arm(parts_c), SHOULDER)
    add(build_lower_arm(parts_c), ELBOW)
    add(build_hand(parts_c), WRIST)
    add(build_upper_leg(parts_c), HIP)
    add(build_lower_leg(parts_c), KNEE)
    add(build_shoe(parts_c), ANKLE)
    return parts_c, P, piv, eye_yaw


# ============================================================== export + sockets
def g(v):
    """Blender (x, y, z) -> Godot (x, y_up, z) = (x, z, -y)."""
    return [round(v.x, 4) + 0.0, round(v.z, 4) + 0.0, round(-v.y, 4) + 0.0]


def export_parts(P):
    os.makedirs(OUT_GLB, exist_ok=True)
    for name, obj in P.items():
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        path = os.path.join(OUT_GLB, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                                  export_yup=True, export_normals=True, export_texcoords=False,
                                  export_materials="EXPORT", export_cameras=False, export_lights=False,
                                  export_extras=False, export_animations=False, export_skins=False,
                                  export_morph=False, export_attributes=False)
    log("exported", len(P), "GLBs")


DEFAULT_SET = ["head", "eye", "eye", "brow", "brow", "blush", "blush", "mouth_smile", "hair_spiky", "hat_cap",
               "torso_tee_overalls", "upper_arm", "upper_arm", "lower_arm", "lower_arm", "hand", "hand",
               "upper_leg", "upper_leg", "lower_leg", "lower_leg", "shoe", "shoe"]


def write_sockets(P, piv, eye_yaw):
    rel = lambda p: g(p - NECK)  # noqa: E731
    vis = eye_rim_s(*eye_frame()[:2], math.pi / 2)
    S = {
        "_about": "Big Head Ranch character sockets (v2 parts). Godot axes (Y up). Character faces +Z, its LEFT is +X. "
                  "Body positions are in character space (feet at y=0). *_in_head = offset from the neck joint "
                  "(= head node origin). Limb offsets are child joint relative to parent joint in rest pose.",
        "version": 2,
        "pelvis": g(PELVIS), "neck": g(NECK),
        "shoulder_l": g(SHOULDER), "shoulder_r": g(mirror_x(SHOULDER)),
        "hip_l": g(HIP), "hip_r": g(mirror_x(HIP)),
        "elbow_offset": g(ELBOW - SHOULDER), "wrist_offset": g(WRIST - ELBOW),
        "knee_offset": g(KNEE - HIP), "ankle_offset": g(ANKLE - KNEE),
        "elbow_l": g(ELBOW), "wrist_l": g(WRIST), "knee_l": g(KNEE), "ankle_l": g(ANKLE),
        "head_center_in_head": rel(HEAD_C),
        "head_radius": 0.29,
        "head_radii_xyz": [HEAD_R.x, HEAD_R.z, HEAD_R.y],
        "eye_l_in_head": rel(piv["eye"]), "eye_r_in_head": rel(mirror_x(piv["eye"])),
        "brow_l_in_head": rel(piv["brow"]), "brow_r_in_head": rel(mirror_x(piv["brow"])),
        "blush_l_in_head": rel(piv["blush"]), "blush_r_in_head": rel(mirror_x(piv["blush"])),
        "mouth_in_head": rel(piv["mouth_smile"]),
        "pompom_in_head": rel(piv["hat_santa_pompom"]),
        "eye_radius": round(ES[2], 4),
        "eye_visible_half_height": round(ES[2] * vis, 4),
        "eye_yaw_deg_baked": round(math.degrees(eye_yaw), 2),
        "mirroring": "eye.glb, brow.glb and blush.glb are the character's LEFT (+X) side with their outward yaw baked "
                     "in. Right side = same mesh at the *_r position with scale.x = -1. Blink = scale eye on its local Y.",
        "attach": {
            "pelvis (torso space)": ["torso_tee_overalls", "torso_b_tee_overalls", "torso_sweater", "scarf"],
            "neck (head space, identity transform)": ["head", "hair_*", "hat_*", "mustache_*", "beard_full", "glasses"],
            "own pivot in head space": {"eye": "eye_l/r_in_head", "brow": "brow_l/r_in_head",
                                        "blush": "blush_l/r_in_head", "mouth_*": "mouth_in_head",
                                        "hat_santa_pompom": "pompom_in_head"},
            "shoulder_l/r": "upper_arm", "elbow (shoulder + elbow_offset)": "lower_arm",
            "wrist (elbow + wrist_offset)": "hand", "hip_l/r": "upper_leg", "knee (hip + knee_offset)": "lower_leg",
            "ankle (knee + ankle_offset)": "shoe"},
        "collision_hints": {
            "_note": "Suggested ragdoll shapes, local to each part's origin (Godot axes). Capsule height = total incl. caps.",
            "torso": {"shape": "capsule", "radius": 0.15, "height": 0.43, "center": [0, 0.15, 0]},
            "head": {"shape": "sphere", "radius": 0.29, "center": g(HEAD_C - NECK)},
            "upper_arm": {"shape": "capsule", "radius": 0.04, "height": 0.27, "center": [0, -0.095, 0]},
            "lower_arm": {"shape": "capsule", "radius": 0.03, "height": 0.25, "center": [0, -0.095, 0]},
            "hand": {"shape": "sphere", "radius": 0.045, "center": [0, -0.045, 0.006]},
            "upper_leg": {"shape": "capsule", "radius": 0.046, "height": 0.30, "center": [0, -0.105, 0]},
            "lower_leg": {"shape": "capsule", "radius": 0.044, "height": 0.29, "center": [0, -0.1, 0]},
            "shoe": {"shape": "box", "size": [0.14, 0.11, 0.26], "center": [0, -0.055, 0.05]}},
        "idle_pose_tip": "Arms hang from the shoulders; keep the idle outward shoulder roll (~0.12 rad about the forward "
                         "axis) so the noodle arms clear the belly. Elbows bend forward (rotation.x < 0).",
        "material_default_colors_srgb": PALETTE,
        "triangles": {name: tri_count(o) for name, o in sorted(P.items())},
    }
    S["triangles_default_character_total"] = sum(tri_count(P[n]) for n in DEFAULT_SET)
    S["triangles_head_assembly_default"] = sum(tri_count(P[n]) for n in DEFAULT_SET[:10])
    with open(os.path.join(OUT_GLB, "sockets.json"), "w") as f:
        json.dump(S, f, indent=2)
    log("sockets.json written; default total tris", S["triangles_default_character_total"])
    return S


# ============================================================== assembly (rig hierarchy like Godot)
IDLE = {"shoulder_l": (0, -7, 0), "shoulder_r": (0, 7, 0), "elbow_l": (-9, 0, 0), "elbow_r": (-9, 0, 0)}


def assemble_rig(P, piv, coll, offset, outfit, tag, pose=None, yaw=0.0):
    pose = dict(IDLE if pose is None else pose)
    objs = []
    root = bpy.data.objects.new("rig_" + tag, None)
    root.location = offset
    root.rotation_euler = (0, 0, math.radians(yaw))
    coll.objects.link(root)
    body_b = outfit.get("body", 0) == 1

    def node(name, parent, parent_pivot, pivot, key=None, mirror=False, suffix=""):
        o = bpy.data.objects.new(name + "." + tag + suffix, P[name].data)
        coll.objects.link(o)
        o.parent = parent
        o.location = pivot - parent_pivot
        if mirror:
            o.scale = (-1, 1, 1)
        if key and key in pose:
            o.rotation_euler = [math.radians(a) for a in pose[key]]
        objs.append(o)
        return o
    torso_name = outfit.get("torso") or ("torso_b_tee_overalls" if body_b else "torso_tee_overalls")
    torso = node(torso_name, root, V(), PELVIS, "pelvis")
    head = node("head", torso, PELVIS, NECK, "neck")
    node("eye", head, NECK, piv["eye"], suffix="_l")
    node("eye", head, NECK, mirror_x(piv["eye"]), mirror=True, suffix="_r")
    node("brow", head, NECK, piv["brow"] + V((0, 0, outfit.get("brow_up", 0.0))), suffix="_l")
    node("brow", head, NECK, mirror_x(piv["brow"]) + V((0, 0, outfit.get("brow_up", 0.0))), mirror=True, suffix="_r")
    if outfit.get("blush", True):
        node("blush", head, NECK, piv["blush"], suffix="_l")
        node("blush", head, NECK, mirror_x(piv["blush"]), mirror=True, suffix="_r")
    node(outfit.get("mouth", "mouth_smile"), head, NECK, piv["mouth_smile"])
    for n in outfit.get("head_items", []):
        node(n, head, NECK, piv[n])
    for n in outfit.get("body_items", []):
        node(n, torso, PELVIS, PELVIS)
    for sx, s in ((1, "_l"), (-1, "_r")):
        m = lambda v: V((v.x * sx, v.y, v.z))  # noqa: E731
        sh = m(SHOULDER)
        if body_b:
            sh = V((sh.x * 0.92, sh.y, sh.z))
        ua = node("upper_arm", torso, PELVIS, sh, "shoulder" + s, suffix=s)
        la = node("lower_arm", ua, SHOULDER, ELBOW, "elbow" + s, suffix=s)
        node("hand", la, ELBOW, WRIST, "wrist" + s, suffix=s)
        ul = node("upper_leg", torso, PELVIS, m(HIP), "hip" + s, suffix=s)
        ll = node("lower_leg", ul, HIP, KNEE, "knee" + s, suffix=s)
        node("shoe", ll, KNEE, ANKLE, "ankle" + s, suffix=s)
    return root, objs


TEST_POSE = {
    "neck": (8, 10, -12),
    "shoulder_l": (-30, -60, 0), "elbow_l": (-95, 0, 0), "wrist_l": (-20, 0, 0),
    "shoulder_r": (-60, 25, 0), "elbow_r": (-60, 0, 0), "wrist_r": (25, 0, 0),
    "hip_l": (-55, 0, -8), "knee_l": (80, 0, 0), "ankle_l": (-25, 0, 0),
    "hip_r": (20, 0, 6), "knee_r": (35, 0, 0), "ankle_r": (15, 0, 0),
}


# ============================================================== toon preview look
_TOON = {}


def toon_material(base, hexcol=None):
    key = (base.name, hexcol)
    if key in _TOON:
        return _TOON[key]
    nm = base.name
    if hexcol is None:
        hexcol = PALETTE.get(nm.split("_")[-1], "#FFFFFF") if nm not in PALETTE else PALETTE[nm]
    col = hex_lin(hexcol)
    if nm in ("glass",):
        m = base.copy()
        bs = m.node_tree.nodes["Principled BSDF"]
        bs.inputs["Base Color"].default_value = (*col, 1)
        _TOON[key] = m
        return m
    m = bpy.data.materials.new("toon_%s_%s" % (nm, hexcol))
    m.use_backface_culling = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if nm == "shine":
        em.inputs["Color"].default_value = (1, 1, 1, 1)
        em.inputs["Strength"].default_value = 1.0
        _TOON[key] = m
        return m
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1, 1, 1, 1)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    nt.links.new(diff.outputs[0], s2r.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    cr = ramp.color_ramp
    cr.interpolation = "EASE"
    stops = [(0.0, (0.52, 0.56, 0.74)), (0.16, (0.64, 0.66, 0.78)), (0.34, (0.9, 0.88, 0.88)),
             (0.62, (1.04, 1.0, 0.95))]
    cr.elements[0].position = stops[0][0]
    cr.elements[0].color = (*stops[0][1], 1)
    cr.elements[1].position = stops[-1][0]
    cr.elements[1].color = (*stops[-1][1], 1)
    for pos, c in stops[1:-1]:
        e = cr.elements.new(pos)
        e.color = (*c, 1)
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    nt.links.new(ramp.outputs["Color"], mul.inputs[0])
    mul.inputs[1].default_value = col
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.22
    rimc = nt.nodes.new("ShaderNodeVectorMath")
    rimc.operation = "SCALE"
    nt.links.new(lw.outputs["Facing"], rimc.inputs["Scale"])
    rimc.inputs[0].default_value = tuple(0.10 + 0.14 * c for c in col)
    add = nt.nodes.new("ShaderNodeVectorMath")
    add.operation = "ADD"
    nt.links.new(mul.outputs[0], add.inputs[0])
    nt.links.new(rimc.outputs[0], add.inputs[1])
    nt.links.new(add.outputs[0], em.inputs["Color"])
    _TOON[key] = m
    return m


def toonify(objs, colors=None):
    colors = colors or {}
    for o in objs:
        for slot in o.material_slots:
            b = slot.material
            if b is None:
                continue
            nm = b.name
            slot.link = "OBJECT"
            slot.material = toon_material(MATS.get(nm, b), colors.get(nm, PALETTE.get(nm)))


# ============================================================== stage + rendering
def look_at(obj, target):
    d = V(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


BG = "#F6E3D3"
FLOOR = "#F3E9DA"


def setup_stage():
    sc = bpy.context.scene
    stage = new_coll("Stage")
    sc.render.engine = "BLENDER_EEVEE"
    try:
        sc.eevee.taa_render_samples = 24 if FAST else 64
    except Exception:
        pass
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("pastel")
    sc.world = world
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    lp = nt.nodes.new("ShaderNodeLightPath")
    bg2 = nt.nodes.new("ShaderNodeBackground")
    mix = nt.nodes.new("ShaderNodeMixShader")
    out = nt.nodes.get("World Output")
    bg.inputs[0].default_value = (*hex_lin("#E8EEF8"), 1)
    bg.inputs[1].default_value = 0.22
    bg2.inputs[0].default_value = (*hex_lin(BG), 1)
    bg2.inputs[1].default_value = 1.0
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(bg.outputs[0], mix.inputs[1])
    nt.links.new(bg2.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    # cyclorama floor -> soft wall
    verts, faces = [], []
    prof = [(-8.0, 0.0), (1.2, 0.0), (1.9, 0.12), (2.4, 0.5), (2.7, 1.1), (2.8, 2.0), (2.8, 9.0)]
    xs = (-12, 12)
    for (y, z) in prof:
        for x in xs:
            verts.append((x, y, z))
    for i in range(len(prof) - 1):
        a = i * 2
        faces.append((a, a + 1, a + 3, a + 2))
    me = bpy.data.meshes.new("cyc")
    me.from_pydata(verts, [], faces)
    for p in me.polygons:
        p.use_smooth = True
    gm = bpy.data.materials.new("preview_floor")
    gnt = gm.node_tree
    for nd in list(gnt.nodes):
        gnt.nodes.remove(nd)
    o = gnt.nodes.new("ShaderNodeOutputMaterial")
    e = gnt.nodes.new("ShaderNodeEmission")
    d = gnt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = gnt.nodes.new("ShaderNodeShaderToRGB")
    rp = gnt.nodes.new("ShaderNodeValToRGB")
    rp.color_ramp.interpolation = "EASE"
    rp.color_ramp.elements[0].position = 0.0
    rp.color_ramp.elements[0].color = (*[c * 0.8 for c in hex_lin("#E6D3DA")], 1)
    rp.color_ramp.elements[1].position = 0.45
    rp.color_ramp.elements[1].color = (*hex_lin(FLOOR), 1)
    gnt.links.new(d.outputs[0], s2r.inputs[0])
    gnt.links.new(s2r.outputs[0], rp.inputs[0])
    gnt.links.new(rp.outputs[0], e.inputs[0])
    gnt.links.new(e.outputs[0], o.inputs[0])
    me.materials.append(gm)
    ground = bpy.data.objects.new("cyc", me)
    stage.objects.link(ground)
    sd = bpy.data.lights.new("sun", "SUN")
    sd.energy = 3.2
    sd.angle = math.radians(8)
    sd.color = hex_lin("#FFF6EA")
    sun = bpy.data.objects.new("sun", sd)
    sun.rotation_euler = (math.radians(48), 0, math.radians(-28))
    stage.objects.link(sun)
    fd = bpy.data.lights.new("fill", "SUN")
    fd.energy = 0.35
    fd.angle = math.radians(30)
    fd.color = hex_lin("#DCE6FF")
    fill = bpy.data.objects.new("fill", fd)
    fill.rotation_euler = (math.radians(70), 0, math.radians(120))
    stage.objects.link(fill)
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    stage.objects.link(cam)
    sc.camera = cam
    return stage, ground, cam


def render(cam, loc, target, path, res=(900, 1200), lens_=70, ortho=None):
    sc = bpy.context.scene
    cam.location = loc
    look_at(cam, target)
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens_
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 50 if FAST else 100
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    log("rendered", os.path.basename(path))


def label(coll, text, loc, size=0.07):
    td = bpy.data.curves.new("label", "FONT")
    td.body = text
    td.size = size
    td.align_x = "CENTER"
    td.materials.append(toon_material(MATS["dark"], "#5A4A55"))
    to = bpy.data.objects.new("label_" + text, td)
    to.location = loc
    to.rotation_euler = (math.radians(90), 0, 0)
    coll.objects.link(to)
    return to


def head_only(P, piv, coll, loc, items, mouth="mouth_smile", tag="h", yaw=22, colors=None, blush=True,
              eyes=True):
    root = bpy.data.objects.new("head_" + tag, None)
    root.location = loc
    root.rotation_euler = (0, 0, math.radians(yaw))
    coll.objects.link(root)
    objs = []

    def add(n, pv, mirror=False, s=""):
        o = bpy.data.objects.new(n + "." + tag + s, P[n].data)
        o.location = pv - NECK
        if mirror:
            o.scale = (-1, 1, 1)
        o.parent = root
        coll.objects.link(o)
        objs.append(o)
    add("head", NECK)
    if eyes:
        add("eye", piv["eye"], s="_l")
        add("eye", mirror_x(piv["eye"]), True, "_r")
    add("brow", piv["brow"], s="_l")
    add("brow", mirror_x(piv["brow"]), True, "_r")
    if blush:
        add("blush", piv["blush"], s="_l")
        add("blush", mirror_x(piv["blush"]), True, "_r")
    if mouth:
        add(mouth, piv["mouth_smile"])
    for n in items:
        add(n, piv[n])
    toonify(objs, colors)
    return objs


OUTFITS = [
    # (tag, outfit, colours)
    ("default", {"head_items": ["hair_spiky", "hat_cap"]}, {}),
    ("rancher", {"body": 1, "head_items": ["hair_ponytail", "hat_cowboy"], "mouth": "mouth_grin"},
     {"shirt": "#F1C40F", "pants": "#2E8B57", "hat": "#A0632F", "hair": "#C94A2A", "skin": "#E3A979",
      "shoes": "#8E44AD", "iris": "#2E7D32"}),
    ("santa", {"torso": "torso_sweater", "head_items": ["hair_short", "hat_santa", "hat_santa_pompom", "beard_full",
                                                        "glasses"], "mouth": "mouth_open", "brow_up": 0.01},
     {"shirt": "#2E8B57", "hair": "#F4F4F4", "pants": "#6D4C41", "shoes": "#34495E", "skin": "#F6C9A2"}),
    ("elf", {"body": 1, "torso": "torso_sweater", "head_items": ["hair_curly", "hat_elf"], "mouth": "mouth_grin"},
     {"shirt": "#C0392B", "hat": "#2E8B57", "hair": "#2B2016", "skin": "#9A6239", "pants": "#34495E",
      "shoes": "#2E8B57", "iris": "#3B2A1A"}),
    ("reindeer", {"head_items": ["hair_mohawk", "hat_antlers"], "body_items": ["scarf"], "mouth": "mouth_smile"},
     {"shirt": "#16A085", "pants": "#6D4C41", "hat": "#A0632F", "hair": "#E35D9A", "shoes": "#F1C40F",
      "skin": "#FFE0C4"}),
    ("cozy", {"body": 1, "head_items": ["hair_short", "hat_beanie", "mustache_handlebar"],
              "body_items": ["scarf"], "mouth": "mouth_flat"},
     {"shirt": "#E84393", "pants": "#34495E", "hat": "#3D6FB6", "hair": "#D9A54A", "skin": "#C68456",
      "shoes": "#E67E22", "iris": "#3B2A1A"}),
]


def main():
    parts_c, P, piv, eye_yaw = build_all()
    if DO_EXPORT:
        export_parts(P)
    S = write_sockets(P, piv, eye_yaw) if DO_EXPORT else None
    log("DEFAULT TOTAL TRIS", sum(tri_count(P[n]) for n in DEFAULT_SET))
    parts_c.hide_render = True
    parts_c.hide_viewport = True
    if not DO_RENDER:
        os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
        return
    stage, ground, cam = setup_stage()
    want = lambda k: (not ONLY_RENDER) or k in ONLY_RENDER  # noqa: E731
    colls = {}

    def mk(name):
        c = new_coll(name)
        colls[name] = c
        return c

    def show(*names):
        for n, c in colls.items():
            c.hide_render = n not in names
    # hero default + lineup
    hero_cols = {"shirt": "#F2B83B", "pants": "#3D6FB6", "hat": "#C0392B", "shoes": "#ECF0F1"}
    hc = mk("hero")
    _, objs = assemble_rig(P, piv, hc, V((0, 0, 0)), OUTFITS[0][1], "hero")
    toonify(objs, hero_cols)
    lc = mk("lineup")
    sp = 0.72
    for i, (tag, outfit, cols) in enumerate(OUTFITS):
        x = (i - (len(OUTFITS) - 1) / 2) * sp
        _, objs = assemble_rig(P, piv, lc, V((x, 0.25 * abs(i - 2.5), 0)), outfit, "L" + tag, yaw=-6 * (i - 2.5))
        toonify(objs, cols)
    bc = mk("presetB")
    _, objs = assemble_rig(P, piv, bc, V((0, 0, 0)), OUTFITS[1][1], "B")
    toonify(objs, OUTFITS[1][2])
    pc = mk("pose")
    _, objs = assemble_rig(P, piv, pc, V((0, 0, 0)), OUTFITS[0][1], "pose", pose=TEST_POSE)
    toonify(objs, hero_cols)
    # contact sheets (heads)
    sh = mk("sheet_hair")
    hair_combos = [("spiky", ["hair_spiky"]), ("short", ["hair_short"]), ("long", ["hair_long"]),
                   ("ponytail", ["hair_ponytail"]), ("bun", ["hair_bun"]), ("curly", ["hair_curly"]),
                   ("mohawk", ["hair_mohawk"]), ("cap + spiky", ["hair_spiky", "hat_cap"]),
                   ("cowboy + long", ["hair_long", "hat_cowboy"]), ("beanie + ponytail", ["hair_ponytail", "hat_beanie"]),
                   ("santa + short", ["hair_short", "hat_santa", "hat_santa_pompom"]),
                   ("elf + curly", ["hair_curly", "hat_elf"]), ("antlers + mohawk", ["hair_mohawk", "hat_antlers"]),
                   ("antlers + long", ["hair_long", "hat_antlers"]), ("cap + curly", ["hair_curly", "hat_cap"]),
                   ("beanie + short", ["hair_short", "hat_beanie"])]
    cols4 = 4
    hair_cols = [{"hair": h} for h in ("#5A3A22", "#D9A54A", "#2B2016", "#C94A2A", "#A0632F", "#2B2016",
                                       "#E35D9A", "#5A3A22", "#F1D98A", "#3B5BD6", "#9B9B9B", "#C94A2A",
                                       "#5A3A22", "#D9A54A", "#2B2016", "#A0632F")]
    hat_cols = ["#C0392B", "#16A085", "#8E44AD", "#3D6FB6", "#C0392B", "#2E8B57", "#A0632F", "#A0632F",
                "#3D6FB6", "#E67E22"]
    for i, (lab, items) in enumerate(hair_combos):
        x = (i % cols4 - (cols4 - 1) / 2) * 0.95
        z = (1.5 - i // cols4) * 1.0 + 1.6
        cc = dict(hair_cols[i])
        cc["hat"] = hat_cols[i % len(hat_cols)]
        head_only(P, piv, sh, V((x, 0, z)) - V((0, 0, 0.3)), items, tag="sh%02d" % i, colors=cc)
        label(sh, lab, (x, -0.45, z - 0.42))
    # hat compatibility (what the game produces for every hair under every hat; bun/mohawk swap to short)
    sc_ = mk("sheet_combo")
    hats = ["hat_cap", "hat_cowboy", "hat_beanie", "hat_santa", "hat_elf", "hat_antlers"]
    hairs = ["hair_spiky", "hair_short", "hair_long", "hair_ponytail", "hair_curly", "hair_mohawk"]
    for r_, hat in enumerate(hats):
        for c_, hair in enumerate(hairs):
            items = [hair if not (hair == "hair_mohawk" and hat != "hat_antlers") else "hair_short", hat]
            if hat == "hat_santa":
                items.append("hat_santa_pompom")
            x = (c_ - 2.5) * 0.82
            z = (2.5 - r_) * 0.86 + 1.6
            head_only(P, piv, sc_, V((x, 0, z)) - V((0, 0, 0.3)), items, tag="sc%d%d" % (r_, c_), yaw=28,
                      colors={"hair": ["#5A3A22", "#D9A54A", "#2B2016", "#C94A2A", "#A0632F", "#E35D9A"][c_],
                              "hat": ["#C0392B", "#16A085", "#8E44AD", "#C0392B", "#2E8B57", "#A0632F"][r_]})
    sf = mk("sheet_face")
    face_combos = [("smile", [], "mouth_smile"), ("grin", [], "mouth_grin"), ("open", [], "mouth_open"),
                   ("flat", [], "mouth_flat"), ("classic", ["hair_short", "mustache_classic"], "mouth_smile"),
                   ("handlebar", ["hair_short", "mustache_handlebar"], "mouth_open"),
                   ("full beard", ["hair_short", "beard_full"], "mouth_smile"),
                   ("glasses", ["hair_short", "glasses"], "mouth_grin")]
    skins = ["#FFE0C4", "#F6C9A2", "#E3A979", "#C68456", "#9A6239", "#6E4426", "#F6C9A2", "#E3A979"]
    irises = ["#3C6FB8", "#3B2A1A", "#2E7D32", "#3C6FB8", "#3B2A1A", "#2B3A8C", "#2E7D32", "#3B2A1A"]
    for i, (lab, items, mouth) in enumerate(face_combos):
        x = (i % cols4 - (cols4 - 1) / 2) * 0.95
        z = (0.5 - i // cols4) * 1.0 + 1.6
        head_only(P, piv, sf, V((x, 0, z)) - V((0, 0, 0.3)), items, mouth=mouth, tag="sf%02d" % i, yaw=14,
                  colors={"skin": skins[i], "iris": irises[i], "hair": "#5A3A22" if i < 6 else "#9B9B9B"})
        label(sf, lab, (x, -0.45, z - 0.42))
    # eye close-up
    se_c = mk("eye_close")
    head_only(P, piv, se_c, V((0, 0, 0)) + NECK, ["hair_short"], tag="ec", yaw=0)
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    log("saved", OUT_BLEND)
    os.makedirs(OUT_REN, exist_ok=True)
    tgt = V((0, 0, 0.74))
    R = lambda n: os.path.join(OUT_REN, n)  # noqa: E731
    if want("front"):
        show("hero")
        render(cam, (0, -4.4, 0.9), tgt, R("v2_hero_front.png"))
    if want("34"):
        show("hero")
        a = math.radians(-32)
        render(cam, tgt + V((math.sin(a) * 4.4, -math.cos(a) * 4.4, 0.42)), tgt, R("v2_hero_three_quarter.png"))
    if want("side"):
        show("hero")
        render(cam, tgt + V((-4.4, 0, 0.25)), tgt, R("v2_hero_side.png"))
    if want("back"):
        show("hero")
        hero_root = bpy.data.objects["rig_hero"]
        hero_root.rotation_euler = (0, 0, math.radians(155))
        render(cam, tgt + V((0, -4.4, 0.55)), tgt, R("v2_hero_back.png"))
        hero_root.rotation_euler = (0, 0, 0)
    if want("b34"):
        show("presetB")
        a = math.radians(30)
        render(cam, tgt + V((math.sin(a) * 4.4, -math.cos(a) * 4.4, 0.42)), tgt, R("v2_presetB_three_quarter.png"))
    if want("lineup"):
        show("lineup")
        a = math.radians(-8)
        t2 = tgt + V((0, 0.3, 0.02))
        render(cam, t2 + V((math.sin(a) * 7.4, -math.cos(a) * 7.4, 0.75)), t2, R("v2_lineup.png"), res=(1800, 1000),
               lens_=60)
    if want("pose"):
        show("pose")
        a = math.radians(-35)
        render(cam, tgt + V((math.sin(a) * 4.0, -math.cos(a) * 4.0, 0.5)), tgt, R("v2_pose_test.png"))
    if want("sheet"):
        show("sheet_hair")
        render(cam, (0, -8, 1.42), (0, 0, 1.42), R("v2_sheet_hair_hats.png"), res=(1800, 1800), ortho=4.0)
    if want("combos"):
        show("sheet_combo")
        render(cam, (0, -9, 1.75), (0, 0, 1.75), R("v2_sheet_hat_compat.png"), res=(1600, 1600), ortho=5.4)
    if want("faces"):
        show("sheet_face")
        render(cam, (0, -8, 1.62), (0, 0, 1.62), R("v2_sheet_faces.png"), res=(1800, 900), ortho=3.95)
    if want("eye"):
        show("eye_close")
        render(cam, (0, -3, HC), (0, 0, HC - 0.03), R("v2_face_closeup.png"), res=(900, 900), lens_=140)
    log("done")


main()
