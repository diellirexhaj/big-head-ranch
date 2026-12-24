"""Big Head Ranch - "Jinglebus" 10-seat party bus (project-made, original design).

Run:  blender -b --python-exit-code 1 -P art_src/scripts/vehicles/build_partybus.py [-- norender]
Out:  assets/models/vehicles/partybus.glb  +  art_src/renders/vehicles/partybus_*.png

An old snub-nosed ski shuttle: short hood, pod headlights, cream roof, a row of big windows you can
see every rider through, five rows of two-seat benches, roof rack and a string of party bulbs.
Metres, origin on the ground in the middle of the wheelbase, front = -Y, left = +X.
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix
import vehlib as V
from vehlib import box, cyl, cyl_between, ball, pane, rbox, fender, tube, extrude_outline, join

V.PALETTE.update({
    'paint': (0.80, 0.15, 0.17),
    'seat': (0.22, 0.42, 0.36),
    'red': (0.86, 0.14, 0.14),
    'wreath': (0.16, 0.46, 0.24),
})

AX_F, AX_R = -1.8, 1.8        # axle lines (Y)
WR, WW, WX = 0.46, 0.30, 0.95  # wheel radius, width, centre X
HW = 1.05                      # body half width
CF, CR = -1.5, 2.95            # cabin front / rear wall (Y)
FLOOR, SILL, WTOP, RTOP = 0.62, 1.34, 2.12, 2.44
ROWS = [-0.72, 0.06, 0.84, 1.62, 2.40]   # bench rows (Y of the sitter's hips)
SEAT_X, SEAT_TOP = 0.50, 1.02


def side_panel(x0, x1, y0, y1, z_bot, z_top, arches, m='paint', step=0.06):
    """Wall panel with wheel-arch cut-outs along its lower edge."""
    n = int(round((y1 - y0) / step))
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
    return extrude_outline(keep + [(y1, z_top), (y0, z_top)], x0, x1, m, angle=30)


def prism_y(outline_xz, y0, y1, m):
    """Closed XZ outline pushed along Y from y0 to y1."""
    ob = extrude_outline(outline_xz, y0, y1, m, angle=30)
    ob.data.transform(Matrix.Rotation(math.radians(90), 4, 'Z'))
    ob.data.update()
    return ob


def roof_outline(hw, z0, rise, n=16, p=3.0, lip=0.05):
    pts = [(-hw, z0 - lip), (hw, z0 - lip)]
    for i in range(n + 1):
        x = hw * math.cos(math.pi * i / n)
        k = min(abs(x) / hw, 1.0)
        pts.append((x, z0 + rise * (1 - k ** p) ** (1 / p)))
    return pts


def sb(loc, size, m, bevel=0.015):
    """Small / interior box: one bevel segment keeps the triangle count low."""
    return box(loc, size, m, bevel=bevel, bseg=1)


def build():
    V.reset()
    P = []
    arches = [(AX_F, WR, 0.53), (AX_R, WR, 0.53)]

    # ---- frame, floor
    P.append(sb((0, 0.2, 0.47), (1.40, 5.3, 0.26), 'dark', 0.03))
    P.append(sb((0, (CF + CR) / 2, FLOOR - 0.03), (2.0, CR - CF, 0.06), 'floor', 0.0))
    for s in (1, -1):
        # wheel wells inside the cabin (rear) so the tyres never show through the floor
        P.append(sb((s * 0.86, AX_R, 0.80), (0.30, 1.10, 0.42), 'floor', 0.02))

    # ---- walls
    for s in (1, -1):
        x0, x1 = (HW - 0.06, HW) if s > 0 else (-HW, -HW + 0.06)
        P.append(side_panel(x0, x1, CF, CR, 0.36, SILL, arches))
        # cream belt under the windows + dark trim line
        P.append(sb((s * (HW + 0.006), (CF + CR) / 2, 1.22), (0.03, CR - CF - 0.02, 0.17), 'cream', 0.008))
        P.append(sb((s * (HW + 0.008), (CF + CR) / 2, 1.105), (0.035, CR - CF - 0.02, 0.035), 'dark', 0.0))
        # rear wheel flare
        P.append(fender(AX_R, 0.56, s * (HW + 0.03), width=0.16, thick=0.06, m='dark', a0=186, a1=-6, n=10, z=WR))
        # window pillars
        for y in (CF + 0.05, -0.33, 0.45, 1.23, 2.01, CR - 0.05):
            P.append(sb((s * (HW - 0.03), y, (SILL + WTOP) / 2), (0.07, 0.10, WTOP - SILL + 0.02), 'paint', 0.012))
        # side glass (one long pane behind the pillars)
        P.append(pane((s * (HW - 0.03), CF + 0.03, SILL), (s * (HW - 0.03), CR - 0.03, SILL),
                      (s * (HW - 0.03), CR - 0.03, WTOP), (s * (HW - 0.03), CF + 0.03, WTOP)))
    # firewall (front, above the hood) and rear wall
    P.append(sb((0, CF + 0.03, (FLOOR + SILL) / 2), (2 * HW, 0.06, SILL - FLOOR), 'paint', 0.0))
    P.append(sb((0, CR - 0.03, (0.36 + SILL) / 2), (2 * HW, 0.06, SILL - 0.36), 'paint', 0.0))
    # windshield + rear window glass, centre posts
    P.append(pane((-HW + 0.04, CF + 0.02, SILL), (HW - 0.04, CF + 0.02, SILL),
                  (HW - 0.04, CF + 0.02, WTOP), (-HW + 0.04, CF + 0.02, WTOP)))
    P.append(pane((-HW + 0.04, CR - 0.03, SILL), (HW - 0.04, CR - 0.03, SILL),
                  (HW - 0.04, CR - 0.03, WTOP), (-HW + 0.04, CR - 0.03, WTOP)))
    P.append(sb((0, CF + 0.02, (SILL + WTOP) / 2), (0.06, 0.07, WTOP - SILL), 'paint', 0.01))
    P.append(sb((0, CR - 0.03, (SILL + WTOP) / 2), (0.34, 0.07, WTOP - SILL), 'paint', 0.01))
    for s in (1, -1):
        P.append(sb((s * 0.62, CR - 0.03, (SILL + WTOP) / 2), (0.07, 0.07, WTOP - SILL), 'paint', 0.01))
        # wipers
        P.append(cyl_between((s * 0.50, CF - 0.03, SILL + 0.02), (s * 0.20, CF - 0.03, SILL + 0.36), 0.014, 'dark', 5))

    # ---- roof: cream slab with rounded shoulders, round brow front and back
    P.append(prism_y(roof_outline(HW + 0.03, WTOP + 0.02, RTOP - WTOP - 0.02), CF - 0.06, CR + 0.04, 'cream'))
    P.append(rbox((0, CF - 0.04, 2.275), (2.10, 0.50, 0.30), 'cream', p=0.6, seg=14, ring=8))
    P.append(rbox((0, CR + 0.02, 2.275), (2.10, 0.36, 0.30), 'cream', p=0.6, seg=14, ring=8))
    # destination board over the windshield
    P.append(sb((0, CF - 0.27, 2.26), (1.10, 0.07, 0.17), 'dark', 0.02))
    P.append(sb((0, CF - 0.30, 2.26), (0.98, 0.04, 0.10), 'bulb_y', 0.0))
    # twin air horns
    for s in (1, -1):
        P.append(cyl((s * 0.30, CF + 0.22, RTOP + 0.05), 0.035, 0.34, 'metal', seg=8, r2=0.075, rot=(90, 0, 0)))
        P.append(sb((s * 0.30, CF + 0.34, RTOP - 0.01), (0.05, 0.08, 0.08), 'dark', 0.0))

    # ---- snout: hood, fenders, pod headlights, grille, bumper
    P.append(box((0, (CF - 2.62) / 2 - 0.0, 0.93), (1.50, 1.20, 0.68), 'paint', bevel=0.13, bseg=3))
    P.append(sb((0, -2.06, 1.275), (0.05, 1.02, 0.03), 'metal', 0.01))
    P.append(ball((0, -2.52, 1.30), 0.05, 'metal', seg=8, ring=5, scale=(1, 1.5, 1)))
    for s in (1, -1):
        P.append(fender(AX_F, 0.58, s * 0.945, width=0.40, thick=0.08, m='paint', a0=182, a1=-2, n=12, z=WR))
        # fender skirt fills the gap between fender and hood side
        P.append(sb((s * 0.78, AX_F, 0.80), (0.10, 0.90, 0.36), 'dark', 0.0))
        # pod headlight on the fender shoulder
        hx, hz = s * 0.80, 1.14
        P.append(cyl((hx, -2.30, hz), 0.150, 0.36, 'paint', seg=12, rot=(90, 0, 0), bevel=0.03))
        P.append(cyl((hx, -2.485, hz), 0.165, 0.05, 'metal', seg=12, rot=(90, 0, 0)))
        P.append(cyl((hx, -2.515, hz), 0.128, 0.03, 'lamp', seg=12, rot=(90, 0, 0)))
        # amber blinker on the fender nose
        P.append(sb((s * 0.95, -2.36, 0.74), (0.16, 0.06, 0.08), 'amber', 0.02))
        # tall cross-view mirror stalks
        P.append(cyl_between((s * 0.97, -2.02, 1.02), (s * 1.02, -2.10, 1.66), 0.018, 'dark', 6))
        P.append(cyl((s * 1.02, -2.11, 1.70), 0.115, 0.045, 'dark', seg=10, rot=(90, 0, 0)))
        P.append(cyl((s * 1.02, -2.085, 1.70), 0.095, 0.012, 'metal', seg=10, rot=(90, 0, 0)))
    # grille
    P.append(sb((0, -2.615, 0.93), (1.02, 0.05, 0.50), 'metal', 0.02))
    P.append(sb((0, -2.635, 0.93), (0.92, 0.04, 0.40), 'dark', 0.01))
    for k in range(4):
        P.append(sb((0, -2.655, 0.79 + k * 0.095), (0.90, 0.03, 0.03), 'metal', 0.0))
    # wreath on the grille
    ring = [(0.17 * math.cos(math.radians(a)), -2.69, 0.95 + 0.17 * math.sin(math.radians(a))) for a in range(0, 361, 36)]
    P.append(tube(ring, 0.05, 'wreath', sides=6, cap=False))
    P.append(ball((0, -2.73, 0.80), 0.055, 'red', seg=6, ring=4, scale=(1.6, 1, 1)))
    # bumpers + plates
    P.append(box((0, -2.76, 0.50), (2.16, 0.13, 0.17), 'metal', bevel=0.04, bseg=2))
    P.append(box((0, CR + 0.09, 0.50), (2.16, 0.13, 0.17), 'metal', bevel=0.04, bseg=2))
    for s in (1, -1):
        P.append(sb((s * 0.45, -2.66, 0.50), (0.10, 0.16, 0.10), 'dark', 0.0))
        P.append(sb((s * 0.45, CR + 0.02, 0.50), (0.10, 0.12, 0.10), 'dark', 0.0))
    P.append(sb((0, -2.83, 0.50), (0.42, 0.02, 0.12), 'cream', 0.01))

    # ---- rear: tail lights, blinkers, spare wheel, ladder
    for s in (1, -1):
        P.append(sb((s * 0.84, CR + 0.0, 1.08), (0.28, 0.04, 0.44), 'dark', 0.03))
        P.append(sb((s * 0.84, CR + 0.02, 1.02), (0.20, 0.05, 0.22), 'tail', 0.03))
        P.append(sb((s * 0.84, CR + 0.02, 1.22), (0.20, 0.05, 0.10), 'amber', 0.03))
        P.append(sb((s * 0.84, CR + 0.01, 2.02), (0.14, 0.05, 0.08), 'tail', 0.02))
    P.append(V.wheel_mesh_at((0, CR + 0.10, 0.98), r=0.34, w=0.20, facing=(0, 1, 0), seg=14, bolts=5))

    # ---- right side: folding door look + step; left side: flip-out stop paddle
    P.append(sb((-HW - 0.012, -0.90, 0.86), (0.03, 0.86, 0.90), 'cream', 0.01))
    for y in (-1.33, -0.90, -0.47):
        P.append(sb((-HW - 0.02, y, 0.86), (0.035, 0.035, 0.90), 'dark', 0.0))
    P.append(sb((-HW - 0.03, -0.80, 0.98), (0.03, 0.05, 0.16), 'metal', 0.008))
    P.append(sb((-HW - 0.03, -0.90, 0.36), (0.14, 0.80, 0.05), 'metal', 0.012))
    P.append(cyl((HW + 0.025, -0.95, 0.80), 0.17, 0.03, 'red', seg=8, rot=(0, 90, 0)))
    P.append(sb((HW + 0.043, -0.95, 0.80), (0.012, 0.22, 0.05), 'cream', 0.0))

    # ---- inside: dashboard, benches, grab poles
    P.append(sb((0, CF + 0.17, 1.19), (1.94, 0.24, 0.22), 'dark', 0.04))
    P.append(cyl_between((SEAT_X, CF + 0.20, 1.24), (SEAT_X, CF + 0.40, 1.36), 0.03, 'dark', 6))
    for k, y in enumerate(ROWS):
        for s in (1, -1):
            P.append(sb((s * 0.53, y + 0.02, SEAT_TOP - 0.06), (0.82, 0.44, 0.12), 'seat', 0.03))
            P.append(sb((s * 0.53, y + 0.28, 1.27), (0.82, 0.08, 0.54), 'seat', 0.03))
            P.append(sb((s * 0.16, y + 0.04, 0.76), (0.05, 0.30, 0.30), 'dark', 0.0))
            if k in (1, 3):
                P.append(cyl_between((s * 0.13, y + 0.28, 1.50), (s * 0.13, y + 0.28, WTOP + 0.02), 0.018, 'metal', 6))

    # ---- roof rack (cargo rides here) and the party bulbs
    rz = RTOP + 0.10
    for s in (1, -1):
        P.append(cyl_between((s * 0.72, 0.55, rz), (s * 0.72, 2.65, rz), 0.022, 'metal', 6))
        for y in (0.60, 1.60, 2.60):
            P.append(cyl_between((s * 0.72, y, RTOP - 0.10), (s * 0.72, y, rz), 0.018, 'metal', 5))
    for y in (0.55, 2.65):
        P.append(cyl_between((-0.72, y, rz), (0.72, y, rz), 0.022, 'metal', 6))
    cols = ('bulb_r', 'bulb_y', 'bulb_g')
    n = 12
    for s in (1, -1):
        P.append(sb((s * (HW + 0.045), (CF + CR) / 2, WTOP + 0.045), (0.012, CR - CF, 0.012), 'dark', 0.0))
        for i in range(n):
            y = CF + 0.15 + (CR - CF - 0.3) * i / (n - 1)
            P.append(ball((s * (HW + 0.05), y, WTOP - 0.005), 0.055, cols[(i + (0 if s > 0 else 1)) % 3], seg=6, ring=4,
                          scale=(0.9, 0.9, 1.25)))

    body = join(P, 'body')
    wheels = [
        V.make_wheel('wheel-front-left', (WX, AX_F, WR), WR, WW, bolts=6),
        V.make_wheel('wheel-front-right', (-WX, AX_F, WR), WR, WW, bolts=6),
        V.make_wheel('wheel-back-left', (WX, AX_R, WR), WR, WW, bolts=6),
        V.make_wheel('wheel-back-right', (-WX, AX_R, WR), WR, WW, bolts=6),
    ]
    V.report('partybus', body, wheels)
    fit = []
    for y in ROWS:
        fit += [[-SEAT_X, SEAT_TOP, y], [SEAT_X, SEAT_TOP, y]]
    print('[veh] partybus seat_fit =', fit)
    print('[veh] partybus roof rack floor (game) = (0, %.2f, %.2f) size 1.3 x 1.9' % (RTOP + 0.02, 1.6))
    glb = os.path.join(V.GLB_DIR, 'partybus.glb')
    V.export_glb([body] + wheels, glb)
    return glb


if __name__ == '__main__':
    glb = build()
    if 'norender' not in V.args():
        V.turntable(glb, 'partybus')
