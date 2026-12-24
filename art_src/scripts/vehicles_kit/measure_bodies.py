"""Measure the player vehicle bodies in their OWN native glTF coordinates (+Y up).

Usage: blender -b --factory-startup -P measure_bodies.py -- <out.json>

For each body it records node names, wheel bounds and ray-cast height/front profiles,
all converted from Blender (Z-up) back to native glTF axes: g = (bx, bz, -by).
"""
import bpy, sys, os, json, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = r"C:\Users\Admin\ranch game"
BODIES = {
    'hatchback-sports': 'assets/models/kenney/car-kit/hatchback-sports.glb',
    'truck': 'assets/models/kenney/car-kit/truck.glb',
    'sedan': 'assets/models/kenney/car-kit/sedan.glb',
    'sedan-sports': 'assets/models/kenney/car-kit/sedan-sports.glb',
    'delivery': 'assets/models/kenney/car-kit/delivery.glb',
    'van': 'assets/models/kenney/car-kit/van.glb',
    'delivery-flat': 'assets/models/kenney/car-kit/delivery-flat.glb',
    'tractor': 'assets/models/kenney/car-kit/tractor.glb',
    'kart-oobi': 'assets/models/kenney/car-kit/kart-oobi.glb',
    'suv': 'assets/models/kenney/car-kit/suv.glb',
    'snowmobile': 'assets/models/vehicles/snowmobile.glb',
}
WHEELS = ['wheel-front-left', 'wheel-front-right', 'wheel-back-left', 'wheel-back-right']
SKIP = ('character',)   # kart driver is hidden in game


def b2g(v):
    return Vector((v.x, v.z, -v.y))


def import_body(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    return [o for o in bpy.data.objects]


def node_report(objs):
    out = []
    for o in objs:
        out.append({'name': o.name, 'type': o.type, 'parent': o.parent.name if o.parent else None,
                    'loc_g': [round(c, 4) for c in b2g(o.matrix_world.translation)],
                    'mats': [s.material.name for s in getattr(o, 'material_slots', []) if s.material]})
    return out


def mesh_tris_g(o):
    me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    me.calc_loop_triangles()
    M = o.matrix_world
    verts = [b2g(M @ v.co) for v in me.vertices]
    tris = [tuple(t.vertices) for t in me.loop_triangles]
    return verts, tris


def bounds(pts):
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def is_wheel(o):
    n = o.name.lower()
    return n.startswith('wheel') or (o.parent and o.parent.name.lower().startswith('wheel'))


def skip(o):
    n = o.name.lower()
    p = o
    while p:
        if any(p.name.lower().startswith(s) for s in SKIP):
            return True
        p = p.parent
    return False


def measure(stem, rel):
    objs = import_body(os.path.join(ROOT, rel))
    rep = {'nodes': node_report(objs)}
    body_v, body_t = [], []
    wheels = {}
    for o in objs:
        if o.type != 'MESH':
            continue
        v, t = mesh_tris_g(o)
        if skip(o):
            continue
        # which wheel?
        wn = None
        p = o
        while p:
            if p.name in WHEELS or p.name.split('.')[0] in WHEELS:
                wn = p.name.split('.')[0]
                break
            p = p.parent
        if wn:
            wheels.setdefault(wn, []).extend(v)
            continue
        off = len(body_v)
        body_v += v
        body_t += [(a + off, b + off, c + off) for a, b, c in t]
    mn, mx = bounds(body_v)
    rep['body_min'] = [round(c, 4) for c in mn]
    rep['body_max'] = [round(c, 4) for c in mx]
    wl = {}
    for k, pts in wheels.items():
        a, b = bounds(pts)
        c = (a + b) / 2
        wl[k] = {'center': [round(x, 4) for x in c], 'radius': round((b.y - a.y) / 2, 4),
                 'radius_z': round((b.z - a.z) / 2, 4), 'width': round(b.x - a.x, 4),
                 'xmin': round(a.x, 4), 'xmax': round(b.x, 4)}
    rep['wheels'] = wl
    bvh = BVHTree.FromPolygons(body_v, body_t)
    W = mx.x - mn.x
    L = mx.z - mn.z
    H = mx.y - mn.y
    # top height profile along z at several x lanes
    lanes = [0.0, 0.2, 0.35]
    prof = {}
    nz = 48
    for f in lanes:
        row = []
        for i in range(nz + 1):
            z = mn.z + L * i / nz
            hit = bvh.ray_cast(Vector((f * W, mx.y + 1, z)), Vector((0, -1, 0)))
            row.append([round(z, 3), round(hit[0].y, 3) if hit[0] else None])
        prof['x=%.2fW' % f] = row
    rep['top_profile'] = prof
    # width profile: for z slices, top y across x (to get roof width)
    xs = {}
    for zf in (0.15, 0.3, 0.45, 0.6, 0.75, 0.9):
        z = mn.z + L * zf
        row = []
        for i in range(21):
            x = mn.x + W * i / 20
            hit = bvh.ray_cast(Vector((x, mx.y + 1, z)), Vector((0, -1, 0)))
            row.append([round(x, 3), round(hit[0].y, 3) if hit[0] else None])
        xs['z=%.3f' % z] = row
    rep['x_profile'] = xs
    # front profile: ray from +Z far toward -Z at x=0 (and from -Z toward +Z) for y slices
    fr, bk = [], []
    for i in range(25):
        y = mn.y + H * i / 24
        h1 = bvh.ray_cast(Vector((0, y, mx.z + 1)), Vector((0, 0, -1)))
        h2 = bvh.ray_cast(Vector((0, y, mn.z - 1)), Vector((0, 0, 1)))
        fr.append([round(y, 3), round(h1[0].z, 3) if h1[0] else None])
        bk.append([round(y, 3), round(h2[0].z, 3) if h2[0] else None])
    rep['front_profile_+z'] = fr
    rep['back_profile_-z'] = bk
    return rep


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    out = argv[0] if argv else os.path.join(ROOT, 'art_src', 'scripts', 'vehicles_kit', '_measure.json')
    res = {}
    for stem, rel in BODIES.items():
        res[stem] = measure(stem, rel)
        r = res[stem]
        print('[measure]', stem, 'min', r['body_min'], 'max', r['body_max'],
              {k: (v['center'], v['radius']) for k, v in r['wheels'].items()})
    with open(out, 'w') as f:
        json.dump(res, f, indent=1)
    print('[measure] wrote', out)


if __name__ == '__main__':
    main()
