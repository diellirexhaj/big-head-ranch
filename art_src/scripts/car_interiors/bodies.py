"""Big Head Ranch - car interiors: the list of drivable bodies and how to load one in VEHICLE SPACE.

Vehicle space in Blender (everything in this folder is modelled in it), in METRES:
    +Y = forward (the bonnet), +X = the car's RIGHT side, +Z = up, the driver sits on the LEFT (-X).
    Z = 0 is the vehicle origin (the game drops the car so its wheels stand on the road).
The glTF exporter turns that into Godot's vehicle space: x right, y up, -z forward - the same frame as
Vehicle.SEAT_FIT in scenes/vehicles/vehicle.gd, so numbers can be compared one to one:
    game [x, y, z]  ==  Blender (x, -z, y)
"""
import bpy, os, sys, json, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'car_interiors')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'car_interiors')
for _d in (OUT_DIR, RENDER_DIR):
    os.makedirs(_d, exist_ok=True)

K = 'assets/models/kenney/car-kit/'
V = 'assets/models/vehicles/'
# type -> (model file, scale in game, seats as game [x, y, z] = Vehicle.SEAT_FIT / def.seat_fit)
BODIES = {
    'bramble': (K + 'truck.glb', 1.6, [[-0.45, 0.8, -0.3], [0.45, 0.8, -0.3]]),
    'zephyr': (K + 'sedan-sports.glb', 1.6, [[-0.42, 0.6, -0.1], [0.42, 0.6, -0.1]]),
    'hauler': (K + 'delivery.glb', 1.6, [[-0.45, 0.85, -0.85], [0.45, 0.85, -0.85]]),
    'puddle': (K + 'hatchback-sports.glb', 1.6, [[-0.42, 0.62, -0.15], [0.42, 0.62, -0.15]]),
    'comet': (K + 'sedan.glb', 1.6, [[-0.45, 0.78, -0.05], [0.45, 0.78, -0.05], [-0.45, 0.78, 0.64], [0.45, 0.78, 0.64]]),
    'woolly': (K + 'suv.glb', 1.6, [[-0.45, 0.8, -0.3], [0.45, 0.8, -0.3], [-0.45, 0.8, 0.55], [0.45, 0.8, 0.55]]),
    'snowdrift': (K + 'van.glb', 1.6, [[-0.45, 0.8, -0.45], [0.45, 0.8, -0.45], [-0.45, 0.8, 0.35], [0.45, 0.8, 0.35], [-0.45, 0.8, 1.15], [0.45, 0.8, 1.15]]),
    'flatbed': (K + 'delivery-flat.glb', 1.6, [[-0.45, 0.8, -1.15], [0.45, 0.8, -1.15]]),
    'tumbleweed': (K + 'tractor.glb', 1.6, [[0.0, 1.45, 0.58]]),
    'gizmo': (K + 'kart-oobi.glb', 1.6, [[0.0, 0.3, 0.15]]),
    'frosty': (V + 'snowmobile.glb', 1.6, [[0.0, 0.84, -0.05], [0.0, 0.86, 0.6]]),
    'sled': (V + 'sled.glb', 2.6, [[0.0, 0.37, 0.15]]),
    'jamboree': (V + 'partybus.glb', 1.0, [[-0.5, 1.02, -0.72], [0.5, 1.02, -0.72], [-0.5, 1.02, 0.06], [0.5, 1.02, 0.06]]),
    'rallycar': (V + 'rallycar.glb', 1.0, [[-0.42, 0.58, 0.08], [0.42, 0.58, 0.08]]),
    'driftcar': (V + 'driftcar.glb', 1.0, [[-0.42, 0.42, 0.12], [0.42, 0.42, 0.12]]),
    'dragcar': (V + 'dragcar.glb', 1.0, [[0.0, 0.44, 0.26]]),
}
SKIP_NODES = ('character',)
# the glass swatch of the car-kit palette (Vehicle.GLASS_UV), in Blender UV (v is flipped)
GLASS_U = (32.0 / 512.0, 64.0 / 512.0)
GLASS_V = (0.0, 128.0 / 512.0)
GLASS_MATS = ('glass', 'light')


def game_to_b(p):
    """game vehicle space [x, y, z] -> Blender vehicle space"""
    return Vector((p[0], -p[2], p[1]))


def b_to_game(v):
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_body(vtype, name='Body'):
    """Imports the body of one car type and puts it in vehicle space. Returns (root empty, mesh objects)."""
    rel, scale, _seats = BODIES[vtype]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, rel))
    new = [o for o in bpy.data.objects if o not in before]
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    # the game: model.rotation.y = PI, model.scale = mscale
    root.matrix_world = Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(scale, 4)
    bpy.context.view_layer.update()
    meshes = []
    for o in new:
        if o.type != 'MESH':
            continue
        p = o
        bad = False
        while p:
            if any(p.name.lower().startswith(s) for s in SKIP_NODES):
                bad = True
            p = p.parent
        if bad:
            o.hide_render = True
            o.hide_viewport = True
            continue
        meshes.append(o)
    return root, meshes


def is_wheel(o):
    p = o
    while p:
        if p.name.lower().startswith('wheel'):
            return True
        p = p.parent
    return False


def body_tris(meshes):
    """World-space triangles of the body (no wheels): (verts, tris, is_glass per tri)."""
    verts = []
    tris = []
    glass = []
    for o in meshes:
        if is_wheel(o):
            continue
        me = o.data
        me.calc_loop_triangles()
        M = o.matrix_world
        base = len(verts)
        verts.extend([M @ v.co for v in me.vertices])
        uv = me.uv_layers.active.data if me.uv_layers.active else None
        for t in me.loop_triangles:
            tris.append((base + t.vertices[0], base + t.vertices[1], base + t.vertices[2]))
            g = False
            mat = me.materials[t.material_index] if me.materials and t.material_index < len(me.materials) else None
            mname = mat.name.lower().split('.')[0] if mat else ''
            if mname in GLASS_MATS:
                g = True
            elif uv is not None and mname not in ('paint',):
                cu = sum(uv[l].uv.x for l in t.loops) / 3.0
                cv = sum(uv[l].uv.y for l in t.loops) / 3.0
                has_tex = False
                if mat and mat.use_nodes:
                    has_tex = any(n.type == 'TEX_IMAGE' for n in mat.node_tree.nodes)
                if has_tex and GLASS_U[0] <= (cu % 1.0) <= GLASS_U[1] and GLASS_V[0] <= (cv % 1.0) <= GLASS_V[1]:
                    g = True
            glass.append(g)
    return verts, tris, glass
