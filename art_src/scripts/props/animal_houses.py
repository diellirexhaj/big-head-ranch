# The four animal houses as staged structures (frame -> walls -> roof), each a fenced yard with a hut at the
# back, keeping EVERY spot of the farm seat's code-made stand-ins (scripts/ext/farm/farm_house_parts.gd):
# gate, feed and water troughs, nest box, sign, hut rectangle, the yard the animals walk in. Blender 5.2:
#   blender -b -P art_src/scripts/props/animal_houses.py -- [--pics] [hen_house pig_house stock_shed cow_shed]
# Out: assets/models/full/art/<house>_stage1.glb, _stage2.glb, _stage3.glb (stage 3 = finished) and
# house_gate_leaf.glb. Origin: middle of the footprint on the ground. The GATE faces -Z in Godot (= +Y here),
# the hut stands at the back (+Z in Godot = -Y here). Spots in the farm code are (x, z) Godot = (x, -y) here.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

FENCE_IN, FENCE_H, GATE_W = 0.3, 1.15, 1.5
LAY = {
    # size, hut [x mid, width, depth, wall h, roof rise, floor], style, wall colours, roof colours
    "hen_house": (9.0, (0.0, 3.4, 2.6, 1.5, 0.9, 0.45), "coop", ("barn_red", "barn_red2"), ("tin", "barn_roof2")),
    "pig_house": (9.0, (0.0, 4.4, 2.8, 1.3, 0.7, 0.0), "sty", ("old_wood3", "old_wood"), ("tin_rust", "rust")),
    "stock_shed": (12.0, (0.0, 6.4, 3.4, 2.1, 0.8, 0.0), "shed", ("paint_green", "green2"), ("tin_rust", "rust")),
    "cow_shed": (15.0, (0.0, 9.6, 4.2, 2.6, 1.0, 0.0), "shed", ("barn_red", "barn_red2"), ("tin", "barn_roof2")),
}


def spots(hid):
    size, h, style, _w, _r = LAY[hid]
    hw = size * 0.5 - FENCE_IN
    hd = hw
    hut = (h[0] - h[1] * 0.5, hd - 0.25 - h[2], h[1], h[2])          # x, z (Godot), w, d
    return {"hw": hw, "hd": hd, "hut": hut, "feed": (-hw + 0.75, -hd + 2.6), "water": (hw - 0.75, -hd + 2.6),
            "nest": (hut[0] - 0.42, hut[1] + 0.75), "gate": (0.0, -hd), "sign": (-GATE_W * 0.5 - 1.1, -hd - 0.3),
            "yard": (-hw + 1.25, -hd + 0.35, hw * 2 - 2.5, hut[1] - 0.45 - (-hd + 0.35))}


def G(x, z, y=0.0):
    """Godot local (x, z) on the ground -> Blender point."""
    return (x, -z, y)


# ---------------------------------------------------------------- parts
def fence_posts(m, hid):
    s = spots(hid)
    hw, hd = s["hw"], s["hd"]
    lines = [((-hw, -hd), (-GATE_W / 2, -hd)), ((GATE_W / 2, -hd), (hw, -hd)), ((hw, -hd), (hw, hd)), ((hw, hd), (-hw, hd)), ((-hw, hd), (-hw, -hd))]
    for (a, b) in lines:
        L = math.dist(a, b)
        n = max(1, round(L / 1.8))
        for k in range(n + 1):
            x = a[0] + (b[0] - a[0]) * k / n
            z = a[1] + (b[1] - a[1]) * k / n
            gate = abs(z + hd) < 0.01 and abs(abs(x) - GATE_W / 2) < 0.01
            h = FENCE_H + (0.45 if gate else 0.12)
            m.box((0.13 if gate else 0.11, 0.13 if gate else 0.11, h), G(x, z, h / 2), "old_dark" if gate else "old_wood2", jitter=0.004, top_m="log_end")
    return lines


def fence_rails(m, hid, lines):
    s = spots(hid)
    lath = hid == "hen_house"
    for (a, b) in lines:
        A, B = Vector(G(a[0], a[1])), Vector(G(b[0], b[1]))
        d = (B - A)
        side = Vector((-d.y, d.x, 0)).normalized()
        zs = (0.15, 0.62, FENCE_H - 0.06) if not lath else (0.12, FENCE_H - 0.06)
        for k, z in enumerate(zs):
            m.board(A + Vector((0, 0, z)), B + Vector((0, 0, z)), 0.13 if not lath else 0.08, 0.04, ("new_wood", "new_wood2")[k % 2],
                    up=side, jitter=0.004, end_m="new_end")
        if lath:
            n = int(d.length / 0.2)
            for k in range(1, n):
                p = A + d * (k / n) + side * 0.03
                m.box((0.045, 0.014, FENCE_H - 0.1), (p.x, p.y, FENCE_H / 2 + 0.01), ("new_wood", "new_wood2")[k % 2],
                      rot=(0, 0, math.degrees(math.atan2(d.y, d.x))))
    # a cross-bar over the gate posts with the house's sign hook
    m.board(G(-GATE_W / 2 - 0.1, -s["hd"], FENCE_H + 0.5), G(GATE_W / 2 + 0.1, -s["hd"], FENCE_H + 0.5), 0.12, 0.1, "old_wood2", end_m="old_dark")


def troughs(m, hid, big):
    s = spots(hid)
    fx, fz = s["feed"]
    wx, wz = s["water"]
    L = 1.6 if big else 1.0
    # feed trough: a V of planks on legs, along the fence (z)
    with m.at(G(fx, fz), (0, 0, 90)):
        m.prism([(-0.16, 0.0), (0.16, 0.0), (0.26, 0.24), (-0.26, 0.24)], L, (0, 0, 0.2), "new_wood2", rot=(0, 0, 0), side_m="new_wood")
        m.box((0.42, L - 0.1, 0.02), (0, 0, 0.43), "hole")
        for y in (-L / 2 + 0.1, L / 2 - 0.1):
            m.box((0.5, 0.06, 0.2), (0, y, 0.1), "old_dark")
    # water trough: galvanised tank with rolled rim
    with m.at(G(wx, wz), (0, 0, 90)):
        w = 0.55 if big else 0.42
        m.box((w, L, 0.42 if big else 0.3), (0, 0, (0.42 if big else 0.3) / 2), "galv", top_m="water", jitter=0.002)
        m.box((w + 0.04, L + 0.04, 0.03), (0, 0, (0.42 if big else 0.3)), "galv2")
        m.box((w - 0.05, L - 0.05, 0.005), (0, 0, (0.42 if big else 0.3) + 0.016), "water")


def sign(m, hid):
    sx, sz = spots(hid)["sign"]
    m.box((0.1, 0.1, 1.6), G(sx, sz, 0.8), "old_wood2")
    m.box((0.7, 0.05, 0.42), G(sx, sz - 0.07, 1.35), "paint_cream")
    m.box((0.76, 0.06, 0.05), G(sx, sz - 0.07, 1.58), "old_dark")
    m.box((0.76, 0.06, 0.05), G(sx, sz - 0.07, 1.12), "old_dark")


def hut_frame(m, hid):
    size, h, style, _w, _r = LAY[hid]
    hx, hz, hwid, hdep = spots(hid)["hut"]
    wall_h, rise, fl = h[3], h[4], h[5]
    x0, x1 = hx, hx + hwid
    z0, z1 = hz, hz + hdep                      # z0 = front (towards the yard), z1 = back
    top = fl + wall_h
    if fl > 0:
        for x in (x0 + 0.1, x1 - 0.1, (x0 + x1) / 2):
            for z in (z0 + 0.1, z1 - 0.1):
                m.box((0.14, 0.14, fl), G(x, z, fl / 2), "old_dark")
        m.box((hwid, hdep, 0.08), G((x0 + x1) / 2, (z0 + z1) / 2, fl - 0.04), "new_wood2", top_m="in_board")
    nposts = max(2, round(hwid / 2.2) + 1)
    for k in range(nposts):
        x = x0 + (x1 - x0) * k / (nposts - 1)
        x = min(max(x, x0 + 0.08), x1 - 0.08)
        hfront = top + (rise if style == "shed" else 0.0)
        m.box((0.16, 0.16, hfront - fl), G(x, z0 + 0.08, (hfront + fl) / 2), "new_wood", top_m="new_end")
        m.box((0.16, 0.16, top - fl), G(x, z1 - 0.08, (top + fl) / 2), "new_wood", top_m="new_end")
    # plates
    hfront = top + (rise if style == "shed" else 0.0)
    m.board(G(x0 - 0.1, z0 + 0.08, hfront - 0.06), G(x1 + 0.1, z0 + 0.08, hfront - 0.06), 0.16, 0.12, "new_wood2", end_m="new_end")
    m.board(G(x0 - 0.1, z1 - 0.08, top - 0.06), G(x1 + 0.1, z1 - 0.08, top - 0.06), 0.16, 0.12, "new_wood2", end_m="new_end")
    for x in (x0 + 0.08, x1 - 0.08):
        m.board(G(x, z0, fl + 0.08), G(x, z1, fl + 0.08), 0.14, 0.12, "new_wood2", end_m="new_end")
    if style != "shed":
        # gable rafters (ridge along x)
        zc = (z0 + z1) / 2
        for k in range(nposts):
            x = min(max(x0 + (x1 - x0) * k / (nposts - 1), x0 + 0.08), x1 - 0.08)
            m.board(G(x, z0 - 0.25, top - 0.15), G(x, zc, top + rise), 0.08, 0.14, "new_wood", up=(1, 0, 0))
            m.board(G(x, z1 + 0.25, top - 0.15), G(x, zc, top + rise), 0.08, 0.14, "new_wood", up=(1, 0, 0))
        m.board(G(x0 - 0.2, zc, top + rise - 0.04), G(x1 + 0.2, zc, top + rise - 0.04), 0.06, 0.16, "new_wood2", up=(0, 1, 0))
    else:
        for k in range(nposts):
            x = min(max(x0 + (x1 - x0) * k / (nposts - 1), x0 + 0.08), x1 - 0.08)
            m.board(G(x, z0 - 0.35, hfront + 0.02), G(x, z1 + 0.3, top - 0.08), 0.08, 0.16, "new_wood", up=(1, 0, 0))


def hut_walls(m, hid):
    size, h, style, wc, _r = LAY[hid]
    hx, hz, hwid, hdep = spots(hid)["hut"]
    wall_h, rise, fl = h[3], h[4], h[5]
    x0, x1, z0, z1 = hx, hx + hwid, hz, hz + hdep
    top = fl + wall_h
    hfront = top + (rise if style == "shed" else 0.0)

    def boards_x(z, xa, xb, za, zb, out, cut=None):
        """Vertical boards in a wall along x at depth z, from za up to zb (zb may be a function of x)."""
        x = xa
        k = 0
        while x < xb - 0.02:
            w = min(0.28, xb - x)
            xc = x + w / 2
            if cut and cut[0] < xc < cut[1]:
                lo = cut[2]
                if lo - za > 0.02:
                    m.box((w - 0.01, 0.035, lo - za), G(xc, z, (za + lo) / 2), wc[k % 2], jitter=0.003)
                hi = zb(xc) if callable(zb) else zb
                if hi - cut[3] > 0.02:
                    m.box((w - 0.01, 0.035, hi - cut[3]), G(xc, z, (cut[3] + hi) / 2), wc[k % 2], jitter=0.003)
            else:
                hi = zb(xc) if callable(zb) else zb
                m.box((w - 0.01, 0.035, hi - za), G(xc, z, (za + hi) / 2), wc[k % 2], jitter=0.003)
            x += w
            k += 1

    def boards_z(x, za_, zb_, lo, hi_f, cut=None):
        z = za_
        k = 0
        while z < zb_ - 0.02:
            w = min(0.28, zb_ - z)
            zc = z + w / 2
            hi = hi_f(zc) if callable(hi_f) else hi_f
            if cut and cut[0] < zc < cut[1]:
                if cut[2] - lo > 0.02:
                    m.box((0.035, w - 0.01, cut[2] - lo), G(x, zc, (lo + cut[2]) / 2), wc[(k + 1) % 2], jitter=0.003)
                if hi - cut[3] > 0.02:
                    m.box((0.035, w - 0.01, hi - cut[3]), G(x, zc, (cut[3] + hi) / 2), wc[(k + 1) % 2], jitter=0.003)
            else:
                m.box((0.035, w - 0.01, hi - lo), G(x, zc, (lo + hi) / 2), wc[(k + 1) % 2], jitter=0.003)
            z += w
            k += 1

    lo = fl
    if style == "coop":
        zc = (z0 + z1) / 2
        gable = lambda zz: top + rise * (1 - abs(zz - zc) / (hdep / 2)) - 0.04
        boards_x(z0, x0, x1, lo, top, -1, cut=(-0.55, -0.15, fl + 0.02, fl + 0.42))     # pop hole
        boards_x(z1, x0, x1, lo, top, 1, cut=(-0.5, 0.5, fl + 0.6, fl + 1.05))         # window
        boards_z(x0, z0, z1, lo, gable)
        boards_z(x1, z0, z1, lo, gable, cut=(z0 + 0.6, z0 + 1.5, -1, fl + 1.35))     # people door
        # ramp from the pop hole down into the yard
        m.board(G(-0.35, z0, fl), G(-0.35, z0 - 1.2, 0.03), 0.36, 0.035, "new_wood2", up=(0, 0.35, 1))
        for k in range(5):
            f = (k + 0.5) / 5
            m.box((0.34, 0.03, 0.025), G(-0.35, z0 - 1.2 * f, fl * (1 - f) + 0.05), "old_dark")
        m.box((0.02, 0.9, 1.3), G(x1 + 0.02, z0 + 1.05, fl + 0.67), "hole")
        m.box((1.0, 0.02, 0.45), G(0.0, z1 + 0.02, fl + 0.82), "hole")
        for k in range(5):
            m.box((0.02, 0.04, 0.45), G(-0.4 + k * 0.2, z1 + 0.04, fl + 0.82), "wire")
    elif style == "sty":
        zc = (z0 + z1) / 2
        gable = lambda zz: top + rise * (1 - abs(zz - zc) / (hdep / 2)) - 0.04
        # half-open front: a low wall with a wide doorway into the yard
        boards_x(z0, x0, x1, 0.0, top, -1, cut=(-0.9, 0.9, -1.0, 1.0))
        boards_x(z1, x0, x1, 0.0, top, 1)
        boards_z(x0, z0, z1, 0.0, gable)
        boards_z(x1, z0, z1, 0.0, gable)
        # mud wallow front right of the yard
        m.mound((2.4, 1.8, 0.06), G(2.0, -1.4, 0.0), "earth", seed=4, seg=10, rings=2)
        m.mound((1.6, 1.1, 0.07), G(2.1, -1.5, 0.0), "in_earth", seed=6, seg=9, rings=2)
    else:
        # open-front shed: back wall and two side walls; bays with low partitions on the cow shed
        boards_x(z1, x0, x1, 0.0, top, 1)
        slope = lambda zz: hfront + (top - hfront) * (zz - z0) / (z1 - z0) - 0.06
        boards_z(x0, z0, z1, 0.0, slope)
        boards_z(x1, z0, z1, 0.0, slope)
        if hid == "cow_shed":
            for k in (1, 2):
                x = x0 + hwid * k / 3
                for zz in (0.5, 1.05):
                    m.board(G(x, z0 + 0.4, zz), G(x, z1 - 0.1, zz), 0.16, 0.06, "new_wood2", up=(1, 0, 0))
                m.box((0.16, 0.16, top), G(x, z0 + 0.4, top / 2), "new_wood")
        # hay rack along the back wall
        m.box((hwid - 0.6, 0.4, 0.06), G((x0 + x1) / 2, z1 - 0.3, 1.3), "old_wood2")
        k = 0
        x = x0 + 0.4
        while x < x1 - 0.3:
            m.board(G(x, z1 - 0.5, 1.3), G(x, z1 - 0.06, 1.9), 0.04, 0.04, "old_dark", up=(1, 0, 0))
            x += 0.25


def hut_roof(m, hid):
    size, h, style, _w, rc = LAY[hid]
    hx, hz, hwid, hdep = spots(hid)["hut"]
    wall_h, rise, fl = h[3], h[4], h[5]
    x0, x1, z0, z1 = hx, hx + hwid, hz, hz + hdep
    top = fl + wall_h
    ov = 0.35
    m.part("roof")
    def tin_plane(a, b, c, d, n):
        m.slab([a, b, c, d], 0.04, rc[0], side_m=rc[1], bot_m="old_wood2")
        A, B, C, D = (Vector(v) for v in (a, b, c, d))
        L = (B - A).length
        k = int(L / 0.4)
        for i in range(1, k):
            f = i / k
            m.strip(A.lerp(B, f), D.lerp(C, f), 0.035, 0.03, rc[1], n)
    if style != "shed":
        zc = (z0 + z1) / 2
        ridge = top + rise + 0.05
        e = top - ov * rise / (hdep / 2) + 0.03
        # front slope (towards the yard, -z) and back slope
        a, b = G(x0 - ov, z0 - ov, e), G(x1 + ov, z0 - ov, e)
        c, d = G(x1 + ov, zc, ridge), G(x0 - ov, zc, ridge)
        nf = (Vector(b) - Vector(a)).cross(Vector(d) - Vector(a)).normalized()
        if nf.z < 0:
            a, b, c, d = b, a, d, c
            nf = -nf
        tin_plane(a, b, c, d, nf)
        a, b = G(x1 + ov, z1 + ov, e), G(x0 - ov, z1 + ov, e)
        c, d = G(x0 - ov, zc, ridge), G(x1 + ov, zc, ridge)
        nb = (Vector(b) - Vector(a)).cross(Vector(d) - Vector(a)).normalized()
        if nb.z < 0:
            a, b, c, d = b, a, d, c
            nb = -nb
        tin_plane(a, b, c, d, nb)
        m.board(G(x0 - ov - 0.02, zc, ridge + 0.03), G(x1 + ov + 0.02, zc, ridge + 0.03), 0.3, 0.05, rc[1])
        # gable triangles in the wall colour are part of the walls (boards follow the gable line)
    else:
        hfront = top + rise
        f = rise / (z1 - z0)
        a, b = G(x0 - ov, z0 - ov, hfront + ov * f + 0.08), G(x1 + ov, z0 - ov, hfront + ov * f + 0.08)
        c, d = G(x1 + ov, z1 + ov, top - ov * f + 0.02), G(x0 - ov, z1 + ov, top - ov * f + 0.02)
        n = (Vector(b) - Vector(a)).cross(Vector(d) - Vector(a)).normalized()
        if n.z < 0:
            a, b, c, d = b, a, d, c
            n = -n
        tin_plane(a, b, c, d, n)
        m.board(G(x0 - ov, z0 - ov, hfront + ov * f + 0.02), G(x1 + ov, z0 - ov, hfront + ov * f + 0.02), 0.2, 0.05, "trim", up=(0, 1, 0))
    m.part("body")


def finish(m, hid):
    size, h, style, _w, _r = LAY[hid]
    hx, hz, hwid, hdep = spots(hid)["hut"]
    fl = h[5]
    if style == "coop":
        nx, nz = spots(hid)["nest"]
        x0 = hx
        # nest box on the -x wall at the nest spot, lid sloping outward
        with m.at(G(x0 - 0.21, nz, fl + 0.3)):
            m.box((0.42, 0.9, 0.42), (0, 0, 0), "barn_red2", jitter=0.003)
            m.slab([(-0.26, -0.5, 0.2), (-0.26, 0.5, 0.2), (0.22, 0.5, 0.36), (0.22, -0.5, 0.36)][::-1], 0.03, "tin", side_m="old_dark")
            for y in (-0.3, 0.3):
                m.board((0.0, y, -0.2), (0.2, y, -0.48), 0.05, 0.05, "old_dark", up=(0, 1, 0))
        m.slab([G(hx + 0.05, hz + 0.05, fl + 0.02), G(hx + hwid - 0.05, hz + 0.05, fl + 0.02), G(hx + hwid - 0.05, hz + hdep - 0.05, fl + 0.02), G(hx + 0.05, hz + hdep - 0.05, fl + 0.02)][::-1], 0.02, "in_straw")
    else:
        m.slab([G(hx + 0.1, hz + 0.1, 0.03), G(hx + hwid - 0.1, hz + 0.1, 0.03), G(hx + hwid - 0.1, hz + hdep - 0.1, 0.03), G(hx + 0.1, hz + hdep - 0.1, 0.03)][::-1], 0.02, "in_straw")
        for k in range(3):
            m.box((0.9, 0.5, 0.43), G(hx + 0.8 + k * 0.95, hz + hdep - 0.6, 0.25), ("straw", "straw2")[k % 2], rot=(0, 0, k * 4), jitter=0.01)
    sign(m, hid)


def house(hid, stage):
    m = P.Model("%s_stage%d" % (hid, stage))
    lines = fence_posts(m, hid)
    hut_frame(m, hid)
    if stage >= 2:
        fence_rails(m, hid, lines)
        hut_walls(m, hid)
        troughs(m, hid, hid in ("stock_shed", "cow_shed"))
    if stage >= 3:
        hut_roof(m, hid)
        finish(m, hid)
    s = spots(hid)
    hx, hz, hwid, hdep = s["hut"]
    if stage >= 2:
        hw, hd = s["hw"], s["hd"]
        m.col((0.15, 2 * hd, FENCE_H), G(-hw, 0, FENCE_H / 2))
        m.col((0.15, 2 * hd, FENCE_H), G(hw, 0, FENCE_H / 2))
        m.col((2 * hw, 0.15, FENCE_H), G(0, hd, FENCE_H / 2))
        for sx in (-1, 1):
            w = hw - GATE_W / 2
            m.col((w, 0.15, FENCE_H), G(sx * (GATE_W / 2 + w / 2), -hd, FENCE_H / 2))
        m.col((0.12, hdep, 2.0), G(hx, hz + hdep / 2, 1.0))
        m.col((0.12, hdep, 2.0), G(hx + hwid, hz + hdep / 2, 1.0))
        m.col((hwid, 0.12, 2.0), G(hx + hwid / 2, hz + hdep, 1.0))
    for k in ("feed", "water", "nest", "gate", "sign"):
        if k == "nest" and hid != "hen_house":
            continue
        x, z = s[k]
        m.anchor(k, G(x, z))
    m.save()
    return m


def gate_leaf():
    m = P.Model("house_gate_leaf")
    L, H = 1.46, 1.15
    for z in (0.15, 0.6, H - 0.06):
        m.box((L, 0.05, 0.12), (L / 2, 0, z), "new_wood", jitter=0.003)
    for x in (0.05, L - 0.05):
        m.box((0.1, 0.06, H), (x, 0, H / 2), "new_wood2")
    m.board((0.12, -0.03, 0.18), (L - 0.12, -0.03, H - 0.1), 0.1, 0.04, "new_wood2", up=(0, -1, 0))
    for z in (0.25, H - 0.2):
        m.box((0.2, 0.07, 0.04), (0.08, 0, z), "iron")
    m.box((0.12, 0.07, 0.04), (L - 0.04, 0, 0.62), "iron")
    m.save()


if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or list(LAY.keys())
    for hid in want:
        for st in (1, 2, 3):
            house(hid, st)
    gate_leaf()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for hid in want:
            size = LAY[hid][0]
            fit = ((0, 0, 1.0), size * 0.72)
            names = ["%s_stage%d" % (hid, k) for k in (1, 2, 3)]
            P.lineup(names, cam, "%s_stages" % hid, fit, views=(("back34", (-0.8, 1.0, 0.75)), ("front34", (0.8, -1.0, 0.6))))
            P.pics(names[-1], cam)
