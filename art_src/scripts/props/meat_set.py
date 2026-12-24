# The butchering set at the hunt seat's paths: butcher table, butcher post with its straw bed, the wrapped
# meat parcel, the crate of parcels; plus the cooler box (art path). Blender 5.2:
#   blender -b -P art_src/scripts/props/meat_set.py -- [--pics]
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector

HUNT = os.path.join(P.ROOT, "assets", "models", "full", "hunt")
ITEMS = os.path.join(P.ROOT, "assets", "models", "full", "items")
OLD = ("old_wood", "old_wood2", "old_wood3")


def parcel_geo(m, at=(0, 0, 0), rot=(0, 0, 0), L=0.25, W=0.17, H=0.11, stamp=True):
    with m.at(at, rot):
        # a paper-wrapped slab with folded ends, a cross of twine and the butcher's red stamp on top
        m.box((L, W, H), (0, 0, H / 2), "meat_paper", top_m="meat_paper", end_m="paper", jitter=0.004, taper=0.94)
        for s in (-1, 1):
            m.prism([(-W / 2, 0.0), (W / 2, 0.0), (0.0, H * 0.6)], 0.004, (s * (L / 2 + 0.001), 0, H * 0.2), "paper", rot=(0, 0, 90))
        m.strip((-L / 2, 0, H + 0.001), (L / 2, 0, H + 0.001), 0.008, 0.003, "twine", (0, 0, 1))
        m.strip((0, -W / 2, H + 0.002), (0, W / 2, H + 0.002), 0.008, 0.003, "twine", (0, 0, 1))
        for s in (-1, 1):
            m.strip((s * L / 2 * 0.99, 0, 0.01), (s * L / 2 * 0.99, 0, H), 0.008, 0.003, "twine", (s, 0, 0))
            m.strip((0, s * W / 2 * 0.99, 0.01), (0, s * W / 2 * 0.99, H), 0.008, 0.003, "twine", (0, s, 0))
        if stamp:
            m.cyl(0.03, 0.03, 0.002, (0.06, -0.035, H + 0.001), "stamp_red", seg=8)
            m.cyl(0.02, 0.02, 0.003, (0.06, -0.035, H + 0.001), "meat_paper", seg=8)


def parcel(out):
    m = P.Model("parcel", out=out)
    if out == ITEMS:
        parcel_geo(m, L=0.26, W=0.18, H=0.10)
    else:
        parcel_geo(m)
    m.save()


def parcel_crate():
    m = P.Model("parcel_crate", out=HUNT)
    w, d, h = 0.5, 0.38, 0.28
    t = 0.018
    m.box((w - 0.02, d - 0.02, 0.02), (0, 0, 0.01), "new_wood2")
    for i in range(2):
        z = 0.07 + i * 0.14
        for s in (-1, 1):
            m.box((w, t, 0.12), (0, s * (d / 2 - t / 2), z), ("new_wood", "new_wood2")[i])
            m.box((t, d - 2 * t, 0.12), (s * (w / 2 - t / 2), 0, z), ("new_wood2", "new_wood")[i])
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((0.03, 0.03, h), (sx * (w / 2 - 0.025), sy * (d / 2 - 0.025), h / 2), "old_wood2")
        m.box((0.02, 0.1, 0.035), (sx * (w / 2 + 0.005), 0, h - 0.05), "hole")      # hand holes
    for (x, y, z, rz) in ((-0.11, -0.085, 0.02, 2), (0.12, -0.085, 0.02, -3), (-0.11, 0.085, 0.02, 0), (0.12, 0.085, 0.02, 4),
                          (-0.05, -0.04, 0.13, 30), (0.08, 0.06, 0.13, -12), (-0.1, 0.07, 0.13, 80)):
        parcel_geo(m, (x, y, z), (0, 0, rz), stamp=z > 0.1)
    m.save()


def butcher_table():
    """1.80 x 1.08 x 0.90: thick plank top at 0.90, a pale cutting board (1.0 x 0.6, top 0.93) at x +0.1,
    a paper roll and twine spool at the -X end; the player stands at +Z (front)."""
    m = P.Model("butcher_table", out=HUNT)
    L, D, T = 1.8, 0.9, 0.08
    for k in range(5):
        y = -D / 2 + (k + 0.5) * D / 5
        m.box((L, D / 5 - 0.006, T), (0, y, 0.9 - T / 2), OLD[k % 3], jitter=0.003, end_m="old_dark")
    for x in (-L / 2 + 0.12, L / 2 - 0.12):
        for y in (-D / 2 + 0.1, D / 2 - 0.1):
            m.box((0.11, 0.11, 0.82), (x, y, 0.41), "old_dark", jitter=0.003)
        m.box((0.08, D - 0.2, 0.08), (x, 0, 0.18), "old_wood2")
    m.box((L - 0.24, 0.08, 0.08), (0, 0, 0.18), "old_wood2")
    m.box((L - 0.3, D - 0.25, 0.03), (0, 0, 0.3), "old_wood3")                     # lower shelf
    # the cutting board, a knife and a cleaver mark, a bucket under it
    m.box((1.0, 0.6, 0.03), (0.1, 0, 0.915), "board", jitter=0.002)
    for (x, y) in ((0.3, 0.12), (-0.1, -0.15), (0.45, -0.2)):
        m.box((0.18, 0.006, 0.002), (x, y, 0.931), "old_wood3", rot=(0, 0, 30))
    # paper roll on a stand and the twine spool, -X end
    for y in (-0.3, 0.3):
        m.box((0.04, 0.04, 0.18), (-0.78, y, 0.99), "iron")
    m.log((-0.78, -0.33, 1.02), (-0.78, 0.33, 1.02), 0.06, "paper_light", "paper", seg=10)
    m.board((-0.78, -0.32, 1.02), (-0.66, -0.32, 0.9), 0.5, 0.002, "paper_light", up=(0, 0, 1))
    m.cyl(0.05, 0.05, 0.08, (-0.6, 0.33, 0.9), "twine", seg=8)
    m.cyl(0.06, 0.06, 0.01, (-0.6, 0.33, 0.9), "old_wood2", seg=8)
    m.cyl(0.06, 0.06, 0.01, (-0.6, 0.33, 0.98), "old_wood2", seg=8)
    # hooks rail on the back edge
    m.box((1.2, 0.03, 0.03), (0.1, D / 2 + 0.03, 1.05), "iron")
    for x in (-0.3, 0.1, 0.5):
        m.box((0.01, 0.01, 0.12), (x, D / 2 + 0.03, 0.99), "iron")
    for y in (-0.38, 0.38):
        m.box((0.02, 0.02, 0.15), (-0.3 + 0.8 * (y > 0), D / 2 + 0.03, 1.0), "iron")
    m.col((L, D, 0.9), (0, 0, 0.45))
    m.anchor("stand", (0.1, -0.75, 0.0))
    m.anchor("board_top", (0.1, 0.0, 0.93))
    m.save()


def butcher_post():
    """2.60 x 1.50 x 1.80: a clean straw bed (top about 0.10) with a stout post and iron ring at the -Z edge
    (Blender +Y), a low rail round two sides, a bucket and a hook board."""
    m = P.Model("butcher_post", out=HUNT)
    W, D = 2.6, 1.8
    # straw bed: a low mat with tufts and a plank border
    m.box((W - 0.2, D - 0.2, 0.06), (0, 0, 0.03), "straw2")
    r = __import__("random").Random(3)
    for k in range(22):
        x, y = r.uniform(-W / 2 + 0.2, W / 2 - 0.2), r.uniform(-D / 2 + 0.2, D / 2 - 0.2)
        m.mound((r.uniform(0.25, 0.45), r.uniform(0.2, 0.4), r.uniform(0.04, 0.08)), (x, y, 0.05), ("straw", "straw2")[k % 2], seed=k, seg=6, rings=2)
    for (a, b) in (((-W / 2, -D / 2), (W / 2, -D / 2)), ((-W / 2, D / 2), (W / 2, D / 2)), ((-W / 2, -D / 2), (-W / 2, D / 2)), ((W / 2, -D / 2), (W / 2, D / 2))):
        m.board((a[0], a[1], 0.06), (b[0], b[1], 0.06), 0.1, 0.12, "old_wood2", up=(0, 0, 1), end_m="old_dark")
    # the post and its ring, at the back edge
    py = D / 2 - 0.2
    m.box((0.2, 0.2, 1.5), (0, py, 0.75), "old_wood", jitter=0.006, top_m="old_dark")
    m.box((0.26, 0.26, 0.08), (0, py, 0.06), "stone2")
    m.ring(0.07, 0.014, (0, py - 0.12, 1.05), "iron", seg=10, tseg=4)
    m.box((0.06, 0.04, 0.06), (0, py - 0.11, 1.12), "iron")
    # a cross beam with two hooks for hanging
    m.board((-0.7, py, 1.42), (0.7, py, 1.42), 0.12, 0.12, "old_wood2", end_m="old_dark")
    for x in (-0.5, 0.5):
        m.cyl(0.01, 0.01, 0.12, (x, py, 1.24), "iron", seg=5)
        m.ring(0.04, 0.008, (x, py, 1.23), "iron", seg=8, tseg=3, arc=200, rot=(0, 160, 0))
    # bucket and a wash stand at the side
    m.cyl(0.13, 0.16, 0.3, (W / 2 - 0.35, D / 2 - 0.3, 0.06), "galv", seg=10, cap_m="water")
    m.col((0.2, 0.2, 1.5), (0, py, 0.75))
    m.anchor("lay_animal", (0.0, -0.2, 0.1))
    m.anchor("stand", (0.0, -1.2, 0.0))
    m.save()


def cooler_box():
    m = P.Model("cooler_box")
    w, d, h = 0.75, 0.45, 0.42
    c = 0.04
    prof = [(-w / 2 + c, 0), (w / 2 - c, 0), (w / 2, c), (w / 2, h - 0.1), (-w / 2, h - 0.1), (-w / 2, c)]
    m.prism(prof, d, (0, 0, 0), "cooler_blue", side_m="cooler_blue")
    m.box((w + 0.01, d + 0.01, 0.025), (0, 0, h - 0.1), "cooler_white")
    m.part("lid", origin=(0, d / 2, h - 0.08))
    m.box((w + 0.02, d + 0.02, 0.09), (0, 0, h - 0.045), "cooler_white", jitter=0.002, top_m="cooler_white")
    m.box((w - 0.12, d - 0.12, 0.012), (0, 0, h + 0.003), "cooler_white")
    m.box((0.12, 0.03, 0.06), (0, -d / 2 - 0.015, h - 0.07), "cooler_blue")
    m.part("body")
    for s in (-1, 1):
        m.box((0.04, 0.2, 0.05), (s * (w / 2 + 0.02), 0, h - 0.17), "cooler_white")
        m.box((0.02, 0.16, 0.025), (s * (w / 2 + 0.045), 0, h - 0.21), "iron2")
    m.box((w * 0.5, 0.004, 0.08), (-0.1, -d / 2 - 0.002, 0.15), "cooler_white")       # a label band on the front
    m.box((0.05, 0.004, 0.05), (-0.25, -d / 2 - 0.004, 0.15), "stamp_red")
    m.save()


if __name__ == "__main__":
    P.reset()
    parcel(HUNT)
    parcel(ITEMS)
    parcel_crate()
    butcher_table()
    butcher_post()
    cooler_box()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            P.pics(key, cam)
