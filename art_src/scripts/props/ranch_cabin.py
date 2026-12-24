# Grandpa's log-and-plank cabin, broken (two roof holes, sagging porch, boarded window, door off) and mended,
# plus the patch pieces the repair adds one by one. Blender 5.2:
#   blender -b -P art_src/scripts/props/ranch_cabin.py -- [--pics]
# Out: assets/models/full/art/cabin_broken.glb, cabin_mended.glb, cabin_patch_roof_1.glb, cabin_patch_roof_2.glb,
#      cabin_door.glb (all in the SAME frame: origin on the ground at the middle of the log box, front = +Z in Godot).
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

W, D = 7.0, 5.4            # log wall centre lines (x across, y deep)
R = 0.135                  # log radius; one course = 2R
C0 = 0.32                  # centre height of the first front/back course
FLOOR = 0.455              # floor top
PLATE = 2.95               # top plate height (roof bearing)
PITCH = math.radians(33.0)
OV = 0.45                  # eave overhang
GX = W * 0.5 + 0.45        # roof reaches this far along x
RIDGE = PLATE + D * 0.5 * math.tan(PITCH)
DOOR = (-1.55, -0.55)      # door opening x range in the front wall
WIN_F = (0.9, 2.0, 1.265, 2.345)     # front window x0, x1, z0, z1
WIN_B = (0.7, 1.6, 1.265, 2.075)     # back window
WIN_L = (-0.45, 0.45, 1.13, 2.21)    # left (x = -W/2) window y0, y1, z0, z1
HOLES = [(-2.9, -1.4, 4, 8), (1.0, 2.25, 7, 10)]   # front slope: x0, x1, first row, last row
ROWS = 12


def wall_logs(m, broken):
    """Front/back walls along X (courses at C0 + i*2R), side walls along Y (half a course higher), corners overhang."""
    over = 0.30
    for i in range(10):
        zc = C0 + i * 2 * R
        for (y, cuts) in ((-D * 0.5, [(DOOR[0], DOOR[1], 0.45, 2.62), (WIN_F[0], WIN_F[1], WIN_F[2], WIN_F[3])]),
                          (D * 0.5, [(WIN_B[0], WIN_B[1], WIN_B[2], WIN_B[3])])):
            spans = [(-W * 0.5 - over, W * 0.5 + over)]
            for (a, b, z0, z1) in cuts:
                if z0 < zc < z1:
                    new = []
                    for (s0, s1) in spans:
                        if s1 <= a or s0 >= b:
                            new.append((s0, s1))
                        else:
                            if s0 < a:
                                new.append((s0, a))
                            if s1 > b:
                                new.append((b, s1))
                    spans = new
            for (s0, s1) in spans:
                m.log((s0, y, zc), (s1, y, zc), R, "log" if (i + int(s0)) % 3 else "log2", "log_end", seg=7, jitter=0.006)
        zc2 = zc + R
        if zc2 < PLATE + 0.08:
            for x in (-W * 0.5, W * 0.5):
                spans = [(-D * 0.5 - over, D * 0.5 + over)]
                if x < 0 and WIN_L[2] < zc2 < WIN_L[3]:
                    spans = [(-D * 0.5 - over, WIN_L[0]), (WIN_L[1], D * 0.5 + over)]
                for (s0, s1) in spans:
                    m.log((x, s0, zc2), (x, s1, zc2), R, "log2" if (i + int(s1)) % 3 else "log", "log_end", seg=7, jitter=0.006)
    # chinking behind the logs (the pale lines between courses), cut at the openings
    t = 0.16
    zlo, zhi = C0, PLATE - 0.05
    def chink_x(y, x0, x1, z0, z1):
        if x1 - x0 > 0.02 and z1 - z0 > 0.02:
            m.box((x1 - x0, t, z1 - z0), ((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), "chink")
    def chink_y(x, y0, y1, z0, z1):
        if y1 - y0 > 0.02 and z1 - z0 > 0.02:
            m.box((t, y1 - y0, z1 - z0), (x, (y0 + y1) * 0.5, (z0 + z1) * 0.5), "chink")
    hw, hd = W * 0.5, D * 0.5
    y = -hd    # front: left of door, door top, between door and window, under/over window, right of window
    chink_x(y, -hw, DOOR[0], zlo, zhi)
    chink_x(y, DOOR[0], DOOR[1], 2.62, zhi)
    chink_x(y, DOOR[1], WIN_F[0], zlo, zhi)
    chink_x(y, WIN_F[0], WIN_F[1], zlo, WIN_F[2])
    chink_x(y, WIN_F[0], WIN_F[1], WIN_F[3], zhi)
    chink_x(y, WIN_F[1], hw, zlo, zhi)
    y = hd
    chink_x(y, -hw, WIN_B[0], zlo, zhi)
    chink_x(y, WIN_B[0], WIN_B[1], zlo, WIN_B[2])
    chink_x(y, WIN_B[0], WIN_B[1], WIN_B[3], zhi)
    chink_x(y, WIN_B[1], hw, zlo, zhi)
    chink_y(hw, -hd, hd, zlo, zhi)
    chink_y(-hw, -hd, WIN_L[0], zlo, zhi)
    chink_y(-hw, WIN_L[0], WIN_L[1], zlo, WIN_L[2])
    chink_y(-hw, WIN_L[0], WIN_L[1], WIN_L[3], zhi)
    chink_y(-hw, WIN_L[1], hd, zlo, zhi)
    # top plates the rafters sit on
    for y in (-hd, hd):
        m.board((-hw - 0.1, y, PLATE - 0.04), (hw + 0.1, y, PLATE - 0.04), 0.24, 0.1, "log2", jitter=0.004)


def foundation(m):
    hw, hd = W * 0.5, D * 0.5
    for (a, b) in (((-hw, -hd), (hw, -hd)), ((-hw, hd), (hw, hd)), ((-hw, -hd), (-hw, hd)), ((hw, -hd), (hw, hd))):
        ax = Vector((b[0] - a[0], b[1] - a[1], 0))
        n = max(2, int(ax.length / 0.55))
        for k in range(n):
            t0 = (k + 0.5) / n
            p = Vector((a[0], a[1], 0)) + ax * t0
            s = 0.42 + m.rnd.uniform(-0.06, 0.08)
            m.rock((s, s * 0.9, 0.26), (p.x, p.y, 0.0), "stone" if k % 2 else "stone2", seed=k + int(p.x * 7) + 11, flat=0.2)
    for (x, y) in ((-hw, -hd), (hw, -hd), (-hw, hd), (hw, hd)):
        m.rock((0.62, 0.6, 0.34), (x, y, 0.0), "stone3", seed=int(x * 3 + y * 5) + 40, flat=0.25)


def openings(m, mended):
    hw, hd = W * 0.5, D * 0.5
    fy = -hd - R + 0.02
    # door frame: jambs + head
    for x in DOOR:
        m.box((0.1, 0.32, 2.17), (x + (0.05 if x == DOOR[0] else -0.05) * -1, -hd, FLOOR + 1.08), "old_dark")
    m.box((DOOR[1] - DOOR[0] + 0.3, 0.32, 0.12), ((DOOR[0] + DOOR[1]) * 0.5, -hd, 2.66), "old_dark")
    m.box((DOOR[1] - DOOR[0] + 0.1, 0.34, 0.06), ((DOOR[0] + DOOR[1]) * 0.5, -hd, FLOOR + 0.0), "old_wood2")
    # windows: frames
    def frame_x(x0, x1, z0, z1, y):
        cx, w, h = (x0 + x1) * 0.5, x1 - x0, z1 - z0
        m.box((0.08, 0.3, h + 0.1), (x0 + 0.03, y, (z0 + z1) * 0.5), "old_dark")
        m.box((0.08, 0.3, h + 0.1), (x1 - 0.03, y, (z0 + z1) * 0.5), "old_dark")
        m.box((w + 0.22, 0.34, 0.08), (cx, y, z1 + 0.0), "old_dark")
        m.box((w + 0.26, 0.38, 0.07), (cx, y - 0.02 * (1 if y < 0 else -1), z0), "old_wood")
    frame_x(WIN_F[0], WIN_F[1], WIN_F[2], WIN_F[3], -hd)
    frame_x(WIN_B[0], WIN_B[1], WIN_B[2], WIN_B[3], hd)
    y0, y1, z0, z1 = WIN_L
    m.box((0.3, 0.08, z1 - z0 + 0.1), (-hw, y0 + 0.03, (z0 + z1) * 0.5), "old_dark")
    m.box((0.3, 0.08, z1 - z0 + 0.1), (-hw, y1 - 0.03, (z0 + z1) * 0.5), "old_dark")
    m.box((0.34, y1 - y0 + 0.22, 0.08), (-hw, (y0 + y1) * 0.5, z1), "old_dark")
    m.box((0.38, y1 - y0 + 0.26, 0.07), (-hw - 0.02, (y0 + y1) * 0.5, z0), "old_wood")

    def glass_x(x0, x1, z0, z1, y, cracked=False):
        cx, w, h = (x0 + x1) * 0.5, x1 - x0, z1 - z0
        m.box((w - 0.06, 0.03, h - 0.06), (cx, y, (z0 + z1) * 0.5), "glass" if not cracked else "hole")
        m.box((0.05, 0.06, h - 0.06), (cx, y, (z0 + z1) * 0.5), "paint_cream")
        m.box((w - 0.06, 0.06, 0.05), (cx, y, (z0 + z1) * 0.5), "paint_cream")
    # the back and side windows are dirty but whole in both states
    glass_x(WIN_B[0], WIN_B[1], WIN_B[2], WIN_B[3], hd)
    m.box((0.03, y1 - y0 - 0.06, z1 - z0 - 0.06), (-hw, (y0 + y1) * 0.5, (z0 + z1) * 0.5), "glass")
    m.box((0.06, 0.05, z1 - z0 - 0.06), (-hw, (y0 + y1) * 0.5, (z0 + z1) * 0.5), "paint_cream")
    m.box((0.06, y1 - y0 - 0.06, 0.05), (-hw, (y0 + y1) * 0.5, (z0 + z1) * 0.5), "paint_cream")
    x0, x1, z0, z1 = WIN_F
    if not mended:
        # front window: broken glass behind three old boards nailed across, one askew
        glass_x(x0, x1, z0, z1, -hd, cracked=True)
        for k, (zz, tilt) in enumerate(((z0 + 0.22, 4.0), (z0 + 0.55, -9.0), (z0 + 0.86, 2.0))):
            m.board((x0 - 0.12, fy - 0.03, zz - math.sin(math.radians(tilt)) * 0.7),
                    (x1 + 0.12, fy - 0.03, zz + math.sin(math.radians(tilt)) * 0.7),
                    0.2, 0.035, ("old_wood", "old_wood3", "old_wood2")[k], up=(0, -1, 0), jitter=0.006,
                    brk=(0.0, 0.08 if k == 1 else 0.0))
    else:
        glass_x(x0, x1, z0, z1, -hd)
        # green shutters folded open
        for sx, xx in ((-1, x0 - 0.3), (1, x1 + 0.3)):
            with m.at((xx, fy - 0.03, (z0 + z1) * 0.5)):
                m.box((0.5, 0.04, z1 - z0 + 0.02), (0, 0, 0), "paint_green", jitter=0.003)
                for zz in (-0.3, 0.3):
                    m.box((0.46, 0.05, 0.08), (0, -0.02, zz), "paint_cream")
        # flower box under the window
        m.box((x1 - x0 + 0.2, 0.22, 0.18), ((x0 + x1) * 0.5, fy - 0.14, z0 - 0.14), "new_wood2", jitter=0.003)


def roof(m, holes):
    """Main gable roof: rafters, ridge, shingle rows on both slopes; `holes` open on the front slope."""
    hd = D * 0.5
    ca, sa = math.cos(PITCH), math.sin(PITCH)
    L = (hd + OV) / ca                        # slope length from eave to ridge
    ze = PLATE - OV * math.tan(PITCH)
    rowh = L / ROWS
    m.part("roof")
    def pt(side, x, s, off):
        # side -1 = front slope (y < 0), +1 = back
        y = side * (hd + OV) - side * s * ca
        z = ze + s * sa
        n = Vector((0, side * sa, ca))
        return Vector((x, y, z)) + n * off
    # rafters (seen from inside and through the holes), one is broken under hole 1
    xs = [-GX + 0.15 + k * (2 * GX - 0.3) / 6 for k in range(7)]
    for side in (-1, 1):
        for x in xs:
            a, b = pt(side, x, 0.05, -0.09), pt(side, x, L - 0.04, -0.09)
            inhole = holes and side < 0 and HOLES[0][0] - 0.2 < x < HOLES[0][1] + 0.2
            if inhole:
                mid = pt(side, x, rowh * 4.2, -0.09)
                m.board(a, mid, 0.08, 0.15, "old_dark", up=(0, side * sa, ca), brk=(0, 0.12))
                b2 = pt(side, x, rowh * 5.4, -0.09)
                m.board(b2 + Vector((0.02, 0.05, -0.32)), b, 0.08, 0.15, "old_dark", up=(0, side * sa, ca), brk=(0.12, 0))
            else:
                m.board(a, b, 0.08, 0.15, "old_dark", up=(0, side * sa, ca), jitter=0.004)
    m.log((-GX, 0, RIDGE - 0.08), (GX, 0, RIDGE - 0.08), 0.1, "old_dark", "log_end", seg=6)
    # shingle rows
    pal = ("shingle", "shingle2", "shingle3")
    for side in (-1, 1):
        for i in range(ROWS):
            s0, s1 = i * rowh, min((i + 1.28) * rowh, L + 0.05)
            spans = [(-GX, GX)]
            if side < 0 and holes:
                for (hx0, hx1, r0, r1) in HOLES:
                    if r0 <= i <= r1:
                        e = 0.18 * math.sin(i * 1.7 + hx0)        # ragged edge, row by row
                        e2 = 0.16 * math.cos(i * 2.3 + hx1)
                        if i in (r0, r1):
                            e, e2 = e + 0.25, e2 - 0.25            # first and last row: smaller bite
                        a, b = hx0 + e, hx1 + e2
                        new = []
                        for (u0, u1) in spans:
                            if u1 <= a or u0 >= b:
                                new.append((u0, u1))
                            else:
                                if u0 < a:
                                    new.append((u0, a))
                                if u1 > b:
                                    new.append((b, u1))
                        spans = new
            for (u0, u1) in spans:
                x = u0
                while x < u1 - 0.05:
                    seg = min(u1 - x, m.rnd.uniform(1.4, 2.6))
                    if u1 - (x + seg) < 0.5:
                        seg = u1 - x
                    col = pal[m.rnd.randrange(3)]
                    lift = 0.045
                    q = [pt(side, x, s0, lift), pt(side, x + seg, s0, lift), pt(side, x + seg, s1, 0.0), pt(side, x, s1, 0.0)]
                    if side > 0:
                        q = [q[1], q[0], q[3], q[2]]
                    m.slab(q, 0.03, col, side_m="shingle3", bot_m="in_wall", jitter=0.006)
                    x += seg
    # ridge cap boards
    for side in (-1, 1):
        a, b = pt(side, -GX - 0.05, L - 0.2, 0.06), pt(side, GX + 0.05, L - 0.2, 0.06)
        m.board(a, b, 0.3, 0.04, "old_dark", up=(0, side * sa, ca), jitter=0.004)
    # broken deck boards poking into hole 1 and dark loft inside
    if holes:
        hx0, hx1, r0, r1 = HOLES[0]
        for k, x in enumerate((hx0 + 0.25, hx0 + 0.55, hx1 - 0.3)):
            a = pt(-1, x, rowh * (r0 + 0.2), -0.02)
            b = pt(-1, x + 0.05, rowh * (r0 + 1.6 + 0.4 * k), -0.14 - 0.08 * k)
            m.board(a, b, 0.2, 0.03, "old_wood2", up=(0, -sa, ca), brk=(0, 0.15))
        hx0, hx1, r0, r1 = HOLES[1]
        a = pt(-1, hx1 - 0.25, rowh * (r1 + 0.5), -0.02)
        b = pt(-1, hx1 - 0.35, rowh * (r1 - 1.2), -0.2)
        m.board(a, b, 0.2, 0.03, "old_wood", up=(0, -sa, ca), brk=(0, 0.15))
    m.part("body")
    return pt, rowh, L


def gables(m):
    hd = D * 0.5
    t = math.tan(PITCH)
    for x in (-W * 0.5 - 0.02, W * 0.5 + 0.02):
        y = -hd - 0.12
        k = 0
        while y < hd + 0.12:
            w = 0.24
            yc = y + w * 0.5
            ztop = RIDGE - abs(yc) * t - 0.12
            m.box((0.05, w - 0.015, ztop - (PLATE - 0.02)), (x, yc, (ztop + PLATE - 0.02) * 0.5),
                  ("old_wood", "old_wood2", "old_wood3")[k % 3], jitter=0.004)
            # battens over the joints
            m.box((0.07, 0.05, ztop - PLATE), (x + (0.03 if x > 0 else -0.03), y, (ztop + PLATE) * 0.5), "old_dark")
            y += w
            k += 1
        # a little gable vent
        m.box((0.08, 0.5, 0.36), (x + (0.03 if x > 0 else -0.03), 0.0, PLATE + 0.95), "hole")
        for dz in (-0.12, 0.0, 0.12):
            m.box((0.1, 0.54, 0.04), (x + (0.05 if x > 0 else -0.05), 0.0, PLATE + 0.95 + dz), "old_dark", rot=(20, 0, 0))


def chimney(m):
    """Fieldstone chimney on the right gable: courses of 2-3 stones of mixed size and tone, staggered."""
    x0 = W * 0.5 + R + 0.42
    zz, k = 0.0, 0
    pal = ("stone", "stone2", "stone3")
    while zz < RIDGE + 0.7:
        h = 0.3 + 0.06 * ((k * 5) % 3) / 2.0
        wide = zz < 2.3
        sx, sy = (0.85, 1.3) if wide else (0.62, 0.7)
        if 2.3 <= zz < 2.7:
            sx, sy = 0.74, 1.0
        xc = x0 if wide else x0 - 0.1
        n = 3 if sy > 0.9 else 2
        cuts = sorted(m.rnd.uniform(0.25, 0.75) for _ in range(n - 1))
        edges = [0.0] + cuts + [1.0]
        if k % 2:
            edges = [0.0] + [1.0 - c for c in reversed(cuts)] + [1.0]
        for j in range(n):
            a, b = -sy * 0.5 + edges[j] * sy, -sy * 0.5 + edges[j + 1] * sy
            bulge = m.rnd.uniform(-0.02, 0.04)
            m.box((sx + bulge, b - a - 0.012, h + 0.012), (xc + bulge * 0.5, (a + b) * 0.5, zz + h * 0.5),
                  pal[(k + j * 2) % 3], jitter=0.02)
        zz += h
        k += 1
    m.box((0.8, 0.88, 0.1), (x0 - 0.1, 0.0, zz + 0.05), "stone3", jitter=0.01)
    m.box((0.36, 0.42, 0.02), (x0 - 0.1, 0.0, zz + 0.105), "hole")
    m.col((0.85, 1.3, 2.3), (x0, 0.0, 1.15))


def porch(m, sag):
    hd = D * 0.5
    y0, y1 = -hd - R, -hd - 2.0             # deck from the wall out to y1
    xl, xr = -W * 0.5 + 0.1, W * 0.5 - 0.1
    # joists' rim and posts under the deck
    m.board((xl, y1 + 0.06, FLOOR - 0.16), (xr, y1 + 0.06, FLOOR - 0.16), 0.22, 0.12, "old_dark", up=(0, -1, 0))
    for x in (xl + 0.1, -1.1, 1.1, xr - 0.1):
        m.box((0.16, 0.16, FLOOR - 0.05), (x, y1 + 0.15, (FLOOR - 0.05) * 0.5), "old_dark")
        m.rock((0.3, 0.3, 0.12), (x, y1 + 0.15, 0.0), "stone2", seed=int(x * 10) + 3)
    # deck boards along X (one missing, one split in the broken state)
    n = 9
    for k in range(n):
        y = y0 - (k + 0.5) * (y0 - y1) / n
        if sag and k == 5:
            m.board((xl, y, FLOOR - 0.02), (-0.4, y, FLOOR - 0.02), 0.2, 0.04, "old_wood2", brk=(0, 0.2))
            m.board((0.9, y, FLOOR - 0.02), (xr, y, FLOOR - 0.02), 0.2, 0.04, "old_wood2", brk=(0.2, 0))
            continue
        col = ("old_wood", "old_wood2", "old_wood3")[k % 3]
        m.board((xl, y, FLOOR - 0.02), (xr, y, FLOOR - 0.02), 0.205, 0.04, col, jitter=0.005)
    if sag:
        m.box((1.3, 0.2, 0.02), (0.25, y0 - 5.5 * (y0 - y1) / n, FLOOR - 0.1), "hole")
    # steps to the door
    sx = (DOOR[0] + DOOR[1]) * 0.5
    for k, (zt, dy) in enumerate(((0.15, 0.62), (0.30, 0.31))):
        m.box((1.4, 0.32, 0.05), (sx, y1 - dy + 0.16, zt - 0.025), "old_wood" if k else "old_wood3", jitter=0.004)
    for xx in (sx - 0.68, sx + 0.68):
        m.board((xx, y1 - 0.7, 0.04), (xx, y1 + 0.02, FLOOR - 0.06), 0.06, 0.24, "old_dark", up=(1, 0, 0))
    # posts, beam, porch roof (the beam sags in the middle and one post is kicked out when broken)
    py = y1 + 0.12
    beam_z = 2.42
    def beam_h(x):
        if not sag:
            return beam_z
        return beam_z - 0.2 * max(0.0, 1.0 - abs(x - 0.9) / 3.3) ** 1.3
    posts = [xl + 0.05, -2.0 if False else -1.85, 0.9, xr - 0.05]
    for k, x in enumerate(posts):
        top = beam_h(x) - 0.08
        if sag and k == 2:
            # the broken post: snapped, the lower half lying on the deck, the top stub hangs from the beam
            m.board((x + 0.05, py, top), (x + 0.12, py - 0.04, top - 0.62), 0.14, 0.14, "old_wood2", brk=(0, 0.14))
            m.board((x - 0.3, py + 0.25, FLOOR + 0.07), (x + 0.95, py + 0.62, FLOOR + 0.07), 0.14, 0.14, "old_wood2", brk=(0.14, 0))
            continue
        col = "new_wood" if (not sag and k == 2) else "old_wood"
        m.box((0.15, 0.15, top - FLOOR), (x, py, (top + FLOOR) * 0.5), col, jitter=0.004)
        m.box((0.2, 0.2, 0.06), (x, py, FLOOR + 0.03), "old_dark")
        # braces
        for s in (-1, 1):
            if (k == 0 and s < 0) or (k == 3 and s > 0):
                continue
            m.board((x + s * 0.06, py, top - 0.42), (x + s * 0.45, py, beam_h(x + s * 0.45) - 0.12), 0.08, 0.08, col, up=(0, -1, 0))
    # the beam in short sections so it can sag
    xs = [xl - 0.25 + k * (xr - xl + 0.5) / 6 for k in range(7)]
    for a, b in zip(xs[:-1], xs[1:]):
        m.board((a, py, beam_h(a)), (b, py, beam_h(b)), 0.16, 0.18, "old_dark", up=(0, 0, 1))
    # lean-to roof boards running down the slope from under the main eave
    ze_main = PLATE - OV * math.tan(PITCH)
    ya = -hd - OV + 0.12
    yb = y1 - 0.35
    x = xl - 0.3
    k = 0
    while x < xr + 0.3:
        w = 0.32
        xc = x + w * 0.5
        za = ze_main - 0.1
        zb = beam_h(xc) + 0.1 - 0.12 * (yb - py) / (ya - py) * 0
        zb = beam_h(xc) + 0.09 - 0.06
        col = ("shingle", "shingle2", "shingle3")[k % 3]
        if sag and k == 9:
            # one board slipped down
            m.board((xc, ya - 0.3, za - 0.05), (xc + 0.06, yb - 0.25, zb - 0.12), w - 0.02, 0.035, col, up=(0, -0.2, 1), brk=(0, 0.1))
        else:
            m.board((xc, ya, za), (xc, yb, zb - 0.02), w - 0.02, 0.035, col, up=(0, -0.2, 1), jitter=0.004, end_m="old_dark")
        x += w
        k += 1
    # porch rail: top rail and pickets, left and right of the steps; a section hangs down when broken
    rail_z = FLOOR + 0.92
    for (a, b) in ((xl + 0.05, sx - 0.75), (sx + 0.75, xr - 0.05)):
        broken_here = sag and a > 0
        if broken_here:
            # rail hangs from one end
            m.board((a, py, rail_z), (a + 0.9, py - 0.12, FLOOR + 0.25), 0.1, 0.05, "old_wood3", up=(0, -1, 0), brk=(0, 0.1))
            m.board((a + 1.6, py, rail_z), (b, py, rail_z), 0.1, 0.05, "old_wood3", up=(0, 0, 1))
        else:
            col = "new_wood" if (not sag and a > 0) else "old_wood3"
            m.board((a, py, rail_z), (b, py, rail_z), 0.1, 0.05, col, up=(0, 0, 1))
        xx = a + 0.18
        j = 0
        while xx < b - 0.1:
            if not (broken_here and xx < a + 1.6):
                m.box((0.06, 0.04, rail_z - FLOOR - 0.04), (xx, py, (rail_z + FLOOR) * 0.5), "old_wood2" if j % 2 else "old_wood")
            elif j % 3 == 0:
                m.board((xx, py - 0.05, FLOOR + 0.03), (xx + 0.1, py - 0.6, FLOOR + 0.03), 0.06, 0.04, "old_wood2")
            xx += 0.26
            j += 1
    m.col((xr - xl, y0 - y1, FLOOR), ((xl + xr) * 0.5, (y0 + y1) * 0.5, FLOOR * 0.5))
    m.col((1.4, 0.75, 0.2), (sx, y1 - 0.35, 0.05), rot=(-21, 0, 0))


def interior(m):
    hw, hd = W * 0.5 - R, D * 0.5 - R
    n = 24
    for k in range(n):
        y = -hd + (k + 0.5) * (2 * hd) / n
        m.board((-hw, y, FLOOR - 0.02), (hw, y, FLOOR - 0.02), 2 * hd / n - 0.008, 0.04,
                ("in_floor", "in_floor2", "in_floor3")[(k * 7) % 3], jitter=0.003)
    # sub floor (seen from under the porch)
    m.box((2 * hw, 2 * hd, 0.08), (0, 0, FLOOR - 0.1), "old_dark")
    # stone hearth and heat wall for the wood stove (right wall)
    m.slab([(hw - 1.2, -0.75, FLOOR + 0.03), (hw, -0.75, FLOOR + 0.03), (hw, 0.75, FLOOR + 0.03), (hw - 1.2, 0.75, FLOOR + 0.03)],
           0.04, "stone3", side_m="stone2")
    zz, k = FLOOR, 0
    while zz < 2.1:
        m.box((0.1, 1.5, 0.28), (hw - 0.03, 0.0, zz + 0.14), ("stone", "stone2", "stone3")[k % 3], jitter=0.01)
        zz += 0.28
        k += 1
    m.cyl(0.1, 0.1, 0.1, (hw - 0.09, 0.0, 2.05), "iron", rot=(0, 90, 0), seg=8)
    # tie beams across the room under the roof
    for x in (-1.3, 1.5):
        m.log((x, -hd - 0.1, PLATE - 0.1), (x, hd + 0.1, PLATE - 0.1), 0.1, "log2", "log_end", seg=6)
    # coat pegs by the door, a shelf board on the back wall
    for k in range(3):
        m.cyl(0.02, 0.02, 0.12, (DOOR[0] - 0.35 - k * 0.22, -hd + 0.04, 1.75), "old_dark", rot=(-80, 0, 0), seg=5)


def inside_story(m, broken):
    """What the inside says: snow blown in under the roof holes when broken; curtains, a hanging lantern and
    drying herbs on the tie beams when mended (the furniture itself is placed by the game)."""
    hd = D * 0.5 - R
    if broken:
        for k, (x, y, sx, sy, h) in enumerate(((-2.15, -1.55, 1.5, 1.2, 0.16), (1.65, -0.8, 1.2, 1.0, 0.12))):
            m.mound((sx, sy, h), (x, y, FLOOR - 0.01), "snow", seed=70 + k, seg=9, rings=2)
            m.board((x - 0.3, y + 0.2, FLOOR + 0.03), (x + 0.4, y + 0.5, FLOOR + 0.06), 0.25, 0.03, "shingle2", up=(0.1, 0, 1), brk=(0.05, 0.1))
        m.box((0.35, 0.3, 0.02), (-0.3, 1.2, FLOOR + 0.01), "leaf_dead", rot=(0, 0, 20))
        m.box((0.25, 0.2, 0.02), (0.6, -1.6, FLOOR + 0.01), "leaf_dead", rot=(0, 0, -35))
        return
    # curtains: two cloth panels inside each window (check pattern = two tones)
    def curtain_x(x0, x1, z0, z1, y, inward):
        for (xa, xb) in ((x0 - 0.12, x0 + 0.22), (x1 - 0.22, x1 + 0.12)):
            m.box((xb - xa, 0.025, z1 - z0 + 0.2), ((xa + xb) / 2, y + inward * 0.17, (z0 + z1) / 2 + 0.05), "fabric_rust", jitter=0.004)
            for k in range(3):
                m.box((xb - xa + 0.004, 0.03, 0.05), ((xa + xb) / 2, y + inward * 0.17, z0 + 0.15 + k * 0.3), "fabric_cream")
        m.cyl(0.012, 0.012, x1 - x0 + 0.4, (x0 - 0.2, y + inward * 0.18, z1 + 0.18), "old_dark", rot=(0, 90, 0), seg=5)
    curtain_x(WIN_F[0], WIN_F[1], WIN_F[2], WIN_F[3], -D * 0.5, 1)
    curtain_x(WIN_B[0], WIN_B[1], WIN_B[2], WIN_B[3], D * 0.5, -1)
    y0, y1, z0, z1 = WIN_L
    for (ya, yb) in ((y0 - 0.12, y0 + 0.22), (y1 - 0.22, y1 + 0.12)):
        m.box((0.025, yb - ya, z1 - z0 + 0.2), (-W * 0.5 + 0.17, (ya + yb) / 2, (z0 + z1) / 2 + 0.05), "fabric_rust", jitter=0.004)
        for k in range(3):
            m.box((0.03, yb - ya + 0.004, 0.05), (-W * 0.5 + 0.17, (ya + yb) / 2, z0 + 0.15 + k * 0.3), "fabric_cream")
    # a hanging storm lantern on the left tie beam (node `lamp`, glass glows) and herbs drying on the right one
    m.part("lamp", origin=(-1.3, 0.3, PLATE - 0.2))
    m.board((-1.3, 0.3, PLATE - 0.2), (-1.3, 0.3, PLATE - 0.55), 0.01, 0.01, "iron")
    m.cyl(0.07, 0.075, 0.05, (-1.3, 0.3, PLATE - 0.87), "paint_red", seg=8)
    m.cyl(0.045, 0.06, 0.16, (-1.3, 0.3, PLATE - 0.82), "glow", seg=8)
    m.cyl(0.065, 0.03, 0.06, (-1.3, 0.3, PLATE - 0.66), "paint_red", seg=8)
    m.part("body")
    for k in range(5):
        y = -1.6 + k * 0.7
        m.board((1.5, y, PLATE - 0.2), (1.5, y, PLATE - 0.4), 0.01, 0.01, "twine")
        m.cyl(0.05, 0.02, 0.3, (1.5, y, PLATE - 0.7), ("leaf_green", "leaf_dead")[k % 2], seg=6)
    # a peg shelf with crocks over the table, a calendar by the door
    m.box((1.2, 0.2, 0.04), (0.9, hd - 0.1, 1.75), "old_wood2")
    for k in range(4):
        m.cyl(0.06, 0.055, 0.14, (0.5 + k * 0.26, hd - 0.1, 1.77), ("crock", "jam")[k % 2], seg=8)
    m.box((0.3, 0.02, 0.4), (DOOR[1] + 0.45, -D * 0.5 + R + 0.01, 1.6), "paper_light")
    m.box((0.3, 0.022, 0.08), (DOOR[1] + 0.45, -D * 0.5 + R + 0.012, 1.76), "fabric_rust")


def collisions(m):
    hw, hd = W * 0.5, D * 0.5
    t = 2 * R
    h = PLATE - FLOOR + 0.05
    zc = FLOOR + h * 0.5
    m.col((W + 0.2, D + 0.2, FLOOR), (0, 0, FLOOR * 0.5))
    m.col((DOOR[0] + hw + 0.1, t, h), ((-hw - 0.1 + DOOR[0]) * 0.5, -hd, zc))
    m.col((hw + 0.1 - DOOR[1], t, h), ((hw + 0.1 + DOOR[1]) * 0.5, -hd, zc))
    m.col((DOOR[1] - DOOR[0], t, PLATE - 2.62), ((DOOR[0] + DOOR[1]) * 0.5, -hd, (2.62 + PLATE) * 0.5))
    m.col((W + 0.2, t, h), (0, hd, zc))
    m.col((t, D, h), (-hw, 0, zc))
    m.col((t, D, h), (hw, 0, zc))


def door(m, hung=True):
    """The plank door. hung: in the doorway (part 'door', origin at the hinge). Else: the old door leaning on the rail."""
    hd = D * 0.5
    w, h = DOOR[1] - DOOR[0] - 0.04, 2.1
    if hung:
        m.part("door", origin=(DOOR[0] + 0.02, -hd - 0.05, FLOOR + 0.02))
        x0, y, z0 = DOOR[0] + 0.02, -hd - 0.05, FLOOR + 0.02
        cols = ("new_wood", "new_wood2")
        for k in range(4):
            xc = x0 + (k + 0.5) * w / 4
            m.box((w / 4 - 0.01, 0.05, h), (xc, y, z0 + h * 0.5), cols[k % 2], jitter=0.003)
        for zz in (0.35, 1.75):
            m.box((w - 0.08, 0.04, 0.14), (x0 + w * 0.5, y - 0.045, z0 + zz), "new_wood2")
        m.board((x0 + 0.1, y - 0.045, z0 + 0.42), (x0 + w - 0.1, y - 0.045, z0 + 1.68), 0.12, 0.04, "new_wood2", up=(0, -1, 0))
        for zz in (0.35, 1.75):
            m.box((0.36, 0.05, 0.05), (x0 + 0.17, y - 0.075, z0 + zz), "iron")
        m.cyl(0.03, 0.03, 0.05, (x0 + w - 0.12, y - 0.07, z0 + 1.0), "iron", rot=(90, 0, 0), seg=6)
        m.part("body")
    else:
        m.part("door_old", origin=(-2.6, -hd - 1.7, FLOOR))
        with m.at((-2.6, -hd - 1.75, FLOOR), (-72, 0, 8)):
            cols = ("old_wood", "old_wood2", "old_wood3")
            for k in range(4):
                xc = -w * 0.5 + (k + 0.5) * w / 4
                m.box((w / 4 - 0.015, 0.05, h - (0.25 if k == 3 else 0.0)), (xc, 0, h * 0.5 - (0.125 if k == 3 else 0.0)), cols[k % 3], jitter=0.004)
            for zz in (0.35, 1.75):
                m.box((w - 0.08, 0.04, 0.14), (0, 0.045, zz), "old_dark")
            m.box((0.36, 0.05, 0.05), (-w * 0.5 + 0.17, 0.075, 1.75), "rust")
        m.part("body")


def patches(m, which):
    """Fresh boards nailed down the slope over the roof holes (which: list of hole numbers 1, 2)."""
    hd = D * 0.5
    ca, sa = math.cos(PITCH), math.sin(PITCH)
    L = (hd + OV) / ca
    ze = PLATE - OV * math.tan(PITCH)
    rowh = L / ROWS
    def pt(x, s, off):
        return Vector((x, -(hd + OV) + s * ca, ze + s * sa)) + Vector((0, -sa, ca)) * off
    for k in which:
        hx0, hx1, r0, r1 = HOLES[k - 1]
        m.part("patch_%d" % k)
        s0, s1 = rowh * (r0 - 0.4), rowh * (r1 + 1.6)
        x = hx0 - 0.3
        j = 0
        while x < hx1 + 0.3:
            w = 0.26
            a, b = pt(x + w * 0.5, s0, 0.075), pt(x + w * 0.5 + 0.02 * (j % 2), s1, 0.075)
            m.board(a, b, w - 0.015, 0.035, ("new_wood", "new_wood2")[j % 2], up=(0, -sa, ca), jitter=0.004, end_m="new_end")
            x += w
            j += 1
        # two cross battens holding it, nailed through
        for s in (s0 + 0.2, s1 - 0.2):
            m.board(pt(hx0 - 0.4, s, 0.115), pt(hx1 + 0.4, s, 0.115), 0.1, 0.04, "new_wood2", up=(0, -sa, ca), end_m="new_end")
        m.part("body")


def cabin(name, broken, out_patches=None, door_only=False):
    m = P.Model(name)
    if door_only:
        door(m, True)
        m.parts = [p for p in m.parts if p.name == "door"]
        m.save()
        return m
    if out_patches is not None:
        patches(m, out_patches)
        m.parts = [p for p in m.parts if p.name.startswith("patch")]
        m.save()
        return m
    foundation(m)
    wall_logs(m, broken)
    openings(m, not broken)
    gables(m)
    chimney(m)
    porch(m, broken)
    interior(m)
    inside_story(m, broken)
    roof(m, True)
    if broken:
        door(m, False)
    else:
        door(m, True)
        patches(m, [1, 2])
    collisions(m)
    hw0, hd0 = W * 0.5, D * 0.5
    m.indoor(lambda c: abs(c.x) < hw0 - 0.005 and abs(c.y) < hd0 - 0.005 and FLOOR - 0.2 < c.z < RIDGE, merge={"log2": "log", "log_end": "log", "old_wood2": "old_wood", "old_wood3": "old_wood", "stone2": "stone", "stone3": "stone", "new_wood2": "new_wood", "new_end": "new_wood", "barn_red2": "barn_red", "walnut2": "old_dark"})
    hd = D * 0.5
    sx = (DOOR[0] + DOOR[1]) * 0.5
    m.anchor("cabin_door", (sx, -hd - 0.7, FLOOR))
    m.anchor("cabin_stove", (W * 0.5 - R - 0.65, 0.0, FLOOR))
    m.anchor("cabin_bed", (-W * 0.5 + R + 0.55, 0.9, FLOOR))
    m.anchor("cabin_shelf", (-1.2, hd - R - 0.22, FLOOR))
    m.anchor("cabin_table", (0.9, 1.0, FLOOR))
    m.anchor("toolbox", (W * 0.5 - R - 0.5, -1.55, FLOOR))
    m.anchor("porch_chair", (2.3, -hd - 1.0, FLOOR))
    for k, (hx0, hx1, r0, r1) in enumerate(HOLES):
        ca = math.cos(PITCH)
        L = (hd + OV) / ca
        s = L / ROWS * (r0 + r1 + 1) * 0.5
        m.anchor("roof_hole_%d" % (k + 1), ((hx0 + hx1) * 0.5, -(hd + OV) + s * ca, PLATE - OV * math.tan(PITCH) + s * math.sin(PITCH)))
    m.save()
    return m


if __name__ == "__main__":
    P.reset()
    cabin("cabin_broken", True)
    cabin("cabin_mended", False)
    cabin("cabin_patch_roof_1", True, out_patches=[1])
    cabin("cabin_patch_roof_2", True, out_patches=[2])
    cabin("cabin_door", False, door_only=True)
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        fit = ((0.0, -0.8, 2.2), 5.6)
        for nm in ("cabin_broken", "cabin_mended"):
            P.pics(nm, cam, fit=fit, extra=[
                ("inside_cutaway", (0.3, 0.0, 0.6), (0.25, -0.55, 1.4), 15.0, {"hide": ("roof", "patch")}),
                ("inside_door", (1.6, 1.2, 1.2), (-0.55, -0.9, 0.18), 3.6, {"lens": 22.0, "person": (0.4, -0.6, FLOOR)}),
                ("roof_close", (-0.3, -2.2, 3.6), (0.15, -1.0, 0.55), 4.8, {}),
            ])
        P.lineup(["cabin_broken", "cabin_mended"], cam, "cabin_states", fit,
                 views=(("front34", (0.8, -1.0, 0.55)), ("back34", (-0.8, 1.0, 0.6))))
