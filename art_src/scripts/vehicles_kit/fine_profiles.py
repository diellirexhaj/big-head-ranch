"""Fine centre-line profiles (native glTF axes) used to hand-pick attach points.
Usage: blender -b --factory-startup -P fine_profiles.py -- <out.txt>
"""
import bpy, sys, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from measure_bodies import BODIES, ROOT, import_body, mesh_tris_g, skip, bounds, WHEELS  # noqa


def body_bvh(stem):
    objs = import_body(os.path.join(ROOT, BODIES[stem]))
    V, T = [], []
    for o in objs:
        if o.type != 'MESH' or skip(o):
            continue
        n = o.name.split('.')[0]
        if n in WHEELS or (o.parent and o.parent.name.split('.')[0] in WHEELS):
            continue
        v, t = mesh_tris_g(o)
        off = len(V)
        V += v
        T += [(a + off, b + off, c + off) for a, b, c in t]
    return BVHTree.FromPolygons(V, T), bounds(V)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:]
    lines = []
    for stem in BODIES:
        bvh, (mn, mx) = body_bvh(stem)
        lines.append('== %s min %s max %s' % (stem, tuple(round(c, 3) for c in mn), tuple(round(c, 3) for c in mx)))
        for x in (0.0, 0.3):
            row = []
            z = mn.z
            while z <= mx.z + 1e-6:
                h = bvh.ray_cast(Vector((x, mx.y + 1, z)), Vector((0, -1, 0)))
                row.append('%.2f:%s' % (z, '%.3f' % h[0].y if h[0] else '-'))
                z += 0.04
            lines.append(' top x=%.1f  %s' % (x, ' '.join(row)))
        for x in (0.0, 0.35):
            row = []
            y = mn.y
            while y <= mx.y + 1e-6:
                h = bvh.ray_cast(Vector((x, y, mx.z + 1)), Vector((0, 0, -1)))
                row.append('%.2f:%s' % (y, '%.3f' % h[0].z if h[0] else '-'))
                y += 0.04
            lines.append(' front x=%.2f %s' % (x, ' '.join(row)))
        row = []
        y = mn.y
        while y <= mx.y + 1e-6:
            h = bvh.ray_cast(Vector((0, y, mn.z - 1)), Vector((0, 0, 1)))
            row.append('%.2f:%s' % (y, '%.3f' % h[0].z if h[0] else '-'))
            y += 0.04
        lines.append(' back  x=0    %s' % ' '.join(row))
        # side: ray from +X toward -X at y levels near roof, along z -> roof half width
        for y in (mx.y - 0.05, mx.y - 0.12):
            row = []
            z = mn.z
            while z <= mx.z + 1e-6:
                h = bvh.ray_cast(Vector((mx.x + 1, y, z)), Vector((-1, 0, 0)))
                row.append('%.2f:%s' % (z, '%.3f' % h[0].x if h[0] else '-'))
                z += 0.08
            lines.append(' side y=%.2f %s' % (y, ' '.join(row)))
    open(argv[0], 'w').write('\n'.join(lines))


main()
