"""Shared Blender helpers for the Big Head Ranch heist vehicles (cargo truck + Sheriff cruiser).

Conventions (same as art_src/scripts/vehicles/build_snowmobile.py):
  Blender Z-up, models face -Y, left = +X. The glTF exporter turns that into Godot
  front = +Z, up = +Y, left = +X; the game rotates the model 180 deg so it faces -Z.
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

PALETTE = {}
ROUGH = {}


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


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0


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
    out = []
    for k in range(n):
        a = 2 * math.pi * (k + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        out.append((w / 2 * math.copysign(abs(c) ** p, c), h / 2 * math.copysign(abs(s) ** p, s)))
    return out


def sweep_yz(path_yz, x, prof, m='dark', cap=True):
    """Sweep a 2D cross-section [(u along X, v along path normal)] along a YZ path at constant X."""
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
    """Points on an arc in YZ; angle from +Y toward +Z (degrees)."""
    return [(cy + R * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cz + R * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def wheel_arch(cx, cy, cz, R, width, thick, m='dark', a0=0, a1=180, n=14):
    return sweep_yz(arc_pts(cy, cz, R, a0, a1, n), cx, rrect(width, thick, 8, 0.5), m)


def extrude_outline(outline_yz, x0, x1, m='dark'):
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


def flat_poly(pts_xy, thick, m):
    """Flat prism in 'decal space': outline in XY, thickness along +Z (0..thick)."""
    bm = bmesh.new()
    A = [bm.verts.new((x, y, 0.0)) for x, y in pts_xy]
    B = [bm.verts.new((x, y, thick)) for x, y in pts_xy]
    n = len(pts_xy)
    for i in range(n):
        bm.faces.new((A[i], A[(i + 1) % n], B[(i + 1) % n], B[i]))
    bm.faces.new(list(reversed(A)))
    bm.faces.new(B)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = from_bm(bm, 'decal', m, False)
    return sharp(ob, 30)


def text_mesh(body, font_path, size, m, extrude=0.0, max_w=None, spacing=1.0, res=2, lift=0.006):
    """Text as real geometry in 'decal space' (reads along +X, up +Y, faces +Z, centred, z>=0)."""
    cu = bpy.data.curves.new('txt', 'FONT')
    cu.body = body
    cu.font = bpy.data.fonts.load(font_path, check_existing=True)
    cu.size = size
    cu.extrude = extrude
    cu.resolution_u = res
    cu.space_character = spacing
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    tob = bpy.data.objects.new('txt', cu)
    bpy.context.scene.collection.objects.link(tob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tob.evaluated_get(dg))
    bpy.data.objects.remove(tob)
    ob = bpy.data.objects.new('text', me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.clear()
    me.materials.append(mat(m))
    for p in me.polygons:
        p.material_index = 0
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    sc = 1.0
    if max_w and (max(xs) - min(xs)) > max_w:
        sc = max_w / (max(xs) - min(xs))
    me.transform(Matrix.Translation((0, 0, lift)) @ Matrix.Diagonal((sc, sc, 1.0, 1.0)) @ Matrix.Translation((-cx, -cy, -min(zs))))
    me.update()
    sharp(ob, 30)
    return ob


def decal_xform(ob, face, surf, a, b):
    """Move a decal-space mesh onto a body face.
    face: '+x' / '-x' (sides: text reads front->back on +x, back->front on -x), '+y' (rear), '-y' (front).
    surf: the face's coordinate (x for sides, y for front/rear); a, b: position along the face
    (y,z for sides; x,z for front/rear)."""
    if face == '+x':
        M = Matrix(((0, 0, 1, surf), (1, 0, 0, a), (0, 1, 0, b), (0, 0, 0, 1)))
    elif face == '-x':
        M = Matrix(((0, 0, -1, -surf), (-1, 0, 0, a), (0, 1, 0, b), (0, 0, 0, 1)))
    elif face == '+y':
        M = Matrix(((-1, 0, 0, a), (0, 0, 1, surf), (0, 1, 0, b), (0, 0, 0, 1)))
    else:
        M = Matrix(((1, 0, 0, a), (0, 0, -1, -surf), (0, 1, 0, b), (0, 0, 0, 1)))
    ob.data.transform(M)
    ob.data.update()
    return ob


def star_pts(R, r, n=6, rot=90):
    out = []
    for k in range(n * 2):
        a = math.radians(rot + 180.0 * k / n)
        rr = R if k % 2 == 0 else r
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def circle_pts(R, n=24):
    return [(math.cos(2 * math.pi * k / n) * R, math.sin(2 * math.pi * k / n) * R) for k in range(n)]


def skin_copy(src, m, keep, scale=1.006, ref=None):
    """A conforming 'skin' (windows, decals) cut from a copy of src: keep(face_center, normal)->bool.
    ref: an undeformed copy with the same topology; faces are picked on it (clean, grid-aligned edges)."""
    picked = None
    if ref is not None:
        picked = set(p.index for p in ref.data.polygons if keep(p.center, p.normal))
    me = src.data.copy()
    ob = bpy.data.objects.new(src.name + '_skin', me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    c = Vector((0, 0, 0))
    for v in bm.verts:
        c += v.co
    c /= max(1, len(bm.verts))
    if picked is not None:
        dead = [f for f in bm.faces if f.index not in picked]
    else:
        dead = [f for f in bm.faces if not keep(f.calc_center_median(), f.normal)]
    bmesh.ops.delete(bm, geom=dead, context='FACES')
    for v in bm.verts:
        v.co = v.co + v.normal * (scale - 1.0) * 1.0
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(mat(m))
    for p in me.polygons:
        p.material_index = 0
    me.update()
    return ob


def paint_faces(ob, m, pick):
    """Give faces where pick(center, normal) a second material."""
    me = ob.data
    if me.materials.find(m) < 0:
        me.materials.append(mat(m))
    idx = me.materials.find(m)
    for p in me.polygons:
        if pick(p.center, p.normal):
            p.material_index = idx
    me.update()
    return ob


def join(objs, name):
    objs = [o for o in objs if o is not None]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs,
                                   selected_objects=objs):
        bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    return ob


def make_wheel(name, center, R, W, rim_m, tire_m='rubber', hub_m='metal', lugs=5, lug_m='dark', seg=20):
    """Chunky tyre with a rim + lug nuts; axle along X, hub facing outward; origin = wheel centre."""
    side = 1 if center[0] > 0 else -1
    h = W / 2
    tire = lathe([(0.0, -h), (R * 0.62, -h), (R * 0.9, -h * 0.98), (R * 0.985, -h * 0.72), (R, -h * 0.3),
                  (R, h * 0.3), (R * 0.985, h * 0.72), (R * 0.9, h * 0.98), (R * 0.66, h),
                  (R * 0.62, h * 0.9), (R * 0.6, h * 0.8), (0.0, h * 0.8)], tire_m, seg=seg)
    me = tire.data
    me.materials.append(mat(rim_m))
    for poly in me.polygons:  # the dish inside the tyre lip -> rim colour
        if poly.center.z > h * 0.75 and Vector((poly.center.x, poly.center.y)).length < R * 0.64:
            poly.material_index = 1
    parts = [tire]
    parts.append(cyl((0, 0, h * 0.86), R * 0.24, 0.07, hub_m, seg=12, r2=R * 0.2))
    for k in range(lugs):
        a = 2 * math.pi * k / lugs
        parts.append(cyl((math.cos(a) * R * 0.38, math.sin(a) * R * 0.38, h * 0.84), R * 0.055, 0.05,
                         lug_m, seg=6))
    ob = join(parts, name)
    ob.data.transform(Matrix.Rotation(math.radians(90 * side), 4, 'Y'))
    ob.data.update()
    sharp(ob, 50)
    ob.location = center
    return ob


def empty(name, loc):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.2
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    return e


def export_glb(objs, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False,
                              export_cameras=False, export_lights=False, export_materials='EXPORT')
    print('[trucks] exported', path)


def render(glb, out, cam_dir=(1.0, -1.25, 0.55), res=(1400, 1050), lens=60, fit=0.72, ground=(0.88, 0.93, 0.97), center=None):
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
    if center is not None:
        c = Vector(center)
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
        scn.eevee.taa_render_samples = 16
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
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    gp = bpy.context.active_object
    PALETTE['_ground'] = ground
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
    fov = 2 * math.atan(18 / lens)
    vfov = 2 * math.atan(math.tan(fov / 2) * res[1] / res[0])
    dist = rad / math.sin(vfov / 2) * fit
    cam.location = c + dvec * dist
    cam.rotation_euler = (-dvec).to_track_quat('-Z', 'Y').to_euler()
    cd.clip_end = 300
    scn.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('[render] wrote', out)
