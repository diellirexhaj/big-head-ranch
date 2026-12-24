"""Big Head Ranch - snowmobile (drivable, Kenney-car-kit conventions) + kids' sled prop.

Run headless:
  blender --background --python art_src/scripts/vehicles/build_snowmobile.py
  blender --background --python art_src/scripts/vehicles/build_snowmobile.py -- render   (renders only)

Blender Z-up, models face -Y (glTF exporter converts: front -> +Z, left (+X) -> +X, up -> +Y).
Snowmobile GLB = 5 root nodes: 'body' + 'wheel-front-left/right', 'wheel-back-left/right'
(wheel nodes sit at the wheel centre, radius 0.13, bottom touching the ground).
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

ROOT = r"C:\Users\Admin\ranch game"
GLB_DIR = os.path.join(ROOT, 'assets', 'models', 'vehicles')
BLEND_DIR = os.path.join(ROOT, 'art_src', 'vehicles')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'vehicles')
for d in (GLB_DIR, BLEND_DIR, RENDER_DIR):
    os.makedirs(d, exist_ok=True)

# sRGB picks -> linear Principled base colour
PALETTE = {
    'paint': (0.88, 0.20, 0.20),   # cheerful red
    'seat': (0.98, 0.93, 0.83),    # cream, Santa-trim style
    'dark': (0.17, 0.15, 0.16),
    'metal': (0.68, 0.72, 0.76),
    'light': (0.78, 0.92, 0.98),   # icy glass windshield
    'lamp': (1.00, 0.93, 0.62),    # warm headlight lens
    'ski': (0.24, 0.27, 0.34),     # slate skis
    'wood': (0.72, 0.50, 0.29),
    'rope': (0.86, 0.72, 0.50),
    '_ground': (0.88, 0.93, 0.97),
}
ROUGH = {'light': 0.3, 'lamp': 0.4, 'metal': 0.5}


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    lin = tuple(srgb_to_lin(c) for c in PALETTE[name]) + (1.0,)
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
        if bsdf is None:
            bsdf = m.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
            out = [n for n in m.node_tree.nodes if n.type == 'OUTPUT_MATERIAL']
            if out:
                m.node_tree.links.new(bsdf.outputs[0], out[0].inputs[0])
    if bsdf:
        bsdf.inputs['Base Color'].default_value = lin
        bsdf.inputs['Roughness'].default_value = ROUGH.get(name, 0.85)
        try:
            bsdf.inputs['Specular IOR Level'].default_value = 0.25
        except Exception:
            pass
    m.diffuse_color = lin
    return m


# ------------------------------------------------------------------ helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0  # no .blend1 backups


def _xf(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    if isinstance(scale, (int, float)):
        scale = (scale, scale, scale)
    return Matrix.LocRotScale(Vector(loc), Euler([math.radians(a) for a in rot]), Vector(scale))


def from_bm(bm, name, material, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if material:
        me.materials.append(mat(material))
    if smooth:
        me.shade_smooth()
    return ob


def xform(ob, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    ob.data.transform(_xf(loc, rot, scale))
    ob.data.update()
    return ob


def deform(ob, fn):
    for v in ob.data.vertices:
        v.co = fn(v.co.copy())
    ob.data.update()
    return ob


def sharp(ob, angle=40):
    ob.data.shade_smooth()
    try:
        ob.data.set_sharp_from_angle(angle=math.radians(angle))
    except Exception:
        pass
    return ob


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def rbox(loc=(0, 0, 0), size=(1, 1, 1), m='paint', p=0.45, seg=16, ring=10, rot=(0, 0, 0)):
    """Superellipsoid rounded box. p<1 boxier."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1.0)
    for v in bm.verts:
        v.co = Vector([math.copysign(abs(c) ** p, c) for c in v.co])
    ob = from_bm(bm, 'rbox', m, True)
    return xform(ob, loc, rot, (size[0] / 2, size[1] / 2, size[2] / 2))


def box(loc=(0, 0, 0), size=(1, 1, 1), m='paint', bevel=0.01, bseg=2, rot=(0, 0, 0), angle=35):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=min(bevel, min(size) * 0.49),
                        offset_type='OFFSET', profile_type='SUPERELLIPSE', segments=bseg, profile=0.5,
                        affect='EDGES', clamp_overlap=True)
    ob = from_bm(bm, 'box', m, True)
    sharp(ob, angle)
    return xform(ob, loc, rot, 1)


def cyl(loc=(0, 0, 0), r=0.1, depth=0.2, m='metal', seg=12, r2=None, rot=(0, 0, 0), bevel=0.0,
        bseg=2, angle=35):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=depth)
    if bevel > 0:
        edges = [e for e in bm.edges if all(abs(abs(v.co.z) - depth / 2) < 1e-5 for v in e.verts)
                 and len(e.link_faces) == 2 and any(len(f.verts) > 4 for f in e.link_faces)]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, offset_type='OFFSET', profile_type='SUPERELLIPSE',
                        segments=bseg, profile=0.5, affect='EDGES', clamp_overlap=True)
    ob = from_bm(bm, 'cyl', m, True)
    sharp(ob, angle)
    return xform(ob, loc, rot, 1)


def orient(ob, loc, direction):
    """Re-orient an object built along local +Z so +Z points along direction, centred at loc."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized())
    ob.data.transform(Matrix.Translation(Vector(loc)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


def cyl_between(a, b, r=0.02, m='metal', seg=8, bevel=0.0):
    a, b = Vector(a), Vector(b)
    ob = cyl((0, 0, 0), r, (b - a).length, m, seg, bevel=bevel)
    return orient(ob, (a + b) / 2, b - a)


def lathe(profile, m='dark', seg=16):
    """Revolve [(r, z), ...] bottom->top around Z; r==0 makes a pole."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((math.cos(2 * math.pi * i / seg) * r,
                                        math.sin(2 * math.pi * i / seg) * r, z)) for i in range(seg)])
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        if len(A) == 1:
            for i in range(seg):
                bm.faces.new((A[0], B[i], B[(i + 1) % seg]))
        elif len(B) == 1:
            for i in range(seg):
                bm.faces.new((A[i], B[0], A[(i + 1) % seg]))
        else:
            for i in range(seg):
                bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return from_bm(bm, 'lathe', m, True)


def tube(points, r, m='metal', sides=8, cap=True):
    pts = [Vector(p) for p in points]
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
        b = t.cross(n).normalized()
        rings.append([bm.verts.new(p + (n * math.cos(2 * math.pi * i / sides) +
                                        b * math.sin(2 * math.pi * i / sides)) * r) for i in range(sides)])
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        for i in range(sides):
            bm.faces.new((A[i], A[(i + 1) % sides], B[(i + 1) % sides], B[i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return from_bm(bm, 'tube', m, True)


def rrect(w, h, n=10, p=0.45):
    """Rounded-rectangle cross section [(u, v)], u across, v thickness."""
    out = []
    for k in range(n):
        a = 2 * math.pi * (k + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        out.append((w / 2 * math.copysign(abs(c) ** p, c), h / 2 * math.copysign(abs(s) ** p, s)))
    return out


def sweep(path_yz, x, prof, m='ski', cap=True):
    """Sweep a 2D cross-section along a path in the YZ plane at constant X.
    prof: [(u along X, v along path normal)]."""
    pts = [Vector((x, y, z)) for y, z in path_yz]
    side = Vector((1, 0, 0))
    bm = bmesh.new()
    rings = []
    for k, p in enumerate(pts):
        if k == 0:
            t = (pts[1] - pts[0]).normalized()
        elif k == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = ((pts[k + 1] - pts[k]).normalized() + (pts[k] - pts[k - 1]).normalized()).normalized()
        nrm = side.cross(t).normalized()
        rings.append([bm.verts.new(p + side * u + nrm * v) for u, v in prof])
    S = len(prof)
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        for i in range(S):
            bm.faces.new((A[i], A[(i + 1) % S], B[(i + 1) % S], B[i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = from_bm(bm, 'sweep', m, True)
    return sharp(ob, 50)


def arc_pts(cy, cz, R, a0, a1, n):
    """Points on an arc in YZ; angle measured from +Y toward +Z (degrees)."""
    return [(cy + R * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cz + R * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def extrude_outline(outline_yz, x0, x1, m='dark'):
    """Prism: closed YZ outline extruded from x0 to x1 (flat caps, crisp edges)."""
    bm = bmesh.new()
    L = [bm.verts.new((x0, y, z)) for y, z in outline_yz]
    R = [bm.verts.new((x1, y, z)) for y, z in outline_yz]
    n = len(outline_yz)
    for i in range(n):
        bm.faces.new((L[i], L[(i + 1) % n], R[(i + 1) % n], R[i]))
    bm.faces.new(L)
    bm.faces.new(list(reversed(R)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = from_bm(bm, 'prism', m, True)
    return sharp(ob, 40)


def join(objs, name):
    objs = [o for o in objs if o is not None]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs,
                                   selected_objects=objs):
        bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    return ob


def bbox(obs):
    pts = []
    for ob in obs:
        pts += [ob.matrix_world @ v.co for v in ob.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def g(v):
    """Blender -> glTF/Godot axes."""
    return (round(v[0], 4), round(v[2], 4), round(-v[1], 4))


def export_glb(objs, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False,
                              export_cameras=False, export_lights=False, export_materials='EXPORT')
    print('[veh] exported', path)


# ------------------------------------------------------------------ snowmobile
WHEEL_R = 0.13
WHEELS = {  # Blender coords of wheel centres (front = -Y, left = +X)
    'wheel-front-left': (0.31, -0.50, WHEEL_R),
    'wheel-front-right': (-0.31, -0.50, WHEEL_R),
    'wheel-back-left': (0.31, 0.50, WHEEL_R),
    'wheel-back-right': (-0.31, 0.50, WHEEL_R),
}


def make_wheel(name, center):
    side = 1 if center[0] > 0 else -1
    r = WHEEL_R
    tire = lathe([(0.0, -0.032), (0.094, -0.032), (0.121, -0.025), (r, 0.0), (0.121, 0.025),
                  (0.094, 0.032), (0.054, 0.034), (0.049, 0.043), (0.0, 0.044)], 'dark', seg=16)
    me = tire.data
    me.materials.append(mat('metal'))
    for poly in me.polygons:  # outer hub disc -> metal
        if poly.center.z > 0.03 and Vector((poly.center.x, poly.center.y)).length < 0.056:
            poly.material_index = 1
    parts = [tire]
    for k in range(3):  # red lug bumps show the spin
        a = math.radians(90 + 120 * k)
        parts.append(cyl((math.cos(a) * 0.027, math.sin(a) * 0.027, 0.047), 0.0095, 0.01, 'paint',
                         seg=5))
    ob = join(parts, name)
    # axle along X, hub on the outer side
    ob.data.transform(Matrix.Rotation(math.radians(90 * side), 4, 'Y'))
    ob.data.update()
    sharp(ob, 50)
    ob.location = center
    return ob


def build_snowmobile():
    reset()
    parts = []

    # --- hood / front cowl (rounded, tapering to a cute snout) ---
    hood = rbox((0, -0.42, 0.33), (0.60, 0.74, 0.40), 'paint', p=0.42, seg=20, ring=12)

    def hood_def(v):
        t = min(max((-v.y - 0.12) / 0.67, 0.0), 1.0)
        z = 0.13 + (v.z - 0.13) * (1 - 0.42 * t ** 1.6)
        zb = min(max((z - 0.13) / 0.20, 0.0), 1.0)
        x = v.x * (1 - 0.16 * t) * (0.80 + 0.20 * math.sqrt(zb))
        return Vector((x, v.y, z))
    deform(hood, hood_def)
    parts.append(hood)

    # dark belly pan under the cowl
    belly = rbox((0, -0.40, 0.145), (0.46, 0.66, 0.11), 'dark', p=0.4, seg=10, ring=5)
    parts.append(belly)

    # --- tunnel + running boards ---
    parts.append(box((0, 0.33, 0.255), (0.48, 0.96, 0.11), 'paint', bevel=0.035, bseg=2))
    parts.append(box((0, 0.11, 0.205), (0.72, 0.44, 0.03), 'dark', bevel=0.012, bseg=1))

    # --- track: crenellated stadium prism ---
    c1, c2, tr = Vector((-0.13, 0.137)), Vector((0.70, 0.137)), 0.095
    d = (c2 - c1)
    L = d.length
    d.normalize()
    up = Vector((-d.y, d.x))
    per = 2 * L + 2 * math.pi * tr
    N = 72
    outline = []
    top_done = False
    for i in range(N):
        s = per * i / N
        if s < L:  # bottom, front -> rear
            p = c1 - up * tr + d * s
            n = -up
        elif s < L + math.pi * tr:  # rear arc
            a = (s - L) / tr
            n = -up * math.cos(a) + d * math.sin(a)
            p = c2 + n * tr
        elif s < 2 * L + math.pi * tr:  # top, rear -> front: hidden in the tunnel, keep 2 verts only
            if not top_done:
                top_done = True
                outline.append(tuple(c2 + up * tr))
                outline.append(tuple(c1 + up * tr))
            continue
        else:  # front arc
            a = (s - 2 * L - math.pi * tr) / tr
            n = up * math.cos(a) - d * math.sin(a)
            p = c1 + n * tr
        h = 0.015 if (i // 2) % 2 == 0 else 0.0
        q = p + n * h
        outline.append((q.x, q.y))
    parts.append(extrude_outline(outline, -0.22, 0.22, 'dark'))
    # track side rails (metal) so the track reads as a mechanism
    for sx in (-1, 1):
        parts.append(tube([(sx * 0.225, -0.10, 0.10), (sx * 0.225, 0.62, 0.095)], 0.016, 'metal', 8))
        parts.append(cyl_between((sx * 0.22, 0.50, WHEEL_R), (sx * 0.29, 0.50, WHEEL_R), 0.02, 'metal'))

    # snow flap behind the track
    parts.append(box((0, 0.805, 0.15), (0.40, 0.018, 0.17), 'dark', bevel=0.006, bseg=1, angle=60))

    # rear fenders over the back wheels + brackets
    for sx in (-1, 1):
        parts.append(sweep(arc_pts(0.50, WHEEL_R, 0.168, 160, 20, 8), sx * 0.31, rrect(0.095, 0.024, 6),
                           'paint'))
        parts.append(box((sx * 0.265, 0.50, 0.285), (0.07, 0.10, 0.035), 'paint', bevel=0.01, bseg=1))

    # --- seat (two riders) + backrest ---
    parts.append(rbox((0, 0.31, 0.375), (0.44, 0.84, 0.16), 'seat', p=0.38, seg=14, ring=8))
    parts.append(rbox((0, 0.67, 0.47), (0.40, 0.12, 0.15), 'seat', p=0.42, seg=12, ring=6))

    # rear grab bar
    parts.append(tube([(-0.2, 0.62, 0.30), (-0.215, 0.74, 0.34), (-0.16, 0.785, 0.37), (0.16, 0.785, 0.37),
                       (0.215, 0.74, 0.34), (0.2, 0.62, 0.30)], 0.017, 'metal', 6))

    # --- windshield (curved, tilted back, narrower at the top) ---
    ws = rbox((0, 0, 0), (0.50, 0.024, 0.30), 'light', p=0.30, seg=14, ring=6)

    def ws_def(v):
        zn = (v.z + 0.15) / 0.30
        x = v.x * (1 - 0.22 * zn)
        return Vector((x, v.y + 0.75 * x * x, v.z))
    deform(ws, ws_def)
    xform(ws, (0, -0.30, 0.595), (-24, 0, 0))
    parts.append(ws)

    # --- handlebars ---
    parts.append(cyl_between((0, -0.20, 0.47), (0, -0.165, 0.60), 0.024, 'metal', 10))
    parts.append(tube([(-0.30, -0.13, 0.635), (-0.20, -0.16, 0.605), (0.20, -0.16, 0.605),
                       (0.30, -0.13, 0.635)], 0.015, 'metal', 6))
    parts.append(box((0, -0.162, 0.612), (0.11, 0.06, 0.05), 'dark', bevel=0.015, bseg=1))
    for sx in (-1, 1):
        g0 = Vector((sx * 0.235, -0.148, 0.618))
        g1 = Vector((sx * 0.315, -0.126, 0.641))
        parts.append(cyl_between(g0, g1, 0.024, 'dark', 8))

    # --- skis + struts + front axle stubs ---
    for sx in (-1, 1):
        x = sx * 0.22
        zc = 0.04
        path = [(-0.24, 0.062), (-0.205, zc + 0.002)]
        path += [(y, zc) for y in (-0.16, -0.62)]
        path += arc_pts(-0.62, zc + 0.15, 0.15, 270, 270 - 84, 6)[1:]
        # arc from bottom (270deg) going forward (-Y) and up
        path_fixed = []
        for y, z in path:
            path_fixed.append((y, z))
        parts.append(sweep(path_fixed, x, rrect(0.085, 0.025, 8, 0.4), 'ski'))
        parts.append(box((x, -0.49, 0.06), (0.06, 0.13, 0.04), 'dark', bevel=0.012, bseg=1))
        parts.append(cyl_between((x, -0.50, 0.06), (sx * 0.20, -0.46, 0.22), 0.02, 'metal', 8))
        parts.append(cyl_between((x - sx * 0.005, -0.49, 0.10), (sx * 0.205, -0.47, 0.18), 0.034, 'dark', 8))
        parts.append(cyl_between((x, -0.50, WHEEL_R), (sx * 0.29, -0.50, WHEEL_R), 0.02, 'metal'))

    # --- headlights (two round 'eyes') via raycast onto the hood ---
    bpy.context.view_layer.update()
    for sx in (-1, 1):
        ok, hit, nrm, _ = hood.ray_cast(Vector((sx * 0.115, -2.0, 0.285)), Vector((0, 1, 0)))
        if not ok:
            print('[veh] WARNING headlight raycast missed')
            continue
        nrm = nrm.normalized()
        hl = lathe([(0.068, -0.012), (0.069, 0.006), (0.060, 0.016), (0.050, 0.012), (0.036, 0.022),
                    (0.0, 0.026)], 'metal', seg=12)
        hl.data.materials.append(mat('lamp'))
        for poly in hl.data.polygons:
            if Vector((poly.center.x, poly.center.y)).length < 0.05:
                poly.material_index = 1
        orient(hl, hit + nrm * 0.004, nrm)
        parts.append(hl)

    # --- front bumper hugging the snout ---
    bump = []
    for a in range(-80, 81, 20):
        dvec = Vector((math.sin(math.radians(a)), -math.cos(math.radians(a)), 0))
        org = Vector((0, -0.42, 0.175)) + dvec * 2.0
        ok, hit, nrm, _ = belly.ray_cast(org, -dvec)
        ok2, hit2, _, _ = hood.ray_cast(org, -dvec)
        cands = [h for o, h in ((ok, hit), (ok2, hit2)) if o]
        if not cands:
            continue
        hp = max(cands, key=lambda h: (h - Vector((0, -0.42, 0.175))).length)
        bump.append(hp + dvec * 0.022)
    if len(bump) > 2:
        parts.append(tube(bump, 0.018, 'metal', 6))

    print('[veh] part tris', [(i, o.data.materials[0].name, tris(o)) for i, o in enumerate(parts)])
    body = join(parts, 'body')
    sharp(body, 50)

    wheels = [make_wheel(n, c) for n, c in WHEELS.items()]
    return body, wheels


# ------------------------------------------------------------------ sled
def build_sled():
    reset()
    parts = []
    t = 0.02
    for sx in (-1, 1):
        x = sx * 0.17
        path = [(0.50, 0.035), (0.47, 0.014)]
        path += [(y, t / 2) for y in (0.42, 0.25, 0.05, -0.15, -0.32)]
        path += arc_pts(-0.36, t / 2 + 0.115, 0.115, 270, 270 - 225, 18)[1:]
        parts.append(sweep(path, x, rrect(0.026, t, 8, 0.4), 'metal'))
        # stanchions runner -> crossbars
        for y in (-0.20, 0.10, 0.38):
            parts.append(box((x, y, 0.065), (0.022, 0.03, 0.10), 'metal', bevel=0.006, bseg=1))
    # crossbars
    for y in (-0.20, 0.10, 0.38):
        parts.append(box((0, y, 0.125), (0.42, 0.055, 0.03), 'wood', bevel=0.008))
    # deck slats
    n, w, gap = 5, 0.072, 0.017
    tot = n * w + (n - 1) * gap
    for i in range(n):
        x = -tot / 2 + w / 2 + i * (w + gap)
        parts.append(box((x, 0.08, 0.152), (w, 0.80, 0.024), 'wood', bevel=0.008, bseg=2))
    # steering bar
    parts.append(box((0, -0.325, 0.18), (0.45, 0.06, 0.032), 'wood', bevel=0.01, bseg=2))
    parts.append(cyl((0, -0.325, 0.155), 0.018, 0.04, 'metal', seg=8))
    # pull rope
    rope = [(-0.20, -0.325, 0.18)]
    for i in range(13):  # smooth U-loop drooping out in front
        a = math.pi * i / 12
        rope.append((-0.21 * math.cos(a), -0.36 - 0.125 * math.sin(a), 0.172 - 0.035 * math.sin(a)))
    rope.append((0.20, -0.325, 0.18))
    parts.append(tube(rope, 0.009, 'rope', 6))
    sled = join(parts, 'sled')
    sharp(sled, 50)
    return sled


# ------------------------------------------------------------------ render
def render(glb, out, cam_dir=(1.0, -1.25, 0.55), res=(1400, 1050), lens=60, fit=0.72):
    reset()
    bpy.ops.import_scene.gltf(filepath=glb)
    objs = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.context.view_layer.update()
    pts = []
    for o in objs:
        pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (mn + mx) / 2
    c.z *= 0.8
    rad = (mx - mn).length / 2
    scn = bpy.context.scene
    for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            scn.render.engine = eng
            break
        except Exception:
            pass
    scn.render.resolution_x, scn.render.resolution_y = res
    scn.render.resolution_percentage = 100
    try:
        scn.view_settings.view_transform = 'Standard'
    except Exception:
        pass
    try:
        scn.eevee.taa_render_samples = 32
    except Exception:
        pass
    w = bpy.data.worlds.new('w')
    scn.world = w
    try:
        w.use_nodes = True
    except Exception:
        pass
    bgn = [n for n in w.node_tree.nodes if n.type == 'BACKGROUND'][0]
    bgn.inputs[0].default_value = tuple(srgb_to_lin(v) for v in (0.82, 0.90, 0.97)) + (1,)
    bgn.inputs[1].default_value = 0.7
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    gp = bpy.context.active_object
    gp.data.materials.append(mat('_ground'))
    ld = bpy.data.lights.new('sun', 'SUN')
    ld.energy = 2.4
    ld.angle = math.radians(14)
    sun = bpy.data.objects.new('sun', ld)
    scn.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(42), math.radians(-12), math.radians(-30)))
    cd = bpy.data.cameras.new('cam')
    cd.lens = lens
    cam = bpy.data.objects.new('cam', cd)
    scn.collection.objects.link(cam)
    scn.camera = cam
    dvec = Vector(cam_dir).normalized()
    fov = 2 * math.atan(18 / lens)  # 36mm sensor width, landscape -> vertical smaller
    vfov = 2 * math.atan(math.tan(fov / 2) * res[1] / res[0])
    dist = rad / math.sin(vfov / 2) * fit
    cam.location = c + dvec * dist
    cam.rotation_euler = (-dvec).to_track_quat('-Z', 'Y').to_euler()
    cd.clip_end = 200
    scn.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('[render] wrote', out)


# ------------------------------------------------------------------ main
def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    sm_glb = os.path.join(GLB_DIR, 'snowmobile.glb')
    sled_glb = os.path.join(GLB_DIR, 'sled.glb')
    if 'render' not in argv:
        body, wheels = build_snowmobile()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND_DIR, 'snowmobile.blend'))
        export_glb([body] + wheels, sm_glb)
        mn, mx = bbox([body] + wheels)
        print('[veh] snowmobile body tris=%d  wheels tris=%s  total=%d' % (
            tris(body), [tris(w) for w in wheels], tris(body) + sum(tris(w) for w in wheels)))
        print('[veh] overall glTF min', g(Vector((mn.x, mx.y, mn.z))), 'max', g(Vector((mx.x, mn.y, mx.z))),
              'size', tuple(round(v, 3) for v in (mx.x - mn.x, mx.z - mn.z, mx.y - mn.y)))
        bmn, bmx = bbox([body])
        print('[veh] body min z %.4f' % bmn.z)
        for w in wheels:
            a, b = bbox([w])
            print('[veh] %-18s centre(glTF)=%s  height=%.3f' % (w.name, g((a + b) / 2), b.z - a.z))
        sled = build_sled()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND_DIR, 'sled.blend'))
        export_glb([sled], sled_glb)
        a, b = bbox([sled])
        print('[veh] sled tris=%d size(w,h,l)=(%.3f, %.3f, %.3f) minz=%.4f' % (
            tris(sled), b.x - a.x, b.z - a.z, b.y - a.y, a.z))
    if 'norender' not in argv:
        render(sm_glb, os.path.join(RENDER_DIR, 'snowmobile.png'))
        render(sm_glb, os.path.join(RENDER_DIR, 'snowmobile_side.png'), cam_dir=(1.0, 0.0, 0.12),
               res=(1400, 800))
        render(sm_glb, os.path.join(RENDER_DIR, 'snowmobile_back.png'), cam_dir=(-0.9, 1.3, 0.8),
               res=(1200, 900))
        render(sled_glb, os.path.join(RENDER_DIR, 'sled.png'), cam_dir=(1.0, -1.3, 0.85), res=(1200, 900))


main()
