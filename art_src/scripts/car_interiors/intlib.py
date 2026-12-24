"""Big Head Ranch - car interiors: the modelling kit (geometry helpers + exporting).

Everything is built in VEHICLE SPACE (see bodies.py): metres, +Y forward, +X right, +Z up.
A Builder collects coloured flat-faced pieces into named parts:
    static        everything that never moves: ONE mesh, vertex colours, one material
    glow          dial faces, radio display: its own mesh, lights up at night in the game
    dome          the lens of the roof lamp (lights up when a door opens at night)
    wheel         steering wheel: origin at the hub, local +Y = down the column, away from the driver
    needle_speed  / needle_fuel: origin at the needle pivot, local -Y = out of the dial
The colour of a face is baked: its tone, a little light from above / from the driver's side, a little
darkness near the floor and a small random step per facet - so the shapes still read in the shade of the
roof, where the toon shader has no light to shade them with.
"""
import bpy, bmesh, math, random, os, json
from mathutils import Vector, Matrix
from contextlib import contextmanager

FAKE_LIGHT = Vector((0.12, -0.42, 0.9)).normalized()


def hexc(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# ------------------------------------------------------------------ 2D outline helpers
def area2(poly):
    s = 0.0
    for i in range(len(poly)):
        a = poly[i]
        b = poly[(i + 1) % len(poly)]
        s += a[0] * b[1] - b[0] * a[1]
    return s * 0.5


def inset(poly, d):
    """Moves every edge of an outline inward by d (mitred corners)."""
    n = len(poly)
    sgn = 1.0 if area2(poly) > 0 else -1.0
    out = []
    for i in range(n):
        p0 = Vector(poly[i - 1])
        p1 = Vector(poly[i])
        p2 = Vector(poly[(i + 1) % n])
        e0 = (p1 - p0)
        e1 = (p2 - p1)
        if e0.length < 1e-9 or e1.length < 1e-9:
            out.append((p1.x, p1.y))
            continue
        e0.normalize()
        e1.normalize()
        n0 = Vector((-e0.y, e0.x)) * sgn
        n1 = Vector((-e1.y, e1.x)) * sgn
        m = n0 + n1
        if m.length < 1e-6:
            out.append((p1.x + n0.x * d, p1.y + n0.y * d))
            continue
        m.normalize()
        k = d / max(m.dot(n0), 0.35)
        out.append((p1.x + m.x * k, p1.y + m.y * k))
    return out


def rounded(poly, radii, seg=2):
    """Rounds the corners of an outline. radii: one number or one per corner (0 = keep sharp)."""
    n = len(poly)
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * n
    out = []
    for i in range(n):
        p = Vector(poly[i])
        a = Vector(poly[i - 1])
        b = Vector(poly[(i + 1) % n])
        r = radii[i]
        if r <= 0.0:
            out.append((p.x, p.y))
            continue
        u = a - p
        v = b - p
        lu, lv = u.length, v.length
        if lu < 1e-9 or lv < 1e-9:
            out.append((p.x, p.y))
            continue
        u /= lu
        v /= lv
        ang = math.acos(max(-1.0, min(1.0, u.dot(v))))
        t = r / max(math.tan(ang * 0.5), 0.05)
        t = min(t, lu * 0.45, lv * 0.45)
        s = p + u * t
        e = p + v * t
        for k in range(seg + 1):
            f = k / seg
            q = s.lerp(p, f).lerp(p.lerp(e, f), f)
            out.append((q.x, q.y))
    return out


def rect(a0, a1, b0, b1):
    return [(a0, b0), (a1, b0), (a1, b1), (a0, b1)]


def circle(r, n, a0=0.0):
    return [(math.cos(a0 + i * math.tau / n) * r, math.sin(a0 + i * math.tau / n) * r) for i in range(n)]


X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))


def frame(origin, u, v):
    """4x4 with local x = u, local y = v, local z = u x v, at origin."""
    u = Vector(u).normalized()
    v = Vector(v).normalized()
    w = u.cross(v).normalized()
    v = w.cross(u).normalized()
    m = Matrix((u, v, w)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


class Builder:
    def __init__(self, seed=7, floor_z=0.35, jitter=0.035):
        self.parts = {}
        self.origins = {}
        self.cur = 'static'
        self.stack = [Matrix.Identity(4)]
        self.rng = random.Random(seed)
        self.floor_z = floor_z
        self.jitter = jitter
        self.flat_light = False     # True = no baked light (dial faces)

    # ---------------------------------------------------------------- parts and transforms
    def part(self, name, origin=None):
        """Switch part. A moving part gets `origin` (4x4 in vehicle space); its pieces are then given in ITS space."""
        self.cur = name
        if name not in self.parts:
            self.parts[name] = {'v': [], 'f': [], 'c': []}
            self.origins[name] = origin.copy() if origin is not None else Matrix.Identity(4)
        return self

    @contextmanager
    def at(self, m):
        self.stack.append(self.stack[-1] @ m)
        try:
            yield
        finally:
            self.stack.pop()

    def move(self, x=0.0, y=0.0, z=0.0):
        return self.at(Matrix.Translation(Vector((x, y, z))))

    # ---------------------------------------------------------------- emitting
    def _shade(self, col, n_world, c_world, plain):
        if plain or self.flat_light:
            return col
        k = 0.80 + 0.26 * max(-1.0, min(1.0, n_world.dot(FAKE_LIGHT)))
        low = max(0.0, min(1.0, (c_world.z - self.floor_z) / 0.55))
        k *= 0.80 + 0.20 * low
        k *= 1.0 + (self.rng.random() - 0.5) * 2.0 * self.jitter
        return tuple(max(0.0, min(1.0, c * k)) for c in col)

    def emit(self, bm, col, closed=True, facing=None, plain=False, colfn=None):
        """Adds a small bmesh piece to the current part. closed: normals are worked out to point outward.
        facing: for an open piece, the direction (in piece space) its faces must look at.
        colfn(centre, normal) -> colour or None, in piece space, overrides col per face."""
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        if closed:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        M = self.stack[-1]
        N = M.to_3x3()
        P = self.origins[self.cur]
        PN = P.to_3x3()
        part = self.parts[self.cur]
        base = len(part['v'])
        bm.verts.index_update()
        for v in bm.verts:
            part['v'].append(M @ v.co)
        for f in bm.faces:
            idx = [base + v.index for v in f.verts]
            n = f.normal.copy()
            if facing is not None and n.dot(Vector(facing)) < 0.0:
                idx.reverse()
                n = -n
            c = f.calc_center_median()
            fc = col
            if colfn is not None:
                alt = colfn(c, n)
                if alt is not None:
                    fc = alt
            nw = (PN @ (N @ n)).normalized()
            cw = P @ (M @ c)
            part['f'].append(idx)
            part['c'].append(self._shade(fc, nw, cw, plain))
        bm.free()

    # ---------------------------------------------------------------- primitives
    def loft(self, sections, col, caps=True, closed_ring=True, **kw):
        """Sections: lists of 3D points (same count each), joined with quads; first and last capped."""
        bm = bmesh.new()
        rings = [[bm.verts.new(Vector(p)) for p in s] for s in sections]
        n = len(rings[0])
        for a, b in zip(rings[:-1], rings[1:]):
            rng_n = n if closed_ring else n - 1
            for i in range(rng_n):
                j = (i + 1) % n
                try:
                    bm.faces.new((a[i], a[j], b[j], b[i]))
                except ValueError:
                    pass
        if caps:
            for r in (rings[0], rings[-1]):
                try:
                    bm.faces.new(r)
                except ValueError:
                    pass
        self.emit(bm, col, closed=caps and closed_ring, **kw)

    def extrude(self, outline, origin, u, v, t0, t1, col, bevel=0.0, **kw):
        """A 2D outline (a, b) laid out as origin + u*a + v*b and pushed along u x v from t0 to t1.
        bevel > 0 chamfers both ends."""
        u = Vector(u).normalized()
        v = Vector(v).normalized()
        w = u.cross(v).normalized()
        o = Vector(origin)

        def ring(pts, t):
            return [o + u * p[0] + v * p[1] + w * t for p in pts]
        if bevel > 0.0 and abs(t1 - t0) > bevel * 2.2:
            sgn = 1.0 if t1 > t0 else -1.0
            small = inset(outline, bevel)
            secs = [ring(small, t0), ring(outline, t0 + bevel * sgn), ring(outline, t1 - bevel * sgn), ring(small, t1)]
        else:
            secs = [ring(outline, t0), ring(outline, t1)]
        self.loft(secs, col, **kw)

    def prism(self, outline_yz, x0, x1, col, bevel=0.0, **kw):
        """Side outline (y, z) pushed across the car from x0 to x1."""
        self.extrude(outline_yz, (0, 0, 0), Y, Z, x0, x1, col, bevel, **kw)

    def prism_y(self, outline_xz, y0, y1, col, bevel=0.0, **kw):
        """Cross outline (x, z) pushed along the car from y0 to y1."""
        self.extrude([(p[1], p[0]) for p in outline_xz], (0, 0, 0), Z, X, y0, y1, col, bevel, **kw)

    def prism_z(self, outline_xy, z0, z1, col, bevel=0.0, **kw):
        """Plan outline (x, y) pushed up from z0 to z1."""
        self.extrude(outline_xy, (0, 0, 0), X, Y, z0, z1, col, bevel, **kw)

    def rbox(self, x0, x1, y0, y1, z0, z1, col, b=0.01, seg=1, **kw):
        """A box with every edge chamfered (b) - nothing in a cabin has a knife edge."""
        b = min(b, abs(x1 - x0) * 0.3, abs(y1 - y0) * 0.3, abs(z1 - z0) * 0.3)
        outline = rounded(rect(min(y0, y1), max(y0, y1), min(z0, z1), max(z0, z1)), b * 1.6, seg) if b > 0 else rect(y0, y1, z0, z1)
        self.prism(outline, x0, x1, col, bevel=b, **kw)

    def cyl(self, p0, p1, r0, col, r1=None, n=10, caps=True, **kw):
        p0 = Vector(p0)
        p1 = Vector(p1)
        r1 = r0 if r1 is None else r1
        d = (p1 - p0).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a)
        s0 = [p0 + (a * math.cos(i * math.tau / n) + b * math.sin(i * math.tau / n)) * r0 for i in range(n)]
        s1 = [p1 + (a * math.cos(i * math.tau / n) + b * math.sin(i * math.tau / n)) * r1 for i in range(n)]
        self.loft([s0, s1], col, caps=True, **kw)

    def tube(self, pts, r, col, n=6, caps=True, radii=None, **kw):
        """A round bar along a path of points (mitred bends)."""
        pts = [Vector(p) for p in pts]
        secs = []
        prev_a = None
        for i, p in enumerate(pts):
            if i == 0:
                d = pts[1] - pts[0]
            elif i == len(pts) - 1:
                d = pts[-1] - pts[-2]
            else:
                d = (pts[i + 1] - p).normalized() + (p - pts[i - 1]).normalized()
            d.normalize()
            if prev_a is None:
                a = d.orthogonal().normalized()
            else:
                a = (prev_a - d * prev_a.dot(d))
                a = a.normalized() if a.length > 1e-6 else d.orthogonal().normalized()
            prev_a = a
            bb = d.cross(a)
            rr = radii[i] if radii else r
            secs.append([p + (a * math.cos(k * math.tau / n) + bb * math.sin(k * math.tau / n)) * rr for k in range(n)])
        self.loft(secs, col, caps=caps, **kw)

    def torus(self, R, r, col, nseg=16, nring=6, squash=1.0, colfn=None, **kw):
        """A ring in the local XZ plane (axis = local Y). squash < 1 flattens the tube along the axis."""
        bm = bmesh.new()
        rings = []
        for i in range(nseg):
            a = i * math.tau / nseg
            c = Vector((math.cos(a) * R, 0.0, math.sin(a) * R))
            out = Vector((math.cos(a), 0.0, math.sin(a)))
            ring = []
            for k in range(nring):
                b = k * math.tau / nring + math.pi / nring
                ring.append(bm.verts.new(c + out * (math.cos(b) * r) + Y * (math.sin(b) * r * squash)))
            rings.append(ring)
        for i in range(nseg):
            a = rings[i]
            b = rings[(i + 1) % nseg]
            for k in range(nring):
                bm.faces.new((a[k], a[(k + 1) % nring], b[(k + 1) % nring], b[k]))
        self.emit(bm, col, closed=True, colfn=colfn, **kw)

    def ball(self, c, r, col, sub=1, scale=(1, 1, 1), **kw):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
        for v in bm.verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + Vector(c)
        self.emit(bm, col, closed=True, **kw)

    def poly(self, pts, col, facing, **kw):
        """One flat face (any number of corners) that looks toward `facing`."""
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(Vector(p)) for p in pts])
        self.emit(bm, col, closed=False, facing=facing, **kw)

    def disc(self, c, normal, r, col, n=12, up=None, **kw):
        """A flat round face at c looking along normal."""
        c = Vector(c)
        nrm = Vector(normal).normalized()
        a = (Vector(up) if up is not None else nrm.orthogonal()).normalized()
        a = (a - nrm * a.dot(nrm)).normalized()
        b = nrm.cross(a)
        self.poly([c + (a * math.cos(i * math.tau / n) + b * math.sin(i * math.tau / n)) * r for i in range(n)], col, nrm, **kw)

    def ring_flat(self, c, normal, r0, r1, col, n=12, lift=0.0, **kw):
        """A flat annulus (dial bezel) at c looking along normal."""
        c = Vector(c)
        nrm = Vector(normal).normalized()
        a = nrm.orthogonal().normalized()
        b = nrm.cross(a)
        bm = bmesh.new()
        inner = [bm.verts.new(c + nrm * lift + (a * math.cos(i * math.tau / n) + b * math.sin(i * math.tau / n)) * r0) for i in range(n)]
        outer = [bm.verts.new(c + (a * math.cos(i * math.tau / n) + b * math.sin(i * math.tau / n)) * r1) for i in range(n)]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((inner[i], inner[j], outer[j], outer[i]))
        self.emit(bm, col, closed=False, facing=nrm, **kw)

    # ---------------------------------------------------------------- finishing
    def tri_count(self):
        t = 0
        for p in self.parts.values():
            for f in p['f']:
                t += max(1, len(f) - 2)
        return t

    def finish(self, prefix=''):
        """Turns the parts into mesh objects (flat shaded, colour attribute 'Col', one shared material)."""
        mat = bpy.data.materials.get('carint')
        if mat is None:
            mat = bpy.data.materials.new('carint')
            mat.use_nodes = True
            nt = mat.node_tree
            bsdf = nt.nodes.get('Principled BSDF')
            attr = nt.nodes.new('ShaderNodeVertexColor')
            attr.layer_name = 'Col'
            nt.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
            bsdf.inputs['Roughness'].default_value = 0.9
        objs = {}
        for name, p in self.parts.items():
            if not p['f']:
                continue
            me = bpy.data.meshes.new(prefix + name)
            me.from_pydata([tuple(v) for v in p['v']], [], p['f'])
            me.update()
            ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
            li = 0
            for fi, poly in enumerate(me.polygons):
                c = p['c'][fi]
                rgba = (lin(c[0]), lin(c[1]), lin(c[2]), 1.0)
                for _ in poly.loop_indices:
                    ca.data[li].color = rgba
                    li += 1
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = 0
            me.materials.append(mat)
            ob = bpy.data.objects.new(prefix + name, me)
            ob.matrix_world = self.origins[name]
            bpy.context.scene.collection.objects.link(ob)
            objs[name] = ob
        return objs


def export_glb(objs, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs.values():
        o.select_set(True)
    bpy.context.view_layer.objects.active = list(objs.values())[0]
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
              export_normals=True, export_materials='EXPORT', export_cameras=False, export_lights=False,
              export_animations=False, export_texcoords=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE', export_all_vertex_colors=False, **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
