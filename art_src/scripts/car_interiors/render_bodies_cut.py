"""Cut-open pictures of the bare bodies (side cut through the driver's seat, top cut at chest height).

Usage: blender -b --factory-startup -P render_bodies_cut.py [-- type ...]
Pictures: art_src/renders/car_interiors/body_<type>_side.png / _top.png, with a 0.1 m marker at each seat.
"""
import bpy, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bodies as B
import render_util as R
from mathutils import Vector


def marker(p, size=0.05, col=(1, 0, 0, 1)):
    bpy.ops.mesh.primitive_cube_add(size=size * 2, location=p)
    o = bpy.context.active_object
    m = bpy.data.materials.new('mk')
    m.diffuse_color = col
    o.data.materials.append(m)
    return o


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    for t in (argv or list(B.BODIES.keys())):
        B.reset()
        R.setup((1300, 700))
        B.load_body(t)
        seats = [B.game_to_b(s) for s in B.BODIES[t][2]]
        for s in seats:
            marker(s)
        # 10 cm grid ticks along the floor line
        sx = seats[0].x
        cut = sx + 0.02 if sx < -0.05 else 0.0
        R.ortho(os.path.join(B.RENDER_DIR, 'body_%s_side.png' % t), (-6, 0.0, 1.2), (0, 0.0, 1.2), 5.6, clip_start=6 + cut, clip_end=6 + 1.3)
        R.ortho(os.path.join(B.RENDER_DIR, 'body_%s_top.png' % t), (0, 0.0, 8), (0, 0.0, 0), 5.6, clip_start=8 - (seats[0].z + 0.45), clip_end=8, up=(1, 0, 0))
        print('[cut]', t)


main()
