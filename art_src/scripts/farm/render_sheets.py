"""Render preview contact sheets by re-importing the exported GLBs.
Usage: blender --background --python render_sheets.py -- <sheet> [<sheet> ...]
sheets: animals crops items props
"""
import bpy, sys, os, json, math, glob
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F

ANIM = F.OUT['animals']
CROP = F.OUT['crops']
PROP = F.OUT['props']


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def imp(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    return [o for o in new if o.type == 'MESH']


def g2b(v):
    return Vector((v[0], -v[2], v[1]))


def animal_group(name):
    sj = os.path.join(ANIM, name + '_sockets.json')
    if not os.path.exists(sj):
        return None
    s = json.load(open(sj))
    objs = imp(os.path.join(ANIM, name + '_body.glb'))
    h = imp(os.path.join(ANIM, name + '_head.glb'))
    for o in h:
        o.location = g2b(s['head'])
    objs += h
    for lp in s['legs']:
        l = imp(os.path.join(ANIM, name + '_leg.glb'))
        for o in l:
            o.location = g2b(lp)
        objs += l
    return objs


def world_bbox(objs):
    bpy.context.view_layer.update()
    pts = []
    for o in objs:
        pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def move(objs, d):
    for o in objs:
        o.location += d


def label(text, loc, size):
    cu = bpy.data.curves.new('lbl', 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'CENTER'
    ob = bpy.data.objects.new('lbl_' + text, cu)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    ob.data.materials.append(F.mat('dark'))
    return ob


def layout(rows, gap=0.35, row_gap=0.6, lbl=0.08):
    """rows: list of list of (label, objs). Front row first (most -Y)."""
    y = 0.0
    allobjs = []
    for row in rows:
        x = 0.0
        depth = 0.0
        placed = []
        for text, objs in row:
            if not objs:
                continue
            mn, mx = world_bbox(objs)
            w = mx.x - mn.x
            move(objs, Vector((x - mn.x, y - (mn.y + mx.y) / 2, 0)))
            placed.append((text, objs, x + w / 2))
            depth = max(depth, mx.y - mn.y)
            x += w + gap
        # center row on x=0
        off = -(x - gap) / 2
        for text, objs, cx in placed:
            move(objs, Vector((off, 0, 0)))
            mn, mx = world_bbox(objs)
            l = label(text, Vector((cx + off, mn.y - lbl * 1.2, 0.002)), lbl)
            allobjs += objs + [l]
        y += depth + row_gap
    return allobjs


def setup(objs, out, res=(1800, 1100), elev=28, yaw=-28, bg=(0.80, 0.89, 0.96)):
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
    lin = tuple(F.srgb_to_lin(c) for c in bg) + (1,)
    bgn.inputs[0].default_value = lin
    bgn.inputs[1].default_value = 0.6
    # ground
    mn, mx = world_bbox([o for o in objs if o.type == 'MESH'])
    F.PALETTE['_ground'] = (0.80, 0.88, 0.72)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
    g = bpy.context.active_object
    g.data.materials.append(F.mat('_ground'))
    # sun
    ld = bpy.data.lights.new('sun', 'SUN')
    ld.energy = 2.3
    ld.angle = math.radians(12)
    sun = bpy.data.objects.new('sun', ld)
    scn.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(40), math.radians(-18), math.radians(-35)))
    # camera
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cam = bpy.data.objects.new('cam', cd)
    scn.collection.objects.link(cam)
    scn.camera = cam
    rot = Euler((math.radians(90 - elev), 0, math.radians(yaw)))
    R = rot.to_matrix()
    Ri = R.inverted()
    pts = []
    bpy.context.view_layer.update()
    for o in objs:
        if o.type in ('MESH', 'FONT'):
            pts += [Ri @ (o.matrix_world @ Vector(c)) for c in o.bound_box]
    cmn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    cmx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (cmn + cmx) / 2
    aspect = res[0] / res[1]
    wd, ht = cmx.x - cmn.x, cmx.y - cmn.y
    cd.ortho_scale = max(wd, ht * aspect) * 1.08
    cd.clip_end = 1000
    cam.rotation_euler = rot
    cam.location = R @ Vector((c.x, c.y, cmx.z + 50))
    scn.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('[render] wrote', out)


def sheet_animals():
    names = ['chicken', 'turkey', 'pig', 'goat', 'cow']
    row = []
    for n in names:
        g = animal_group(n)
        if g:
            row.append((n, g))
    objs = layout([row], gap=0.45, lbl=0.09)
    setup(objs, os.path.join(F.RENDER_DIR, 'animals.png'))
    # side view to check legs/feet
    bpy.data.objects.remove(bpy.data.objects['cam'], do_unlink=True)
    for o in list(bpy.data.objects):
        if o.type in ('LIGHT',) or o.name.startswith('Plane'):
            bpy.data.objects.remove(o, do_unlink=True)
    setup(objs, os.path.join(F.RENDER_DIR, 'animals_side.png'), elev=4, yaw=-90)


def sheet_crops():
    crops = ['wheat', 'carrot', 'potato', 'cabbage', 'xmas_tree']
    rows = []
    soil = [('soil_plot', imp(os.path.join(CROP, 'soil_plot.glb'))),
            ('soil_plot_wet', imp(os.path.join(CROP, 'soil_plot_wet.glb')))]
    rows.append(soil)
    for c in crops:
        row = []
        for i in range(4):
            p = os.path.join(CROP, '%s_%d.glb' % (c, i))
            if os.path.exists(p):
                row.append(('%s_%d' % (c, i), imp(p)))
        if c == 'xmas_tree' and os.path.exists(os.path.join(CROP, 'xmas_tree_cut.glb')):
            row.append(('xmas_tree_cut', imp(os.path.join(CROP, 'xmas_tree_cut.glb'))))
        if row:
            rows.append(row)
    objs = layout(rows, gap=0.25, row_gap=0.35, lbl=0.07)
    setup(objs, os.path.join(F.RENDER_DIR, 'crops.png'), res=(1800, 1400), elev=22)


def sheet_items():
    names = ['item_carrot', 'item_potato', 'item_cabbage', 'item_wheat', 'item_egg', 'item_milk',
             'item_seed_bag', 'item_feed_bag', 'item_gift', 'item_snowball']
    row = []
    for n in names:
        p = os.path.join(CROP, n + '.glb')
        if os.path.exists(p):
            objs = imp(p)
            mn, mx = world_bbox(objs)
            move(objs, Vector((0, 0, -mn.z)))
            row.append((n.replace('item_', ''), objs))
    objs = layout([row], gap=0.12, lbl=0.035)
    setup(objs, os.path.join(F.RENDER_DIR, 'items.png'), res=(1800, 700), elev=22)


def sheet_props():
    names = [['fence_post', 'fence_wood', 'sign_post', 'mailbox', 'hay_bale', 'feed_trough',
              'feed_trough_full', 'water_trough'], ['chicken_coop', 'ranch_stand']]
    rows = []
    for rn in names:
        row = []
        for n in rn:
            p = os.path.join(PROP, n + '.glb')
            if os.path.exists(p):
                row.append((n, imp(p)))
        rows.append(row)
    objs = layout(rows, gap=0.4, row_gap=0.8, lbl=0.12)
    setup(objs, os.path.join(F.RENDER_DIR, 'props.png'), res=(1800, 1200), elev=24)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['animals']
    for sname in argv:
        clear()
        bpy.ops.wm.read_factory_settings(use_empty=True)
        globals()['sheet_' + sname]()
