"""Closer detail renders of props (re-imports the GLBs).
Usage: blender --background --python render_props_detail.py
"""
import bpy, sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R

SETS = {
    'props_detail_big': [['chicken_coop', 'ranch_stand']],
    'props_detail_small': [['fence_post', 'fence_wood', 'sign_post', 'mailbox']],
    'props_detail_mid': [['hay_bale', 'feed_trough', 'feed_trough_full', 'water_trough']],
}

for out, rows in SETS.items():
    for yaw in (-28, 25):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        rr = []
        for rn in rows:
            row = []
            for n in rn:
                p = os.path.join(F.OUT['props'], n + '.glb')
                if os.path.exists(p):
                    row.append((n, R.imp(p)))
            rr.append(row)
        objs = R.layout(rr, gap=0.5, row_gap=0.9, lbl=0.08)
        R.setup(objs, os.path.join(F.RENDER_DIR, '%s_%s.png' % (out, 'L' if yaw < 0 else 'R')),
                res=(1600, 1000), elev=22, yaw=yaw)
