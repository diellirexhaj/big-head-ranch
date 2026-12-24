"""Close-up review renders for crops (small plants on soil plots) and xmas trees.
Run: blender --background --python render_crops_detail.py
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R

CROP = F.OUT['crops']


def plots():
    rows = []
    for c in ['carrot', 'potato', 'cabbage', 'wheat']:
        row = []
        for i in range(4):
            soil = R.imp(os.path.join(CROP, 'soil_plot.glb'))
            plant = R.imp(os.path.join(CROP, '%s_%d.glb' % (c, i)))
            for o in plant:
                o.location.z += 0.08  # sits on the center ridge
            row.append(('%s_%d' % (c, i), soil + plant))
        rows.append(row)
    objs = R.layout(rows, gap=0.15, row_gap=0.35, lbl=0.07)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'crops_detail.png'), res=(1800, 1500), elev=38)


def trees():
    row = []
    for i in range(4):
        row.append(('xmas_tree_%d' % i, R.imp(os.path.join(CROP, 'xmas_tree_%d.glb' % i))))
    cut = R.imp(os.path.join(CROP, 'xmas_tree_cut.glb'))
    for o in cut:
        o.rotation_mode = "XYZ"
        o.rotation_euler = (0, 0, math.radians(-60))
        o.location.z = 0.38
    row.append(('xmas_tree_cut', cut))
    objs = R.layout([row], gap=0.3, lbl=0.1)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'crops_trees.png'), res=(1800, 1000), elev=18)


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    plots()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    trees()
