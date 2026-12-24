"""v2 prop contact sheets (re-imports the exported GLBs).
Usage: blender --background --factory-startup --python render_v2_props.py [-- all xmas ranch]
"""
import bpy, sys, os
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R

SHEETS = {
    'all': ([['fence_post', 'fence_wood', 'sign_post', 'mailbox', 'mailbox_cartoon', 'hay_bale',
              'feed_trough', 'feed_trough_full', 'water_trough'],
             ['chicken_coop', 'ranch_stand', 'bench_cartoon', 'snowman_cartoon', 'gift_pile', 'wreath_door',
              'lamp_post_cartoon']], 'v2_props.png', (2000, 1300), 24, -28, 0.12, 2.6),
    'xmas': ([['snowman_cartoon', 'gift_pile', 'wreath_door', 'lamp_post_cartoon', 'bench_cartoon',
               'mailbox_cartoon']], 'v2_props_xmas.png', (1800, 1100), 14, -24, 0.09, 0.9),
    'ranch': ([['fence_wood', 'sign_post', 'mailbox', 'hay_bale'],
               ['chicken_coop', 'ranch_stand', 'feed_trough_full', 'water_trough']],
              'v2_props_ranch.png', (1800, 1200), 22, -30, 0.1, 2.4),
    'close': ([['snowman_cartoon', 'wreath_door', 'mailbox_cartoon', 'gift_pile']],
              'v2_props_close.png', (1800, 900), 8, -18, 0.06, 0.9),
    'small': ([['fence_wood', 'sign_post', 'mailbox', 'hay_bale', 'feed_trough_full']],
              'v2_props_small.png', (1800, 800), 14, -26, 0.07, 0.9),
    'ranch_r': ([['chicken_coop', 'ranch_stand', 'feed_trough', 'water_trough']],
                'v2_props_ranch_back.png', (1800, 900), 20, 150, 0.1, 0.9),
}


def run(key):
    rows, out, res, elev, yaw, lbl, rg = SHEETS[key]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rr = []
    for rn in rows:
        row = []
        for n in rn:
            p = os.path.join(F.OUT['props'], n + '.glb')
            if not os.path.exists(p):
                continue
            objs = R.imp(p)
            if n == 'wreath_door':  # hangs on a wall; lift it for the sheet
                mn, mx = R.world_bbox(objs)
                R.move(objs, Vector((0, 0, -mn.z + 0.3)))
            row.append((n, objs))
        rr.append(row)
    objs = R.layout(rr, gap=0.45, row_gap=rg, lbl=lbl)
    R.setup(objs, os.path.join(F.RENDER_DIR, out), res=res, elev=elev, yaw=yaw)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['all']
    for k in argv:
        run(k)
