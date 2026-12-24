"""Big Head Ranch - player character builder (separate rigid body parts).

SUPERSEDED by build_character_v2.py (v2 "plush" parts). Running this v1 script overwrites the v2 GLBs + sockets.json.

Run headless:
  blender --background --factory-startup --python art_src/scripts/character/build_character.py -- [--no-render] [--no-export]

Builds every part procedurally (bmesh), exports one GLB per part to assets/models/character/,
writes sockets.json, assembles a default character + preset B in art_src/character/character.blend
and renders previews to art_src/renders/character/.

Conventions (Blender): Z up, character faces -Y, character LEFT = +X, feet on z = 0.
Every part mesh has its origin at its pivot. GLB export is +Y up, so Blender (x, y, z) -> glTF/Godot (x, z, -y):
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
from mathutils import Vector as V, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import charlib  # noqa: E402
importlib.reload(charlib)
from charlib import (MB, MATS, PALETTE, TAU, make_materials, loft, ellipsoid, lathe, capsule, sweep,  # noqa: E402
                     ring_tube, shell_patch, se, catmull, lerp, smooth_keys, finish, tri_count,
                     bvh_from_mb, cast_out, hex_lin)

PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_GLB = os.path.join(PROJECT, "assets", "models", "character")
OUT_BLEND = os.path.join(PROJECT, "art_src", "character", "character.blend")
OUT_REN = os.path.join(PROJECT, "art_src", "renders", "character")

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DO_RENDER = "--no-render" not in ARGV
DO_EXPORT = "--no-export" not in ARGV
ONLY_RENDER = [a.split("=", 1)[1] for a in ARGV if a.startswith("--only=")]

T0 = time.time()


def log(*a):
    print("[char %6.1fs]" % (time.time() - T0), *a, flush=True)


# ============================================================== skeleton / layout
PELVIS = V((0, 0, 0.56))
NECK = V((0, 0, 0.92))
SHOULDER = V((0.20, 0, 0.86))
ELBOW = SHOULDER + V((0, 0, -0.20))
WRIST = ELBOW + V((0, 0, -0.19))
HIP = V((0.09, 0, 0.56))
KNEE = HIP + V((0, 0, -0.23))
ANKLE = KNEE + V((0, 0, -0.21))

HEAD_C = V((0, 0, 1.21))
HEAD_R = V((0.31, 0.28, 0.29))

EYE_X, EYE_Z, EYE_R, EYE_D, EYE_OUT = 0.112, 1.175, 0.078, 0.05, 0.026
BROW_X, BROW_Z = 0.112, 1.292
MOUTH_Z = 1.035
NOSE_Z = 1.112
MUST_Z = 1.072


def mirror_x(v):
    return V((-v.x, v.y, v.z))


# ============================================================== head-surface helpers
def ell_pt(r, th, ph, c=HEAD_C):
    return c + V((r[0] * math.sin(th) * math.sin(ph), -r[1] * math.sin(th) * math.cos(ph), r[2] * math.cos(th)))


def ell_normal(p, r, c=HEAD_C):
    d = p - c
    return V((d.x / r[0] ** 2, d.y / r[1] ** 2, d.z / r[2] ** 2)).normalized()


def head_front(x, z, off=0.0):
    s = 1 - (x / HEAD_R.x) ** 2 - ((z - HEAD_C.z) / HEAD_R.z) ** 2
    y = HEAD_C.y - HEAD_R.y * math.sqrt(max(s, 0.0))
    p = V((x, y, z))
    n = ell_normal(p, HEAD_R)
    return p + n * off, n


def head_dir(d, off=0.0, r=HEAD_R):
    d = V(d).normalized()
    t = 1 / math.sqrt((d.x / r[0]) ** 2 + (d.y / r[1]) ** 2 + (d.z / r[2]) ** 2)
    p = HEAD_C + d * t
    n = ell_normal(p, r)
    return p + n * off, n


def solve_theta(ph, r, zfun):
    """Polar angle where ellipsoid point (radii r, azimuth ph) satisfies p.z == zfun(p)."""
    a, b = 1e-4, math.pi - 1e-4
    for _ in range(48):
        m = 0.5 * (a + b)
        p = ell_pt(r, m, ph)
        if p.z - zfun(p) > 0:
            a = m
        else:
            b = m
    return 0.5 * (a + b)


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


def hairline(keys):
    return lambda ph: smooth_keys(keys, wrap_ph(ph))


def theta_from_zrel(zrel, rz):
    return math.acos(max(-1.0, min(1.0, zrel / rz)))


def vec3(s):
    return V((s, s, s))


# ============================================================== shared shells
def hair_shell(mb, off, hl_keys, segs=24, rings=9, mat="hair", mod=None):
    r_out = HEAD_R + vec3(off)
    r_mid = HEAD_R + vec3(off * 0.3)
    r_in = HEAD_R - vec3(0.012)
    f = hl_keys if callable(hl_keys) else hairline(hl_keys)
    phs = [TAU * j / segs for j in range(segs)]
    thm = [theta_from_zrel(f(ph), r_out.z) for ph in phs]
    R = []
    for i in range(1, rings + 1):
        ring = []
        for ph, tm in zip(phs, thm):
            p = ell_pt(r_out, tm * i / rings, ph)
            if mod:
                p = mod(p, ph, i / rings)
            ring.append(p)
        R.append(ring)
    R.append([ell_pt(r_mid, tm * 1.02, ph) for ph, tm in zip(phs, thm)])
    R.append([ell_pt(r_in, tm, ph) for ph, tm in zip(phs, thm)])
    R.append([ell_pt(r_in, tm * 0.5, ph) for ph, tm in zip(phs, thm)])
    top = ell_pt(r_out, 0, 0)
    if mod:
        top = mod(top, 0.0, 0.0)
    loft(mb, R, mat, pole0=top, pole1=ell_pt(r_in, 0, 0))
    return r_out


def dome(mb, r_out, r_in, rim_fn, segs, rings, mat, lip=True, mod=None):
    """Hat crown: ellipsoid cap above a rim plane z = rim_fn(y)."""
    phs = [TAU * j / segs for j in range(segs)]
    thm = [solve_theta(ph, r_out, lambda p: rim_fn(p.y)) for ph in phs]
    R = []
    for i in range(1, rings + 1):
        ring = []
        for ph, tm in zip(phs, thm):
            p = ell_pt(r_out, tm * i / rings, ph)
            if mod:
                p = mod(p, ph, i / rings)
            ring.append(p)
        R.append(ring)
    if lip:
        r_lip = (r_out + r_in) * 0.5
        R.append([ell_pt(r_lip, tm * 1.012, ph) for ph, tm in zip(phs, thm)])
    R.append([ell_pt(r_in, tm, ph) for ph, tm in zip(phs, thm)])
    R.append([ell_pt(r_in, tm * 0.5, ph) for ph, tm in zip(phs, thm)])
    top = ell_pt(r_out, 0, 0)
    if mod:
        top = mod(top, 0.0, 0.0)
    loft(mb, R, mat, pole0=top, pole1=ell_pt(r_in, 0, 0))
    return thm


def spike(mb, base, d, length, r0, mat="hair", segs=5, n=None, sink=0.6, flat=0.55):
    """Hair clump: a cone flattened against the scalp (thin along the surface normal, wide along it)."""
    d = V(d).normalized()
    if n is None:
        lathe(mb, base - d * 0.014, d, [(0, r0), (length * 0.45, r0 * 0.62), (length + 0.014, 0)], segs, mat)
        return
    n = V(n)
    b = base - n * r0 * sink * flat
    u = n - d * n.dot(d)
    u = u.normalized() if u.length > 1e-4 else V((0, 0, 1))
    v = d.cross(u)
    lathe(mb, b, d, [(0, r0), (length * 0.45, r0 * 0.66), (length + 0.014, 0)], segs, mat, sx=flat, sy=1.0,
          frame=(u, v))


def densify(points, radii, per=3):
    """Catmull-Rom densify a polyline with per-point radii tuples."""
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


# ============================================================== HEAD-SPACE PARTS
def build_head(C):
    mb = MB()
    ellipsoid(mb, HEAD_C, HEAD_R, 28, 16, "skin")
    p, n = head_front(0, NOSE_Z)
    ellipsoid(mb, p + n * 0.003, (0.021, 0.015, 0.016), 10, 6, "skin", rot=frame_rot(n))
    for sx in (1, -1):
        p, n = head_dir(V((sx, 0.06, -0.08)))
        ellipsoid(mb, p + n * 0.006, (0.026, 0.040, 0.050), 10, 7, "skin",
                  rot=Matrix.Rotation(sx * 0.18, 3, "Z"))
    return finish(mb, "head", NECK, C)


def eye_frame():
    p, n = head_front(EYE_X, EYE_Z)
    nh = V((n.x, n.y, 0)).normalized()
    yaw = math.atan2(nh.x, -nh.y)
    c = p + nh * (EYE_OUT - EYE_D)
    return c, Matrix.Rotation(yaw, 3, "Z"), yaw


def build_eye(C):
    c, rot, yaw = eye_frame()
    mb = MB()
    ellipsoid(mb, c, (EYE_R, EYE_D, EYE_R), 16, 10, "white", rot=rot)
    pu = V((-0.009, 0, 0.002))  # pupil nudged toward the nose so the gaze reads forward
    yfront = -EYE_D * math.sqrt(max(0.0, 1 - (pu.x / EYE_R) ** 2 - (pu.z / EYE_R) ** 2))
    pc = c + rot @ V((pu.x, yfront + 0.0042, pu.z))
    ellipsoid(mb, pc, (0.0235, 0.011, 0.0255), 12, 6, "pupil", rot=rot)
    hc = pc + rot @ V((0.0085, -0.0085, 0.0105))
    ellipsoid(mb, hc, (0.0072, 0.0035, 0.0072), 6, 4, "white", rot=rot)
    return finish(mb, "eye", c, C), c, yaw


def build_brow(C):
    mb = MB()
    pts, hints, radii = [], [], []
    for k in range(7):
        t = -1 + 2 * k / 6
        x = BROW_X + t * 0.037
        z = BROW_Z + 0.007 * (1 - t * t) - 0.004 * t
        p, n = head_front(x, z, 0.0045)
        pts.append(p)
        hints.append(n)
        tp = 1 - 0.35 * t * t
        radii.append((0.007 * tp, 0.0125 * tp))
    sweep(mb, pts, radii, 8, "hair", hints=hints)
    center = pts[3]
    return finish(mb, "brow", center, C), center


def mouth_center():
    return head_front(0, MOUTH_Z)[0]


def build_mouth(kind, C):
    mb = MB()
    if kind in ("smile", "flat"):
        pts, hints, radii = [], [], []
        npt = 9 if kind == "smile" else 5
        for k in range(npt):
            t = -1 + 2 * k / (npt - 1)
            if kind == "smile":
                x, z = t * 0.034, MOUTH_Z - 0.0065 + 0.0135 * t * t
            else:
                x, z = t * 0.027, MOUTH_Z
            p, n = head_front(x, z, 0.003)
            pts.append(p)
            hints.append(n)
            tp = 1 - 0.3 * t * t
            radii.append((0.005 * tp, 0.0078 * tp))
        sweep(mb, pts, radii, 8, "dark", hints=hints)
    else:  # open "O"
        p, n = head_front(0, MOUTH_Z)
        ellipsoid(mb, p + n * 0.0015, (0.022, 0.0095, 0.028), 14, 8, "dark", rot=frame_rot(n))
    return finish(mb, "mouth_" + kind, mouth_center(), C)


# ---------------------------------------------------------------- hair
def cap_rim_z(y):
    return 1.32 - 0.12 * y


HL_SPIKY = [(0, 0.124), (0.6, 0.108), (1.2, 0.05), (1.7, 0.02), (2.4, -0.10), (math.pi, -0.15)]
HL_SHORT = [(0, 0.126), (0.6, 0.11), (1.25, 0.045), (1.65, 0.02), (2.4, -0.11), (math.pi, -0.15)]
HL_LONG = [(0, 0.122), (0.5, 0.108), (1.0, 0.06), (1.6, 0.03), (2.4, 0.0), (math.pi, 0.0)]
HL_PONY = [(0, 0.124), (0.6, 0.108), (1.2, 0.05), (1.7, 0.02), (2.4, -0.07), (math.pi, -0.11)]


def rand_tan(rnd, n):
    t = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
    return (t - n * t.dot(n))


def build_hair_spiky(C):
    mb = MB()
    rnd = random.Random(11)
    off = 0.016
    r_out = hair_shell(mb, off, HL_SPIKY, segs=22)
    # ring of chunky spikes poking out under the cap band (sides + back), two staggered rows
    for row, (N, dz, lo, hi) in enumerate(((19, 0.012, 0.075, 0.105), (13, 0.075, 0.06, 0.085))):
        for k in range(N):
            a0, a1 = (44, 316) if row == 0 else (75, 285)
            ph = math.radians(lerp(a0, a1, (k + 0.5 * row) / (N - 1 + row))) + rnd.uniform(-0.04, 0.04)
            th = solve_theta(ph, r_out, lambda p: cap_rim_z(p.y) - dz)
            p = ell_pt(r_out, th, ph)
            n = ell_normal(p, r_out)
            back = max(0.0, -math.cos(ph))
            d = (n * (0.85 - 0.25 * row) + V((0, 0, -0.45 - 0.35 * row - 0.2 * back)) + rand_tan(rnd, n) * 0.3).normalized()
            spike(mb, p, d, rnd.uniform(lo, hi), rnd.uniform(0.034, 0.042), n=n, sink=0.45)
    # fringe under the brim: a few chunky clumps swept to one side
    for i, ph in enumerate((-0.55, -0.3, -0.06, 0.19, 0.44)):
        ph += rnd.uniform(-0.03, 0.03)
        th = solve_theta(ph, r_out, lambda p: 1.372)
        p = ell_pt(r_out, th, ph)
        n = ell_normal(p, r_out)
        d = (n * 0.5 + V((0, 0, -1)) + V((0.35 + rnd.uniform(-0.15, 0.15), 0, 0))).normalized()
        spike(mb, p, d, rnd.uniform(0.05, 0.062), 0.034, n=n, sink=0.5)
    # tufts on top, lying back (stay inside a cap)
    for k in range(11):
        ph = TAU * k / 11 + rnd.uniform(-0.2, 0.2)
        th = rnd.uniform(0.15, 0.85)
        p = ell_pt(r_out, th, ph)
        n = ell_normal(p, r_out)
        t = V((0, 1, 0.15)) + rand_tan(rnd, n) * 0.35
        t = (t - n * t.dot(n)).normalized()
        d = (n * 0.42 + t).normalized()
        spike(mb, p, d, rnd.uniform(0.07, 0.09), rnd.uniform(0.04, 0.048), n=n, sink=1.25)
    return finish(mb, "hair_spiky", NECK, C)


def build_hair_short(C):
    mb = MB()
    off = 0.02
    base = hairline(HL_SHORT)

    def hl(ph):  # side part on the character's left: hairline a bit higher there
        a = ((ph + math.pi) % TAU) - math.pi
        return base(ph) + 0.022 * math.exp(-((a - 0.55) / 0.3) ** 2)

    def swoop(p, ph, f):
        a = ((ph + math.pi) % TAU) - math.pi
        bump = 0.03 * math.exp(-((a + 0.15) / 0.55) ** 2) * math.exp(-((f - 0.72) / 0.3) ** 2)
        bump += 0.012 * math.exp(-((a - 0.2) / 1.2) ** 2) * math.sin(math.pi * min(f, 1.0))
        return p + ell_normal(p, HEAD_R + vec3(off)) * bump
    hair_shell(mb, off, hl, segs=26, rings=10, mod=swoop)
    for sx in (1, -1):
        p, n = head_dir(V((sx, -0.12, 0.08)), 0.004)
        ellipsoid(mb, p, (0.022, 0.016, 0.042), 8, 5, "hair", rot=frame_rot(n))
    return finish(mb, "hair_short", NECK, C)


def build_hair_long(C):
    mb = MB()
    off = 0.024
    r_out = hair_shell(mb, off, HL_LONG)
    ph0 = 0.98
    nphi = 22
    zs = [0.14, 0.09, 0.04, -0.02, -0.08, -0.14, -0.19, -0.225, -0.245]
    offs = [off - 0.012, off + 0.002, off + 0.008, off + 0.010, off + 0.012, off + 0.014, off + 0.015, off + 0.014, off + 0.006]
    outer, inner = [], []
    for z, o in zip(zs, offs):
        orow, irow = [], []
        for k in range(nphi):
            ph = lerp(ph0, TAU - ph0, k / (nphi - 1))
            if z >= 0:
                ro = HEAD_R + vec3(o)
                s = math.sqrt(max(0.0, 1 - (z / ro.z) ** 2))
                rx, ry = ro.x * s, ro.y * s
                ri = HEAD_R - vec3(0.012)
                si = math.sqrt(max(0.0, 1 - (z / ri.z) ** 2))
                ix, iy = ri.x * si, ri.y * si
            else:
                fl = 1 + 0.05 * (-z / 0.245)
                rx, ry = (HEAD_R.x + o) * fl, (HEAD_R.y + o) * fl
                ix, iy = rx - 0.04, ry - 0.04
            # slight wave so the curtain is not a perfect cylinder; thin, rounded front edges
            w = 1 + 0.012 * math.sin(ph * 7)
            edge = min(k, nphi - 1 - k)
            if edge < 2:
                t_ = (0.25, 0.7)[edge]
                rx, ry = lerp(ix + 0.01, rx, t_), lerp(iy + 0.01, ry, t_)
            zz = z + (0.016 * math.cos(ph * 9) if z < -0.2 else 0.0)
            front = max(0.0, 1 - min(k, nphi - 1 - k) / 4.0)
            if z < -0.06:
                zz += (-z - 0.06) * 0.55 * front ** 1.5
            orow.append(V((rx * w * math.sin(ph), -ry * w * math.cos(ph), HEAD_C.z + zz)))
            irow.append(V((ix * math.sin(ph), -iy * math.cos(ph), HEAD_C.z + zz + (0.012 if z == zs[-1] else 0))))
        outer.append(orow)
        inner.append(irow)
    shell_patch(mb, outer, inner, "hair")
    # soft fringe clumps
    for ph in (-0.45, -0.15, 0.15, 0.45):
        th = solve_theta(ph, r_out, lambda p: 1.352)
        p = ell_pt(r_out, th, ph)
        n = ell_normal(p, r_out)
        ellipsoid(mb, p - n * 0.006, (0.074, 0.024, 0.042), 8, 5, "hair", rot=frame_rot(n, roll=-ph * 0.3))
    return finish(mb, "hair_long", NECK, C)


def back_tail_anchor(off):
    return head_dir(V((0, 1, 0.36)), off)


def hair_tie(mb, center, axis, R=0.036, r=0.012, mat="accent", n=12):
    axis = V(axis).normalized()
    u = (V((1, 0, 0)) - axis * axis.x).normalized()
    w = axis.cross(u)
    cs = [center + (u * math.cos(TAU * k / n) + w * math.sin(TAU * k / n)) * R for k in range(n)]
    outs = [(c - center).normalized() for c in cs]
    ring_tube(mb, cs, outs, [axis] * n, r, r * 1.1, 6, mat)


def build_hair_ponytail(C):
    mb = MB()
    off = 0.018
    hair_shell(mb, off, HL_PONY)
    p, n = back_tail_anchor(off)
    pts = [p - n * 0.01, p + n * 0.03, V((0, 0.385, 1.27)), V((0, 0.425, 1.18)), V((0, 0.43, 1.08)),
           V((0, 0.405, 1.0)), V((0, 0.37, 0.95))]
    rad = [0.034, 0.042, 0.054, 0.056, 0.047, 0.03, 0.01]
    P, Rr = densify(pts, rad, 2)
    sweep(mb, P, Rr, 10, "hair", up0=V((1, 0, 0)))
    hair_tie(mb, p + n * 0.022, n, R=0.036)
    return finish(mb, "hair_ponytail", NECK, C)


def build_hair_bun(C):
    mb = MB()
    off = 0.018
    hair_shell(mb, off, HL_PONY)
    p, n = head_dir(V((0, 0.55, 1.0)), off)
    ellipsoid(mb, p + n * 0.075, (0.092, 0.088, 0.084), 14, 9, "hair", rot=frame_rot(-n))
    hair_tie(mb, p + n * 0.012, n, R=0.05, r=0.011)
    return finish(mb, "hair_bun", NECK, C)


# ---------------------------------------------------------------- hats
CAP_R_OUT = HEAD_R + V((0.04, 0.04, 0.046))
CAP_R_IN = HEAD_R + vec3(0.012)


def build_hat_cap(C):
    mb = MB()

    def front_lift(p, ph, f):
        # structured front panel: push the upper front a little forward/up
        d = (p - HEAD_C)
        fr = max(0.0, -d.y / CAP_R_OUT.y)
        up = max(0.0, d.z / CAP_R_OUT.z)
        return p + V((0, -0.016, 0.012)) * (fr * up * 1.6)

    dome(mb, CAP_R_OUT, CAP_R_IN, cap_rim_z, 24, 8, "hat", mod=front_lift)
    top = ell_pt(CAP_R_OUT, 0, 0)
    ellipsoid(mb, top + V((0, 0, 0.003)), (0.022, 0.022, 0.011), 8, 4, "accent")
    # brim
    nu, nv, PH, L0 = 11, 5, 1.08, 0.168
    O, I = [], []
    for iv in range(nv):
        v = iv / (nv - 1)
        orow, irow = [], []
        for iu in range(nu):
            ph = lerp(-PH, PH, iu / (nu - 1))
            th = solve_theta(ph, CAP_R_OUT, lambda p: cap_rim_z(p.y))
            root = ell_pt(CAP_R_OUT, th * 0.99, ph)
            root = root - ell_normal(root, CAP_R_OUT) * 0.016
            out = V((math.sin(ph), -math.cos(ph), 0))
            q = ph / PH
            L = L0 * math.sqrt(max(0.0, 1 - q * q)) + 0.016
            P = root + out * (L + 0.016) * v + V((0, 0, -0.045 * v * v - 0.04 * q * q * v))
            th_ = 0.0065 * (1 - 0.35 * v)
            orow.append(P + V((0, 0, th_)))
            irow.append(P - V((0, 0, th_)))
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "accent")
    return finish(mb, "hat_cap", NECK, C)


def build_hat_cowboy(C):
    mb = MB()
    base_z = 1.338
    tilt = lambda y: -0.06 * y  # noqa: E731
    keys = [(0.0, 0.325, 0.302), (0.06, 0.321, 0.298), (0.13, 0.308, 0.286), (0.20, 0.29, 0.27),
            (0.245, 0.262, 0.246), (0.268, 0.21, 0.198), (0.276, 0.125, 0.12)]
    segs = 24
    rings = []
    for zr, rx, ry in keys:
        ring = []
        for j in range(segs):
            ph = TAU * j / segs
            x, y = rx * math.sin(ph), -ry * math.cos(ph)
            if zr > 0.15 and y < 0:  # pinched front crown
                x *= 1 - 0.22 * min(1.0, (zr - 0.15) / 0.11) * (-y / ry)
            ring.append(V((x, y, base_z + zr + tilt(y))))
        rings.append(ring)
    loft(mb, rings, "hat", pole0=V((0, 0, base_z - 0.06)), pole1=V((0, 0, base_z + 0.235)))
    # brim: closed loop of cross-sections
    n = 36
    secs = []
    for k in range(n):
        ph = TAU * k / n
        s_, c_ = math.sin(ph), math.cos(ph)

        def bp(s, dz):
            rx, ry = lerp(0.30, 0.54, s), lerp(0.28, 0.50, s)
            x, y = rx * s_, -ry * c_
            z = base_z + 0.012 + tilt(y) + 0.13 * (s ** 2.2) * (s_ ** 2) - 0.03 * s * (c_ ** 2)
            return V((x, y, z + dz))
        secs.append([bp(0.0, 0.007), bp(0.5, 0.007), bp(0.97, 0.007), bp(1.0, 0.0), bp(0.97, -0.007),
                     bp(0.5, -0.007), bp(0.0, -0.007)])
    loft(mb, secs, "hat", loop=True)
    # band
    secs = []
    for k in range(n):
        ph = TAU * k / n
        s_, c_ = math.sin(ph), math.cos(ph)

        def bb(dr, z):
            rx, ry = 0.325 + dr, 0.302 + dr
            y = -ry * c_
            return V((rx * s_, y, base_z + z + tilt(y)))
        secs.append([bb(-0.01, 0.014), bb(0.006, 0.014), bb(0.009, 0.022), bb(0.009, 0.05), bb(0.006, 0.058), bb(-0.01, 0.058)])
    loft(mb, secs, "accent", loop=True)
    return finish(mb, "hat_cowboy", NECK, C)


def beanie_rim_z(y):
    return 1.305 - 0.10 * y


BEANIE_OUT = HEAD_R + V((0.036, 0.036, 0.078))
BEANIE_IN = HEAD_R + vec3(0.012)


def build_hat_beanie(C):
    mb = MB()
    dome(mb, BEANIE_OUT, BEANIE_IN, beanie_rim_z, 24, 8, "hat", lip=False)
    # ribbed cuff
    n = 44
    RC = BEANIE_OUT + vec3(0.016)
    secs = []
    for k in range(n):
        ph = TAU * k / n
        tb = solve_theta(ph, RC, lambda p: beanie_rim_z(p.y) - 0.012)
        tt = solve_theta(ph, RC, lambda p: beanie_rim_z(p.y) + 0.072)
        rib = 0.0045 * math.cos(ph * 22)

        def cp(r, th, extra=0.0):
            p = ell_pt(r, th, ph)
            return p + ell_normal(p, r) * extra
        secs.append([cp(BEANIE_IN, tb), cp(RC, tb, -0.008 + rib), cp(RC, lerp(tb, tt, 0.25), rib),
                     cp(RC, lerp(tb, tt, 0.75), rib), cp(RC, tt, -0.008 + rib), cp(BEANIE_OUT, tt, -0.01)])
    loft(mb, secs, "hat", loop=True)
    top = ell_pt(BEANIE_OUT, 0, 0)
    ellipsoid(mb, top + V((0, 0.005, 0.048)), (0.068, 0.068, 0.064), 12, 8, "accent")
    return finish(mb, "hat_beanie", NECK, C)


def santa_rim_z(y):
    return 1.342 - 0.12 * y


SANTA_R = HEAD_R + vec3(0.03)
SANTA_TIP = {}


def build_hat_santa(C):
    mb = MB()
    n = 32
    pn = V((0, 0.12, 1)).normalized()
    cs, outs = [], []
    for k in range(n):
        ph = TAU * k / n
        th = solve_theta(ph, SANTA_R, lambda p: santa_rim_z(p.y))
        p = ell_pt(SANTA_R, th, ph)
        o = ell_normal(p, SANTA_R)
        o = (o - pn * o.dot(pn)).normalized()
        cs.append(p + o * 0.012)
        outs.append(o)
    ring_tube(mb, cs, outs, [pn] * n, 0.042, 0.046, 10, "white")
    rim_c = sum(cs, V()) / n
    # floppy cone: rises, then flops over to the character's left (+X) and a bit back
    pts = [rim_c, rim_c + pn * 0.10, V((0.015, 0.035, 1.57)), V((0.07, 0.07, 1.64)), V((0.165, 0.10, 1.655)),
           V((0.25, 0.12, 1.615)), V((0.30, 0.13, 1.55)), V((0.315, 0.13, 1.49))]
    rad = [(0.318, 0.29), (0.285, 0.26), (0.205, 0.19), (0.13, 0.12), (0.085, 0.08), (0.055, 0.052),
           (0.032, 0.032), (0.014, 0.014)]
    P, Rr = densify(pts, rad, 3)
    sweep(mb, P, Rr, 16, "red", up0=V((1, 0, 0)), round_ends=0.3)
    SANTA_TIP["tip"] = P[-1] + (P[-1] - P[-2]).normalized() * 0.006
    return finish(mb, "hat_santa", NECK, C)


def build_hat_santa_pompom(C):
    tip = SANTA_TIP["tip"]
    mb = MB()
    ellipsoid(mb, tip + V((0, 0, -0.038)), (0.056, 0.056, 0.054), 12, 8, "white")
    return finish(mb, "hat_santa_pompom", tip, C), tip


# ---------------------------------------------------------------- facial hair + glasses
def build_mustache_classic(C):
    mb = MB()
    for sx in (1, -1):
        p, n = head_front(sx * 0.034, MUST_Z, 0.007)
        ellipsoid(mb, p, (0.041, 0.016, 0.0195), 12, 7, "hair", rot=frame_rot(n, roll=sx * 0.28))
    return finish(mb, "mustache_classic", NECK, C)


def build_mustache_handlebar(C):
    mb = MB()
    half = [(0.0, 1.072), (0.035, 1.068), (0.07, 1.062), (0.104, 1.062), (0.13, 1.069), (0.146, 1.082),
            (0.147, 1.095), (0.137, 1.099)]
    rad = [0.016, 0.015, 0.012, 0.009, 0.0072, 0.0058, 0.0048, 0.0036]
    xs = [(-x, z) for x, z in reversed(half[1:])] + half
    rs = list(reversed(rad[1:])) + rad
    pts, hints, rr = [], [], []
    for (x, z), r in zip(xs, rs):
        p, n = head_front(x, z, r * 0.55)
        pts.append(p)
        hints.append(n)
        rr.append((r * 0.75, r))
    sweep(mb, pts, rr, 8, "hair", hints=hints)
    return finish(mb, "mustache_handlebar", NECK, C)


def build_beard_full(C):
    mb = MB()
    top_keys = [(0.0, -0.205), (0.45, -0.17), (0.9, -0.09), (1.35, -0.02), (1.72, 0.03)]
    nphi, rows, PHM = 19, 8, 1.72
    O, I = [], []
    for i in range(rows):
        v = i / (rows - 1)
        orow, irow = [], []
        for k in range(nphi):
            ph = lerp(-PHM, PHM, k / (nphi - 1))
            a = abs(ph) / PHM
            zt = smooth_keys(top_keys, abs(ph))
            tt = theta_from_zrel(zt, HEAD_R.z)
            tb = lerp(2.78, 2.2, a * a)
            th = lerp(tt, tb, v)
            ramp = min(1.0, v * 3.5)
            ramp = ramp * ramp * (3 - 2 * ramp)
            off = (0.005 + 0.028 * ramp) * (1 - 0.75 * a ** 4) + 0.016 * (math.cos(ph) ** 2) * v
            r = HEAD_R + vec3(off)
            orow.append(ell_pt(r, th, ph))
            irow.append(ell_pt(HEAD_R - vec3(0.012), th, ph))
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "hair")
    return finish(mb, "beard_full", NECK, C)


def build_glasses(C):
    mb = MB()
    ec, rot, yaw = eye_frame()
    ring_r = EYE_R + 0.012
    inner_pts = {}
    for sx in (1, -1):
        g_yaw = sx * yaw * 0.55
        grot = Matrix.Rotation(g_yaw, 3, "Z")
        eyec = V((sx * ec.x, ec.y, ec.z))
        erot = Matrix.Rotation(sx * yaw, 3, "Z")
        c = eyec + erot @ V((0, -(EYE_D + 0.024), 0))
        u = grot @ V((1, 0, 0))
        w = V((0, 0, 1))
        fwd = grot @ V((0, -1, 0))
        n = 20
        cs = [c + (u * math.cos(TAU * k / n) + w * math.sin(TAU * k / n)) * ring_r for k in range(n)]
        outs = [(q - c).normalized() for q in cs]
        ring_tube(mb, cs, outs, [fwd] * n, 0.0085, 0.0065, 6, "dark")
        ellipsoid(mb, c + fwd * 0.001, (ring_r - 0.002, 0.0028, ring_r - 0.002), 16, 6, "glass", rot=grot)
        outer = c + u * sx * ring_r
        inner_pts[sx] = c - u * sx * ring_r
        ear, en = head_dir(V((sx, 0.1, -0.02)), -0.004)
        tp = [outer + fwd * 0.004, outer + u * sx * 0.012 + fwd * -0.02, ear + V((0, -0.06, 0.012)) + en * 0.012, ear]
        sweep(mb, tp, [0.0055] * len(tp), 6, "dark", up0=V((0, 0, 1)))
    a, b = inner_pts[-1], inner_pts[1]
    mid = (a + b) * 0.5 + V((0, -0.012, 0.012))
    sweep(mb, [a + (mid - a) * -0.05, (a + mid) * 0.5 + V((0, 0, 0.006)), mid, (b + mid) * 0.5 + V((0, 0, 0.006)),
               b + (mid - b) * -0.05], [0.006] * 5, 6, "dark", up0=V((0, -1, 0)))
    return finish(mb, "glasses", NECK, C)


# ============================================================== BODY-SPACE PARTS
TORSO_A = [  # z, rx, ry, cy
    (0.495, 0.055, 0.045, 0.0), (0.505, 0.112, 0.086, 0.0), (0.525, 0.145, 0.106, 0.0),
    (0.56, 0.160, 0.116, -0.002), (0.62, 0.163, 0.121, -0.006), (0.70, 0.160, 0.120, -0.006),
    (0.78, 0.158, 0.116, -0.003), (0.84, 0.158, 0.108, 0.0), (0.87, 0.150, 0.098, 0.0),
    (0.893, 0.118, 0.080, 0.0), (0.906, 0.07, 0.05, 0.0)]
TORSO_B = [  # narrower shoulders, wider hips, softer
    (0.495, 0.06, 0.05, 0.0), (0.505, 0.122, 0.09, 0.0), (0.525, 0.157, 0.11, 0.0),
    (0.56, 0.172, 0.121, -0.002), (0.62, 0.169, 0.123, -0.005), (0.70, 0.157, 0.119, -0.005),
    (0.78, 0.150, 0.114, -0.002), (0.84, 0.150, 0.106, 0.0), (0.87, 0.144, 0.096, 0.0),
    (0.893, 0.112, 0.078, 0.0), (0.906, 0.066, 0.048, 0.0)]
Z_TEE = [0.495, 0.505, 0.52, 0.54, 0.57, 0.61, 0.65, 0.69, 0.73, 0.77, 0.81, 0.84, 0.865, 0.885, 0.898, 0.906]
WAIST_Z = 0.69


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


def torso_bvh(keys, zs, e, grow=0.0, bot=0.488, top=0.912):
    tmp = MB()
    loft(tmp, torso_rings(keys, zs, e, 64, grow), "shirt", pole0=V((0, 0, bot)), pole1=V((0, 0, top)))
    return bvh_from_mb(tmp), tmp


def neck_stub(mb):
    capsule(mb, V((0, 0, 0.855)), V((0, 0, 0.965)), 0.056, 0.056, 12, "skin", cap_rings=2)


def collar_ring(mb, z, R, ro, ru, mat, n=14, segs=5):
    cs = [V((R * math.sin(TAU * k / n), -R * math.cos(TAU * k / n), z)) for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, ro, ru, segs, mat)


def overalls_on(mb, bvh):
    # bib
    rows, cols = 7, 9
    O, I = [], []
    for i in range(rows):
        v = i / (rows - 1)
        z = lerp(0.662, 0.838, v)
        hw = lerp(0.118, 0.100, v)
        orow, irow = [], []
        for j in range(cols):
            x = (-1 + 2 * j / (cols - 1)) * hw
            hit, n = cast_out(bvh, V((x, 0, z)), V((0, -1, 0)))
            irow.append(hit + n * 0.002)
            orow.append(hit + n * 0.011)
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "pants")
    # straps over the shoulders (front bib top -> back waist)
    for sx in (1, -1):
        X0 = sx * 0.094
        O, I = [], []
        for k in range(14):
            a = math.radians(lerp(31, 200, k / 13))
            d = V((0, -math.cos(a), math.sin(a)))
            orow, irow = [], []
            for w in (-0.017, 0.0, 0.017):
                hit, n = cast_out(bvh, V((X0 + w, 0, 0.745)), d)
                irow.append(hit + n * 0.005)
                orow.append(hit + n * 0.0155)
            O.append(orow)
            I.append(irow)
        shell_patch(mb, O, I, "pants")
        hit, n = cast_out(bvh, V((X0, 0, 0.745)), V((0, -math.cos(math.radians(35)), math.sin(math.radians(35)))))
        ellipsoid(mb, hit + n * 0.0175, (0.0135, 0.0065, 0.0135), 8, 4, "accent", rot=frame_rot(n))


def build_torso_overalls(name, keys, e, C):
    mb = MB()
    loft(mb, torso_rings(keys, Z_TEE, e, 24), lambda c: "pants" if c.z < WAIST_Z else "shirt",
         pole0=V((0, 0, 0.488)), pole1=V((0, 0, 0.912)))
    bvh, tmp = torso_bvh(keys, Z_TEE, e)
    neck_stub(mb)
    collar_ring(mb, 0.9, 0.064, 0.0125, 0.0105, "shirt")
    overalls_on(mb, bvh)
    tmp.bm.free()
    return finish(mb, name, PELVIS, C)


def build_torso_sweater(C):
    mb = MB()
    keys, e = TORSO_A, 2.4
    zp = [0.495, 0.505, 0.52, 0.54, 0.57, 0.61, 0.65]
    loft(mb, torso_rings(keys, zp, e, 24), "pants", pole0=V((0, 0, 0.488)), pole1=V((0, 0, 0.70)))
    G = 0.015
    zs = [0.622, 0.64, 0.67, 0.70, 0.735, 0.775, 0.815, 0.845, 0.868, 0.887, 0.899, 0.907]
    loft(mb, torso_rings(keys, zs, e, 28, G), lambda c: "accent" if 0.735 < c.z < 0.815 else "shirt",
         pole0=V((0, 0, 0.615)), pole1=V((0, 0, 0.92)))
    # hem roll
    n = 28
    hr = torso_rings(keys, [0.628], e, n, G + 0.002)[0]
    outs = []
    for p in hr:
        o = V((p.x, p.y, 0)).normalized()
        outs.append(o)
    ring_tube(mb, hr, outs, [V((0, 0, 1))] * n, 0.011, 0.015, 6, "shirt")
    neck_stub(mb)
    collar_ring(mb, 0.905, 0.07, 0.019, 0.019, "shirt", n=18, segs=8)
    bvh, tmp = torso_bvh(keys, zs, e, G, bot=0.615, top=0.92)
    # zig-zag band
    K = 60
    O, I = [], []
    for k in range(K + 1):
        a = TAU * k / K
        t = (a / TAU * 10) % 1.0
        tri = 1 - 4 * abs(t - 0.5)
        zc = 0.775 + 0.021 * tri
        orow, irow = [], []
        for dz in (-0.0065, 0.0065):
            hit, nn = cast_out(bvh, V((0, 0, zc + dz)), V((math.cos(a), math.sin(a), 0)))
            irow.append(hit + nn * 0.0015)
            orow.append(hit + nn * 0.0065)
        O.append(orow)
        I.append(irow)
    shell_patch(mb, O, I, "white")
    # knit dots above/below the band
    for row, z in enumerate((0.712, 0.84)):
        for k in range(10):
            a = TAU * (k + 0.5 * row) / 10
            hit, nn = cast_out(bvh, V((0, 0, z)), V((math.cos(a), math.sin(a), 0)))
            ellipsoid(mb, hit + nn * 0.002, (0.0105, 0.005, 0.0105), 6, 3, "white", rot=frame_rot(nn))
    tmp.bm.free()
    return finish(mb, "torso_sweater", PELVIS, C)


def build_scarf(C):
    mb = MB()
    n = 28
    Rx, Ry, zc, cy = 0.12, 0.108, 0.889, 0.004
    cs, outs = [], []
    for k in range(n):
        ph = TAU * k / n
        cs.append(V((Rx * math.sin(ph), cy - Ry * math.cos(ph), zc - 0.012 * math.cos(ph))))
        outs.append(V((math.sin(ph) / Rx, -math.cos(ph) / Ry, 0)).normalized())

    def stripe(c):
        ph = math.atan2(c.x, -(c.y - cy)) % TAU
        return "accent2" if (ph / TAU * 7) % 1.0 < 0.3 else "accent"
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.034, 0.038, 10, stripe)
    pts = [V((0.05, -0.108, 0.885)), V((0.063, -0.142, 0.852)), V((0.071, -0.158, 0.805)),
           V((0.075, -0.16, 0.76)), V((0.079, -0.158, 0.712))]
    P, Rr = densify(pts, [(0.012, 0.033)] * 5, 3)

    def stripe2(c):
        return "accent2" if int((0.9 - c.z) / 0.032) % 2 == 1 else "accent"
    sweep(mb, P, Rr, 8, stripe2, hints=[V((0, -1, 0))] * len(P), round_ends=0.2)
    return finish(mb, "scarf", PELVIS, C)


def build_upper_arm(C):
    mb = MB()
    capsule(mb, SHOULDER, ELBOW, 0.040, 0.040, 10, "skin", cap_rings=2, cap_rings1=4)
    rs = 0.058
    prof = [(-rs * math.cos((math.pi / 2) * k / 4), rs * math.sin((math.pi / 2) * k / 4)) for k in range(5)]
    prof += [(0.05, 0.0568), (0.077, 0.0548), (0.085, 0.0515), (0.088, 0.0465), (0.084, 0.0412),
             (0.03, 0.0405), (-0.01, 0.0)]
    lathe(mb, SHOULDER, V((0, 0, -1)), prof, 12, "shirt")
    return finish(mb, "upper_arm", SHOULDER, C)


def build_lower_arm(C):
    mb = MB()
    capsule(mb, ELBOW, WRIST, 0.036, 0.031, 10, "skin", cap_rings=3)
    return finish(mb, "lower_arm", ELBOW, C)


def build_hand(C):
    mb = MB()
    ellipsoid(mb, WRIST + V((0, -0.004, -0.060)), (0.040, 0.056, 0.064), 12, 8, "skin")
    ellipsoid(mb, WRIST + V((0, -0.049, -0.046)), (0.021, 0.024, 0.034), 8, 6, "skin",
              rot=Matrix.Rotation(math.radians(30), 3, "X"))
    return finish(mb, "hand", WRIST, C)


def build_upper_leg(C):
    mb = MB()
    capsule(mb, HIP, KNEE, 0.052, 0.049, 12, "pants", cap_rings=3)
    return finish(mb, "upper_leg", HIP, C)


def build_lower_leg(C):
    mb = MB()
    capsule(mb, KNEE, ANKLE, 0.048, 0.045, 12, "pants", cap_rings=3)
    n = 14
    c0 = ANKLE + V((0, 0, 0.034))
    cs = [c0 + V((0.047 * math.sin(TAU * k / n), -0.047 * math.cos(TAU * k / n), 0)) for k in range(n)]
    outs = [V((math.sin(TAU * k / n), -math.cos(TAU * k / n), 0)) for k in range(n)]
    ring_tube(mb, cs, outs, [V((0, 0, 1))] * n, 0.0125, 0.018, 6, "pants")
    return finish(mb, "lower_leg", KNEE, C)


SHOE_ST = [  # s (heel->toe), half width, top z (relative to ankle)
    (0.0, 0.040, -0.040), (0.06, 0.052, 0.000), (0.2, 0.057, 0.010), (0.38, 0.060, -0.006),
    (0.58, 0.062, -0.032), (0.78, 0.060, -0.048), (0.92, 0.050, -0.056), (1.0, 0.032, -0.062)]
Y_HEEL, Y_TOE = 0.085, -0.140
SOLE_TOP = -0.092


def build_shoe(C):
    A = ANKLE
    mb = MB()
    rings = []
    for s, w, zt in SHOE_ST:
        y = lerp(Y_HEEL, Y_TOE, s)
        zc, hz = (SOLE_TOP + zt) / 2, (zt - SOLE_TOP) / 2
        ring = []
        for j in range(16):
            cx, cz = se(TAU * j / 16, 3.0)
            ring.append(A + V((cx * w, y, zc + cz * hz)))
        rings.append(ring)
    loft(mb, rings, "shoes", pole0=A + V((0, Y_HEEL + 0.008, -0.052)), pole1=A + V((0, Y_TOE - 0.008, -0.075)))
    rings = []
    for s, w, zt in SHOE_ST:
        y = lerp(Y_HEEL + 0.009, Y_TOE - 0.012, s)
        ring = []
        for j in range(12):
            cx, cz = se(TAU * j / 12, 4.0)
            ring.append(A + V((cx * (w + 0.008), y, -0.1025 + cz * 0.0175)))
        rings.append(ring)
    loft(mb, rings, "white", pole0=A + V((0, Y_HEEL + 0.018, -0.1025)), pole1=A + V((0, Y_TOE - 0.02, -0.1025)))
    ellipsoid(mb, A + V((0, -0.117, -0.083)), (0.05, 0.034, 0.028), 10, 5, "white")
    for y in (-0.008, -0.042):
        s = (Y_HEEL - y) / (Y_HEEL - Y_TOE)
        zt = catmull([(k[0], k[2]) for k in SHOE_ST], s)[0]
        capsule(mb, A + V((-0.026, y, zt + 0.001)), A + V((0.026, y, zt + 0.001)), 0.0075, 0.0075, 6, "white",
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
    for k in ("smile", "open", "flat"):
        add(build_mouth(k, parts_c), mouth_center())
    for fn in (build_hair_spiky, build_hair_short, build_hair_long, build_hair_ponytail, build_hair_bun,
               build_hat_cap, build_hat_cowboy, build_hat_beanie, build_hat_santa,
               build_mustache_classic, build_mustache_handlebar, build_beard_full, build_glasses):
        add(fn(parts_c), NECK)
    pom, tip = build_hat_santa_pompom(parts_c)
    add(pom, tip)
    add(build_torso_overalls("torso_tee_overalls", TORSO_A, 2.4, parts_c), PELVIS)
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


def write_sockets(P, piv, eye_yaw):
    rel = lambda p: g(p - NECK)  # noqa: E731
    S = {
        "_about": "Big Head Ranch character sockets. Godot axes (Y up). Character faces +Z, its LEFT is +X. "
                  "Body positions are in character space (feet at y=0). *_in_head = offset from the neck joint "
                  "(= head node origin). Limb offsets are child joint relative to parent joint in rest pose.",
        "pelvis": g(PELVIS), "neck": g(NECK),
        "shoulder_l": g(SHOULDER), "shoulder_r": g(mirror_x(SHOULDER)),
        "hip_l": g(HIP), "hip_r": g(mirror_x(HIP)),
        "elbow_offset": g(ELBOW - SHOULDER), "wrist_offset": g(WRIST - ELBOW),
        "knee_offset": g(KNEE - HIP), "ankle_offset": g(ANKLE - KNEE),
        "elbow_l": g(ELBOW), "wrist_l": g(WRIST), "knee_l": g(KNEE), "ankle_l": g(ANKLE),
        "head_center_in_head": rel(HEAD_C),
        "head_radius": 0.3,
        "head_radii_xyz": [HEAD_R.x, HEAD_R.z, HEAD_R.y],
        "eye_l_in_head": rel(piv["eye"]), "eye_r_in_head": rel(mirror_x(piv["eye"])),
        "brow_l_in_head": rel(piv["brow"]), "brow_r_in_head": rel(mirror_x(piv["brow"])),
        "mouth_in_head": rel(piv["mouth_smile"]),
        "pompom_in_head": rel(piv["hat_santa_pompom"]),
        "eye_radius": EYE_R,
        "eye_yaw_deg_baked": round(math.degrees(eye_yaw), 2),
        "mirroring": "eye.glb and brow.glb are the character's LEFT (+X) side with their outward yaw baked in. "
                     "Right side = same mesh at the *_r position with scale.x = -1. Blink = scale eye on its local Y.",
        "attach": {
            "pelvis (torso space)": ["torso_tee_overalls", "torso_b_tee_overalls", "torso_sweater", "scarf"],
            "neck (head space, identity transform)": ["head", "hair_*", "hat_*", "mustache_*", "beard_full", "glasses"],
            "own pivot in head space": {"eye": "eye_l/r_in_head", "brow": "brow_l/r_in_head",
                                        "mouth_*": "mouth_in_head", "hat_santa_pompom": "pompom_in_head"},
            "shoulder_l/r": "upper_arm", "elbow (shoulder + elbow_offset)": "lower_arm",
            "wrist (elbow + wrist_offset)": "hand", "hip_l/r": "upper_leg", "knee (hip + knee_offset)": "lower_leg",
            "ankle (knee + ankle_offset)": "shoe"},
        "collision_hints": {
            "_note": "Suggested ragdoll shapes, local to each part's origin (Godot axes). Capsule height = total incl. caps.",
            "torso": {"shape": "capsule", "radius": 0.15, "height": 0.42, "center": [0, 0.15, 0]},
            "head": {"shape": "sphere", "radius": 0.29, "center": g(HEAD_C - NECK)},
            "upper_arm": {"shape": "capsule", "radius": 0.045, "height": 0.29, "center": [0, -0.1, 0]},
            "lower_arm": {"shape": "capsule", "radius": 0.036, "height": 0.262, "center": [0, -0.095, 0]},
            "hand": {"shape": "sphere", "radius": 0.058, "center": [0, -0.06, 0.004]},
            "upper_leg": {"shape": "capsule", "radius": 0.052, "height": 0.334, "center": [0, -0.115, 0]},
            "lower_leg": {"shape": "capsule", "radius": 0.047, "height": 0.304, "center": [0, -0.105, 0]},
            "shoe": {"shape": "box", "size": [0.12, 0.1, 0.24], "center": [0, -0.07, 0.027]}},
        "idle_pose_tip": "Arms hang straight down and the hands sit ~1 cm from the hips; roll the shoulders ~6 deg "
                         "outward (about the forward axis) for idle so the mittens never touch the pants.",
        "material_default_colors_srgb": PALETTE,
        "triangles": {name: tri_count(o) for name, o in sorted(P.items())},
    }
    default_set = ["head", "eye", "eye", "brow", "brow", "mouth_smile", "hair_spiky", "hat_cap",
                   "torso_tee_overalls", "upper_arm", "upper_arm", "lower_arm", "lower_arm", "hand", "hand",
                   "upper_leg", "upper_leg", "lower_leg", "lower_leg", "shoe", "shoe"]
    S["triangles_default_character_total"] = sum(tri_count(P[n]) for n in default_set)
    S["triangles_head_assembly_default"] = sum(tri_count(P[n]) for n in default_set[:8])
    with open(os.path.join(OUT_GLB, "sockets.json"), "w") as f:
        json.dump(S, f, indent=2)
    log("sockets.json written; default total tris", S["triangles_default_character_total"])
    return S


# ============================================================== assembly
def inst(P, name, loc, coll, parent=None, mirror=False, suffix=""):
    o = bpy.data.objects.new(name + suffix, P[name].data)
    o.location = loc
    if mirror:
        o.scale = (-1, 1, 1)
    coll.objects.link(o)
    if parent is not None:
        o.parent = parent
    return o


def assemble(P, piv, coll, offset, outfit, tag):
    root = bpy.data.objects.new("char_" + tag, None)
    root.location = offset
    coll.objects.link(root)
    objs = []
    A = lambda n, loc, m=False, s="": objs.append(inst(P, n, loc, coll, root, m, "." + tag + s))  # noqa: E731
    A(outfit["torso"], PELVIS)
    A("head", NECK)
    A("eye", piv["eye"], s="_l")
    A("eye", mirror_x(piv["eye"]), True, "_r")
    A("brow", piv["brow"], s="_l")
    A("brow", mirror_x(piv["brow"]), True, "_r")
    A(outfit.get("mouth", "mouth_smile"), piv["mouth_smile"])
    for n in outfit.get("head_items", []):
        A(n, piv[n])
    for n in outfit.get("body_items", []):
        A(n, PELVIS)
    for sx, s in ((1, "_l"), (-1, "_r")):
        m = lambda v: V((v.x * sx, v.y, v.z))  # noqa: E731
        A("upper_arm", m(SHOULDER), s=s)
        A("lower_arm", m(ELBOW), s=s)
        A("hand", m(WRIST), s=s)
        A("upper_leg", m(HIP), s=s)
        A("lower_leg", m(KNEE), s=s)
        A("shoe", m(ANKLE), s=s)
    return root, objs


def assemble_rig(P, piv, coll, offset, outfit, tag, pose):
    """Parent hierarchy like the Godot rig (each part's origin = its joint) and apply a test pose (deg XYZ)."""
    objs = []
    root = bpy.data.objects.new("rig_" + tag, None)
    root.location = offset
    coll.objects.link(root)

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
    torso = node(outfit["torso"], root, V(), PELVIS, "pelvis")
    head = node("head", torso, PELVIS, NECK, "neck")
    node("eye", head, NECK, piv["eye"], suffix="_l")
    node("eye", head, NECK, mirror_x(piv["eye"]), mirror=True, suffix="_r")
    node("brow", head, NECK, piv["brow"], suffix="_l")
    node("brow", head, NECK, mirror_x(piv["brow"]), mirror=True, suffix="_r")
    node(outfit.get("mouth", "mouth_smile"), head, NECK, piv["mouth_smile"])
    for n in outfit.get("head_items", []):
        node(n, head, NECK, piv[n])
    for n in outfit.get("body_items", []):
        node(n, torso, PELVIS, PELVIS)
    for sx, s in ((1, "_l"), (-1, "_r")):
        m = lambda v: V((v.x * sx, v.y, v.z))  # noqa: E731
        ua = node("upper_arm", torso, PELVIS, m(SHOULDER), "shoulder" + s, suffix=s)
        la = node("lower_arm", ua, m(SHOULDER), m(ELBOW), "elbow" + s, suffix=s)
        node("hand", la, m(ELBOW), m(WRIST), "wrist" + s, suffix=s)
        ul = node("upper_leg", torso, PELVIS, m(HIP), "hip" + s, suffix=s)
        ll = node("lower_leg", ul, m(HIP), m(KNEE), "knee" + s, suffix=s)
        node("shoe", ll, m(KNEE), m(ANKLE), "ankle" + s, suffix=s)
    return root, objs


TEST_POSE = {
    "neck": (10, 12, -14), "pelvis": (0, 0, 0),
    "shoulder_l": (-25, -70, 0), "elbow_l": (-85, 0, 0), "wrist_l": (-20, 0, 0),
    "shoulder_r": (-60, 15, 0), "elbow_r": (-50, 0, 0), "wrist_r": (25, 0, 0),
    "hip_l": (-50, 0, -8), "knee_l": (75, 0, 0), "ankle_l": (-25, 0, 0),
    "hip_r": (18, 0, 6), "knee_r": (30, 0, 0), "ankle_r": (15, 0, 0),
}


def recolor(objs, overrides, tag):
    """Object-level material overrides (preview only; exported parts keep the canonical materials)."""
    cache = {}
    for o in objs:
        for slot in o.material_slots:
            base = slot.material
            if base and base.name in overrides:
                key = base.name
                if key not in cache:
                    m = base.copy()
                    m.name = "%s_%s" % (tag, key)
                    r, g_, b = hex_lin(overrides[key])
                    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (r, g_, b, 1)
                    m.diffuse_color = (r, g_, b, 1)
                    cache[key] = m
                slot.link = "OBJECT"
                slot.material = cache[key]


# ============================================================== rendering
def look_at(obj, target):
    d = V(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup_stage():
    sc = bpy.context.scene
    stage = new_coll("Stage")
    sc.render.engine = "BLENDER_EEVEE"
    try:
        sc.eevee.taa_render_samples = 48
    except Exception:
        pass
    try:
        sc.view_settings.view_transform = "Standard"
    except Exception:
        try:
            sc.view_settings.view_transform = "AgX"
        except Exception:
            pass
    world = bpy.data.worlds.new("pastel")
    sc.world = world
    bg = world.node_tree.nodes.get("Background")
    r, g_, b = hex_lin("#D9ECF5")
    bg.inputs[0].default_value = (r, g_, b, 1)
    bg.inputs[1].default_value = 0.42
    # ground
    me = bpy.data.meshes.new("ground")
    me.from_pydata([(-12, -12, 0), (12, -12, 0), (12, 12, 0), (-12, 12, 0)], [], [(0, 1, 2, 3)])
    gm = bpy.data.materials.new("preview_ground")
    gr = hex_lin("#F4E6D6")
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*gr, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    me.materials.append(gm)
    ground = bpy.data.objects.new("ground", me)
    stage.objects.link(ground)

    def light(name, loc, energy, size, color="#FFFFFF"):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = hex_lin(color)
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        stage.objects.link(lo)
        look_at(lo, (0, 0, 0.8))
        return lo
    light("key", (-2.6, -3.2, 3.6), 260, 3.0, "#FFF4E8")
    light("fill", (3.2, -2.4, 1.6), 110, 3.5, "#E8F0FF")
    light("rim", (0.5, 3.5, 3.2), 220, 2.5, "#FFFFFF")
    light("top", (0, 0, 5), 60, 4.0)
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    stage.objects.link(cam)
    sc.camera = cam
    return stage, ground, cam


def render(cam, loc, target, path, res=(900, 1200), lens=70, ortho=None):
    sc = bpy.context.scene
    cam.location = loc
    look_at(cam, target)
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    log("rendered", os.path.basename(path))


def contact_sheet(P, piv, coll):
    combos = [
        ("cap + spiky", ["hair_spiky", "hat_cap"], "mouth_smile"),
        ("spiky", ["hair_spiky"], "mouth_smile"),
        ("short", ["hair_short"], "mouth_smile"),
        ("long", ["hair_long"], "mouth_smile"),
        ("ponytail", ["hair_ponytail"], "mouth_smile"),
        ("bun", ["hair_bun"], "mouth_flat"),
        ("cowboy", ["hair_short", "hat_cowboy"], "mouth_smile"),
        ("beanie", ["hair_long", "hat_beanie"], "mouth_smile"),
        ("santa", ["hair_spiky", "hat_santa", "hat_santa_pompom"], "mouth_open"),
        ("glasses + classic", ["hair_short", "glasses", "mustache_classic"], "mouth_smile"),
        ("handlebar", ["hair_ponytail", "mustache_handlebar"], "mouth_open"),
        ("beard", ["hair_spiky", "hat_cap", "beard_full", "mustache_classic"], "mouth_flat"),
    ]
    cols = 4
    sp = 0.95
    roots = []
    dark = MATS["dark"]
    for i, (label, items, mouth) in enumerate(combos):
        cx = (i % cols - (cols - 1) / 2) * sp
        cz = (1 - i // cols) * 1.12 + 1.05
        root = bpy.data.objects.new("sheet_%02d" % i, None)
        root.location = (cx, 0, cz)
        root.rotation_euler = (0, 0, math.radians(22))
        coll.objects.link(root)
        roots.append(root)
        tag = ".s%02d" % i
        for n, loc, m, s in [("head", NECK, False, ""), ("eye", piv["eye"], False, "_l"),
                             ("eye", mirror_x(piv["eye"]), True, "_r"), ("brow", piv["brow"], False, "_l"),
                             ("brow", mirror_x(piv["brow"]), True, "_r"), (mouth, piv["mouth_smile"], False, "")] + \
                [(n, piv[n], False, "") for n in items]:
            inst(P, n, loc - NECK, coll, root, m, tag + s)
        td = bpy.data.curves.new("label%02d" % i, "FONT")
        td.body = label
        td.size = 0.075
        td.align_x = "CENTER"
        td.materials.append(dark)
        to = bpy.data.objects.new("label%02d" % i, td)
        to.location = (cx, -0.4, cz - 0.08)
        to.rotation_euler = (math.radians(90), 0, 0)
        coll.objects.link(to)
    return roots


def main():
    parts_c, P, piv, eye_yaw = build_all()
    if DO_EXPORT:
        export_parts(P)
    S = write_sockets(P, piv, eye_yaw)
    parts_c.hide_render = True
    # assemble
    def_c = new_coll("Default character")
    b_c = new_coll("Preset B")
    sheet_c = new_coll("Contact sheet")
    assemble(P, piv, def_c, (0, 0, 0), {"torso": "torso_tee_overalls", "head_items": ["hair_spiky", "hat_cap"]}, "def")
    _, bobjs = assemble(P, piv, b_c, (1.2, 0, 0), {"torso": "torso_b_tee_overalls",
                                                    "head_items": ["hair_long", "hat_beanie", "mustache_classic"],
                                                    "body_items": ["scarf"]}, "B")
    recolor(bobjs, {"hair": "#E3B868", "shirt": "#7FB7A4", "pants": "#B5523B", "hat": "#C4405A",
                    "skin": "#D99A72", "shoes": "#5A6B8C", "accent": "#F3D36B", "accent2": "#B23A48"}, "B")
    xmas_c = new_coll("Christmas variant")
    _, xobjs = assemble(P, piv, xmas_c, (-1.2, 0, 0), {"torso": "torso_sweater", "mouth": "mouth_open",
                                                        "head_items": ["hair_short", "hat_santa", "hat_santa_pompom",
                                                                       "glasses", "beard_full", "mustache_handlebar"]},
                        "X")
    recolor(xobjs, {"shirt": "#3F8F5A", "accent": "#D7263D", "hair": "#EDEDED", "pants": "#6A4A3A",
                    "shoes": "#3A3A44"}, "X")
    pose_c = new_coll("Pose test (rig hierarchy)")
    assemble_rig(P, piv, pose_c, (0, 1.6, 0), {"torso": "torso_tee_overalls", "head_items": ["hair_spiky", "hat_cap"]},
                 "pose", TEST_POSE)
    contact_sheet(P, piv, sheet_c)
    stage, ground, cam = setup_stage()
    # tidy viewport when the .blend is opened (render visibility is driven separately below)
    parts_c.hide_viewport = True
    sheet_c.hide_viewport = True
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    log("saved", OUT_BLEND)
    if not DO_RENDER:
        return
    os.makedirs(OUT_REN, exist_ok=True)

    def show(*cs):
        for c in (def_c, b_c, sheet_c, xmas_c, pose_c):
            c.hide_render = c not in cs
    want = lambda k: (not ONLY_RENDER) or k in ONLY_RENDER  # noqa: E731
    tgt = V((0, 0, 0.78))
    if want("front"):
        show(def_c)
        ground.hide_render = False
        render(cam, (0, -4.6, 0.95), tgt, os.path.join(OUT_REN, "default_front.png"))
    if want("34"):
        show(def_c)
        a = math.radians(38)
        render(cam, tgt + V((math.sin(a) * 4.6, -math.cos(a) * 4.6, 0.45)), tgt,
               os.path.join(OUT_REN, "default_three_quarter.png"))
    if want("side"):
        show(def_c)
        render(cam, tgt + V((4.6, 0, 0.3)), tgt, os.path.join(OUT_REN, "default_side.png"))
    if want("b34"):
        show(b_c)
        tb = tgt + V((1.2, 0, 0))
        a = math.radians(-35)
        render(cam, tb + V((math.sin(a) * 4.6, -math.cos(a) * 4.6, 0.45)), tb,
               os.path.join(OUT_REN, "presetB_three_quarter.png"))
    if want("both"):
        show(def_c, b_c)
        tb = tgt + V((0.6, 0, 0))
        a = math.radians(20)
        render(cam, tb + V((math.sin(a) * 6.0, -math.cos(a) * 6.0, 0.8)), tb,
               os.path.join(OUT_REN, "default_and_presetB.png"), res=(1400, 1000))
    if want("back"):
        show(def_c)
        a = math.radians(150)
        render(cam, tgt + V((math.sin(a) * 4.6, -math.cos(a) * 4.6, 0.6)), tgt,
               os.path.join(OUT_REN, "default_back.png"))
    if want("lineup"):
        show(def_c, b_c, xmas_c)
        a = math.radians(12)
        render(cam, tgt + V((math.sin(a) * 7.2, -math.cos(a) * 7.2, 0.9)), tgt,
               os.path.join(OUT_REN, "lineup_default_presetB_christmas.png"), res=(1600, 1000))
    if want("pose"):
        show(pose_c)
        tp = tgt + V((0, 1.6, 0))
        for nm, a in (("pose_test_front.png", 30), ("pose_test_back.png", 200)):
            a = math.radians(a)
            render(cam, tp + V((math.sin(a) * 4.0, -math.cos(a) * 4.0, 0.5)), tp, os.path.join(OUT_REN, nm))
    if want("sheet"):
        show(sheet_c)
        ground.hide_render = True
        render(cam, (0, -6, 1.42), (0, 0, 1.42), os.path.join(OUT_REN, "contact_sheet_hair_hats.png"),
               res=(1800, 1500), ortho=4.1)
        ground.hide_render = False
    log("done")


main()
