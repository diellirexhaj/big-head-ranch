"""v2 animal contact sheets (re-imports the exported GLBs + sockets, i.e. what Godot assembles).
Usage: blender --background --factory-startup --python render_v2_animals.py -- [sheet ...]
sheets: lineup side front back
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R

NAMES = ['chicken', 'turkey', 'pig', 'goat', 'cow']


def row():
    out = []
    for n in NAMES:
        g = R.animal_group(n)
        if g:
            out.append((n, g))
    return out


def sheet_lineup():
    objs = R.layout([row()], gap=0.4, lbl=0.08)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_animals.png'), res=(1800, 1000), elev=20, yaw=-30)


def sheet_side():
    objs = R.layout([[a] for a in row()], gap=0.4, row_gap=0.35, lbl=0.08)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_animals_side.png'), res=(1800, 520), elev=3, yaw=-90)


def sheet_front():
    objs = R.layout([row()], gap=0.3, lbl=0.06)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_animals_front.png'), res=(1800, 800), elev=8, yaw=-12)


def sheet_back():
    objs = R.layout([row()], gap=0.4, lbl=0.08)
    R.setup(objs, os.path.join(F.RENDER_DIR, 'v2_animals_back.png'), res=(1800, 900), elev=22, yaw=150)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['lineup', 'side', 'front']
    for sname in argv:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        globals()['sheet_' + sname]()
