"""Big Head Ranch - three sport cars for racing against friends (project-made, original designs).

Run:  blender -b --python-exit-code 1 -P art_src/scripts/vehicles/build_sportcars.py -- [rally] [drift] [drag] [norender]
Out:  assets/models/vehicles/rallycar.glb, driftcar.glb, dragcar.glb  +  art_src/renders/vehicles/<name>_*.png

  rallycar  "Snowkicker Rally"       raised hatchback, light pod, mud flaps, roof scoop, knobbly tyres
  driftcar  "Sideslip Drift Coupe"   low fastback, wide arches, big wing, splitter
  dragcar   "Thunderclap Dragster"   long nose, huge rear slicks, skinny fronts, blower, wheelie bar, parachute

How every car is put together (so all of them can be tuned the same way):
  body                      one mesh; material 'paint' is the colour slot
  wheel-front-left/right, wheel-back-left/right   separate wheels (spin + steer), bottoms at z = 0
  part_spoiler / part_hood / part_roof / part_lightpod   stock add-ons as separate meshes (hide or swap them)
  spot_spoiler, spot_roof, spot_hood, spot_exhaust_l, spot_exhaust_r, spot_underglow, spot_plate_f,
  spot_plate_r               empty nodes: where a tuning part goes (node origin = mounting point,
                             model faces +Z in the GLB like every other vehicle)
Metres, origin on the ground in the middle of the wheelbase, front = -Y, left = +X (driver sits left).
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Matrix
import vehlib as V
from vehlib import box, cyl, cyl_between, ball, pane, fender, tube, join


def sb(loc, size, m, bevel=0.015, rot=(0, 0, 0)):
    return box(loc, size, m, bevel=bevel, bseg=1, rot=rot)


def top_at(top, y):
    if y <= top[0][0]:
        return top[0][1]
    for (ya, za), (yb, zb) in zip(top, top[1:]):
        if ya <= y <= yb:
            return za + (zb - za) * (y - ya) / max(yb - ya, 1e-6)
    return top[-1][1]


def side_outline(y0, y1, top, z_bot, arches=(), step=0.05):
    """Closed YZ outline: flat bottom with wheel-arch cut-outs, then back along the top line."""
    n = max(2, int(round((y1 - y0) / step)))
    low = []
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        zb = z_bot
        for yc, zc, R in arches:
            d = abs(y - yc)
            if d < R:
                zb = max(zb, zc + math.sqrt(R * R - d * d))
        low.append((y, zb))
    keep = []
    for i, p in enumerate(low):
        if 0 < i < len(low) - 1 and abs(low[i - 1][1] - p[1]) < 1e-6 and abs(low[i + 1][1] - p[1]) < 1e-6:
            continue
        keep.append(p)
    up = [(y1, top_at(top, y1))] + [p for p in reversed(top) if y0 + 1e-4 < p[0] < y1 - 1e-4] + [(y0, top_at(top, y0))]
    return keep + up


def prism(outline_yz, x0, x1, m, bevel=0.0, caps='both', seg=2, angle=40):
    """YZ outline pushed from x0 to x1; the outline edges of the chosen cap(s) get a soft chamfer."""
    bm = bmesh.new()
    L = [bm.verts.new((x0, y, z)) for y, z in outline_yz]
    R = [bm.verts.new((x1, y, z)) for y, z in outline_yz]
    n = len(outline_yz)
    for i in range(n):
        bm.faces.new((L[i], L[(i + 1) % n], R[(i + 1) % n], R[i]))
    cl = bm.faces.new(L)
    cr = bm.faces.new(list(reversed(R)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        edges = set()
        if caps in ('both', 'x0'):
            edges |= set(cl.edges)
        if caps in ('both', 'x1'):
            edges |= set(cr.edges)
        bmesh.ops.bevel(bm, geom=list(edges), offset=bevel, offset_type='OFFSET', profile_type='SUPERELLIPSE',
                        segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
    ob = V.from_bm(bm, 'prism', m, True)
    return V.sharp(ob, angle)


def spot(name, loc):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.1
    e.location = loc
    bpy.context.scene.collection.objects.link(e)
    return e


def ring(center, r, axis, tube_r, m, n=14, sides=6):
    """Torus-like ring (wreaths, steering columns do not need one: the driver brings a wheel)."""
    cx, cy, cz = center
    pts = []
    for i in range(n + 1):
        a = 2 * math.pi * i / n
        if axis == 'y':
            pts.append((cx + r * math.cos(a), cy, cz + r * math.sin(a)))
        else:
            pts.append((cx, cy + r * math.cos(a), cz + r * math.sin(a)))
    return tube(pts, tube_r, m, sides=sides, cap=False)


# ------------------------------------------------------------------ the three cars
RALLY = dict(
    key='rallycar', paint=(0.12, 0.36, 0.78),
    Y0=-2.08, Y1=2.02, AX_F=-1.28, AX_R=1.27,
    WR_F=0.42, WR_R=0.42, WW_F=0.27, WW_R=0.27, WX_F=0.86, WX_R=0.86, lugs=16, bolts=5,
    HW=0.96, ZB=0.34, ARCH_F=0.50, ARCH_R=0.50,
    FLOOR=0.42, SEAT=0.58, BELT=1.06, WTOP=1.70, RTOP=1.78, GH=0.90,
    CF=-0.78, HIP=0.08, CRW=0.66, RF=-0.30, RR=1.38, CR=1.80,
    hood=[(-2.06, 0.66), (-1.96, 0.84), (-1.28, 0.97), (-0.78, 1.04)],
    deck=[(0.66, 1.02), (1.80, 1.04), (1.96, 0.98), (2.00, 0.80)],
    fend=[(-2.04, 0.66), (-1.92, 0.88), (-1.55, 1.03), (-1.00, 1.07), (-0.78, 1.06), (0.70, 1.06),
          (1.00, 1.08), (1.55, 1.08), (1.92, 1.02), (2.00, 0.82)],
    seats=2, seat_x=0.42,
)
DRIFT = dict(
    key='driftcar', paint=(0.93, 0.36, 0.10),
    Y0=-2.16, Y1=2.14, AX_F=-1.32, AX_R=1.30,
    WR_F=0.38, WR_R=0.39, WW_F=0.30, WW_R=0.34, WX_F=0.90, WX_R=0.91, lugs=0, bolts=6,
    HW=0.98, ZB=0.17, ARCH_F=0.44, ARCH_R=0.45,
    FLOOR=0.25, SEAT=0.42, BELT=0.89, WTOP=1.52, RTOP=1.60, GH=0.90,
    CF=-0.72, HIP=0.12, CRW=0.68, RF=-0.18, RR=0.78, CR=1.50,
    hood=[(-2.14, 0.48), (-2.02, 0.66), (-1.32, 0.80), (-0.72, 0.87)],
    deck=[(0.68, 0.86), (1.50, 0.88), (2.02, 0.84), (2.12, 0.66)],
    fend=[(-2.12, 0.50), (-2.00, 0.70), (-1.62, 0.88), (-1.05, 0.92), (-0.72, 0.89), (0.62, 0.89),
          (0.95, 0.94), (1.62, 0.95), (2.02, 0.88), (2.12, 0.68)],
    seats=2, seat_x=0.42,
)
DRAG = dict(
    key='dragcar', paint=(0.55, 0.14, 0.62),
    Y0=-2.62, Y1=1.92, AX_F=-1.80, AX_R=1.22,
    WR_F=0.30, WR_R=0.56, WW_F=0.16, WW_R=0.46, WX_F=0.80, WX_R=0.93, lugs=0, bolts=5,
    HW=0.90, ZB=0.17, ARCH_F=0.36, ARCH_R=0.0,
    FLOOR=0.25, SEAT=0.44, BELT=0.92, WTOP=1.54, RTOP=1.62, GH=0.64,
    CF=-0.46, HIP=0.26, CRW=0.76, RF=0.02, RR=0.86, CR=1.36,
    hood=[(-2.60, 0.40), (-2.50, 0.56), (-1.80, 0.72), (-0.46, 0.90)],
    deck=[(0.76, 0.90), (1.36, 0.92), (1.80, 0.90), (1.90, 0.72)],
    fend=[(-2.58, 0.42), (-2.46, 0.60), (-2.10, 0.74), (-1.50, 0.80), (-0.46, 0.92), (0.50, 0.92), (0.58, 0.80)],
    seats=1, seat_x=0.0,
)
CARS = {'rally': RALLY, 'drift': DRIFT, 'drag': DRAG}


def build(s):
    V.reset()
    V.PALETTE.update({'paint': s['paint'], 'seat': (0.20, 0.20, 0.24), 'red': (0.86, 0.14, 0.14),
                      'carbon': (0.11, 0.11, 0.13), 'flap': (0.80, 0.12, 0.12), 'chute': (0.95, 0.80, 0.20)})
    key = s['key']
    Y0, Y1, AXF, AXR, HW, ZB = s['Y0'], s['Y1'], s['AX_F'], s['AX_R'], s['HW'], s['ZB']
    FLOOR, SEAT, BELT, WTOP, RTOP, GH = s['FLOOR'], s['SEAT'], s['BELT'], s['WTOP'], s['RTOP'], s['GH']
    CF, HIP, CRW, RF, RR, CR = s['CF'], s['HIP'], s['CRW'], s['RF'], s['RR'], s['CR']
    hood, deck, fend = s['hood'], s['deck'], s['fend']
    drag = key == 'dragcar'
    rally = key == 'rallycar'
    P = []
    parts = {}

    # centre body: hood, cabin tub, rear deck - as wide as the gap between the tyres
    CW = min(s['WX_F'] - s['WW_F'] / 2, s['WX_R'] - s['WW_R'] / 2) - 0.03
    top = hood + [(CF + 0.03, FLOOR), (CRW - 0.03, FLOOR)] + deck
    P.append(prism(side_outline(hood[0][0], deck[-1][0], top, ZB), -CW, CW, 'paint', bevel=0.03 if drag else 0.0))
    # dark liner so the wheel wells read as holes
    for ax, r in ((AXF, s['ARCH_F']), (AXR, s['ARCH_R'] or s['WR_R'] + 0.06)):
        for sd in (1, -1):
            P.append(sb((sd * (CW + 0.004), ax, ZB + 0.30), (0.012, 2 * r, 0.60), 'dark', 0.0))
    # side pontoons: fenders that rise over the wheels + the doors
    arches = [(AXF, s['WR_F'], s['ARCH_F'])]
    if s['ARCH_R'] > 0:
        arches.append((AXR, s['WR_R'], s['ARCH_R']))
    for sd in (1, -1):
        x0, x1 = (CW - 0.01, HW) if sd > 0 else (-HW, -CW + 0.01)
        P.append(prism(side_outline(fend[0][0], fend[-1][0], fend, ZB, arches), x0, x1, 'paint', bevel=0.035,
                       caps='x1' if sd > 0 else 'x0'))
        # door seams + handle, sill strip
        for y in (CF + 0.06, CRW - 0.02):
            P.append(sb((sd * (HW + 0.002), y, (ZB + BELT) / 2 + 0.04), (0.012, 0.022, BELT - ZB - 0.16), 'dark', 0.0))
        P.append(sb((sd * (HW + 0.008), CRW - 0.20, BELT - 0.13), (0.02, 0.16, 0.035), 'metal', 0.006))
        P.append(sb((sd * (HW - 0.01), (CF + CRW) / 2 + 0.05, ZB + 0.035), (0.10, max(AXR - AXF - 1.1, 0.8), 0.09),
                    'dark', 0.02))

    # ---- cabin: pillars, roof, glass (see-through), seats
    gw = GH
    for sd in (1, -1):
        xa, xb = (gw - 0.07, gw) if sd > 0 else (-gw, -gw + 0.07)
        P.append(prism([(CF - 0.05, BELT - 0.02), (CF + 0.07, BELT - 0.02), (RF + 0.07, WTOP + 0.02), (RF - 0.05, WTOP + 0.02)],
                       xa, xb, 'paint'))
        P.append(prism([(RR - 0.14, WTOP + 0.02), (RR + 0.05, WTOP + 0.02), (CR + 0.05, BELT - 0.02), (CR - 0.34, BELT - 0.02)],
                       xa, xb, 'paint'))
        if rally:
            P.append(sb((sd * (gw - 0.035), 0.52, (BELT + WTOP) / 2), (0.07, 0.09, WTOP - BELT), 'paint', 0.01))
        gx = sd * (gw - 0.035)
        P.append(pane((gx, CF, BELT), (gx, CR - 0.1, BELT), (gx, RR, WTOP), (gx, RF, WTOP)))
        # mirrors
        P.append(sb((sd * (gw + 0.10), CF + 0.10, BELT + 0.10), (0.16, 0.07, 0.11), 'paint', 0.025))
        P.append(sb((sd * (gw + 0.02), CF + 0.11, BELT + 0.06), (0.10, 0.04, 0.035), 'dark', 0.0))
    P.append(box((0, (RF + RR) / 2, (WTOP + RTOP) / 2 + 0.01), (2 * gw + 0.04, RR - RF + 0.18, RTOP - WTOP), 'paint',
                 bevel=0.035, bseg=2))
    P.append(pane((-gw + 0.05, CF, BELT), (gw - 0.05, CF, BELT), (gw - 0.05, RF, WTOP), (-gw + 0.05, RF, WTOP)))
    P.append(pane((-gw + 0.05, CR, BELT), (gw - 0.05, CR, BELT), (gw - 0.05, RR, WTOP), (-gw + 0.05, RR, WTOP)))
    # belt shelf between the cabin glass and the pontoon edge (drag car: narrow cockpit, wide shoulders)
    if gw < HW - 0.12:
        for sd in (1, -1):
            P.append(sb((sd * (gw + CW) / 2, (CF + CRW) / 2, BELT - 0.03), (gw - CW + 0.02, CRW - CF + 0.1, 0.05), 'paint', 0.0))
    # cowl + wipers, dashboard, steering column, floor mat, parcel shelf
    P.append(sb((0, CF + 0.14, BELT - 0.09), (2 * CW - 0.04, 0.26, 0.16), 'dark', 0.04))
    P.append(sb((0, (CF + CRW) / 2, FLOOR + 0.012), (2 * CW - 0.04, CRW - CF - 0.10, 0.02), 'floor', 0.0))
    P.append(sb((0, (CRW + CR) / 2, top_at(deck, CRW) + 0.006), (2 * min(CW, gw) - 0.06, CR - CRW - 0.06, 0.012), 'dark', 0.0))
    for sd in (1, -1):
        P.append(cyl_between((sd * 0.42, CF - 0.03, BELT + 0.01), (sd * 0.14, CF - 0.03, BELT + 0.20), 0.012, 'dark', 5))
    sx = s['seat_x']
    P.append(cyl_between((sx, CF + 0.20, BELT - 0.10), (sx, HIP - 0.42, SEAT + 0.30), 0.028, 'dark', 6))
    for x in ([sx, -sx] if s['seats'] == 2 else [0.0]):
        P.append(sb((x, HIP - 0.02, SEAT - 0.07), (0.50, 0.50, 0.14), 'seat', 0.04))
        P.append(sb((x, HIP + 0.24, SEAT + 0.27), (0.50, 0.10, 0.62), 'seat', 0.04))
        P.append(sb((x, HIP + 0.24, SEAT + 0.66), (0.30, 0.10, 0.20), 'seat', 0.04))
        for e in (1, -1):   # bucket-seat wings
            P.append(sb((x + e * 0.25, HIP + 0.15, SEAT + 0.22), (0.05, 0.22, 0.34), 'seat', 0.02))
    # roll cage hoop behind the seats (seen through the glass)
    cg = min(CW, gw) - 0.10
    hoop = [(-cg, HIP + 0.50, FLOOR), (-cg, HIP + 0.50, WTOP - 0.10), (cg, HIP + 0.50, WTOP - 0.10), (cg, HIP + 0.50, FLOOR)]
    P.append(tube(hoop, 0.028, 'metal', sides=6))
    P.append(cyl_between((-cg, HIP + 0.50, WTOP - 0.14), (cg, HIP + 0.50, SEAT + 0.30), 0.022, 'metal', 6))

    # ---- nose: bumper, grille, lamps, plate
    nz = hood[0][1]
    bw = 2 * HW - 0.02
    P.append(box((0, Y0 + 0.07, (ZB + nz) / 2 + 0.03), (bw, 0.20, nz - ZB + 0.02), 'paint', bevel=0.06, bseg=2))
    P.append(sb((0, Y0 - 0.035, ZB + 0.16), (bw * 0.58, 0.03, 0.17), 'dark', 0.02))
    for k in range(3):
        P.append(sb((0, Y0 - 0.05, ZB + 0.105 + k * 0.055), (bw * 0.54, 0.02, 0.016), 'metal', 0.0))
    lz = nz + (0.10 if not drag else 0.06)
    for sd in (1, -1):
        lx = sd * (HW - 0.27)
        if rally:
            P.append(sb((lx, Y0 + 0.10, lz + 0.02), (0.36, 0.10, 0.17), 'dark', 0.03))
            P.append(sb((lx, Y0 + 0.055, lz + 0.02), (0.30, 0.05, 0.12), 'lamp', 0.02))
        elif drag:
            P.append(cyl((lx, Y0 + 0.02, lz), 0.10, 0.10, 'metal', seg=12, rot=(90, 0, 0)))
            P.append(cyl((lx, Y0 - 0.035, lz), 0.078, 0.03, 'lamp', seg=12, rot=(90, 0, 0)))
        else:
            P.append(sb((lx, Y0 + 0.06, lz + 0.02), (0.40, 0.10, 0.10), 'dark', 0.03, rot=(0, -6 * sd, 0)))
            P.append(sb((lx, Y0 + 0.025, lz + 0.02), (0.34, 0.05, 0.06), 'lamp', 0.015, rot=(0, -6 * sd, 0)))
        P.append(sb((sd * (HW - 0.10), Y0 + 0.02, ZB + 0.20), (0.14, 0.05, 0.05), 'amber', 0.015))
    P.append(sb((0, Y0 - 0.04, ZB + 0.32 if not drag else ZB + 0.10), (0.36, 0.015, 0.10), 'cream', 0.006))
    # ---- tail: bumper, lamps, plate, exhausts
    tz = top_at(fend if not drag else deck, Y1 - 0.05)
    tw = bw if not drag else 2 * CW + 0.04
    P.append(box((0, Y1 - 0.06, (ZB + 0.08 + tz) / 2), (tw, 0.18, tz - ZB - 0.10), 'paint', bevel=0.05, bseg=2))
    P.append(sb((0, Y1 + 0.035, ZB + 0.30), (0.36, 0.015, 0.10), 'cream', 0.006))
    for sd in (1, -1):
        tx = sd * (tw / 2 - 0.24)
        if drag:
            P.append(cyl((sd * (CW - 0.16), Y1 + 0.03, tz - 0.10), 0.075, 0.04, 'tail', seg=10, rot=(90, 0, 0)))
        elif rally:
            P.append(sb((sd * (HW - 0.13), Y1 - 0.01, tz - 0.02), (0.16, 0.06, 0.30), 'tail', 0.03))
            P.append(sb((sd * (HW - 0.13), Y1 - 0.005, tz - 0.21), (0.16, 0.05, 0.07), 'amber', 0.02))
        else:
            for k in (0, 1):
                P.append(cyl((tx + sd * (k * 0.19 - 0.02), Y1 + 0.03, tz - 0.11), 0.078, 0.04, 'tail', seg=10, rot=(90, 0, 0)))
            P.append(sb((0, Y1 + 0.028, tz - 0.11), (tw - 0.5, 0.012, 0.04), 'dark', 0.0))

    # ---- what makes each car its own type
    if rally:
        fl = (0.03, 0.02, 0.36)
        for sd in (1, -1):
            for ax, wr in ((AXF, s['WR_F']), (AXR, s['WR_R'])):
                P.append(sb((sd * s['WX_F'], ax + wr + 0.10, 0.31), (0.30, fl[1], fl[2]), 'flap', 0.008))
            P.append(fender(AXF, s['ARCH_F'] + 0.01, sd * (HW + 0.02), width=0.10, thick=0.05, m='dark', a0=178, a1=2, n=10, z=s['WR_F']))
            P.append(fender(AXR, s['ARCH_R'] + 0.01, sd * (HW + 0.02), width=0.10, thick=0.05, m='dark', a0=178, a1=2, n=10, z=s['WR_R']))
            # twin stripes over hood and roof
            P.append(sb((sd * 0.13, (RF + RR) / 2, RTOP + 0.012), (0.14, RR - RF + 0.10, 0.012), 'cream', 0.0))
            hy0, hy1 = hood[1][0] + 0.05, CF - 0.12
            ang = math.degrees(math.atan2(top_at(hood, hy1) - top_at(hood, hy0), hy1 - hy0))
            P.append(sb((sd * 0.13, (hy0 + hy1) / 2, (top_at(hood, hy0) + top_at(hood, hy1)) / 2 + 0.008),
                        (0.14, hy1 - hy0, 0.012), 'cream', 0.0, rot=(ang, 0, 0)))
            # number roundel on the door
            P.append(cyl((sd * (HW + 0.006), (CF + CRW) / 2, (ZB + BELT) / 2 + 0.06), 0.24, 0.012, 'cream', seg=14, rot=(0, 90, 0)))
        P.append(sb((0, Y0 + 0.06, ZB + 0.01), (1.20, 0.50, 0.04), 'metal', 0.012, rot=(-8, 0, 0)))   # skid plate
        P.append(ring((0.50, Y1 + 0.06, ZB + 0.13), 0.05, 'y', 0.014, 'red', n=8, sides=5))            # tow eye
        P.append(cyl((-0.52, Y1 + 0.04, ZB + 0.10), 0.055, 0.22, 'metal', seg=10, rot=(90, 0, 0)))
        # light pod on the nose
        pod = [box((0, hood[1][0] + 0.10, top_at(hood, hood[1][0] + 0.10) + 0.10), (0.96, 0.20, 0.24), 'carbon', bevel=0.05, bseg=2)]
        for x in (-0.33, -0.11, 0.11, 0.33):
            pod.append(cyl((x, hood[1][0] - 0.01, top_at(hood, hood[1][0] + 0.10) + 0.11), 0.088, 0.04, 'lamp', seg=10, rot=(90, 0, 0)))
        parts['part_lightpod'] = pod
        # roof scoop + hatch spoiler
        sc = [box((0, RF + 0.30, RTOP + 0.07), (0.44, 0.50, 0.14), 'paint', bevel=0.04, bseg=2),
              sb((0, RF + 0.045, RTOP + 0.07), (0.34, 0.02, 0.08), 'dark', 0.0)]
        parts['part_roof'] = sc
        sp = [box((0, RR + 0.16, RTOP + 0.03), (2 * GH - 0.02, 0.36, 0.05), 'carbon', bevel=0.02, bseg=1, rot=(-7, 0, 0))]
        for sd in (1, -1):
            sp.append(sb((sd * (GH - 0.03), RR + 0.16, RTOP - 0.03), (0.04, 0.34, 0.16), 'carbon', 0.012))
        parts['part_spoiler'] = sp
        ex_l, ex_r = (0.52, Y1 + 0.15, ZB + 0.10), (-0.52, Y1 + 0.15, ZB + 0.10)
        spoil = (0, RR + 0.16, RTOP)
    elif not drag:
        for sd in (1, -1):
            # wide bolt-on arches
            P.append(fender(AXF, s['ARCH_F'] + 0.02, sd * (HW + 0.045), width=0.17, thick=0.07, m='paint', a0=186, a1=-6, n=12, z=s['WR_F']))
            P.append(fender(AXR, s['ARCH_R'] + 0.02, sd * (HW + 0.055), width=0.19, thick=0.07, m='paint', a0=186, a1=-6, n=12, z=s['WR_R']))
            # side skirt blade + bonnet vents + canards
            P.append(sb((sd * (HW + 0.03), (AXF + AXR) / 2, ZB + 0.01), (0.10, AXR - AXF - 1.0, 0.035), 'carbon', 0.008))
            for k in range(3):
                P.append(sb((sd * 0.34, AXF + 0.22 + k * 0.11, top_at(hood, AXF + 0.22 + k * 0.11) + 0.004), (0.26, 0.05, 0.014), 'dark', 0.0))
            P.append(sb((sd * (HW + 0.05), Y0 + 0.16, ZB + 0.26), (0.14, 0.22, 0.02), 'carbon', 0.004, rot=(12, 0, 0)))
            P.append(cyl((sd * 0.46, Y1 + 0.04, ZB + 0.10), 0.062, 0.20, 'metal', seg=10, rot=(90, 0, 0)))
        P.append(sb((0, Y0 + 0.02, ZB + 0.012), (2 * HW + 0.10, 0.34, 0.03), 'carbon', 0.008))            # splitter
        P.append(sb((0, Y1 - 0.02, ZB + 0.06), (1.30, 0.20, 0.10), 'carbon', 0.012))                      # diffuser
        for k in range(5):
            P.append(sb((-0.5 + k * 0.25, Y1 + 0.02, ZB + 0.06), (0.02, 0.24, 0.11), 'carbon', 0.0))
        # the big wing
        wz = RTOP - 0.10
        wy = Y1 - 0.20
        sp = [box((0, wy, wz), (2 * HW + 0.02, 0.36, 0.045), 'carbon', bevel=0.018, bseg=1, rot=(-9, 0, 0)),
              box((0, wy + 0.17, wz + 0.05), (2 * HW + 0.02, 0.05, 0.07), 'carbon', bevel=0.012, bseg=1)]
        dz = top_at(deck, wy)
        for sd in (1, -1):
            sp.append(sb((sd * (HW + 0.02), wy, wz - 0.02), (0.03, 0.46, 0.24), 'carbon', 0.01))
            sp.append(prism([(wy - 0.20, dz - 0.02), (wy + 0.02, dz - 0.02), (wy + 0.10, wz - 0.01), (wy - 0.06, wz - 0.01)],
                            sd * 0.46 - 0.018, sd * 0.46 + 0.018, 'metal'))
        parts['part_spoiler'] = sp
        ex_l, ex_r = (0.46, Y1 + 0.14, ZB + 0.10), (-0.46, Y1 + 0.14, ZB + 0.10)
        spoil = (0, wy, dz)
    else:
        # blower through the bonnet
        by = (AXF + CF) / 2 + 0.10
        bz = top_at(hood, by)
        bl = [box((0, by, bz + 0.10), (0.50, 0.66, 0.24), 'metal', bevel=0.04, bseg=2),
              box((0, by - 0.04, bz + 0.33), (0.58, 0.52, 0.22), 'carbon', bevel=0.07, bseg=2),
              sb((0, by - 0.31, bz + 0.33), (0.46, 0.03, 0.13), 'red', 0.0)]
        for k in range(3):
            bl.append(sb((0, by - 0.20 + k * 0.20, bz + 0.10), (0.53, 0.03, 0.20), 'dark', 0.0))
        parts['part_hood'] = bl
        for sd in (1, -1):
            # zoomie pipes behind the front wheels
            for k in range(4):
                y = AXF + 0.52 + k * 0.15
                P.append(cyl_between((sd * (CW - 0.05), y, 0.50), (sd * (HW + 0.20), y + 0.14, 0.66), 0.045, 'metal', 8))
            # cycle guards over the slicks (they also give the body its true width)
            P.append(fender(AXR, s['WR_R'] + 0.06, sd * s['WX_R'], width=s['WW_R'] + 0.06, thick=0.04, m='paint', a0=150, a1=24, n=10, z=s['WR_R']))
            P.append(cyl_between((sd * (CW - 0.02), AXR + 0.30, 0.86), (sd * (s['WX_R'] - 0.12), AXR + 0.30, s['WR_R'] * 2 + 0.03), 0.022, 'metal', 6))
            P.append(cyl_between((sd * (CW - 0.02), AXR - 0.30, 0.86), (sd * (s['WX_R'] - 0.12), AXR - 0.30, s['WR_R'] * 2 + 0.03), 0.022, 'metal', 6))
            # wheelie bar
            P.append(cyl_between((sd * 0.34, Y1 - 0.25, 0.36), (sd * 0.30, Y1 + 0.74, 0.14), 0.024, 'metal', 6))
            P.append(cyl_between((sd * 0.34, Y1 - 0.25, 0.62), (sd * 0.30, Y1 + 0.74, 0.14), 0.018, 'metal', 6))
            P.append(cyl((sd * 0.36, Y1 + 0.76, 0.115), 0.095, 0.06, 'tire', seg=10, rot=(0, 90, 0)))
            P.append(cyl((sd * 0.395, Y1 + 0.76, 0.115), 0.05, 0.012, 'chute', seg=8, rot=(0, 90, 0)))
        P.append(cyl_between((-0.40, Y1 + 0.76, 0.115), (0.40, Y1 + 0.76, 0.115), 0.016, 'metal', 6))
        P.append(cyl_between((-0.32, Y1 + 0.30, 0.25), (0.32, Y1 + 0.30, 0.25), 0.016, 'metal', 6))
        P.append(cyl_between((-(s['WX_R'] - 0.20), AXR, s['WR_R']), (s['WX_R'] - 0.20, AXR, s['WR_R']), 0.07, 'dark', 8))  # axle
        # parachute pack + small tail lip
        P.append(box((0, Y1 + 0.10, 0.80), (0.40, 0.22, 0.26), 'chute', bevel=0.05, bseg=2))
        P.append(sb((0, Y1 + 0.215, 0.80), (0.26, 0.012, 0.035), 'dark', 0.0))
        P.append(ring((0, Y1 + 0.22, 0.90), 0.04, 'y', 0.010, 'metal', n=8, sides=5))
        sp = [box((0, Y1 - 0.14, top_at(deck, Y1 - 0.14) + 0.07), (2 * CW, 0.26, 0.04), 'carbon', bevel=0.015, bseg=1, rot=(-14, 0, 0))]
        for sd in (1, -1):
            sp.append(sb((sd * (CW - 0.02), Y1 - 0.14, top_at(deck, Y1 - 0.14) + 0.04), (0.03, 0.30, 0.14), 'carbon', 0.008))
        parts['part_spoiler'] = sp
        ex_l, ex_r = (HW + 0.22, AXF + 1.14, 0.68), (-HW - 0.22, AXF + 1.14, 0.68)
        spoil = (0, Y1 - 0.14, top_at(deck, Y1 - 0.14))

    body = join(P, 'body')
    extra = [join(v, k) for k, v in parts.items()]
    lugs = s['lugs']
    lug_h = 0.028 if lugs else 0.0
    wheels = []
    for name, x, y, r, w in (('wheel-front-left', s['WX_F'], AXF, s['WR_F'], s['WW_F']),
                             ('wheel-front-right', -s['WX_F'], AXF, s['WR_F'], s['WW_F']),
                             ('wheel-back-left', s['WX_R'], AXR, s['WR_R'], s['WW_R']),
                             ('wheel-back-right', -s['WX_R'], AXR, s['WR_R'], s['WW_R'])):
        wheels.append(V.make_wheel(name, (x, y, r), r - lug_h, w, lugs=lugs, lug_h=lug_h, bolts=s['bolts'],
                                   seg=18 if r < 0.5 else 22))
    hy = (hood[1][0] + CF) / 2
    spots = [
        spot('spot_spoiler', spoil),
        spot('spot_roof', (0, (RF + RR) / 2, RTOP + 0.01)),
        spot('spot_hood', (0, hy, top_at(hood, hy))),
        spot('spot_exhaust_l', ex_l),
        spot('spot_exhaust_r', ex_r),
        spot('spot_underglow', (0, (AXF + AXR) / 2, ZB)),
        spot('spot_plate_f', (0, Y0 - 0.05, ZB + 0.32 if not drag else ZB + 0.10)),
        spot('spot_plate_r', (0, Y1 + 0.045, ZB + 0.30)),
    ]
    V.report(key, body, wheels)
    for w in wheels:
        a, b = V.bbox([w])
        print('[veh] %s %-18s bottom z = %.4f' % (key, w.name, a.z))
    for e in spots:
        print('[veh] %s %-16s game pos = %s' % (key, e.name, V.g(e.location)))
    fit = [[-s['seat_x'], SEAT, HIP], [s['seat_x'], SEAT, HIP]] if s['seats'] == 2 else [[0.0, SEAT, HIP]]
    print('[veh] %s seat_fit = %s  wheelbase %.2f  track %.2f' % (key, fit, AXR - AXF, 2 * s['WX_R']))
    glb = os.path.join(V.GLB_DIR, key + '.glb')
    V.export_glb([body] + extra + wheels + spots, glb)
    return glb


if __name__ == '__main__':
    a = V.args()
    todo = [k for k in ('rally', 'drift', 'drag') if k in a] or ['rally', 'drift', 'drag']
    for k in todo:
        glb = build(CARS[k])
        if 'norender' not in a:
            stem = CARS[k]['key']
            V.render(glb, os.path.join(V.RENDER_DIR, stem + '_front.png'), cam_dir=(1.0, -1.3, 0.5), res=(960, 640))
            V.render(glb, os.path.join(V.RENDER_DIR, stem + '_rear.png'), cam_dir=(-0.9, 1.3, 0.7), res=(960, 640))
            V.render(glb, os.path.join(V.RENDER_DIR, stem + '_side.png'), cam_dir=(1.0, 0.0, 0.1), res=(960, 512))
