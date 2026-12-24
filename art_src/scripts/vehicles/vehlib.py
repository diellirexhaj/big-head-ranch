"""Big Head Ranch - shared helpers for the project-made vehicles (party bus, quad, monster truck...).

Every vehicle script in this folder imports this file, builds a 'body' mesh + four separate wheel
meshes ('wheel-front-left', 'wheel-front-right', 'wheel-back-left', 'wheel-back-right') and exports
one GLB into assets/models/vehicles/. Units are METRES (the defs row uses "scale": 1.0).

Blender is Z-up and the models face -Y; the glTF exporter turns that into +Z forward / +Y up,
which is what scenes/vehicles/vehicle.gd expects (it turns the model 180 degrees).
Left side of the car = +X in Blender.

Material names are colour slots read by the game:
  paint  = the colour the player picks at the dealer / paint shop
  glass  = see-through window (kept transparent in game)
  lamp   = headlight lens (glows when the lights are on)
  tail   = tail light lens (glows when braking / lights on)
  bulb_r, bulb_g, bulb_y = party bulbs (twinkle at night)
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
GLB_DIR = os.path.join(ROOT, 'assets', 'models', 'vehicles')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'vehicles')
for _d in (GLB_DIR, RENDER_DIR):
    os.makedirs(_d, exist_ok=True)

# sRGB colours; each vehicle script may add / override entries before building
PALETTE = {
    'paint': (0.88, 0.20, 0.20),
    'cream': (0.98, 0.93, 0.83),
    'dark': (0.17, 0.15, 0.16),
    'tire': (0.13, 0.12, 0.14),
    'metal': (0.68, 0.72, 0.76),
    'rim': (0.86, 0.87, 0.90),
    'glass': (0.70, 0.88, 0.98),
    'lamp': (1.00, 0.93, 0.62),
    'tail': (0.92, 0.16, 0.14),
    'amber': (1.00, 0.62, 0.12),
    'seat': (0.60, 0.26, 0.20),
    'floor': (0.30, 0.28, 0.30),
    'wood': (0.72, 0.50, 0.29),
    'bulb_r': (0.95, 0.20, 0.18),
    'bulb_g': (0.22, 0.75, 0.32),
    'bulb_y': (1.00, 0.82, 0.25),
    '_ground': (0.88, 0.93, 0.97),
}
ROUGH = {'glass': 0.15, 'lamp': 0.35, 'tail': 0.35, 'metal': 0.45, 'rim': 0.45}
ALPHA = {'glass': 0.32}
EMIT = {'bulb_r': 1.5, 'bulb_g': 1.5, 'bulb_y': 1.5}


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
        if name in ALPHA:
            bsdf.inputs['Alpha'].default_value = ALPHA[name]
            for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
                try:
                    setattr(m, attr, val)
                except Exception:
                    pass
        if name in EMIT:
            try:
                bsdf.inputs['Emission Color'].default_value = lin
                bsdf.inputs['Emission Strength'].default_value = EMIT[name]
            except Exception:
                pass
    m.diffuse_color = lin[:3] + (ALPHA.get(name, 1.0),)
    return m


# ------------------------------------------------------------------ mesh helpers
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


def pane(a, b, c, d, m='glass'):
    """One flat quad (window pane); corners in order."""
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p)) for p in (a, b, c, d)]
    bm.faces.new(vs)
    return from_bm(bm, 'pane', m, False)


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


def ball(loc=(0, 0, 0), r=0.05, m='bulb_r', seg=8, ring=5, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=r)
    ob = from_bm(bm, 'ball', m, True)
    return xform(ob, loc, (0, 0, 0), scale)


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


def sweep(path_yz, x, prof, m='paint', cap=True):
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


def extrude_outline(outline_yz, x0, x1, m='dark', angle=40):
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
    return sharp(ob, angle)


def fender(y, r, x, width=0.3, thick=0.05, m='dark', a0=200, a1=-20, n=10, z=None):
    """Arched mudguard over a wheel centred at (y, z=r); x = centre of the arch across the car."""
    return sweep(arc_pts(y, r if z is None else z, r, a0, a1, n), x, rrect(width, thick, 6), m)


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


# ------------------------------------------------------------------ wheels
def make_wheel(name, center, r=0.42, w=0.28, lugs=0, lug_h=0.03, hub='rim', bolts=5, seg=20):
    """Chunky toon wheel: tyre (material 'tire'), dished rim (hub material), bolts that show the
    spin, optional tread lugs for off-roaders. Axle along X, hub cap on the outer side."""
    side = 1 if center[0] > 0 else -1
    h = w / 2
    prof = [(0.0, -h * 0.80), (0.70 * r, -h), (0.92 * r, -h * 0.86), (r, -h * 0.45), (r, h * 0.45),
            (0.92 * r, h * 0.86), (0.70 * r, h), (0.60 * r, h * 0.92), (0.55 * r, h * 0.55),
            (0.22 * r, h * 0.62), (0.16 * r, h * 0.95), (0.0, h * 1.0)]
    tire = lathe(prof, 'tire', seg=seg)
    me = tire.data
    me.materials.append(mat(hub))
    for poly in me.polygons:
        if poly.center.z > h * 0.3 and Vector((poly.center.x, poly.center.y)).length < 0.585 * r:
            poly.material_index = 1
    parts = [tire]
    for k in range(bolts):
        a = math.radians(90 + 360.0 / bolts * k)
        parts.append(cyl((math.cos(a) * 0.37 * r, math.sin(a) * 0.37 * r, h * 0.62), 0.06 * r, h * 0.16,
                         'dark', seg=6))
    for k in range(lugs):
        a = 2 * math.pi * k / lugs
        lg = box((0, 0, 0), (lug_h * 2.2, 2 * math.pi * r / lugs * 0.42, w * 0.86), 'tire', bevel=0.008, bseg=1)
        lg.data.transform(Matrix.Rotation(a, 4, 'Z') @ Matrix.Translation(Vector((r - lug_h * 0.1, 0, 0))))
        lg.data.update()
        parts.append(lg)
    ob = join(parts, name)
    ob.data.transform(Matrix.Rotation(math.radians(90 * side), 4, 'Y'))
    ob.data.update()
    sharp(ob, 50)
    ob.location = center
    return ob


def wheel_mesh_at(center, r=0.42, w=0.28, facing=(0, 1, 0), **kw):
    """A wheel baked into the body (spare wheel on the back, etc.). facing = hub direction."""
    ob = make_wheel('spare', (1, 0, 0), r, w, **kw)
    ob.location = (0, 0, 0)
    q = Vector((1, 0, 0)).rotation_difference(Vector(facing).normalized())
    ob.data.transform(Matrix.Translation(Vector(center)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


# ------------------------------------------------------------------ export + report + render
def g(v):
    """Blender -> vehicle space in the game (x right, y up, z back), metres."""
    return (round(-v[0], 3), round(v[2], 3), round(v[1], 3))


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


def report(tag, body, wheels):
    bpy.context.view_layer.update()
    mn, mx = bbox([body] + wheels)
    print('[veh] %s body tris=%d wheel tris=%d total=%d' % (tag, tris(body), tris(wheels[0]),
                                                            tris(body) + sum(tris(w) for w in wheels)))
    print('[veh] %s size w=%.2f h=%.2f l=%.2f  (y front %.2f .. rear %.2f)' % (
        tag, mx.x - mn.x, mx.z - mn.z, mx.y - mn.y, mn.y, mx.y))
    bmn, bmx = bbox([body])
    print('[veh] %s body min z %.3f (ground clearance)' % (tag, bmn.z))
    for w in wheels:
        a, b = bbox([w])
        print('[veh] %-18s centre(game)=%s radius=%.3f' % (w.name, g((a + b) / 2), (b.z - a.z) / 2))
    used = sorted({s.material.name for o in [body] + wheels for s in o.material_slots if s.material})
    print('[veh] %s materials: %s' % (tag, ', '.join(used)))


def render(glb, out, cam_dir=(1.0, -1.25, 0.55), res=(1200, 800), lens=60, fit=0.74):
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
    c.z *= 0.9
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


def turntable(glb, stem):
    """Four looks at the finished model: front 3/4, side, rear 3/4, top-front."""
    render(glb, os.path.join(RENDER_DIR, stem + '_front.png'), cam_dir=(1.0, -1.3, 0.5))
    render(glb, os.path.join(RENDER_DIR, stem + '_side.png'), cam_dir=(1.0, 0.0, 0.1), res=(1200, 640))
    render(glb, os.path.join(RENDER_DIR, stem + '_rear.png'), cam_dir=(-0.9, 1.3, 0.7))
    render(glb, os.path.join(RENDER_DIR, stem + '_top.png'), cam_dir=(-0.5, -0.9, 1.5))


def args():
    return sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
