# Horse tack: a western-style work saddle on a red blanket, with stirrups, and saddlebags (no AI, Blender 5.2 by script).
#   blender -b --factory-startup -P art_src/scripts/props/saddle.py -- [--pics]
# Writes assets/models/full/art/saddle.glb and saddlebags.glb (same origin, put both on the same spot): origin = the middle of the saddle's underside where it sits on the
# horse's back, front = +Z (the horse's head). Sized for the pack horse at its game height (1.85 m): seat 0.56 m
# long, blanket 0.66 m. In the game: a child of a BoneAttachment3D on the horse's "Torso" bone (see the
# manifest row), or placed at the top of the back. With --pics: shots/full/art_saddle.png (on the pack horse).
import bpy, bmesh, math, os, sys
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art_src", "scripts", "animals"))
import quadlib as Q

COL = {"blanket": "#8a2f28", "blanket_edge": "#d9c49a", "leather": "#6e4426", "dark": "#43281a", "metal": "#9b9a94",
       "horn": "#3a2216"}


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        c = Q.lin(COL[name])
        for nd in m.node_tree.nodes:
            if nd.type == "BSDF_PRINCIPLED":
                nd.inputs["Base Color"].default_value = c
                nd.inputs["Roughness"].default_value = 0.9
        m.diffuse_color = c
    return m


def drape(name, R, deg, half_y, lift_front, lift_back, dip, nx, ny, th, material, z0=0.0, edge=None):
    """A sheet laid over the horse's back like cloth over a barrel: an arc of radius R reaching `deg` degrees
    down each side, the front and back of its middle raised (pommel, cantle), a dip in the seat. th = thickness."""
    bm = bmesh.new()
    grid = []
    tm = math.radians(deg)
    for j in range(ny + 1):
        v = -1.0 + 2.0 * j / ny                      # -1 = front (-Y), +1 = back
        row = []
        for i in range(nx + 1):
            u = -1.0 + 2.0 * i / nx                  # across the back
            t = u * tm
            x = R * math.sin(t)
            z = z0 + R * (math.cos(t) - 1.0)
            y = v * half_y
            if abs(u) < 0.45:
                k = 1.0 - abs(u) / 0.45
                z += lift_front * max(0.0, -v - 0.55) / 0.45 * k
                z += lift_back * max(0.0, v - 0.6) / 0.4 * k
                z -= dip * (1.0 - v * v) * k
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat(material))
    if edge:
        me.materials.append(mat(edge))
    sol = ob.modifiers.new("th", "SOLIDIFY")
    sol.thickness = th
    sol.offset = 1.0
    if edge:
        sol.material_offset_rim = 1
    return ob


def box(name, c, s, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=c, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = s
    ob.data.materials.append(mat(material))
    return ob


def stirrup(name, x, z):
    """A stirrup: a flat-bottomed loop (8 sided tube bent into a D) on a leather strap."""
    bm = bmesh.new()
    pts = [(-0.060, 0.0), (-0.055, 0.050), (-0.035, 0.085), (0.0, 0.095), (0.035, 0.085), (0.055, 0.050), (0.060, 0.0)]
    rings = []
    for (py, pz) in pts:
        ring = []
        for k in range(6):
            a = math.tau * k / 6
            ring.append(bm.verts.new((x + 0.018 * math.cos(a), py, z + pz + 0.010 * math.sin(a))))
        rings.append(ring)
    for r in range(len(rings) - 1):
        for k in range(6):
            bm.faces.new([rings[r][k], rings[r][(k + 1) % 6], rings[r + 1][(k + 1) % 6], rings[r + 1][k]])
    # the tread across the bottom
    t = [bm.verts.new((x + dx, dy, z - 0.006 + dz)) for (dx, dy, dz) in
         [(-0.035, -0.06, 0), (0.035, -0.06, 0), (0.035, 0.06, 0), (-0.035, 0.06, 0),
          (-0.035, -0.06, 0.016), (0.035, -0.06, 0.016), (0.035, 0.06, 0.016), (-0.035, 0.06, 0.016)]]
    for f in ([0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]):
        bm.faces.new([t[i] for i in f])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat("metal"))
    return ob


def build():
    parts = []
    parts.append(drape("Blanket", 0.30, 64, 0.34, 0.0, 0.0, 0.0, 10, 6, 0.016, "blanket", z0=0.0, edge="blanket_edge"))
    parts.append(drape("Seat", 0.318, 72, 0.27, 0.13, 0.10, 0.025, 12, 8, 0.022, "leather", z0=0.018, edge="dark"))
    # the horn on the pommel
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.024, depth=0.07, location=(0, -0.235, 0.150))
    h = bpy.context.active_object
    h.name = "Horn"
    h.data.materials.append(mat("horn"))
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.040, depth=0.016, location=(0, -0.240, 0.190))
    cap = bpy.context.active_object
    cap.data.materials.append(mat("horn"))
    parts += [h, cap]
    for sx in (-1.0, 1.0):
        parts.append(box("Leather", (sx * 0.306, -0.03, -0.355), (0.010, 0.050, 0.34), "dark"))
        parts.append(stirrup("Stirrup", sx * 0.306, -0.555))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    for o in parts:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "Saddle"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def bags():
    """Saddlebags: two leather bags with flaps and buckles hanging behind the cantle, joined by a strap over
    the back. Same origin as the saddle."""
    parts = [drape("Strap", 0.300, 58, 0.06, 0.0, 0.0, 0.0, 8, 1, 0.012, "dark", z0=0.022)]
    for o in parts:
        o.location.y = 0.36
    for sx in (-1.0, 1.0):
        x = sx * 0.285
        parts.append(box("Bag", (x, 0.36, -0.30), (0.075, 0.22, 0.22), "leather", rot=(0, sx * 0.18, 0)))
        parts.append(box("Flap", (x + sx * 0.042, 0.36, -0.235), (0.012, 0.225, 0.11), "dark", rot=(0, sx * 0.18, 0)))
        parts.append(box("Buckle", (x + sx * 0.052, 0.36, -0.29), (0.008, 0.035, 0.03), "metal", rot=(0, sx * 0.18, 0)))
    for o in parts:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "Saddlebags"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = build()
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    out = os.path.join(ROOT, "assets", "models", "full", "art", "saddle.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("[saddle] tris %d wrote %s" % (tris, out))
    bg = bags()
    bpy.ops.object.select_all(action="DESELECT")
    bg.select_set(True)
    out2 = out.replace("saddle.glb", "saddlebags.glb")
    bpy.ops.export_scene.gltf(filepath=out2, export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("[saddle] bags tris %d wrote %s" % (sum(len(p.vertices) - 2 for p in bg.data.polygons), out2))
    if "--pics" in args:
        cam = Q.studio()
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "models", "toon", "animals", "horse.glb"))
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.type == "MESH" and o.name.startswith("Icosphere"):
                o.hide_render = True
        bpy.context.view_layer.update()
        lo, hi = 1e9, -1e9
        vs = []
        for o in new:
            if o.type == "MESH" and not o.hide_render:
                for v in o.data.vertices:
                    w = o.matrix_world @ v.co
                    vs.append(w)
                    lo, hi = min(lo, w.z), max(hi, w.z)
        s = 1.85 / (hi - lo)
        for r in [o for o in new if o.parent is None]:
            r.scale = [c * s for c in r.scale]
            r.location.z -= lo * s
        bpy.context.view_layer.update()
        # the back: the highest point over the middle of the barrel
        ys = [w.y * s for w in vs]
        ymid = (min(ys) + max(ys)) * 0.5
        top = max(((w.z - lo) * s) for w in vs if abs(w.y * s - ymid - 0.05) < 0.12 and abs(w.x) < 0.05)
        for o in new:
            if o.type == "MESH":
                for m in o.data.materials:
                    if m and m.node_tree:
                        for nd in m.node_tree.nodes:
                            if nd.type == "BSDF_PRINCIPLED":
                                m.diffuse_color = nd.inputs["Base Color"].default_value[:]
        ob.location = (0.0, ymid + 0.05, top - 0.02)
        bg.location = ob.location
        print("[saddle] horse back at y %.2f z %.2f" % (ymid, top))
        fr = os.path.join(ROOT, "shots", "full", "saddle_frames")
        os.makedirs(fr, exist_ok=True)
        open(os.path.join(fr, ".gdignore"), "w").close()
        c = (0.0, ymid, top * 0.8)
        Q.shoot(cam, os.path.join(fr, "side.png"), c, (1, 0, 0.1), 7.5, (900, 640))
        Q.shoot(cam, os.path.join(fr, "q.png"), c, (0.75, -0.6, 0.45), 7.5, (900, 640))
        Q.shoot(cam, os.path.join(fr, "close.png"), (0.0, ymid, top), (0.8, -0.5, 0.5), 3.2, (900, 640))


main()
