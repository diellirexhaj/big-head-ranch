"""Big Head Ranch - builds the cabin interior of every drivable car.

Usage:  blender -b --factory-startup -P build_interiors.py -- [type ...] [--no-render]

Per type it writes  assets/models/car_interiors/<type>.glb  (objects: static, glow, dome, wheel,
needle_speed, needle_fuel, [needle_rev]) and one entry in  assets/models/car_interiors/interiors.json
(where the wheel is, how the needles sweep, where the roof lamp hangs, body faces the game must cut away).
Check pictures go to art_src/renders/car_interiors/<type>_*.png - LOOK at them after every change.

A NEW CAR TYPE: add a row to bodies.BODIES, run measure_cabins.py, then write a `spec_<type>` here from the
few numbers that matter (seat rows come from the game, the rest from the measurement): wall, floor, sill,
roof, windscreen base / top, where the dashboard face stands, the wheel.  `base_spec` fills in the rest.
"""
import bpy, sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bodies as B
import render_util as R
import intlib as L
import parts as P
from parts import Spec
from intlib import hexc, mix, X, Y, Z
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

CAB = json.load(open(os.path.join(B.HERE, 'cabins.json'), 'r', encoding='utf-8'))


# ------------------------------------------------------------------------------------ measuring helpers
class Body:
    def __init__(self, vtype):
        self.root, self.meshes = B.load_body(vtype)
        verts, tris, glass = B.body_tris(self.meshes)
        self.bvh = BVHTree.FromPolygons(verts, tris)

    def cast(self, o, d, far=6.0):
        h = self.bvh.ray_cast(Vector(o), Vector(d), far)
        return h[3] if h[0] is not None else None

    def wall_at(self, y, z):
        h = self.cast((0.0, y, z), (-1, 0, 0))
        return h if h is not None else 9.0

    def roof_flat(self, s, x=0.3):
        """[y0, y1] of the level part of the roof over the cabin."""
        ys = []
        y = s.back_y
        while y < s.ws_top[0] + 0.3:
            h = self.cast((x, y, s.drv[2] + 0.35), (0, 0, 1))
            if h is not None and s.drv[2] + 0.35 + h >= s.roof - 0.035:
                ys.append(y)
            y += 0.04
        return (min(ys), max(ys)) if ys else (s.drv[1] - 0.3, s.drv[1] + 0.2)

    def hood_z(self, y):
        h = self.cast((0.3, y, 0.95), (0, 0, 1))
        return 0.95 + h if h is not None else 9.0

    def tubs(self, s):
        """Wheel housings that reach into the cabin: [y0, y1, inner x, top z, [(y, top z) ...]]."""
        out = []
        fz = s.floor
        zt = fz + 0.14
        ys = [s.back_y + 0.02 + i * 0.04 for i in range(int((s.firewall_y - s.back_y) / 0.04))]
        full = s.wall - 0.1   # flanks and skirts lean in 5-10 cm; a wheel housing reaches in 25 cm and more
        run = None
        for y in ys + [None]:
            x = self.wall_at(y, zt) if y is not None else 9.0
            if y is not None and x < full - 0.06:
                if run is None:
                    run = [y, y, x, []]
                run[1] = y
                run[2] = min(run[2], x)
                top = zt
                while top < s.sill and self.wall_at(y, top) < full - 0.06:
                    top += 0.02
                run[3].append((y, top + 0.02))
            elif run is not None:
                prof = [(run[3][0][0] - 0.04, fz + 0.02)] + run[3] + [(run[3][-1][0] + 0.05, run[3][-1][1])]
                out.append([run[0] - 0.04, run[1] + 0.05, run[2] - 0.012, max(p[1] for p in run[3]), prof])
                run = None
        return out


def base_spec(vtype, body, **kw):
    c = CAB[vtype]
    g = c['glass']
    seats = [B.game_to_b(p) for p in B.BODIES[vtype][2]]
    drv = seats[0]
    s = Spec()
    s.vtype = vtype
    s.drv = (drv.x, drv.y, drv.z)
    s.front_xs = [p.x for p in seats if abs(p.y - drv.y) < 0.05]
    s.sill = g['side']['z'][0] if 'side' in g else drv.z + 0.45
    s.roof = c['seats'][0]['roof'][5][1] if c['seats'][0]['roof'][5][1] else drv.z + 1.2
    s.ws_base = (g['front']['base_y'][1], g['front']['z'][0]) if 'front' in g else (drv.y + 0.9, s.sill)
    s.ws_top = (g['front']['top_y'][0], g['front']['z'][1]) if 'front' in g else (drv.y + 0.4, s.roof - 0.1)
    s.ws_top_hx = g['front']['top_x_half'] if 'front' in g else 0.55
    s.floor = drv.z - 0.44
    s.firewall_y = s.ws_base[0] + 0.01
    s.dash_top = s.ws_base[1] - 0.015
    s.dash_h = 0.30
    s.toe = 0.24
    s.back_y = drv.y - 0.6
    # the door: from just behind the side window to its front edge
    if 'side' in g:
        s.door_y = (max(g['side']['base_y'][0] - 0.06, drv.y - 0.32), g['side']['base_y'][1] + 0.0)
    else:
        s.door_y = (drv.y - 0.3, drv.y + 0.65)
    s.wheel_r = 0.19
    s.wheel_tilt = 26.0
    s.wheel_c = (drv.x, drv.y + 0.4, drv.z + 0.33)
    s.manual = True
    s.worn = 0.0
    # tones: a calm three-tone cabin unless the car says otherwise
    s.c_dark = hexc('#2b2c31')
    s.c_floor = hexc('#26272b')
    s.c_mat = hexc('#1f2023')
    s.c_face = hexc('#3a3c44')
    s.c_pad = hexc('#2a2b30')
    s.c_panel = hexc('#17181b')
    s.c_dial = hexc('#ece6d2')
    s.c_tick = hexc('#22232a')
    s.c_needle = hexc('#e0452f')
    s.c_bezel = hexc('#8f9399')
    s.c_metal = hexc('#b4b8bd')
    s.c_knob = hexc('#e6dcc2')
    s.c_rim = hexc('#25262a')
    s.c_horn = hexc('#3a3c44')
    s.c_accent = hexc('#c8372d')
    s.c_column = hexc('#33353b')
    s.c_seat = hexc('#5a5f6b')
    s.c_door = hexc('#3a3c44')
    s.c_roll = hexc('#2a2b30')
    s.c_insert = hexc('#5a5f6b')
    s.c_head = hexc('#c9c4b4')
    s.c_visor = hexc('#bdb8a8')
    # a short nose: the dashboard moves toward the driver and tucks in under the scuttle
    gap = s.ws_base[0] - drv.y
    s.face_y = drv.y + max(0.44, min(0.6, gap - 0.14))
    s.update(kw)
    if 'firewall_y' not in kw:
        s.firewall_y = max(s.ws_base[0] + 0.01, s.face_y + 0.2)
    if s.firewall_y > s.ws_base[0] + 0.02 and 'dash_top' not in kw:
        s.dash_top = min(s.dash_top, body.hood_z(s.firewall_y - 0.02) - 0.035)
    if 'wheel_c' not in kw:
        s.wheel_c = (drv.x, drv.y + max(0.3, min(0.4, s.face_y - drv.y - 0.12)), drv.z + 0.33)
    # the side wall, measured: full width at the door, narrower low down
    s.wall = min(body.wall_at(s.drv[1], s.sill - 0.1), body.wall_at(s.drv[1], s.drv[2] + 0.2)) - 0.012
    s.tubs = body.tubs(s)
    return s


def wall_profile(body, s):
    """Inner half width of the body at the door for a ladder of heights (flanks, skirts and sills lean in)."""
    out = []
    z = s.floor
    while z < s.sill + 0.001:
        zz = min(z + 0.01, s.sill - 0.01)
        x = min(body.wall_at(s.drv[1] + dy, zz) for dy in (-0.25, -0.1, 0.05, 0.2, 0.35))
        out.append((z, min(x - 0.012, s.wall)))
        z += 0.03
    return out


# ------------------------------------------------------------------------------------ the cars
def spec_bramble(body):
    """Bramble Ranchhand Pickup: an old, honest ranch truck. Saddle vinyl bench worn pale where the driver
    slides in, a painted metal dash, three-spoke wheel with a column shift, a thermos, a plaid blanket."""
    s = base_spec('bramble', body,
                  floor=0.37, back_y=-0.37, face_y=0.9, dash_h=0.3, toe=0.25, tunnel=0.07, tunnel_w=0.15,
                  wheel_r=0.2, wheel_tilt=30.0, wheel_c=(-0.45, 0.71, 1.125), column_len=0.3, worn=1.0, manual=True,
                  gauge_dz=-0.098, gauge_tilt=16.0, pod_w=0.2, pod_h=0.07,
                  c_seat=hexc('#8c5a3a'), c_seat_worn=hexc('#b98a5e'), c_seat_shell=hexc('#3a2e29'),
                  c_face=hexc('#b9b28f'), c_pad=hexc('#3b302b'), c_pod=hexc('#cfc8a6'), c_dark=hexc('#3a2e29'),
                  c_door=hexc('#b9b28f'), c_roll=hexc('#a8a181'), c_insert=hexc('#8c5a3a'), dash_speaker=True,
                  c_floor=hexc('#2a2623'), c_mat=hexc('#1d1b1a'), c_rim=hexc('#2c231f'), c_horn=hexc('#cfc8a6'),
                  c_column=hexc('#b9b28f'), c_head=hexc('#d6cfb6'), c_visor=hexc('#c9c1a6'), c_accent=hexc('#3f7a55'),
                  c_knob=hexc('#ece4cc'), c_bezel=hexc('#aeb1b3'))
    return s


def build_bramble(b, s, body):
    P.floor(b, s)
    P.pedals(b, s)
    P.dash(b, s)
    P.binnacle(b, s, 'twin')
    P.steering(b, s, 'truck')
    top = s.dash_top
    P.radio(b, s, 0.02, top - 0.105, w=0.2, h=0.06)
    P.heater(b, s, 0.02, top - 0.2)
    P.glovebox(b, s, 0.47, top - 0.14, w=0.36, h=0.13)
    # grab handle for the passenger
    F = P.face_frame(s, 0.47, top - 0.045)
    with b.at(F):
        b.tube([(-0.09, 0, 0.0), (-0.08, 0, 0.03), (0.08, 0, 0.03), (0.09, 0, 0.0)], 0.008, s.c_metal, n=5)
    # CB radio hung under the dash, its handset on a hook
    zb = top - s.dash_h - 0.03
    b.rbox(0.06, 0.26, s.face_y + 0.07, s.face_y + 0.2, zb - 0.055, zb, hexc('#232427'), b=0.008)
    b.cyl((0.1, s.face_y + 0.07, zb - 0.028), (0.1, s.face_y + 0.05, zb - 0.028), 0.012, s.c_metal, n=6)
    b.rbox(0.19, 0.24, s.face_y + 0.062, s.face_y + 0.07, zb - 0.045, zb - 0.012, hexc('#e8b04a'), b=0.001)
    b.rbox(0.275, 0.315, s.face_y + 0.075, s.face_y + 0.115, zb - 0.085, zb - 0.01, hexc('#2e2f33'), b=0.008)
    b.tube([(0.295, s.face_y + 0.1, zb - 0.085), (0.3, s.face_y + 0.12, zb - 0.14), (0.25, s.face_y + 0.15, zb - 0.12), (0.2, s.face_y + 0.18, zb - 0.05)], 0.004, hexc('#232427'), n=4)
    # the bench, a strip of tape over a split, the folded blanket in the middle
    P.bench(b, s, -0.8, 0.8, s.drv[1], s.drv[2], lean=13.0, H=0.5, worn=1.0)
    sx, sy, sz = s.drv
    b.poly([(sx + 0.13, sy + 0.1, sz + 0.004), (sx + 0.2, sy + 0.09, sz + 0.004), (sx + 0.215, sy + 0.25, sz + 0.012), (sx + 0.145, sy + 0.26, sz + 0.012)], hexc('#9b9d9f'), Z)
    P.blanket(b, -0.15, 0.15, sy - 0.1, sy + 0.16, sz - 0.012)
    for sd in (-1, 1):
        P.door(b, s, sd, s.door_y[0], s.door_y[1], crank=True)
        P.door(b, s, sd, s.back_y, s.door_y[0], bare=True)
        P.door(b, s, sd, s.door_y[1], s.firewall_y - 0.02, bare=True)
    P.back_wall(b, s, s.back_y, 1.41, shelf=0.0)
    # behind the bench: a red tool box and a coil of rope
    b.rbox(0.2, 0.62, s.back_y + 0.03, s.back_y + 0.22, s.floor, s.floor + 0.2, hexc('#a8382c'), b=0.012)
    b.rbox(0.19, 0.63, s.back_y + 0.02, s.back_y + 0.23, s.floor + 0.2, s.floor + 0.235, hexc('#8f2f25'), b=0.01)
    b.tube([(0.33, s.back_y + 0.125, s.floor + 0.235), (0.33, s.back_y + 0.125, s.floor + 0.27), (0.49, s.back_y + 0.125, s.floor + 0.27), (0.49, s.back_y + 0.125, s.floor + 0.235)], 0.008, s.c_metal, n=4)
    with b.at(P.tr(-0.4, s.back_y + 0.15, s.floor + 0.03) @ P.rot_x(90)):
        b.torus(0.11, 0.022, hexc('#c9a86a'), nseg=10, nring=4)
        b.torus(0.105, 0.02, hexc('#b8975b'), nseg=10, nring=4)
    # floor lever for the four-wheel drive
    P.gear_lever(b, s, 0.07, sy + 0.5, s.floor + s.tunnel, h=0.27, lean=(0.03, -0.08), boot=0.045, knob=hexc('#1d1b1a'))
    P.headliner(b, s, -0.1, 0.5, 0.55)
    P.visors(b, s)
    P.mirror(b, s, hang='tree')
    # the thermos on the dash, by the windscreen on the passenger side
    P.thermos(b, 0.2, s.face_y + 0.16, top + 0.002)
    # a pair of work gloves tossed on the dash
    b.rbox(0.5, 0.62, s.face_y + 0.11, s.face_y + 0.2, top + 0.002, top + 0.03, hexc('#c9a45c'), b=0.012)
    b.rbox(0.56, 0.69, s.face_y + 0.15, s.face_y + 0.23, top + 0.004, top + 0.036, hexc('#b8934f'), b=0.012)


def spec_bramble_worn(body):
    """Grandpa's Ranchhand: the same Bramble cab after forty winters - sun-bleached vinyl split to the foam and
    taped, paint on the dash rubbed through to rust, a cracked dash pad, straw on the floor, his felt hat on the
    bench, an enamel mug by the thermos, a horseshoe for luck and an old photo tucked in the visor."""
    s = spec_bramble(body)
    s.update(dict(c_seat=hexc('#9c6d4c'), c_seat_worn=hexc('#d0a97c'), c_seat_shell=hexc('#3d322c'),
                  c_face=hexc('#a8a084'), c_door=hexc('#a8a084'), c_roll=hexc('#948d72'), c_column=hexc('#a8a084'),
                  c_pad=hexc('#40342d'), c_head=hexc('#c5bb9c'), c_visor=hexc('#b9af90'), c_insert=hexc('#8d6448'),
                  c_floor=hexc('#2d2825'), c_mat=hexc('#3b322b'), c_pod=hexc('#c4bc98'), c_horn=hexc('#c4bc98')))
    return s


def _rust(b, F, x, y, r, seed, facing=Z):
    """A rubbed-through patch of paint in a frame F: rust brown with a darker heart (flat, a hair off the face)."""
    import random
    rnd = random.Random(seed)
    for k, (col, rr, lift) in enumerate(((hexc('#8b4e2c'), r, 0.0007), (hexc('#62331f'), r * 0.5, 0.0012))):
        n = 7
        pts = []
        for i in range(n):
            a = 2.0 * math.pi * i / n + rnd.uniform(-0.25, 0.25)
            d = rr * rnd.uniform(0.6, 1.1)
            pts.append((x + math.cos(a) * d * 1.4, y + math.sin(a) * d, lift))
        with b.at(F):
            b.poly(pts, col, facing, plain=True)


def build_bramble_worn(b, s, body):
    build_bramble(b, s, body)
    sx, sy, sz = s.drv
    top = s.dash_top
    # rust where knees and boots rubbed the painted dash for forty years
    for i, (x, z, r) in enumerate(((-0.72, top - 0.2, 0.045), (-0.56, top - 0.26, 0.026), (-0.2, top - 0.25, 0.03), (0.66, top - 0.22, 0.05), (0.52, top - 0.27, 0.024), (0.3, top - 0.27, 0.026))):
        _rust(b, P.face_frame(s, x, z), 0.0, 0.0, r, 40 + i)
    # ... and on the back wall of the cab, low down
    for i, (x, z, r) in enumerate(((-0.62, s.floor + 0.12, 0.035), (0.7, s.floor + 0.3, 0.025))):
        _rust(b, P.frame((x, s.back_y + 0.0015, z), X, Z), 0.0, 0.0, r, 60 + i, facing=Z)
    # the dash pad cracked by the sun, one crack taped over
    fy, fw = s.face_y, s.firewall_y

    def pad_z(y):
        return top + 0.004 - max(0.0, (y - (fy + 0.085))) / max(fw - fy - 0.085, 0.05) * 0.019 + 0.0018
    for x0, pts in ((-0.62, [(0.0, 0.07), (0.03, 0.11), (0.012, 0.15), (0.05, 0.2)]), (0.38, [(0.0, 0.08), (-0.03, 0.12), (0.01, 0.17)])):
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            ya, yb = fy + ay, fy + by
            b.poly([(x0 + ax - 0.002, ya, pad_z(ya)), (x0 + ax + 0.002, ya, pad_z(ya)), (x0 + bx + 0.002, yb, pad_z(yb)), (x0 + bx - 0.002, yb, pad_z(yb))],
                   hexc('#a99a86'), Z, plain=True)
    yt0, yt1 = fy + 0.1, fy + 0.155
    b.poly([(-0.645, yt0, pad_z(yt0) + 0.0006), (-0.565, yt0 - 0.008, pad_z(yt0) + 0.0006), (-0.555, yt1 - 0.008, pad_z(yt1) + 0.0006), (-0.635, yt1, pad_z(yt1) + 0.0006)],
           hexc('#9b9d9f'), Z, plain=True)

    # the driver's cushion split along a pleat, yellow foam showing, a second strip of tape across it
    def cush_z(y):
        return sz + 0.004 + (y - (sy + 0.09)) * (0.008 / 0.16) + 0.001
    x0 = sx - 0.09
    split = [(x0, sy + 0.03), (x0 + 0.012, sy + 0.09), (x0 + 0.004, sy + 0.15), (x0 + 0.014, sy + 0.21)]
    for (ax, ay), (bx, by) in zip(split, split[1:]):
        b.poly([(ax - 0.007, ay, cush_z(ay)), (ax + 0.007, ay, cush_z(ay)), (bx + 0.007, by, cush_z(by)), (bx - 0.007, by, cush_z(by))], hexc('#d9c27a'), Z, plain=True)
    ya, yb = sy + 0.11, sy + 0.16
    b.poly([(x0 - 0.06, ya, cush_z(ya) + 0.002), (x0 + 0.07, ya + 0.01, cush_z(ya) + 0.002), (x0 + 0.068, yb + 0.01, cush_z(yb) + 0.002), (x0 - 0.062, yb, cush_z(yb) + 0.002)],
           hexc('#a4a6a8'), Z, plain=True)
    # straw tracked in on boots
    import random
    rnd = random.Random(7)
    for k in range(26):
        cx = rnd.uniform(-0.75, 0.75)
        cy = rnd.uniform(sy + 0.25, s.firewall_y - s.toe - 0.03)
        a = rnd.uniform(0, math.pi)
        ln = rnd.uniform(0.05, 0.11)
        dx, dy = math.cos(a) * ln * 0.5, math.sin(a) * ln * 0.5
        nx, ny = -math.sin(a) * 0.0035, math.cos(a) * 0.0035
        z = s.floor + 0.024 + (k % 3) * 0.0008
        b.poly([(cx - dx - nx, cy - dy - ny, z), (cx + dx - nx, cy + dy - ny, z), (cx + dx + nx, cy + dy + ny, z), (cx - dx + nx, cy - dy + ny, z)],
               hexc('#d8bd6a') if k % 2 else hexc('#c4a656'), Z, plain=True)
    # his felt hat on the bench, passenger side
    hx, hy, hz = 0.48, sy + 0.06, sz + 0.012
    felt, band = hexc('#7d5f43'), hexc('#3b2c22')
    b.cyl((hx, hy, hz), (hx, hy, hz + 0.012), 0.19, felt, r1=0.18, n=14)
    b.cyl((hx, hy, hz + 0.012), (hx, hy, hz + 0.042), 0.098, band, r1=0.096, n=12)
    b.cyl((hx, hy, hz + 0.042), (hx, hy, hz + 0.13), 0.096, mix(felt, (0, 0, 0), 0.06), r1=0.082, n=12)
    b.poly([(hx - 0.05, hy - 0.02, hz + 0.131), (hx + 0.05, hy - 0.02, hz + 0.131), (hx + 0.04, hy + 0.02, hz + 0.122), (hx - 0.04, hy + 0.02, hz + 0.122)],
           mix(felt, (0, 0, 0), 0.2), Z, plain=True)
    # enamel mug by the thermos (blue with a white rim) and a horseshoe for luck
    mx, my, mz = 0.32, s.face_y + 0.17, top + 0.002
    b.cyl((mx, my, mz), (mx, my, mz + 0.09), 0.038, hexc('#2f5f8a'), n=10)
    b.cyl((mx, my, mz + 0.084), (mx, my, mz + 0.092), 0.0395, hexc('#eeeae0'), n=10)
    b.tube([(mx + 0.036, my, mz + 0.07), (mx + 0.062, my, mz + 0.066), (mx + 0.062, my, mz + 0.026), (mx + 0.036, my, mz + 0.022)], 0.0065, hexc('#2f5f8a'), n=5)
    shoe = [(-0.62 + 0.045 * math.cos(math.radians(a)), s.face_y + 0.17 + 0.05 * math.sin(math.radians(a)), top - 0.003) for a in range(-40, 230, 30)]
    b.tube(shoe, 0.009, hexc('#77685c'), n=5)
    # a faded photo tucked into the driver's visor
    wy, wz = s.ws_top
    hxw = s.ws_top_hx
    vx = max(-hxw + 0.19, min(hxw - 0.19, s.front_xs[0] * 0.8))
    with b.at(P.tr(vx, wy - 0.035, wz - 0.012) @ P.rot_x(-28.0)):
        b.poly([(-0.035, -0.0092, -0.02), (0.035, -0.0092, -0.02), (0.035, -0.0092, -0.105), (-0.035, -0.0092, -0.105)], hexc('#ece4d0'), (0, -1, 0), plain=True)
        b.poly([(-0.028, -0.0096, -0.027), (0.028, -0.0096, -0.027), (0.028, -0.0096, -0.09), (-0.028, -0.0096, -0.09)], hexc('#8a9f93'), (0, -1, 0), plain=True)
        b.poly([(-0.01, -0.0098, -0.05), (0.01, -0.0098, -0.05), (0.012, -0.0098, -0.09), (-0.012, -0.0098, -0.09)], hexc('#6a5442'), (0, -1, 0), plain=True)
    # a sprig of holly on the dash for Christmas
    with b.at(P.tr(0.05, s.face_y + 0.14, top + 0.004)):
        for a, c in ((25, '#2f7d4b'), (-40, '#2a6f43'), (85, '#33864f')):
            with b.at(P.rot_z(a)):
                b.poly([(0, 0, 0.001), (0.014, 0.016, 0.004), (0.0, 0.05, 0.001), (-0.014, 0.016, 0.004)], hexc(c), Z)
        b.ball((0.004, 0.003, 0.007), 0.007, hexc('#c8372d'))
        b.ball((-0.006, 0.001, 0.006), 0.006, hexc('#c8372d'))


def spec_zephyr(body):
    """Zephyr GT Coupe: low and snug. Black cabin, bucket seats with a red centre stripe, three dials with the
    rev counter in the middle, a small thick wheel with a red top mark, a tall console with a short lever."""
    s = base_spec('zephyr', body,
                  floor=0.34, back_y=-0.52, face_y=0.62, dash_h=0.36, toe=0.3, tunnel=0.0,
                  wheel_r=0.165, rim_r=0.019, wheel_tilt=20.0, wheel_c=(-0.42, 0.44, 0.97), column_len=0.26, wheel_dish=0.04,
                  manual=True, dead_pedal=True, redline=True,
                  gauge_dz=-0.075, gauge_tilt=14.0, pod_w=0.2, pod_h=0.066,
                  c_seat=hexc('#383a42'), c_seat_shell=hexc('#222328'), c_face=hexc('#474a54'), c_pad=hexc('#2e3037'),
                  c_pod=hexc('#26272c'), c_dark=hexc('#2a2b31'), c_door=hexc('#474a54'), c_roll=hexc('#2e3037'),
                  c_insert=hexc('#5a5d68'), c_floor=hexc('#28292e'), c_mat=hexc('#1c1d20'), c_rim=hexc('#30323a'),
                  c_horn=hexc('#474a54'), c_column=hexc('#2e3037'), c_head=hexc('#585b66'), c_visor=hexc('#474a54'),
                  c_accent=hexc('#c8372d'), c_marker=hexc('#c8372d'), c_knob=hexc('#c9ccd0'), c_bezel=hexc('#8f9399'),
                  c_dial=hexc('#f1efe8'), c_dial_rev=hexc('#f1efe8'), c_metal=hexc('#a9adb3'))
    return s


def build_zephyr(b, s, body):
    P.floor(b, s)
    P.pedals(b, s)
    P.dash(b, s)
    P.binnacle(b, s, 'sport')
    P.steering(b, s, 'sport')
    top = s.dash_top
    sx, sy, sz = s.drv
    fz = s.floor
    P.vent_round(b, s, 0.1, top - 0.08)
    P.vent_round(b, s, -0.06, top - 0.08)
    P.vent_round(b, s, 0.66, top - 0.08)
    P.vent_round(b, s, -0.76, top - 0.08)
    P.radio(b, s, 0.02, top - 0.17, w=0.19, h=0.055)
    P.heater(b, s, 0.02, top - 0.245, n=2)
    P.glovebox(b, s, 0.44, top - 0.19, w=0.3, h=0.12)
    # tall centre console running back between the seats
    low = top - s.dash_h
    o = L.rounded([(s.back_y + 0.2, fz), (s.back_y + 0.2, sz + 0.03), (sy - 0.05, sz + 0.06), (sy + 0.3, sz + 0.075), (s.face_y + 0.03, low + 0.07),
                   (s.face_y + 0.12, low + 0.02), (s.face_y + 0.12, fz)], [0, 0.03, 0, 0.03, 0.02, 0, 0], 1)
    b.prism(o, -0.105, 0.105, s.c_face, bevel=0.016)
    P.gear_lever(b, s, 0.0, sy + 0.26, sz + 0.068, h=0.13, lean=(0.0, -0.02), boot=0.05, knob=s.c_metal)
    b.rbox(-0.075, 0.075, sy + 0.185, sy + 0.335, sz + 0.066, sz + 0.074, s.c_bezel, b=0.003)
    # handbrake
    with b.at(P.tr(0.05, sy - 0.02, sz + 0.06) @ P.rot_x(14)):
        b.rbox(-0.014, 0.014, -0.02, 0.17, 0.0, 0.026, s.c_dark, b=0.008)
        b.cyl((0, 0.17, 0.013), (0, 0.195, 0.013), 0.01, s.c_metal, n=6)
    # cup holder and armrest pad
    b.cyl((-0.045, sy + 0.08, sz + 0.058), (-0.045, sy + 0.08, sz + 0.064), 0.04, s.c_bezel, n=10)
    b.disc((-0.045, sy + 0.08, sz + 0.0645), Z, 0.033, hexc('#0e0f10'), n=10, plain=True)
    b.rbox(-0.09, 0.09, s.back_y + 0.22, sy - 0.1, sz + 0.03, sz + 0.075, s.c_seat, b=0.014)
    for x in s.front_xs:
        P.seat(b, s, x, sy, sz, w=0.5, kind='bucket', lean=20.0, H=0.6, accent=s.c_accent)
    for sd in (-1, 1):
        P.door(b, s, sd, s.door_y[0], s.door_y[1], speaker=True)
        P.door(b, s, sd, s.back_y, s.door_y[0], bare=True)
        P.door(b, s, sd, s.door_y[1], s.firewall_y - 0.02, bare=True)
    # rear deck behind the seats with a brace bar and a little fire extinguisher
    deck = 0.98
    o = [(s.back_y - 0.02, fz), (s.back_y, fz), (s.back_y, deck - 0.03), (s.back_y - 0.03, deck), (s.rear_y, deck + 0.24), (s.rear_y, fz)]
    P.span_prism(b, s, o, s.c_floor)
    b.tube([(-s.wall + 0.02, s.back_y - 0.14, deck + 0.1), (s.wall - 0.02, s.back_y - 0.14, deck + 0.1)], 0.018, s.c_accent, n=6)
    for xx in (-0.5, 0.5):
        b.cyl((xx, s.back_y - 0.3, deck + 0.1), (xx, s.back_y - 0.3, deck + 0.108), 0.075, s.c_bezel, n=10)
        b.disc((xx, s.back_y - 0.3, deck + 0.1085), (0, 0.25, 1), 0.06, hexc('#0e0f10'), n=10, plain=True)
    with b.at(P.tr(0.3, sy + 0.38, fz + 0.045) @ P.rot_z(12) @ P.rot_y(90)):
        b.cyl((0, 0, -0.1), (0, 0, 0.09), 0.04, hexc('#c8372d'), n=8)
        b.cyl((0, 0, 0.09), (0, 0, 0.12), 0.018, hexc('#22232a'), n=6)
    P.headliner(b, s, -0.8, 0.2, 0.55)
    P.visors(b, s, drop=20.0)
    P.mirror(b, s, hang='bauble')


def spec_hauler(body):
    """Hauler Box Van: a tall working cab. Grey plastic, blue cloth seats, a big flat wheel, the engine cover
    between the seats with a clipboard and a festive paper cup, a long bent gear lever, a parcel to deliver."""
    s = base_spec('hauler', body,
                  floor=0.4, back_y=0.36, face_y=1.4, dash_h=0.33, toe=0.2, tunnel=0.0,
                  wheel_r=0.215, wheel_tilt=40.0, wheel_c=(-0.45, 1.2, 1.2), column_len=0.3, wheel_dish=0.055, manual=True,
                  gauge_dz=-0.03, gauge_tilt=24.0, pod_w=0.21, pod_h=0.07,
                  c_seat=hexc('#5672a0'), c_seat_shell=hexc('#34373e'), c_face=hexc('#727783'), c_pad=hexc('#4d515c'),
                  c_pod=hexc('#3a3d45'), c_dark=hexc('#34373e'), c_door=hexc('#727783'), c_roll=hexc('#4d515c'),
                  c_insert=hexc('#5672a0'), c_floor=hexc('#36383d'), c_mat=hexc('#232428'), c_rim=hexc('#33363d'),
                  c_horn=hexc('#3a3d45'), c_column=hexc('#3a3d45'), c_head=hexc('#c2c3c0'), c_visor=hexc('#b3b4b1'),
                  c_accent=hexc('#e8b04a'), c_knob=hexc('#1d1e21'), c_bezel=hexc('#8f9399'))
    return s


def build_hauler(b, s, body):
    P.floor(b, s)
    P.pedals(b, s)
    P.dash(b, s)
    P.binnacle(b, s, 'van')
    P.steering(b, s, 'van')
    top = s.dash_top
    sx, sy, sz = s.drv
    fz = s.floor
    P.vent_slot(b, s, 0.0, top - 0.075, w=0.2)
    P.vent_slot(b, s, 0.66, top - 0.075, w=0.14)
    P.vent_slot(b, s, -0.78, top - 0.075, w=0.1)
    P.radio(b, s, 0.0, top - 0.16, w=0.2, h=0.058)
    P.heater(b, s, 0.0, top - 0.245)
    # open shelf instead of a glove box, with delivery papers in it
    F = P.face_frame(s, 0.46, top - 0.17)
    with b.at(F):
        b.rbox(-0.2, 0.2, -0.07, 0.06, -0.004, 0.006, s.c_bezel, b=0.006)
        b.poly([(-0.185, -0.055, 0.0065), (0.185, -0.055, 0.0065), (0.185, 0.045, 0.0065), (-0.185, 0.045, 0.0065)], hexc('#17181b'), Z, plain=True)
        b.rbox(-0.14, 0.02, -0.055, -0.02, 0.0, 0.02, hexc('#e9e4d2'), b=0.003)
        b.rbox(0.05, 0.15, -0.055, 0.02, 0.0, 0.014, hexc('#c9a45c'), b=0.003)
    # engine cover between the seats
    ch = sz - 0.06
    o = L.rounded([(sy - 0.3, fz), (sy - 0.3, ch - 0.02), (sy - 0.2, ch), (s.face_y - 0.02, ch), (s.face_y + 0.1, ch - 0.06), (s.face_y + 0.1, fz)], [0, 0.03, 0.03, 0.03, 0, 0], 1)
    b.prism(o, -0.21, 0.21, s.c_face, bevel=0.03)
    b.rbox(-0.17, 0.17, sy - 0.22, s.face_y - 0.06, ch, ch + 0.006, s.c_mat, b=0.003)
    # clipboard, cup, long bent lever
    with b.at(P.tr(0.03, sy + 0.02, ch + 0.006) @ P.rot_z(-9)):
        b.rbox(-0.085, 0.085, -0.12, 0.12, 0.0, 0.007, hexc('#8a623e'), b=0.003)
        b.rbox(-0.075, 0.075, -0.112, 0.095, 0.007, 0.011, hexc('#efe9d6'), b=0.001)
        b.rbox(-0.035, 0.035, 0.092, 0.118, 0.007, 0.02, s.c_metal, b=0.003)
        for k in range(5):
            yy = 0.06 - k * 0.032
            b.poly([(-0.058, yy - 0.003, 0.0114), (0.04 - (k % 2) * 0.02, yy - 0.003, 0.0114), (0.04 - (k % 2) * 0.02, yy + 0.003, 0.0114), (-0.058, yy + 0.003, 0.0114)], hexc('#8c8f96'), Z, plain=True)
    P.cup(b, -0.11, sy + 0.3, ch + 0.006)
    P.gear_lever(b, s, 0.12, sy + 0.36, ch, h=0.3, lean=(-0.03, -0.1), boot=0.05, bend=True)
    for x in s.front_xs:
        P.seat(b, s, x, sy, sz, w=0.5, kind='std', lean=11.0, H=0.56, accent=mix(s.c_seat, (1, 1, 1), 0.16))
    for sd in (-1, 1):
        P.door(b, s, sd, s.door_y[0], s.door_y[1], pocket=True)
        P.door(b, s, sd, s.back_y, s.door_y[0], bare=True)
        P.door(b, s, sd, s.door_y[1], s.firewall_y - 0.02, bare=True)
    # steel bulkhead to the load space, with a little window frame and the next parcel wedged by the seat
    P.back_wall(b, s, s.back_y, s.roof - 0.03)
    b.rbox(-0.3, 0.3, s.back_y, s.back_y + 0.012, sz + 0.5, sz + 0.85, s.c_bezel, b=0.004)
    b.poly([(-0.27, s.back_y + 0.0125, sz + 0.53), (0.27, s.back_y + 0.0125, sz + 0.53), (0.27, s.back_y + 0.0125, sz + 0.82), (-0.27, s.back_y + 0.0125, sz + 0.82)], hexc('#17181b'), Y, plain=True)
    P.present(b, 0.02, s.back_y + 0.16, fz, sx=0.26, sy=0.2, sz=0.16, turn=8)
    P.present(b, 0.04, s.back_y + 0.15, fz + 0.16, sx=0.18, sy=0.14, sz=0.1, paper=hexc('#2f7d4b'), ribbon=hexc('#e3b23c'), turn=-14)
    P.headliner(b, s, s.back_y + 0.06, sy + 0.5, 0.55)
    P.visors(b, s, drop=24.0)
    P.mirror(b, s)
    # a sprig of holly taped to the dash top
    with b.at(P.tr(0.3, s.face_y + 0.15, top + 0.003)):
        for a, c in ((20, '#2f7d4b'), (-35, '#2a6f43'), (80, '#33864f')):
            with b.at(P.rot_z(a)):
                b.poly([(0, 0, 0), (0.02, 0.022, 0.004), (0.0, 0.07, 0), (-0.02, 0.022, 0.004)], hexc(c), Z)
        b.ball((0.006, 0.004, 0.008), 0.009, hexc('#c8372d'))
        b.ball((-0.008, 0.002, 0.007), 0.008, hexc('#c8372d'))


# ------------------------------------------------------------------------------------ the usual cabin
def rows_of(vtype):
    """Seat rows, front first: lists of hip points."""
    rows = {}
    for p in B.BODIES[vtype][2]:
        q = B.game_to_b(p)
        rows.setdefault(round(q.y, 2), []).append(q)
    return [rows[k] for k in sorted(rows, reverse=True)]


def side_panels(b, s, **door_kw):
    """The front doors as their own parts, fixed trim in front of and behind them."""
    for sd in (-1, 1):
        P.door(b, s, sd, s.door_y[0], s.door_y[1], **door_kw)
        if s.door_y[0] - s.back_y > 0.03:
            P.door(b, s, sd, s.back_y, s.door_y[0], bare=True)
        if s.firewall_y - 0.02 - s.door_y[1] > 0.03:
            P.door(b, s, sd, s.door_y[1], s.firewall_y - 0.02, bare=True)


def rear_bench_width(s, y, z):
    w = s.wall - 0.09
    for tub in s.tubs:
        if tub[0] < y + 0.3 and tub[1] > y - 0.25 and tub[3] > z - 0.12:
            w = min(w, tub[2] - 0.02)
    return w


def std_cabin(b, s, body, cluster='twin', wheel='truck', front='std', lean=14.0, H=0.56, accent=None, hang=None, door_kw=None, rear_kw=None):
    """Floor, pedals, dashboard, dials, wheel, front seats, rear benches, side trim, roof lining, visors, mirror."""
    P.floor(b, s)
    P.pedals(b, s)
    P.dash(b, s)
    P.binnacle(b, s, cluster)
    P.steering(b, s, wheel)
    rows = rows_of(s.vtype)
    sx, sy, sz = s.drv
    if front == 'bench':
        P.bench(b, s, -s.wall + 0.07, s.wall - 0.07, sy, sz, lean=lean, H=H - 0.06, worn=s.worn)
    else:
        for x in s.front_xs:
            P.seat(b, s, x, sy, sz, w=0.5, kind=front, lean=lean, H=H, accent=accent)
    for row in rows[1:]:
        p = row[0]
        if abs(p.z - sz) > 0.06:
            continue   # riders on a load bed have no seat
        w = rear_bench_width(s, p.y, p.z)
        P.bench(b, s, -w, w, p.y, p.z, **(rear_kw or dict(lean=16.0, H=0.5, pleat=0.24)))
    side_panels(b, s, **(door_kw or {}))
    y0, y1 = body.roof_flat(s)
    P.headliner(b, s, y0 + 0.03, y1 - 0.02, min(s.ws_top_hx - 0.03, 0.56))
    P.visors(b, s)
    P.mirror(b, s, hang=hang)


def teddy(b, x, y, z, col=None):
    col = col or hexc('#a9743f')
    pale = mix(col, (1, 1, 1), 0.35)
    b.ball((x, y, z + 0.075), 0.075, col, scale=(1.0, 0.85, 1.05))
    b.ball((x, y + 0.01, z + 0.19), 0.058, col)
    b.ball((x, y + 0.05, z + 0.18), 0.026, pale)
    for sdx in (-1, 1):
        b.ball((x + sdx * 0.045, y, z + 0.24), 0.022, col)
        b.ball((x + sdx * 0.07, y + 0.03, z + 0.1), 0.03, col, scale=(0.8, 1.3, 0.8))
        b.ball((x + sdx * 0.05, y + 0.06, z + 0.02), 0.034, col, scale=(0.8, 1.4, 0.8))
    b.ball((x, y + 0.07, z + 0.185), 0.008, hexc('#22232a'))
    # a red scarf
    b.cyl((x, y + 0.005, z + 0.138), (x, y + 0.005, z + 0.158), 0.052, hexc('#c8372d'), n=8)


def snowman(b, x, y, z):
    white = hexc('#eef0f2')
    b.ball((x, y, z + 0.03), 0.032, white)
    b.ball((x, y, z + 0.075), 0.024, white)
    b.ball((x, y, z + 0.11), 0.018, white)
    b.cyl((x, y - 0.017, z + 0.11), (x, y - 0.04, z + 0.108), 0.004, hexc('#e07b39'), r1=0.0005, n=4)
    b.cyl((x, y, z + 0.124), (x, y, z + 0.128), 0.02, hexc('#22232a'), n=8)
    b.cyl((x, y, z + 0.128), (x, y, z + 0.15), 0.013, hexc('#22232a'), n=8)
    b.cyl((x, y, z + 0.09), (x, y, z + 0.097), 0.02, hexc('#c8372d'), n=8)


def spec_comet(body):
    """Comet Family Sedan: warm and soft. Oatmeal cloth, a brown dash with a pale wood strip, a teddy in a red
    scarf on the back seat next to a wrapped present, a tissue box on the parcel shelf."""
    return base_spec('comet', body,
                     floor=0.36, dash_h=0.3, toe=0.22, tunnel=0.06, tunnel_w=0.12, back_y=-0.98,
                     wheel_r=0.185, wheel_tilt=24.0, column_len=0.2, wheel_dish=0.04, manual=False,
                     gauge_dz=-0.085, gauge_tilt=14.0, pod_w=0.19, pod_h=0.066,
                     c_seat=hexc('#b39a7a'), c_seat_shell=hexc('#5a4a3e'), c_face=hexc('#6a5848'), c_pad=hexc('#473a32'),
                     c_pod=hexc('#473a32'), c_dark=hexc('#3a302a'), c_door=hexc('#7d6a57'), c_roll=hexc('#473a32'),
                     c_insert=hexc('#b39a7a'), c_floor=hexc('#3a322d'), c_mat=hexc('#2a2421'), c_rim=hexc('#3a302a'),
                     c_horn=hexc('#6a5848'), c_column=hexc('#473a32'), c_head=hexc('#d9d1c0'), c_visor=hexc('#cbc2b0'),
                     c_accent=hexc('#d9b45a'), c_knob=hexc('#e6dcc2'))


def build_comet(b, s, body):
    std_cabin(b, s, body, cluster='twin', wheel='van', front='std', lean=15.0, H=0.56, accent=mix(s.c_seat, (0, 0, 0), 0.14),
              hang=None, door_kw=dict(speaker=True))
    top = s.dash_top
    sx, sy, sz = s.drv
    # a pale wood strip across the dash, radio, heater, glove box
    F = P.face_frame(s, 0.3, top - 0.075)
    with b.at(F):
        b.rbox(-0.5, 0.5, -0.02, 0.02, -0.002, 0.006, hexc('#b88a55'), b=0.004)
    P.radio(b, s, 0.03, top - 0.15, w=0.19, h=0.055)
    P.heater(b, s, 0.03, top - 0.225, n=2)
    P.glovebox(b, s, 0.46, top - 0.17, w=0.3, h=0.11)
    P.vent_slot(b, s, -0.76, top - 0.075, w=0.1)
    P.vent_slot(b, s, 0.72, top - 0.075, w=0.1)
    P.gear_lever(b, s, 0.0, sy + 0.28, s.floor + s.tunnel, h=0.2, lean=(0.0, -0.04), boot=0.045, knob=hexc('#3a302a'))
    # parcel shelf under the rear window, a tissue box on it
    g = CAB['comet']['glass']['rear']
    shelf_z = g['z'][0] - 0.03
    o = [(s.back_y - 0.02, s.floor), (s.back_y, s.floor), (s.back_y, shelf_z - 0.02), (g['base_y'][0] + 0.02, shelf_z), (g['base_y'][0] + 0.02, s.floor)]
    P.span_prism(b, s, o, s.c_roll)
    b.rbox(-0.12, 0.1, s.back_y - 0.2, s.back_y - 0.08, shelf_z - 0.012, shelf_z + 0.07, hexc('#7fb8a4'), b=0.008)
    b.poly([(-0.05, s.back_y - 0.16, shelf_z + 0.071), (0.03, s.back_y - 0.16, shelf_z + 0.071), (0.03, s.back_y - 0.12, shelf_z + 0.071), (-0.05, s.back_y - 0.12, shelf_z + 0.071)], hexc('#f4f1e8'), Z, plain=True)
    b.ball((-0.01, s.back_y - 0.14, shelf_z + 0.085), 0.025, hexc('#f4f1e8'), scale=(1.0, 0.5, 1.2))
    # on the back seat: the bear and a present
    rows = rows_of('comet')
    if len(rows) > 1:
        ry, rz = rows[1][0].y, rows[1][0].z
        teddy(b, 0.0, ry - 0.02, rz - 0.005)
        P.present(b, 0.2, ry + 0.1, rz - 0.01, sx=0.2, sy=0.16, sz=0.11, paper=hexc('#2f7d4b'), ribbon=hexc('#e3b23c'), turn=18)


def spec_woolly(body):
    """Woolly Trail SUV: built for the back country. Olive canvas, rubber floor, a chunky wheel, a compass ball
    and a folded map on the dash, a grab bar for the passenger, a second lever for the low gears."""
    return base_spec('woolly', body,
                     floor=0.37, dash_h=0.3, toe=0.24, tunnel=0.08, tunnel_w=0.14, back_y=-0.93,
                     wheel_r=0.195, rim_r=0.019, wheel_tilt=27.0, column_len=0.24, manual=True,
                     gauge_dz=-0.09, gauge_tilt=15.0, pod_w=0.2, pod_h=0.068,
                     c_seat=hexc('#6d7751'), c_seat_shell=hexc('#33372e'), c_face=hexc('#585c4c'), c_pad=hexc('#3b3f35'),
                     c_pod=hexc('#31342d'), c_dark=hexc('#33372e'), c_door=hexc('#646a55'), c_roll=hexc('#3b3f35'),
                     c_insert=hexc('#6d7751'), c_floor=hexc('#2f322c'), c_mat=hexc('#20221e'), c_rim=hexc('#2b2e27'),
                     c_horn=hexc('#41443a'), c_column=hexc('#2c2f29'), c_head=hexc('#bfbba6'), c_visor=hexc('#b0ac97'),
                     c_accent=hexc('#e07b39'), c_knob=hexc('#1b1c19'))


def build_woolly(b, s, body):
    std_cabin(b, s, body, cluster='twin', wheel='truck', front='std', lean=13.0, H=0.56, accent=hexc('#b89b6a'), hang=None, door_kw=dict(pocket=True))
    top = s.dash_top
    sx, sy, sz = s.drv
    P.radio(b, s, 0.03, top - 0.11, w=0.19, h=0.055)
    P.heater(b, s, 0.03, top - 0.195)
    P.glovebox(b, s, 0.46, top - 0.16, w=0.3, h=0.11)
    P.vent_slot(b, s, -0.77, top - 0.07, w=0.09)
    P.vent_slot(b, s, 0.74, top - 0.07, w=0.09)
    F = P.face_frame(s, 0.46, top - 0.055)
    with b.at(F):
        b.tube([(-0.11, 0, 0.0), (-0.1, 0, 0.035), (0.1, 0, 0.035), (0.11, 0, 0.0)], 0.009, s.c_metal, n=5)
        # a red ribbon bow tied to the grab bar
        b.ball((0.025, 0, 0.05), 0.018, hexc('#c8372d'), scale=(1.3, 0.6, 0.8))
        b.ball((-0.025, 0, 0.05), 0.018, hexc('#c8372d'), scale=(1.3, 0.6, 0.8))
        b.ball((0.0, 0, 0.048), 0.009, hexc('#a62c24'))
    # compass ball and a folded map on the dash top
    b.cyl((-0.05, s.face_y + 0.12, top), (-0.05, s.face_y + 0.12, top + 0.02), 0.03, hexc('#1b1c19'), r1=0.024, n=8)
    b.ball((-0.05, s.face_y + 0.12, top + 0.04), 0.027, hexc('#d9e2e6'))
    b.cyl((-0.05, s.face_y + 0.094, top + 0.04), (-0.05, s.face_y + 0.092, top + 0.04), 0.012, hexc('#c8372d'), n=6)
    with b.at(P.tr(0.42, s.face_y + 0.12, top + 0.002) @ P.rot_z(-12)):
        b.rbox(-0.1, 0.1, -0.055, 0.055, 0.0, 0.012, hexc('#e6dfc6'), b=0.003)
        b.poly([(-0.09, -0.045, 0.0125), (-0.01, -0.045, 0.0125), (-0.03, 0.045, 0.0125), (-0.09, 0.045, 0.0125)], hexc('#9fc59a'), Z, plain=True)
        b.poly([(0.0, -0.02, 0.0126), (0.09, -0.03, 0.0126), (0.09, -0.018, 0.0126), (0.0, -0.008, 0.0126)], hexc('#6fa8d6'), Z, plain=True)
    P.gear_lever(b, s, 0.0, sy + 0.3, s.floor + s.tunnel, h=0.24, lean=(0.0, -0.06), boot=0.05)
    P.gear_lever(b, s, 0.09, sy + 0.2, s.floor + s.tunnel, h=0.16, lean=(0.02, -0.03), boot=0.035, knob=hexc('#e07b39'))
    # the load space behind the back seat: a floor at seat height, a fuel can and a coil of rope
    ry = s.back_y
    o = [(ry - 0.02, s.floor), (ry, s.floor), (ry, sz + 0.02), (s.rear_y, sz + 0.02), (s.rear_y, s.floor)]
    P.span_prism(b, s, o, s.c_floor)
    b.rbox(0.25, 0.55, ry - 0.42, ry - 0.2, sz + 0.02, sz + 0.36, hexc('#b23b2e'), b=0.02)
    b.cyl((0.33, ry - 0.31, sz + 0.36), (0.33, ry - 0.31, sz + 0.4), 0.025, hexc('#22232a'), n=6)
    with b.at(P.tr(-0.35, ry - 0.32, sz + 0.05) @ P.rot_x(90)):
        b.torus(0.12, 0.024, hexc('#c9a86a'), nseg=10, nring=4)


def spec_puddle(body):
    """Puddlejumper Mini: small and cheerful. Cream dash, teal seats with a cream stripe, a thin cream wheel,
    a tiny snowman stuck to the dash, shopping and a parcel on the load floor behind the seats."""
    return base_spec('puddle', body,
                     floor=0.33, dash_h=0.3, toe=0.24, tunnel=0.0, back_y=-0.35,
                     wheel_r=0.175, rim_r=0.013, wheel_tilt=24.0, column_len=0.22, wheel_dish=0.04, manual=True,
                     gauge_dz=-0.09, gauge_tilt=14.0, pod_w=0.17, pod_h=0.07,
                     c_seat=hexc('#3f8f8a'), c_seat_shell=hexc('#28494a'), c_face=hexc('#e2dac2'), c_pad=hexc('#2f6260'),
                     c_pod=hexc('#e2dac2'), c_dark=hexc('#2a3233'), c_door=hexc('#e2dac2'), c_roll=hexc('#2f6260'),
                     c_insert=hexc('#3f8f8a'), c_floor=hexc('#2b2d2f'), c_mat=hexc('#1f2123'), c_rim=hexc('#e2dac2'),
                     c_horn=hexc('#3f8f8a'), c_column=hexc('#e2dac2'), c_head=hexc('#e2dac2'), c_visor=hexc('#d3cbb3'),
                     c_accent=hexc('#e2dac2'), c_knob=hexc('#3f8f8a'), c_bezel=hexc('#a9adb1'))


def build_puddle(b, s, body):
    std_cabin(b, s, body, cluster='twin', wheel='truck', front='std', lean=14.0, H=0.54, accent=hexc('#e2dac2'), hang=None, door_kw=dict(crank=True))
    top = s.dash_top
    sx, sy, sz = s.drv
    P.radio(b, s, 0.03, top - 0.11, w=0.17, h=0.05)
    P.heater(b, s, 0.03, top - 0.19, n=2)
    P.vent_round(b, s, -0.72, top - 0.08, r=0.032)
    P.vent_round(b, s, 0.7, top - 0.08, r=0.032)
    # an open parcel shelf instead of a glove box
    F = P.face_frame(s, 0.42, top - 0.17)
    with b.at(F):
        b.rbox(-0.17, 0.17, -0.05, 0.05, -0.004, 0.006, s.c_roll, b=0.006)
        b.poly([(-0.155, -0.037, 0.0065), (0.155, -0.037, 0.0065), (0.155, 0.037, 0.0065), (-0.155, 0.037, 0.0065)], hexc('#17181b'), Z, plain=True)
        b.rbox(-0.1, 0.0, -0.037, 0.0, 0.0, 0.02, hexc('#e07b39'), b=0.003)
    snowman(b, 0.12, s.face_y + 0.1, top + 0.002)
    P.gear_lever(b, s, 0.0, sy + 0.3, s.floor, h=0.3, lean=(0.0, -0.08), boot=0.045, bend=True, knob=hexc('#e2dac2'))
    b.rbox(-0.03, 0.03, sy - 0.1, sy + 0.12, s.floor, s.floor + 0.05, s.c_dark, b=0.01)
    with b.at(P.tr(0.0, sy - 0.08, s.floor + 0.05) @ P.rot_x(20)):
        b.rbox(-0.012, 0.012, 0.0, 0.2, 0.0, 0.024, s.c_dark, b=0.008)
    # load floor behind the seats with the shopping
    ry = s.back_y
    o = [(ry - 0.02, s.floor), (ry, s.floor), (ry, sz - 0.02), (s.rear_y, sz - 0.02), (s.rear_y, s.floor)]
    P.span_prism(b, s, o, s.c_floor)
    b.rbox(-0.5, -0.24, ry - 0.34, ry - 0.12, sz - 0.02, sz + 0.24, hexc('#b99a6b'), b=0.012)
    b.ball((-0.42, ry - 0.23, sz + 0.26), 0.045, hexc('#d6402f'))
    b.ball((-0.32, ry - 0.2, sz + 0.25), 0.04, hexc('#5a9a4a'))
    b.cyl((-0.37, ry - 0.28, sz + 0.2), (-0.36, ry - 0.3, sz + 0.36), 0.018, hexc('#d9b45a'), n=6)
    P.present(b, 0.25, ry - 0.25, sz - 0.02, sx=0.3, sy=0.22, sz=0.16, turn=-12)


def spec_snowdrift(body):
    """Snowdrift Family Van: three rows for the whole crew. Grey-blue cloth, a tall dash, a tray with a cup,
    a drawing pad and crayons on the middle bench, a parcel on the last one, a bauble on the mirror."""
    return base_spec('snowdrift', body,
                     floor=0.38, dash_h=0.32, toe=0.2, tunnel=0.0, back_y=-1.5,
                     wheel_r=0.2, wheel_tilt=34.0, column_len=0.26, wheel_dish=0.05, manual=False,
                     gauge_dz=-0.05, gauge_tilt=20.0, pod_w=0.2, pod_h=0.068,
                     c_seat=hexc('#7389a8'), c_seat_shell=hexc('#3a3d45'), c_face=hexc('#676c77'), c_pad=hexc('#494d57'),
                     c_pod=hexc('#383b42'), c_dark=hexc('#34373e'), c_door=hexc('#747985'), c_roll=hexc('#494d57'),
                     c_insert=hexc('#7389a8'), c_floor=hexc('#36383d'), c_mat=hexc('#232428'), c_rim=hexc('#33363d'),
                     c_horn=hexc('#4f535b'), c_column=hexc('#383b42'), c_head=hexc('#c8c9c5'), c_visor=hexc('#b9bab6'),
                     c_accent=hexc('#e3b23c'), c_knob=hexc('#1d1e21'))


def build_snowdrift(b, s, body):
    std_cabin(b, s, body, cluster='van', wheel='van', front='std', lean=12.0, H=0.56, accent=mix(s.c_seat, (1, 1, 1), 0.18), hang='bauble', door_kw=dict(pocket=True))
    top = s.dash_top
    sx, sy, sz = s.drv
    P.vent_slot(b, s, 0.0, top - 0.07, w=0.2)
    P.vent_slot(b, s, 0.7, top - 0.07, w=0.12)
    P.vent_slot(b, s, -0.78, top - 0.07, w=0.09)
    P.radio(b, s, 0.0, top - 0.15, w=0.2, h=0.058)
    P.heater(b, s, 0.0, top - 0.235)
    P.glovebox(b, s, 0.46, top - 0.17, w=0.32, h=0.12)
    # centre tray between the front seats with a cup, the lever on the dash
    b.rbox(-0.13, 0.13, sy - 0.15, sy + 0.3, s.floor, sz - 0.12, s.c_face, b=0.02)
    P.cup(b, 0.0, sy + 0.2, sz - 0.12)
    F = P.face_frame(s, -0.14, top - 0.22)
    with b.at(F):
        b.tube([(0, 0, 0.0), (0.0, 0.01, 0.06), (0.0, 0.04, 0.1)], 0.007, s.c_metal, n=5)
        b.ball((0.0, 0.045, 0.11), 0.02, s.c_knob)
    rows = rows_of('snowdrift')
    if len(rows) > 1:
        ry, rz = rows[1][0].y, rows[1][0].z
        with b.at(P.tr(0.05, ry + 0.08, rz - 0.01) @ P.rot_z(14)):
            b.rbox(-0.09, 0.09, -0.12, 0.12, 0.0, 0.01, hexc('#f1ecdc'), b=0.002)
            b.poly([(-0.05, -0.05, 0.0105), (0.0, 0.06, 0.0105), (0.05, -0.05, 0.0105)], hexc('#2f7d4b'), Z, plain=True)
            b.poly([(-0.012, -0.08, 0.0106), (0.012, -0.08, 0.0106), (0.012, -0.05, 0.0106), (-0.012, -0.05, 0.0106)], hexc('#8a623e'), Z, plain=True)
            for i, c in enumerate(['#c8372d', '#e3b23c', '#2f6fb0']):
                b.cyl((0.12 + i * 0.016, -0.06, 0.008), (0.125 + i * 0.016, 0.04, 0.008), 0.006, hexc(c), n=5)
    if len(rows) > 2:
        ry, rz = rows[2][0].y, rows[2][0].z
        P.present(b, -0.02, ry + 0.08, rz - 0.01, sx=0.24, sy=0.18, sz=0.13, turn=10)


def spec_flatbed(body):
    """Bramble Flatbed Hauler: the big brother of the pick-up. The same saddle vinyl and painted metal, a bench
    across the cab, a bus-flat wheel, a hard hat and the delivery book on the dash, the CB under it."""
    return base_spec('flatbed', body,
                     floor=0.38, dash_h=0.32, toe=0.2, tunnel=0.0, back_y=0.74,
                     wheel_r=0.215, wheel_tilt=40.0, column_len=0.28, wheel_dish=0.055, manual=True, worn=0.7,
                     gauge_dz=-0.04, gauge_tilt=22.0, pod_w=0.21, pod_h=0.07,
                     c_seat=hexc('#8c5a3a'), c_seat_worn=hexc('#b98a5e'), c_seat_shell=hexc('#3a2e29'),
                     c_face=hexc('#b9b28f'), c_pad=hexc('#3b302b'), c_pod=hexc('#cfc8a6'), c_dark=hexc('#3a2e29'),
                     c_door=hexc('#b9b28f'), c_roll=hexc('#a8a181'), c_insert=hexc('#8c5a3a'),
                     c_floor=hexc('#2a2623'), c_mat=hexc('#1d1b1a'), c_rim=hexc('#2c231f'), c_horn=hexc('#cfc8a6'),
                     c_column=hexc('#b9b28f'), c_head=hexc('#d6cfb6'), c_visor=hexc('#c9c1a6'), c_accent=hexc('#3f7a55'),
                     c_knob=hexc('#ece4cc'), c_bezel=hexc('#aeb1b3'), dash_speaker=True)


def build_flatbed(b, s, body):
    std_cabin(b, s, body, cluster='van', wheel='van', front='bench', lean=10.0, H=0.56, hang=None, door_kw=dict(crank=True))
    top = s.dash_top
    sx, sy, sz = s.drv
    P.radio(b, s, 0.0, top - 0.12, w=0.2, h=0.06)
    P.heater(b, s, 0.0, top - 0.21)
    P.glovebox(b, s, 0.47, top - 0.16, w=0.34, h=0.13)
    g = CAB['flatbed']['glass']['rear']
    P.back_wall(b, s, s.back_y, g['z'][0] - 0.02)
    # hard hat and the delivery book on the dash
    b.ball((0.3, s.face_y + 0.14, top + 0.03), 0.1, hexc('#e3b23c'), scale=(1.0, 1.15, 0.7))
    b.cyl((0.3, s.face_y + 0.14, top), (0.3, s.face_y + 0.14, top + 0.012), 0.12, hexc('#d6a431'), n=10)
    with b.at(P.tr(0.62, s.face_y + 0.13, top + 0.002) @ P.rot_z(-18)):
        b.rbox(-0.07, 0.07, -0.1, 0.1, 0.0, 0.02, hexc('#2f6b4a'), b=0.004)
        b.rbox(-0.066, 0.064, -0.096, 0.096, 0.004, 0.016, hexc('#efe9d6'), b=0.001)
    zb = top - s.dash_h - 0.03
    b.rbox(0.06, 0.26, s.face_y + 0.07, s.face_y + 0.2, zb - 0.055, zb, hexc('#232427'), b=0.008)
    b.rbox(0.19, 0.24, s.face_y + 0.062, s.face_y + 0.07, zb - 0.045, zb - 0.012, hexc('#e8b04a'), b=0.001)
    P.gear_lever(b, s, 0.05, sy + 0.42, s.floor, h=0.5, lean=(-0.02, -0.14), boot=0.05, bend=True, knob=hexc('#1d1b1a'))
    # a string of paper flags above the windscreen
    wy, wz = s.ws_top
    for i, c in enumerate(['#c8372d', '#2f7d4b', '#e3b23c', '#c8372d', '#2f7d4b']):
        xx = -0.32 + i * 0.16
        b.poly([(xx - 0.04, wy - 0.14, wz - 0.03), (xx + 0.04, wy - 0.14, wz - 0.03), (xx, wy - 0.14, wz - 0.11)], hexc(c), (0, -1, 0))


# ------------------------------------------------------------------------------------ cars that bring their own seats
def race_spec(vtype, body, floor, firewall, **kw):
    """The project-made race cars already carry bucket seats, a roll hoop, a dash block and a bare steering
    column. They get what was missing: a wheel on that column, a dial pod over it, pedals, a lever, switches."""
    seats = [B.game_to_b(p) for p in B.BODIES[vtype][2]]
    d = seats[0]
    wc = (d.x, d.y + 0.42, d.z + 0.30)   # where build_sportcars.py ends its column
    base = dict(floor=floor, firewall_y=firewall, toe=0.16, tunnel=0.0, back_y=d.y - 0.3,
                wheel_c=wc, wheel_r=0.16, rim_r=0.019, wheel_tilt=16.0, column_len=0.2, wheel_dish=0.035,
                face_y=wc[1] + 0.17, dash_top=wc[2] + 0.2, dash_h=0.3,
                gauge_dy=0.0, gauge_dz=-0.05, gauge_tilt=18.0, pod_w=0.17, pod_h=0.062,
                manual=True, dead_pedal=True, redline=True,
                c_seat=hexc('#27282d'), c_face=hexc('#2b2c32'), c_pad=hexc('#1c1d21'), c_pod=hexc('#1c1d21'),
                c_dark=hexc('#1f2024'), c_floor=hexc('#1b1c1f'), c_mat=hexc('#141517'), c_rim=hexc('#1a1b1e'),
                c_horn=hexc('#2b2c32'), c_column=hexc('#1c1d21'), c_accent=hexc('#c8372d'), c_marker=hexc('#e3b23c'),
                c_knob=hexc('#c9ccd0'), c_dial=hexc('#f1efe8'), c_metal=hexc('#a9adb3'))
    base.update(kw)
    return base_spec(vtype, body, **base)


def race_cabin(b, s, body, lever=True, switches=True):
    sx, sy, sz = s.drv
    P.pedals(b, s)
    P.binnacle(b, s, 'sport')
    P.steering(b, s, 'sport')
    # a shift light on top of the pod
    G = P.gauge_frame(s)
    b.part('glow')
    with b.at(G):
        for i, c in enumerate(['#3f9a57', '#3f9a57', '#e3b23c', '#e3b23c', '#d9412f']):
            b.disc((-0.06 + i * 0.03, s.pod_h + 0.012, 0.042), Z, 0.008, hexc(c), n=6, plain=True)
    b.part('static')
    cx = 0.0 if abs(sx) > 0.1 else 0.3
    if lever:
        # tall sequential lever on a tube frame, a hydraulic handbrake beside it
        zf = s.floor
        b.rbox(cx - 0.06, cx + 0.06, sy + 0.18, sy + 0.42, zf, zf + 0.05, s.c_metal, b=0.008)
        b.tube([(cx - 0.02, sy + 0.3, zf + 0.05), (cx - 0.02, sy + 0.27, zf + 0.42)], 0.011, s.c_metal, n=6)
        b.ball((cx - 0.02, sy + 0.265, zf + 0.445), 0.026, s.c_accent)
        b.tube([(cx + 0.035, sy + 0.24, zf + 0.05), (cx + 0.035, sy + 0.16, zf + 0.5)], 0.012, hexc('#3f7fd0'), n=6)
        b.cyl((cx + 0.035, sy + 0.155, zf + 0.5), (cx + 0.035, sy + 0.145, zf + 0.56), 0.016, s.c_dark, n=6)
    if switches:
        # a switch panel on the dash block: toggles under red guards, a round kill button
        F = P.frame((cx + 0.02 if abs(sx) > 0.1 else cx + 0.02, s.face_y + 0.035, s.dash_top - 0.16), X, (0, 0.12, 1))
        with b.at(F):
            b.rbox(-0.11, 0.11, -0.04, 0.04, -0.012, 0.004, hexc('#8f9399'), b=0.004)
            for i in range(4):
                xx = -0.075 + i * 0.04
                b.cyl((xx, -0.005, 0.004), (xx, 0.012, 0.03), 0.005, hexc('#d7d9dc'), n=5)
                b.poly([(xx - 0.008, 0.02, 0.0045), (xx + 0.008, 0.02, 0.0045), (xx + 0.008, 0.032, 0.0045), (xx - 0.008, 0.032, 0.0045)],
                       hexc(['#3f9a57', '#e3b23c', '#e3b23c', '#d9412f'][i]), Z, plain=True)
            b.cyl((0.085, 0.0, 0.004), (0.085, 0.0, 0.022), 0.016, hexc('#c8372d'), n=8)
    # fire extinguisher strapped to the floor on the far side, window net strap on the hoop
    ex = -sx * 0.9 if abs(sx) > 0.1 else 0.42
    with b.at(P.tr(ex, sy + 0.42, s.floor + 0.05) @ P.rot_z(8) @ P.rot_y(90)):
        b.cyl((0, 0, -0.12), (0, 0, 0.1), 0.045, hexc('#c8372d'), n=8)
        b.cyl((0, 0, 0.1), (0, 0, 0.14), 0.02, hexc('#22232a'), n=6)
        b.cyl((0, 0, -0.03), (0, 0, 0.0), 0.047, hexc('#d7d9dc'), n=8)
    P.mirror(b, s, hang=None)


def spec_rallycar(body):
    """Snowkicker Rally: a works rally car. Dial pod with a shift light, small wheel with a yellow top mark,
    sequential lever and hydraulic handbrake, a co-driver's map light and pace notes, a little tinsel."""
    return race_spec('rallycar', body, floor=0.445, firewall=0.74)


def build_rallycar(b, s, body):
    race_cabin(b, s, body)
    sx, sy, sz = s.drv
    # co-driver: a note book on a knee board and a stalk lamp
    with b.at(P.tr(-sx, sy + 0.36, sz + 0.2) @ P.rot_x(-35)):
        b.rbox(-0.09, 0.09, -0.12, 0.12, 0.0, 0.012, hexc('#22232a'), b=0.003)
        b.rbox(-0.08, 0.08, -0.11, 0.1, 0.012, 0.018, hexc('#f1ecdc'), b=0.001)
        for k in range(5):
            yy = 0.07 - k * 0.035
            b.poly([(-0.06, yy - 0.004, 0.0185), (0.05 - (k % 3) * 0.02, yy - 0.004, 0.0185), (0.05 - (k % 3) * 0.02, yy + 0.004, 0.0185), (-0.06, yy + 0.004, 0.0185)], hexc('#3b3c44'), Z, plain=True)
    b.tube([(-sx - 0.2, s.face_y + 0.02, s.dash_top - 0.08), (-sx - 0.18, s.face_y - 0.1, s.dash_top + 0.04), (-sx - 0.1, s.face_y - 0.16, s.dash_top + 0.0)], 0.005, hexc('#22232a'), n=4)
    b.cyl((-sx - 0.1, s.face_y - 0.16, s.dash_top + 0.0), (-sx - 0.08, s.face_y - 0.19, s.dash_top - 0.03), 0.014, hexc('#e3b23c'), n=6)
    # tinsel wound round the top of the roll hoop would need the hoop's shape: a sprig of holly on the dash instead
    with b.at(P.tr(0.0, s.face_y + 0.06, s.dash_top - 0.085)):
        for a, c in ((25, '#2f7d4b'), (-40, '#2a6f43'), (85, '#33864f')):
            with b.at(P.rot_z(a)):
                b.poly([(0, 0, 0), (0.02, 0.022, 0.004), (0.0, 0.07, 0), (-0.02, 0.022, 0.004)], hexc(c), Z)
        b.ball((0.006, 0.004, 0.008), 0.009, hexc('#c8372d'))
        b.ball((-0.008, 0.002, 0.007), 0.008, hexc('#c8372d'))


def spec_driftcar(body):
    """Sideslip Drift Coupe: loud. Orange top mark on a deep-dish wheel, a tall orange handbrake wand, a boost
    dial on the pillar, a lucky charm on the mirror."""
    return race_spec('driftcar', body, floor=0.275, firewall=0.68, c_marker=hexc('#ee6a1c'), c_accent=hexc('#ee6a1c'), wheel_dish=0.06)


def build_driftcar(b, s, body):
    race_cabin(b, s, body)
    sx, sy, sz = s.drv
    # a boost dial on a stalk left of the pod
    c = Vector((sx - 0.27, s.face_y - 0.02, s.dash_top - 0.02))
    b.cyl(c + Vector((0, 0.05, 0)), c, 0.04, hexc('#1c1d21'), n=10)
    b.part('glow')
    b.disc(c + Vector((0, -0.001, 0)), (0, -1, 0), 0.034, hexc('#f1efe8'), n=10, plain=True)
    b.poly([c + Vector((-0.003, -0.002, 0)), c + Vector((0.003, -0.002, 0)), c + Vector((0.018, -0.002, 0.024)), c + Vector((0.014, -0.002, 0.027))], hexc('#e0452f'), (0, -1, 0), plain=True)
    b.part('static')
    b.tube([c + Vector((0, 0.05, 0)), c + Vector((0.02, 0.1, -0.05))], 0.008, s.c_metal, n=4)


def spec_dragcar(body):
    """Thunderclap Dragster: one seat and one job. A huge rev counter, a butterfly wheel, the parachute lever,
    a line-lock button taped to the wheel, a tiny wreath for luck."""
    # (its dash block stands right behind the wheel: the pod sits on top of it)
    # the wheel stands 7 cm higher and 3 cm nearer than where the body's column ends: from the low seat the top of
    # the rim was just under the picture in the seat view (the dash block and the pod stay where they were)
    return race_spec('dragcar', body, floor=0.275, firewall=0.42, c_marker=hexc('#b23ad0'), c_accent=hexc('#b23ad0'), pod_w=0.16, wheel_r=0.15,
                     gauge_dy=-0.05, gauge_dz=0.09, wheel_c=(0.0, 0.13, 0.81), column_len=0.26)


def build_dragcar(b, s, body):
    race_cabin(b, s, body, lever=True)
    sx, sy, sz = s.drv
    # parachute release: a red T-handle on the right of the seat
    b.tube([(0.3, sy + 0.1, s.floor + 0.02), (0.3, sy + 0.06, s.floor + 0.36)], 0.01, s.c_metal, n=5)
    b.tube([(0.26, sy + 0.055, s.floor + 0.37), (0.34, sy + 0.055, s.floor + 0.37)], 0.013, hexc('#c8372d'), n=6)
    # a little wreath with a red bow hung on the dash block
    with b.at(P.tr(-0.32, s.face_y + 0.005, s.dash_top - 0.14) @ P.rot_x(8)):
        b.torus(0.045, 0.014, hexc('#2f7d4b'), nseg=10, nring=4)
        b.ball((0.0, -0.014, -0.045), 0.014, hexc('#c8372d'), scale=(1.5, 0.6, 0.8))


def spec_jamboree(body):
    """Jamboree Party Bus: the driver's corner of a jolly old bus. A big flat wheel, a dial pod on the dash,
    a long chrome door lever, the handbrake, a ticket roll - and a Santa hat left on the dash."""
    return race_spec('jamboree', body, floor=0.63, firewall=1.42,
                     wheel_c=(-0.5, 0.98, 1.33), wheel_r=0.22, rim_r=0.016, wheel_tilt=55.0, column_len=0.32, wheel_dish=0.05,
                     face_y=1.12, dash_top=1.37, gauge_dy=0.12, gauge_dz=0.15, gauge_tilt=30.0, pod_w=0.19, pod_h=0.066,
                     dead_pedal=False, redline=False, c_marker=None, toe=0.14, pedal_floor=True,
                     c_rim=hexc('#2a2422'), c_horn=hexc('#d9cfb4'), c_column=hexc('#3a3c44'), c_pod=hexc('#2a2b30'),
                     c_accent=hexc('#3f7a55'), c_knob=hexc('#ece4cc'), c_dial=hexc('#ece6d2'))


def build_jamboree(b, s, body):
    sx, sy, sz = s.drv
    P.pedals(b, s)
    P.binnacle(b, s, 'van')
    P.steering(b, s, 'van')
    top = s.dash_top
    # door lever: a long chrome bar across the dash to the door side, ending in a big knob
    b.tube([(0.1, s.face_y + 0.14, top + 0.01), (0.1, s.face_y + 0.1, top + 0.12), (0.62, s.face_y + 0.1, top + 0.12)], 0.011, s.c_metal, n=6)
    b.ball((0.1, s.face_y + 0.1, top + 0.125), 0.028, hexc('#22232a'))
    # handbrake beside the seat, a ticket roll and a coin tray on the dash
    b.tube([(sx + 0.33, sy + 0.2, s.floor), (sx + 0.33, sy + 0.12, s.floor + 0.52)], 0.012, s.c_metal, n=6)
    b.cyl((sx + 0.33, sy + 0.115, s.floor + 0.52), (sx + 0.33, sy + 0.1, s.floor + 0.62), 0.018, hexc('#22232a'), n=6)
    b.rbox(-0.12, 0.06, s.face_y + 0.08, s.face_y + 0.2, top, top + 0.03, hexc('#3a3c44'), b=0.006)
    for i, c in enumerate(['#d9b45a', '#c9ccd0', '#d9b45a']):
        b.cyl((-0.08 + i * 0.05, s.face_y + 0.14, top + 0.03), (-0.08 + i * 0.05, s.face_y + 0.14, top + 0.036), 0.017, hexc(c), n=8)
    with b.at(P.tr(0.3, s.face_y + 0.16, top + 0.035) @ P.rot_y(90)):
        b.cyl((0, 0, -0.03), (0, 0, 0.03), 0.035, hexc('#f1ecdc'), n=10)
        b.cyl((0, 0, -0.032), (0, 0, 0.032), 0.012, hexc('#8a623e'), n=6)
    # the Santa hat
    hx, hy = 0.62, s.face_y + 0.17
    b.cyl((hx, hy, top), (hx, hy, top + 0.035), 0.075, hexc('#f4f1e8'), n=10)
    b.cyl((hx, hy, top + 0.035), (hx + 0.03, hy - 0.02, top + 0.15), 0.066, hexc('#c8372d'), r1=0.02, n=10)
    b.cyl((hx + 0.03, hy - 0.02, top + 0.15), (hx + 0.085, hy - 0.05, top + 0.12), 0.02, hexc('#c8372d'), r1=0.012, n=6)
    b.ball((hx + 0.095, hy - 0.055, top + 0.11), 0.022, hexc('#f4f1e8'))


def spec_gizmo(body):
    """Gizmo Go-Kart: a wheel, two pedals and one little dial - nothing else to carry."""
    return race_spec('gizmo', body, floor=0.5, firewall=0.95,
                     wheel_c=(0.0, 0.2, 0.74), wheel_r=0.135, rim_r=0.016, wheel_tilt=24.0, column_len=0.3, wheel_dish=0.03,
                     c_marker=hexc('#e3b23c'), c_accent=hexc('#e3b23c'), c_rim=hexc('#1a1b1e'), c_column=hexc('#8f9399'))


def build_gizmo(b, s, body):
    sx, sy, sz = s.drv
    P.steering(b, s, 'sport')
    W = P.wheel_frame(s)
    # a single small dial on a stalk above the column
    G = W @ P.tr(0.0, 0.13, 0.085) @ Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    with b.at(G):
        b.cyl((0, 0, -0.03), (0, 0, 0.0), 0.05, hexc('#1c1d21'), n=10)
    b.tube([W @ Vector((0, 0.16, 0.0)), W @ Vector((0, 0.15, 0.05))], 0.008, s.c_metal, n=4)
    P.dial(b, s, G, 0.0, 0.0, 0.04, 'needle_speed', 'speed', ticks=7)
    s['_dials'] = {'speed': (135.0, -135.0)}
    # pedals on the front bar, left brake and right throttle
    for sd, col in ((-1, hexc('#c8372d')), (1, hexc('#3f9a57'))):
        with b.at(P.tr(sd * 0.2, 0.74, 0.5) @ P.rot_x(-62)):
            b.rbox(-0.035, 0.035, -0.008, 0.008, 0.0, 0.13, s.c_metal, b=0.004)
            b.rbox(-0.03, 0.03, -0.012, -0.008, 0.07, 0.125, col, b=0.002)


def spec_tumbleweed(body):
    """Tumbleweed Tractor: a glass cab over the gearbox. The body brings a sloped console; it gets a thin flat
    wheel with a spinner knob, two dials, a sprung pan seat, a tread plate with three pedals, a row of levers
    with coloured knobs - and a wool hat with a bobble hung on the throttle lever."""
    return race_spec('tumbleweed', body, floor=1.03, firewall=0.36,
                     wheel_c=(0.0, -0.11, 1.81), wheel_r=0.17, rim_r=0.013, wheel_tilt=37.7, column_len=0.1, wheel_dish=0.03,
                     dead_pedal=False, redline=False, c_marker=None, toe=0.12, worn=0.6, pedal_floor=True,
                     c_seat=hexc('#2b2c31'), c_seat_shell=hexc('#d9a521'), c_rim=hexc('#25262a'), c_horn=hexc('#d9a521'),
                     c_column=hexc('#3a3c44'), c_accent=hexc('#22232a'), c_knob=hexc('#22232a'), c_dial=hexc('#ece6d2'),
                     c_metal=hexc('#9a9ea5'), c_dark=hexc('#2b2c31'), c_floor=hexc('#3a3c44'))


def build_tumbleweed(b, s, body):
    sx, sy, sz = s.drv
    fz = s.floor
    # tread plate between the mudguards, on two brackets
    b.rbox(-0.4, 0.4, -0.98, 0.35, fz - 0.03, fz, hexc('#5a5e66'), b=0.006)
    for k in range(9):
        yy = -0.88 + k * 0.14
        b.rbox(-0.36, 0.36, yy - 0.012, yy + 0.012, fz, fz + 0.006, hexc('#6c7079'), b=0.002)
    P.pedals(b, s)
    # sprung pan seat on a pedestal
    P.seat(b, s, sx, sy, sz, w=0.46, kind='std', lean=10.0, H=0.4, headrest=False, col=s.c_seat)
    b.cyl((sx, sy - 0.02, fz), (sx, sy - 0.02, sz - 0.15), 0.07, hexc('#22232a'), n=8)
    P.steering(b, s, 'truck')
    W = P.wheel_frame(s)
    # spinner knob on the rim
    b.part('wheel', W)
    a = math.radians(40.0)
    c = Vector((math.cos(a) * s.wheel_r, -0.02, math.sin(a) * s.wheel_r))
    b.cyl(c, c + Vector((0, -0.035, 0)), 0.014, hexc('#ece4cc'), n=6)
    b.part('static')
    # two dials in a small box on the console, right of the wheel
    n = Vector((0.0, -0.79, 0.61)).normalized()
    up = Vector((0.0, 0.61, 0.79)).normalized()
    G = P.frame(Vector((0.4, -0.05, 1.76)) + n * 0.03, X, up)
    with b.at(G):
        b.rbox(-0.125, 0.125, -0.065, 0.065, -0.04, -0.002, hexc('#2b2c31'), b=0.01)
    P.dial(b, s, G, -0.055, 0.0, 0.048, 'needle_speed', 'speed', ticks=7)
    P.dial(b, s, G, 0.065, -0.004, 0.036, 'needle_fuel', 'fuel', ticks=5, sweep=(55.0, -55.0))
    s['_dials'] = {'speed': (135.0, -135.0), 'fuel': (55.0, -55.0)}
    # warning lamps and the key on the left of the console
    G2 = P.frame(Vector((-0.4, -0.05, 1.76)) + n * 0.004, X, up)
    with b.at(G2):
        b.rbox(-0.1, 0.1, -0.05, 0.05, -0.01, 0.0, hexc('#2b2c31'), b=0.006)
        b.cyl((0.05, 0.0, 0.0), (0.05, 0.0, 0.03), 0.012, s.c_metal, n=6)
        b.rbox(0.046, 0.054, -0.012, 0.012, 0.03, 0.05, hexc('#c8372d'), b=0.002)
    b.part('glow')
    with b.at(G2):
        for i, col in enumerate(['#d9412f', '#e0a52c', '#3f9a57']):
            b.disc((-0.06 + i * 0.035, 0.012, 0.001), Z, 0.011, hexc(col), n=6, plain=True)
    b.part('static')
    # levers on the right mudguard: hydraulics (red, yellow), hand throttle with a wool hat hung on it
    for i, col in enumerate(['#c8372d', '#e3b23c']):
        yy = sy + 0.16 + i * 0.1
        b.tube([(0.37, yy, sz - 0.1), (0.36, yy + 0.02, sz + 0.2)], 0.008, s.c_metal, n=5)
        b.ball((0.36, yy + 0.022, sz + 0.215), 0.022, hexc(col))
    b.rbox(0.31, 0.41, sy + 0.1, sy + 0.33, sz - 0.12, sz - 0.09, hexc('#2b2c31'), b=0.008)
    tx, ty = -0.37, sy + 0.22
    b.tube([(tx, ty, sz - 0.1), (tx + 0.01, ty + 0.03, sz + 0.24)], 0.008, s.c_metal, n=5)
    hat = Vector((tx + 0.01, ty + 0.03, sz + 0.24))
    b.cyl(hat + Vector((0, 0, -0.035)), hat + Vector((0, 0, 0.0)), 0.06, hexc('#f1ecdc'), n=10)
    b.cyl(hat, hat + Vector((0, 0, 0.07)), 0.058, hexc('#c8372d'), r1=0.03, n=10)
    b.ball(hat + Vector((0, 0, 0.085)), 0.024, hexc('#f1ecdc'))
    b.rbox(-0.41, -0.31, sy + 0.1, sy + 0.33, sz - 0.12, sz - 0.09, hexc('#2b2c31'), b=0.008)
    # gear lever between the knees
    P.gear_lever(b, s, 0.0, sy + 0.3, fz, h=0.34, lean=(0.0, -0.05), boot=0.05, knob=hexc('#22232a'))


def spec_frosty(body):
    """Frostbite Snowmobile: it has its handlebars already. It gets a little dial pod on the cowl behind the
    windscreen (speed, fuel, a red kill button) and a sprig of holly taped beside it."""
    s = base_spec('frosty', body, floor=0.3, firewall_y=0.6, face_y=0.3, dash_top=0.9, back_y=-0.5,
                  c_pod=hexc('#26272c'), c_dial=hexc('#ece6d2'))
    s.no_wheel = True
    return s


def build_frosty(b, s, body):
    up = Vector((0.0, 0.94, 0.35)).normalized()
    G = P.frame(Vector((0.0, 0.37, 0.868)), X, up)
    with b.at(G):
        b.rbox(-0.13, 0.13, -0.06, 0.062, -0.05, -0.002, s.c_pod, b=0.012)
        b.cyl((0.105, -0.03, -0.002), (0.105, -0.03, 0.014), 0.012, hexc('#c8372d'), n=6)
    P.dial(b, s, G, -0.045, 0.0, 0.046, 'needle_speed', 'speed', ticks=7)
    P.dial(b, s, G, 0.055, 0.012, 0.03, 'needle_fuel', 'fuel', ticks=5, sweep=(55.0, -55.0))
    s['_dials'] = {'speed': (135.0, -135.0), 'fuel': (55.0, -55.0)}
    with b.at(G @ P.tr(-0.115, 0.045, 0.0)):
        for a, c in ((25, '#2f7d4b'), (-40, '#2a6f43'), (85, '#33864f')):
            with b.at(P.rot_z(a)):
                b.poly([(0, 0, 0.001), (0.014, 0.016, 0.004), (0.0, 0.05, 0.001), (-0.014, 0.016, 0.004)], hexc(c), Z)
        b.ball((0.004, 0.003, 0.007), 0.007, hexc('#c8372d'))
        b.ball((-0.006, 0.001, 0.006), 0.006, hexc('#c8372d'))


SPECS = {'bramble': (spec_bramble, build_bramble), 'zephyr': (spec_zephyr, build_zephyr), 'hauler': (spec_hauler, build_hauler),
         'comet': (spec_comet, build_comet), 'woolly': (spec_woolly, build_woolly), 'puddle': (spec_puddle, build_puddle),
         'snowdrift': (spec_snowdrift, build_snowdrift), 'flatbed': (spec_flatbed, build_flatbed),
         'rallycar': (spec_rallycar, build_rallycar), 'driftcar': (spec_driftcar, build_driftcar), 'dragcar': (spec_dragcar, build_dragcar),
         'jamboree': (spec_jamboree, build_jamboree), 'gizmo': (spec_gizmo, build_gizmo),
         'tumbleweed': (spec_tumbleweed, build_tumbleweed), 'frosty': (spec_frosty, build_frosty),
         'bramble_worn': (spec_bramble_worn, build_bramble_worn)}
# a variant cabin sits in another type's body (interiors.json gives it "of": <that type>)
BODY_OF = {'bramble_worn': 'bramble'}
# body faces the game cuts away so the cabin is open below the windows (game space boxes: [[x0,y0,z0],[x1,y1,z1]])
CUTS = {'zephyr': {'z': 1.28, 'x': 0.885, 'y': [-1.37, 0.89]}}


# ------------------------------------------------------------------------------------ run
def meta_of(s, b, objs):
    W = P.wheel_frame(s)
    c = W.translation
    eye = Vector((s.drv[0], s.drv[1] + 0.06, s.drv[2] + 0.7))
    m = {
        'wheel': {'pos': B.b_to_game(c), 'r': s.wheel_r, 'tilt_deg': s.wheel_tilt, 'turn_deg': s.get('wheel_turn', 90.0)},
        'has_wheel': not s.get('no_wheel', False),
        'dials': {k: list(v) for k, v in s.get('_dials', {}).items()},
        'speed_max_kmh': s.get('speed_max', 160),
        'dome': B.b_to_game(Vector(s.get('_dome', (0, s.drv[1], s.roof - 0.05)))),
        'dash_glow': B.b_to_game(Vector((s.drv[0] * 0.4, s.face_y - 0.12, s.dash_top - 0.1))),
        'door': {'z': [round(-s.door_y[1], 3), round(-s.door_y[0], 3)], 'y': [round(s.floor, 3), round(s.sill, 3)]},
        'parts': sorted(objs.keys()),
        'tris': b.tri_count(),
    }
    if s.vtype in CUTS:
        c = CUTS[s.vtype]
        m['cut'] = {'y': c['z'], 'x': c['x'], 'z': [-c['y'][1], -c['y'][0]]}
    return m


def render_checks(vtype, s, body, objs):
    R.setup((1280, 800))
    R.color_mode('VERTEX')
    sx, sy, sz = s.drv
    eye = Vector((sx, sy + 0.06, sz + 0.7))
    out = lambda n: os.path.join(B.RENDER_DIR, '%s_%s.png' % (vtype, n))
    for o in body.meshes:
        o.hide_render = True
    # the driver's eyes, and a glance down at the dials
    R.persp(out('eye'), eye, (sx * 0.35, s.face_y + 0.5, s.dash_top + 0.02), fov_deg=82.0)
    R.persp(out('dials'), eye + Vector((0, 0.02, -0.03)), (sx, s.face_y, s.dash_top - 0.1 + s.get('gauge_dz', 0.0) * 0.5), fov_deg=48.0)
    # through the open driver's door, and from the passenger door
    if 'door_l' in objs:
        objs['door_l'].hide_render = True
    R.persp(out('door'), (sx - 1.35, sy + 0.25, sz + 0.62), (sx + 0.45, sy + 0.35, sz + 0.18), fov_deg=64.0)
    if 'door_l' in objs:
        objs['door_l'].hide_render = False
    R.persp(out('pass'), (1.5, sy - 0.1, sz + 0.75), (-0.3, sy + 0.4, sz + 0.2), fov_deg=60.0)
    # from above with the roof off
    R.persp(out('top'), (0.6, sy - 1.2, sz + 2.2), (0.0, sy + 0.25, sz), fov_deg=50.0)
    # side cut with the body, to see the fit
    for o in body.meshes:
        o.hide_render = False
    R.color_mode('VERTEX')
    R.ortho(out('fit'), (-6, sy + 0.2, sz + 0.2), (0, sy + 0.2, sz + 0.2), 3.4, clip_start=6 + sx - 0.02, clip_end=7.4)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    no_render = '--no-render' in argv
    types = [a for a in argv if not a.startswith('--')] or list(SPECS.keys())
    meta_path = os.path.join(B.OUT_DIR, 'interiors.json')
    meta = {}
    if os.path.exists(meta_path):
        meta = json.load(open(meta_path, 'r', encoding='utf-8'))
    for t in types:
        B.reset()
        bt = BODY_OF.get(t, t)
        body = Body(bt)
        spec_fn, build_fn = SPECS[t]
        s = spec_fn(body)
        if 'rear_y' not in s:
            g = CAB[bt]['glass']
            s.rear_y = g['rear']['base_y'][0] + 0.02 if 'rear' in g else s.back_y - 0.4
        s.wall_prof = wall_profile(body, s)
        b = L.Builder(seed=11, floor_z=s.floor)
        b.part('static')
        build_fn(b, s, body)
        objs = b.finish()
        meta[t] = meta_of(s, b, objs)
        if bt != t:
            meta[t]['of'] = bt
        L.export_glb(objs, os.path.join(B.OUT_DIR, t + '.glb'))
        print('[interior] %s: %d tris, parts %s, wall %.3f, tubs %s' % (t, b.tri_count(), sorted(objs.keys()), s.wall, s.tubs))
        if not no_render:
            render_checks(t, s, body, objs)
    with open(meta_path, 'w', encoding='utf-8', newline='') as f:
        json.dump(meta, f, indent=1, sort_keys=True)
    print('[interior] wrote', meta_path)


main()
