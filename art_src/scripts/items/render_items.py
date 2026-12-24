"""Render item contact sheets by re-importing the exported GLBs (what Godot loads).
Usage: blender --background --factory-startup --python render_items.py -- sheet bites [preview OUT.png name ...]
  sheet -> art_src/renders/items/items_sheet.png  (every item fitted to an equal cell, real size in the label)
  bites -> art_src/renders/items/food_bites.png   (whole / bite1 / bite2 for every food, same scale per food)
Items are turned 180 deg so their front (Blender +Y = Godot -Z) faces the camera. The magenta dot is the grip origin.
"""
import bpy, sys, os, math
from mathutils import Vector, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'farm'))
import itemlib as I
import render_sheets as R
F = I.F
F.PALETTE['grip'] = (1.0, 0.15, 0.85)

TOOLS = ['hoe', 'axe', 'snow_shovel', 'fishing_rod', 'watering_can', 'feed_bucket', 'seed_pouch']
FOOD = ['cocoa_mug', 'burger', 'pie_slice', 'sandwich', 'soup_bowl', 'gingerbread_man', 'carrot_snack']
FISH = ['fish_minnow', 'fish_perch', 'fish_trout', 'fish_rainbow', 'fish_pike', 'fish_golden', 'junk_mitten',
        'junk_boot']


TURN = 28  # degrees: items turned 3/4 toward the camera (camera itself looks straight down +Y)


def load(stem, k=None, fit=None, marker=True):
    p = os.path.join(I.OUT_DIR, stem + '.glb')
    if not os.path.exists(p):
        return None, 0
    objs = R.imp(p)
    mn, mx = R.world_bbox(objs)
    real = max(mx - mn)
    if k is None:
        k = fit / real if fit else 1.0
    for o in objs:
        o.rotation_mode = 'XYZ'
        o.rotation_euler = Euler((0, 0, math.pi + math.radians(TURN)))
        o.scale = (k, k, k)
        o.location = (0, 0, 0)
    if marker:
        bm = sphere_marker(0.012)
        objs.append(bm)
    return objs, real


def sphere_marker(r):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=12, ring_count=8, location=(0, 0, 0))
    m = bpy.context.active_object
    m.data.materials.append(F.mat('grip'))
    return m


def place(objs, cx, cy):
    mn, mx = R.world_bbox([o for o in objs if o.type == 'MESH'])
    R.move(objs, Vector((cx - (mn.x + mx.x) / 2, cy - (mn.y + mx.y) / 2, -mn.z)))


def label(text, loc, size, elev, yaw):
    lb = R.label(text, Vector(loc), size)
    lb.rotation_euler = Euler((math.radians(90 - elev), 0, math.radians(yaw)))
    return lb


def grid_render(rows, out, res, cw, ch, fit, elev=24, yaw=-24, lbl=0.035, row_titles=None, per_col_scale=None):
    """rows: list of lists of (stem, text). Row 0 is the front row."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    allobjs = []
    for r, row in enumerate(rows):
        n = len(row)
        for c, (stem, text) in enumerate(row):
            k = per_col_scale[c] if per_col_scale else None
            objs, real = load(stem, k=k, fit=None if k else fit)
            if not objs:
                continue
            cx = (c - (n - 1) / 2) * cw
            cy = r * ch
            place(objs, cx, cy)
            allobjs += objs
            t = text if text is not None else '%s  %.2f m' % (stem.replace('_', ' '), real)
            mn, mx = R.world_bbox([o for o in objs if o.type == 'MESH'])
            allobjs.append(label(t, (cx, mn.y - 0.03, 0.0), lbl, elev, yaw))
        if row_titles:
            allobjs.append(label(row_titles[r], (-(n - 1) / 2 * cw - cw * 0.85, r * ch, 0.06), lbl * 1.4, elev, yaw))
    R.setup(allobjs, out, res=res, elev=elev, yaw=yaw, bg=(0.93, 0.95, 0.97))


def sheet():
    rows = [[(s, None) for s in FISH], [(s, None) for s in FOOD], [(s, None) for s in TOOLS]]
    grid_render(rows, os.path.join(I.RENDER_DIR, 'items_sheet.png'), (2400, 1100), 0.36, 0.78, 0.28,
                elev=26, yaw=0, lbl=0.022, row_titles=['FISH + JUNK', 'FOOD', 'TOOLS'])


def bites():
    rows = []
    for st in (2, 1, 0):
        rows.append([((s if st == 0 else '%s_bite%d' % (s, st)), (s if st == 0 else 'bite %d' % st)) for s in FOOD])
    # one scale per food column (fitted on the whole version)
    ks = []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for s in FOOD:
        objs, real = load(s, marker=False)
        ks.append(0.26 / real if real else 1.0)
    grid_render(rows, os.path.join(I.RENDER_DIR, 'food_bites.png'), (2400, 1300), 0.34, 0.62, None,
                elev=32, yaw=0, lbl=0.022, per_col_scale=ks, row_titles=['BITE 2', 'BITE 1', 'WHOLE'])


def preview(out, names, cols=7):
    rows = []
    for i in range(0, len(names), cols):
        rows.append([(n, None) for n in names[i:i + cols]])
    rows.reverse()
    grid_render(rows, out, (2000, 600 * len(rows)), 0.36, 0.78, 0.28, elev=26, yaw=0, lbl=0.022)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['sheet', 'bites']
    if argv and argv[0] == 'preview':
        preview(argv[1], argv[2:])
    else:
        for a in argv:
            globals()[a]()
