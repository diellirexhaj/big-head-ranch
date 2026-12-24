"""Shared helpers for Big Head Ranch farm asset scripts (Blender 5.2, headless).

All geometry is baked straight into mesh data (objects stay at identity) so
parts can be joined, re-pivoted and exported as single-mesh GLBs.
Blender Z-up, models face -Y.
"""
import bpy, bmesh, math, os, json, random
from mathutils import Vector, Matrix, Euler

# project root = three folders above this file (art_src/scripts/farm): every checkout exports into itself
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
OUT = {
    'animals': os.path.join(ROOT, 'assets', 'models', 'animals'),
    'crops': os.path.join(ROOT, 'assets', 'models', 'crops'),
    'props': os.path.join(ROOT, 'assets', 'models', 'props'),
}
BLEND_DIR = os.path.join(ROOT, 'art_src', 'farm')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'farm')
for d in list(OUT.values()) + [BLEND_DIR, RENDER_DIR]:
    os.makedirs(d, exist_ok=True)

# sRGB picks; converted to linear for the Principled BSDF base color.
PALETTE = {
    'white': (0.96, 0.95, 0.92), 'black': (0.12, 0.11, 0.12), 'pupil': (0.05, 0.04, 0.07),
    'red': (0.86, 0.16, 0.16), 'darkred': (0.60, 0.10, 0.12),
    'pink': (0.98, 0.72, 0.74), 'darkpink': (0.92, 0.50, 0.57),
    'brown': (0.52, 0.32, 0.18), 'darkbrown': (0.30, 0.18, 0.10), 'tan': (0.78, 0.60, 0.40),
    'beige': (0.94, 0.85, 0.68), 'cream': (0.99, 0.95, 0.84),
    'orange': (1.00, 0.58, 0.14), 'yellow': (1.00, 0.84, 0.26),
    'green': (0.42, 0.74, 0.28), 'lightgreen': (0.70, 0.88, 0.45), 'darkgreen': (0.17, 0.45, 0.22),
    'pine': (0.20, 0.50, 0.32), 'pinedark': (0.11, 0.33, 0.22),
    'wood': (0.68, 0.47, 0.28), 'darkwood': (0.46, 0.30, 0.17), 'woodcut': (0.93, 0.80, 0.58),
    'dark': (0.17, 0.15, 0.14), 'hoof': (0.28, 0.22, 0.19), 'horn': (0.95, 0.89, 0.74),
    'soil': (0.46, 0.30, 0.19), 'soil_wet': (0.27, 0.17, 0.12),
    'hay': (0.95, 0.80, 0.38), 'gold': (0.94, 0.75, 0.30), 'feed': (0.85, 0.66, 0.32),
    'metal': (0.66, 0.70, 0.74), 'darkmetal': (0.42, 0.46, 0.51),
    'water': (0.36, 0.66, 0.92), 'glass': (0.78, 0.91, 0.95), 'milk': (0.99, 0.99, 0.97),
    'paper': (0.84, 0.70, 0.50), 'burlap': (0.76, 0.62, 0.42),
    'snow': (0.94, 0.97, 1.00), 'blue': (0.32, 0.52, 0.86), 'grey': (0.62, 0.62, 0.64),
    'turkeyhead': (0.62, 0.78, 0.92), 'goat': (0.93, 0.91, 0.86),
    # v2 cartoon pass
    'shine': (1.0, 1.0, 1.0),          # eye highlight dots (material name used by code)
    'blush': (1.0, 0.56, 0.62),        # rosy cheeks
    'bulb': (1.0, 0.88, 0.52),         # lamp bulbs (emissive; material name used by code)
    'eyewhite': (0.99, 0.99, 0.98),
}

# materials that get an emission in the exported glTF (Toon.apply turns emission on)
EMISSIVE = {'bulb': 2.0}


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    rgb = PALETTE.get(name, (1, 0, 1))
    lin = tuple(srgb_to_lin(c) for c in rgb) + (1.0,)
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = None
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                bsdf = n
    if bsdf is None and m.node_tree:
        bsdf = m.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        out = [n for n in m.node_tree.nodes if n.type == 'OUTPUT_MATERIAL']
        if out:
            m.node_tree.links.new(bsdf.outputs[0], out[0].inputs[0])
    if bsdf:
        bsdf.inputs['Base Color'].default_value = lin
        bsdf.inputs['Roughness'].default_value = 0.85
        try:
            bsdf.inputs['Specular IOR Level'].default_value = 0.2
        except Exception:
            pass
        if name in EMISSIVE:
            for key in ('Emission Color', 'Emission'):
                if key in bsdf.inputs:
                    bsdf.inputs[key].default_value = lin
                    break
            if 'Emission Strength' in bsdf.inputs:
                bsdf.inputs['Emission Strength'].default_value = EMISSIVE[name]
    m.diffuse_color = lin
    m.roughness = 0.85
    return m


# ---------------------------------------------------------------- scene utils
def reset():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.cameras, bpy.data.lights):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


def _link(ob, coll=None):
    (coll or bpy.context.scene.collection).objects.link(ob)
    return ob


def _xf(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    if isinstance(scale, (int, float)):
        scale = (scale, scale, scale)
    return Matrix.LocRotScale(Vector(loc), Euler([math.radians(a) for a in rot]), Vector(scale))


def from_bm(bm, name, material, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = _link(bpy.data.objects.new(name, me))
    if material:
        me.materials.append(mat(material))
    if smooth:
        me.shade_smooth()
    return ob


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def xform(ob, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    ob.data.transform(_xf(loc, rot, scale))
    ob.data.update()
    return ob


def deform(ob, fn):
    for v in ob.data.vertices:
        v.co = fn(v.co.copy())
    ob.data.update()
    return ob


def recalc(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return ob


def sharp(ob, angle=40):
    """Smooth shading but split normals above angle (keeps boxes crisp-soft)."""
    ob.data.shade_smooth()
    try:
        ob.data.set_sharp_from_angle(angle=math.radians(angle))
    except Exception:
        pass
    return ob


def flat(ob):
    ob.data.shade_flat()
    return ob


def apply_mods(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = old.name
    if old.users == 0:
        bpy.data.meshes.remove(old)
    return ob


def subsurf(ob, levels=1):
    m = ob.modifiers.new('sub', 'SUBSURF')
    m.levels = levels
    m.render_levels = levels
    apply_mods(ob)
    ob.data.shade_smooth()
    return ob


# ---------------------------------------------------------------- primitives
def sphere(loc=(0, 0, 0), r=0.1, m='white', seg=16, ring=8, rot=(0, 0, 0), smooth=True):
    """UV sphere; r may be scalar or (rx, ry, rz)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1.0)
    ob = from_bm(bm, 'sph', m, smooth)
    s = r if isinstance(r, (tuple, list)) else (r, r, r)
    return xform(ob, loc, rot, s)


def rbox(loc=(0, 0, 0), size=(1, 1, 1), m='white', p=0.45, seg=16, ring=10, rot=(0, 0, 0)):
    """Superellipsoid 'rounded box'. p<1 boxier (0.3 very boxy, 1.0 ellipsoid)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1.0)
    for v in bm.verts:
        v.co = Vector([math.copysign(abs(c) ** p, c) for c in v.co])
    ob = from_bm(bm, 'rbox', m, True)
    return xform(ob, loc, rot, (size[0] / 2, size[1] / 2, size[2] / 2))


def box(loc=(0, 0, 0), size=(1, 1, 1), m='wood', bevel=0.02, bseg=2, rot=(0, 0, 0), angle=35):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        bev = min(bevel, min(size) * 0.49)
        bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=bev, offset_type='OFFSET',
                        profile_type='SUPERELLIPSE', segments=bseg, profile=0.5, affect='EDGES',
                        clamp_overlap=True)
    ob = from_bm(bm, 'box', m, True)
    sharp(ob, angle)
    return xform(ob, loc, rot, 1)


def cyl(loc=(0, 0, 0), r=0.1, depth=0.2, m='wood', seg=12, r2=None, rot=(0, 0, 0), bevel=0.0,
        bseg=2, angle=35, cap=True):
    """Cylinder/cone along local Z, centered at loc."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=depth)
    if bevel > 0 and cap:
        edges = [e for e in bm.edges if all(abs(abs(v.co.z) - depth / 2) < 1e-5 for v in e.verts)
                 and not e.is_wire and len(e.link_faces) == 2 and
                 any(len(f.verts) > 4 for f in e.link_faces)]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, offset_type='OFFSET', profile_type='SUPERELLIPSE',
                        segments=bseg, profile=0.5, affect='EDGES', clamp_overlap=True)
    ob = from_bm(bm, 'cyl', m, True)
    sharp(ob, angle)
    return xform(ob, loc, rot, 1)


def cyl_between(a, b, r=0.02, m='wood', seg=8, r2=None, bevel=0.0, angle=35):
    a, b = Vector(a), Vector(b)
    d = b - a
    ob = cyl((0, 0, 0), r, d.length, m, seg, r2, bevel=bevel, angle=angle)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    ob.data.transform(Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4())
    return ob


def lathe(profile, m='white', seg=16, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), smooth=True,
          radial=None):
    """Revolve [(r, z), ...] (bottom->top) around Z. r==0 at an end makes a pole.
    radial(i, j, angle) -> radius multiplier for per-vertex wobble."""
    bm = bmesh.new()
    rings = []
    for j, (r, z) in enumerate(profile):
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
            continue
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            k = radial(i, j, a) if radial else 1.0
            ring.append(bm.verts.new((math.cos(a) * r * k, math.sin(a) * r * k, z)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        if len(A) == 1 and len(B) == 1:
            continue
        if len(A) == 1:
            for i in range(seg):
                bm.faces.new((A[0], B[i], B[(i + 1) % seg]))
        elif len(B) == 1:
            for i in range(seg):
                bm.faces.new((A[i], B[0], A[(i + 1) % seg]))
        else:
            for i in range(seg):
                bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i]))
    # caps for open ends
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = from_bm(bm, 'lathe', m, smooth)
    return xform(ob, loc, rot, scale)


def tube(points, radii, m='green', sides=6, cap=True, smooth=True):
    """Sweep a circle along a polyline. radii: scalar or per-point list (0 = pointed tip)."""
    pts = [Vector(p) for p in points]
    if isinstance(radii, (int, float)):
        radii = [radii] * len(pts)
    bm = bmesh.new()
    rings = []
    prev_n = None
    for k, p in enumerate(pts):
        if k == 0:
            t = (pts[1] - pts[0]).normalized()
        elif k == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = ((pts[k + 1] - pts[k]).normalized() + (pts[k] - pts[k - 1]).normalized()).normalized()
        if prev_n is None:
            up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            n = t.cross(up).normalized()
        else:
            n = (prev_n - t * prev_n.dot(t)).normalized()
        prev_n = n
        bnorm = t.cross(n).normalized()
        r = radii[k]
        if r <= 1e-6:
            rings.append([bm.verts.new(p)])
            continue
        rings.append([bm.verts.new(p + (n * math.cos(2 * math.pi * i / sides) +
                                        bnorm * math.sin(2 * math.pi * i / sides)) * r)
                      for i in range(sides)])
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        if len(A) == 1:
            for i in range(sides):
                bm.faces.new((A[0], B[i], B[(i + 1) % sides]))
        elif len(B) == 1:
            for i in range(sides):
                bm.faces.new((A[i], B[0], A[(i + 1) % sides]))
        else:
            for i in range(sides):
                bm.faces.new((A[i], A[(i + 1) % sides], B[(i + 1) % sides], B[i]))
    if cap:
        if len(rings[0]) > 1:
            bm.faces.new(list(reversed(rings[0])))
        if len(rings[-1]) > 1:
            bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return from_bm(bm, 'tube', m, smooth)


def torus(loc=(0, 0, 0), R=0.1, r=0.02, m='red', seg=16, sides=6, rot=(0, 0, 0), arc=360.0,
          scale=(1, 1, 1)):
    full = arc >= 359.9
    n = seg if full else seg + 1
    bm = bmesh.new()
    rings = []
    for i in range(n):
        a = math.radians(arc) * i / seg
        c = Vector((math.cos(a) * R, math.sin(a) * R, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        rings.append([bm.verts.new(c + out * math.cos(2 * math.pi * k / sides) * r +
                                   Vector((0, 0, 1)) * math.sin(2 * math.pi * k / sides) * r)
                      for k in range(sides)])
    for i in range(seg if full else seg):
        A, B = rings[i], rings[(i + 1) % n]
        for k in range(sides):
            bm.faces.new((A[k], A[(k + 1) % sides], B[(k + 1) % sides], B[k]))
    if not full:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = from_bm(bm, 'torus', m, True)
    return xform(ob, loc, rot, scale)


def leaf(base, direction, length, width, m='green', thick=0.25, curl=0.0, seg=6, ring=4, roll=0.0):
    """Closed blob leaf: squashed ellipsoid from base along direction, bent by curl (radians)."""
    ob = sphere((0, 0, 0), (width / 2, length / 2, width / 2 * thick), m, seg, ring)
    # move so base at origin, leaf along +Y, then bend down by curl
    def f(v):
        v = v + Vector((0, length / 2, 0))
        if curl:
            t = v.y / max(length, 1e-6)
            ang = curl * t
            y = v.y
            v = Vector((v.x, math.cos(ang) * y * 0.98, v.z - math.sin(ang) * y * 0.6))
        return v
    deform(ob, f)
    d = Vector(direction).normalized()
    q = Vector((0, 1, 0)).rotation_difference(d)
    M = Matrix.Translation(Vector(base)) @ q.to_matrix().to_4x4() @ Matrix.Rotation(roll, 4, 'Y')
    ob.data.transform(M)
    return ob


# ---------------------------------------------------------------- faces / eyes
def surface_point(center, radii, d):
    d = Vector(d).normalized()
    a, b, c = radii
    t = 1.0 / math.sqrt((d.x / a) ** 2 + (d.y / b) ** 2 + (d.z / c) ** 2)
    return Vector(center) + d * t


def eye_pair(center, radii, yaw=32, pitch=12, er=0.03, pr=0.012, sink=0.45, look=(0, -1, 0.05),
             white='white', pupil='pupil', seg=12, ring=8, out=None, rim=None, rim_r=0.1):
    """Big round white eyes with small pupils on an ellipsoid-ish head facing -Y."""
    objs = []
    for s in (-1, 1):
        y, p = math.radians(yaw), math.radians(pitch)
        d = Vector((s * math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))
        sp = surface_point(center, radii, d)
        ec = sp - d.normalized() * er * sink
        objs.append(sphere(ec, er, white, seg, ring))
        lk = (Vector(look).normalized() * 0.75 + d.normalized() * 0.25).normalized()
        prs = pr if isinstance(pr, (tuple, list)) else (pr, pr, pr)
        pc = ec + lk * (er - prs[1] * 0.35)
        objs.append(sphere(pc, prs, pupil, 8, 5))
        if rim:
            rr = math.sqrt(max(er * er - (er * sink) ** 2, 1e-8))
            t = torus((0, 0, 0), rr, er * rim_r, rim, 12, 4)
            q = Vector((0, 0, 1)).rotation_difference(d.normalized())
            t.data.transform(Matrix.Translation(sp) @ q.to_matrix().to_4x4())
            objs.append(t)
    if out is not None:
        out.extend(objs)
    return objs


def paint(ob, matname, spots):
    """Assign matname to faces whose center is within any (center, radius) spot."""
    me = ob.data
    names = [m.name for m in me.materials]
    if matname not in names:
        me.materials.append(mat(matname))
        names.append(matname)
    idx = names.index(matname)
    for p in me.polygons:
        c = p.center
        for cc, r in spots:
            if (c - Vector(cc)).length < r:
                p.material_index = idx
                break
    return ob


# ---------------------------------------------------------------- assembly / export
def join(objs, name):
    objs = [o for o in objs if o is not None]
    for o in objs:
        if o.modifiers:
            apply_mods(o)
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs,
                                   selected_objects=objs):
        bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    # merge duplicate material slots
    return ob


def set_pivot(ob, pivot):
    ob.data.transform(Matrix.Translation(-Vector(pivot)))
    ob.data.update()
    ob.location = (0, 0, 0)
    return ob


def bbox(ob):
    vs = [v.co for v in ob.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return mn, mx


def export_glb(ob, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    old = ob.location.copy()
    ob.location = (0, 0, 0)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False,
                              export_cameras=False, export_lights=False, export_materials='EXPORT')
    ob.location = old
    return path


def blender_to_godot(v):
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


REPORT = []


def finish(ob, folder, stem, layout_pos=None, limit=None):
    """Name, export and record one asset."""
    ob.name = stem
    ob.data.name = stem
    path = os.path.join(OUT[folder], stem + '.glb')
    export_glb(ob, path)
    mn, mx = bbox(ob)
    t = tris(ob)
    flag = ''
    if limit and t > limit:
        flag = '  !!! OVER BUDGET %d' % limit
    line = '%-22s tris=%5d  size=(%.2f, %.2f, %.2f)  min=(%.2f,%.2f,%.2f)%s' % (
        stem, t, *(mx - mn), *mn, flag)
    print('[farm]', line)
    REPORT.append(line)
    if layout_pos is not None:
        ob.location = layout_pos
    return ob


def save_blend(name):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND_DIR, name + '.blend'))
