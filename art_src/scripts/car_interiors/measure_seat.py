"""Big Head Ranch - carint: where a straddle seat really is (snowmobile). Prints, in GAME vehicle space, the bounds of
the body's faces per material, and the top of the body along the car's middle line (the seat profile).
blender -b --factory-startup -P measure_seat.py -- frosty"""
import bpy, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bodies as B
from mathutils import Vector
from mathutils.bvhtree import BVHTree

vt = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'frosty'
B.reset()
root, meshes = B.load_body(vt)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
verts, tris = [], []
per = {}
for o in meshes:
    me = o.evaluated_get(dg).to_mesh()
    mw = o.matrix_world
    base = len(verts)
    for v in me.vertices:
        verts.append(mw @ v.co)
    for p in me.polygons:
        tris.append([base + i for i in p.vertices])
        mat = o.material_slots[p.material_index].name if o.material_slots else '-'
        for i in p.vertices:
            w = mw @ me.vertices[i].co
            b = per.setdefault(mat, [Vector((9, 9, 9)), Vector((-9, -9, -9))])
            for k in range(3):
                b[0][k] = min(b[0][k], w[k])
                b[1][k] = max(b[1][k], w[k])
for mat, (lo, hi) in sorted(per.items()):
    print('[seat] %-14s game x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f' % (mat, lo.x, hi.x, lo.z, hi.z, -hi.y, -lo.y))
bvh = BVHTree.FromPolygons(verts, tris)
for gz10 in range(-14, 16):
    gz = gz10 / 10.0
    row = []
    for gx in (0.0, 0.2, 0.3):
        h = bvh.ray_cast(Vector((gx, -gz, 3.0)), Vector((0, 0, -1)), 6.0)
        row.append('%.2f' % h[0].z if h[0] is not None else ' -  ')
    print('[seat] z %+.1f  top at x=0/0.2/0.3: %s' % (gz, ' '.join(row)))
