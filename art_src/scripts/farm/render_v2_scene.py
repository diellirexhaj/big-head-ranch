"""v2 hero vignette: animals + props + crops together (re-imports the exported GLBs).
Usage: blender --background --factory-startup --python render_v2_scene.py
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R


def group(objs, loc, yaw=0.0, scale=1.0):
    e = bpy.data.objects.new('grp', None)
    bpy.context.scene.collection.objects.link(e)
    for o in objs:
        if o.parent is None:
            o.parent = e
    e.location = (loc[0], loc[1], loc[2] if len(loc) > 2 else 0.0)
    e.rotation_euler = (0, 0, math.radians(yaw))
    e.scale = (scale, scale, scale)
    return objs


def prop(name, loc, yaw=0.0, scale=1.0, folder='props'):
    p = os.path.join(F.OUT[folder], name + '.glb')
    if not os.path.exists(p):
        return []
    return group(R.imp(p), loc, yaw, scale)


def animal(name, loc, yaw=0.0):
    return group(R.animal_group(name), loc, yaw)


def scene():
    o = []
    # back row
    o += prop('chicken_coop', (-4.2, 3.4), 18, 1.2)
    o += prop('ranch_stand', (-0.6, 3.8), 0, 1.3)
    o += prop('lamp_post_cartoon', (2.6, 3.2), -10)
    o += prop('xmas_tree_3', (4.4, 4.2), 0, 1.4, 'crops')
    o += prop('xmas_tree_2', (-6.6, 4.4), 0, 1.4, 'crops')
    o += prop('xmas_tree_1', (5.6, 3.4), 30, 1.4, 'crops')
    o += prop('bench_cartoon', (5.8, 1.6), -25)
    o += prop('fence_wood', (-6.4, 1.6), 75)
    o += prop('hay_bale', (-5.0, 0.6), 20, 1.2)
    o += prop('feed_trough_full', (-2.6, 1.9), 8)
    o += prop('water_trough', (0.6, 2.2), -6)
    # animals
    o += animal('cow', (-1.0, 0.6), 22)
    o += animal('goat', (1.2, 0.5), -18)
    o += animal('pig', (2.6, -0.2), -30)
    o += animal('turkey', (-3.3, -0.4), 12)
    o += animal('chicken', (-2.1, -1.1), -20)
    o += animal('chicken', (-1.6, -1.6), 30)
    # christmas bits
    o += prop('snowman_cartoon', (4.3, 0.2), -20)
    o += prop('gift_pile', (5.5, -0.9), -15)
    o += prop('mailbox_cartoon', (6.8, -0.2), -30)
    # garden plots
    for i, c in enumerate(['carrot_3', 'cabbage_3', 'potato_3', 'wheat_3']):
        x, y = 0.4 + i * 1.15, -2.2
        o += prop('soil_plot', (x, y), 0, 1.0, 'crops')
        o += prop(c, (x, y), i * 40, 1.0, 'crops')
    meshes = [x for x in o if x.type == 'MESH']
    R.setup(meshes, os.path.join(F.RENDER_DIR, 'v2_scene.png'), res=(1920, 1080), elev=30, yaw=-18)


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene()
