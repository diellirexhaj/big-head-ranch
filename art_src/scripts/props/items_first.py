# The first-hour hand items, final models at the items seat's paths (same size, origin, facing as the stand-ins
# in docs/full/ART_MANIFEST.md), plus the piles as scenery models. Blender 5.2:
#   blender -b -P art_src/scripts/props/items_first.py -- [--pics] [names...]
# Items: assets/models/full/items/<name>.glb (bottom centre, front = +Z in Godot, long things along X), one model
# each under about 300 triangles (a pile draws up to 40). Piles and bundles: assets/models/full/art/<name>.glb.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

ITEMS = os.path.join(P.ROOT, "assets", "models", "full", "items")
FARM = os.path.join(P.ROOT, "assets", "models", "full", "farm")
HUNT = os.path.join(P.ROOT, "assets", "models", "full", "hunt")


# ---------------------------------------------------------------- single units (also used to build the piles)
def plank_geo(m, at=(0, 0, 0), rot=(0, 0, 0), tone=0, L=1.6, W=0.19, T=0.047):
    cols = (("new_wood", "new_wood2"), ("new_wood2", "new_wood"), ("old_wood3", "old_wood"))[tone % 3]
    with m.at(at, rot):
        m.box((L, W, T), (0, 0, T * 0.5), cols[1], end_m="new_end", top_m=cols[0], jitter=0.002)
        # grain lines and a knot on the top face
        for (y, a, b) in ((-0.045, -0.7, 0.2), (0.05, -0.2, 0.72)):
            m.strip((a, y, T), (b, y, T), 0.008, 0.002, cols[1], (0, 0, 1))
        m.box((0.05, 0.035, 0.004), (0.35 - 0.6 * (tone % 2), -0.01, T + 0.001), "log2")


def log_geo(m, at=(0, 0, 0), rot=(0, 0, 0), L=1.6, r=0.15):
    with m.at(at, rot):
        m.log((-L * 0.5, 0, r), (L * 0.5, 0, r), r, "log", "log_end", seg=9, r2=r * 0.93, jitter=0.003)
        for x in (-L * 0.5 - 0.004, L * 0.5 + 0.004):
            rr = r * (0.55 if x < 0 else 0.5)
            pts = [(x, math.cos(2 * math.pi * k / 7) * rr, r + math.sin(2 * math.pi * k / 7) * rr) for k in range(7)]
            if x < 0:
                pts = pts[::-1]
            m.slab(pts, 0.003, "heart")
        for (a, x0, x1) in ((30, -0.6, 0.3), (150, -0.2, 0.65), (260, -0.7, -0.1)):
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            m.strip((x0, ca * r * 0.97, r + sa * r * 0.97), (x1, ca * r * 0.95, r + sa * r * 0.95), 0.03, 0.012, "bark", (0, ca, sa))


def stone_geo(m, at=(0, 0, 0), rot=(0, 0, 0), seed=0, sx=0.3, sy=0.27, sz=0.17):
    r = __import__("random").Random(seed)
    c = 0.035
    prof = [(-sx / 2 + c, 0), (sx / 2 - c, 0), (sx / 2, c), (sx / 2, sz - c), (sx / 2 - c, sz), (-sx / 2 + c, sz), (-sx / 2, sz - c), (-sx / 2, c)]
    prof = [(x * r.uniform(0.92, 1.05), z * r.uniform(0.9, 1.05)) for (x, z) in prof]
    with m.at(at, rot):
        m.prism(prof, sy, (0, 0, 0), ("stone", "stone3", "stone2")[seed % 3], side_m=("stone2", "stone", "stone3")[seed % 3], jitter=0.02)


def sack_geo(m, at=(0, 0, 0), rot=(0, 0, 0), L=0.72, W=0.43, H=0.17, band=True):
    """A filled sack lying flat: lofted along X, ends pinched to a seam, a printed band round the middle."""
    rings = []
    xs = [-L / 2, -L / 2 + 0.07, -0.07, 0.07, L / 2 - 0.07, L / 2]
    for i, x in enumerate(xs):
        hh = H * (0.25 if i in (0, 5) else (1.0 if i in (2, 3) else 0.9))
        w = W * (0.9 if i in (0, 5) else 1.0)
        ring = []
        for k in range(8):
            a = 2 * math.pi * k / 8
            y = math.cos(a) * w * 0.5
            z = hh * 0.5 + math.sin(a) * hh * 0.5 * (1.0 if math.sin(a) > 0 else 0.85)
            ring.append((x, y, max(0.0, z) if i not in (0, 5) else H * 0.4 + math.sin(a) * hh * 0.5))
        rings.append(ring)
    with m.at(at, rot):
        m.loft(rings, "sack", cap_m="sack", mats=(lambda j, k: "sack_band" if (band and j == 2 and k in (1, 2, 3)) else "sack"), jitter=0.004)
        if band:
            m.box((0.1, 0.16, 0.005), (0.2, 0.0, H * 0.98), "paper_light", rot=(0, -6, 0))
        # stitched seam at both ends, a little corner ear
        for x in (-L / 2 + 0.01, L / 2 - 0.01):
            m.box((0.03, W * 0.9, 0.025), (x, 0, H * 0.4), "twine")


def bucket_geo(m, fill=None):
    r0, r1, h = 0.125, 0.16, 0.32
    m.cyl(r0, r1, h, (0, 0, 0), "galv", seg=12, bot_m="galv2", open_top=True)
    m.cyl(r0 - 0.008, r1 - 0.008, h - 0.02, (0, 0, 0.02), "steel2", seg=12, inside=True)      # the inner wall
    m.cyl(r0 - 0.008, r0 - 0.008, 0.002, (0, 0, 0.02), "hole", seg=12)                    # the floor inside
    m.ring(r1 - 0.004, 0.006, (0, 0, h), "galv2", seg=12, tseg=3, rot=(90, 0, 0))          # rolled rim
    for z in (0.03, 0.16):
        rr = r0 + (r1 - r0) * z / h + 0.004
        m.cyl(rr, rr + 0.002, 0.018, (0, 0, z - 0.009), "galv2", seg=12, open_top=True)
    if fill:
        rr = r0 + (r1 - r0) * (h - 0.05) / h - 0.008
        m.cyl(rr, rr, 0.004, (0, 0, h - 0.054), fill, seg=12)
    # wire bail with a wooden grip, up to 0.45
    for s in (-1, 1):
        m.cyl(0.018, 0.018, 0.03, (s * (r1 + 0.005), 0, h - 0.06), "steel2", rot=(0, 90, 0), seg=6)
    m.ring(r1 + 0.006, 0.006, (0, 0, h - 0.045), "steel2", seg=10, tseg=3, arc=180)
    m.cyl(0.016, 0.016, 0.11, (-0.055, 0, h - 0.045 + r1 + 0.006), "old_wood2", rot=(0, 90, 0), seg=6)


def jerry_geo(m):
    w, h, d = 0.34, 0.48, 0.16
    c = 0.03
    prof = [(-w / 2 + c, 0), (w / 2 - c, 0), (w / 2, c), (w / 2, h - 0.07 - c), (w / 2 - c, h - 0.07), (-w / 2 + c, h - 0.07), (-w / 2, h - 0.07 - c), (-w / 2, c)]
    m.prism(prof, d, (0, 0, 0), "can_red", side_m="can_red")
    # the X pressed into both faces, and the rim seam
    for s in (-1, 1):
        y = s * (d / 2 + 0.001)
        n = (0, s, 0)
        m.strip((-w / 2 + 0.05, y, 0.05), (w / 2 - 0.05, y, h - 0.13), 0.025, 0.006, "red", n)
        m.strip((w / 2 - 0.05, y, 0.05), (-w / 2 + 0.05, y, h - 0.13), 0.025, 0.006, "red", n)
    m.box((w + 0.01, d * 0.55, 0.012), (0, 0, h - 0.072), "red")
    # three handles on top (as one bridge with two gaps) and the spout with its cap at the front-left corner
    m.box((0.2, 0.03, 0.02), (0.04, 0, h - 0.005), "can_red")
    for x in (-0.06, 0.04, 0.14):
        m.box((0.02, 0.03, 0.06), (x, 0, h - 0.04), "can_red")
    m.cyl(0.028, 0.028, 0.05, (-w / 2 + 0.06, 0, h - 0.08), "can_red", seg=8)
    m.cyl(0.032, 0.032, 0.03, (-w / 2 + 0.06, 0, h - 0.035), "steel2", seg=8)


def crate_geo(m, w, d, h, wood=("old_wood", "old_wood3", "old_wood2"), slats=3, posts="old_dark", lid=False, gaps=0.025):
    """An open slat crate (bottom centre at 0): corner posts, slats on four sides, a board bottom."""
    t = 0.018
    m.box((w - 0.02, d - 0.02, 0.02), (0, 0, 0.01), wood[1])
    sh = (h - gaps * (slats - 1)) / slats
    for i in range(slats):
        z = i * (sh + gaps) + sh / 2
        for s in (-1, 1):
            m.box((w, t, sh), (0, s * (d / 2 - t / 2), z), wood[(i + (s > 0)) % len(wood)], jitter=0.002)
            m.box((t, d - 2 * t, sh), (s * (w / 2 - t / 2), 0, z), wood[(i + 1 + (s > 0)) % len(wood)], jitter=0.002)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((0.035, 0.035, h), (sx * (w / 2 - 0.03), sy * (d / 2 - 0.03), h / 2), posts)
    if lid:
        n = 4
        lw = (w - gaps * (n - 1)) / n
        for i in range(n):
            m.box((lw, d, 0.018), (-w / 2 + lw / 2 + i * (lw + gaps), 0, h + 0.009), wood[i % len(wood)])


def egg(m, at, r=0.024, h=0.058, col="egg"):
    x, y, z = at
    rings = []
    for (f, rr) in ((0.0, 0.55), (0.3, 1.0), (0.64, 0.86), (0.88, 0.5)):
        rings.append([(x + math.cos(2 * math.pi * k / 6) * r * rr, y + math.sin(2 * math.pi * k / 6) * r * rr, z + f * h) for k in range(6)])
    m.loft(rings, col)


def hen_head(m, at, yaw, col="feather"):
    with m.at(at, (0, 0, yaw), 1.35):
        m.cyl(0.034, 0.028, 0.04, (0, 0, -0.01), col, seg=6)                    # neck, just out of the slot
        m.rock((0.07, 0.075, 0.06), (0, -0.01, 0.02), col, seed=3, flat=0.0)   # head
        m.prism([(-0.011, 0.0), (0.011, 0.0), (0.0, 0.03)], 0.025, (0, -0.05, 0.05), "beak", rot=(90, 0, 0))
        m.box((0.012, 0.06, 0.035), (0, -0.005, 0.085), "comb")
        m.box((0.012, 0.016, 0.026), (0, -0.04, 0.03), "comb")
        for s in (-1, 1):
            m.box((0.004, 0.012, 0.012), (s * 0.034, -0.03, 0.055), "ink")


# ---------------------------------------------------------------- the item models
def plank():
    m = P.Model("plank", out=ITEMS)
    plank_geo(m)
    m.save()


def log():
    m = P.Model("log", out=ITEMS)
    log_geo(m)
    m.save()


def stone():
    m = P.Model("stone", out=ITEMS)
    stone_geo(m, seed=1)
    m.save()


def feed_sack():
    m = P.Model("feed_sack", out=ITEMS)
    sack_geo(m)
    m.save()


def bucket(name, fill):
    m = P.Model(name, out=ITEMS)
    bucket_geo(m, fill)
    m.save()


def jerry_can():
    m = P.Model("jerry_can", out=ITEMS)
    jerry_geo(m)
    m.save()


def egg_crate():
    m = P.Model("egg_crate", out=ITEMS)
    w, d, h = 0.5, 0.36, 0.2
    crate_geo(m, w, d, h, slats=2, wood=("new_wood", "new_wood2"), posts="new_wood2")
    # straw bed and a dozen eggs, two brown
    m.box((w - 0.05, d - 0.05, 0.13), (0, 0, 0.085), "straw")
    for i in range(4):
        for j in range(3):
            egg(m, (-0.165 + i * 0.11, -0.105 + j * 0.105, 0.15), col="egg_brown" if (i + j * 4) in (2, 9) else "egg")
    m.save()


def poultry_crate_items():
    """Items seat path: the crate WITH four hens' heads up through the lid (0.70 x 0.42 x 0.50, bottom centre)."""
    m = P.Model("poultry_crate", out=ITEMS)
    w, d, h = 0.7, 0.5, 0.36
    crate_geo(m, w, d, h, slats=4, wood=("old_wood3", "new_wood2", "old_wood"), gaps=0.04, lid=True)
    # birds inside (seen between slats) and their heads poking up between the lid boards
    for (x, y, col, yaw) in ((-0.22, -0.08, "feather", 20), (-0.05, 0.1, "feather_brown", -30), (0.12, -0.1, "feather", 160), (0.24, 0.08, "feather_brown", 200)):
        m.mound((0.24, 0.18, 0.3), (x, y, 0.02), col, seed=int(x * 100) + 7, seg=6, rings=2)
    for (x, y, col, yaw) in ((-0.265, -0.06, "feather", 15), (-0.088, 0.09, "feather_brown", -35), (0.088, -0.08, "feather", 170), (0.265, 0.07, "feather_brown", 200)):
        hen_head(m, (x, y, h + 0.0), yaw, col)
    m.save()


def poultry_crate_farm():
    """Farm seat path: the EMPTY crate, origin in its middle, 0.66 x 0.40 x 0.46; gaps between lid boards
    so the game's birds show their heads."""
    m = P.Model("poultry_crate", out=FARM)
    w, d, h = 0.66, 0.46, 0.38
    with m.at((0, 0, -0.2)):
        crate_geo(m, w, d, h, slats=4, wood=("old_wood3", "new_wood2", "old_wood"), gaps=0.04, lid=True)
    m.save()


def lantern(name, out, glass="glow"):
    m = P.Model(name, out=out)
    m.cyl(0.075, 0.08, 0.06, (0, 0, 0), "paint_red", seg=10)                  # fuel tank
    m.cyl(0.08, 0.07, 0.02, (0, 0, 0.06), "iron2", seg=10)
    m.cyl(0.045, 0.06, 0.07, (0, 0, 0.08), glass, seg=8)                      # glass globe, wide in the middle
    m.cyl(0.06, 0.045, 0.08, (0, 0, 0.15), glass, seg=8)
    m.cyl(0.012, 0.01, 0.05, (0, 0, 0.11), "glow_warm", seg=5)               # flame
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        m.board((math.cos(a) * 0.068, math.sin(a) * 0.068, 0.08), (math.cos(a) * 0.068, math.sin(a) * 0.068, 0.23), 0.008, 0.008, "iron")
    m.cyl(0.065, 0.03, 0.05, (0, 0, 0.23), "paint_red", seg=10)              # top cap and chimney
    m.cyl(0.025, 0.02, 0.025, (0, 0, 0.28), "iron2", seg=8)
    m.ring(0.07, 0.005, (0, 0, 0.25), "iron", seg=10, tseg=3, arc=180)      # bail handle up to 0.33
    m.save()


def crate():
    m = P.Model("crate", out=ITEMS)
    crate_geo(m, 0.56, 0.42, 0.36, slats=3)
    m.save()


def firewood():
    """A tied bundle of split firewood: quarter-round splits (bark on the round side, pale split faces, end
    grain at the ends), four below and three on top, two twine bands."""
    m = P.Model("firewood", out=ITEMS)
    r = __import__("random").Random(5)
    L = 0.43
    R = 0.075
    spots = [(-0.135, 0.065), (-0.045, 0.06), (0.045, 0.065), (0.135, 0.06), (-0.09, 0.175), (0.0, 0.18), (0.09, 0.172)]
    for i, (y, z) in enumerate(spots):
        a0 = math.radians(i * 97 + r.uniform(-20, 20))
        pts = [(0.0, 0.0)] + [(math.cos(a0 + math.radians(90) * k / 3) * R, math.sin(a0 + math.radians(90) * k / 3) * R) for k in range(4)]
        cx = sum(p[0] for p in pts) / 5
        cz = sum(p[1] for p in pts) / 5
        pts = [(px - cx, pz - cz) for (px, pz) in pts]
        x0, x1 = -L / 2 + r.uniform(0, 0.025), L / 2 - r.uniform(0, 0.025)
        rings = [[(x, y + py * 1.15, z + pz * 1.15) for (py, pz) in pts] for x in (x0, x1)]
        m.loft(rings, "heart", cap_m="log_end", mats=lambda j, k: "bark" if k in (1, 2, 3) else "heart")
    for x in (-0.12, 0.12):
        rings = []
        band = [(-0.19, 0.0), (0.19, 0.0), (0.2, 0.12), (0.15, 0.245), (0.0, 0.265), (-0.15, 0.245), (-0.2, 0.12)]
        for k in range(len(band)):
            (y0, z0), (y1, z1) = band[k], band[(k + 1) % len(band)]
            m.board((x, y0, z0), (x, y1, z1), 0.018, 0.008, "twine", up=(0, (z1 - z0), -(y1 - y0)) if abs(y1 - y0) + abs(z1 - z0) > 0 else (0, 0, 1))
    m.save()


def hay_bale():
    m = P.Model("hay_bale", out=ITEMS)
    w, h, d = 0.9, 0.43, 0.51
    m.box((w, d, h), (0, 0, h / 2), "straw", top_m="straw", end_m="straw2", jitter=0.008)
    for x in (-0.22, 0.22):
        for (a, b, n) in (((x, -d / 2 - 0.004, 0.02), (x, -d / 2 - 0.004, h - 0.02), (0, -1, 0)), ((x, d / 2 + 0.004, 0.02), (x, d / 2 + 0.004, h - 0.02), (0, 1, 0)),
                          ((x, -d / 2, h + 0.004), (x, d / 2, h + 0.004), (0, 0, 1))):
            m.strip(a, b, 0.018, 0.004, "twine", n)
    for k in range(5):
        y = -d / 2 + 0.06 + k * 0.1
        m.strip((-w / 2 + 0.05, y, h + 0.002), (w / 2 - 0.05, y + 0.02, h + 0.002), 0.012, 0.004, "straw2", (0, 0, 1))
    m.save()


def metal():
    m = P.Model("metal", out=ITEMS)
    W, D = 1.2, 0.8
    n = 8
    prof = []
    for k in range(n * 2 + 1):
        y = -D / 2 + k * D / (n * 2)
        prof.append((y, 0.004 + (0.016 if k % 2 else 0.0)))
    # build as a ribbed slab: strips along X
    for k in range(len(prof) - 1):
        (y0, z0), (y1, z1) = prof[k], prof[k + 1]
        m.poly([(-W / 2, y0, z0), (W / 2, y0, z0), (W / 2, y1, z1), (-W / 2, y1, z1)], "galv" if k % 2 == 0 else "galv2")
        m.poly([(-W / 2, y1, z1 - 0.003), (W / 2, y1, z1 - 0.003), (W / 2, y0, z0 - 0.003), (-W / 2, y0, z0 - 0.003)], "galv2")
    m.box((0.05, 0.05, 0.003), (0.4, 0.2, 0.022), "rust")
    m.save()


def barrel():
    """Heavy: an oak barrel, bulged staves, three iron hoops, a bung (0.62 x 0.88 x 0.62)."""
    m = P.Model("barrel", out=ITEMS)
    H, R0, R1 = 0.88, 0.25, 0.31
    rings = []
    for (f, rr) in ((0.0, R0), (0.18, R0 + (R1 - R0) * 0.7), (0.5, R1), (0.82, R0 + (R1 - R0) * 0.7), (1.0, R0)):
        rings.append([(math.cos(2 * math.pi * k / 14) * rr, math.sin(2 * math.pi * k / 14) * rr, f * H) for k in range(14)])
    m.loft(rings, "walnut2", cap_m="walnut", mats=lambda j, k: ("walnut2", "maple2")[k % 2])
    for (f, rr) in ((0.08, R0 + 0.02), (0.36, R1 - 0.005), (0.64, R1 - 0.005), (0.92, R0 + 0.02)):
        m.ring(rr + 0.008, 0.012, (0, 0, f * H), "iron", seg=14, tseg=3, rot=(90, 0, 0))
    m.cyl(0.03, 0.03, 0.01, (0.0, -R1 - 0.002, H * 0.5), "walnut", rot=(90, 0, 0), seg=6)
    m.save()


def heavy_crate():
    """Heavy: a big nailed crate with skids and rope handles (1.12 x 0.72 x 0.82)."""
    m = P.Model("heavy_crate", out=ITEMS)
    w, d, h = 1.12, 0.82, 0.62
    m.box((w, d, h), (0, 0, 0.1 + h / 2), "new_wood2", top_m="new_wood", jitter=0.002)
    for x in (-w / 2 + 0.06, w / 2 - 0.06, 0.0):
        m.box((0.1, d + 0.02, 0.1), (x, 0, 0.05), "old_wood2")
    for s in (-1, 1):
        for z in (0.16, 0.66):
            m.box((w + 0.02, 0.03, 0.09), (0, s * (d / 2 + 0.01), z), "new_wood")
        m.board((-w / 2 + 0.05, s * (d / 2 + 0.02), 0.2), (w / 2 - 0.05, s * (d / 2 + 0.02), 0.62), 0.09, 0.025, "new_wood", up=(0, s, 0))
        m.ring(0.08, 0.014, (s * (w / 2 + 0.01), 0, 0.5), "rope", seg=8, tseg=3, rot=(0, 0, 90), arc=180)
    m.box((0.36, 0.01, 0.2), (0.25, -d / 2 - 0.035, 0.42), "paper_light")
    m.box((0.1, 0.012, 0.1), (0.15, -d / 2 - 0.037, 0.42), "stamp_red")
    m.save()


def sack():
    """A plain cloth sack standing up, tied at the neck (0.36 x 0.49 x 0.30)."""
    m = P.Model("sack", out=ITEMS)
    rings = []
    for (z, rx, ry) in ((0.0, 0.15, 0.12), (0.05, 0.18, 0.15), (0.25, 0.18, 0.15), (0.38, 0.14, 0.11), (0.42, 0.05, 0.04), (0.45, 0.06, 0.05), (0.49, 0.1, 0.06)):
        rings.append([(math.cos(2 * math.pi * k / 10) * rx, math.sin(2 * math.pi * k / 10) * ry, z) for k in range(10)])
    m.loft(rings, "sack", cap_m="sack", jitter=0.006)
    m.ring(0.055, 0.01, (0, 0, 0.43), "twine", seg=8, tseg=3, rot=(90, 0, 0))
    m.save()


# ---------------------------------------------------------------- bundles and piles (scenery, icons)
def plank_bundle():
    m = P.Model("plank_bundle")
    for i, (y, z) in enumerate(((-0.2, 0), (0.0, 0), (0.2, 0))):
        plank_geo(m, (0.0, y, z), (0, 0, (i - 1) * 1.5), tone=i)
    for x in (-0.5, 0.5):
        m.box((0.03, 0.64, 0.06), (x, 0, 0.03), "twine")
    m.save()


def plank_pile(n):
    m = P.Model("plank_pile_%d" % n)
    layers = (n + 3) // 4
    k = 0
    for j in range(layers):
        across = j % 2 == 0
        for i in range(4):
            if k >= n:
                break
            if j % 5 == 4:
                # every fifth layer is a pair of sticks across (stickers), like a real lumber stack
                pass
            plank_geo(m, (m.rnd.uniform(-0.03, 0.03), (i - 1.5) * 0.205, j * 0.048), (0, 0, m.rnd.uniform(-1.2, 1.2)), tone=(i + j) % 2)
            k += 1
    for x in (-0.65, 0.0, 0.65):
        m.box((0.06, 0.86, 0.06), (x, 0, -0.03), "old_wood2")
    m.save()


def log_pile(n):
    """Logs in a pyramid (5-4-3 for 12, 3-2-1 for 6) on two sleeper logs."""
    m = P.Model("log_pile_%d" % n)
    rows = {12: (5, 4, 3), 6: (3, 2, 1), 3: (2, 1)}[n]
    r = 0.15
    for j, cnt in enumerate(rows):
        for i in range(cnt):
            y = (i - (cnt - 1) / 2) * 0.31
            log_geo(m, (m.rnd.uniform(-0.05, 0.05), y, j * 0.27 + 0.03), (0, 0, m.rnd.uniform(-2, 2)))
    for x in (-0.55, 0.55):
        m.board((x, -0.95, 0.03), (x, 0.95, 0.03), 0.08, 0.06, "old_wood2")
    m.save()


def stone_pair():
    m = P.Model("stone_pair")
    stone_geo(m, (-0.02, 0.0, 0.0), (0, 0, 8), seed=1)
    stone_geo(m, (0.02, 0.02, 0.17), (0, 0, -14), seed=2)
    m.save()


def stone_pile(n):
    m = P.Model("stone_pile_%d" % n)
    k = 0
    for j in range(4):
        for i in range(4 - j):
            for l in range(3 - min(j, 2)):
                if k >= n:
                    break
                stone_geo(m, ((i - (3 - j) / 2) * 0.31 + m.rnd.uniform(-0.03, 0.03), (l - (2 - min(j, 2)) / 2) * 0.28, j * 0.17), (0, 0, m.rnd.uniform(-20, 20)), seed=k)
                k += 1
    m.save()


def feed_pile(n):
    m = P.Model("feed_pile_%d" % n)
    k = 0
    for j in range(5):
        for i in range(2):
            if k >= n:
                break
            if j % 2 == 0:
                sack_geo(m, (0, (i - 0.5) * 0.44, j * 0.16), (0, 0, m.rnd.uniform(-4, 4)))
            else:
                sack_geo(m, ((i - 0.5) * 0.44, 0, j * 0.16), (0, 0, 90 + m.rnd.uniform(-4, 4)))
            k += 1
    m.save()


ALL = ["plank", "log", "stone", "feed_sack", "bucket", "bucket_water", "bucket_milk", "jerry_can", "egg_crate",
       "poultry_crate", "poultry_crate_farm", "lantern", "lantern_hunt", "crate", "firewood", "hay_bale", "metal",
       "plank_bundle", "plank_pile_10", "plank_pile_20", "plank_pile_30", "plank_pile_40", "log_pile_12", "log_pile_6",
       "stone_pair", "stone_pile_30", "feed_pile_10", "barrel", "heavy_crate", "sack"]


def build(nm):
    f = {"plank": plank, "log": log, "stone": stone, "feed_sack": feed_sack,
         "bucket": lambda: bucket("bucket", None), "bucket_water": lambda: bucket("bucket_water", "water"),
         "bucket_milk": lambda: bucket("bucket_milk", "milk"), "jerry_can": jerry_can, "egg_crate": egg_crate,
         "poultry_crate": poultry_crate_items, "poultry_crate_farm": poultry_crate_farm,
         "lantern": lambda: lantern("lantern", ITEMS), "lantern_hunt": lambda: lantern("lantern", HUNT),
         "crate": crate, "firewood": firewood, "hay_bale": hay_bale, "metal": metal, "plank_bundle": plank_bundle,
         "plank_pile_10": lambda: plank_pile(10), "plank_pile_20": lambda: plank_pile(20),
         "plank_pile_30": lambda: plank_pile(30), "plank_pile_40": lambda: plank_pile(40),
         "log_pile_12": lambda: log_pile(12), "log_pile_6": lambda: log_pile(6), "stone_pair": stone_pair,
         "stone_pile_30": lambda: stone_pile(30), "feed_pile_10": lambda: feed_pile(10),
         "barrel": barrel, "heavy_crate": heavy_crate, "sack": sack}[nm]
    f()


if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or ALL
    for nm in want:
        build(nm)
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            P.pics(key, cam)
