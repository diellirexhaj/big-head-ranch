"""Geometry helpers for the Big Head Ranch character (Blender 5.x, bmesh based).

Everything here builds closed, smooth-shaded low-poly meshes procedurally.
Conventions: Blender Z-up, character faces -Y, character's LEFT is +X.
Azimuth `ph` used by head helpers: 0 = front (-Y), +pi/2 = character left (+X), pi = back.
"""
import math
import bpy
import bmesh
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree

TAU = math.tau

# ---------------------------------------------------------------- materials
PALETTE = {
    # name: sRGB hex (preview / default colors; recolored in Godot by name)
    "skin":    "#F7C6A3",
    "hair":    "#5B3A29",
    "shirt":   "#F2C14E",
    "pants":   "#4F7DB8",
    "shoes":   "#E0584A",
    "hat":     "#2E8C7E",
    "accent":  "#F28C28",
    "accent2": "#FFF1D6",
    "white":   "#FCFBF7",
    "dark":    "#3A2328",
    "pupil":   "#1D1A26",
    "glass":   "#BFE6F5",
    "red":     "#D7263D",
}
MATS = {}


def hex_lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def make_material(name, hexcol, rough=0.7, alpha=1.0, spec=0.25):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    r, g, b = hex_lin(hexcol)
    m.diffuse_color = (r, g, b, alpha)
    m.use_backface_culling = True  # glTF doubleSided = false; every mesh is closed with outward normals
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1)
    bsdf.inputs["Roughness"].default_value = rough
    for key in ("Specular IOR Level", "Specular"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = spec
            break
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            pass
    return m


def make_materials():
    for name, col in PALETTE.items():
        if name == "glass":
            MATS[name] = make_material(name, col, rough=0.08, alpha=0.35, spec=0.6)
        elif name in ("pupil", "white"):
            MATS[name] = make_material(name, col, rough=0.25, spec=0.5)
        else:
            MATS[name] = make_material(name, col)
    return MATS


# ---------------------------------------------------------------- mesh builder
class MB:
    """Collects geometry into one bmesh; materials referenced by name."""

    def __init__(self):
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def vert(self, co):
        return self.bm.verts.new(co)

    def face(self, verts, mat):
        f = self.bm.faces.new(verts)
        f.material_index = self.mi(mat)
        f.smooth = True
        return f


def _mat_of(mat, verts):
    if callable(mat):
        c = V()
        for v in verts:
            c += v.co
        return mat(c / len(verts))
    return mat


def loft(mb, rings, mat, pole0=None, pole1=None, cap0=False, cap1=False, closed=True, loop=False):
    """Skin a list of point rings (same count). Optional pole fans / n-gon caps."""
    R = [[mb.vert(p) for p in ring] for ring in rings]
    n = len(rings[0])
    jr = range(n) if closed else range(n - 1)
    L = len(R)
    for i in (range(L) if loop else range(L - 1)):
        a, b = R[i], R[(i + 1) % L]
        for j in jr:
            j1 = (j + 1) % n
            q = [a[j], a[j1], b[j1], b[j]]
            mb.face(q, _mat_of(mat, q))
    if pole0 is not None:
        pv = mb.vert(pole0)
        for j in jr:
            j1 = (j + 1) % n
            t = [pv, R[0][j1], R[0][j]]
            mb.face(t, _mat_of(mat, t))
    elif cap0 and closed:
        mb.face(list(reversed(R[0])), _mat_of(mat, R[0]))
    if pole1 is not None:
        pv = mb.vert(pole1)
        for j in jr:
            j1 = (j + 1) % n
            t = [pv, R[-1][j], R[-1][j1]]
            mb.face(t, _mat_of(mat, t))
    elif cap1 and closed:
        mb.face(list(R[-1]), _mat_of(mat, R[-1]))
    return R


def perp_frame(d):
    d = d.normalized()
    a = V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0))
    u = a.cross(d).normalized()
    v = d.cross(u)
    return u, v


def ellipsoid(mb, c, r, segs, rings, mat, rot=None):
    rot = rot if rot is not None else Matrix.Identity(3)
    c = V(c)
    out = []
    for i in range(1, rings):
        th = math.pi * i / rings
        ring = []
        for j in range(segs):
            ph = TAU * j / segs
            p = V((r[0] * math.sin(th) * math.sin(ph), -r[1] * math.sin(th) * math.cos(ph), r[2] * math.cos(th)))
            ring.append(c + rot @ p)
        out.append(ring)
    return loft(mb, out, mat, pole0=c + rot @ V((0, 0, r[2])), pole1=c + rot @ V((0, 0, -r[2])))


def lathe(mb, base, axis, profile, segs, mat, sx=1.0, sy=1.0, frame=None):
    """profile: list of (h, r) along axis. r == 0 at an end -> pole."""
    d = V(axis).normalized()
    u, v = frame if frame else perp_frame(d)
    base = V(base)
    prof = list(profile)
    pole0 = pole1 = None
    if prof[0][1] == 0:
        pole0 = base + d * prof[0][0]
        prof = prof[1:]
    if prof[-1][1] == 0:
        pole1 = base + d * prof[-1][0]
        prof = prof[:-1]
    rings = []
    for h, r in prof:
        c = base + d * h
        rings.append([c + (u * math.cos(TAU * j / segs) * sx + v * math.sin(TAU * j / segs) * sy) * r
                      for j in range(segs)])
    return loft(mb, rings, mat, pole0=pole0, pole1=pole1, cap0=pole0 is None, cap1=pole1 is None)


def capsule(mb, p0, p1, r0, r1, segs, mat, cap_rings=4, mid=1, cap_rings1=None):
    p0, p1 = V(p0), V(p1)
    d = p1 - p0
    L = d.length
    cr1 = cap_rings if cap_rings1 is None else cap_rings1
    prof = []
    for k in range(cap_rings + 1):
        a = (math.pi / 2) * k / cap_rings
        prof.append((-r0 * math.cos(a), r0 * math.sin(a)))
    for k in range(1, mid):
        t = k / mid
        prof.append((L * t, r0 + (r1 - r0) * t))
    for k in range(cr1, -1, -1):
        a = (math.pi / 2) * k / cr1
        prof.append((L + r1 * math.cos(a), r1 * math.sin(a)))
    return lathe(mb, p0, d, prof, segs, mat)


def sweep(mb, path, radii, segs, mat, hints=None, up0=None, cap=True, round_ends=0.7):
    """Tube along a polyline. radii: float or (ra, rb) per point; ra along N (hint), rb along B."""
    path = [V(p) for p in path]
    n = len(path)
    T = []
    for i in range(n):
        if i == 0:
            t = path[1] - path[0]
        elif i == n - 1:
            t = path[-1] - path[-2]
        else:
            t = path[i + 1] - path[i - 1]
        T.append(t.normalized())
    frames = []
    if hints is None:
        if up0 is not None:
            N = V(up0) - T[0] * V(up0).dot(T[0])
            N.normalize()
        else:
            N, _ = perp_frame(T[0])
        for i in range(n):
            N = N - T[i] * N.dot(T[i])
            N.normalize()
            frames.append((N.copy(), T[i].cross(N)))
    else:
        for i in range(n):
            h = V(hints[i])
            N = h - T[i] * h.dot(T[i])
            N.normalize()
            frames.append((N, T[i].cross(N)))
    rr = [(r, r) if not isinstance(r, (tuple, list)) else tuple(r) for r in radii]
    rings = []
    for i in range(n):
        N, B = frames[i]
        ra, rb = rr[i]
        rings.append([path[i] + N * math.cos(TAU * j / segs) * ra + B * math.sin(TAU * j / segs) * rb
                      for j in range(segs)])
    pole0 = pole1 = None
    if cap:
        pole0 = path[0] - T[0] * max(min(rr[0]), 0.0005) * round_ends
        pole1 = path[-1] + T[-1] * max(min(rr[-1]), 0.0005) * round_ends
    return loft(mb, rings, mat, pole0=pole0, pole1=pole1)


def ring_tube(mb, centers, outs, ups, ro, ru, segs, mat):
    """Closed tube loop (torus-like) along a closed path."""
    n = len(centers)
    ro = ro if isinstance(ro, (list, tuple)) else [ro] * n
    ru = ru if isinstance(ru, (list, tuple)) else [ru] * n
    rings = []
    for C, O, U, a, b in zip(centers, outs, ups, ro, ru):
        rings.append([C + O * math.cos(TAU * k / segs) * a + U * math.sin(TAU * k / segs) * b for k in range(segs)])
    return loft(mb, rings, mat, loop=True)


def shell_patch(mb, outer, inner, mat):
    """Closed solid from two matching grids (rows x cols) of points."""
    rows, cols = len(outer), len(outer[0])
    O = [[mb.vert(p) for p in row] for row in outer]
    I = [[mb.vert(p) for p in row] for row in inner]
    for i in range(rows - 1):
        for j in range(cols - 1):
            q = [O[i][j], O[i][j + 1], O[i + 1][j + 1], O[i + 1][j]]
            mb.face(q, _mat_of(mat, q))
            q = [I[i][j], I[i + 1][j], I[i + 1][j + 1], I[i][j + 1]]
            mb.face(q, _mat_of(mat, q))
    P = ([(0, j) for j in range(cols - 1)] + [(i, cols - 1) for i in range(rows - 1)]
         + [(rows - 1, j) for j in range(cols - 1, 0, -1)] + [(i, 0) for i in range(rows - 1, 0, -1)])
    for k in range(len(P)):
        a, b = P[k], P[(k + 1) % len(P)]
        q = [O[b[0]][b[1]], O[a[0]][a[1]], I[a[0]][a[1]], I[b[0]][b[1]]]
        mb.face(q, _mat_of(mat, q))


def se(a, e):
    """Superellipse unit point for angle a and exponent e."""
    c, s = math.cos(a), math.sin(a)
    return (math.copysign(abs(c) ** (2 / e), c), math.copysign(abs(s) ** (2 / e), s))


def catmull(keys, x):
    """keys: list of tuples (x, v1, v2, ...) sorted by x. Returns interpolated values at x."""
    if x <= keys[0][0]:
        return list(keys[0][1:])
    if x >= keys[-1][0]:
        return list(keys[-1][1:])
    for k in range(len(keys) - 1):
        if keys[k][0] <= x <= keys[k + 1][0]:
            break
    t = (x - keys[k][0]) / (keys[k + 1][0] - keys[k][0])
    p0 = keys[max(k - 1, 0)]
    p1, p2 = keys[k], keys[k + 1]
    p3 = keys[min(k + 2, len(keys) - 1)]
    out = []
    for i in range(1, len(p1)):
        a, b, c, d = p0[i], p1[i], p2[i], p3[i]
        out.append(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
    return out


def lerp(a, b, t):
    return a + (b - a) * t


def smooth_keys(keys, x):
    """Piecewise-linear interpolation with smoothstep blending; keys [(x, v)]."""
    if x <= keys[0][0]:
        return keys[0][1]
    for k in range(len(keys) - 1):
        x0, v0 = keys[k]
        x1, v1 = keys[k + 1]
        if x0 <= x <= x1:
            t = (x - x0) / (x1 - x0)
            t = t * t * (3 - 2 * t)
            return v0 + (v1 - v0) * t
    return keys[-1][1]


# ---------------------------------------------------------------- normals / finishing
def fix_normals(bm):
    """Make every connected island's winding consistent and outward (signed volume)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    seen = set()
    for f in bm.faces:
        if f in seen:
            continue
        stack = [f]
        island = []
        seen.add(f)
        while stack:
            g = stack.pop()
            island.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        stack.append(h)
        cen = V()
        cnt = 0
        for g in island:
            for v in g.verts:
                cen += v.co
                cnt += 1
        cen /= max(cnt, 1)
        vol = 0.0
        for g in island:
            vs = [v.co - cen for v in g.verts]
            for k in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[k].cross(vs[k + 1]))
        if vol < 0:
            bmesh.ops.reverse_faces(bm, faces=island)


def finish(mb, name, pivot, coll, sharp_deg=75):
    bm = mb.bm
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    fix_normals(bm)
    pv = V(pivot)
    for v in bm.verts:
        v.co -= pv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mb.mats:
        me.materials.append(MATS[m])
    try:
        me.set_sharp_from_angle(angle=math.radians(sharp_deg))
    except Exception as ex:  # pragma: no cover
        print("set_sharp_from_angle failed", ex)
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    return obj


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def bvh_from_mb(mb):
    mb.bm.normal_update()
    return BVHTree.FromBMesh(mb.bm)


def cast_out(bvh, origin, direction):
    """Ray from inside a closed surface outward; returns (hit, outward normal)."""
    d = V(direction).normalized()
    hit, n, _i, _d = bvh.ray_cast(V(origin), d)
    if hit is None:
        return None, None
    if n.dot(d) < 0:
        n = -n
    return hit, n
