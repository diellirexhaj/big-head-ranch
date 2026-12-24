# Eggs: a hen's egg (warm cream), a brown hen's egg and a duck egg (pale blue-green), real size (hen 57 mm long,
# duck 64 mm), low-poly but even (no lumps). Origin at the bottom, lying on its side, long axis along X.
#   blender -b --factory-startup -P art_src/scripts/props/egg.py
# Writes assets/models/full/art/egg.glb, egg_brown.glb, egg_duck.glb (the icons use them: icons.json).
import bpy, bmesh, math, os, sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art_src", "scripts", "animals"))
import quadlib as Q

EGGS = {"egg": ("#fcd9a2", 0.057, 0.043), "egg_brown": ("#c98a55", 0.058, 0.044), "egg_duck": ("#d6ece2", 0.064, 0.046)}


def egg(name, col, L, D):
    """An egg profile: blunt end wider, pointed end narrower (a classic oval), 14 sides, 9 rings."""
    bm = bmesh.new()
    rings = []
    n_r, n_s = 10, 14
    for i in range(1, n_r):
        t = i / n_r                                   # 0 = pointed end, 1 = blunt end
        x = (t - 0.5) * L
        u = 2.0 * t - 1.0
        r = 0.5 * D * math.sqrt(max(0.0, 1.0 - u * u)) * (1.0 + 0.10 * u)   # round ends, the blunt one fuller
        rings.append([bm.verts.new((x, r * math.cos(math.tau * k / n_s), r * math.sin(math.tau * k / n_s) + D * 0.5)) for k in range(n_s)])
    tip = bm.verts.new((-0.5 * L, 0.0, D * 0.5))
    butt = bm.verts.new((0.5 * L, 0.0, D * 0.5))
    for k in range(n_s):
        bm.faces.new([tip, rings[0][(k + 1) % n_s], rings[0][k]])
        bm.faces.new([butt, rings[-1][k], rings[-1][(k + 1) % n_s]])
    for i in range(len(rings) - 1):
        for k in range(n_s):
            bm.faces.new([rings[i][k], rings[i][(k + 1) % n_s], rings[i + 1][(k + 1) % n_s], rings[i + 1][k]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    for nd in m.node_tree.nodes:
        if nd.type == "BSDF_PRINCIPLED":
            nd.inputs["Base Color"].default_value = Q.lin(col)
            nd.inputs["Roughness"].default_value = 0.8
    m.diffuse_color = Q.lin(col)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True                           # an egg is smooth: the one round thing on the farm
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


bpy.ops.wm.read_factory_settings(use_empty=True)
for name, (col, L, D) in EGGS.items():
    ob = egg(name, col, L, D)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    out = os.path.join(ROOT, "assets", "models", "full", "art", name + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True)
    print("[egg] wrote", out, sum(len(p.vertices) - 2 for p in ob.data.polygons), "tris")
