# Grandpa's rusty pickup: rust patches and a dented, faded look laid onto the Bramble Ranchhand Pickup
# (assets/models/kenney/car-kit/truck.glb, CC0 Kenney) as an OVERLAY model in the truck's own frame:
# small patch shapes are pushed onto the body surface (shrinkwrap) a few millimetres proud, so the game can add
# them as a child of the truck's model when it is Grandpa's truck. Blender 5.2:
#   blender -b -P art_src/scripts/props/pickup_rust.py -- [--pics]
# Out: assets/models/full/art/pickup_rust_overlay.glb (+ the proof frames of truck + overlay).
import math, os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import proplib as P
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TRUCK = os.path.join(P.ROOT, "assets", "models", "kenney", "car-kit", "truck.glb")


def main():
    P.reset()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=TRUCK)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.context.view_layer.update()
    # one BVH over the body (not the wheels)
    body = [o for o in meshes if not o.name.lower().startswith("wheel")]
    verts, polys = [], []
    for o in body:
        mw = o.matrix_world
        base = len(verts)
        verts += [mw @ v.co for v in o.data.vertices]
        polys += [[base + i for i in p.vertices] for p in o.data.polygons]
    bvh = BVHTree.FromPolygons(verts, polys)
    lo = Vector((min(v.x for v in verts), min(v.y for v in verts), min(v.z for v in verts)))
    hi = Vector((max(v.x for v in verts), max(v.y for v in verts), max(v.z for v in verts)))
    print("[rust] truck body bounds", tuple(round(c, 3) for c in lo), tuple(round(c, 3) for c in hi))
    m = P.Model("pickup_rust_overlay")
    rnd = random.Random(7)
    size = hi - lo
    # aim points as fractions of the body box (x across, y along, z up) and the direction we look from
    aims = []
    for s in (-1, 1):
        for (fy, fz, r) in ((0.18, 0.28, 0.10), (0.3, 0.22, 0.07), (0.62, 0.25, 0.09), (0.86, 0.3, 0.08), (0.75, 0.2, 0.06),
                            (0.45, 0.24, 0.05), (0.1, 0.38, 0.05)):
            aims.append((Vector((s, 0, 0)), Vector((lo.x + size.x * (0.5 + 0.5 * s) + s * 0.5, lo.y + size.y * fy, lo.z + size.z * fz)), r))
    for (fx, fy, r) in ((0.3, 0.12, 0.09), (0.7, 0.2, 0.06), (0.5, 0.05, 0.05), (0.35, 0.75, 0.08), (0.65, 0.9, 0.07), (0.5, 0.45, 0.06)):
        aims.append((Vector((0, 0, 1)), Vector((lo.x + size.x * fx, lo.y + size.y * fy, hi.z + 0.5)), r))
    n_ok = 0
    for (d, start, r) in aims:
        hit = bvh.ray_cast(start, -d, 3.0)
        if hit[0] is None:
            continue
        p, nrm = hit[0], hit[1].normalized()
        # a ragged patch: a ring of points round the hit, each pushed back onto the surface
        t1 = nrm.cross(Vector((0, 0, 1)) if abs(nrm.z) < 0.9 else Vector((1, 0, 0))).normalized()
        t2 = nrm.cross(t1).normalized()
        k = 9
        ring = []
        for i in range(k):
            a = 2 * math.pi * i / k
            rr = r * 1.5 * rnd.uniform(0.6, 1.25)
            q = p + (t1 * math.cos(a) + t2 * math.sin(a)) * rr
            h2 = bvh.ray_cast(q + nrm * 0.2, -nrm, 0.5)
            q = (h2[0] if h2[0] is not None else q) + nrm * 0.006
            ring.append(q)
        c = p + nrm * 0.007
        col = "rust" if rnd.random() < 0.7 else "tin_rust"
        m.poly([c] + ring, col, faces=[(0, i + 1, (i + 1) % k + 1) for i in range(k)])
        n_ok += 1
    print("[rust] patches placed:", n_ok, "of", len(aims))
    m.save()
    if "--pics" in P.args():
        cam = P.studio()
        bpy.context.scene.display.shading.color_type = "TEXTURE"
        coll, _mm = P.REG["pickup_rust_overlay"]
        coll.hide_render = False
        c = (lo + hi) * 0.5
        rad = (hi - lo).length * 0.5
        fr = os.path.join(P.SHOTS, "pickup_rust_frames")
        os.makedirs(fr, exist_ok=True)
        for (vn, d) in (("front34", (0.9, -1.0, 0.5)), ("back34", (-0.9, 1.0, 0.5)), ("side", (1, 0.0, 0.2)), ("other_side", (-1, 0.0, 0.2))):
            P._shoot(cam, os.path.join(fr, vn + ".png"), c, d, rad / math.sin(math.atan(18.0 * 440 / 560 / 50.0)) * 1.05, (560, 440))


main()
