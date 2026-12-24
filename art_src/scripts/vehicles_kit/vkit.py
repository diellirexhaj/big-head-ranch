"""Shared helpers for the vehicle festive/upgrade kits (Blender 5.2 headless).

Re-uses the farm v2 geometry helpers (farmlib) so the kits share the same chunky, soft look.
Blender axes while modelling: Z up, front = -Y, model left = +X. The glTF exporter turns that into
+Y up, front = +Z (the Kenney car convention). Each kit is ONE mesh whose origin is its attach point.
"""
import bpy, os, sys, math
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'farm'))
import farmlib as F  # noqa: E402

ROOT = F.ROOT
KIT_DIR = os.path.join(ROOT, 'assets', 'models', 'vehicle_kits')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'vehicle_kits')
for d in (KIT_DIR, RENDER_DIR):
    os.makedirs(d, exist_ok=True)

# extra plain colours (sRGB) on top of the farm palette
F.PALETTE.update({
    'chrome': (0.86, 0.88, 0.92),
    'rubber': (0.16, 0.16, 0.18),
    'plush': (0.55, 0.35, 0.20),
    'plushtip': (0.80, 0.62, 0.42),
    'clip': (0.22, 0.22, 0.25),
    'purple': (0.62, 0.42, 0.86),
    'ribbon': (0.98, 0.86, 0.36),
    'wire': (0.13, 0.33, 0.20),
    'bulb_red': (1.0, 0.30, 0.28),
    'bulb_green': (0.40, 1.0, 0.45),
    'bulb_blue': (0.40, 0.62, 1.0),
    'bulb_gold': (1.0, 0.80, 0.30),
})
for k in ('bulb_red', 'bulb_green', 'bulb_blue', 'bulb_gold'):
    F.EMISSIVE[k] = 2.0
BULB_DEFAULT = F.PALETTE['bulb']
GLOSS = {'chrome': (0.25, 0.6), 'bulb': (0.35, 0.0), 'red': (0.6, 0.0)}


def fresh(bulb_color=None):
    """Empty scene + fresh materials (so 'bulb' can be re-coloured per kit)."""
    F.reset()
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    F.PALETTE['bulb'] = bulb_color or BULB_DEFAULT


def finish_mats(ob):
    for slot in ob.material_slots:
        m = slot.material
        if m is None or m.name not in GLOSS or not m.node_tree:
            continue
        r, met = GLOSS[m.name]
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                n.inputs['Roughness'].default_value = r
                n.inputs['Metallic'].default_value = met


def merge_slots(ob):
    """Join leaves one slot per source part; merge identical materials into one slot each."""
    me = ob.data
    names = []
    remap = {}
    for i, m in enumerate(me.materials):
        n = m.name if m else ''
        if n not in names:
            names.append(n)
        remap[i] = names.index(n)
    idx = [remap[p.material_index] for p in me.polygons]
    mats = [bpy.data.materials.get(n) for n in names]
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    for p, i in zip(me.polygons, idx):
        p.material_index = i
    return ob


REPORT = []


def export(parts, stem, limit=1500):
    ob = F.join(parts, stem)
    merge_slots(ob)
    finish_mats(ob)
    path = os.path.join(KIT_DIR, stem + '.glb')
    F.export_glb(ob, path)
    mn, mx = F.bbox(ob)
    t = F.tris(ob)
    mats = [m.name for m in ob.data.materials]
    line = '%-34s tris=%5d %s size(gltf x,y,z)=(%.2f, %.2f, %.2f) mats=%s' % (
        stem, t, '!!OVER' if t > limit else '', mx.x - mn.x, mx.z - mn.z, mx.y - mn.y, ','.join(mats))
    print('[kit]', line)
    REPORT.append(line)
    return ob


def orient(ob, loc, direction, up_from=(0, 0, 1)):
    """Rotate mesh so its local +Z points along direction, then move to loc."""
    q = Vector(up_from).rotation_difference(Vector(direction).normalized())
    ob.data.transform(Matrix.Translation(Vector(loc)) @ q.to_matrix().to_4x4())
    ob.data.update()
    return ob


def g2b(v):
    """native glTF (x, y, z) -> Blender (x, -z, y)"""
    return Vector((v[0], -v[2], v[1]))
