# Prints what is inside a GLB: meshes (tris, materials, flat or smooth), bones, actions.
# blender -b --factory-startup -P inspect_glb.py -- <file.glb>
import bpy, sys
path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for o in bpy.data.objects:
    if o.type == "MESH":
        m = o.data
        tris = sum(len(p.vertices) - 2 for p in m.polygons)
        smooth = sum(1 for p in m.polygons if p.use_smooth)
        zs = [(o.matrix_world @ v.co) for v in m.vertices]
        mn = [min(c[i] for c in zs) for i in range(3)]
        mx = [max(c[i] for c in zs) for i in range(3)]
        print("MESH", o.name, "tris", tris, "verts", len(m.vertices), "smooth_faces", smooth, "of", len(m.polygons))
        print("  bounds", [round(a, 3) for a in mn], [round(a, 3) for a in mx])
        for mat in m.materials:
            col = None
            if mat and mat.node_tree:
                for n in mat.node_tree.nodes:
                    if n.type == "BSDF_PRINCIPLED":
                        col = [round(c, 3) for c in n.inputs["Base Color"].default_value]
                        linked = n.inputs["Base Color"].is_linked
            print("  MAT", mat.name if mat else None, col, "tex" if linked else "")
        print("  vgroups", len(o.vertex_groups), "color attrs", [a.name for a in m.color_attributes])
    elif o.type == "ARMATURE":
        print("ARMATURE", o.name, "scale", tuple(round(s, 3) for s in o.scale), "bones", len(o.data.bones))
        for b in o.data.bones:
            h = o.matrix_world @ b.head_local
            t = o.matrix_world @ b.tail_local
            print("  BONE", b.name, "parent", b.parent.name if b.parent else None, "head", [round(c, 3) for c in h], "tail", [round(c, 3) for c in t])
for a in bpy.data.actions:
    print("ACTION", a.name, "frames", tuple(round(f, 1) for f in a.frame_range))
print("FPS", bpy.context.scene.render.fps)
