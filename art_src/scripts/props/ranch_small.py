# The home yard's small pieces, broken and mended: well with winch and bucket, Grandpa's saw bench with a log,
# mailbox fallen and standing, gate arch leaning and straight with its sign, bramble clumps / bed,
# toolbox chest, coffee tin, bedroll (rolled and laid out). Blender 5.2:
#   blender -b -P art_src/scripts/props/ranch_small.py -- [--pics] [names...]
# Out: assets/models/full/art/<name>.glb, origin on the ground at the middle, front = +Z in Godot.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import proplib as P
from mathutils import Vector

OLD = ("old_wood", "old_wood2", "old_wood3")


# ---------------------------------------------------------------- well
def well(name, broken):
    m = P.Model(name)
    Ro, Ri, H = 0.78, 0.55, 0.78
    # fieldstone ring: courses of stones around
    zz, k = 0.0, 0
    while zz < H - 0.01:
        h = 0.2 if k % 2 == 0 else 0.18
        n = 11
        off = 0.5 * (k % 2)
        for i in range(n):
            a0 = 2 * math.pi * (i + off) / n
            a1 = 2 * math.pi * (i + off + 0.92) / n
            r0, r1 = Ri, Ro + m.rnd.uniform(-0.03, 0.03)
            pts = []
            for (a, r) in ((a0, r1), (a1, r1), (a1, r0), (a0, r0)):
                pts.append((math.cos(a) * r, math.sin(a) * r, zz + h))
            m.slab(pts, h - 0.01, ("stone", "stone2", "stone3")[(i + k) % 3], jitter=0.012)
        zz += h
        k += 1
    # the dark water down inside, and a cap stone ring
    m.cyl(Ri, Ri, 0.02, (0, 0, 0.1), "hole", seg=11)
    m.cyl(Ri * 0.98, Ri * 0.98, 0.01, (0, 0, 0.12), "water_dark", seg=11)
    # two posts, roof and the winch
    for x in (-0.86, 0.86):
        m.box((0.14, 0.14, 2.05), (x, 0.0, 1.02), "old_wood", jitter=0.006, top_m="old_dark")
        m.box((0.3, 0.3, 0.12), (x, 0.0, H + 0.06), "stone3")
    m.board((-1.05, 0, 2.06), (1.05, 0, 2.06), 0.16, 0.12, "old_wood2")
    for side in (-1, 1):
        q = [(-1.15, side * 0.72, 2.0), (1.15, side * 0.72, 2.0), (1.15, 0.0, 2.55), (-1.15, 0.0, 2.55)]
        if side > 0:
            q = [q[1], q[0], q[3], q[2]]
        if broken and side < 0:
            q2 = [(-1.15, -0.72, 2.0), (0.1, -0.72, 2.0), (0.1, 0.0, 2.55), (-1.15, 0.0, 2.55)]
            m.slab(q2, 0.04, "shingle", side_m="old_dark", bot_m="old_wood2", jitter=0.01)
            m.board((0.2, -0.65, 2.08), (1.1, -0.3, 2.35), 0.25, 0.03, "shingle2", up=(0, -0.6, 1), brk=(0.1, 0.0))
        else:
            m.slab(q, 0.04, "shingle" if side < 0 else "shingle2", side_m="old_dark", bot_m="old_wood2", jitter=0.008)
    for x in (-1.15, 1.15):
        m.prism([(-0.72, 0.0), (0.72, 0.0), (0.0, 0.55)], 0.04, (x, 0, 2.0), "old_wood3", rot=(0, 0, 90))
    m.board((-1.2, 0, 2.6), (1.2, 0, 2.6), 0.12, 0.06, "old_dark")
    # winch: axle log with rope turns, crank on +X
    m.part("winch", origin=(0.0, 0.0, 1.55))
    m.log((-0.82, 0, 1.55), (0.82, 0, 1.55), 0.09, "old_wood2", "log_end", seg=8)
    if broken:
        m.parts[-1].f = []
        m.log((-0.82, 0, 1.55), (-0.1, 0, 1.53), 0.09, "old_wood2", "log_end", seg=8)
        m.log((0.05, 0.0, 1.5), (0.8, 0.12, 1.25), 0.09, "old_wood2", "log_end", seg=8)
        for k in range(3):
            m.ring(0.1, 0.018, (-0.5 + k * 0.08, 0, 1.55), "rope", seg=8, tseg=4, rot=(0, 0, 90))
    else:
        for k in range(6):
            m.ring(0.1, 0.018, (-0.25 + k * 0.07, 0, 1.55), "rope", seg=8, tseg=4, rot=(0, 0, 90))
        m.board((0.93, 0, 1.55), (0.93, 0, 1.25), 0.05, 0.05, "iron", up=(1, 0, 0))
        m.board((0.93, 0, 1.25), (1.12, 0, 1.25), 0.04, 0.04, "iron")
        m.cyl(0.025, 0.025, 0.16, (1.12, 0, 1.25), "old_dark", rot=(0, 90, 0), seg=6)
        m.cyl(0.03, 0.03, 0.12, (0.84, 0, 1.55), "iron", rot=(0, 90, 0), seg=6)
    m.part("body")
    # bucket: hangs over the shaft on its rope (working) or stands on the rim (broken)
    bpos = (0.18, 0.0, 0.86) if not broken else (0.55, -0.4, H)
    m.part("bucket", origin=bpos)
    with m.at(bpos):
        m.cyl(0.13, 0.16, 0.28, (0, 0, 0), "old_wood2", seg=10, cap_m="water")
        for z in (0.05, 0.22):
            m.cyl(0.165 if z > 0.1 else 0.14, 0.168 if z > 0.1 else 0.145, 0.03, (0, 0, z), "iron", seg=10)
        m.ring(0.16, 0.01, (0, 0, 0.28), "iron", seg=10, tseg=4, arc=180)
    m.part("body")
    if not broken:
        m.part("rope", origin=(0.18, 0, 1.47))
        m.cyl(0.012, 0.012, 1.47 - (bpos[2] + 0.44), (0.18, 0, bpos[2] + 0.44), "rope", seg=5)
        m.part("body")
    else:
        m.ring(0.12, 0.015, (0.55, -0.4, H + 0.31), "rope", seg=8, tseg=4, rot=(90, 0, 0))
    m.col((1.6, 1.6, H), (0, 0, H * 0.5))
    m.anchor("well_use", (0.0, -1.2, 0.0))
    m.save()
    return m


# ---------------------------------------------------------------- saw bench
def saw_bench(name, with_log=True):
    m = P.Model(name)
    L = 1.9
    # two X-trestles (sawbucks) joined by a stretcher and a top rail
    for x in (-0.65, 0.65):
        for s in (-1, 1):
            m.board((x + 0.04 * s, -0.38, 0.0), (x + 0.04 * s, 0.38, 1.05), 0.1, 0.1, OLD[0 if s > 0 else 2], up=(1, 0, 0), jitter=0.004, end_m="log_end")
            m.board((x - 0.04 * s, 0.38, 0.0), (x - 0.04 * s, -0.38, 1.05), 0.1, 0.1, OLD[1], up=(1, 0, 0), jitter=0.004, end_m="log_end")
        m.box((0.1, 0.06, 0.06), (x, 0.0, 0.52), "iron")
    m.board((-L * 0.5, 0, 0.35), (L * 0.5, 0, 0.35), 0.12, 0.1, "old_wood2", jitter=0.004, end_m="log_end")
    m.board((-0.75, -0.3, 0.18), (0.75, 0.3, 0.5), 0.07, 0.07, "old_wood3", up=(0, 0, 1))
    # a holding dog (iron staple) and the cut marks
    m.box((0.06, 0.32, 0.03), (0.0, 0.0, 0.83), "iron")
    for x in (-0.25, 0.3):
        m.box((0.02, 0.3, 0.02), (x, 0.0, 0.79), "hole")
    if with_log:
        m.part("log", origin=(0.0, 0.0, 0.88))
        m.log((-0.8, 0.0, 0.88), (0.8, 0.0, 0.88), 0.15, "log", "log_end", seg=9, r2=0.14, jitter=0.004)
        for (x, a) in ((-0.4, 20), (0.25, 160)):
            m.box((0.08, 0.04, 0.03), (x, math.cos(math.radians(a)) * 0.15, 0.88 + math.sin(math.radians(a)) * 0.15), "log2", rot=(a, 0, 0))
        m.part("body")
    # the two-man frame saw resting across, handles at both ends
    m.part("saw", origin=(0.08, 0.0, 1.05))
    with m.at((0.08, 0.0, 1.05), (0, 0, 90)):
        m.box((1.3, 0.008, 0.07), (0, 0, 0), "steel")
        for k in range(12):
            m.prism([(-0.025, 0.0), (0.025, 0.0), (0.0, -0.025)], 0.008, (-0.6 + k * 0.11, 0, -0.035), "steel2" if False else "steel")
        for x in (-0.68, 0.68):
            m.box((0.05, 0.05, 0.42), (x, 0, 0.18), "old_wood")
            m.cyl(0.025, 0.025, 0.22, (x, 0, -0.18), "old_dark", seg=6)
        m.box((1.36, 0.04, 0.04), (0, 0, 0.27), "old_wood2")
        m.board((-0.64, 0, 0.39), (0.64, 0, 0.39), 0.015, 0.015, "twine")
    m.part("body")
    m.mound((1.2, 0.8, 0.07), (0.1, 0.05, 0.0), "sack", seed=4, seg=8)
    m.col((L, 0.8, 0.9), (0, 0, 0.45))
    m.anchor("saw_use", (0.0, -0.9, 0.0))
    m.anchor("saw_use_2", (0.0, 0.9, 0.0))
    m.anchor("plank_out", (1.6, 0.0, 0.0))
    m.save()
    return m


# ---------------------------------------------------------------- mailbox
def mailbox_parts(m, door_open=False):
    """Box and flag on the arm, built standing at the top of a post at the origin."""
    with m.at((0.0, 0.02, 1.08)):
        m.box((0.16, 0.5, 0.05), (0, 0, 0.0), "old_wood2")
        L, w, h = 0.48, 0.2, 0.14
        m.box((w, L, h), (0, 0, 0.025 + h * 0.5), "paint_green", jitter=0.002)
        prof = [(math.cos(math.radians(a)) * w * 0.5, 0.025 + h + math.sin(math.radians(a)) * w * 0.5) for a in range(0, 181, 30)]
        m.prism([(w * 0.5, 0.025 + h)] + prof[1:-1] + [(-w * 0.5, 0.025 + h)], L, (0, 0, 0), "paint_green", rot=(0, 0, 90), side_m="paint_green")
        # front door (at -Y = front of the model)
        if door_open:
            with m.at((0, -L * 0.5, 0.03), (-95, 0, 0)):
                m.box((w + 0.01, 0.015, h + 0.08), (0, 0, (h + 0.08) * 0.5), "iron2")
        else:
            m.box((w + 0.01, 0.015, h + 0.09), (0, -L * 0.5 - 0.008, 0.025 + (h + 0.09) * 0.5), "iron2")
            m.box((0.03, 0.03, 0.03), (0, -L * 0.5 - 0.03, 0.025 + h * 0.8), "iron")
        # red flag on the side
        m.box((0.015, 0.03, 0.22), (w * 0.5 + 0.015, 0.1, 0.12), "red")
        m.box((0.015, 0.12, 0.08), (w * 0.5 + 0.015, 0.05, 0.22), "red")


def mailbox(name, fallen):
    m = P.Model(name)
    if not fallen:
        m.box((0.11, 0.11, 1.1), (0, 0, 0.55), "old_wood", jitter=0.004, top_m="old_dark")
        m.board((0, 0.08, 0.75), (0, 0.0, 1.03), 0.05, 0.05, "old_wood2", up=(1, 0, 0))
        mailbox_parts(m)
        m.mound((0.5, 0.5, 0.1), (0, 0, 0), "snow", seed=3, seg=7)
        m.col((0.25, 0.5, 1.3), (0, 0, 0.65))
    else:
        # snapped post: stump in the snow, the rest lying with the box, door open
        m.box((0.11, 0.11, 0.24), (0, 0, 0.12), "old_wood", top_m="log_end")
        with m.at((0.05, -0.15, 0.06), (82, 0, 18)):
            m.box((0.11, 0.11, 0.86), (0, 0, 0.43), "old_wood", jitter=0.004, end_m=None, top_m="old_dark")
            with m.at((0, 0, -0.22)):
                mailbox_parts(m, door_open=True)
        m.mound((0.9, 0.7, 0.12), (0.1, -0.5, 0), "snow", seed=5, seg=8)
        m.col((0.4, 1.2, 0.3), (0.1, -0.6, 0.15))
    m.anchor("mailbox_use", (0.0, -0.8, 0.0))
    m.save()
    return m


# ---------------------------------------------------------------- gate arch
FONT = None


def text_mesh(m, text, size, at, mat, depth=0.02, rot=(90, 0, 0)):
    """Letters as low-poly geometry from the game's own OFL font (Fredoka), extruded a little."""
    global FONT
    if FONT is None:
        d = os.path.join(P.ROOT, "assets", "fonts", "fredoka")
        ttf = [f for f in sorted(os.listdir(d)) if f.lower().endswith((".ttf", ".otf"))]
        FONT = bpy.data.fonts.load(os.path.join(d, ttf[0]))
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = text
    cu.font = FONT
    cu.size = size
    cu.extrude = depth * 0.5
    cu.resolution_u = 1
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    ob = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    verts = [Vector(v.co) for v in me.vertices]
    faces = [tuple(p.vertices) for p in me.polygons]
    ob.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(ob)
    R = P.deg(rot)
    with m.at(at):
        m.poly([R @ v for v in verts], mat, faces=faces)


def gate_arch(name, leaning):
    m = P.Model(name)
    span = 3.2
    lean = 7.0 if leaning else 0.0
    # posts: big logs set in stone collars
    for s in (-1, 1):
        m.rock((0.75, 0.7, 0.3), (s * span, 0, 0), "stone2", seed=10 + s)
        tilt = (-lean if s < 0 else -lean * 0.4)
        with m.at((s * span, 0, 0), (0, tilt, 0)):
            m.log((0, 0, 0.0), (0, 0, 4.9), 0.17, "log", "log_end", seg=8, r2=0.15, jitter=0.006)
    # cross log (rests lower on the left when leaning), braces in the corners
    zl = 4.45 - (0.55 if leaning else 0.0)
    zr = 4.45 - (0.12 if leaning else 0.0)
    xl = -span - math.sin(math.radians(lean)) * 4.45 * 0.9
    xr = span - math.sin(math.radians(lean * 0.4)) * 4.45
    m.log((xl - 0.5, 0.0, zl), (xr + 0.5, 0.0, zr), 0.16, "log2", "log_end", seg=8, jitter=0.006)
    if not leaning:
        m.log((-span - 0.4, 0.0, 4.82), (span + 0.4, 0.0, 4.82), 0.12, "log", "log_end", seg=7)
        for s in (-1, 1):
            m.board((s * (span - 0.1), -0.02, 3.55), (s * (span - 0.9), -0.02, 4.32), 0.16, 0.06, "new_wood", up=(0, -1, 0), end_m="new_end")
            m.board((s * (span - 0.1), 0.02, 3.55), (s * (span - 0.9), 0.02, 4.32), 0.16, 0.06, "new_wood2", up=(0, 1, 0), end_m="new_end")
    else:
        m.board((span - 0.1, -0.02, 3.55), (span - 0.9, -0.02, 4.25), 0.16, 0.06, "old_wood", up=(0, -1, 0))
        m.board((-span + 0.1, -0.3, 0.05), (-span + 1.0, -0.6, 0.12), 0.16, 0.06, "old_wood2", up=(0, 0, 1), brk=(0, 0.1))
    # the sign: hangs on two chains; when leaning only the right chain holds and it swings down
    bw, bh = 3.6, 0.9
    def chain(a, b):
        a, b = Vector(a), Vector(b)
        n = max(2, int((b - a).length / 0.09))
        for k in range(n):
            p = a + (b - a) * ((k + 0.5) / n)
            m.ring(0.035, 0.009, p, "iron", seg=6, tseg=3, rot=(0, 0, 90 * (k % 2)))
    def board(at, rot):
        with m.at(at, rot):
            m.box((bw, 0.07, bh), (0, 0, 0), "old_dark", jitter=0.004)
            for z in (-bh * 0.5 + 0.05, bh * 0.5 - 0.05):
                m.box((bw + 0.06, 0.09, 0.07), (0, 0, z), "old_wood2")
            for x in (-bw * 0.5 + 0.04, bw * 0.5 - 0.04):
                m.box((0.07, 0.09, bh), (x, 0, 0), "old_wood2")
            text_mesh(m, "BIG HEAD RANCH", 0.46, (0, -0.045, -0.03), "trim", depth=0.02)
            for x in (-bw * 0.5 + 0.2, bw * 0.5 - 0.2):
                m.ring(0.04, 0.01, (x, 0, bh * 0.5 + 0.04), "iron", seg=6, tseg=3)
    if leaning:
        # hanging from the right ring only: pivot at the top-right corner, board swung down ~38 degrees
        hx, hz = 1.6, zr - 0.62
        chain((hx, 0, zr - 0.12), (hx, 0, hz + 0.05))
        ang = -38.0
        c = Vector((hx, 0, hz)) - P.deg((0, ang, 0)).to_3x3() @ Vector((bw * 0.5 - 0.2, 0, bh * 0.5 + 0.04))
        board(c, (0, ang, 0))
        chain((-1.3, 0, zl - 0.1), (-1.25, 0, zl - 0.55))
    else:
        for x in (-1.3, 1.3):
            chain((x * 1.6 / 1.3, 0, zl - 0.12), (x * 1.6 / 1.3, 0, zl - 0.55))
        board((0, 0, zl - 0.55 - bh * 0.5 - 0.04), (0, 0, 0))
        # the star board under the sign (the ranch rating is shown on it by the game)
        with m.at((0, 0, zl - 0.55 - bh - 0.32)):
            for x in (-0.6, 0.6):
                chain((x, 0, 0.3), (x, 0, 0.13))
            m.box((1.5, 0.05, 0.24), (0, 0, 0), "old_wood2")
            m.anchor("star_board", (0, -0.03, 0))
    for s in (-1, 1):
        m.col((0.4, 0.4, 4.6), (s * span, 0, 2.3))
    m.anchor("gate_middle", (0, 0, 0))
    m.save()
    return m


# ---------------------------------------------------------------- brambles
def bramble(name, seeds, area=2.5, count=None):
    """A bramble thicket: thorny canes arching up and back down into the ground (a dome tangle), clusters of
    dead and a few green leaves on it, dried berries, a cap of snow. seeds: one clump per seed (several = a
    whole bed, laid out 3 x 2 at the plot step 2.7 m)."""
    m = P.Model(name)
    for ci, seed in enumerate(seeds):
        if len(seeds) > 1:
            cx, cy = (ci % 3 - 1) * 2.7, (ci // 3 - 0.5) * 2.7
        else:
            cx, cy = 0.0, 0.0
        r = __import__("random").Random(seed)
        m.mound((area * 0.85, area * 0.8, 0.2), (cx, cy, 0), "earth", seed=seed, seg=8, rings=2)
        # the thicket's body: overlapping leafy lumps in dead-leaf brown, cane purple and a little green
        lumps = []
        for k in range(5):
            a = 2 * math.pi * k / 5 + r.uniform(-0.4, 0.4)
            rr = 0.0 if k == 0 else r.uniform(0.35, 0.6)
            c = Vector((cx + math.cos(a) * rr, cy + math.sin(a) * rr, 0.04))
            sz = (r.uniform(0.9, 1.3), r.uniform(0.8, 1.2), r.uniform(0.45, 0.7) if k else 0.8)
            m.mound(sz, c, ("leaf_dead", "bramble", "leaf_dead2", "bramble2", "leaf_dead")[k], seed=seed + 3 + k, seg=10, rings=3, rough=0.22)
            lumps.append((c, sz))
        H = 0.8
        # canes looping up over the top and back down into the bush (never out to the ground: no 'legs')
        n = count or 8
        for k in range(n):
            a = r.uniform(0, 2 * math.pi)
            p0 = Vector((cx + math.cos(a) * r.uniform(0.3, 0.6), cy + math.sin(a) * r.uniform(0.3, 0.6), 0.35))
            a2 = a + math.pi + r.uniform(-0.9, 0.9)
            p1 = Vector((cx + math.cos(a2) * r.uniform(0.2, 0.55), cy + math.sin(a2) * r.uniform(0.2, 0.55), 0.4))
            hgt = r.uniform(0.75, 1.1)
            pts = []
            for t in range(5):
                f = t / 4
                p = p0.lerp(p1, f)
                p.z = p0.z * (1 - f) + p1.z * f + (hgt - 0.35) * math.sin(f * math.pi)
                pts.append(p)
            for t in range(4):
                m.log(pts[t], pts[t + 1], 0.03, ("bramble", "bramble2")[k % 2], seg=3, rot0=r.uniform(0, 1))
            for t in (1, 2, 3):
                m.cyl(0.018, 0.0, 0.08, pts[t], "bramble2", seg=3, rot=(r.uniform(-80, 80), r.uniform(-80, 80), 0))
        # bare cane tips poking up
        for k in range(6):
            a = r.uniform(0, 2 * math.pi)
            p = Vector((cx + math.cos(a) * r.uniform(0.2, 0.7), cy + math.sin(a) * r.uniform(0.2, 0.6), 0.4))
            m.log(p, p + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, r.uniform(0.35, 0.55))), 0.022, "bramble2", seg=3, r2=0.008)
        # loose leaves on top
        for k in range(14):
            c, sz = lumps[k % len(lumps)]
            a = r.uniform(0, 2 * math.pi)
            q = c + Vector((math.cos(a) * sz[0] * 0.25, math.sin(a) * sz[1] * 0.25, sz[2] * 0.85))
            m.box((r.uniform(0.16, 0.24), r.uniform(0.1, 0.16), 0.04), q,
                  ("leaf_dead", "leaf_green", "leaf_dead")[k % 3], rot=(r.uniform(-30, 30), r.uniform(-30, 30), r.uniform(0, 180)))
        for k in range(5):
            c, sz = lumps[(k + 1) % len(lumps)]
            m.box((0.06, 0.06, 0.06), c + Vector((0.1, -0.15, sz[2] * 0.8)), "berry", rot=(30, 20, k * 40))
        m.mound((area * 0.36, area * 0.3, 0.14), (cx - 0.1, cy + 0.05, H * 0.85), "snow", seed=seed + 7, seg=7, rings=2)
    m.save()
    return m


# ---------------------------------------------------------------- toolbox chest, coffee tin, bedroll
def toolbox_chest(name):
    m = P.Model(name)
    L, D, H = 0.92, 0.5, 0.42
    for k in range(3):
        m.box((L, D, H / 3 - 0.005), (0, 0, (k + 0.5) * H / 3), OLD[k], jitter=0.002)
    m.box((L - 0.04, D - 0.04, 0.02), (0, 0, H - 0.005), "hole")
    for x in (-L * 0.5, L * 0.5):
        for y in (-D * 0.5, D * 0.5):
            m.box((0.07, 0.07, H + 0.01), (x * 0.985, y * 0.97, H * 0.5), "iron")
    for x in (-L * 0.5 - 0.02, L * 0.5 + 0.02):
        m.box((0.03, 0.12, 0.06), (x, 0, H * 0.62), "old_dark")
        m.ring(0.07, 0.014, (x * 1.02, 0, H * 0.56), "rope", seg=8, tseg=4, rot=(0, 0, 90), arc=180)
    m.box((0.12, 0.03, 0.1), (0, -D * 0.5 - 0.01, H - 0.06), "iron2")
    m.part("lid", origin=(0, D * 0.5, H))
    m.box((L + 0.03, D + 0.03, 0.07), (0, 0, H + 0.035), "old_wood2", jitter=0.002, top_m="old_wood")
    for x in (-L * 0.32, L * 0.32):
        m.box((0.06, D + 0.04, 0.075), (x, 0, H + 0.04), "iron")
    m.box((0.08, 0.03, 0.13), (0, -D * 0.5 - 0.02, H - 0.0), "iron2")
    m.part("body")
    m.anchor("open_spot", (0, -0.7, 0))
    m.save()
    return m


def coffee_tin(name):
    m = P.Model(name)
    r, h = 0.065, 0.15
    m.cyl(r, r, 0.02, (0, 0, 0), "steel", seg=12)
    m.cyl(r, r, h - 0.04, (0, 0, 0.02), "paint_red", seg=12)
    m.cyl(r * 1.005, r * 1.005, 0.05, (0, 0, 0.06), "paper_light", seg=12)
    m.cyl(r * 1.03, r * 1.03, 0.025, (0, 0, h - 0.025), "iron2", seg=12, cap_m="steel")
    # a little coffee-bean mark on the band (front)
    m.rock((0.022, 0.012, 0.03), (0, -r - 0.004, 0.072), "log2", seed=2, flat=0.0)
    m.box((0.002, 0.004, 0.02), (0, -r - 0.012, 0.085), "ink")
    m.save()
    return m


def bedroll(name, laid_out):
    m = P.Model(name)
    if not laid_out:
        L, r = 0.66, 0.13
        m.log((-L * 0.5, 0, r), (L * 0.5, 0, r), r, "wool_red", "wool_cream", seg=10)
        # the spiral seen at the ends: two darker rings
        for x in (-L * 0.5 - 0.002, L * 0.5 + 0.002):
            m.ring(r * 0.55, 0.012, (x, 0, r), "wool_red", seg=10, tseg=3, rot=(0, 0, 90))
        for x in (-0.18, 0.18):
            m.ring(r + 0.008, 0.012, (x, 0, r), "old_dark", seg=10, tseg=4, rot=(0, 0, 90))
            m.box((0.04, 0.05, 0.03), (x, -r - 0.01, r), "brass")
        m.ring(0.16, 0.01, (0, 0, r * 2), "old_dark", seg=10, tseg=3, rot=(0, 0, 0), arc=180)
    else:
        W, L = 0.78, 1.95
        m.box((W, L, 0.06), (0, 0, 0.03), "canvas", jitter=0.004)
        m.box((W - 0.06, L - 0.55, 0.06), (0, 0.2, 0.08), "wool_red", jitter=0.005)
        m.box((W - 0.04, 0.45, 0.07), (0, -0.25 + 0.0, 0.09), "wool_cream", jitter=0.004)
        m.log((-0.32, -L * 0.5 + 0.18, 0.12), (0.32, -L * 0.5 + 0.18, 0.12), 0.11, "wool_cream", "wool_red", seg=8)
        for y in (0.3, 0.7):
            m.box((W - 0.05, 0.02, 0.005), (0, y, 0.112), "wool_green")
    m.save()
    return m


ALL = ["well", "well_broken", "saw_bench", "mailbox_standing", "mailbox_fallen", "gate_arch_leaning",
       "gate_arch_straight", "bramble_clump", "bramble_clump_b", "bramble_bed", "toolbox_chest",
       "coffee_tin", "bedroll", "bedroll_open"]


def build(nm):
    return {
        "well": lambda: well(nm, False), "well_broken": lambda: well(nm, True), "saw_bench": lambda: saw_bench(nm),
        "mailbox_standing": lambda: mailbox(nm, False), "mailbox_fallen": lambda: mailbox(nm, True),
        "gate_arch_leaning": lambda: gate_arch(nm, True), "gate_arch_straight": lambda: gate_arch(nm, False),
        "bramble_clump": lambda: bramble(nm, [11]), "bramble_clump_b": lambda: bramble(nm, [23]),
        "bramble_bed": lambda: bramble(nm, [11, 23, 31, 47, 53, 67]), "toolbox_chest": lambda: toolbox_chest(nm),
        "coffee_tin": lambda: coffee_tin(nm), "bedroll": lambda: bedroll(nm, False), "bedroll_open": lambda: bedroll(nm, True),
    }[nm]()


if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or ALL
    for nm in want:
        build(nm)
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for nm in want:
            P.pics(nm, cam)
        if "well" in want and "well_broken" in want:
            P.lineup(["well_broken", "well"], cam, "well_states", ((0, 0, 1.3), 1.8))
        if "mailbox_fallen" in want:
            P.lineup(["mailbox_fallen", "mailbox_standing"], cam, "mailbox_states", ((0, -0.3, 0.6), 0.95))
        if "gate_arch_leaning" in want:
            P.lineup(["gate_arch_leaning", "gate_arch_straight"], cam, "gate_arch_states", ((0, 0, 2.5), 4.4), views=(("front", (0.15, -1.0, 0.15)),))
