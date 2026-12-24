"""Big Head Ranch - store product packaging (Blender 5.2, headless).

Run:  blender -b --python-exit-code 1 -P art_src/scripts/products/make_packaging.py

Builds one GLB per packaging SHAPE into assets/models/products/. Every shape has a surface whose
material is called "label" with UVs 0..1; the game puts the right printed label on it per product
(labels are drawn by tools/make_labels.tscn from our own fonts + renders of our own models).
Other material names are colour slots the game may tint: body, burlap, twine, wood, darkwood,
tin, card, lid, paint, thread.

Blender space: Z up, the label/front faces -Y (= Godot +Z, toward the shopper). Each object's origin
is the centre of its bounding box (the old crates were centred too, so stacking code still fits).
"""
import bpy, bmesh, os, math
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'products')
os.makedirs(OUT, exist_ok=True)

COLORS = {
    'body': (0.93, 0.89, 0.80), 'burlap': (0.85, 0.74, 0.53), 'twine': (0.55, 0.37, 0.22),
    'wood': (0.80, 0.60, 0.38), 'darkwood': (0.52, 0.35, 0.21), 'tin': (0.80, 0.82, 0.85),
    'card': (0.83, 0.66, 0.45), 'lid': (0.70, 0.20, 0.18), 'paint': (0.75, 0.25, 0.22),
    'thread': (0.62, 0.22, 0.18), 'label': (1.0, 1.0, 1.0), 'paper': (0.97, 0.94, 0.86),
}


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    rgb = COLORS.get(name, (1, 0, 1))
    lin = tuple(srgb_to_lin(c) for c in rgb) + (1.0,)
    try:
        m.use_nodes = True
    except Exception:
        pass
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                n.inputs['Base Color'].default_value = lin
                n.inputs['Roughness'].default_value = 0.85
    m.diffuse_color = lin
    return m


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_obj(name, bm, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(mat(m))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def smooth(ob, angle=50):
    for p in ob.data.polygons:
        p.use_smooth = True
    try:
        mod = ob.modifiers.new('ws', 'WEIGHTED_NORMAL')
    except Exception:
        pass
    ob.data.set_sharp_from_angle(angle=math.radians(angle)) if hasattr(ob.data, 'set_sharp_from_angle') else None


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except Exception as e:
            print('modifier', m.name, e)


def cage_box(name, size, m, subsurf=2, deform=None, center=(0, 0, 0)):
    """Box cage -> subdivision surface (soft, pillowy shapes)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if deform:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True)
        for v in bm.verts:
            v.co = deform(v.co)
    for v in bm.verts:
        v.co += Vector(center)
    ob = new_obj(name, bm, [m])
    if subsurf:
        mod = ob.modifiers.new('ss', 'SUBSURF')
        mod.levels = subsurf
        mod.render_levels = subsurf
    apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def box(name, size, m, loc=(0, 0, 0), bevel=0.006, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    ob = new_obj(name, bm, [m])
    ob.location = loc
    ob.rotation_euler = rot
    if bevel > 0:
        b = ob.modifiers.new('bv', 'BEVEL')
        b.width = bevel
        b.segments = 2
        b.limit_method = 'ANGLE'
    apply_mods(ob)
    return ob


def cylinder(name, r, h, m, loc=(0, 0, 0), seg=24, rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=h)
    ob = new_obj(name, bm, [m])
    ob.location = loc
    ob.rotation_euler = rot
    if bevel > 0:
        b = ob.modifiers.new('bv', 'BEVEL')
        b.width = bevel
        b.segments = 2
        b.limit_method = 'ANGLE'
    apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = abs(p.normal.z) < 0.5
    return ob


def torus(name, R, r, m, loc=(0, 0, 0), rot=(0, 0, 0), seg=20, sides=8, arc=1.0):
    bm = bmesh.new()
    rings = []
    n = seg if arc >= 1.0 else seg + 1
    for i in range(n):
        a = 2 * math.pi * arc * i / seg
        c = Vector((math.cos(a) * R, math.sin(a) * R, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        ring = []
        for j in range(sides):
            b = 2 * math.pi * j / sides
            ring.append(bm.verts.new(c + out * math.cos(b) * r + Vector((0, 0, math.sin(b) * r))))
        rings.append(ring)
    for i in range(seg if arc >= 1.0 else seg):
        A = rings[i]
        B = rings[(i + 1) % len(rings)]
        for j in range(sides):
            bm.faces.new((A[j], A[(j + 1) % sides], B[(j + 1) % sides], B[j]))
    ob = new_obj(name, bm, [m])
    ob.location = loc
    ob.rotation_euler = rot
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def decal(name, target, center, axis, w, h, nx=8, ny=8, offset=0.004, m='label'):
    """A label quad that hugs `target`'s surface: built on a plane facing `axis` (a unit Vector),
    each vertex snapped to the closest surface point + `offset` along the surface normal."""
    bpy.context.view_layer.update()
    axis = Vector(axis).normalized()
    up = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, 1, 0))
    right = up.cross(axis).normalized() if abs(axis.z) < 0.9 else Vector((1, 0, 0))
    upv = axis.cross(right).normalized() if abs(axis.z) < 0.9 else Vector((0, 1, 0)) * (-1 if axis.z > 0 else 1)
    # make sure the texture reads upright and not mirrored from outside
    if abs(axis.z) < 0.9:
        right = Vector((-axis.y, axis.x, 0)).normalized()   # the shopper's right when facing the label
        upv = Vector((0, 0, 1))
    else:
        right = Vector((1, 0, 0))
        upv = Vector((0, 1, 0)) if axis.z > 0 else Vector((0, -1, 0))
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    grid = []
    inv = target.matrix_world.inverted()
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u = i / nx
            v = j / ny
            p = Vector(center) + right * (u - 0.5) * w + upv * (v - 0.5) * h + axis * 0.2
            ok, loc, nrm, _ = target.closest_point_on_mesh(inv @ p)
            if ok:
                wp = target.matrix_world @ loc
                wn = (target.matrix_world.to_3x3() @ nrm).normalized()
                p = wp + wn * offset
            row.append((bm.verts.new(p), u, v))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            a, b, c, d = grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]
            f = bm.faces.new((a[0], b[0], c[0], d[0]))
            for loop, src in zip(f.loops, (a, b, c, d)):
                loop[uvl].uv = (src[1], src[2])
    bm.normal_update()
    # face the outside
    for f in bm.faces:
        if f.normal.dot(axis) < 0:
            f.normal_flip()
    ob = new_obj(name, bm, [m])
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def cyl_band(name, r, z0, z1, m='label', seg=32, offset=0.0015, u_span=1.0):
    """Wrap-around label band; u=0.5 sits at the front (-Y)."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    rr = r + offset
    rows = []
    for z, v in ((z0, 0.0), (z1, 1.0)):
        row = []
        for i in range(seg + 1):
            u = i / seg
            a = (u - 0.5) * 2 * math.pi * u_span - math.pi * 0.5   # u=0.5 -> angle -90deg -> -Y
            row.append((bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)), u, v))
        rows.append(row)
    for i in range(seg):
        a, b, c, d = rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]
        f = bm.faces.new((a[0], b[0], c[0], d[0]))
        for loop, src in zip(f.loops, (a, b, c, d)):
            loop[uvl].uv = (src[1], src[2])
    bm.normal_update()
    for f in bm.faces:
        c = f.calc_center_median()
        if f.normal.dot(Vector((c.x, c.y, 0))) < 0:
            f.normal_flip()
    ob = new_obj(name, bm, [m])
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def join(objs, name):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    # origin at the bounding-box centre
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vs = [v.co for v in ob.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c = (mn + mx) * 0.5
    for v in ob.data.vertices:
        v.co -= c
    return ob, mx - mn


def export(ob, size):
    for o in bpy.context.view_layer.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, ob.name + '.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_cameras=False,
                              export_lights=False, export_materials='EXPORT')
    print('[products] %-14s tris=%5d size(x,y,z blender)=(%.2f, %.2f, %.2f) mats=%s' % (
        ob.name, sum(len(p.vertices) - 2 for p in ob.data.polygons), size.x, size.y, size.z,
        [m.name for m in ob.data.materials]))


# ================================================================ shapes
def seed_sack():
    """Small burlap seed sack, gathered neck tied with twine, printed paper label on the front."""
    W, D, H = 0.30, 0.22, 0.30

    def bag(co):
        z = co.z / H + 0.5   # 0 bottom .. 1 top
        k = 1.0 - 0.45 * max(0.0, z - 0.55) / 0.45    # taper towards the neck
        bulge = 1.0 + 0.10 * math.sin(math.pi * min(1.0, z))
        return Vector((co.x * k * bulge, co.y * k * bulge, co.z))
    body = cage_box('sack', (W, D, H), 'burlap', subsurf=2, deform=bag, center=(0, 0, H * 0.5))
    neck = cylinder('neck', 0.055, 0.07, 'burlap', loc=(0, 0, H + 0.0), seg=14)
    tie = torus('tie', 0.058, 0.012, 'twine', loc=(0, 0, H + 0.005), seg=18, sides=6)
    # ruffled top: a short flared cone with a wavy rim
    bm = bmesh.new()
    seg = 16
    bot, top = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        bot.append(bm.verts.new((math.cos(a) * 0.05, math.sin(a) * 0.05, H + 0.03)))
        rr = 0.085 + 0.012 * math.sin(a * 5)
        top.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, H + 0.085 + 0.01 * math.cos(a * 4))))
    for i in range(seg):
        bm.faces.new((bot[i], bot[(i + 1) % seg], top[(i + 1) % seg], top[i]))
    bm.faces.new(top[::-1])
    tuft = new_obj('tuft', bm, ['burlap'])
    sol = tuft.modifiers.new('so', 'SOLIDIFY')
    sol.thickness = 0.008
    apply_mods(tuft)
    for p in tuft.data.polygons:
        p.use_smooth = True
    lab = decal('lab', body, (0, -D * 0.5, H * 0.42), (0, -1, 0), 0.2, 0.17, offset=0.003)
    # dangling twine tag end
    tag = box('tagstring', (0.008, 0.008, 0.06), 'twine', loc=(0.05, -0.05, H - 0.02), bevel=0.0, rot=(0.3, 0, 0.4))
    return join([body, neck, tie, tuft, lab, tag], 'seed_sack')


def feed_bag():
    """Woven feed sack lying flat (as they're stacked in feed stores), stitched ends, label on top."""
    W, D, H = 0.46, 0.32, 0.15

    def pillow(co):
        x, y, z = co.x / W, co.y / D, co.z / H
        k = 1.0 - 0.55 * (abs(x) * 2) ** 3   # flatter towards the stitched ends
        return Vector((co.x, co.y * (1.0 - 0.06 * (abs(x) * 2) ** 2), co.z * max(0.25, k)))
    body = cage_box('bag', (W, D, H), 'body', subsurf=2, deform=pillow, center=(0, 0, 0))
    parts = [body]
    for sx in (-1, 1):
        parts.append(box('seam%d' % sx, (0.03, D * 0.97, 0.03), 'body', loc=(sx * (W * 0.5 - 0.005), 0, 0), bevel=0.008))
        for k in range(7):
            yy = (k - 3) * D * 0.13
            parts.append(box('st%d_%d' % (sx, k), (0.034, 0.012, 0.036), 'thread', loc=(sx * (W * 0.5 - 0.005), yy, 0), bevel=0.0, rot=(0, 0, 0.5)))
    parts.append(decal('lab', body, (0, 0, H * 0.5), (0, 0, 1), 0.32, 0.22, offset=0.003))
    ob, size = join(parts, 'feed_bag')
    return ob, size


def kit_crate():
    """Slatted wooden kit crate with rope handles and a printed card on the front and lid."""
    W, D, H = 0.50, 0.40, 0.32
    parts = []
    t = 0.022
    # corner posts
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box('post', (0.05, 0.05, H), 'darkwood', loc=(sx * (W * 0.5 - 0.025), sy * (D * 0.5 - 0.025), 0), bevel=0.006))
    # side slats (front/back along X, sides along Y), 3 per side with gaps
    for k in range(3):
        z = -H * 0.5 + 0.05 + k * (H - 0.1) / 2.0
        for sy in (-1, 1):
            parts.append(box('slx', (W - 0.06, t, 0.085), 'wood', loc=(0, sy * (D * 0.5 - t * 0.5), z), bevel=0.004))
        for sx in (-1, 1):
            parts.append(box('sly', (t, D - 0.06, 0.085), 'wood', loc=(sx * (W * 0.5 - t * 0.5), 0, z), bevel=0.004))
    # inner box (so the gaps aren't see-through)
    parts.append(box('inner', (W - 0.07, D - 0.07, H - 0.03), 'darkwood', loc=(0, 0, -0.005), bevel=0.0))
    # lid planks
    for k in range(4):
        y = -D * 0.5 + 0.05 + k * (D - 0.1) / 3.0
        parts.append(box('lid', (W, 0.095, t), 'wood', loc=(0, y, H * 0.5 - t * 0.5 + 0.004), bevel=0.004))
    # rope handles on the short sides
    for sx in (-1, 1):
        parts.append(torus('rope', 0.05, 0.01, 'twine', loc=(sx * (W * 0.5 + 0.004), 0, 0.02), rot=(0, math.pi * 0.5, 0), seg=14, sides=6, arc=0.5))
    # printed cards: front and lid
    parts.append(_card('labf', (0, -D * 0.5 - 0.0035, -0.005), 0.30, 0.17, (0, -1, 0)))
    parts.append(_card('labt', (0, 0.0, H * 0.5 + 0.0165), 0.30, 0.19, (0, 0, 1)))
    return join(parts, 'kit_crate')


def _card(name, center, w, h, axis):
    """A flat printed card (UV 0..1) facing `axis`."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    axis = Vector(axis)
    if abs(axis.z) > 0.9:
        right, upv = Vector((1, 0, 0)), Vector((0, 1, 0))
    else:
        right, upv = Vector((-axis.y, axis.x, 0)).normalized(), Vector((0, 0, 1))
    c = Vector(center)
    corners = [(0, 0), (1, 0), (1, 1), (0, 1)]
    vs = [bm.verts.new(c + right * (u - 0.5) * w + upv * (v - 0.5) * h) for u, v in corners]
    f = bm.faces.new(vs)
    for loop, (u, v) in zip(f.loops, corners):
        loop[uvl].uv = (u, v)
    bm.normal_update()
    if f.normal.dot(axis) < 0:
        f.normal_flip()
    return new_obj(name, bm, ['label'])


def food_box():
    """Tall cardboard box (gingerbread cookies) with a printed front and back."""
    W, D, H = 0.20, 0.08, 0.26
    body = box('fb', (W, D, H), 'card', bevel=0.006)
    f = _card('labf', (0, -D * 0.5 - 0.0015, 0), W - 0.012, H - 0.012, (0, -1, 0))
    b = _card('labb', (0, D * 0.5 + 0.0015, 0), W - 0.012, H - 0.012, (0, 1, 0))
    return join([body, f, b], 'food_box')


def food_tray():
    """Low deli clamshell (sandwiches): card tray with a printed sleeve on top + front."""
    W, D, H = 0.24, 0.16, 0.085
    body = box('ft', (W, D, H), 'card', bevel=0.01)
    lid = box('ftl', (W + 0.006, D + 0.006, 0.012), 'lid', loc=(0, 0, H * 0.5 - 0.004), bevel=0.004)
    sleeve_t = _card('lt', (0, 0, H * 0.5 + 0.0035), 0.11, D + 0.004, (0, 0, 1))
    sleeve_f = _card('lf', (0, -D * 0.5 - 0.0045, 0.0), 0.11, H - 0.004, (0, -1, 0))
    return join([body, lid, sleeve_t, sleeve_f], 'food_tray')


def food_can():
    """Soup can: tin body with rolled rims and a wrap-around label."""
    R, H = 0.055, 0.12
    body = cylinder('can', R, H, 'tin', seg=24)
    top = torus('rimt', R - 0.002, 0.004, 'tin', loc=(0, 0, H * 0.5), seg=24, sides=6)
    bot = torus('rimb', R - 0.002, 0.004, 'tin', loc=(0, 0, -H * 0.5), seg=24, sides=6)
    band = cyl_band('lab', R, -H * 0.5 + 0.012, H * 0.5 - 0.012)
    return join([body, top, bot, band], 'food_can')


def cocoa_tin():
    """Round cocoa tin with a coloured lid and a wrap-around label."""
    R, H = 0.07, 0.15
    body = cylinder('tin', R, H, 'tin', seg=28)
    lid = cylinder('lid', R + 0.004, 0.03, 'lid', loc=(0, 0, H * 0.5 - 0.01), seg=28, bevel=0.004)
    knob = cylinder('knob', 0.018, 0.012, 'lid', loc=(0, 0, H * 0.5 + 0.008), seg=12, bevel=0.003)
    band = cyl_band('lab', R, -H * 0.5 + 0.01, H * 0.5 - 0.03)
    return join([body, lid, knob, band], 'cocoa_tin')


def paint_can():
    """Paint tin with a wire handle, coloured lid and label."""
    R, H = 0.085, 0.12
    body = cylinder('pc', R, H, 'tin', seg=28)
    lid = cylinder('lid', R - 0.004, 0.006, 'paint', loc=(0, 0, H * 0.5 + 0.002), seg=28)
    rim = torus('rim', R - 0.003, 0.005, 'tin', loc=(0, 0, H * 0.5), seg=28, sides=6)
    handle = torus('hd', R + 0.004, 0.0035, 'tin', loc=(0, 0, H * 0.5 - 0.02), rot=(math.pi * 0.5, 0, 0), seg=20, sides=5, arc=0.5)
    drip = box('drip', (0.03, 0.004, 0.035), 'paint', loc=(0.04, -R - 0.002, H * 0.5 - 0.02), bevel=0.0)
    band = cyl_band('lab', R, -H * 0.5 + 0.01, H * 0.5 - 0.025)
    return join([body, lid, rim, handle, drip, band], 'paint_can')


def seed_packet():
    """Paper seed packet (for the spinner rack), printed on the front, crimped top."""
    W, D, H = 0.11, 0.012, 0.16
    body = cage_box('pk', (W, D, H), 'paper', subsurf=1, center=(0, 0, 0))
    crimp = box('crimp', (W * 0.98, D * 0.6, 0.014), 'paper', loc=(0, 0, H * 0.5 - 0.005), bevel=0.0)
    lab = decal('lab', body, (0, -D * 0.5, -0.004), (0, -1, 0), W * 0.86, H * 0.84, nx=4, ny=6, offset=0.0012)
    return join([body, crimp, lab], 'seed_packet')


def main():
    for fn in (seed_sack, feed_bag, kit_crate, food_box, food_tray, food_can, cocoa_tin, paint_can, seed_packet):
        reset()
        ob, size = fn()
        export(ob, size)
    print('[products] done')


main()
