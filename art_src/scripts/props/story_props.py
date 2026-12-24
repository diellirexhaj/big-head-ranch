# Story props: the tin box under stall three and what is in it (photo, brass key, ledger), the flight chart,
# a plane-part crate, the three Star parts (bell, clockwork, lens in its padded crate) and the Winter Star
# itself as a bare iron frame and lit. Blender 5.2:
#   blender -b -P art_src/scripts/props/story_props.py -- [--pics] [names...]
# Out: assets/models/full/art/story_<name>.glb - origin on the ground at the middle, front = +Z in Godot.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
P.NO_COLLIDERS = True        # carried / towed: the game gives these their own physics
from mathutils import Vector


def star_pts(R, r, n=5, rot=90.0):
    pts = []
    for k in range(2 * n):
        a = math.radians(rot) + math.pi * k / n
        rr = R if k % 2 == 0 else r
        pts.append((math.cos(a) * rr, math.sin(a) * rr))
    return pts


def tin_box():
    m = P.Model("story_tin_box")
    w, d, h = 0.3, 0.22, 0.1
    m.box((w, d, h - 0.02), (0, 0, (h - 0.02) / 2), "paint_green", jitter=0.002)
    m.box((w + 0.004, d + 0.004, 0.02), (0, 0, 0.012), "brass")
    m.box((0.06, 0.03, 0.02), (0.08, -d / 2, 0.05), "rust", rot=(0, 0, 10))           # a dent with rust
    m.part("lid", origin=(0, d / 2, h - 0.02))
    m.box((w + 0.01, d + 0.01, 0.03), (0, 0, h - 0.005), "paint_red", jitter=0.002)
    pts = star_pts(0.065, 0.027)
    m.slab([(x, y, h + 0.012) for (x, y) in pts], 0.002, "brass")
    m.box((w - 0.02, 0.015, 0.006), (0, -d / 2 + 0.02, h + 0.012), "paint_cream")
    m.box((w - 0.02, 0.015, 0.006), (0, d / 2 - 0.02, h + 0.012), "paint_cream")
    m.part("body")
    m.save()


def photo():
    m = P.Model("story_photo")
    # an old photograph on stiff card, lying on the ground: two boys under a great star on a clock tower
    W, H = 0.16, 0.11
    m.box((W + 0.02, H + 0.02, 0.003), (0, 0, 0.0015), "paper_light")
    m.box((W, H, 0.001), (0, 0, 0.0035), "paper")
    z = 0.0045
    ink = "old_dark"
    m.box((0.026, 0.06, 0.001), (0.03, 0.005, z), ink)                      # clock tower
    m.slab([(0.017, 0.035, z), (0.043, 0.035, z), (0.03, 0.05, z)], 0.001, ink)
    m.cyl(0.007, 0.007, 0.001, (0.03, 0.02, z), "paper_light", seg=8)
    pts = star_pts(0.017, 0.007)
    m.slab([(x + 0.03, y + 0.068 - 0.02, z + 0.0002) for (x, y) in pts], 0.001, "paper_light")
    for x in (-0.045, -0.02):                                              # the two boys
        m.box((0.012, 0.03, 0.001), (x, -0.025, z), ink)
        m.cyl(0.006, 0.006, 0.001, (x, -0.004, z), ink, seg=6)
    m.box((W, 0.012, 0.0012), (0, -0.045, z), ink)
    m.save()


def brass_key():
    m = P.Model("story_brass_key")
    # an old bit key with a paper tag on a string; the tag reads H.S.
    m.ring(0.022, 0.006, (-0.055, 0, 0.008), "brass", seg=10, tseg=4, rot=(90, 0, 0))
    m.board((-0.035, 0, 0.008), (0.06, 0, 0.008), 0.009, 0.009, "brass")
    m.box((0.014, 0.012, 0.009), (0.05, 0.009, 0.008), "brass")
    m.box((0.01, 0.018, 0.009), (0.035, 0.012, 0.008), "brass")
    m.board((-0.075, 0, 0.004), (-0.11, 0.035, 0.002), 0.002, 0.002, "twine")
    with m.at((-0.13, 0.05, 0.0), (0, 0, 20)):
        m.box((0.05, 0.03, 0.002), (0, 0, 0.001), "paper_light")
        m.cyl(0.004, 0.004, 0.0025, (0.018, 0, 0.0), "brass", seg=6)
        for k, (x, w) in enumerate(((-0.012, 0.004), (-0.004, 0.002), (0.004, 0.004), (0.012, 0.002))):
            m.box((w, 0.012, 0.0006), (x, 0, 0.0023), "ink")
    m.save()


def ledger():
    m = P.Model("story_ledger")
    w, d, h = 0.32, 0.22, 0.055
    m.box((w, d, 0.008), (0, 0, 0.004), "walnut")                          # leather boards
    m.box((w, d, 0.008), (0, 0, h - 0.004), "walnut", top_m="walnut2")
    m.box((w - 0.012, d - 0.01, h - 0.016), (0.004, 0, h / 2), "paper_light")
    m.box((0.02, d + 0.004, h), (-w / 2 + 0.006, 0, h / 2), "walnut2")       # spine
    for y in (-0.06, 0.06):
        m.box((0.024, 0.012, h + 0.002), (-w / 2 + 0.006, y, h / 2), "brass")
    m.box((0.12, 0.06, 0.002), (0.02, 0, h + 0.001), "paper")               # label
    # torn stubs of the last pages, ragged at the fore-edge
    for k in range(4):
        m.box((0.03, d - 0.03, 0.002), (w / 2 - 0.01, 0, 0.012 + k * 0.006), "paper_light", rot=(0, 0, (k - 1.5) * 4), jitter=0.004)
    m.save()


def flight_chart():
    m = P.Model("story_flight_chart")
    # a folded aviation chart, half opened on the ground: panels at fold angles, land / water / forest patches,
    # the pencil line running north-east off the edge
    panels = 4
    pw, ph = 0.16, 0.42
    pts = []
    x = -pw * panels / 2
    for k in range(panels):
        a = math.radians(8 if k % 2 else -8)
        z0 = 0.0 if k % 2 == 0 else 0.022
        z1 = 0.022 if k % 2 == 0 else 0.0
        m.slab([(x, -ph / 2, z0 + 0.002), (x + pw, -ph / 2, z1 + 0.002), (x + pw, ph / 2, z1 + 0.002), (x, ph / 2, z0 + 0.002)], 0.002, "paper_light", side_m="paper")
        # map patches
        cx = x + pw / 2
        zc = (z0 + z1) / 2 + 0.0035
        m.box((pw * 0.6, 0.12, 0.001), (cx, -0.09 + 0.05 * (k % 2), zc), ("leaf_green", "fabric_blue", "leaf_green", "enamel_green")[k], rot=(0, -math.degrees(math.atan2(z1 - z0, pw)), 8 * k))
        m.box((pw * 0.4, 0.08, 0.001), (cx - 0.02, 0.1, zc), "fabric_mustard" if k % 2 else "leaf_green", rot=(0, -math.degrees(math.atan2(z1 - z0, pw)), -12))
        x += pw
    m.board((-0.26, -0.15, 0.016), (0.3, 0.19, 0.016), 0.006, 0.001, "ink", up=(0, 0, 1))
    m.board((0.3, 0.19, 0.016), (0.33, 0.24, 0.016), 0.006, 0.001, "ink", up=(0, 0, 1))
    m.cyl(0.004, 0.004, 0.17, (0.1, -0.2, 0.004), "fabric_mustard", rot=(90, 0, 30), seg=6)   # the pencil
    m.save()


def plane_part_crate():
    m = P.Model("story_plane_part_crate")
    w, d, h = 1.12, 0.82, 0.72
    import items_first
    items_first.crate_geo(m, w, d, h, slats=4, wood=("old_wood", "old_wood3", "old_wood2"), posts="old_dark", gaps=0.05)
    # inside: a wing strut and an engine cylinder in straw; stencil plate THISTLE on the front
    m.box((w - 0.06, d - 0.06, 0.32), (0, 0, 0.2), "straw2")
    m.board((-0.45, -0.1, 0.45), (0.5, 0.15, 0.66), 0.08, 0.04, "galv", up=(0, 0, 1))
    m.cyl(0.13, 0.13, 0.28, (0.15, -0.15, 0.3), "steel2", seg=10)
    for k in range(5):
        m.cyl(0.155, 0.155, 0.02, (0.15, -0.15, 0.32 + k * 0.05), "steel", seg=10)
    m.box((0.5, 0.02, 0.14), (0, -d / 2 - 0.012, h * 0.62), "paper_light")
    try:
        import ranch_small
        ranch_small.text_mesh(m, "THISTLE", 0.09, (0, -d / 2 - 0.024, h * 0.615), "paint_red", depth=0.004)
    except Exception as e:
        print("[prop] no letters:", e)
    for s in (-1, 1):
        m.box((0.04, 0.2, 0.05), (s * (w / 2 + 0.02), 0, h - 0.15), "rope")
    m.col((w, d, h), (0, 0, h / 2))
    m.save()


def bell():
    m = P.Model("story_bell")
    # a bronze bell with patina, hanging from a wooden headstock with iron straps; standing on its rim
    prof = [(0.0, 0.0), (0.38, 0.0), (0.4, 0.04), (0.36, 0.12), (0.3, 0.26), (0.27, 0.42), (0.25, 0.58), (0.2, 0.66), (0.0, 0.68)]
    rings = []
    seg = 14
    for (r, z) in prof[1:-1]:
        rings.append([(math.cos(2 * math.pi * k / seg) * r, math.sin(2 * math.pi * k / seg) * r, z) for k in range(seg)])
    m.loft(rings, "brass", cap_m="hole", cap_m2="brass", mats=lambda j, k: "enamel_green" if (j == 3 and k % 5 == 1) else ("copper" if j == 0 else "brass"))
    m.cyl(0.2, 0.0, 0.03, (0, 0, 0.66), "brass", seg=seg)
    for z in (0.12, 0.5):
        r = 0.36 if z < 0.2 else 0.258
        m.ring(r + 0.005, 0.008, (0, 0, z), "copper", seg=seg, tseg=3, rot=(90, 0, 0))
    # headstock and straps
    m.box((0.78, 0.18, 0.16), (0, 0, 0.78), "old_wood2", jitter=0.004)
    for x in (-0.12, 0.12):
        m.box((0.04, 0.2, 0.2), (x, 0, 0.71), "iron")
    for x in (-0.44, 0.44):
        m.cyl(0.035, 0.035, 0.12, (x - (0.12 if x < 0 else 0), 0, 0.78), "iron", rot=(0, 90, 0), seg=8)
    m.ring(0.05, 0.012, (0, 0, 0.9), "iron", seg=8, tseg=4)
    m.col((0.8, 0.8, 0.86), (0, 0, 0.43))
    m.save()


def gear(m, r, teeth, t, at, rot, col, hub_col="iron"):
    with m.at(at, rot):
        m.cyl(r * 0.86, r * 0.86, t, (0, 0, -t / 2), col, seg=max(10, teeth // 2))
        for k in range(teeth):
            a = 360.0 * k / teeth
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            m.box((r * 0.18, 2 * math.pi * r / teeth * 0.5, t), (ca * r * 0.93, sa * r * 0.93, 0), col, rot=(0, 0, a))
        m.cyl(r * 0.2, r * 0.2, t + 0.02, (0, 0, -t / 2 - 0.01), hub_col, seg=8)
        for k in range(4):
            a = 90 * k + 45
            m.box((r * 0.6, 0.02, t * 0.6), (math.cos(math.radians(a)) * r * 0.45, math.sin(math.radians(a)) * r * 0.45, t * 0.3), hub_col, rot=(0, 0, a))


def clockwork():
    m = P.Model("story_clockwork")
    W, D, H = 1.0, 0.6, 0.9
    # iron frame: two side plates (open-work), cross bars, feet
    for y in (-D / 2, D / 2):
        for x in (-W / 2 + 0.04, W / 2 - 0.04):
            m.box((0.06, 0.04, H), (x, y, H / 2), "cast_iron")
        for z in (0.06, H - 0.04, H * 0.5):
            m.box((W, 0.04, 0.06), (0, y, z), "cast_iron")
        m.board((-W / 2 + 0.06, y, 0.1), (W / 2 - 0.06, y, H - 0.08), 0.04, 0.04, "cast_iron2", up=(0, 1, 0))
    for (x, z) in ((-W / 2 + 0.04, 0.06), (W / 2 - 0.04, 0.06), (-W / 2 + 0.04, H - 0.04), (W / 2 - 0.04, H - 0.04)):
        m.box((0.06, D, 0.06), (x, 0, z), "cast_iron")
    # gear train between the plates (axles along y), the winding drum, the escapement wheel
    gear(m, 0.28, 32, 0.04, (-0.15, -0.05, 0.42), (90, 0, 0), "brass")
    gear(m, 0.12, 14, 0.04, (0.18, -0.05, 0.48), (90, 0, 0), "brass")
    gear(m, 0.2, 24, 0.035, (0.22, 0.12, 0.66), (90, 0, 0), "copper")
    gear(m, 0.09, 12, 0.03, (-0.05, 0.14, 0.72), (90, 0, 0), "brass")
    for (x, z) in ((-0.15, 0.42), (0.18, 0.48), (0.22, 0.66), (-0.05, 0.72)):
        m.cyl(0.018, 0.018, D + 0.04, (x, -D / 2 - 0.02, z), "steel2", rot=(-90, 0, 0), seg=6)
    m.cyl(0.1, 0.1, D - 0.16, (-0.25, -(D - 0.16) / 2, 0.2), "old_wood2", rot=(-90, 0, 0), seg=10)
    for k in range(4):
        m.ring(0.105, 0.008, (-0.25, -0.18 + k * 0.1, 0.2), "rope", seg=10, tseg=3, rot=(0, 0, 90))
    # the escapement: an anchor and a pendulum rod hanging out under the frame
    m.board((0.3, 0.0, H - 0.08), (0.3, 0.0, 0.0), 0.02, 0.02, "steel")
    m.cyl(0.08, 0.08, 0.03, (0.3, -0.015, 0.08), "brass", rot=(-90, 0, 0), seg=12)
    m.slab([(0.18, 0.0, H - 0.1), (0.42, 0.0, H - 0.1), (0.3, 0.0, H - 0.2)], 0.02, "steel")
    # a brass maker's plate
    m.box((0.22, 0.01, 0.07), (0, -D / 2 - 0.02, 0.2), "brass")
    m.col((W, D, H), (0, 0, H / 2))
    m.save()


def lens_crate():
    m = P.Model("story_lens_crate")
    w, d, h = 1.1, 0.5, 0.9
    import items_first
    items_first.crate_geo(m, w, d, h, slats=3, wood=("new_wood", "new_wood2", "old_wood3"), posts="walnut", gaps=0.12)
    # quilted padding and the great lens standing in it: a thick glass disc with stepped rings, brass rim
    m.box((w - 0.05, d - 0.05, 0.3), (0, 0, 0.17), "fabric_cream")
    for s in (-1, 1):
        m.box((w - 0.06, 0.05, h - 0.1), (0, s * (d / 2 - 0.05), h / 2), "fabric_rust")
    with m.at((0, 0, 0.58), (90, 0, 0)):
        R = 0.4
        m.cyl(R, R, 0.1, (0, 0, -0.05), "glass", seg=16)
        for k, rr in enumerate((0.32, 0.24, 0.16, 0.08)):
            for s in (-1, 1):
                m.cyl(rr, rr, 0.012, (0, 0, s * (0.05 + k * 0.008) - (0.012 if s < 0 else 0)), "jar", seg=16)
        m.ring(R, 0.03, (0, 0, 0), "brass", seg=16, tseg=4, rot=(90, 0, 0))
    m.box((0.3, 0.012, 0.12), (0.3, -d / 2 - 0.01, 0.2), "paper_light")
    m.box((0.08, 0.014, 0.08), (0.18, -d / 2 - 0.012, 0.2), "stamp_red")
    m.col((w, d, h), (0, 0, h / 2))
    m.save()


def winter_star(name, lit):
    """The Winter Star: a great five-pointed lantern of iron ribs and glass panes on a mount post.
    frame = bare and rusty, panes broken out; lit = glowing panes, the lens at the heart, the bell beneath."""
    m = P.Model(name)
    R, r, depth = 1.35, 0.6, 0.5
    cz = 2.5
    # mount: a post with a bracket and a turning ring (the clockwork turns it)
    m.cyl(0.09, 0.08, cz - 0.7, (0, 0, 0), "cast_iron", seg=8)
    m.cyl(0.25, 0.25, 0.08, (0, 0, cz - 0.75), "brass" if lit else "rust", seg=12)
    m.box((0.12, 0.12, 0.5), (0, 0, cz - 0.45), "cast_iron")
    pts = star_pts(R, r)
    front = [(x, -depth / 2, z + cz) for (x, z) in pts]
    back = [(x, depth / 2, z + cz) for (x, z) in pts]
    tip_f = (0.0, -depth / 2 - 0.35, cz)
    tip_b = (0.0, depth / 2 + 0.35, cz)
    # faceted star body: each point is a pyramid towards the front tip and the back tip
    frame = "cast_iron" if lit else "rust"
    pane = "glow" if lit else "hole"
    for i in range(10):
        a, b = pts[i], pts[(i + 1) % 10]
        A, B = (a[0], 0, a[1] + cz), (b[0], 0, b[1] + cz)
        for tip in (tip_f, tip_b):
            Av, Bv, Tv = Vector(A), Vector(B), Vector(tip)
            # rib along the outline and from the outline to the tip
            m.board(Av, Bv, 0.05, 0.05, frame)
            m.board(Av, Tv, 0.04, 0.04, frame)
            if lit or i % 3 == 0:
                # a glass pane, inset a little from the ribs
                c = (Av + Bv + Tv) / 3
                q = [c + (Av - c) * 0.86, c + (Bv - c) * 0.86, c + (Tv - c) * 0.86]
                n = (q[1] - q[0]).cross(q[2] - q[0])
                if (n.dot(c - Vector((0, 0, cz)))) < 0:
                    q = [q[1], q[0], q[2]]
                m.slab(q, 0.012, pane if lit else "glass", side_m=frame)
    # the lens at the heart (front), a ring of rivets, the bell hung beneath
    if lit:
        with m.at((0.0, -depth / 2 - 0.37, cz), (90, 0, 0)):
            m.cyl(0.22, 0.22, 0.06, (0, 0, -0.03), "glow_warm", seg=14)
            m.ring(0.22, 0.025, (0, 0, 0), "brass", seg=14, tseg=4, rot=(90, 0, 0))
        with m.at((0.0, 0.0, cz - 1.35)):
            m.board((0, 0, 0.6), (0, 0, 0.38), 0.03, 0.03, "cast_iron")
            with m.at((0, 0, -0.05), scale=0.42):
                prof = [(0.38, 0.0), (0.4, 0.04), (0.36, 0.12), (0.3, 0.26), (0.27, 0.42), (0.25, 0.58), (0.2, 0.66)]
                rings = [[(math.cos(2 * math.pi * k / 12) * rr, math.sin(2 * math.pi * k / 12) * rr, z) for k in range(12)] for (rr, z) in prof]
                m.loft(rings, "brass", cap_m="hole", cap_m2="brass")
    else:
        # bare frame: one broken rib hanging, a bird's nest of twigs in a point
        m.board((0.5, -depth / 2, cz - 0.4), (0.75, -depth / 2 - 0.3, cz - 0.95), 0.04, 0.04, "rust")
        m.mound((0.3, 0.25, 0.12), (-0.2, 0.0, cz + 0.75), "twine", seed=3, seg=7, rings=2)
    m.anchor("star_heart", (0.0, 0.0, cz))
    m.save()


ALL = {"tin_box": tin_box, "photo": photo, "brass_key": brass_key, "ledger": ledger, "flight_chart": flight_chart,
       "plane_part_crate": plane_part_crate, "bell": bell, "clockwork": clockwork, "lens_crate": lens_crate,
       "winter_star_frame": lambda: winter_star("story_winter_star_frame", False),
       "winter_star_lit": lambda: winter_star("story_winter_star_lit", True)}

if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or list(ALL.keys())
    for nm in want:
        ALL[nm]()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            P.pics(key, cam)
