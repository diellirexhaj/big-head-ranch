"""Debug sheet: every body from side / front / back / 3-4 views, with optional attach-point markers.
Usage: blender -b --factory-startup -P render_bodies.py -- <out.png> [attach_points.json] [stem,stem...]
Native glTF (x, y, z) -> Blender (x, -z, y).
"""
import bpy, sys, os, json, math
from mathutils import Vector, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from measure_bodies import BODIES, ROOT  # noqa

COLS = {'roof_top': (1, 0, 0), 'front_grille': (0, 1, 0), 'front_bumper': (0, 0.4, 0),
        'rear_bumper': (0.5, 0, 0.8), 'hood_top': (1, 1, 0), 'windshield_top_l': (0, 1, 1),
        'windshield_top_r': (0, 0.5, 1), 'rear_top': (1, 0.5, 0), 'wheels': (1, 0, 1)}


def g2b(v):
    return Vector((v[0], -v[2], v[1]))


def emat(name, c):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*c, 1)
    return m


def marker(p, c, r=0.04):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=g2b(p), segments=10, ring_count=6)
    o = bpy.context.active_object
    o.data.materials.append(emat('m_%s' % str(c), c))
    o.show_in_front = True
    return o


def main():
    argv = sys.argv[sys.argv.index('--') + 1:]
    out = argv[0]
    ap = json.load(open(argv[1])) if len(argv) > 1 and argv[1] != '-' else {}
    stems = argv[2].split(',') if len(argv) > 2 else list(BODIES)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.engine = 'BLENDER_WORKBENCH'
    scn.display.shading.light = 'STUDIO'
    scn.display.shading.color_type = 'TEXTURE'
    scn.display.shading.show_object_outline = True
    views = [('side', (90, 0, 90)), ('front', (90, 0, 0)), ('back', (90, 0, 180)), ('3q', (65, 0, 35)),
             ('top', (0, 0, 0))]
    cell = 4.0
    for r, stem in enumerate(stems):
        for c, (vn, rot) in enumerate(views):
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, BODIES[stem]))
            new = [o for o in bpy.data.objects if o not in before]
            pts = ap.get(stem, {})
            for k, v in pts.items():
                if k == 'wheels':
                    for w in v:
                        new.append(marker(w[:3], COLS['wheels'], 0.05))
                elif k in COLS:
                    new.append(marker(v, COLS[k]))
            # rotate group so that the chosen view faces a single -Y-looking ortho camera from top-down
            root = bpy.data.objects.new('grp_%s_%s' % (stem, vn), None)
            scn.collection.objects.link(root)
            for o in new:
                if o.parent is None:
                    o.parent = root
            R = {'side': Euler((0, math.radians(-90), math.radians(-90)), 'XYZ'),
                 'front': Euler((math.radians(-90), 0, 0), 'XYZ'),
                 'back': Euler((math.radians(90), 0, math.radians(180)), 'XYZ'),
                 'top': Euler((0, 0, 0), 'XYZ'),
                 '3q': Euler((math.radians(-50), 0, math.radians(-40)), 'ZXY')}[vn]
            root.rotation_mode = R.order
            root.rotation_euler = R
            root.location = (c * cell, -r * cell, 0)
        # label
        cu = bpy.data.curves.new('lbl', 'FONT')
        cu.body = stem
        cu.size = 0.35
        ob = bpy.data.objects.new('lbl_' + stem, cu)
        scn.collection.objects.link(ob)
        ob.location = (-2.6, -r * cell, 0)
    bpy.context.view_layer.update()
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cam = bpy.data.objects.new('cam', cd)
    scn.collection.objects.link(cam)
    scn.camera = cam
    nrows = len(stems)
    w = len(views) * cell + 3
    h = nrows * cell
    cam.location = ((len(views) - 1) * cell / 2 - 1.3, -(nrows - 1) * cell / 2, 50)
    cd.ortho_scale = max(w, h * (len(views) * 1.0 + 0.75) / nrows)
    cd.clip_end = 200
    scn.render.resolution_x = 360 * len(views) + 270
    scn.render.resolution_y = int(scn.render.resolution_x * h / w)
    cd.ortho_scale = w
    scn.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('[bodies] wrote', out)


main()
