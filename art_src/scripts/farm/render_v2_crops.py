"""v2 crop contact sheets (re-imports the exported GLBs).
Usage: blender --background --factory-startup --python render_v2_crops.py -- [sheet ...]
sheets: full trees veg insoil
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R

CROP = F.OUT['crops']


def imp(stem, scale=1.0):
    objs = R.imp(os.path.join(CROP, stem + '.glb'))
    for o in objs:
        o.scale = (scale, scale, scale)
    return objs


def rows_for(crops, with_cut=False):
    rows = []
    for c in crops:
        row = [('%s_%d' % (c, i), imp('%s_%d' % (c, i))) for i in range(4)]
        if c == 'xmas_tree' and with_cut:
            row.append(('xmas_tree_cut', imp('xmas_tree_cut')))
        rows.append(row)
    return rows


def sheet_full():
    rows = [[('soil_plot', imp('soil_plot')), ('soil_plot_wet', imp('soil_plot_wet'))]]
    rows += rows_for(['wheat', 'carrot', 'potato', 'cabbage', 'xmas_tree'], with_cut=True)
    objs = R.layout(rows, gap=0.25, row_gap=0.35, lbl=0.07)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_crops.png'), res=(1800, 1400), elev=22)


def sheet_trees():
    rows = rows_for(['xmas_tree'], with_cut=True)
    objs = R.layout(rows, gap=0.3, lbl=0.08)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_crops_trees.png'), res=(1800, 1000), elev=14, yaw=-22)


def sheet_veg():
    rows = rows_for(['wheat', 'cabbage', 'potato', 'carrot'])
    objs = R.layout(rows, gap=0.18, row_gap=0.22, lbl=0.045)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_crops_veg.png'), res=(1800, 1400), elev=26, yaw=-24)


def sheet_insoil():
    """Game placement check: soil x2.2, crops x1.4 (trees x1.6), stage 0 and 3."""
    rows = []
    for c in ['carrot', 'potato', 'cabbage', 'wheat', 'xmas_tree']:
        row = []
        for st in (0, 1, 3):
            objs = imp('soil_plot%s' % ('_wet' if st == 1 else ''), 2.2)
            objs += imp('%s_%d' % (c, st), 1.6 if c == 'xmas_tree' else 1.4)
            row.append(('%s_%d' % (c, st), objs))
        rows.append(row)
    objs = R.layout(rows, gap=0.3, row_gap=0.4, lbl=0.12)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_crops_insoil.png'), res=(1800, 1400), elev=30)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['full', 'trees', 'veg']
    for s in argv:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        globals()['sheet_' + s]()
