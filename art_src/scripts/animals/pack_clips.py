# Adds the clips the hunt needs to a Quaternius pack animal that already reaches the bar (CC0, kept as it is):
#   Stalk    the pack's own Walk, slower, the body low, the head low and level, the tail down; the legs bend
#            through IK onto the pack's own IK markers so the paws stay on the ground
#   Carcass  one picture: the last picture of the pack's Death (what lies there for the knife)
# The mesh, materials, bones and every pack clip go out unchanged; the file is written next to our own animals.
#   blender -b --factory-startup -P art_src/scripts/animals/pack_clips.py -- wolf [--pics]
#   -> assets/models/toon/ranch/wolf_pack.glb   (+ shots/full/wolf_pack_frames/*.png with --pics)
import bpy, sys, os, math
from mathutils import Matrix, Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))

# per animal: how low the body goes (metres), neck / head bend (radians, + = nose down), tail (+ = up),
# how many pictures the stalk loop has (the pack Walk has 24), IK chain lengths (front, hind)
SETTINGS = {
    "wolf": {"h": 1.0, "drop": 0.13, "neck": (0.30, 0.12, 0.0), "head": -0.30, "tail": -0.25, "frames": 36, "chain": (2, 2)},
    "fox": {"h": 0.75, "drop": 0.09, "neck": (0.30, 0.12, 0.0), "head": -0.30, "tail": -0.20, "frames": 36, "chain": (2, 3)},
}


def fcurves_of(act):
    out = []
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for cb in strip.channelbags:
                out += list(cb.fcurves)
    if not out and hasattr(act, "fcurves"):
        out = list(act.fcurves)
    return out


def fix_quaternion_signs(act):
    """The pack files flip the sign of a bone's turn from one picture to the next (q and -q are the same turn).
    The game blends the short way and does not care; Blender blends the numbers and spins the bone in between.
    Flip them back so every key is on the same side as the one before."""
    groups = {}
    for fc in fcurves_of(act):
        if fc.data_path.endswith("rotation_quaternion"):
            groups.setdefault(fc.data_path, [None] * 4)[fc.array_index] = fc
    n = 0
    for path, fcs in groups.items():
        if None in fcs or len({len(fc.keyframe_points) for fc in fcs}) != 1:
            continue
        prev = None
        for k in range(len(fcs[0].keyframe_points)):
            q = [fc.keyframe_points[k].co[1] for fc in fcs]
            if prev is not None and sum(a * b for a, b in zip(q, prev)) < 0.0:
                for fc in fcs:
                    kp = fc.keyframe_points[k]
                    kp.co[1] = -kp.co[1]
                    kp.handle_left[1] = -kp.handle_left[1]
                    kp.handle_right[1] = -kp.handle_right[1]
                q = [-v for v in q]
                n += 1
            prev = q
        for fc in fcs:
            fc.update()
    return n


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    name = args[0]
    S = SETTINGS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "models", "toon", "animals", name + ".glb"))
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    ad = arm.animation_data or arm.animation_data_create()
    for tr in list(ad.nla_tracks):
        tr.mute = True
    acts = {a.name: a for a in bpy.data.actions}
    for a in acts.values():
        fix_quaternion_signs(a)
    pbs = arm.pose.bones
    order = [b.name for b in arm.data.bones]          # parents come before children
    W2A = arm.matrix_world.inverted().to_3x3()
    side = (W2A @ Vector((1.0, 0.0, 0.0))).normalized()   # axis of a nod (+ = nose down for a -Y facing animal)
    sc = bpy.context.scene

    def sample_int(act, f):
        for pb in pbs:                             # bones the clip does not key stay at rest, not where we left them
            pb.matrix_basis = Matrix.Identity(4)
        ad.action = act
        sc.frame_set(int(f) + 1)                   # the same frame twice in a row is not evaluated again
        sc.frame_set(int(f))
        return {n: pbs[n].matrix_basis.copy() for n in order}

    def sample(act, f):
        """The clip at any time. Between two pictures it is blended here with the shorter turn: the pack files
        flip the sign of a turn from one picture to the next, and Blender's own blend then spins the bone."""
        f0 = int(math.floor(f))
        t = f - f0
        a = sample_int(act, f0)
        if t < 1e-4:
            return a
        b = sample_int(act, min(f0 + 1, int(act.frame_range[1])))
        out = {}
        for n in order:
            la, qa, sa = a[n].decompose()
            lb, qb, sb = b[n].decompose()
            if qa.dot(qb) < 0.0:
                qb.negate()
            out[n] = Matrix.LocRotScale(la.lerp(lb, t), qa.slerp(qb, t), sa.lerp(sb, t))
        return out

    def visual(basis):
        ad.action = None
        for n in order:
            pbs[n].matrix_basis = basis[n]
        bpy.context.view_layer.update()
        return {n: pbs[n].matrix.copy() for n in order}

    def local_from_pose(pose):
        out = {}
        for n in order:
            b = arm.data.bones[n]
            if b.parent:
                rel = b.parent.matrix_local.inverted() @ b.matrix_local
                out[n] = rel.inverted() @ pose[b.parent.name].inverted() @ pose[n]
            else:
                out[n] = b.matrix_local.inverted() @ pose[n]
        return out

    def nod(basis, pose, n, a):
        if n not in basis or abs(a) < 1e-6:
            return
        ax = (pose[n].to_3x3().inverted() @ side).normalized()
        basis[n] = basis[n] @ Matrix.Rotation(a, 4, ax)

    def key_action(nm, frames):
        act = bpy.data.actions.new(nm)
        ad.action = act
        prev = {}
        for i, loc in enumerate(frames):
            for n in order:
                pb = pbs[n]
                pb.rotation_mode = "QUATERNION"
                l, q, sca = loc[n].decompose()
                if n in prev and prev[n].dot(q) < 0.0:
                    q.negate()                     # keep every turn on the short way to the next picture
                prev[n] = q
                pb.location, pb.rotation_quaternion, pb.scale = l, q, sca
                pb.keyframe_insert("location", frame=i)
                pb.keyframe_insert("rotation_quaternion", frame=i)
                pb.keyframe_insert("scale", frame=i)
        ad.action = None
        print("[%s] keyed %s: %d pictures" % (name, nm, len(frames)))
        return act

    # --- Carcass: the end of Death
    d = acts.get("Death") or acts.get("AnimalArmature|Death")
    end = d.frame_range[1]
    carcass = sample(d, end)
    key_action("Carcass", [carcass, carcass])

    # --- Stalk: Walk, slower, low, with IK legs
    walk = acts.get("Walk") or acts.get("AnimalArmature|Walk")
    w0, w1 = walk.frame_range
    cons = []
    for s in ("L", "R"):
        for (leg, tgt, ch) in (("FrontLowerLeg." + s, "IKFrontLeg." + s, S["chain"][0]), ("BackLowerLeg." + s, "IKBackLeg." + s, S["chain"][1])):
            c = pbs[leg].constraints.new("IK")
            c.target = arm
            c.subtarget = tgt
            c.chain_count = ch
            c.use_tail = True
            cons.append((pbs[leg], c))
    # the file is not in metres: one game metre is K units here (the game scales the model to its height)
    mesh = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    zs = [(o.matrix_world @ v.co).z for o in mesh for v in o.data.vertices]
    K = (max(zs) - min(zs)) / S["h"]
    print("[%s] model height %.3f units = %.2f m in the game" % (name, max(zs) - min(zs), S["h"]))
    drop_arm = W2A @ Vector((0.0, 0.0, -S["drop"] * K))
    frames = []
    n = S["frames"]
    for i in range(n):
        f = w0 + (w1 - w0) * i / float(n)
        base = sample(walk, f)
        pose0 = visual(base)                       # the walk as it is (IK on: legs reach the same markers)
        b = dict(base)
        body = arm.data.bones["Body"]
        Lb = body.matrix_local
        b["Body"] = Lb.inverted() @ Matrix.Translation(drop_arm) @ Lb @ base["Body"]
        for nn, a in zip(("Neck1", "Neck2", "Neck3"), S["neck"]):
            nod(b, pose0, nn, a)
        nod(b, pose0, "Head", S["head"] + 0.02 * math.sin(math.tau * 2.0 * i / n))
        nod(b, pose0, "Tail1", S["tail"])
        pose = visual(b)
        if "--debug" in args and i % 6 == 0:
            nat = sample_int(walk, round(f))
            for nn in ("Tail1", "Tail2", "Tail4"):
                print("[dbg] %2d f=%.2f %s base %s native %s" % (i, f, nn, tuple(round(v, 3) for v in base[nn].to_quaternion()), tuple(round(v, 3) for v in nat[nn].to_quaternion())))
            for nn in ("Back", "Tail1", "Tail4", "BackLeg.L", "BackLowerLeg.L", "Neck1", "Head"):
                q0, q1 = pose0[nn].to_quaternion(), pose[nn].to_quaternion()
                print("[dbg] %2d %-15s turned %.1f deg" % (i, nn, math.degrees(q0.rotation_difference(q1).angle)))
        frames.append(local_from_pose(pose))
    for pb, c in cons:
        pb.constraints.remove(c)
    frames.append(frames[0])                       # the loop closes on its first picture
    key_action("Stalk", frames)

    if "--pre" in args:
        pictures(name, arm, acts, {"Stalk": bpy.data.actions["Stalk"], "Carcass": bpy.data.actions["Carcass"]}, K)
        return
    for pb in pbs:
        pb.matrix_basis = Matrix.Identity(4)
    normalise(arm)
    out = os.path.join(ROOT, "assets", "models", "toon", "ranch", name + "_pack.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_animations=True,
                              export_animation_mode="ACTIONS", export_yup=True, export_apply=False,
                              export_skins=True, export_materials="EXPORT")
    print("[%s] wrote %s" % (name, out))
    if "--pics" in args:
        # the pictures come from the written file, read back in: that is what the game gets
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.render.fps = 24
        bpy.ops.import_scene.gltf(filepath=out)
        arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        acts = {a.name: a for a in bpy.data.actions}
        pictures(name, arm, acts, {"Stalk": acts["Stalk"], "Carcass": acts["Carcass"]}, K)


def normalise(arm):
    """The pack files hang the skeleton under a turned root at scale 100 (centimetre bones). Written back out like
    that, Godot shows the skin tiny. So bake turn and scale into the bones and the mesh (scale 1, metres, like our
    own animals) and scale every clip's moves by the same factor; the mesh stays the armature's child."""
    s = arm.matrix_world.to_scale().x
    for o in list(bpy.data.objects):          # bone-end markers of the pack export: not bones, not needed
        if o.type == "EMPTY" and o.name.endswith("_end"):
            bpy.data.objects.remove(o)
    bpy.ops.object.mode_set(mode="OBJECT") if bpy.context.object and bpy.context.object.mode != "OBJECT" else None
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == arm]

    def only(obs):
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
    only(meshes + [arm])
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    only([arm])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for o in meshes:
        only([o])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for a in bpy.data.actions:
        for fc in fcurves_of(a):
            if fc.data_path.endswith(".location"):
                for kp in fc.keyframe_points:
                    kp.co[1] *= s
                    kp.handle_left[1] *= s
                    kp.handle_right[1] *= s
                fc.update()
    only(meshes + [arm])
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="OBJECT", keep_transform=True)
    for o in list(bpy.data.objects):
        if o.type == "EMPTY" and o.name == "RootNode" and not o.children:
            bpy.data.objects.remove(o)
    print("[pack] baked scale %.1f and the turn into the bones; skeleton now at scale %s" % (s, tuple(round(v, 3) for v in arm.scale)))


def pictures(name, arm, acts, new, K):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import quadlib as Q
    fr = os.path.join(ROOT, "shots", "full", name + "_pack_frames")
    os.makedirs(fr, exist_ok=True)
    open(os.path.join(fr, ".gdignore"), "w").close()
    cam = Q.studio()
    for o in bpy.data.objects:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            o.hide_render = True
        if o.type == "MESH":
            for m in o.data.materials:
                if m and m.node_tree:
                    for nd in m.node_tree.nodes:
                        if nd.type == "BSDF_PRINCIPLED":
                            m.diffuse_color = nd.inputs["Base Color"].default_value[:]
    ad = arm.animation_data
    sc = bpy.context.scene
    P = lambda n: os.path.join(fr, n + ".png")
    walk = acts.get("Walk") or acts.get("AnimalArmature|Walk")
    ad.action = walk
    sc.frame_set(0)
    mid = (0.0, 0.0, 0.45 * K)
    Q.shoot(cam, P("walk_ref"), mid, (1, -0.2, 0.05), 5.6 * K, (520, 440))
    if "--walkref" in sys.argv:
        for f in range(0, 25, 4):
            sc.frame_set(f)
            Q.shoot(cam, P("walkref_%02d" % f), mid, (1, -0.2, 0.05), 5.6 * K, (520, 440))
    st = new["Stalk"]
    ad.action = st
    n = int(st.frame_range[1])
    for i in range(6):
        sc.frame_set(int(i * n / 6))
        Q.shoot(cam, P("stalk_%d" % i), mid, (1, -0.2, 0.05), 5.6 * K, (520, 440))
    ad.action = new["Carcass"]
    sc.frame_set(0)
    Q.shoot(cam, P("carcass"), (0.0, 0.0, 0.15 * K), (0.5, -0.7, 0.55), 4.6 * K, (520, 440))
    Q.shoot(cam, P("carcass_low"), (0.0, 0.0, 0.12 * K), (1.0, -0.25, 0.10), 4.6 * K, (520, 440))


main()
