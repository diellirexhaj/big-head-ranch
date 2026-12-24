"""Big Head Ranch - shared helpers for the project-made aeroplanes (bush plane, tourer, sport plane).

Every plane script in this folder imports this file (which in turn uses the vehicle helpers in
art_src/scripts/vehicles/vehlib.py), builds named parts and exports one GLB into assets/models/planes/.

Conventions (same as the cars): Blender Z-up, nose towards -Y, LEFT wing = +X, units METRES.
The plane is modelled in LEVEL flight attitude with the bottom of the main tyres on z = 0 and the
world origin on the ground under the centre of gravity.

Named parts the game depends on (each object's ORIGIN is its pivot):
  body, glass, prop (spin axis = local Y), prop_disc, aileron_l/r, flap_l/r, elevator (hinge = local X;
  + angle = trailing edge UP), rudder (hinge = local Z; + angle = trailing edge to the RIGHT wing),
  wheel-front-left/right, wheel-tail, door_l/r (hinge = local Z), yoke, needle_*,
  empties seat_0.., eye_0, exhaust.

Material names are colour slots read by the game: paint (repainted by the player), trim, dark, metal,
tire, rim, seat, floor, wood, panel, dial, needle, glass (see-through), lamp, prop, prop_blur,
nav_red, nav_green.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, '..', 'vehicles')))
import vehlib as V  # noqa: E402

ROOT = V.ROOT
GLB_DIR = os.path.join(ROOT, 'assets', 'models', 'planes')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'planes')
for _d in (GLB_DIR, RENDER_DIR):
    os.makedirs(_d, exist_ok=True)

V.PALETTE.update({
    'paint': (0.86, 0.31, 0.13),      # warm bush-plane red-orange (the player can repaint this slot)
    'trim': (0.97, 0.92, 0.80),       # cream stripe, wing tips
    'dark': (0.17, 0.16, 0.18),
    'metal': (0.66, 0.69, 0.73),
    'tire': (0.14, 0.13, 0.15),
    'rim': (0.84, 0.85, 0.88),
    'seat': (0.56, 0.31, 0.20),       # saddle-brown leather
    'floor': (0.36, 0.35, 0.34),      # cabin lining
    'wood': (0.70, 0.49, 0.29),
    'panel': (0.21, 0.22, 0.25),
    'dial': (0.95, 0.92, 0.82),
    'needle': (0.90, 0.28, 0.14),
    'prop': (0.16, 0.15, 0.17),
    'prop_blur': (0.55, 0.57, 0.60),
    'nav_red': (0.92, 0.16, 0.14),
    'nav_green': (0.20, 0.78, 0.36),
    'glass': (0.70, 0.88, 0.98),
    'lamp': (1.00, 0.93, 0.62),
})
V.ALPHA['prop_blur'] = 0.22
V.ROUGH['prop_blur'] = 0.6


# ------------------------------------------------------------------ small helpers
def lerp(a, b, t):
    return a + (b - a) * t


def interp(table, x):
    """Piecewise-linear lookup in [(x, y), ...] sorted by x."""
    if x <= table[0][0]:
        return table[0][1]
    for k in range(len(table) - 1):
        x0, y0 = table[k]
        x1, y1 = table[k + 1]
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / max(x1 - x0, 1e-9)
    return table[-1][1]


def obj_from_bm(bm, name, mats, smooth=True, angle=35):
    """mats: one material name or a list (faces carry material_index)."""
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for m in ([mats] if isinstance(mats, str) else mats):
        me.materials.append(V.mat(m))
    if smooth:
        V.sharp(ob, angle)
    return ob


def set_origin(ob, origin):
    """Move the object's origin to a world point without moving the geometry."""
    origin = Vector(origin)
    ob.data.transform(Matrix.Translation(-origin))
    ob.data.update()
    ob.location = origin
    return ob


def empty(name, loc):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.1
    e.location = Vector(loc)
    bpy.context.scene.collection.objects.link(e)
    return e


def loft(rings, m='paint', cap0=True, cap1=True, name='loft', angle=35, closed=True):
    """Skin through rings (lists of Vectors, same count). closed = each ring is a closed loop."""
    bm = bmesh.new()
    R = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(rings[0])
    for j in range(len(R) - 1):
        for i in range(n if closed else n - 1):
            a, b = R[j][i], R[j][(i + 1) % n]
            c, d = R[j + 1][(i + 1) % n], R[j + 1][i]
            try:
                bm.faces.new((a, b, c, d))
            except ValueError:
                pass
    if cap0 and closed:
        bm.faces.new(R[0])
    if cap1 and closed:
        bm.faces.new(list(reversed(R[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(bm, name, m, True, angle)


def plate(outline, th, M=None, m='paint', bevel=0.012, name='plate', angle=35):
    """Flat slab: closed outline [(u, v)] in the local XY plane, thickness th along local Z
    (centred), edges chamfered. M places it in the world."""
    bm = bmesh.new()
    top = [bm.verts.new((u, v, th / 2)) for u, v in outline]
    bot = [bm.verts.new((u, v, -th / 2)) for u, v in outline]
    n = len(outline)
    for i in range(n):
        bm.faces.new((bot[i], bot[(i + 1) % n], top[(i + 1) % n], top[i]))
    ft = bm.faces.new(top)
    fb = bm.faces.new(list(reversed(bot)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        edges = list(ft.edges) + list(fb.edges)
        bmesh.ops.bevel(bm, geom=edges, offset=min(bevel, th * 0.45), offset_type='OFFSET', segments=1,
                        profile=0.5, affect='EDGES', clamp_overlap=True)
    if M is not None:
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    return obj_from_bm(bm, name, m, True, angle)


def tri_plate(a, b, c, th=0.03, m='paint'):
    """A flat panel through three world points (gear-leg fairing)."""
    a, b, c = Vector(a), Vector(b), Vector(c)
    n = (b - a).cross(c - a).normalized() * (th / 2)
    bm = bmesh.new()
    T = [bm.verts.new(p + n) for p in (a, b, c)]
    B = [bm.verts.new(p - n) for p in (a, b, c)]
    bm.faces.new(T)
    bm.faces.new(list(reversed(B)))
    for i in range(3):
        bm.faces.new((B[i], B[(i + 1) % 3], T[(i + 1) % 3], T[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(bm, 'tri', m, True, 30)


def strut(a, b, chord=0.085, thick=0.032, m='paint', sides=8, flow=(0, 1, 0)):
    """Streamlined (elliptical) strut from a to b; the long axis of the section lies along the airflow."""
    a, b = Vector(a), Vector(b)
    t = (b - a).normalized()
    f = Vector(flow)
    n1 = (f - t * f.dot(t)).normalized()
    n2 = t.cross(n1).normalized()
    rings = []
    for p in (a, b):
        rings.append([p + n1 * math.cos(2 * math.pi * i / sides) * chord / 2 +
                      n2 * math.sin(2 * math.pi * i / sides) * thick / 2 for i in range(sides)])
    return loft(rings, m, name='strut', angle=50)


def rod(a, b, r=0.012, m='metal', sides=6):
    return V.tube([a, b], r, m, sides=sides)


def lettering(text, font_path, height, map_fn, m='trim', res=2, cuts=0, hint=(0, 0, 1)):
    """Flat letters as geometry. The text is laid out in (u, v) = (reading direction, letter up), metres,
    lower-left corner at (0, 0), letters 'height' tall; map_fn(u, v) -> world point."""
    cu = bpy.data.curves.new('txt', 'FONT')
    cu.body = text
    try:
        cu.font = bpy.data.fonts.load(font_path)
    except Exception as e:
        print('[plane] font not loaded:', e)
    cu.resolution_u = res
    tob = bpy.data.objects.new('txt', cu)
    bpy.context.scene.collection.objects.link(tob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tob.evaluated_get(dg))
    bpy.data.objects.remove(tob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if cuts > 0:
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=cuts, use_grid_fill=True)
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    k = height / max(max(ys) - min(ys), 1e-6)
    x0, y0 = min(xs), min(ys)
    for v in bm.verts:
        v.co = map_fn((v.co.x - x0) * k, (v.co.y - y0) * k)
    bm.normal_update()
    h = Vector(hint)
    flip = [f for f in bm.faces if f.normal.dot(h) < 0]
    if flip:
        bmesh.ops.reverse_faces(bm, faces=flip)
    print('[plane] lettering %r width=%.2f tris=%d' % (text, (max(xs) - x0) * k, sum(len(f.verts) - 2 for f in bm.faces)))
    return obj_from_bm(bm, 'lettering', m, False)


# ------------------------------------------------------------------ wing
# Flat-bottomed classic section, 11.7 % thick (normalised chord). (x/c, z/c)
AF_UP = [(0.0, 0.035), (0.0125, 0.0545), (0.025, 0.065), (0.05, 0.079), (0.10, 0.096), (0.20, 0.1136),
         (0.30, 0.117), (0.40, 0.114), (0.50, 0.105), (0.60, 0.0915), (0.70, 0.0735), (0.80, 0.0522),
         (0.90, 0.028), (1.0, 0.004)]
AF_LO = [(0.0, 0.035), (0.0125, 0.0193), (0.025, 0.0146), (0.05, 0.0093), (0.10, 0.0042), (0.20, 0.0003),
         (0.30, 0.0), (1.0, 0.0)]
UP_C = [0.0, 0.01, 0.035, 0.08, 0.16, 0.28, 0.42, 0.58, 0.76, 0.88, 1.0]
LO_C = [0.0, 0.012, 0.045, 0.12, 0.30, 0.76, 1.0]


def af_up(c):
    return interp(AF_UP, c)


def af_lo(c):
    return interp(AF_LO, c)


def af_section(c0=0.0, c1=1.0):
    """Closed polygon [(c, t)] of the section between chord fractions c0 and c1."""
    ups = sorted(set([c for c in UP_C if c0 < c < c1] + [c0, c1]))
    los = sorted(set([c for c in LO_C if c0 < c < c1] + [c0, c1]), reverse=True)
    pts = [(c, af_up(c)) for c in ups]
    for c in los:
        p = (c, af_lo(c))
        if abs(p[1] - pts[-1][1]) < 1e-6 and abs(p[0] - pts[-1][0]) < 1e-6:
            continue
        if abs(p[1] - pts[0][1]) < 1e-6 and abs(p[0] - pts[0][0]) < 1e-6:
            continue
        pts.append(p)
    return pts


def surface_section(hinge=0.76):
    """Aileron / flap section behind the hinge with a round nose that turns inside the wing."""
    tm = (af_up(hinge) + af_lo(hinge)) / 2
    r = (af_up(hinge) - af_lo(hinge)) / 2 * 0.96
    mid = (hinge + 1.0) / 2
    pts = [(hinge, tm + r), (mid, af_up(mid) * 0.985), (1.0, 0.004), (1.0, 0.0), (hinge, tm - r)]
    for a in (225, 180, 135):
        pts.append((hinge + r * math.cos(math.radians(a)), tm + r * math.sin(math.radians(a))))
    return pts, (hinge, tm)


def wing_matrix(side, le_y, z0, incidence=2.5, dihedral=1.5):
    """Wing frame -> world. Wing frame: x = span (already signed by side), y = chord from the leading
    edge towards the tail, z = thickness up from the flat bottom."""
    return (Matrix.Translation((0, le_y, z0)) @ Matrix.Rotation(math.radians(-side * dihedral), 4, 'Y') @
            Matrix.Rotation(math.radians(-incidence), 4, 'X'))


def wing_prism(poly, s0, s1, M, side, chord, m='paint', name='wingpart', pivot=None):
    """Closed prism of a section polygon between two span stations. pivot = (s, c, t): the part becomes
    its own object with the origin there and its local X along the span (hinge axis)."""
    bm = bmesh.new()
    off = Vector((0, 0, 0))
    if pivot is not None:
        off = Vector((side * pivot[0], pivot[1] * chord, pivot[2] * chord))
    A = [bm.verts.new(Vector((side * s0, c * chord, t * chord)) - off) for c, t in poly]
    B = [bm.verts.new(Vector((side * s1, c * chord, t * chord)) - off) for c, t in poly]
    n = len(poly)
    for i in range(n):
        bm.faces.new((A[i], A[(i + 1) % n], B[(i + 1) % n], B[i]))
    bm.faces.new(A)
    bm.faces.new(list(reversed(B)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if pivot is None:
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
        return obj_from_bm(bm, name, m, True, 32)
    ob = obj_from_bm(bm, name, m, True, 32)
    ob.matrix_world = M @ Matrix.Translation(off)
    return ob


def wing_tip(s0, M, side, chord, m='trim', steps=((0.0, 1.0), (0.14, 0.965), (0.27, 0.87), (0.37, 0.70), (0.44, 0.44)),
             about=(0.42, 0.05)):
    """Rounded tip: the full section shrinking towards a point at 'about' (c, t)."""
    poly = af_section(0.0, 1.0)
    rings = []
    for ds, f in steps:
        rings.append([M @ Vector((side * (s0 + ds), (about[0] + (c - about[0]) * f) * chord,
                                  (about[1] + (t - about[1]) * (0.35 + 0.65 * f)) * chord)) for c, t in poly])
    return loft(rings, m, name='tip', angle=32)


def wing_point(M, side, chord, s, c, t=0.0):
    return M @ Vector((side * s, c * chord, t * chord))


# ------------------------------------------------------------------ wheels + propeller
def tundra_wheel(name, center, r=0.38, w=0.30, rim_r=0.16, seg=18, bolts=5):
    """Fat, soft low-pressure tyre on a small hub. Axle along X, hub cap on the outer side."""
    side = 1 if center[0] >= 0 else -1
    h = w / 2
    prof = [(0.0, -h * 0.50), (rim_r * 0.9, -h * 0.55), (rim_r, -h * 0.74), (r * 0.64, -h * 0.99),
            (r * 0.87, -h * 0.80), (r * 0.975, -h * 0.42), (r, 0.0), (r * 0.975, h * 0.42),
            (r * 0.87, h * 0.80), (r * 0.64, h * 0.99), (rim_r, h * 0.74), (rim_r * 0.9, h * 0.50),
            (rim_r * 0.45, h * 0.62), (0.0, h * 0.66)]
    tyre = V.lathe(prof, 'tire', seg=seg)
    me = tyre.data
    me.materials.append(V.mat('rim'))
    for poly in me.polygons:
        if Vector((poly.center.x, poly.center.y)).length < rim_r * 0.99:
            poly.material_index = 1
    parts = [tyre]
    for k in range(bolts):
        a = math.radians(90 + 360.0 / bolts * k)
        parts.append(V.cyl((math.cos(a) * rim_r * 0.62, math.sin(a) * rim_r * 0.62, h * 0.60), rim_r * 0.11,
                           h * 0.14, 'tire', seg=6))
    ob = V.join(parts, name)
    ob.data.transform(Matrix.Rotation(math.radians(90 * side), 4, 'Y'))
    ob.data.update()
    V.sharp(ob, 40)
    ob.location = center
    return ob


def propeller(name, hub, r=0.95, spinner_r=0.13, spinner_len=0.30, blades=2, tip_m='trim'):
    """Spinner + twisted blades. Origin at the hub centre, spin axis = local Y, nose towards -Y."""
    parts = []
    sp = V.lathe([(0.0, spinner_len), (spinner_r * 0.42, spinner_len * 0.86), (spinner_r * 0.78, spinner_len * 0.55),
                  (spinner_r, spinner_len * 0.14), (spinner_r, 0.0), (0.0, 0.0)], 'trim', seg=14)
    V.xform(sp, (0, 0, 0), (90, 0, 0))
    parts.append(sp)
    stations = [(0.10, 0.085, 0.060, 52), (0.30, 0.150, 0.040, 34), (0.55, 0.170, 0.028, 24),
                (0.84, 0.135, 0.018, 16), (0.95, 0.070, 0.010, 13)]   # (r frac, chord, thick, pitch deg)

    def ring(fr, ch, th, pitch, flip):
        prof = [(-0.5 * ch, 0.0), (-0.22 * ch, 0.5 * th), (0.28 * ch, 0.42 * th), (0.5 * ch, 0.0),
                (0.28 * ch, -0.30 * th), (-0.22 * ch, -0.42 * th)]
        a = math.radians(pitch)
        out = []
        for u, v in prof:
            x = u * math.cos(a) - v * math.sin(a)
            y = -(u * math.sin(a) + v * math.cos(a)) - spinner_len * 0.22
            p = Vector((x, y, fr * r))
            if flip:
                p = Vector((-p.x, p.y, -p.z))
            out.append(p)
        return out

    for b in range(blades):
        rot = Matrix.Rotation(2 * math.pi * b / blades, 4, 'Y')
        main = loft([ring(*s, False) for s in stations[:4]], 'prop', name='blade', angle=40)
        tip = loft([ring(*s, False) for s in stations[3:]], tip_m, name='bladetip', angle=40)
        for o in (main, tip):
            o.data.transform(rot)
            o.data.update()
            parts.append(o)
    ob = V.join(parts, name)
    V.sharp(ob, 40)
    ob.location = Vector(hub)
    # blur disc: a flat ring, both faces
    bm = bmesh.new()
    seg = 28
    for sgn in (1, -1):
        outer = [bm.verts.new((math.cos(2 * math.pi * i / seg) * r, sgn * 0.004 - spinner_len * 0.22,
                               math.sin(2 * math.pi * i / seg) * r)) for i in range(seg)]
        inner = [bm.verts.new((math.cos(2 * math.pi * i / seg) * spinner_r * 1.05, sgn * 0.004 - spinner_len * 0.22,
                               math.sin(2 * math.pi * i / seg) * spinner_r * 1.05)) for i in range(seg)]
        for i in range(seg):
            q = (outer[i], outer[(i + 1) % seg], inner[(i + 1) % seg], inner[i])
            bm.faces.new(q if sgn < 0 else tuple(reversed(q)))
    disc = obj_from_bm(bm, name + '_disc', 'prop_blur', False)
    disc.location = Vector(hub)
    return ob, disc


# ------------------------------------------------------------------ export + check + render
def export_glb(objs, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_cameras=False,
                              export_lights=False, export_materials='EXPORT')
    print('[plane] exported', path)


def check_glb(path):
    """Fresh import; prints every node with its world origin, bounds and triangle count."""
    V.reset()
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    total = 0
    amn = Vector((1e9, 1e9, 1e9))
    amx = Vector((-1e9, -1e9, -1e9))
    for o in sorted(bpy.data.objects, key=lambda x: x.name):
        loc = o.matrix_world.translation
        if o.type != 'MESH':
            print('[check] %-18s %-5s origin=(%.3f, %.3f, %.3f)' % (o.name, o.type, loc.x, loc.y, loc.z))
            continue
        pts = [o.matrix_world @ v.co for v in o.data.vertices]
        mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        for k in range(3):
            amn[k] = min(amn[k], mn[k])
            amx[k] = max(amx[k], mx[k])
        t = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += t
        mats = ','.join(s.material.name for s in o.material_slots if s.material)
        sc = o.matrix_world.to_scale()
        ax = o.matrix_world.to_3x3() @ Vector((1, 0, 0))
        if abs(ax.x) < 0.99999:
            print('[check] %-18s local X axis in the world = (%.4f, %.4f, %.4f)' % (o.name, ax.x, ax.y, ax.z))
        print('[check] %-18s MESH  origin=(%.3f, %.3f, %.3f) min=(%.2f, %.2f, %.2f) max=(%.2f, %.2f, %.2f) tris=%d scale=(%.2f,%.2f,%.2f) mats=%s' % (
            o.name, loc.x, loc.y, loc.z, mn.x, mn.y, mn.z, mx.x, mx.y, mx.z, t, sc.x, sc.y, sc.z, mats))
    print('[check] TOTAL tris=%d  span=%.2f length=%.2f height=%.2f  (y %.2f .. %.2f, z %.2f .. %.2f)' % (
        total, amx.x - amn.x, amx.y - amn.y, amx.z - amn.z, amn.y, amx.y, amn.z, amx.z))


def _scene(glb, res, hide=(), pose=None):
    V.reset()
    bpy.ops.import_scene.gltf(filepath=glb)
    scn = bpy.context.scene
    for o in bpy.data.objects:
        if o.name in hide:
            o.hide_render = True
    if pose:
        pose(bpy.data.objects)
    for m in bpy.data.materials:
        # like the game: back faces are not drawn (shows missing inside walls and turned faces)
        m.use_backface_culling = m.name not in ('glass', 'prop_blur')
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
    bgn.inputs[0].default_value = tuple(V.srgb_to_lin(v) for v in (0.80, 0.89, 0.97)) + (1,)
    bgn.inputs[1].default_value = 0.95
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, 0))
    gp = bpy.context.active_object
    gp.data.materials.append(V.mat('_ground'))
    ld = bpy.data.lights.new('sun', 'SUN')
    ld.energy = 2.4
    ld.angle = math.radians(14)
    sun = bpy.data.objects.new('sun', ld)
    scn.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(42), math.radians(-12), math.radians(-30)))
    cd = bpy.data.cameras.new('cam')
    cam = bpy.data.objects.new('cam', cd)
    scn.collection.objects.link(cam)
    scn.camera = cam
    cd.clip_start = 0.03
    cd.clip_end = 8000
    return scn, cam, cd


def render_look(glb, out, eye, target, lens=50, res=(1200, 800), hide=(), pose=None):
    """One picture from a camera at eye looking at target (world metres)."""
    scn, cam, cd = _scene(glb, res, hide, pose)
    cd.lens = lens
    eye, target = Vector(eye), Vector(target)
    cam.location = eye
    cam.rotation_euler = (target - eye).to_track_quat('-Z', 'Y').to_euler()
    scn.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('[render] wrote', out)


def render_dir(glb, out, cam_dir, center, dist, lens=50, res=(1200, 800), hide=(), pose=None):
    d = Vector(cam_dir).normalized()
    render_look(glb, out, Vector(center) + d * dist, center, lens, res, hide, pose)


def args():
    return sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
