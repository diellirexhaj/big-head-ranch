"""Turntable sheets for the new species (re-imports the exported GLBs + sockets = what Godot assembles).
Usage: blender --background --factory-startup --python render_new_animals.py -- sheep [duck rabbit]
       ... -- mammals birds   (family sheets: every parent with its baby, babies_<row>.png)
One PNG per animal in art_src/renders/farm/new_<animal>.png: 3/4 front, side, front, back, then the
animal next to a pig and a goat for scale (and without its optional coat if it has one).
"""
import bpy, sys, os, json, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import farmlib as F
import render_sheets as R


def group(name, coat=True, yaw=0.0):
    objs = R.animal_group(name)
    s = json.load(open(os.path.join(R.ANIM, name + '_sockets.json')))
    for key in ('coat',):
        p = os.path.join(R.ANIM, '%s_%s.glb' % (name, key))
        if coat and key in s and os.path.exists(p):
            c = R.imp(p)
            for o in c:
                o.location = R.g2b(s[key])
            objs += c
    e = bpy.data.objects.new('g_' + name, None)
    bpy.context.scene.collection.objects.link(e)
    for o in objs:
        o.parent = e
    e.rotation_euler = (0, 0, math.radians(yaw))
    return e, objs


def sheet(name):
    s = json.load(open(os.path.join(R.ANIM, name + '_sockets.json')))
    views = [(name, True, 0), (name, True, -60), (name, True, 30), (name, True, 210)]
    if 'coat' in s:
        views.append((name, False, 0))
    views += [('pig', True, 0), ('goat', True, 0)]
    x = 0.0
    allobjs = []
    for n, coat, yaw in views:
        e, objs = group(n, coat, yaw)
        bpy.context.view_layer.update()
        mn, mx = R.world_bbox(objs)
        e.location = Vector((x - mn.x, 0, 0))
        x += (mx.x - mn.x) + 0.35
        allobjs += objs
    bpy.context.view_layer.update()
    R.setup(allobjs, os.path.join(F.RENDER_DIR, 'new_%s.png' % name), res=(2200, 620), elev=12, yaw=-30)


FAMILY = {'mammals': ['cow', 'pig', 'goat', 'sheep'], 'birds': ['chicken', 'duck', 'turkey']}


def family(row):
    """Every parent with its baby beside it: art_src/renders/farm/babies_<row>.png."""
    x = 0.0
    allobjs = []
    for kind in FAMILY[row]:
        for n, yaw, gap in ((kind, 24, 0.10), (kind + '_baby', 24, 0.42)):
            e, objs = group(n, True, yaw)
            bpy.context.view_layer.update()
            mn, mx = R.world_bbox(objs)
            e.location = Vector((x - mn.x, 0.25 if n.endswith('_baby') else 0.0, 0))
            x += (mx.x - mn.x) + gap * (1.0 if row == 'mammals' else 0.6)
            allobjs += objs
    bpy.context.view_layer.update()
    R.setup(allobjs, os.path.join(F.RENDER_DIR, 'babies_%s.png' % row), res=(2200, 640), elev=12, yaw=-24)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['sheep']
    for n in argv:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if n in FAMILY:
            family(n)
        else:
            sheet(n)
