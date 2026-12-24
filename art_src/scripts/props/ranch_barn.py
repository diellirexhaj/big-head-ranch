# The ranch barn: a snowed-in heap of beams (stage 0) and the three build stages up to a proper red barn
# (1 frame, 2 walls, 3 roof). Every stage is a whole model in the SAME frame, so stage n+1 sits exactly on n.
#   blender -b -P art_src/scripts/props/ranch_barn.py -- [--pics]
# Out: assets/models/full/art/barn_stage0_rubble.glb, barn_stage1_frame.glb, barn_stage2_walls.glb, barn_stage3_roof.glb
# Origin: ground, middle of the footprint. Front (big doors, gable end) = +Z in Godot.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

BW, BD = 9.0, 12.0          # wall lines: x across, y deep
HX, HY = BW * 0.5, BD * 0.5
Z0 = 0.25                   # top of the stone footing = bottom of the sill
EAVE = 4.25                 # top of the long walls
KNEE = (2.85, 6.45)         # gambrel knee (x, z)
RIDGE = 7.65
BAYS = [-6.0, -3.0, 0.0, 3.0, 6.0]
DOOR_F = (-1.7, 1.7, 3.5)   # front door x0, x1, top
DOOR_B = (-1.3, 1.3, 3.0)   # back door
LOFT = (-0.8, 0.8, 4.65, 5.95)
WINS = [(-4.5, 1.5), (-4.5, -1.5), (4.5, -4.5), (4.5, 4.5)]   # (wall x, bay centre y) small windows at 2.6
STALLS_X = (1.7, HX - 0.12)


def gambrel(x):
    """Height of the roof line over |x| (outer face of the wall boards)."""
    ax = abs(x)
    if ax >= KNEE[0]:
        t = (HX - ax) / (HX - KNEE[0])
        return EAVE + t * (KNEE[1] - EAVE)
    t = (KNEE[0] - ax) / KNEE[0]
    return KNEE[1] + t * (RIDGE - KNEE[1])


def footing(m, broken=False):
    pal = ("stone", "stone2", "stone3")
    k = 0
    for (a, b) in (((-HX, -HY), (HX, -HY)), ((-HX, HY), (HX, HY)), ((-HX, -HY), (-HX, HY)), ((HX, -HY), (HX, HY))):
        A, B = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
        L = (B - A).length
        n = int(L / 0.62)
        for i in range(n + 1):
            p = A + (B - A) * (i / n)
            if abs(p.y + HY) < 0.01 and DOOR_F[0] + 0.2 < p.x < DOOR_F[1] - 0.2:
                continue
            if abs(p.y - HY) < 0.01 and DOOR_B[0] + 0.2 < p.x < DOOR_B[1] - 0.2:
                continue
            if broken and k % 3:
                k += 1
                continue
            s = 0.5 + m.rnd.uniform(-0.06, 0.1)
            m.rock((s, s * 0.85, Z0 + 0.08), (p.x, p.y, 0.0), pal[k % 3], seed=k + 101, flat=0.18)
            k += 1


def frame(m, old=False):
    """Posts, sills, girts, plates, tie beams, gambrel rafters and braces."""
    wood = "old_wood" if old else "new_wood"
    wood2 = "old_wood2" if old else "new_wood2"
    end = "old_dark" if old else "new_end"
    s = 0.22
    # sills
    for y in (-HY, HY):
        m.board((-HX - 0.1, y, Z0 + 0.1), (HX + 0.1, y, Z0 + 0.1), 0.24, 0.2, wood2, end_m=end, jitter=0.004)
    for x in (-HX, HX):
        m.board((x, -HY - 0.1, Z0 + 0.1), (x, HY + 0.1, Z0 + 0.1), 0.24, 0.2, wood2, end_m=end, jitter=0.004)
    # posts on the long walls and the gable walls
    for x in (-HX, HX):
        for y in BAYS:
            m.box((s, s, EAVE - Z0), (x, y, (EAVE + Z0) * 0.5), wood, jitter=0.004, top_m=end)
    for y in (-HY, HY):
        dx = DOOR_F if y < 0 else DOOR_B
        for x in (dx[0], dx[1], -KNEE[0] + 0.4, KNEE[0] - 0.4):
            top = gambrel(x) - 0.15
            m.box((s * 0.9, s * 0.9, top - Z0), (x, y, (top + Z0) * 0.5), wood, jitter=0.004, top_m=end)
        # door header and loft door frame
        m.board((dx[0] - 0.15, y, dx[2] + 0.1), (dx[1] + 0.15, y, dx[2] + 0.1), 0.2, 0.2, wood2, end_m=end)
        m.board((-KNEE[0] + 0.3, y, EAVE - 0.1), (KNEE[0] - 0.3, y, EAVE - 0.1), 0.2, 0.2, wood2, end_m=end)
    # girts (mid-height rails) between posts, skipping the door openings
    for x in (-HX, HX):
        m.board((x, -HY, 2.2), (x, HY, 2.2), 0.14, 0.16, wood2, up=(1, 0, 0), end_m=end)
    for y in (-HY, HY):
        dx = DOOR_F if y < 0 else DOOR_B
        m.board((-HX, y, 2.2), (dx[0], y, 2.2), 0.14, 0.16, wood2, up=(0, 1, 0), end_m=end)
        m.board((dx[1], y, 2.2), (HX, y, 2.2), 0.14, 0.16, wood2, up=(0, 1, 0), end_m=end)
    # top plates and tie beams (the tie beams carry the loft at the back)
    for x in (-HX, HX):
        m.board((x, -HY - 0.12, EAVE - 0.1), (x, HY + 0.12, EAVE - 0.1), 0.24, 0.2, wood2, end_m=end, jitter=0.004)
    for y in BAYS:
        m.board((-HX, y, EAVE - 0.3), (HX, y, EAVE - 0.3), 0.18, 0.24, wood2, end_m=end, jitter=0.004)
    # knee braces post -> tie beam
    for x in (-HX, HX):
        sx = 1 if x < 0 else -1
        for y in BAYS:
            m.board((x + sx * 0.1, y, EAVE - 1.2), (x + sx * 0.95, y, EAVE - 0.4), 0.1, 0.12, wood, up=(0, 1, 0), end_m=end)
    # gambrel rafters at every bay plus the two gable ends, collar ties at the knee
    for y in BAYS:
        for sx in (-1, 1):
            m.board((sx * (HX + 0.15), y, EAVE - 0.05), (sx * KNEE[0], y, KNEE[1]), 0.12, 0.2, wood, up=(0, 1, 0), end_m=end)
            m.board((sx * KNEE[0], y, KNEE[1]), (0.0, y, RIDGE - 0.08), 0.12, 0.2, wood, up=(0, 1, 0), end_m=end)
        m.board((-KNEE[0], y, KNEE[1] - 0.12), (KNEE[0], y, KNEE[1] - 0.12), 0.14, 0.18, wood2, up=(0, 1, 0), end_m=end)
    # ridge board and purlins at the knee
    m.board((0, -HY - 0.15, RIDGE - 0.05), (0, HY + 0.15, RIDGE - 0.05), 0.06, 0.24, wood2, up=(1, 0, 0), end_m=end)
    for sx in (-1, 1):
        m.board((sx * KNEE[0], -HY - 0.15, KNEE[1] + 0.04), (sx * KNEE[0], HY + 0.15, KNEE[1] + 0.04), 0.16, 0.16, wood2, end_m=end)
    # long-wall diagonal bracing in the end bays
    for x in (-HX, HX):
        for (ya, yb) in ((-HY, -HY + 3.0), (HY, HY - 3.0)):
            m.board((x, ya + (0.15 if ya < 0 else -0.15), Z0 + 0.3), (x, yb, 2.1), 0.1, 0.12, wood, up=(1, 0, 0), end_m=end)


def wall_panel(m, x0, x1, z0, z1, y, front, mats=("barn_red", "barn_red2"), inner="old_wood"):
    """A red board-and-batten panel in a gable/long wall plane. front: the outward normal sign (-1 = -y face)."""
    if x1 - x0 < 0.02 or z1 - z0 < 0.02:
        return
    t = 0.05
    yo = y + front * 0.14
    pts = [(x0, yo, z0), (x1, yo, z0), (x1, yo, z1), (x0, yo, z1)]
    if front > 0:
        pts = [pts[1], pts[0], pts[3], pts[2]]
    m.slab(pts, t, mats[int(abs(x0 * 3.1)) % 2], side_m=mats[1], bot_m=inner)
    xx = x0 + 0.2
    while xx < x1 - 0.1:
        m.strip((xx, yo, z0 + 0.02), (xx, yo, z1 - 0.02), 0.07, 0.035, mats[1], (0, front, 0))
        xx += 0.42


def side_panel(m, y0, y1, z0, z1, x, out, mats=("barn_red", "barn_red2"), inner="old_wood"):
    if y1 - y0 < 0.02 or z1 - z0 < 0.02:
        return
    t = 0.05
    xo = x + out * 0.14
    pts = [(xo, y0, z0), (xo, y1, z0), (xo, y1, z1), (xo, y0, z1)]
    if out < 0:
        pts = [pts[1], pts[0], pts[3], pts[2]]
    m.slab(pts, t, mats[int(abs(y0 * 2.3)) % 2], side_m=mats[1], bot_m=inner)
    yy = y0 + 0.2
    while yy < y1 - 0.1:
        m.strip((xo, yy, z0 + 0.02), (xo, yy, z1 - 0.02), 0.07, 0.035, mats[1], (out, 0, 0))
        yy += 0.42


def gable_panel(m, x0, x1, z0, y, front, mats=("barn_red", "barn_red2"), inner="old_wood"):
    """A board-and-batten piece of a gable end from x0 to x1, bottom z0, top on the roof line."""
    xs = [x0] + [x for x in (-KNEE[0], 0.0, KNEE[0]) if x0 < x < x1] + [x1]
    yo = y + front * 0.14
    top = [(x, gambrel(x) - 0.02) for x in reversed(xs) if gambrel(x) - 0.02 > z0 + 0.01]
    pts = [(x0, yo, z0), (x1, yo, z0)] + [(x, yo, z) for (x, z) in top]
    if front > 0:
        pts = list(reversed(pts))
    m.slab(pts, 0.05, mats[0], side_m=mats[1], bot_m=inner)
    xx = x0 + 0.2
    while xx < x1 - 0.1:
        zt = gambrel(xx) - 0.1
        if zt > z0 + 0.1:
            m.strip((xx, yo, z0 + 0.02), (xx, yo, zt), 0.07, 0.035, mats[1], (0, front, 0))
        xx += 0.42


def walls(m):
    # long walls: panels per bay, with a small window in some bays
    for x in (-HX, HX):
        out = -1 if x < 0 else 1
        for (ya, yb) in zip(BAYS[:-1], BAYS[1:]):
            yc = (ya + yb) * 0.5
            win = (x, yc) in WINS
            if win:
                side_panel(m, ya, yb, Z0, 2.25, x, out)
                side_panel(m, ya, yc - 0.45, 2.25, 2.95, x, out)
                side_panel(m, yc + 0.45, yb, 2.25, 2.95, x, out)
                side_panel(m, ya, yb, 2.95, EAVE, x, out)
                xo = x + out * 0.15
                m.box((0.04, 0.86, 0.66), (xo - out * 0.03, yc, 2.6), "hole")
                for dy in (-0.5, 0.5):
                    m.box((0.06, 0.1, 0.86), (xo, yc + dy, 2.6), "trim")
                for dz in (-0.38, 0.38):
                    m.box((0.06, 1.1, 0.1), (xo, yc, 2.6 + dz), "trim")
                m.box((0.05, 0.06, 0.66), (xo, yc, 2.6), "trim")
            else:
                side_panel(m, ya, yb, Z0, EAVE, x, out)
    # gable walls with their doors: lower part up to the eave, then the gambrel gable in strips
    for y in (-HY, HY):
        front = -1 if y < 0 else 1
        dx = DOOR_F if y < 0 else DOOR_B
        wall_panel(m, -HX, dx[0], Z0, EAVE, y, front)
        wall_panel(m, dx[1], HX, Z0, EAVE, y, front)
        wall_panel(m, dx[0], dx[1], dx[2], EAVE, y, front)
        # gable above the eave: polygons whose top follows the gambrel line exactly (no stepped gaps)
        if y < 0:
            gable_panel(m, -HX, LOFT[0], EAVE, y, front)
            gable_panel(m, LOFT[1], HX, EAVE, y, front)
            wall_panel(m, LOFT[0], LOFT[1], EAVE, LOFT[2], y, front)
            gable_panel(m, LOFT[0], LOFT[1], LOFT[3], y, front)
        else:
            gable_panel(m, -HX, HX, EAVE, y, front)
        # white trim: corner boards, door frame, loft door frame, eave line
        yo = y + front * 0.19
        for x in (-HX - 0.02, HX + 0.02):
            m.box((0.2, 0.05, EAVE - Z0), (x, yo, (EAVE + Z0) * 0.5), "trim")
        for x in (dx[0] - 0.06, dx[1] + 0.06):
            m.box((0.14, 0.06, dx[2]), (x, yo, dx[2] * 0.5), "trim")
        m.box((dx[1] - dx[0] + 0.3, 0.06, 0.14), ((dx[0] + dx[1]) * 0.5, yo, dx[2] + 0.07), "trim")
        if y < 0:
            for x in (LOFT[0] - 0.05, LOFT[1] + 0.05):
                m.box((0.1, 0.06, LOFT[3] - LOFT[2]), (x, yo, (LOFT[2] + LOFT[3]) * 0.5), "trim")
            for z in (LOFT[2] - 0.05, LOFT[3] + 0.05):
                m.box((LOFT[1] - LOFT[0] + 0.2, 0.06, 0.1), (0, yo, z), "trim")
            m.box((LOFT[1] - LOFT[0] - 0.02, 0.03, LOFT[3] - LOFT[2] - 0.02), (0, y + 0.06, (LOFT[2] + LOFT[3]) * 0.5), "hole")
    for x in (-HX, HX):
        out = -1 if x < 0 else 1
        for y in (-HY - 0.02, HY + 0.02):
            m.box((0.05, 0.2, EAVE - Z0), (x + out * 0.19, y, (EAVE + Z0) * 0.5), "trim")
    # inside: earth floor, aisle boards, four stalls on the right side (stall 3 has the loose board)
    m.box((BW - 0.3, BD - 0.3, 0.06), (0, 0, 0.03), "in_earth")
    m.part("body")


def stalls(m):
    x0, x1 = STALLS_X
    h = 1.45
    for k, y in enumerate(BAYS):
        # partition walls between the stalls (and at both ends)
        yy = max(-HY + 0.16, min(HY - 0.16, y))
        n = 5
        for j in range(n):
            z = 0.12 + j * (h - 0.12) / n
            m.board((x0, yy, z + 0.12), (x1, yy, z + 0.12), 0.26, 0.05, ("old_wood", "old_wood3", "old_wood2")[(j + k) % 3], up=(0, 1, 0))
        m.box((0.14, 0.14, h + 0.25), (x0, yy, (h + 0.25) * 0.5), "old_dark")
    for k, (ya, yb) in enumerate(zip(BAYS[:-1], BAYS[1:])):
        yc = (ya + yb) * 0.5
        # straw bed and a half door to the aisle (open a little)
        m.slab([(x0 + 0.1, ya + 0.12, 0.1), (x1, ya + 0.12, 0.1), (x1, yb - 0.12, 0.1), (x0 + 0.1, yb - 0.12, 0.1)], 0.05, "in_straw", side_m="straw2")
        for (a, b) in ((ya + 0.1, yc - 0.65), (yc + 0.65, yb - 0.1)):
            for z in (0.45, 1.0, 1.42):
                m.board((x0, a, z), (x0, b, z), 0.14, 0.05, "old_wood2", up=(1, 0, 0))
        with m.at((x0, yc - 0.6, 0.0), (0, 0, -35 if k != 2 else -10)):
            for z in (0.4, 0.8, 1.2):
                m.box((0.05, 1.18, 0.2), (0.0, 0.59, z), "old_wood")
            m.board((0.0, 0.05, 0.3), (0.0, 1.13, 1.3), 0.1, 0.05, "old_wood3", up=(1, 0, 0))
        # number boards on the posts
        m.box((0.03, 0.2, 0.2), (x0 - 0.09, yc - 0.6, 1.6), "trim")
        for d in range(k + 1):
            m.box((0.02, 0.025, 0.12), (x0 - 0.105, yc - 0.6 - 0.045 * k * 0.5 + d * 0.045, 1.6), "ink")
        if k == 2:
            # stall three: one floorboard sits proud and darker - something is under it
            m.board((x0 + 1.0, yc - 0.6, 0.17), (x0 + 1.9, yc - 0.55, 0.21), 0.24, 0.04, "old_dark", up=(0, -0.05, 1))
        # a feed rack and water bucket hook on the back wall
        m.box((0.3, 1.2, 0.35), (x1 - 0.2, yc, 1.1), "old_wood2")


def loft_and_inside(m):
    # loft floor over the back bay with a ladder; storage shelves and crates on the left
    y0, y1 = BAYS[-2], HY - 0.12
    n = 14
    for k in range(n):
        x = -HX + 0.15 + (k + 0.5) * (BW - 0.3) / n
        m.board((x, y0 - 0.15, EAVE - 0.14), (x, y1, EAVE - 0.14), (BW - 0.3) / n - 0.01, 0.05, ("in_floor", "in_floor2", "in_floor3")[k % 3])
    for xx in (-0.6, -0.1):
        m.board((xx, y0 - 1.3, 0.05), (xx, y0 - 0.1, EAVE - 0.1), 0.07, 0.07, "old_wood", up=(0, -1, 0))
    for k in range(10):
        z = 0.35 + k * 0.38
        if z > EAVE - 0.2:
            break
        f = (z - 0.05) / (EAVE - 0.15)
        yy = y0 - 1.3 + f * 1.2
        m.board((-0.65, yy, z), (-0.05, yy, z), 0.05, 0.05, "old_wood3", up=(0, 0, 1))
    # hay up in the loft (bales)
    for k, (x, y, z, rz) in enumerate(((-3.2, 4.0, 0, 5), (-2.3, 4.0, 0, -3), (-3.0, 5.0, 0, 90), (-2.75, 4.5, 0.43, 2),
                                       (2.7, 4.4, 0, 10), (3.4, 4.2, 0, -6), (3.0, 5.2, 0, 85))):
        m.box((0.9, 0.5, 0.43), (x, y, EAVE - 0.11 + z + 0.215), "straw" if k % 2 else "straw2", rot=(0, 0, rz), jitter=0.01)
    # storage wall on the left: shelves (storage door spot) and a few crates
    x = -HX + 0.45
    for ya in (-4.2, 0.6):
        for z in (0.05, 0.75, 1.45, 2.15):
            m.box((0.6, 2.4, 0.05), (x, ya + 1.2, z + 0.025), "old_wood2")
        for dy in (0.05, 2.35):
            m.box((0.6, 0.06, 2.25), (x, ya + dy, 1.12), "old_dark")
        m.box((0.5, 0.6, 0.45), (x, ya + 0.6, 0.31), "new_wood2")
        m.box((0.5, 0.5, 0.4), (x, ya + 1.6, 1.0), "new_wood")
        m.cyl(0.25, 0.25, 0.6, (x, ya + 1.75, 0.08), "old_wood3", seg=10)


def doors(m):
    """Two sliding door leaves on their rail, slid open beside the opening (parts door_l / door_r)."""
    y = -HY - 0.27
    h = DOOR_F[2] - 0.05
    w = (DOOR_F[1] - DOOR_F[0]) * 0.5 + 0.05
    m.board((-HX + 0.3, y + 0.04, h + 0.15), (HX - 0.3, y + 0.04, h + 0.15), 0.1, 0.06, "iron", up=(0, -1, 0))
    for side, name in ((-1, "door_l"), (1, "door_r")):
        cx = side * (DOOR_F[1] + w * 0.5 - 0.1)
        m.part(name, origin=(cx, y, 0.0))
        m.box((w, 0.07, h), (cx, y, h * 0.5 + 0.05), "barn_red")
        xx = cx - w * 0.5 + 0.21
        while xx < cx + w * 0.5 - 0.1:
            m.strip((xx, y - 0.035, 0.07), (xx, y - 0.035, h + 0.03), 0.07, 0.03, "barn_red2", (0, -1, 0))
            xx += 0.42
        yo = y - 0.06
        for z in (0.12, h * 0.5 + 0.05, h - 0.02):
            m.box((w, 0.05, 0.16), (cx, yo, z), "trim")
        for zx in (-1, 1):
            m.box((0.14, 0.05, h), (cx + zx * (w * 0.5 - 0.07), yo, h * 0.5 + 0.05), "trim")
        for (za, zb) in ((0.12, h * 0.5 + 0.05), (h * 0.5 + 0.05, h - 0.02)):
            m.board((cx - w * 0.5 + 0.1, yo - 0.005, za + 0.05), (cx + w * 0.5 - 0.1, yo - 0.005, zb - 0.05), 0.13, 0.05, "trim", up=(0, -1, 0))
            m.board((cx + w * 0.5 - 0.1, yo - 0.01, za + 0.05), (cx - w * 0.5 + 0.1, yo - 0.01, zb - 0.05), 0.13, 0.05, "trim", up=(0, -1, 0))
        for zx in (-0.35, 0.35):
            m.cyl(0.07, 0.07, 0.05, (cx + zx * w, y + 0.0, h + 0.12), "iron", rot=(90, 0, 0), seg=8)
        m.part("body")
    # loft door (closed, small) and hay hook beam
    m.box((LOFT[1] - LOFT[0] - 0.04, 0.06, LOFT[3] - LOFT[2] - 0.04), (0, -HY - 0.2, (LOFT[2] + LOFT[3]) * 0.5), "barn_red2")
    m.board((-0.65, -HY - 0.24, LOFT[2] + 0.1), (0.65, -HY - 0.24, LOFT[3] - 0.1), 0.1, 0.04, "trim", up=(0, -1, 0))
    m.board((0, -HY + 0.3, RIDGE - 0.3), (0, -HY - 1.1, RIDGE - 0.3), 0.16, 0.18, "old_wood2", end_m="new_end")
    m.cyl(0.015, 0.015, 0.5, (0, -HY - 1.0, RIDGE - 0.85), "iron", seg=5)
    m.ring(0.08, 0.015, (0, -HY - 1.0, RIDGE - 0.93), "iron", seg=8, tseg=4, rot=(0, 0, 90), arc=220)
    # back door: plank leaves closed
    y = HY + 0.22
    for side in (-1, 1):
        cx = side * (DOOR_B[1] - DOOR_B[0]) * 0.25
        m.box(((DOOR_B[1] - DOOR_B[0]) * 0.5 - 0.02, 0.06, DOOR_B[2] - 0.05), (cx, y, DOOR_B[2] * 0.5), "barn_red2")
        m.board((cx - 0.5, y + 0.04, 0.3), (cx + 0.5, y + 0.04, DOOR_B[2] - 0.3), 0.12, 0.04, "trim", up=(0, 1, 0))


def roof(m):
    """Gambrel roof of grey tin with standing ribs, overhangs, white fascia, a cupola with a weathervane."""
    m.part("roof")
    ov_y = 0.45
    planes = []
    for sx in (-1, 1):
        lo = (sx * (HX + 0.55), EAVE - 0.2)
        kn = (sx * KNEE[0], KNEE[1] + 0.2)
        rg = (0.0, RIDGE + 0.12)
        planes.append((lo, kn))
        planes.append((kn, rg))
    for (a, b) in planes:
        p0 = Vector((a[0], -HY - ov_y, a[1]))
        p1 = Vector((a[0], HY + ov_y, a[1]))
        p2 = Vector((b[0], HY + ov_y, b[1]))
        p3 = Vector((b[0], -HY - ov_y, b[1]))
        pts = [p0, p1, p2, p3]
        nrm = (p1 - p0).cross(p3 - p0)
        if nrm.z < 0:
            pts = [p0, p3, p2, p1]
        nrm = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
        m.slab(pts, 0.06, "barn_roof", side_m="trim", bot_m="old_wood2")
        y = -HY - ov_y + 0.3
        k = 0
        while y < HY + ov_y - 0.1:
            m.strip(Vector((a[0], y, a[1])) + nrm * 0.0, Vector((b[0], y, b[1])), 0.05, 0.04, "barn_roof2" if k % 2 else "barn_roof", nrm)
            y += 0.6
            k += 1
    # ridge cap
    m.board((0, -HY - ov_y, RIDGE + 0.16), (0, HY + ov_y, RIDGE + 0.16), 0.36, 0.05, "barn_roof2")
    # fascia boards on the gable ends
    for y in (-HY - ov_y - 0.02, HY + ov_y + 0.02):
        for (a, b) in planes:
            m.board((a[0], y, a[1] - 0.06), (b[0], y, b[1] - 0.06), 0.24, 0.05, "trim", up=(0, 1 if y > 0 else -1, 0))
    # hay hood over the loft door
    y = -HY - ov_y
    for sx in (-1, 1):
        m.slab([(0, y - 0.9, RIDGE + 0.12), (0, -HY, RIDGE + 0.12), (sx * 0.9, -HY, RIDGE - 0.55), (sx * 0.9, y - 0.9, RIDGE - 0.55)][::(1 if sx < 0 else -1)],
               0.05, "barn_roof", side_m="trim", bot_m="old_wood2")
    m.prism([(-0.85, RIDGE - 0.55), (0.85, RIDGE - 0.55), (0.0, RIDGE + 0.08)], 0.06, (0, y - 0.9, 0), "trim")
    # cupola on the ridge
    cz = RIDGE + 0.1
    m.box((1.0, 1.0, 0.25), (0, 1.5, cz + 0.12), "trim")
    m.box((0.86, 0.86, 0.75), (0, 1.5, cz + 0.62), "barn_red")
    for (dx, dy) in ((0, -0.44), (0, 0.44), (-0.44, 0), (0.44, 0)):
        for k in range(4):
            m.box((0.6 if dx == 0 else 0.03, 0.03 if dx == 0 else 0.6, 0.06), (dx, 1.5 + dy, cz + 0.36 + k * 0.15), "trim", rot=((25, 0, 0) if dx == 0 else (0, 25, 0)))
    m.prism([(-0.62, 0.0), (0.62, 0.0), (0.0, 0.5)], 1.24, (0, 1.5, cz + 1.0), "barn_roof", side_m="barn_roof2")
    m.cyl(0.02, 0.02, 0.7, (0, 1.5, cz + 1.4), "iron", seg=5)
    m.board((-0.32, 1.5, cz + 1.95), (0.32, 1.5, cz + 1.95), 0.03, 0.03, "iron")
    m.prism([(0.32, 0.0), (0.18, 0.08), (0.18, -0.08)], 0.02, (0, 1.5, cz + 1.95), "iron", rot=(90, 0, 0))
    m.slab([(-0.34, 1.5, cz + 1.85), (-0.18, 1.5, cz + 1.85), (-0.18, 1.5, cz + 2.05), (-0.34, 1.5, cz + 2.05)], 0.02, "iron")
    m.part("body")


def colliders(m, stage):
    if stage >= 2:
        t = 0.3
        h = EAVE - 0.0
        m.col((t, BD, h), (-HX, 0, h * 0.5))
        m.col((t, BD, h), (HX, 0, h * 0.5))
        for y, dx in ((-HY, DOOR_F), (HY, DOOR_B)):
            m.col((dx[0] + HX, t, h), ((-HX + dx[0]) * 0.5, y, h * 0.5))
            m.col((HX - dx[1], t, h), ((HX + dx[1]) * 0.5, y, h * 0.5))
            m.col((dx[1] - dx[0], t, h - dx[2]), (0, y, (h + dx[2]) * 0.5))
        x0, x1 = STALLS_X
        for y in BAYS:
            m.col((x1 - x0, 0.1, 1.5), ((x0 + x1) * 0.5, max(-HY + 0.16, min(HY - 0.16, y)), 0.75))
        m.col((0.7, 2.5, 2.3), (-HX + 0.45, -3.0, 1.15))
        m.col((0.7, 2.5, 2.3), (-HX + 0.45, 1.8, 1.15))
    else:
        for x in (-HX, HX):
            for y in BAYS:
                m.col((0.24, 0.24, EAVE), (x, y, EAVE * 0.5))


def rubble(m):
    """Stage 0: the old barn fallen in on itself under snow - the front gable wall lies tilted on a heap of
    beams and boards, roof sheets slid off to the sides, post stumps still stand, old planks to pull out."""
    footing(m, broken=True)
    r = m.rnd
    # the heap itself: broken boards and earth under snow
    m.mound((BW * 0.8, BD * 0.75, 1.3), (0.0, 0.6, 0.0), "snow2", seed=7, seg=12, rings=4, rough=0.2)
    m.mound((BW * 0.5, BD * 0.45, 2.0), (0.4, 1.6, 0.0), "snow", seed=9, seg=11, rings=4, rough=0.22)
    # standing post stumps, one still holding a piece of plate
    m.box((0.24, 0.24, 3.4), (-HX, HY, 1.7 + Z0), "old_wood", rot=(4, -6, 0), jitter=0.01, top_m="old_dark")
    m.board((-HX - 0.1, HY + 0.1, 3.45), (-HX + 0.4, HY - 2.2, 2.2), 0.24, 0.2, "old_wood2", brk=(0, 0.3))
    m.box((0.24, 0.24, 1.6), (HX, -HY, 0.8 + Z0), "old_wood2", rot=(-8, 5, 0), top_m="old_dark")
    m.box((0.22, 0.22, 2.6), (HX, HY, 1.3 + Z0), "old_wood", rot=(0, 14, 0), top_m="old_dark")
    m.box((0.22, 0.22, 2.0), (-HX, -3.0, 1.0 + Z0), "old_wood3", rot=(-10, -18, 0), top_m="old_dark")
    # the front gable wall fallen forward, lying tilted on the heap: red boards, white trim, the loft door frame
    with m.at((0.3, -5.2, 0.25), (28, 3, -6)):
        top = [(HX, 0.0)] + [(x, gambrel(x) - EAVE + 1.2) for x in (KNEE[0], 0.0, -KNEE[0])] + [(-HX, 0.0)]
        m.slab([(x, yy, 0.0) for (x, yy) in top], 0.06, "barn_red2", side_m="barn_red", bot_m="old_wood")
        xx = -HX + 0.2
        while xx < HX - 0.1:
            tz = gambrel(xx) - EAVE + 1.1
            m.strip((xx, 0.05, 0.0), (xx, tz, 0.0), 0.07, 0.035, "barn_red", (0, 0, 1))
            xx += 0.42
        for (a, b) in zip(top[:-1], top[1:]):
            m.board((a[0], a[1], 0.05), (b[0], b[1], 0.05), 0.2, 0.05, "trim", up=(0, 0, 1))
        for x in (LOFT[0], LOFT[1]):
            m.box((0.1, 1.4, 0.06), (x, 2.25, 0.06), "trim")
        for yy in (1.55, 2.95):
            m.box((1.8, 0.1, 0.06), (0.0, yy, 0.06), "trim")
        m.box((1.55, 1.3, 0.02), (0.0, 2.25, 0.04), "hole")
        m.box((1.3, 0.9, 0.03), (-2.6, 0.9, 0.05), "hole")
        m.mound((3.2, 1.6, 0.25), (1.6, 1.0, 0.05), "snow", seed=31, seg=9)
    # the roof sheets slid off to both sides, leaning on the heap
    for (cx, cy, cz, rx, ry, rz, w, d) in ((-3.0, 2.0, 1.1, 6, 34, 4, 3.0, 6.0), (3.1, 1.2, 1.2, -6, -32, -6, 3.0, 5.4),
                                           (1.4, 4.6, 1.5, -26, -8, 12, 3.4, 2.6)):
        with m.at((cx, cy, cz), (rx, ry, rz)):
            m.slab([(-w * 0.5, -d * 0.5, 0), (w * 0.5, -d * 0.5, 0), (w * 0.5, d * 0.5, 0), (-w * 0.5, d * 0.5, 0)], 0.05, "barn_roof",
                   side_m="rust", bot_m="old_wood2")
            y = -d * 0.5 + 0.2
            k = 0
            while y < d * 0.5 - 0.1:
                m.strip((-w * 0.5, y, 0), (w * 0.5, y, 0), 0.05, 0.04, "rust" if k % 3 == 0 else "barn_roof2", (0, 0, 1))
                y += 0.6
                k += 1
            m.mound((w * 0.6, d * 0.55, 0.2), (0.1, 0.2, 0.0), "snow", seed=int(cx * 10) + 5, seg=10)
    # beams and rafters sticking out of the heap at angles
    beams = [((-3.8, -4.6, 0.3), (-0.8, -1.6, 2.6)), ((3.8, 3.0, 0.2), (0.8, 0.0, 3.0)), ((-4.0, 4.0, 0.3), (-1.2, 2.8, 2.7)),
             ((2.6, 5.6, 0.15), (2.0, 1.6, 2.9)), ((-0.6, 5.8, 0.2), (0.6, 2.6, 3.2)), ((-3.4, 0.4, 0.4), (1.6, 0.9, 2.4)),
             ((0.8, -5.0, 0.2), (2.6, -2.0, 1.9)), ((4.2, -1.8, 0.2), (1.2, 1.8, 2.5)), ((-2.0, 1.0, 2.0), (-2.6, 5.0, 2.2))]
    for k, (a, b) in enumerate(beams):
        m.board(a, b, 0.2, 0.22, ("old_wood", "old_wood2", "old_dark", "old_wood3")[k % 4], up=(0, 0, 1), brk=(0.05, 0.3), jitter=0.01)
    with m.at((2.4, 3.2, 0.5), (0, -58, 24)):
        m.board((-HX, 0, 0), (-KNEE[0], 0, KNEE[1] - EAVE), 0.12, 0.2, "old_wood")
        m.board((-KNEE[0], 0, KNEE[1] - EAVE), (-0.4, 0, RIDGE - EAVE - 0.3), 0.12, 0.2, "old_wood", brk=(0, 0.3))
    # loose red wall boards around the heap
    for k in range(18):
        a = r.uniform(0, 2 * math.pi)
        rr = r.uniform(3.2, 5.2)
        cx, cy = math.cos(a) * rr * 0.75, math.sin(a) * rr
        L = r.uniform(1.4, 2.8)
        ang = a + r.uniform(-0.5, 0.5)
        z = r.uniform(0.15, 0.6)
        m.board((cx - math.cos(ang) * L * 0.5, cy - math.sin(ang) * L * 0.5, z),
                (cx + math.cos(ang) * L * 0.5, cy + math.sin(ang) * L * 0.5, z + r.uniform(0.2, 1.0)),
                0.3, 0.04, ("barn_red2", "barn_red", "old_wood3")[k % 3], up=(r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), 1), brk=(0.1, 0.2))
    # the plank stack the first hour pulls from: old planks in a rough heap at the front left (+ one dropped)
    with m.at((-2.6, -HY - 0.4, 0.0), (0, 0, 8)):
        for j in range(4):
            for i in range(4 - (j > 2)):
                m.board((-0.8, (i - 1.5) * 0.2, 0.03 + j * 0.05), (0.8, (i - 1.5) * 0.2 + r.uniform(-0.05, 0.05), 0.03 + j * 0.05),
                        0.18, 0.045, ("old_wood", "old_wood3", "old_wood2")[(i + j) % 3], end_m="log_end", jitter=0.004)
    m.board((-4.0, -HY - 1.0, 0.05), (-2.4, -HY - 1.6, 0.05), 0.18, 0.045, "old_wood3", end_m="log_end")
    for k in range(7):
        m.rock((0.46, 0.4, 0.32), (r.uniform(-HX, HX), -HY - r.uniform(0.2, 1.0) if k < 4 else HY + r.uniform(0.2, 1.0), 0.0),
               ("stone", "stone2", "stone3")[k % 3], seed=200 + k)
    for k, (x, y, sx, sy, h) in enumerate(((-3.8, 0.0, 2.4, 6.4, 0.9), (3.8, -1.0, 2.4, 5.6, 1.0), (0.2, 5.2, 5.4, 2.2, 1.1),
                                            (1.4, -4.8, 3.8, 2.0, 0.6), (0.6, 2.2, 3.0, 3.0, 2.4))):
        m.mound((sx, sy, h), (x, y, 0.0), "snow" if k % 2 else "snow2", seed=50 + k, seg=10)
    m.col((7.0, 9.0, 1.4), (0.0, 0.6, 0.7))
    m.anchor("rubble_planks", (-2.6, -HY - 1.0, 0.0))
    m.anchor("barn_site", (0.0, -HY - 2.0, 0.0))


def barn(name, stage):
    m = P.Model(name)
    if stage == 0:
        rubble(m)
        m.save()
        return m
    footing(m)
    frame(m)
    if stage >= 2:
        walls(m)
        stalls(m)
    if stage >= 3:
        loft_and_inside(m)
        doors(m)
        roof(m)
    colliders(m, stage)
    if stage >= 3:
        m.indoor(lambda c: abs(c.x) < HX + 0.1 and abs(c.y) < HY + 0.1 and c.z < 7.4, parts=("body",), merge={"log2": "log", "log_end": "log", "old_wood2": "old_wood", "old_wood3": "old_wood", "stone2": "stone", "stone3": "stone", "new_wood2": "new_wood", "new_end": "new_wood", "barn_red2": "barn_red", "walnut2": "old_dark"})
    m.anchor("barn_door", (0.0, -HY - 1.2, 0.0))
    m.anchor("barn_stall_3", ((STALLS_X[0] + STALLS_X[1]) * 0.5, 1.5, 0.1))
    m.anchor("storage_door", (-HX + 1.0, -1.8, 0.0))
    m.anchor("butcher_table", (-1.2, -4.2, 0.0))
    m.anchor("loft_ladder", (-0.35, 1.7, 0.0))
    m.save()
    return m


if __name__ == "__main__":
    P.reset()
    names = ["barn_stage0_rubble", "barn_stage1_frame", "barn_stage2_walls", "barn_stage3_roof"]
    for k, nm in enumerate(names):
        barn(nm, k)
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        fit = ((0.0, -0.5, 3.6), 9.0)
        for nm in names:
            P.pics(nm, cam, fit=fit, extra=[
                ("inside", (1.8, 1.0, 1.2), (-0.35, -1.0, 0.25), 5.5, {"lens": 20.0, "person": (0.2, -2.5, 0.0), "hide": ("door_",)}),
            ] if nm.endswith("roof") else None)
        P.lineup(names, cam, "barn_stages", fit, views=(("front34", (0.8, -1.0, 0.55)), ("back34", (-0.8, 1.0, 0.6))))
        with open(os.path.join(P.SHOTS, "barn_stages_frames", "order.txt"), "w") as f:
            f.write("\n".join(names))
