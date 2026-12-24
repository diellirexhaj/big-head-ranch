# The art2 seat's animals in one row at their game sizes (Blender, no game needed):
#   blender -b --factory-startup -P tools/art2_family.py      -> shots/full/art2_family_side.png, art2_family_q.png
import bpy, os, sys
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(ROOT, "art_src", "scripts", "animals"))
import quadlib as Q

ROW = [("assets/models/toon/people/farmer.glb", 1.75), ("assets/models/toon/ranch/doe.glb", 1.46), ("assets/models/toon/ranch/buck.glb", 1.91),
       ("assets/models/toon/ranch/bear.glb", 1.14 * 1.15), ("assets/models/toon/ranch/boar.glb", 0.92), ("assets/models/toon/ranch/wolf_pack.glb", 1.0),
       ("assets/models/toon/ranch/wild_dog.glb", 0.86), ("assets/models/toon/ranch/fox_pack.glb", 0.75), ("assets/models/toon/ranch/hare.glb", 0.39)]

bpy.ops.wm.read_factory_settings(use_empty=True)
cam = Q.studio()
x = 0.0
for rel, h in ROW:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, rel))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            o.hide_render = True
        if o.type == "ARMATURE" and o.animation_data:
            o.animation_data.action = None
            for tr in o.animation_data.nla_tracks:
                tr.mute = True
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in new if o.type == "MESH" and not o.hide_render for v in o.data.vertices]
    lo, hi = min(p.z for p in pts), max(p.z for p in pts)
    y0, y1 = min(p.y for p in pts), max(p.y for p in pts)
    s = h / max(hi - lo, 1e-6)
    length = (y1 - y0) * s
    for r in [o for o in new if o.parent is None]:
        r.scale = [c * s for c in r.scale]
        r.location.y += x + length * 0.5 - (y0 + y1) * 0.5 * s
        r.location.z -= lo * s
    for o in new:
        if o.type == "MESH":
            for m in o.data.materials:
                if m and m.node_tree:
                    for nd in m.node_tree.nodes:
                        if nd.type == "BSDF_PRINCIPLED":
                            m.diffuse_color = nd.inputs["Base Color"].default_value[:]
    x += length + 0.45
mid = x * 0.5 - 0.9
out = os.path.join(ROOT, "shots", "full")
Q.shoot(cam, os.path.join(out, "art2_family_side.png"), (0.0, mid, 0.75), (1, 0, 0.05), x * 2.35, (2000, 520))
Q.shoot(cam, os.path.join(out, "art2_family_q.png"), (0.0, mid, 0.6), (1, -0.42, 0.35), x * 2.45, (2000, 760))
print("[art2] family row %.1f m" % x)
