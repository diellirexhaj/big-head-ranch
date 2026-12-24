# Big Head Ranch - items seat: simple, correctly sized STAND-IN models for the physical items
# (docs/full/GAME_DESIGN.md section 6). The art helpers replace each file at the same path.
# Run: blender -b -P art_src/scripts/full_items/make_standins.py
# Output: assets/models/full/items/<name>.glb - origin at the bottom centre, +Z (Godot) is the front,
# long things lie along X. Sizes in metres. Material names are plain colour slots.
import bpy, bmesh, os, math, random
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'assets', 'models', 'full', 'items'))
os.makedirs(OUT, exist_ok=True)

MATS = {}
bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, hexcol):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    h = hexcol.lstrip('#')
    rgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs['Roughness'].default_value = 0.9
    MATS[name] = m
    return m


class Model:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def box(self, size, at, m, rot=None, bevel=0.0):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = r['verts']
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=vs)
        if bevel > 0.0:
            es = list({e for v in vs for e in v.link_edges})
            rb = bmesh.ops.bevel(self.bm, geom=es, offset=bevel, segments=1, affect='EDGES')
            vs = list({v for f in rb['faces'] for v in f.verts} | {v for v in vs if v.is_valid})
        if rot is not None:
            bmesh.ops.rotate(self.bm, cent=Vector((0, 0, 0)), matrix=rot, verts=vs)
        bmesh.ops.translate(self.bm, vec=Vector(at), verts=vs)
        self._paint(vs, m)

    def cyl(self, r1, r2, depth, at, m, axis='Z', seg=12, caps=True):
        r = bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
        vs = r['verts']
        if axis == 'X':
            bmesh.ops.rotate(self.bm, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'), verts=vs)
        elif axis == 'Y':
            bmesh.ops.rotate(self.bm, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(math.pi / 2, 3, 'X'), verts=vs)
        bmesh.ops.translate(self.bm, vec=Vector(at), verts=vs)
        self._paint(vs, m)

    def rock(self, size, at, m, seed=1):
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=1, radius=0.5)
        vs = r['verts']
        rnd = random.Random(seed)
        for v in vs:
            v.co *= 0.86 + rnd.random() * 0.28
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=vs)
        lo = min(v.co.z for v in vs)
        for v in vs:
            if v.co.z < lo + size[2] * 0.18:
                v.co.z = lo + size[2] * 0.12
        bmesh.ops.translate(self.bm, vec=Vector(at), verts=vs)
        self._paint(vs, m)

    def _paint(self, vs, m):
        idx = self._mi(m)
        for f in {f for v in vs if v.is_valid for f in v.link_faces}:
            if f.tag:
                continue
            f.tag = True
            f.material_index = idx
            f.smooth = False

    def save(self):
        # origin: bottom centre
        lo = min(v.co.z for v in self.bm.verts)
        bmesh.ops.translate(self.bm, vec=Vector((0, 0, -lo)), verts=self.bm.verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        bpy.ops.object.select_all(action='DESELECT')
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        path = os.path.join(OUT, self.name + '.glb')
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                                  export_yup=True, export_animations=False, export_cameras=False,
                                  export_lights=False, export_materials='EXPORT')
        d = ob.dimensions
        print('[standin] %-14s tris=%4d size x=%.2f up=%.2f depth=%.2f' % (
            self.name, sum(len(p.vertices) - 2 for p in me.polygons), d.x, d.z, d.y))
        bpy.data.objects.remove(ob)


# ---------------------------------------------------------------- colours (calm, warm, painted-look friendly)
PINE = mat('wood_light', '#cfa56b')
PINE_END = mat('wood_end', '#e3c592')
BARK = mat('bark', '#6d4b31')
OAK = mat('wood_dark', '#8a623d')
STONE = mat('stone', '#8f9198')
STONE2 = mat('stone_dark', '#74767e')
STEEL = mat('steel', '#a3adb6')
STEEL_D = mat('steel_dark', '#6f7982')
SACK = mat('sack', '#dcc691')
SACK_BAND = mat('sack_band', '#b2543f')
RED = mat('can_red', '#b6432f')
BLACK = mat('dark', '#2f2b2a')
STRAW = mat('straw', '#dcb95a')
TWINE = mat('twine', '#8b6b3d')
CLOTH = mat('cloth', '#eee3cd')
HIDE = mat('hide', '#a9794a')
HIDE_IN = mat('hide_inside', '#e2cfae')
WATER = mat('water', '#6fa8d6')
MILK = mat('milk', '#f6f1e4')
GLOW = mat('lamp_glow', '#ffd27a')
WIRE = mat('wire', '#8d8a80')
PAPER = mat('paper', '#b98c5a')


def plank():
    m = Model('plank')
    m.box((1.6, 0.18, 0.045), (0, 0, 0), PINE)
    m.box((0.004, 0.176, 0.041), (0.801, 0, 0), PINE_END)
    m.box((0.004, 0.176, 0.041), (-0.801, 0, 0), PINE_END)
    m.save()


def log():
    m = Model('log')
    m.cyl(0.15, 0.14, 1.6, (0, 0, 0), BARK, axis='X', seg=10)
    m.cyl(0.125, 0.125, 0.006, (0.801, 0, 0), PINE_END, axis='X', seg=10)
    m.cyl(0.115, 0.115, 0.006, (-0.801, 0, 0), PINE_END, axis='X', seg=10)
    m.cyl(0.035, 0.02, 0.07, (0.3, 0.02, 0.15), BARK, axis='Z', seg=6)
    m.save()


def stone():
    m = Model('stone')
    m.rock((0.34, 0.28, 0.22), (0, 0, 0), STONE, seed=7)
    m.save()


def metal():
    m = Model('metal')
    m.box((1.2, 0.8, 0.012), (0, 0, 0), STEEL)
    for i in range(6):
        m.box((0.05, 0.8, 0.012), (-0.5 + i * 0.2, 0, 0.012), STEEL_D)
    m.save()


def feed_sack():
    m = Model('feed_sack')
    m.box((0.66, 0.4, 0.17), (0, 0, 0), SACK, bevel=0.045)
    m.box((0.14, 0.405, 0.172), (0.05, 0, 0), SACK_BAND)
    m.box((0.05, 0.3, 0.05), (-0.345, 0, 0.0), SACK)
    m.save()


def bucket(name, fill):
    m = Model(name)
    m.cyl(0.12, 0.155, 0.28, (0, 0, 0.14), STEEL, seg=12)
    m.cyl(0.158, 0.158, 0.02, (0, 0, 0.275), STEEL_D, seg=12)
    if fill is not None:
        m.cyl(0.14, 0.14, 0.012, (0, 0, 0.268), fill, seg=12)
    else:
        m.cyl(0.14, 0.14, 0.012, (0, 0, 0.283), BLACK, seg=12)
    # handle: three thin bars
    m.box((0.012, 0.012, 0.16), (0.158, 0, 0.36), WIRE)
    m.box((0.012, 0.012, 0.16), (-0.158, 0, 0.36), WIRE)
    m.box((0.33, 0.014, 0.012), (0, 0, 0.44), WIRE)
    m.save()


def jerry_can():
    m = Model('jerry_can')
    m.box((0.34, 0.16, 0.42), (0, 0, 0.21), RED, bevel=0.02)
    m.box((0.2, 0.03, 0.03), (-0.02, 0, 0.465), RED)
    m.box((0.03, 0.03, 0.05), (-0.11, 0, 0.44), RED)
    m.box((0.03, 0.03, 0.05), (0.07, 0, 0.44), RED)
    m.cyl(0.03, 0.03, 0.07, (0.135, 0, 0.45), BLACK, seg=8)
    m.box((0.2, 0.164, 0.2), (0, 0, 0.2), mat('can_red_dark', '#9c3625'))
    m.save()


def slat_crate(name, w, d, h, wood, inner=None, gaps=3):
    m = Model(name)
    t = 0.03
    # floor and four corner posts
    m.box((w, d, t), (0, 0, t / 2), wood)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((0.05, 0.05, h), (sx * (w / 2 - 0.025), sy * (d / 2 - 0.025), h / 2), OAK)
    # slats round the sides
    n = gaps
    sh = (h - 0.06) / (n * 2 - 1)
    for i in range(n):
        z = 0.03 + sh / 2 + i * sh * 2
        m.box((w, t, sh), (0, d / 2 - t / 2, z), wood)
        m.box((w, t, sh), (0, -d / 2 + t / 2, z), wood)
        m.box((t, d - 2 * t, sh), (w / 2 - t / 2, 0, z), wood)
        m.box((t, d - 2 * t, sh), (-w / 2 + t / 2, 0, z), wood)
    if inner is not None:
        m.box((w - 0.08, d - 0.08, h - 0.12), (0, 0, (h - 0.12) / 2 + 0.03), inner)
    m.save()


def hay_bale():
    m = Model('hay_bale')
    m.box((0.9, 0.5, 0.42), (0, 0, 0.21), STRAW, bevel=0.03)
    m.box((0.02, 0.51, 0.43), (-0.22, 0, 0.21), TWINE)
    m.box((0.02, 0.51, 0.43), (0.22, 0, 0.21), TWINE)
    m.save()


def lantern():
    m = Model('lantern')
    m.cyl(0.085, 0.085, 0.03, (0, 0, 0.015), BLACK, seg=8)
    m.cyl(0.06, 0.06, 0.17, (0, 0, 0.115), GLOW, seg=8)
    m.cyl(0.085, 0.03, 0.06, (0, 0, 0.23), BLACK, seg=8)
    for a in range(4):
        x = math.cos(a * math.pi / 2 + math.pi / 4) * 0.07
        y = math.sin(a * math.pi / 2 + math.pi / 4) * 0.07
        m.box((0.012, 0.012, 0.18), (x, y, 0.115), BLACK)
    m.box((0.012, 0.012, 0.08), (0.06, 0, 0.3), WIRE)
    m.box((0.012, 0.012, 0.08), (-0.06, 0, 0.3), WIRE)
    m.box((0.132, 0.012, 0.012), (0, 0, 0.34), WIRE)
    m.save()


def quarter():
    m = Model('quarter')
    m.box((0.56, 0.3, 0.24), (0, 0, 0.12), CLOTH, bevel=0.07)
    m.box((0.015, 0.31, 0.25), (-0.12, 0, 0.12), TWINE)
    m.box((0.015, 0.31, 0.25), (0.12, 0, 0.12), TWINE)
    m.box((0.57, 0.015, 0.25), (0, 0, 0.12), TWINE)
    m.save()


def hide():
    m = Model('hide')
    m.cyl(0.11, 0.11, 0.52, (0, 0, 0.11), HIDE, axis='X', seg=10)
    m.cyl(0.085, 0.085, 0.006, (0.262, 0, 0.11), HIDE_IN, axis='X', seg=10)
    m.cyl(0.085, 0.085, 0.006, (-0.262, 0, 0.11), HIDE_IN, axis='X', seg=10)
    m.cyl(0.114, 0.114, 0.025, (-0.13, 0, 0.11), TWINE, axis='X', seg=10)
    m.cyl(0.114, 0.114, 0.025, (0.13, 0, 0.11), TWINE, axis='X', seg=10)
    m.save()


def barrel():
    m = Model('barrel')
    m.cyl(0.27, 0.31, 0.3, (0, 0, 0.15), OAK, seg=12)
    m.cyl(0.31, 0.31, 0.28, (0, 0, 0.44), OAK, seg=12)
    m.cyl(0.31, 0.27, 0.3, (0, 0, 0.73), OAK, seg=12)
    m.cyl(0.3, 0.3, 0.03, (0, 0, 0.22), STEEL_D, seg=12)
    m.cyl(0.3, 0.3, 0.03, (0, 0, 0.66), STEEL_D, seg=12)
    m.save()


def parcel():
    m = Model('parcel')
    m.box((0.26, 0.18, 0.1), (0, 0, 0.05), PAPER, bevel=0.012)
    m.box((0.012, 0.184, 0.104), (0, 0, 0.05), TWINE)
    m.box((0.264, 0.012, 0.104), (0, 0, 0.05), TWINE)
    m.save()


def firewood():
    m = Model('firewood')
    for i, (y, z) in enumerate(((-0.1, 0.07), (0.1, 0.07), (0.0, 0.2))):
        m.cyl(0.07, 0.07, 0.42, (0, y, z), BARK, axis='X', seg=7)
        m.cyl(0.058, 0.058, 0.006, (0.211, y, z), PINE_END, axis='X', seg=7)
        m.cyl(0.058, 0.058, 0.006, (-0.211, y, z), PINE_END, axis='X', seg=7)
    m.box((0.02, 0.36, 0.02), (0, 0, 0.275), TWINE)
    m.save()


def heavy_crate():
    m = Model('heavy_crate')
    m.box((1.1, 0.8, 0.7), (0, 0, 0.35), PINE)
    for sx in (-1, 1):
        m.box((0.08, 0.82, 0.72), (sx * 0.5, 0, 0.35), OAK)
    m.box((1.12, 0.82, 0.07), (0, 0, 0.05), OAK)
    m.box((1.12, 0.82, 0.07), (0, 0, 0.66), OAK)
    m.save()


def sack():
    # a plain cloth sack for anything without a model of its own
    m = Model('sack')
    m.box((0.36, 0.3, 0.4), (0, 0, 0.2), SACK, bevel=0.08)
    m.cyl(0.07, 0.11, 0.1, (0, 0, 0.44), SACK, seg=8)
    m.cyl(0.075, 0.075, 0.02, (0, 0, 0.4), TWINE, seg=8)
    m.save()


plank()
log()
stone()
metal()
feed_sack()
bucket('bucket', None)
bucket('bucket_water', WATER)
bucket('bucket_milk', MILK)
jerry_can()
slat_crate('crate', 0.56, 0.42, 0.36, PINE)
slat_crate('egg_crate', 0.5, 0.36, 0.26, PINE, inner=mat('egg_tray', '#efe6d2'), gaps=2)
slat_crate('poultry_crate', 0.7, 0.5, 0.42, PINE, inner=None, gaps=4)
hay_bale()
lantern()
quarter()
hide()
barrel()
parcel()
firewood()
heavy_crate()
sack()
print('[standin] done ->', OUT)
