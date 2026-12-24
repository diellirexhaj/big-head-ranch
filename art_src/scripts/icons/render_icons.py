# Icon pipeline, step 1 of 2 (Blender 5.2): renders each item's OWN 3D model to a clear picture.
#   blender -b --factory-startup -P art_src/scripts/icons/render_icons.py -- [id ...]
# Reads art_src/scripts/icons/icons.json, writes shots/full/icon_raw/<id>.png (512 px, see-through).
# Step 2 (tools/art_icons.py) inks the outline, sizes them and writes assets/ui/icons/items/<id>.png.
# One command for both: tools/make_icons.sh
import bpy, json, math, os, sys
from mathutils import Vector, Matrix

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
RAW = os.path.join(ROOT, "shots", "full", "icon_raw")
SIZE = 512
# direction from the model to the camera, lean of the picture (degrees)
VIEWS = {"item": ((0.78, -1.0, 0.82), 0.0), "tool": ((1.0, -0.42, 0.22), -38.0),
         "fish": ((0.12, -1.0, 0.10), 72.0), "animal": ((1.0, -0.62, 0.22), 0.0),
         "vehicle": ((1.0, -0.85, 0.5), 0.0), "gun": ((1.0, 0.16, 0.22), 0.0)}


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_shadows = False
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.cavity_ridge_factor = 1.0
    sh.cavity_valley_factor = 1.3
    sh.curvature_ridge_factor = 0.8
    sh.curvature_valley_factor = 1.2
    sh.show_specular_highlight = False
    sh.show_object_outline = False
    sc.display.render_aa = "16"
    sc.render.film_transparent = True
    sc.render.resolution_x = SIZE
    sc.render.resolution_y = SIZE
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def render_one(cam, key, row):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, row["model"]))
    new = [o for o in bpy.data.objects if o not in before]
    pts = []
    bpy.context.view_layer.update()
    for o in new:
        if o.type != "MESH":
            continue
        if o.name.startswith("Icosphere") or "colonly" in o.name.lower():   # art3: collision-only nodes are not drawn
            o.hide_render = True
            continue
        for m in o.data.materials:
            if m and m.node_tree:
                for nd in m.node_tree.nodes:
                    if nd.type == "BSDF_PRINCIPLED" and not nd.inputs["Base Color"].is_linked:
                        m.diffuse_color = nd.inputs["Base Color"].default_value[:]
        pts += [o.matrix_world @ v.co for v in o.data.vertices]
    d, lean = VIEWS[row.get("view", "item")]
    if "dir" in row:
        d = tuple(row["dir"])
    lean = math.radians(row.get("lean", lean))
    d = Vector(d).normalized()
    if "yaw" in row:
        d = Matrix.Rotation(math.radians(row["yaw"]), 3, "Z") @ d
    c = sum(pts, Vector((0.0, 0.0, 0.0))) / max(len(pts), 1)
    cam.location = c + d * 50.0
    q = (c - cam.location).to_track_quat("-Z", "Y")
    cam.rotation_euler = (q.to_matrix() @ Matrix.Rotation(lean, 3, "Z")).to_euler()
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    xs = [(inv @ p).x for p in pts]
    ys = [(inv @ p).y for p in pts]
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    cx, cy = (max(xs) + min(xs)) * 0.5, (max(ys) + min(ys)) * 0.5
    fx, fy = row.get("focus", (0.5, 0.5))          # where in the model's box the picture is centred (0..1)
    cx, cy = min(xs) + w * fx, min(ys) + h * fy
    cam.location = cam.matrix_world @ Vector((cx, cy, 0.0))
    cam.data.ortho_scale = max(w, h) * 1.24 / row.get("zoom", 1.0)
    bpy.context.scene.render.filepath = os.path.join(RAW, key + ".png")
    bpy.ops.render.render(write_still=True)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.armatures, bpy.data.actions, bpy.data.images):
        for b in list(coll):
            if b.users == 0:
                coll.remove(b)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons.json"), encoding="utf-8") as f:
        rows = json.load(f)["icons"]
    os.makedirs(RAW, exist_ok=True)
    cam = setup()
    n = 0
    for key, row in rows.items():
        if args and key not in args:
            continue
        if not os.path.exists(os.path.join(ROOT, row["model"])):
            print("[icons] MISSING model for", key, row["model"])
            continue
        render_one(cam, key, row)
        n += 1
    print("[icons] rendered %d raw pictures into %s" % (n, RAW))


main()
