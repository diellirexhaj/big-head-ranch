# Stand-in story props for the story seat (Blender 5.2, headless):
#   blender -b -P art_src/scripts/story/make_story_props.py
# Writes assets/models/full/story/tin_box.glb and letter.glb. Simple, correctly sized shapes; the art
# package replaces the files at the same paths. Origin: centre of the bottom face. Front: +Z in Godot.
import bpy, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "full", "story")
os.makedirs(OUT, exist_ok=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
        bsdf.inputs["Roughness"].default_value = 0.8
    return m


def box(name, size, loc, material, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        bpy.ops.object.modifier_apply(modifier="bevel")
    o.data.materials.append(material)
    return o


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_flat()
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True)
    print("wrote", path)


# --- the tin box under stall three: 0.34 x 0.22 x 0.15 m, an old biscuit tin with a lid and a paper label
reset()
tin = mat("tin", (0.42, 0.50, 0.47))
lid = mat("tin_lid", (0.55, 0.26, 0.20))
label = mat("paper", (0.93, 0.88, 0.74))
box("body", (0.34, 0.22, 0.11), (0, 0, 0.055), tin, 0.012)
box("lid", (0.35, 0.23, 0.04), (0, 0, 0.13), lid, 0.012)
box("label", (0.16, 0.004, 0.06), (0, -0.112, 0.06), label)
export("tin_box")

# --- the late letter: an envelope 0.23 x 0.115 m, standing a little tilted (it sticks out of the mailbox)
reset()
paper = mat("paper", (0.95, 0.91, 0.80))
stamp = mat("stamp", (0.70, 0.22, 0.18))
flap = mat("paper_shade", (0.86, 0.80, 0.66))
box("envelope", (0.23, 0.012, 0.115), (0, 0, 0.0575), paper)
box("flap", (0.21, 0.004, 0.05), (0, -0.008, 0.085), flap)
box("stamp", (0.035, 0.004, 0.04), (0.08, -0.008, 0.035), stamp)
export("letter")
