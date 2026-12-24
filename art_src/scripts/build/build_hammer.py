"""Big Head Ranch - the builder's hammer (hand-held tool for the building sites).
Run (from the project root):
  blender --background --factory-startup --python art_src/scripts/build/build_hammer.py
Same conventions as the other hand items (art_src/scripts/items): Blender Z up, FRONT = +Y (exports to
Godot -Z forward), origin = the point the fist grips, handle along +Z, striking face to the front.
Made by script, no AI art. Writes assets/models/items/hammer.glb and adds it to items.json.
"""
import bpy, sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'items'))
import itemlib as I
from itemlib import F, P, sphere, cyl_between


def hammer():
    o = []
    # hickory handle, a little waisted, with a dark butt
    o += P.ctube([(0, 0, -0.115), (0, -0.004, 0.02), (0, 0.003, 0.15), (0, 0, 0.255)],
                 [0.020, 0.016, 0.016, 0.019], 'wood', sides=10, n=3)
    o.append(sphere((0, 0, -0.122), (0.023, 0.025, 0.017), 'darkwood', 10, 6))
    # chunky cartoon head: body, round striking face to the front, split claw to the back
    o.append(P.soft_box((0, 0.018, 0.252), (0.058, 0.12, 0.066), 'darkmetal', r=0.015, seg=2))
    o.append(cyl_between((0, 0.07, 0.252), (0, 0.108, 0.252), 0.037, 'metal', 12))
    for sx in (-1, 1):
        o += P.ctube([(sx * 0.013, -0.035, 0.258), (sx * 0.015, -0.075, 0.266), (sx * 0.019, -0.108, 0.246)],
                     [0.015, 0.012, 0.007], 'darkmetal', sides=6, n=2)
    o.append(sphere((0, 0, 0.29), (0.02, 0.027, 0.011), 'darkwood', 8, 5))
    return o, (0, 0, 0)


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    parts, gp = hammer()
    I.finish(parts, 'hammer', 'tool', gp,
             'Fist round the handle 1/3 up from the butt; head on top, striking face to -Z', 'one_hand_up')
    I.write_json()
