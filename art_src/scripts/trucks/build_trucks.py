"""Big Head Ranch - heist vehicles: the Pinecrest Freight box truck and the Frost County Sheriff cruiser.
Original models, made entirely from this script (no AI art, no third-party meshes).
Fonts: Fredoka Bold + Patrick Hand (OFL, already in assets/fonts/).

Run headless (Blender 5.2):
  blender -b --python-exit-code 1 -P art_src/scripts/trucks/build_trucks.py
  blender -b --python-exit-code 1 -P art_src/scripts/trucks/build_trucks.py -- norender
  blender -b --python-exit-code 1 -P art_src/scripts/trucks/build_trucks.py -- render   (renders only)

Output: assets/models/trucks/pinecrest_truck.glb, assets/models/trucks/sheriff_cruiser.glb
Root nodes (the game animates them by name):
  body, wheel-front-left/right, wheel-back-left/right   (wheel origin = wheel centre)
  truck:  door-left, door-right (origin = hinge), lamps-head, lamps-tail, lamps-amber,
          mark-bed-front, mark-bed-rear (empties on the cargo floor)
  police: lightbar-red, lightbar-blue, lamps-head, lamps-tail
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import trucklib as T  # noqa: E402
from trucklib import rbox, box, cyl, cyl_between, tube, wheel_arch, text_mesh, decal_xform, flat_poly  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
GLB_DIR = os.path.join(ROOT, 'assets', 'models', 'trucks')
RENDER_DIR = os.path.join(ROOT, 'art_src', 'renders', 'trucks')
FONT_BOLD = os.path.join(ROOT, 'assets', 'fonts', 'fredoka', 'Fredoka-Bold-Static.ttf')
FONT_HAND = os.path.join(ROOT, 'assets', 'fonts', 'patrickhand', 'PatrickHand-Regular.ttf')
for d in (GLB_DIR, RENDER_DIR):
    os.makedirs(d, exist_ok=True)

T.PALETTE.update({
    'cab': (0.80, 0.26, 0.22),      # Christmas red cab
    'box': (0.22, 0.47, 0.33),      # pine green cargo box
    'trim': (0.97, 0.93, 0.84),     # cream
    'gold': (0.90, 0.71, 0.29),
    'dark': (0.20, 0.19, 0.21),
    'rubber': (0.13, 0.13, 0.14),
    'metal': (0.72, 0.75, 0.79),
    'glass': (0.34, 0.47, 0.58),
    'liner': (0.80, 0.69, 0.52),    # plywood inside the box
    'floor': (0.48, 0.35, 0.25),
    'lamp': (1.00, 0.95, 0.76),
    'tail': (0.86, 0.13, 0.12),
    'amber': (1.00, 0.63, 0.16),
    'rim': (0.93, 0.91, 0.86),
    'paint': (0.95, 0.94, 0.91),    # sheriff white
    'paint2': (0.15, 0.30, 0.25),   # sheriff deep green
    'red': (0.96, 0.18, 0.16),
    'blue': (0.18, 0.44, 1.00),
})
T.ROUGH.update({'glass': 0.25, 'metal': 0.45, 'lamp': 0.4, 'red': 0.35, 'blue': 0.35})


# ====================================================================== Pinecrest Freight box truck
TW_R = 0.52             # wheel radius
FRONT_AX = -2.55        # Blender Y of the axles (front = -Y)
REAR_AX = 2.25
TRACK = 1.0
BOX_X = 1.25            # cargo box half width
BOX_Y0, BOX_Y1 = -1.55, 3.75
BOX_Z0, BOX_Z1 = 1.20, 3.70
CAB_X = 1.15


def pine_emblem(R):
    """Cream disc with a green pine tree + gold star, in decal space."""
    disc = flat_poly(T.circle_pts(R, 28), 0.012, 'trim')
    ring = flat_poly(T.circle_pts(R * 0.9, 28), 0.016, 'box')
    inner = flat_poly(T.circle_pts(R * 0.82, 28), 0.02, 'trim')
    tree = []
    for k, (w, y) in enumerate([(0.62, -0.30), (0.5, 0.0), (0.36, 0.28)]):
        tree.append(flat_poly([(-w * R, (y - 0.12) * R), (w * R, (y - 0.12) * R), (0, (y + 0.3) * R)], 0.026, 'box'))
    trunk = flat_poly([(-0.07 * R, -0.58 * R), (0.07 * R, -0.58 * R), (0.07 * R, -0.42 * R), (-0.07 * R, -0.42 * R)], 0.026, 'floor')
    star = flat_poly(T.star_pts(0.13 * R, 0.06 * R, 5, 90), 0.03, 'gold')
    star.data.transform(T._xf((0, 0.62 * R, 0)))
    return T.join([disc, ring, inner] + tree + [trunk, star], 'emblem')


def build_truck():
    T.reset()
    body = []

    # ---- chassis
    body.append(box((0, 0.15, 0.66), (1.25, 6.9, 0.26), 'dark', bevel=0.05))
    # ---- cab-over cab (chunky, rounded), windscreen leaning back a touch
    cab = rbox((0, -2.78, 2.12), (2.3, 2.2, 1.9), 'cab', p=0.32, seg=32, ring=20)

    def cab_def(v):
        if v.z > 2.0 and v.y < -2.6:
            v.y += (v.z - 2.0) * 0.14
        return v
    T.deform(cab, cab_def)
    body.append(cab)
    # windows: skins cut from the cab itself so they hug the rounded shape
    body.append(T.skin_copy(cab, 'glass', lambda c, n: n.y < -0.75 and 2.12 < c.z < 2.84 and abs(c.x) < 0.9, 1.012))
    body.append(T.skin_copy(cab, 'glass', lambda c, n: abs(n.x) > 0.8 and 2.2 < c.z < 2.8 and -3.3 < c.y < -2.35, 1.012))
    # front apron (grille + lights), with the cab step behind the front wheel
    apron = rbox((0, -3.56, 0.98), (2.3, 0.72, 0.96), 'cab', p=0.3, seg=20, ring=12)
    body.append(apron)
    body.append(rbox((0, -1.82, 0.98), (2.3, 0.3, 0.86), 'cab', p=0.3, seg=16, ring=10))
    body.append(box((0, -2.55, 1.16), (2.1, 1.3, 0.1), 'dark', bevel=0.03))   # wheel-well roof
    # roof fairing up to the box top
    fair = T.extrude_outline([(-3.25, 3.0), (-1.62, 3.0), (-1.62, 3.66), (-2.05, 3.62), (-2.75, 3.3)], -1.05, 1.05, 'cab')
    body.append(fair)
    body.append(rbox((0, -2.0, 3.43), (2.12, 0.5, 0.5), 'cab', p=0.35, seg=12, ring=8))
    # grille, bumper, headlamp bezels
    body.append(rbox((0, -3.93, 1.05), (1.25, 0.1, 0.56), 'dark', p=0.35, seg=12, ring=8))
    for z in (0.88, 1.02, 1.16):
        body.append(cyl_between((-0.56, -3.98, z), (0.56, -3.98, z), 0.03, 'metal', 8))
    body.append(box((0, -3.98, 0.58), (2.4, 0.34, 0.3), 'dark', bevel=0.09, bseg=3))
    for sx in (-1, 1):
        body.append(cyl((sx * 0.84, -3.93, 1.06), 0.2, 0.08, 'metal', seg=16, rot=(90, 0, 0)))
    # mirrors on arms
    for sx in (-1, 1):
        body.append(cyl_between((sx * 1.08, -3.35, 2.25), (sx * 1.42, -3.5, 2.3), 0.035, 'dark', 6))
        body.append(rbox((sx * 1.45, -3.5, 2.12), (0.1, 0.22, 0.5), 'dark', p=0.4, seg=10, ring=6))
        body.append(rbox((sx * 1.45, -3.56, 2.12), (0.06, 0.12, 0.4), 'glass', p=0.4, seg=8, ring=6))
        # door handle + cab step
        body.append(rbox((sx * 1.16, -2.2, 1.95), (0.06, 0.26, 0.07), 'dark', p=0.5, seg=8, ring=4))
        body.append(box((sx * 1.05, -1.82, 0.52), (0.3, 0.32, 0.06), 'metal', bevel=0.02))
    # front wheel arches
    for sx in (-1, 1):
        body.append(wheel_arch(sx * 1.1, FRONT_AX, TW_R, TW_R + 0.1, 0.2, 0.06, 'cab'))
    # ---- cargo box (hollow, open at the back)
    bl = BOX_Y1 - BOX_Y0
    bcy = (BOX_Y0 + BOX_Y1) / 2
    bh = BOX_Z1 - BOX_Z0
    bcz = (BOX_Z0 + BOX_Z1) / 2
    w = 0.08
    for sx in (-1, 1):
        body.append(box((sx * (BOX_X - w / 2), bcy, bcz), (w, bl, bh), 'box', bevel=0.02))
        body.append(box((sx * (BOX_X - w - 0.01), bcy + 0.04, bcz + 0.02), (0.02, bl - 0.12, bh - 0.2), 'liner', bevel=0))
        for z in (BOX_Z0 + 0.8, BOX_Z0 + 1.6):   # load rails inside
            body.append(box((sx * (BOX_X - w - 0.03), bcy + 0.04, z), (0.03, bl - 0.2, 0.07), 'metal', bevel=0.01))
    body.append(box((0, bcy, BOX_Z1 - w / 2), (BOX_X * 2, bl, w), 'box', bevel=0.02))
    body.append(box((0, bcy + 0.04, BOX_Z1 - w - 0.01), (BOX_X * 2 - 0.2, bl - 0.12, 0.02), 'liner', bevel=0))
    body.append(box((0, BOX_Y0 + w / 2, bcz), (BOX_X * 2, w, bh), 'box', bevel=0.02))
    body.append(box((0, BOX_Y0 + w + 0.01, bcz), (BOX_X * 2 - 0.2, 0.02, bh - 0.2), 'liner', bevel=0))
    body.append(box((0, bcy, BOX_Z0 + 0.07), (BOX_X * 2, bl, 0.14), 'floor', bevel=0.02))
    # chunky rounded corner posts + rails (cream)
    for sx in (-1, 1):
        for y in (BOX_Y0, BOX_Y1):
            body.append(rbox((sx * BOX_X, y, bcz), (0.17, 0.17, bh + 0.12), 'trim', p=0.5, seg=10, ring=8))
        body.append(rbox((sx * BOX_X, bcy, BOX_Z1), (0.17, bl + 0.1, 0.17), 'trim', p=0.5, seg=10, ring=6))
        body.append(rbox((sx * BOX_X, bcy, BOX_Z0 + 0.04), (0.17, bl + 0.1, 0.17), 'trim', p=0.5, seg=10, ring=6))
        # gold pinstripe along the bottom of each side
        body.append(box((sx * (BOX_X + 0.004), bcy, BOX_Z0 + 0.32), (0.012, bl - 0.2, 0.07), 'gold', bevel=0))
    for z in (BOX_Z0 + 0.04, BOX_Z1):
        body.append(rbox((0, BOX_Y0, z), (BOX_X * 2, 0.17, 0.17), 'trim', p=0.5, seg=10, ring=6))
        body.append(rbox((0, BOX_Y1, z), (BOX_X * 2, 0.17, 0.17), 'trim', p=0.5, seg=10, ring=6))
    # ---- livery: emblem + name on both sides, small name on the cab doors
    for face, sx in (('+x', 1), ('-x', -1)):
        em = pine_emblem(0.62)
        decal_xform(em, face, BOX_X, -0.55, 2.5)
        body.append(em)
        t1 = text_mesh('PINECREST', FONT_BOLD, 0.66, 'trim', 0.0, max_w=2.75)
        decal_xform(t1, face, BOX_X, 1.95 if sx > 0 else 1.95, 2.72)
        body.append(t1)
        t2 = text_mesh('F R E I G H T', FONT_BOLD, 0.34, 'gold', 0.0, max_w=2.2)
        decal_xform(t2, face, BOX_X, 1.95, 2.12)
        body.append(t2)
        t3 = text_mesh('Fresh to your door since 1952', FONT_HAND, 0.2, 'trim', 0.0, max_w=2.5, res=1)
        decal_xform(t3, face, BOX_X, 1.95, 1.72)
        body.append(t3)
        t4 = text_mesh('PINECREST', FONT_BOLD, 0.15, 'trim', 0.0, max_w=0.9)
        decal_xform(t4, face, CAB_X + 0.004, -2.72, 1.62)
        body.append(t4)
    # ---- under the box: fuel tank, battery box, side guard rails, rear fenders, mud flaps
    body.append(cyl((0.82, -0.7, 0.78), 0.3, 1.2, 'metal', seg=16, rot=(90, 0, 0), bevel=0.05))
    body.append(box((-0.82, -0.7, 0.8), (0.5, 0.8, 0.5), 'dark', bevel=0.05))
    for sx in (-1, 1):
        for z in (0.62, 0.9):
            body.append(cyl_between((sx * 1.18, -1.35, z), (sx * 1.18, 1.45, z), 0.04, 'dark', 8))
        for y in (-1.2, 1.3):   # guard-rail brackets back to the chassis
            body.append(box((sx * 0.92, y, 0.76), (0.56, 0.08, 0.08), 'dark', bevel=0.015))
            body.append(box((sx * 1.18, y, 0.76), (0.06, 0.08, 0.36), 'dark', bevel=0.015))
        body.append(wheel_arch(sx * 1.0, REAR_AX, TW_R, TW_R + 0.12, 0.56, 0.05, 'dark', 0, 180))
        body.append(rbox((sx * 1.0, REAR_AX + 0.7, 0.58), (0.56, 0.05, 0.62), 'rubber', p=0.4, seg=10, ring=6))
        star = flat_poly(T.star_pts(0.09, 0.04, 5, 90), 0.008, 'gold')
        decal_xform(star, '+y', REAR_AX + 0.725, sx * 1.0, 0.62)
        body.append(star)
        body.append(cyl_between((sx * 0.6, REAR_AX + 0.7, 0.9), (sx * 1.2, REAR_AX + 0.7, 0.9), 0.025, 'metal', 6))
    # rear bumper / under-run bar with reflector stripes, licence plate
    body.append(box((0, BOX_Y1 + 0.1, 0.7), (2.3, 0.18, 0.2), 'dark', bevel=0.05))
    for k in range(8):
        body.append(box((-1.0 + k * 0.285, BOX_Y1 + 0.195, 0.7), (0.14, 0.012, 0.12), 'tail' if k % 2 == 0 else 'trim', bevel=0))
    body.append(box((0, BOX_Y1 + 0.2, 0.92), (0.5, 0.02, 0.24), 'trim', bevel=0.01))
    plate = text_mesh('PNC 1952', FONT_BOLD, 0.11, 'paint2', 0.0, max_w=0.42)
    decal_xform(plate, '+y', BOX_Y1 + 0.21, 0.0, 0.92)
    body.append(plate)
    # door hinges + rear frame lock keepers
    for sx in (-1, 1):
        for z in (BOX_Z0 + 0.4, bcz, BOX_Z1 - 0.4):
            body.append(rbox((sx * 1.19, BOX_Y1 + 0.1, z), (0.1, 0.1, 0.14), 'metal', p=0.5, seg=8, ring=4))

    # ---- lamps (separate nodes so the game can light them up)
    head = []
    for sx in (-1, 1):
        head.append(cyl((sx * 0.84, -3.98, 1.06), 0.16, 0.04, 'lamp', seg=16, rot=(90, 0, 0)))
    head_ob = T.join(head, 'lamps-head')
    tail = []
    for sx in (-1, 1):
        tail.append(rbox((sx * 0.98, BOX_Y1 + 0.2, 0.95), (0.3, 0.06, 0.2), 'tail', p=0.45, seg=10, ring=6))
    tail_ob = T.join(tail, 'lamps-tail')
    amber = []
    for sx in (-1, 1):
        amber.append(rbox((sx * 0.62, BOX_Y1 + 0.2, 0.95), (0.16, 0.06, 0.16), 'amber', p=0.45, seg=10, ring=6))
        amber.append(rbox((sx * 1.08, -3.96, 1.42), (0.22, 0.08, 0.12), 'amber', p=0.45, seg=10, ring=6))
        amber.append(rbox((sx * BOX_X, BOX_Y1 + 0.06, BOX_Z1 + 0.05), (0.12, 0.08, 0.1), 'amber', p=0.45, seg=8, ring=6))
    for x in (-0.35, 0.0, 0.35):
        amber.append(rbox((x, -3.15, 3.06), (0.16, 0.08, 0.07), 'amber', p=0.45, seg=8, ring=6))
    amber_ob = T.join(amber, 'lamps-amber')

    body_ob = T.join(body, 'body')
    T.sharp(body_ob, 40)

    # ---- rear barn doors, hinged at the box corners (origin = hinge)
    doors = []
    for sx, nm in ((1, 'door-left'), (-1, 'door-right')):
        hx = sx * (BOX_X - 0.07)
        dw = BOX_X - 0.07 - 0.01
        hz0, hz1 = BOX_Z0 + 0.1, BOX_Z1 - 0.1
        dzc = (hz0 + hz1) / 2
        dh = hz1 - hz0
        hy = BOX_Y1 + 0.11
        parts = [box((-sx * dw / 2, 0, dzc), (dw, 0.07, dh), 'box', bevel=0.025)]
        for z in (hz0 + 0.45, dzc, hz1 - 0.45):
            parts.append(box((-sx * dw / 2, 0.045, z), (dw - 0.12, 0.03, 0.09), 'trim', bevel=0.01))
        for f in (0.32, 0.72):   # lock rods
            parts.append(cyl((-sx * dw * f, 0.075, dzc), 0.028, dh + 0.08, 'metal', seg=8))
            parts.append(rbox((-sx * dw * f, 0.1, dzc - 0.25), (0.08, 0.06, 0.24), 'metal', p=0.5, seg=8, ring=4))
            parts.append(rbox((-sx * dw * f, 0.11, dzc - 0.38), (0.06, 0.12, 0.05), 'dark', p=0.5, seg=8, ring=4))
        for k in range(4):   # reflector tape
            parts.append(box((-sx * (0.1 + k * 0.26), 0.04, hz0 + 0.12), (0.13, 0.012, 0.1), 'tail' if k % 2 == 0 else 'trim', bevel=0))
        d = T.join(parts, nm)
        d.location = (hx, hy, 0)
        doors.append(d)

    wheels = []
    for nm, x, y, W in (('wheel-front-left', TRACK, FRONT_AX, 0.36), ('wheel-front-right', -TRACK, FRONT_AX, 0.36),
                        ('wheel-back-left', TRACK, REAR_AX, 0.52), ('wheel-back-right', -TRACK, REAR_AX, 0.52)):
        wheels.append(T.make_wheel(nm, (x, y, TW_R), TW_R, W, 'rim', lugs=6))
    marks = [T.empty('mark-bed-front', (0, BOX_Y0 + 0.25, BOX_Z0 + 0.14)),
             T.empty('mark-bed-rear', (0, BOX_Y1 - 0.15, BOX_Z0 + 0.14))]
    objs = [body_ob] + doors + wheels + [head_ob, tail_ob, amber_ob] + marks
    meshes = [o for o in objs if o.type == 'MESH']
    print('[trucks] truck tris body=%d doors=%s wheels=%s lamps=%d total=%d' % (
        T.tris(body_ob), [T.tris(d) for d in doors], [T.tris(w) for w in wheels],
        T.tris(head_ob) + T.tris(tail_ob) + T.tris(amber_ob), sum(T.tris(o) for o in meshes)))
    return objs


# ====================================================================== Frost County Sheriff cruiser
PW_R = 0.4
P_FRONT = -1.5
P_REAR = 1.42
P_TRACK = 0.84


def build_police():
    T.reset()
    body = []
    low = rbox((0, 0, 0.8), (1.92, 4.75, 0.74), 'paint2', p=0.28, seg=28, ring=12)

    def low_def(v):
        if v.y < -1.1 and v.z > 0.8:          # hood dips toward the nose
            v.z -= (-v.y - 1.1) * 0.09 * min(1.0, (v.z - 0.8) / 0.37)
        if v.y > 1.4 and v.z > 0.8:           # trunk lid a touch lower
            v.z -= (v.y - 1.4) * 0.05 * min(1.0, (v.z - 0.8) / 0.37)
        return v
    T.deform(low, low_def)
    # white doors (classic two-tone)
    T.paint_faces(low, 'paint', lambda c, n: abs(c.y) < 1.02 and n.z < 0.8 and c.z > 0.5)
    body.append(low)
    gh = rbox((0, 0.3, 1.43), (1.72, 2.35, 0.66), 'paint', p=0.33, seg=40, ring=22)

    def gh_def(v):
        t = max(0.0, min(1.0, (v.z - 1.1) / 0.66))
        v.x *= 1.0 - 0.13 * t
        if v.y < 0.3:
            v.y += t * 0.62 * min(1.0, (0.3 - v.y) / 0.9)
        else:
            v.y -= t * 0.4 * min(1.0, (v.y - 0.3) / 0.9)
        return v
    T.deform(gh, gh_def)
    body.append(gh)
    zl, zh = 1.24, 1.68
    body.append(T.skin_copy(gh, 'glass', lambda c, n: n.y < -0.3 and zl < c.z < zh and abs(c.x) < 0.6, 1.01))
    body.append(T.skin_copy(gh, 'glass', lambda c, n: n.y > 0.3 and zl < c.z < zh and abs(c.x) < 0.58, 1.01))
    body.append(T.skin_copy(gh, 'glass', lambda c, n: abs(n.x) > 0.6 and zl < c.z < zh - 0.1 and
                            (-0.12 < c.y < 0.2 or 0.42 < c.y < 0.95), 1.01))
    # light bar
    body.append(rbox((0, 0.12, 1.79), (1.4, 0.34, 0.09), 'dark', p=0.4, seg=14, ring=6))
    body.append(rbox((0, 0.12, 1.88), (0.2, 0.28, 0.12), 'trim', p=0.4, seg=10, ring=6))
    # push bar
    for sx in (-1, 1):
        body.append(tube([(sx * 0.42, -2.25, 0.45), (sx * 0.42, -2.62, 0.5), (sx * 0.42, -2.62, 1.0), (sx * 0.42, -2.4, 1.07)], 0.045, 'dark', 8))
    body.append(cyl_between((-0.55, -2.62, 0.98), (0.55, -2.62, 0.98), 0.05, 'dark', 8))
    body.append(cyl_between((-0.55, -2.62, 0.68), (0.55, -2.62, 0.68), 0.05, 'dark', 8))
    body.append(rbox((0, -2.64, 0.83), (0.7, 0.06, 0.2), 'rubber', p=0.4, seg=10, ring=6))
    # bumpers, grille, plate
    body.append(rbox((0, -2.36, 0.56), (1.96, 0.26, 0.26), 'dark', p=0.35, seg=16, ring=8))
    body.append(rbox((0, 2.36, 0.58), (1.96, 0.24, 0.24), 'dark', p=0.35, seg=16, ring=8))
    body.append(rbox((0, -2.36, 0.84), (0.95, 0.06, 0.22), 'dark', p=0.4, seg=12, ring=6))
    for z in (0.79, 0.89):
        body.append(cyl_between((-0.42, -2.39, z), (0.42, -2.39, z), 0.018, 'metal', 6))
    body.append(box((0, 2.45, 0.78), (0.46, 0.02, 0.18), 'trim', bevel=0.01))
    pl = text_mesh('FROST 7', FONT_BOLD, 0.1, 'paint2', 0.0, max_w=0.38)
    decal_xform(pl, '+y', 2.46, 0, 0.78)
    body.append(pl)
    rt = text_mesh('SHERIFF', FONT_BOLD, 0.15, 'gold', 0.0, max_w=0.8)
    decal_xform(rt, '+y', 2.375, 0, 1.0)
    body.append(rt)
    # wheel arches, mirrors, spotlight, antenna, door seams + handles
    for sx in (-1, 1):
        for y in (P_FRONT, P_REAR):
            body.append(wheel_arch(sx * 0.93, y, PW_R, PW_R + 0.08, 0.14, 0.045, 'paint2', 5, 175, 12))
        body.append(rbox((sx * 0.98, -0.45, 1.2), (0.16, 0.08, 0.12), 'dark', p=0.45, seg=10, ring=6))
        body.append(rbox((sx * 1.05, -0.47, 1.2), (0.12, 0.06, 0.1), 'paint', p=0.45, seg=10, ring=6))
        for y in (-1.02, 0.12, 1.02):
            body.append(box((sx * 0.955, y, 0.82), (0.015, 0.018, 0.56), 'dark', bevel=0))
        for y in (-0.15, 0.95):
            body.append(rbox((sx * 0.96, y, 1.03), (0.03, 0.16, 0.05), 'metal', p=0.5, seg=8, ring=4))
    body.append(cyl((0.82, -0.56, 1.32), 0.06, 0.16, 'metal', seg=10, rot=(90, 0, 0)))
    body.append(cyl_between((-0.5, 2.0, 1.12), (-0.5, 2.1, 1.75), 0.012, 'dark', 5))
    # livery: gold star on the front doors, SHERIFF + FROST COUNTY on the back doors
    for face, sx in (('+x', 1), ('-x', -1)):
        st = T.join([flat_poly(T.star_pts(0.25, 0.14, 6, 90), 0.01, 'gold')] +
                    [T.xform(flat_poly(T.circle_pts(0.035, 8), 0.012, 'gold'), (math.cos(math.radians(90 + 60 * k)) * 0.26, math.sin(math.radians(90 + 60 * k)) * 0.26, 0)) for k in range(6)] +
                    [flat_poly(T.circle_pts(0.08, 16), 0.014, 'paint2')], 'star')
        decal_xform(st, face, 0.955, -0.45, 0.8)
        body.append(st)
        t1 = text_mesh('SHERIFF', FONT_BOLD, 0.2, 'paint2', 0.0, max_w=0.82)
        decal_xform(t1, face, 0.955, 0.58, 0.76)
        body.append(t1)
        t2 = text_mesh('FROST COUNTY', FONT_BOLD, 0.1, 'paint2', 0.0, max_w=0.8)
        decal_xform(t2, face, 0.955, 0.58, 0.95)
        body.append(t2)
    body_ob = T.join(body, 'body')

    head = T.join([rbox((sx * 0.66, -2.36, 0.9), (0.36, 0.06, 0.17), 'lamp', p=0.4, seg=12, ring=6) for sx in (-1, 1)], 'lamps-head')
    tail = T.join([rbox((sx * 0.7, 2.37, 0.92), (0.34, 0.06, 0.15), 'tail', p=0.4, seg=12, ring=6) for sx in (-1, 1)], 'lamps-tail')
    # +X = the car's left in the game: red on the left, blue on the right
    red = rbox((0.4, 0.12, 1.9), (0.5, 0.3, 0.16), 'red', p=0.4, seg=14, ring=8)
    red.name = 'lightbar-red'
    blue = rbox((-0.4, 0.12, 1.9), (0.5, 0.3, 0.16), 'blue', p=0.4, seg=14, ring=8)
    blue.name = 'lightbar-blue'
    wheels = []
    for nm, x, y in (('wheel-front-left', P_TRACK, P_FRONT), ('wheel-front-right', -P_TRACK, P_FRONT),
                     ('wheel-back-left', P_TRACK, P_REAR), ('wheel-back-right', -P_TRACK, P_REAR)):
        wheels.append(T.make_wheel(nm, (x, y, PW_R), PW_R, 0.3, 'dark', hub_m='metal', lugs=5, lug_m='metal'))
    objs = [body_ob, red, blue, head, tail] + wheels
    print('[trucks] police tris body=%d total=%d' % (T.tris(body_ob), sum(T.tris(o) for o in objs)))
    return objs


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    truck_glb = os.path.join(GLB_DIR, 'pinecrest_truck.glb')
    police_glb = os.path.join(GLB_DIR, 'sheriff_cruiser.glb')
    if 'render' not in argv:
        T.export_glb(build_truck(), truck_glb)
        T.export_glb(build_police(), police_glb)
    if 'norender' not in argv:
        T.render(truck_glb, os.path.join(RENDER_DIR, 'truck_front.png'), cam_dir=(1.0, -1.2, 0.5))
        T.render(truck_glb, os.path.join(RENDER_DIR, 'truck_back.png'), cam_dir=(-0.9, 1.3, 0.6))
        T.render(police_glb, os.path.join(RENDER_DIR, 'police_front.png'), cam_dir=(1.0, -1.2, 0.55))
        T.render(police_glb, os.path.join(RENDER_DIR, 'police_back.png'), cam_dir=(-1.0, 1.1, 0.6))
    if 'closeups' in argv:
        T.render(police_glb, os.path.join(RENDER_DIR, 'police_close.png'), cam_dir=(0.5, -1.0, 0.7), fit=0.32, center=(0, -0.3, 1.4), res=(1000, 750))
        T.render(truck_glb, os.path.join(RENDER_DIR, 'truck_close.png'), cam_dir=(1.0, -0.6, 0.35), fit=0.35, center=(1.0, -2.6, 1.6), res=(1000, 750))


main()
