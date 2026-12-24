"""Big Head Ranch, full version, farm seat: simple stand-in models (docs/full/ART_MANIFEST.md).
Run headless:  blender -b -P art_src/scripts/full/farm/stand_ins.py
Writes assets/models/full/farm/poultry_crate.glb. The art helpers replace the file at the same path.
Blender space: Z up, the crate's long side along X; Godot gets it Y up, front = +Z.
"""
import bpy, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "full", "farm")
os.makedirs(OUT, exist_ok=True)


def mat(name, hexcol):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    r = int(hexcol[1:3], 16) / 255.0
    g = int(hexcol[3:5], 16) / 255.0
    b = int(hexcol[5:7], 16) / 255.0
    lin = [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in (r, g, b)]
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.9
    return m


def box(name, x0, y0, z0, x1, y1, z1, material, parts):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    o.scale = (x1 - x0, y1 - y0, z1 - z0)
    o.data.materials.append(material)
    parts.append(o)


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    return o


def export(obj, filename):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT, filename)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("wrote", path)


def poultry_crate():
    """0.66 x 0.40 x 0.46 m (wide, high, deep), origin in the middle: floor, corner posts, three slats a side,
    three lid boards with a carrying bar. The birds are added in the game (FarmYard.crate_model)."""
    wood = mat("wood", "#b98a5b")
    dark = mat("dark", "#7b5536")
    w, d, h = 0.66, 0.46, 0.40
    p = []
    box("floor", -w / 2, -d / 2, -h / 2, w / 2, d / 2, -h / 2 + 0.03, wood, p)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("post", sx * w / 2 - 0.02, sy * d / 2 - 0.02, -h / 2, sx * w / 2 + 0.02, sy * d / 2 + 0.02, h / 2, dark, p)
    for z in (-0.08, 0.06, 0.18):
        box("slat", -w / 2, -d / 2 - 0.01, z - 0.02, w / 2, -d / 2 + 0.01, z + 0.02, wood, p)
        box("slat", -w / 2, d / 2 - 0.01, z - 0.02, w / 2, d / 2 + 0.01, z + 0.02, wood, p)
        box("slat", -w / 2 - 0.01, -d / 2, z - 0.02, -w / 2 + 0.01, d / 2, z + 0.02, wood, p)
        box("slat", w / 2 - 0.01, -d / 2, z - 0.02, w / 2 + 0.01, d / 2, z + 0.02, wood, p)
    for x in (-0.22, 0.0, 0.22):
        box("lid", x - 0.035, -d / 2, h / 2 - 0.02, x + 0.035, d / 2, h / 2, wood, p)
    box("bar", -w / 2, -0.03, h / 2 - 0.03, w / 2, 0.03, h / 2 + 0.02, dark, p)
    export(join(p, "poultry_crate"), "poultry_crate.glb")


bpy.ops.wm.read_factory_settings(use_empty=True)
poultry_crate()
