"""Big Head Ranch - car interiors: the cabin parts (seats, dashboard, wheel, doors, roof, floor, pedals).

Every function takes the Builder `b` and the cabin numbers `s` (a Spec, see build_interiors.py) and adds
pieces in vehicle space (metres, +Y forward, +X right, +Z up; the driver sits at s.drv = (x, y, z) = the hip
point on the seat, the same point as Vehicle.SEAT_FIT).
"""
import math
from mathutils import Vector, Matrix
from intlib import X, Y, Z, frame, rounded, rect, inset, circle, mix, hexc
from intlib import frame as frame   # (also used by the car files as P.frame)


class Spec(dict):
    def __getattr__(self, k):
        try:
            return self[k]
        except KeyError:
            raise AttributeError(k)

    def __setattr__(self, k, v):
        self[k] = v


def rot_x(deg):
    return Matrix.Rotation(math.radians(deg), 4, 'X')


def rot_y(deg):
    return Matrix.Rotation(math.radians(deg), 4, 'Y')


def rot_z(deg):
    return Matrix.Rotation(math.radians(deg), 4, 'Z')


def tr(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector((x, y, z)))


def wall_x(s, z):
    """Inner half width of the body at height z (the lower flanks of most bodies lean in)."""
    prof = s.get('wall_prof')
    if not prof:
        return s.wall
    if z <= prof[0][0]:
        return prof[0][1]
    for (z0, x0), (z1, x1) in zip(prof[:-1], prof[1:]):
        if z <= z1:
            f = (z - z0) / max(z1 - z0, 1e-6)
            return x0 + (x1 - x0) * f
    return prof[-1][1]


def knee_z(s):
    """Height from which the body keeps its full inner width (below it a flank, a skirt or a sill leans in)."""
    zk = s.floor
    for z, x in s.get('wall_prof', []):
        if x < s.wall - 0.006:
            zk = z + 0.06
    return zk


def wall_min(s, z0, z1):
    """Narrowest inner half width between two heights."""
    return min(wall_x(s, z0 + (z1 - z0) * t) for t in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0))


def clip_z(outline, lo, hi):
    """Cuts a (y, z) outline to the band lo <= z <= hi."""
    def half(poly, zc, keep_above):
        out = []
        n = len(poly)
        for i in range(n):
            a = poly[i]
            c = poly[(i + 1) % n]
            ia = (a[1] >= zc) if keep_above else (a[1] <= zc)
            ic = (c[1] >= zc) if keep_above else (c[1] <= zc)
            if ia:
                out.append(a)
            if ia != ic:
                t = (zc - a[1]) / (c[1] - a[1])
                out.append((a[0] + (c[0] - a[0]) * t, zc))
        return out
    p = half(outline, lo, True)
    if len(p) >= 3:
        p = half(p, hi, False)
    return p


def span_prism(b, s, outline, col, **kw):
    """A (y, z) outline pushed from side wall to side wall, stepped in where the body's flanks lean in."""
    zs = [p[1] for p in outline]
    lo, hi = min(zs), max(zs)
    zk = knee_z(s)
    cuts = [lo]
    if zk > lo + 0.05:
        for k in (1, 2, 3):
            zc = lo + (zk - lo) * k / 3.0
            if zc < hi - 0.01:
                cuts.append(zc)
    cuts.append(hi)
    for a, c in zip(cuts[:-1], cuts[1:]):
        part = clip_z(outline, a, c)
        if len(part) < 3:
            continue
        w = min(s.wall, wall_min(s, a, c))
        b.prism(part, -w, w, col, **kw)


# ====================================================================================== floor
def floor(b, s):
    fz, w, fy, by = s.floor, wall_min(s, s.floor, s.floor + 0.08), s.firewall_y, s.back_y
    toe = s.toe
    b.poly([(-w, by, fz), (w, by, fz), (w, fy - toe, fz), (-w, fy - toe, fz)], s.c_floor, Z)
    tz = fz + toe * 0.85
    b.poly([(-w, fy - toe, fz), (w, fy - toe, fz), (w, fy, tz), (-w, fy, tz)], s.c_floor, (0, -1, 1))
    wu = s.wall
    b.poly([(-wu, fy, tz), (wu, fy, tz), (wu, fy, s.dash_top - s.dash_h + 0.05), (-wu, fy, s.dash_top - s.dash_h + 0.05)], s.c_dark, (0, -1, 0))
    # wheel tubs that reach into the cabin (found by measuring the body)
    for tub in s.get('tubs', []):
        y0, y1, xin, top = tub[:4]
        prof = tub[4] if len(tub) > 4 else [(y0, top), (y1, top)]
        for sd in (-1.0, 1.0):
            # the cover follows the arch of the wheel housing along the car
            secs = []
            for (yy, zt) in prof:
                zt = max(zt, fz + 0.03)
                wo = min(s.wall, wall_min(s, fz, max(zt, fz + 0.05))) - 0.012
                secs.append([Vector((sd * xin, yy, fz - 0.01)), Vector((sd * wo, yy, fz - 0.01)), Vector((sd * wo, yy, zt)),
                             Vector((sd * (xin + 0.05), yy, zt)), Vector((sd * xin, yy, max(zt - 0.06, fz)))])
            b.loft(secs, s.c_floor)
    if s.get('tunnel', 0.0) > 0.0:
        tw = s.get('tunnel_w', 0.13)
        th = s.tunnel
        o = [(-tw, fz - 0.01), (tw, fz - 0.01), (tw * 0.62, fz + th), (-tw * 0.62, fz + th)]
        b.prism_y(o, by + 0.01, fy - 0.01, s.c_floor)
    # rubber mats in the front footwells, a pale patch where the driver's heel rests
    for i, sx in enumerate(s.front_xs):
        y0 = s.drv[1] + 0.34
        y1 = fy - toe - 0.015
        if y1 - y0 < 0.12:
            continue
        hw = min(0.2, abs(sx) - s.get('tunnel_w', 0.13) * (1.0 if s.get('tunnel', 0.0) > 0 else 0.0) - 0.02, w - abs(sx) - 0.04)
        for tub in s.get('tubs', []):
            if tub[0] < y1 and tub[1] > y0:
                hw = min(hw, tub[2] - abs(sx) - 0.012)
        hw = max(hw, 0.1)
        b.rbox(sx - hw, sx + hw, y0, y1, fz, fz + 0.014, s.c_mat, b=0.005)
        for k in range(4):   # ribs
            yy = y0 + 0.04 + k * (y1 - y0 - 0.08) / 3.0
            b.rbox(sx - hw + 0.03, sx + hw - 0.03, yy - 0.008, yy + 0.008, fz + 0.012, fz + 0.02, mix(s.c_mat, (1, 1, 1), 0.07), b=0.003)
        if i == 0 and s.get('worn', 0.0) > 0.0:
            b.poly([(sx - 0.02, y1 - 0.14, fz + 0.022), (sx + 0.1, y1 - 0.15, fz + 0.022), (sx + 0.12, y1 - 0.05, fz + 0.022), (sx + 0.0, y1 - 0.04, fz + 0.022)],
                   mix(s.c_mat, (0.75, 0.7, 0.62), 0.3), Z)


def pedals(b, s):
    x, fz, fy, toe = s.drv[0], s.floor, s.firewall_y, s.toe
    # a narrow footwell (between the wheel housings of a cab-over) pushes the pedals toward the middle
    for tub in s.get('tubs', []):
        if tub[1] > fy - toe - 0.1:
            x = max(x, -tub[2] + 0.17)
    metal = s.c_metal
    rub = mix(s.c_dark, (0, 0, 0), 0.35)
    # accelerator: long, hinged at the floor
    with b.at(tr(x + 0.17, fy - toe * 0.72, fz + 0.035) @ rot_x(-52)):
        b.rbox(-0.026, 0.026, -0.01, 0.012, 0.0, 0.15, rub, b=0.006)
    # brake (and clutch): a pad on an arm that hangs from under the dash
    pads = [x + 0.045]
    if s.get('manual', True):
        pads.append(x - 0.105)
    for px in pads:
        py = fy - toe - 0.045
        pz = fz + 0.15
        with b.at(tr(px, py, pz) @ rot_x(-28)):
            b.rbox(-0.042, 0.042, -0.012, 0.01, -0.03, 0.03, rub, b=0.006)
        if s.get('pedal_floor', False):   # hinged at the floor (tractor, bus)
            b.tube([(px, py + 0.01, pz), (px, py + 0.05, fz + 0.01)], 0.008, metal, n=4)
        else:
            b.tube([(px, py + 0.01, pz), (px, py + 0.09, pz + 0.12), (px, fy - 0.02, s.dash_top - s.dash_h + 0.04)], 0.008, metal, n=4)
    if s.get('dead_pedal', False):
        with b.at(tr(x - 0.24, fy - toe * 0.6, fz + 0.04) @ rot_x(-45)):
            b.rbox(-0.035, 0.035, -0.008, 0.008, 0.0, 0.13, metal, b=0.005)


# ====================================================================================== dashboard
def dash_outline(s):
    fw, top, fy, h = s.firewall_y, s.dash_top, s.face_y, s.dash_h
    o = [(fw, top - 0.015), (fy + 0.085, top + 0.004), (fy, top - 0.03), (fy + 0.022, top - h * 0.55), (fy + 0.055, top - h),
         (fy + 0.16, top - h - 0.03), (fw, top - h - 0.03)]
    return rounded(o, [0, 0.03, 0.03, 0, 0.03, 0.02, 0], 2)


def dash(b, s):
    w = s.wall - 0.005
    top = s.dash_top
    pad, face = s.c_pad, s.c_face

    def colfn(c, n):
        if n.z > 0.45:
            return pad
        if c.z > top - 0.05 and n.y < 0.0:
            return pad
        return face
    b.prism(dash_outline(s), -w, w, face, bevel=0.012, colfn=colfn)
    # the under-dash shelf / knee roll, a second tone
    fy, h = s.face_y, s.dash_h
    if s.get('knee_roll', True):
        o = rounded([(fy + 0.05, top - h - 0.012), (fy + 0.035, top - h + 0.035), (fy + 0.075, top - h + 0.05), (fy + 0.11, top - h - 0.012)], 0.012, 1)
        b.prism(o, -w + 0.02, w - 0.02, s.c_dark, bevel=0.01)
    # defroster outlets along the windscreen: a bright frame round a dark slot
    yy = s.firewall_y - 0.085
    for sx in (-1.0, 1.0):
        x0, x1 = sorted((sx * w * 0.22, sx * w * 0.8))
        b.rbox(x0, x1, yy - 0.006, yy + 0.034, top - 0.012, top + 0.003, s.c_bezel, b=0.003)
        b.poly([(x0 + 0.01, yy + 0.002, top + 0.0035), (x1 - 0.01, yy + 0.002, top + 0.0035), (x1 - 0.01, yy + 0.026, top + 0.0035), (x0 + 0.01, yy + 0.026, top + 0.0035)],
               mix(s.c_dark, (0, 0, 0), 0.6), Z, plain=True)
    # a stitched seam along the brow
    b.rbox(-w + 0.03, w - 0.03, s.face_y + 0.03, s.face_y + 0.042, top - 0.012, top - 0.002, mix(pad, (1, 1, 1), 0.12), b=0.003)
    if s.get('dash_speaker', False):
        x0, x1, y0, y1 = -0.11, 0.13, s.face_y + 0.11, s.face_y + 0.21
        zt = top + 0.001
        b.rbox(x0, x1, y0, y1, zt - 0.01, zt + 0.004, mix(pad, (1, 1, 1), 0.1), b=0.004)
        for k in range(6):
            xx = x0 + 0.025 + k * (x1 - x0 - 0.05) / 5.0
            b.poly([(xx - 0.006, y0 + 0.012, zt + 0.0045), (xx + 0.006, y0 + 0.012, zt + 0.0045), (xx + 0.006, y1 - 0.012, zt + 0.0045), (xx - 0.006, y1 - 0.012, zt + 0.0045)],
                   mix(s.c_dark, (0, 0, 0), 0.6), Z, plain=True)


def gauge_frame(s):
    """The plane of the instrument panel: origin in front of the driver, local x right, y up the panel, z at the driver."""
    t = math.radians(s.get('gauge_tilt', 18.0))
    g = Vector((s.drv[0], s.face_y - 0.02 + s.get('gauge_dy', 0.0), s.dash_top - 0.035 + s.get('gauge_dz', 0.0)))
    return frame(g, X, (0.0, math.sin(t), math.cos(t)))


NEEDLE_ROT = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))


def dial(b, s, G, cx, cy, r, name, kind, ticks=9, sweep=(135.0, -135.0), face=None, needle=None):
    """One round dial on the instrument plane G: face (glow part), bezel, ticks; the needle is its own part."""
    face = face or s.c_dial
    b.part('glow')
    with b.at(G):
        b.disc((cx, cy, 0.003), Z, r, face, n=14, plain=True)
        a0, a1 = sweep
        for i in range(ticks):
            a = math.radians(90.0 + a0 + (a1 - a0) * i / (ticks - 1))
            d = Vector((math.cos(a), math.sin(a), 0.0))
            p = d.cross(Z) * (0.0035 if i % 2 == 0 else 0.002)
            c0 = Vector((cx, cy, 0.0042)) + d * r * (0.72 if i % 2 == 0 else 0.8)
            c1 = Vector((cx, cy, 0.0042)) + d * r * 0.93
            col = s.c_tick if not (kind == 'speed' and i >= ticks - 2 and s.get('redline', False)) else s.c_needle
            b.poly([c0 - p, c0 + p, c1 + p, c1 - p], col, Z, plain=True)
    b.part('static')
    with b.at(G):
        b.ring_flat((cx, cy, 0.002), Z, r, r + 0.007, s.c_bezel, n=14, lift=0.006)
    # needle
    N = G @ tr(cx, cy, 0.008) @ NEEDLE_ROT
    b.part(name, N)
    L = r * 0.86
    b.poly([(-0.0045, 0.0, -r * 0.2), (0.0045, 0.0, -r * 0.2), (0.0016, 0.0, L), (-0.0016, 0.0, L)], needle or s.c_needle, (0, -1, 0), plain=True)
    b.disc((0, -0.0015, 0), (0, -1, 0), r * 0.17, mix(s.c_dark, (0, 0, 0), 0.4), n=8, plain=True)
    b.part('static')


def binnacle(b, s, style='twin'):
    """The hooded instrument pod in front of the driver and its dials."""
    G = gauge_frame(s)
    hw = s.get('pod_w', 0.21)
    hh = s.get('pod_h', 0.075)
    pod = s.get('c_pod', s.c_pad)
    with b.at(G):
        b.rbox(-hw, hw, -hh - 0.012, hh, -0.12, -0.002, pod, b=0.012)
        # hood with a brow that shades the dials
        o = rounded([(-0.12, hh - 0.004), (0.035, hh + 0.004), (0.04, hh + 0.022), (-0.12, hh + 0.03)], 0.008, 1)
        b.extrude(o, (0, 0, 0), Z, Y, -hw - 0.016, hw + 0.016, pod, bevel=0.008)
        for sd in (-1.0, 1.0):   # cheeks
            o2 = [(-0.12, -hh - 0.012), (0.004, -hh - 0.012), (0.036, hh + 0.01), (-0.12, hh + 0.01)]
            b.extrude(o2, (0, 0, 0), Z, Y, sd * hw, sd * (hw + 0.016), pod)
        b.poly([(-hw + 0.012, -hh + 0.002, 0.0005), (hw - 0.012, -hh + 0.002, 0.0005), (hw - 0.012, hh - 0.008, 0.0005), (-hw + 0.012, hh - 0.008, 0.0005)],
               s.c_panel, Z, plain=True)
    out = {}
    if style == 'twin':        # big speedometer, smaller fuel dial, warning lamps between
        r = min(hh - 0.012, 0.062)
        dial(b, s, G, -hw * 0.42, -0.004, r, 'needle_speed', 'speed', ticks=9)
        dial(b, s, G, hw * 0.5, -0.008, r * 0.72, 'needle_fuel', 'fuel', ticks=5, sweep=(55.0, -55.0))
        out['speed'] = (135.0, -135.0)
        out['fuel'] = (55.0, -55.0)
        b.part('glow')
        with b.at(G):
            for i, c in enumerate(['#d9412f', '#e0a52c', '#3f9a57']):
                b.disc((hw * 0.06, 0.03 - i * 0.026, 0.003), Z, 0.007, hexc(c), n=6, plain=True)
        b.part('static')
    elif style == 'sport':     # rev counter in the middle, speedometer left, fuel right
        r = min(hh - 0.01, 0.06)
        dial(b, s, G, -hw * 0.56, -0.006, r * 0.86, 'needle_speed', 'speed', ticks=11)
        dial(b, s, G, hw * 0.6, -0.012, r * 0.62, 'needle_fuel', 'fuel', ticks=5, sweep=(55.0, -55.0))
        dial(b, s, G, 0.012, 0.0, r, 'needle_rev', 'rev', ticks=9, face=s.get('c_dial_rev', s.c_dial))
        out['speed'] = (135.0, -135.0)
        out['fuel'] = (55.0, -55.0)
        out['rev'] = (135.0, -135.0)
    elif style == 'van':       # one wide dial, fuel beside it, a row of lamps under
        r = min(hh - 0.012, 0.058)
        dial(b, s, G, -hw * 0.36, 0.0, r, 'needle_speed', 'speed', ticks=9)
        dial(b, s, G, hw * 0.46, 0.008, r * 0.66, 'needle_fuel', 'fuel', ticks=5, sweep=(55.0, -55.0))
        out['speed'] = (135.0, -135.0)
        out['fuel'] = (55.0, -55.0)
        b.part('glow')
        with b.at(G):
            for i, c in enumerate(['#d9412f', '#e0a52c', '#3f9a57', '#3f7fd0']):
                b.poly([(hw * 0.2 + i * 0.026, -hh + 0.012, 0.003), (hw * 0.2 + i * 0.026 + 0.018, -hh + 0.012, 0.003),
                        (hw * 0.2 + i * 0.026 + 0.018, -hh + 0.024, 0.003), (hw * 0.2 + i * 0.026, -hh + 0.024, 0.003)], hexc(c), Z, plain=True)
        b.part('static')
    s['_dials'] = out
    return G


def face_frame(s, x, z):
    """A frame flat on the dashboard face at car x and height z: local x right, y up the face, z at the cabin."""
    top, h, fy = s.dash_top, s.dash_h, s.face_y
    # the face runs from (fy, top-0.03) to (fy+0.055, top-h): find y at this z
    f = max(0.0, min(1.0, (top - 0.03 - z) / max(h - 0.03, 0.01)))
    if f < 0.5:
        y = fy + 0.022 * (f / 0.5)
    else:
        y = fy + 0.022 + 0.033 * ((f - 0.5) / 0.5)
    d = Vector((0.0, -0.045, h * 0.5)).normalized()   # up along the face
    return frame((x, y - 0.002, z), X, d)


def radio(b, s, x, z, w=0.19, h=0.055, knobs=True, display=True):
    F = face_frame(s, x, z)
    with b.at(F):
        b.rbox(-w / 2, w / 2, -h / 2, h / 2, -0.01, 0.012, mix(s.c_dark, (0, 0, 0), 0.3), b=0.006)
        if knobs:
            for kx in (-w / 2 + 0.022, w / 2 - 0.022):
                b.cyl((kx, 0, 0.01), (kx, 0, 0.03), 0.013, s.c_metal, n=8)
        for i in range(5):   # preset buttons
            bx = -0.046 + i * 0.023
            b.rbox(bx - 0.009, bx + 0.009, -h / 2 + 0.006, -h / 2 + 0.018, 0.01, 0.017, s.c_face, b=0.002)
    if display:
        b.part('glow')
        with b.at(F):
            b.poly([(-0.05, -0.002, 0.0125), (0.05, -0.002, 0.0125), (0.05, h / 2 - 0.008, 0.0125), (-0.05, h / 2 - 0.008, 0.0125)], s.get('c_display', hexc('#e8b04a')), Z, plain=True)
        b.part('static')


def heater(b, s, x, z, n=3):
    F = face_frame(s, x, z)
    with b.at(F):
        b.rbox(-0.085, 0.085, -0.03, 0.03, -0.004, 0.004, s.c_bezel, b=0.004)
        for i in range(n):
            yy = 0.016 - i * 0.016
            b.poly([(-0.07, yy - 0.003, 0.0045), (0.07, yy - 0.003, 0.0045), (0.07, yy + 0.003, 0.0045), (-0.07, yy + 0.003, 0.0045)], mix(s.c_dark, (0, 0, 0), 0.5), Z, plain=True)
            kx = -0.05 + ((i * 37) % 9) * 0.011
            b.rbox(kx - 0.006, kx + 0.006, yy - 0.007, yy + 0.007, 0.004, 0.018, s.c_knob, b=0.002)


def glovebox(b, s, x, z, w=0.34, h=0.13):
    F = face_frame(s, x, z)
    with b.at(F):
        b.rbox(-w / 2, w / 2, -h / 2, h / 2, -0.004, 0.006, mix(s.c_face, (1, 1, 1), 0.06), b=0.006)
        b.cyl((0, h / 2 - 0.028, 0.005), (0, h / 2 - 0.028, 0.014), 0.012, s.c_metal, n=8)


def vent_round(b, s, x, z, r=0.036):
    F = face_frame(s, x, z)
    with b.at(F):
        b.cyl((0, 0, -0.004), (0, 0, 0.012), r, s.c_bezel, n=10)
        b.disc((0, 0, 0.0125), Z, r * 0.78, mix(s.c_dark, (0, 0, 0), 0.55), n=10, plain=True)
        for k in (-1, 0, 1):
            b.rbox(-r * 0.7, r * 0.7, k * r * 0.36 - 0.003, k * r * 0.36 + 0.003, 0.011, 0.016, s.c_bezel, b=0.001)


def vent_slot(b, s, x, z, w=0.13, h=0.045):
    F = face_frame(s, x, z)
    with b.at(F):
        b.rbox(-w / 2, w / 2, -h / 2, h / 2, -0.004, 0.006, s.c_bezel, b=0.004)
        b.poly([(-w / 2 + 0.008, -h / 2 + 0.007, 0.0065), (w / 2 - 0.008, -h / 2 + 0.007, 0.0065), (w / 2 - 0.008, h / 2 - 0.007, 0.0065), (-w / 2 + 0.008, h / 2 - 0.007, 0.0065)],
               mix(s.c_dark, (0, 0, 0), 0.55), Z, plain=True)
        for k in range(3):
            yy = -h / 2 + 0.012 + k * (h - 0.024) / 2.0
            b.rbox(-w / 2 + 0.008, w / 2 - 0.008, yy - 0.002, yy + 0.002, 0.006, 0.011, s.c_bezel, b=0.001)


# ====================================================================================== steering
def wheel_frame(s):
    """Hub centre frame of the steering wheel: local +Y runs down the column (away from the driver)."""
    c = Vector(s.wheel_c)
    t = math.radians(s.wheel_tilt)
    a = Vector((0.0, math.cos(t), -math.sin(t)))
    return frame(c, X, a)


def bar(b, p0, p1, wdir, w0, w1, t, col):
    """A flat bar from p0 to p1: width along wdir, thickness t square to it."""
    p0 = Vector(p0)
    p1 = Vector(p1)
    d = (p1 - p0).normalized()
    wv = Vector(wdir).normalized()
    tv = d.cross(wv).normalized()
    secs = []
    for p, w in ((p0, w0), (p1, w1)):
        secs.append([p - wv * w * 0.5 - tv * t * 0.5, p + wv * w * 0.5 - tv * t * 0.5, p + wv * w * 0.5 + tv * t * 0.5, p - wv * w * 0.5 + tv * t * 0.5])
    b.loft(secs, col)


def steering(b, s, style='truck'):
    W = wheel_frame(s)
    R = s.wheel_r
    dish = s.get('wheel_dish', 0.05)
    rim_c = s.c_rim
    worn = s.get('worn', 0.0)
    marker = s.get('c_marker')

    def rim_col(c, n):
        ang = math.degrees(math.atan2(c.z, c.x))
        if marker is not None and abs(ang - 90.0) < 9.0:
            return marker
        if worn > 0.0 and (abs(ang - 150.0) < 22.0 or abs(ang - 30.0) < 22.0):
            return mix(rim_c, (0.72, 0.6, 0.45), 0.35 * worn)
        return None
    b.part('wheel', W)
    tube_r = s.get('rim_r', 0.016)
    b.torus(R, tube_r, rim_c, nseg=18, nring=6, colfn=rim_col)
    if style == 'truck':
        # three thin bright spokes and a big horn cap
        for ang in (180.0, 0.0, 270.0):
            a = math.radians(ang)
            d = Vector((math.cos(a), 0.0, math.sin(a)))
            wdir = Vector((-math.sin(a), 0.0, math.cos(a)))
            bar(b, d * (R - 0.004), d * 0.035 + Y * dish, wdir, 0.02, 0.03, 0.007, s.c_metal)
        b.cyl((0, dish - 0.022, 0), (0, dish + 0.03, 0), 0.05, s.c_rim, n=12)
        b.cyl((0, dish - 0.034, 0), (0, dish - 0.022, 0), 0.036, s.c_horn, n=12)
        b.disc((0, dish - 0.0345, 0), (0, -1, 0), 0.016, s.c_accent, n=8, plain=True)
    elif style == 'sport':
        # three flat drilled spokes, a small thick rim, a round boss
        for ang in (180.0, 0.0, 270.0):
            a = math.radians(ang)
            d = Vector((math.cos(a), 0.0, math.sin(a)))
            wdir = Vector((-math.sin(a), 0.0, math.cos(a)))
            bar(b, d * (R - 0.004), d * 0.04 + Y * dish, wdir, 0.05, 0.036, 0.006, s.c_metal)
            for k in (0.42, 0.62, 0.8):   # drilled holes
                c = d * (0.04 + (R - 0.044) * k) + Y * (dish * (1.0 - k) - 0.0036)
                n = (Y * -1.0 + d * (dish / max(R - 0.044, 0.01))).normalized()
                b.disc(c, n, 0.0085 + 0.004 * k, mix(s.c_dark, (0, 0, 0), 0.6), n=6, plain=True)
        b.cyl((0, dish - 0.02, 0), (0, dish + 0.03, 0), 0.046, s.c_dark, n=12)
        b.cyl((0, dish - 0.03, 0), (0, dish - 0.02, 0), 0.03, s.c_horn, n=10)
        b.disc((0, dish - 0.0305, 0), (0, -1, 0), 0.014, s.c_accent, n=6, plain=True)
    else:   # 'van': two wide spokes set low, a soft square pad
        for ang in (200.0, -20.0):
            a = math.radians(ang)
            d = Vector((math.cos(a), 0.0, math.sin(a)))
            wdir = Vector((-math.sin(a), 0.0, math.cos(a)))
            bar(b, d * (R - 0.004), d * 0.05 + Y * dish + Z * -0.01, wdir, 0.045, 0.06, 0.012, s.c_rim)
        with b.at(tr(0, dish - 0.03, -0.012)):
            b.rbox(-0.075, 0.075, 0.0, 0.05, -0.05, 0.045, s.c_rim, b=0.014)
            b.poly([(-0.03, -0.0005, -0.012), (0.03, -0.0005, -0.012), (0.03, -0.0005, 0.012), (-0.03, -0.0005, 0.012)], s.c_accent, (0, -1, 0), plain=True)
    b.part('static')
    # the column, its shroud and the stalks ride in the wheel's frame but never turn
    L = s.get('column_len', 0.32)
    with b.at(W):
        b.cyl((0, dish + 0.02, 0), (0, L, 0), 0.026, s.c_column, n=8)
        if style != 'truck':
            b.rbox(-0.05, 0.05, dish + 0.035, min(L, 0.24), -0.05, 0.04, s.c_column, b=0.014)
        else:
            b.cyl((0, dish + 0.03, 0), (0, dish + 0.09, 0), 0.036, s.c_column, n=10)
        # indicator stalk (left)
        b.tube([(-0.03, dish + 0.065, 0.0), (-0.12, dish + 0.055, 0.012), (-0.165, dish + 0.04, 0.02)], 0.006, s.c_dark, n=5)
        b.cyl((-0.165, dish + 0.04, 0.02), (-0.195, dish + 0.03, 0.024), 0.0095, s.c_knob, n=6)
        if style == 'truck':
            # gear lever on the column ("three on the tree") with a pale knob
            b.tube([(0.03, dish + 0.075, 0.0), (0.13, dish + 0.05, 0.05), (0.185, dish + 0.012, 0.085)], 0.006, s.c_metal, n=5)
            b.ball((0.19, dish + 0.006, 0.09), 0.02, s.c_knob)
        else:
            b.tube([(0.03, dish + 0.065, 0.0), (0.12, dish + 0.055, 0.012), (0.16, dish + 0.04, 0.02)], 0.006, s.c_dark, n=5)
            b.cyl((0.16, dish + 0.04, 0.02), (0.19, dish + 0.03, 0.024), 0.0095, s.c_knob, n=6)
        # the key and a little fob
        b.cyl((0.03, dish + 0.12, -0.02), (0.062, dish + 0.115, -0.03), 0.007, s.c_metal, n=6)
        b.rbox(0.058, 0.066, dish + 0.104, dish + 0.126, -0.062, -0.03, s.c_accent, b=0.002)
    return W


# ====================================================================================== seats
def seat_outline(k, cf, ct, lean, H, bt, hk_max, bk_max, part='both'):
    """Side outline (y, z) of a seat, hip point at (0, 0). k = 0 in the middle .. 1 on a side bolster.
    part: 'both' (one L-shaped piece), 'cushion' or 'back'."""
    hk = hk_max * k
    bk = bk_max * k
    sl, cl = math.sin(lean), math.cos(lean)
    B0 = Vector((-0.155, 0.0))
    d = Vector((-sl, cl))
    nf = Vector((cl, sl))

    def bp(h, n):
        q = B0 + d * h + nf * n
        return (q.x, q.y)
    bottom = -ct - 0.02
    cush = [(cf - 0.03, bottom), (cf, -ct * 0.45), (cf - 0.012, -0.02 + hk * 0.5), (cf - 0.07, 0.004 + hk), (0.02, -0.022 + hk), (-0.12, -0.008 + hk)]
    back = [bp(0.10, 0.01 + bk), bp(H * 0.5, -0.012 + bk), bp(H - 0.06, 0.0 + bk * 0.7), bp(H, -0.03), bp(H - 0.02, -bt * 0.75), bp(H * 0.45, -bt), bp(0.0, -bt - 0.01)]
    if part == 'cushion':
        return [(-0.2, bottom)] + cush + [(-0.2, -0.01 + hk)]
    if part == 'back':
        return [bp(-0.05, 0.0)] + back + [bp(-0.07, -bt * 0.8)]
    rear_bottom = (B0.x - bt - 0.02, bottom)
    return [rear_bottom] + cush + back


def seat(b, s, x, y, z, w=0.5, kind='std', lean=14.0, H=0.56, col=None, accent=None, headrest=True):
    """One seat for one sitter (hip point x, y, z): a sculpted shell with side bolsters."""
    col = col or s.c_seat
    shell = s.get('c_seat_shell', s.c_dark)
    lean_r = math.radians(lean)
    if kind == 'bucket':
        hk, bk, cf, ct, bt = 0.055, 0.085, 0.36, 0.11, 0.075
    else:
        hk, bk, cf, ct, bt = 0.022, 0.035, 0.34, 0.13, 0.1
    hw = w * 0.5
    st = [(-hw, 0.75, 0.014), (-hw + 0.014, 1.0, 0.0), (-hw + 0.075, 1.0, 0.0), (-hw + 0.125, 0.0, 0.0)]
    if accent is not None:
        st += [(-0.055, 0.0, 0.0)]
    stations = st + [(-a, k, i) for (a, k, i) in reversed(st)]
    secs = []
    for (sx, k, ins) in stations:
        o = seat_outline(k, cf, ct, lean_r, H, bt, hk, bk)
        if ins > 0.0:
            o = inset(o, ins)
        secs.append([Vector((x + sx, y + p[0], z + p[1])) for p in o])

    def colfn(c, n):
        lx = c.x - x
        if n.z < -0.5 or (n.y < -0.35 and c.y < y - 0.2):
            return shell
        if accent is not None and abs(lx) < 0.055 and (n.z > 0.2 or n.y > 0.2):
            return accent
        if abs(lx) > hw - 0.07 and kind == 'bucket':
            return mix(col, (0, 0, 0), 0.12)
        return None
    b.loft(secs, col, colfn=colfn)
    # head restraint
    sl, cl = math.sin(lean_r), math.cos(lean_r)
    top = Vector((x, y - 0.155 - sl * H, z + cl * H))
    if headrest:
        if kind == 'bucket':
            with b.at(tr(top.x, top.y - 0.04, top.z - 0.02) @ rot_x(-lean * 0.6)):
                b.rbox(-0.13, 0.13, -0.035, 0.04, 0.0, 0.2, col, b=0.03, seg=2)
                b.poly([(-0.06, 0.0405, 0.07), (0.06, 0.0405, 0.07), (0.06, 0.0405, 0.1), (-0.06, 0.0405, 0.1)], mix(shell, (0, 0, 0), 0.5), Y, plain=True)
        else:
            for px in (-0.06, 0.06):
                b.cyl((x + px, top.y - 0.05, top.z - 0.03), (x + px, top.y - 0.065, top.z + 0.07), 0.007, s.c_metal, n=5, caps=False)
            with b.at(tr(top.x, top.y - 0.06, top.z + 0.05) @ rot_x(-lean * 0.5)):
                b.rbox(-0.12, 0.12, -0.045, 0.04, 0.0, 0.16, col, b=0.028, seg=2)
    # base and runners
    fz = s.floor
    b.rbox(x - hw + 0.06, x + hw - 0.06, y - 0.2, y + 0.25, fz + 0.03, z - ct - 0.015, shell, b=0.012)
    for rx in (-hw + 0.08, hw - 0.08):
        b.rbox(x + rx - 0.015, x + rx + 0.015, y - 0.24, y + 0.31, fz, fz + 0.035, s.c_metal, b=0.004)
    # recline lever on the door side
    sd = -1.0 if x < 0 else 1.0
    b.rbox(x + sd * (hw - 0.005), x + sd * (hw + 0.012), y - 0.16, y - 0.02, z - ct * 0.9, z - ct * 0.9 + 0.022, shell, b=0.004)


def bench(b, s, x0, x1, y, z, lean=13.0, H=0.5, col=None, pleat=0.19, worn=0.0, ends=0.07, cf=0.34):
    """A bench across the cab (hip line y, z): pleated cushion and back, plain end panels."""
    col = col or s.c_seat
    shell = s.get('c_seat_shell', s.c_dark)
    lean_r = math.radians(lean)
    ct, bt = 0.14, 0.11
    width = x1 - x0
    n = max(2, round((width - 2 * ends) / pleat))
    pw = (width - 2 * ends) / n
    cuts = [x0, x0 + ends] + [x0 + ends + pw * (i + 1) for i in range(n)]
    cuts[-1] = x1 - ends
    cuts.append(x1)
    co = [(y + p[0], z + p[1]) for p in rounded(seat_outline(0.0, cf, ct, lean_r, H, bt, 0, 0, 'cushion'), [0, 0.02, 0.03, 0.03, 0, 0, 0, 0], 2)]
    bo = [(y + p[0], z + p[1]) for p in rounded(seat_outline(0.0, cf, ct, lean_r, H, bt, 0, 0, 'back'), [0, 0, 0, 0.02, 0.04, 0.03, 0, 0, 0], 2)]
    for i in range(len(cuts) - 1):
        a, c = cuts[i], cuts[i + 1]
        end = i == 0 or i == len(cuts) - 2
        mid = (a + c) * 0.5
        tone = col
        if end:
            tone = mix(col, (0, 0, 0), 0.14)
        elif worn > 0.0:
            near = max(0.0, 1.0 - abs(mid - s.drv[0]) / 0.3)
            tone = mix(col, s.get('c_seat_worn', mix(col, (1, 1, 1), 0.25)), worn * (0.25 + 0.75 * near) * (0.6 + 0.4 * ((i * 7) % 3) / 2.0))

        def cfn(cc, nn, tone=tone):
            if nn.z < -0.6:
                return shell
            return tone
        b.prism(co, a, c, tone, bevel=0.012 if not end else 0.02, colfn=cfn)

        def bfn(cc, nn, tone=tone):
            if nn.y < -0.4:
                return shell
            return tone
        b.prism(bo, a, c, tone, bevel=0.012 if not end else 0.02, colfn=bfn)
    # the frame under it
    fz = s.floor
    b.rbox(x0 + 0.05, x1 - 0.05, y - 0.19, y + 0.24, fz + 0.03, z - ct - 0.012, shell, b=0.012)
    for rx in (x0 + 0.12, x1 - 0.12):
        b.rbox(rx - 0.02, rx + 0.02, y - 0.22, y + 0.3, fz, fz + 0.04, s.c_metal, b=0.004)


# ====================================================================================== doors
def door(b, s, side, y0, y1, crank=False, speaker=False, pocket=False, handle=True, own_part=True, bare=False):
    """Trim panel on one side wall from y0 (rear) to y1 (front): carpet strip, panel, shoulder roll, armrest.
    own_part: it becomes the part door_l / door_r with its origin on the hinge line (front edge, at the floor),
    so the game can swing it with the door. bare: only the panel (fixed pieces in front of / behind a door)."""
    if own_part and not bare:
        name = 'door_l' if side < 0 else 'door_r'
        hinge = tr(float(side) * s.wall, y1, s.floor)
        b.part(name, hinge)
        with b.at(hinge.inverted()):
            _door(b, s, side, y0, y1, crank, speaker, pocket, handle, bare)
        b.part('static')
    else:
        _door(b, s, side, y0, y1, crank, speaker, pocket, handle, bare)


def _door(b, s, side, y0, y1, crank, speaker, pocket, handle, bare):
    sd = float(side)
    w, fz, sill = s.wall, s.floor, s.sill - 0.004
    sz = s.drv[2]
    hs = [fz, fz + 0.1, fz + 0.12]
    zk = knee_z(s)
    k = 1
    while fz + 0.12 + k * 0.06 < min(zk + 0.03, sill - 0.15):
        hs.append(fz + 0.12 + k * 0.06)
        k += 1
    hs += [sill - 0.13, sill - 0.085, sill - 0.03, sill]

    def wx(z):
        # a little look-around, so a ledge between two heights never pokes through the trim
        return min(w, wall_min(s, z - 0.035, z + 0.035))

    def thick(z):
        if z <= fz + 0.1001:
            return 0.016
        if z >= sill - 0.0001:
            return 0.026
        if z >= sill - 0.0851:
            return 0.05
        return 0.03
    inner = [(sd * (wx(z) - thick(z)), z) for z in hs]
    outer = [(sd * (wx(z) + 0.004), z) for z in reversed(hs)]
    o = inner + outer

    def colfn(c, n):
        if c.z < fz + 0.115:
            return s.c_floor
        if c.z > sill - 0.12:
            return s.c_roll
        return None
    b.prism_y(o, y0, y1, s.c_door, colfn=colfn)
    if bare:
        return
    xi = sd * (w - 0.03)
    sy = s.drv[1]
    # cloth / vinyl insert
    iz0, iz1 = sz - 0.04, sill - 0.16
    iy0, iy1 = max(y0 + 0.06, sy - 0.3), min(y1 - 0.08, sy + 0.5)
    if iz1 - iz0 > 0.08:
        o2 = rounded(rect(iy0, iy1, iz0, iz1), 0.03, 1)
        b.extrude(o2, (0, 0, 0), Y, Z, xi - sd * 0.008, xi + sd * 0.004, s.c_insert, bevel=0.004)
    # armrest with a pull cup
    za = sz + 0.17
    if za + 0.06 < sill - 0.1:
        o3 = [(xi + sd * 0.002, za - 0.02), (xi - sd * 0.06, za - 0.005), (xi - sd * 0.075, za + 0.022), (xi - sd * 0.06, za + 0.042), (xi + sd * 0.002, za + 0.048)]
        b.prism_y(o3, sy - 0.1, min(sy + 0.34, y1 - 0.06), s.c_roll, bevel=0.016)
    if handle:
        hy = min(sy + 0.44, y1 - 0.12)
        hz = min(za + 0.13, sill - 0.2)
        b.rbox(min(xi, xi - sd * 0.006), max(xi, xi - sd * 0.006), hy - 0.02, hy + 0.09, hz - 0.022, hz + 0.022, s.c_bezel, b=0.003)
        b.rbox(min(xi - sd * 0.004, xi - sd * 0.016), max(xi - sd * 0.004, xi - sd * 0.016), hy, hy + 0.07, hz - 0.008, hz + 0.008, s.c_metal, b=0.003)
    if crank:
        cy, cz = min(sy + 0.33, y1 - 0.2), sz + 0.06
        b.cyl((xi, cy, cz), (xi - sd * 0.022, cy, cz), 0.02, s.c_metal, n=8)
        b.rbox(min(xi - sd * 0.016, xi - sd * 0.026), max(xi - sd * 0.016, xi - sd * 0.026), cy - 0.01, cy + 0.075, cz - 0.01, cz + 0.01, s.c_metal, b=0.003)
        b.cyl((xi - sd * 0.024, cy + 0.066, cz), (xi - sd * 0.052, cy + 0.066, cz), 0.011, s.c_knob, n=6)
    if speaker:
        py, pz = min(sy + 0.42, y1 - 0.14), fz + 0.26
        b.cyl((xi, py, pz), (xi - sd * 0.008, py, pz), 0.075, s.c_bezel, n=12)
        b.disc((xi - sd * 0.0085, py, pz), (-sd, 0, 0), 0.06, mix(s.c_dark, (0, 0, 0), 0.5), n=12, plain=True)
    if pocket:
        b.rbox(min(xi, xi - sd * 0.035), max(xi, xi - sd * 0.035), sy - 0.2, min(sy + 0.3, y1 - 0.1), fz + 0.13, fz + 0.27, s.c_roll, b=0.01)
    # lock pin
    b.cyl((sd * (w - 0.04), sy - 0.16, sill - 0.004), (sd * (w - 0.04), sy - 0.16, sill + 0.028), 0.006, s.c_metal, n=5)


def back_wall(b, s, y, z_top, shelf=0.0):
    """The wall behind the seats (a pick-up cab, a van bulkhead)."""
    w, fz = s.wall, s.floor
    o = [(y - 0.03, fz), (y, fz), (y, z_top - 0.04), (y - 0.012, z_top), (y - 0.03, z_top)]
    span_prism(b, s, o, s.c_door)
    if shelf > 0.0:
        b.rbox(-w + 0.02, w - 0.02, y, y + shelf, z_top - 0.06, z_top - 0.035, s.c_roll, b=0.01)


# ====================================================================================== roof
def headliner(b, s, y0, y1, hx):
    z = s.roof - 0.02
    o = rounded(rect(-hx, hx, y0, y1), 0.07, 2)
    b.extrude(o, (0, 0, 0), X, Y, z, z + 0.012, s.c_head, bevel=0.0)
    # seams
    for k in (0.33, 0.66):
        yy = y0 + (y1 - y0) * k
        b.poly([(-hx + 0.03, yy - 0.004, z - 0.0006), (hx - 0.03, yy - 0.004, z - 0.0006), (hx - 0.03, yy + 0.004, z - 0.0006), (-hx + 0.03, yy + 0.004, z - 0.0006)],
               mix(s.c_head, (0, 0, 0), 0.16), (0, 0, -1), plain=True)
    # roof lamp
    ly = (y0 + y1) * 0.5 + 0.02
    b.rbox(-0.065, 0.065, ly - 0.04, ly + 0.04, z - 0.016, z + 0.002, s.c_bezel, b=0.006)
    b.part('dome')
    b.poly([(-0.05, ly - 0.028, z - 0.0168), (0.05, ly - 0.028, z - 0.0168), (0.05, ly + 0.028, z - 0.0168), (-0.05, ly + 0.028, z - 0.0168)], hexc('#efe6c9'), (0, 0, -1), plain=True)
    b.part('static')
    s['_dome'] = (0.0, ly, z - 0.03)


def visors(b, s, drop=28.0):
    """Two sun visors hinged at the top of the windscreen, hanging a little way down."""
    wy, wz = s.ws_top
    hx = s.ws_top_hx
    for sx in s.front_xs[:2] if len(s.front_xs) > 1 else (-0.3, 0.3):
        cx = max(-hx + 0.19, min(hx - 0.19, sx * 0.8))
        with b.at(tr(cx, wy - 0.035, wz - 0.012) @ rot_x(-drop)):
            b.rbox(-0.165, 0.165, -0.008, 0.008, -0.12, 0.0, s.c_visor, b=0.006)
            b.cyl((-0.15, 0, 0.004), (0.15, 0, 0.004), 0.006, s.c_metal, n=5)


def mirror(b, s, hang=None):
    """Rear-view mirror on a stalk at the top of the windscreen; something small may hang from it."""
    wy, wz = s.ws_top
    c = Vector((0.0, wy - 0.11, wz - 0.085))
    b.tube([(0.0, wy - 0.03, wz - 0.005), (0.0, wy - 0.07, wz - 0.05), c + Vector((0, 0.012, 0.0))], 0.008, s.c_bezel, n=5)
    eye = Vector((s.drv[0], s.drv[1] + 0.05, s.drv[2] + 0.72))
    nrm = (eye - c).normalized()
    nrm = (nrm + Vector((0, -1, 0)) * 0.9).normalized()
    F = frame(c, Z.cross(nrm), nrm.cross(Z.cross(nrm)))
    with b.at(F):
        b.rbox(-0.115, 0.115, -0.033, 0.033, -0.024, 0.0, s.c_bezel, b=0.01)
        b.poly([(-0.103, -0.024, 0.0006), (0.103, -0.024, 0.0006), (0.103, 0.024, 0.0006), (-0.103, 0.024, 0.0006)], hexc('#9db4c6'), Z, plain=True)
        b.poly([(-0.06, -0.024, 0.001), (-0.02, -0.024, 0.001), (0.04, 0.024, 0.001), (0.0, 0.024, 0.001)], hexc('#c4d5e2'), Z, plain=True)
    if hang == 'tree':
        # a little pine-tree air freshener on a thread
        p = c + Vector((0.0, -0.005, -0.035))
        b.tube([p, p + Vector((0.004, 0, -0.07))], 0.0015, hexc('#d8d2c0'), n=3)
        t = p + Vector((0.004, 0, -0.07))
        tree = [(0, 0), (0.028, -0.03), (0.012, -0.03), (0.036, -0.062), (0.016, -0.062), (0.042, -0.096), (0.008, -0.096), (0.008, -0.112),
                (-0.008, -0.112), (-0.008, -0.096), (-0.042, -0.096), (-0.016, -0.062), (-0.036, -0.062), (-0.012, -0.03), (-0.028, -0.03)]
        Ft = frame(t, Vector((0.94, 0.34, 0.0)), Z)
        with b.at(Ft):
            b.extrude(tree, (0, 0, 0), X, Y, -0.002, 0.002, hexc('#2f7d4b'))
            b.disc((0, -0.045, 0.0022), Z, 0.007, hexc('#d6402f'), n=6, plain=True)
            b.disc((0, -0.045, -0.0022), (0, 0, -1), 0.007, hexc('#d6402f'), n=6, plain=True)
    elif hang == 'bauble':
        p = c + Vector((0.0, -0.005, -0.035))
        b.tube([p, p + Vector((0.003, 0, -0.06))], 0.0015, hexc('#d8d2c0'), n=3)
        q = p + Vector((0.003, 0, -0.06))
        b.cyl(q, q + Vector((0, 0, -0.012)), 0.008, hexc('#d9b45a'), n=6)
        b.ball(q + Vector((0, 0, -0.036)), 0.026, hexc('#c8372d'))
    s['_mirror'] = tuple(c)


# ====================================================================================== bits and pieces
def thermos(b, x, y, z, body=None, cap=None):
    body = body or hexc('#2f6b4a')
    cap = cap or hexc('#c9ccd0')
    b.cyl((x, y, z), (x, y, z + 0.19), 0.04, body, n=10)
    b.cyl((x, y, z + 0.085), (x, y, z + 0.1), 0.0415, hexc('#d9cfb4'), n=10)
    b.cyl((x, y, z + 0.19), (x, y, z + 0.2), 0.034, hexc('#3a3a3e'), n=10)
    b.cyl((x, y, z + 0.2), (x, y, z + 0.255), 0.042, cap, r1=0.036, n=10)


def blanket(b, x0, x1, y0, y1, z, h=0.07):
    """A folded plaid blanket."""
    red = hexc('#b5352b')
    b.rbox(x0, x1, y0, y1, z, z + h, red, b=0.02, seg=2)
    b.rbox(x0 + 0.01, x1 - 0.008, y0 + 0.012, y1 - 0.01, z + h - 0.006, z + h + 0.03, mix(red, (0, 0, 0), 0.08), b=0.016, seg=2)
    top = z + h + 0.0305
    for k in (0.3, 0.7):
        xx = x0 + (x1 - x0) * k
        b.poly([(xx - 0.012, y0 + 0.02, top), (xx + 0.012, y0 + 0.02, top), (xx + 0.012, y1 - 0.02, top), (xx - 0.012, y1 - 0.02, top)], hexc('#e8dfc6'), Z, plain=True)
    for k in (0.35, 0.72):
        yy = y0 + (y1 - y0) * k
        b.poly([(x0 + 0.02, yy - 0.01, top + 0.0004), (x1 - 0.02, yy - 0.01, top + 0.0004), (x1 - 0.02, yy + 0.01, top + 0.0004), (x0 + 0.02, yy + 0.01, top + 0.0004)], hexc('#2f6b4a'), Z, plain=True)


def present(b, x, y, z, sx=0.22, sy=0.16, sz=0.12, paper=None, ribbon=None, turn=0.0):
    """A wrapped parcel with a ribbon."""
    paper = paper or hexc('#b5352b')
    ribbon = ribbon or hexc('#e8dfc6')
    with b.at(tr(x, y, z) @ rot_z(turn)):
        b.rbox(-sx / 2, sx / 2, -sy / 2, sy / 2, 0, sz, paper, b=0.006)
        b.rbox(-0.014, 0.014, -sy / 2 - 0.002, sy / 2 + 0.002, -0.001, sz + 0.002, ribbon, b=0.001)
        b.rbox(-sx / 2 - 0.002, sx / 2 + 0.002, -0.014, 0.014, -0.001, sz + 0.002, ribbon, b=0.001)
        b.ball((0.018, 0, sz + 0.014), 0.02, ribbon, scale=(1.2, 0.6, 0.7))
        b.ball((-0.018, 0, sz + 0.014), 0.02, ribbon, scale=(1.2, 0.6, 0.7))


def cup(b, x, y, z, col=None, lid=None):
    col = col or hexc('#c8372d')
    lid = lid or hexc('#f2efe6')
    b.cyl((x, y, z), (x, y, z + 0.1), 0.03, col, r1=0.037, n=8)
    b.cyl((x, y, z + 0.1), (x, y, z + 0.112), 0.039, lid, r1=0.034, n=8)


def gear_lever(b, s, x, y, z, h=0.22, lean=(0.0, -0.05), boot=0.05, knob=None, bend=False):
    """A floor gear lever with a leather boot and a knob."""
    knob = knob or s.c_knob
    top = Vector((x + lean[0], y + lean[1], z + h))
    b.cyl((x, y, z), (x + lean[0] * 0.3, y + lean[1] * 0.3, z + boot * 1.3), boot, mix(s.c_dark, (0, 0, 0), 0.25), r1=0.014, n=4)
    if bend:
        mid = Vector((x, y + 0.02, z + h * 0.55))
        b.tube([(x, y, z + boot), mid, top], 0.007, s.c_metal, n=5)
    else:
        b.tube([(x, y, z + boot * 0.8), top], 0.007, s.c_metal, n=5)
    b.ball(top + Vector((0, 0, 0.012)), 0.022, knob)
