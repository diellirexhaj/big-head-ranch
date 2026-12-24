"""Preview renders for the vehicle kits (re-imports the exported GLBs).

Usage: blender -b --factory-startup -P render_kits.py -- [sheet] [dressed]
  sheet   -> art_src/renders/vehicle_kits/kits_sheet.png   (every kit)
  dressed -> art_src/renders/vehicle_kits/dressed_cars.png (Kenney bodies dressed using kits.json placements)
"""
import bpy, sys, os, math, json
from mathutils import Vector, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'farm'))
import vkit as K  # noqa: E402
import farmlib as F  # noqa: E402
import render_sheets as R  # noqa: E402
import placements as PL  # noqa: E402
from measure_bodies import BODIES  # noqa: E402


def kit_objs(name):
    return R.imp(os.path.join(K.KIT_DIR, name + '.glb'))


def ground(objs):
    mn, mx = R.world_bbox(objs)
    R.move(objs, Vector((0, 0, -mn.z)))
    return objs


def scaled(objs, s):
    for o in objs:
        o.scale = (s, s, s)
    return objs


def sheet():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    row1 = [(n, ground(kit_objs(n))) for n in
            ['antlers', 'red_nose', 'wreath_grille', 'roof_rack_presents', 'candy_antenna', 'string_lights_roof']]
    row2 = [('hood_scoop', ground(kit_objs('hood_scoop'))),
            ('chrome_exhaust_twin', ground(kit_objs('chrome_exhaust_twin'))),
            ('snow_chain_ring (x0.3)', ground(scaled(kit_objs('snow_chain_ring'), 0.3))),
            ('lift_kit_springs (x0.4)', ground(scaled(kit_objs('lift_kit_springs'), 0.4))),
            ('spoiler_wing', ground(kit_objs('spoiler_wing'))),
            ('roof_light_bar', ground(kit_objs('roof_light_bar'))),
            ('bullbar', ground(kit_objs('bullbar')))]
    stems = list(BODIES)
    row3 = [(s, ground(kit_objs('roof_snow_cap_' + s))) for s in stems[:6]]
    row4 = [(s, ground(kit_objs('roof_snow_cap_' + s))) for s in stems[6:]]
    row5 = [(s, ground(kit_objs('string_lights_roof_' + s))) for s in ['sedan', 'hatchback-sports', 'suv', 'truck',
                                                                       'tractor', 'snowmobile']]
    # rows are laid out front (first) to back
    objs = R.layout([row5, row4, row3, row2, row1], gap=0.35, row_gap=0.55, lbl=0.07)
    lbls = [('festive', row1), ('upgrades', row2), ('roof snow caps (per body)', row3),
            ('string lights per body', row5)]
    for text, row in lbls:
        mn, mx = R.world_bbox([o for _, ob in row for o in ob])
        R.label(text, Vector((mn.x - 0.1, (mn.y + mx.y) / 2, 0.002)), 0.11).data.align_x = 'RIGHT'
    objs += [o for o in bpy.data.objects if o.name.startswith('lbl_') and o not in objs]
    R.setup(objs, os.path.join(K.RENDER_DIR, 'kits_sheet.png'), res=(2400, 1700), elev=34, yaw=-24)


# ------------------------------------------------------------------ dressed cars
DRESS = [
    ('truck', ['roof_snow_cap_truck', 'antlers', 'red_nose', 'bullbar', 'roof_rack_presents', 'snow_chain_ring',
               'chrome_exhaust_twin']),
    ('sedan', ['roof_snow_cap_sedan', 'string_lights_roof_sedan', 'wreath_grille', 'candy_antenna',
               'spoiler_wing', 'hood_scoop']),
    ('suv', ['roof_rack_presents', 'roof_light_bar', 'bullbar', 'lift_kit_springs', 'antlers', 'red_nose',
             'snow_chain_ring']),
    ('hatchback-sports', ['string_lights_roof_hatchback-sports', 'antlers', 'red_nose', 'wreath_grille',
                          'spoiler_wing', 'chrome_exhaust_twin', 'hood_scoop', 'candy_antenna']),
    ('snowmobile', ['roof_snow_cap_snowmobile', 'antlers', 'candy_antenna', 'red_nose']),
]
LIFT = {'suv': 0.15}   # lift-kit preview: body raised, wheels stay


def g2b(v):
    return Vector((v[0], -v[2], v[1]))


def place_obj(o, pl, base, yaw):
    """pl: kits.json placement (native). base: Blender location of the car origin. yaw: car yaw (rad)."""
    sx, sy, sz = pl['scale']
    rx, ry, rz = [math.radians(a) for a in pl['rot_deg']]
    # native Euler XYZ -> Blender: native X=X, native Y=Z, native Z=-Y
    o.rotation_mode = 'XYZ'
    o.rotation_euler = Euler((rx, -rz, ry + yaw))
    o.scale = (sx, sz, sy)
    p = g2b(pl['pos'])
    p.rotate(Euler((0, 0, yaw)))
    o.location = base + p


def dress_car(stem, kits, base, yaw, ap):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(F.ROOT, BODIES[stem]))
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    lift = LIFT.get(stem, 0.0)
    for o in new:
        if o.name.startswith('character'):
            o.hide_render = True
    for o in roots:
        e = bpy.data.objects.new('car_' + o.name, None)
        bpy.context.scene.collection.objects.link(e)
        e.location = base + Vector((0, 0, 0 if o.name.startswith('wheel') else lift))
        e.rotation_euler = Euler((0, 0, yaw))
        o.parent = e
    allo = [o for o in new if o.type == 'MESH' and not o.hide_render]
    a = ap[stem]
    for k in kits:
        pls = PL.place(k, stem, a)
        per_wheel = isinstance(pls, list)
        for pl in (pls if per_wheel else [pls]):
            objs = R.imp(os.path.join(K.KIT_DIR, k + '.glb'))
            for o in objs:
                place_obj(o, pl, base + Vector((0, 0, 0 if per_wheel else lift)), yaw)
            allo += objs
    return allo


def dressed():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ap = PL.load_ap()
    objs = []
    gap = 3.1
    n = len(DRESS)
    for row, yaw_deg in ((0, 0.0), (1, 180.0)):
        for i, (stem, kits) in enumerate(DRESS):
            base = Vector(((i - (n - 1) / 2) * gap + row * gap * 0.5, row * 5.4, 0))
            objs += dress_car(stem, kits, base, math.radians(yaw_deg), ap)
            if row == 0:
                objs.append(R.label(stem, base + Vector((0, -2.0, 0.002)), 0.2))
    R.label('front 3/4', Vector((-(n / 2) * gap - 0.6, 0, 0.002)), 0.22).data.align_x = 'RIGHT'
    R.label('rear 3/4', Vector((-(n / 2) * gap - 0.6 + gap * 0.5, 5.4, 0.002)), 0.22).data.align_x = 'RIGHT'
    objs += [o for o in bpy.data.objects if o.name.startswith('lbl_') and o not in objs]
    R.setup(objs, os.path.join(K.RENDER_DIR, 'dressed_cars.png'), res=(2400, 1500), elev=24, yaw=-30)




CLOSE = [
    ('suv', 0, ['roof_rack_presents', 'roof_light_bar', 'bullbar', 'lift_kit_springs', 'antlers', 'red_nose',
                'snow_chain_ring']),
    ('truck', 200, ['roof_snow_cap_truck', 'antlers', 'roof_rack_presents', 'snow_chain_ring',
                    'chrome_exhaust_twin', 'string_lights_roof_truck']),
    ('kart-oobi', 0, ['roof_snow_cap_kart-oobi', 'antlers', 'red_nose', 'candy_antenna', 'chrome_exhaust_twin']),
    ('van', 160, ['roof_snow_cap_van', 'string_lights_roof_van', 'spoiler_wing', 'chrome_exhaust_twin',
                  'candy_antenna', 'antlers']),
]


def close():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ap = PL.load_ap()
    objs = []
    x = 0.0
    for stem, yaw, kits in CLOSE:
        objs += dress_car(stem, kits, Vector((x, 0, 0)), math.radians(yaw), ap)
        x += 3.2 if stem != 'kart-oobi' else 2.4
    R.setup(objs, os.path.join(K.RENDER_DIR, 'dressed_close.png'), res=(2400, 1000), elev=16, yaw=-32)


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['sheet', 'dressed']
    for a in argv:
        globals()[a]()
