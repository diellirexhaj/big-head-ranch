# Ranch structures of design 11.3 that are not animal houses (finished look; origin ground middle, front +Z in
# Godot): saw bench shelter (MUST), hand pump, silo feeder, feed mill, smokehouse, beehive stand, and the
# small products and tools that go with them (honey jar, cheese wheel, cheese press and rack, chainsaw).
#   blender -b -P art_src/scripts/props/structures_extra.py -- [--pics] [names...]
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector
from items_first import log_geo, plank_geo, sack_geo
import ranch_small


def shed_roof(m, x0, x1, y0, y1, z_front, z_back, col=("tin", "barn_roof2"), ov=0.25):
    a, b = (x0 - ov, y0 - ov, z_front), (x1 + ov, y0 - ov, z_front)
    c, d = (x1 + ov, y1 + ov, z_back), (x0 - ov, y1 + ov, z_back)
    m.slab([a, b, c, d], 0.04, col[0], side_m=col[1], bot_m="old_wood2")
    A, B, C, D = (Vector(v) for v in (a, b, c, d))
    n = (B - A).cross(D - A).normalized()
    k = int((x1 - x0 + 2 * ov) / 0.4)
    for i in range(1, k):
        f = i / k
        m.strip(A.lerp(B, f), D.lerp(C, f), 0.035, 0.03, col[1], n)


def saw_bench_shelter():
    m = P.Model("saw_bench_shelter")
    W, D = 3.2, 2.4
    for x in (-W / 2, W / 2):
        for (y, h) in ((-D / 2, 2.5), (D / 2, 2.1)):
            m.box((0.14, 0.14, h), (x, y, h / 2), "new_wood", top_m="new_end")
        m.board((x, -D / 2 - 0.1, 2.45), (x, D / 2 + 0.1, 2.05), 0.12, 0.16, "new_wood2", up=(1, 0, 0))
        m.board((x, -D / 2 + 0.05, 1.9), (x, -D / 2 + 0.6, 2.38), 0.08, 0.08, "new_wood", up=(1, 0, 0))
    m.board((-W / 2 - 0.1, -D / 2, 2.42), (W / 2 + 0.1, -D / 2, 2.42), 0.14, 0.16, "new_wood2")
    m.board((-W / 2 - 0.1, D / 2, 2.02), (W / 2 + 0.1, D / 2, 2.02), 0.14, 0.16, "new_wood2")
    shed_roof(m, -W / 2, W / 2, -D / 2, D / 2, 2.6, 2.2)
    # back wall half-boarded, a tool rack, sawdust, and the bench itself under it
    k = 0
    x = -W / 2
    while x < W / 2 - 0.05:
        m.box((0.24, 0.03, 1.4), (x + 0.12, D / 2 + 0.05, 0.75), ("new_wood", "new_wood2")[k % 2])
        x += 0.25
        k += 1
    m.box((1.2, 0.05, 0.08), (0.8, D / 2 - 0.02, 1.6), "old_wood2")
    for k2 in range(3):
        m.box((0.03, 0.04, 0.45), (0.45 + k2 * 0.3, D / 2 - 0.05, 1.35), ("steel", "walnut", "steel")[k2])
    # the saw bench itself (saw_bench.glb) stands under it at the spot 'bench'
    m.mound((2.0, 1.4, 0.06), (0, -0.1, 0), "sack", seed=6, seg=9, rings=2)
    m.col((0.14, 0.14, 2.5), (-W / 2, -D / 2, 1.25))
    m.col((0.14, 0.14, 2.5), (W / 2, -D / 2, 1.25))
    m.col((W, 0.1, 1.4), (0, D / 2 + 0.05, 0.75))
    m.anchor("bench", (0, -0.1, 0))
    m.save()


def hand_pump():
    m = P.Model("hand_pump")
    # a cast-iron pitcher pump on a stone plinth with a wooden trough spout
    m.box((0.7, 0.7, 0.35), (0, 0, 0.175), "stone", top_m="stone3", jitter=0.02)
    m.cyl(0.08, 0.09, 0.75, (0, 0.05, 0.35), "cast_iron", seg=10)
    m.cyl(0.11, 0.1, 0.14, (0, 0.05, 1.08), "cast_iron2", seg=10)
    m.cyl(0.07, 0.0, 0.06, (0, 0.05, 1.22), "cast_iron", seg=10)
    m.board((0, 0.05, 0.95), (0, -0.25, 0.88), 0.06, 0.06, "cast_iron")
    m.cyl(0.035, 0.03, 0.06, (0, -0.27, 0.82), "cast_iron", seg=8)
    m.part("handle", origin=(0, 0.12, 1.16))
    m.board((0, 0.12, 1.16), (0, 0.75, 1.42), 0.04, 0.04, "cast_iron")
    m.cyl(0.022, 0.022, 0.18, (0, 0.73, 1.38), "walnut", seg=6, rot=(0, 90, 0))
    m.part("body")
    m.cyl(0.02, 0.02, 0.2, (0, 0.12, 1.06), "cast_iron2", seg=6)
    m.box((0.3, 0.6, 0.18), (0, -0.5, 0.09), "old_wood2", top_m="water")              # little trough under the spout
    m.col((0.7, 0.7, 1.2), (0, 0, 0.6))
    m.anchor("use", (0, 0.0, 0.0))
    m.save()


def silo_feeder():
    m = P.Model("silo_feeder")
    R, H = 1.3, 5.2
    m.cyl(R + 0.15, R + 0.15, 0.3, (0, 0, 0), "stone", seg=14, cap_m="stone3")
    m.cyl(R, R, H, (0, 0, 0.3), "galv", seg=14, cap_m="galv2")
    for k in range(6):
        m.ring(R + 0.01, 0.018, (0, 0, 0.9 + k * 0.8), "galv2", seg=14, tseg=3, rot=(90, 0, 0))
    m.cyl(R + 0.08, 0.15, 1.0, (0, 0, H + 0.3), "barn_roof", seg=14)
    m.cyl(0.16, 0.12, 0.25, (0, 0, H + 1.28), "galv2", seg=8)
    # ladder up the side, a hopper and chute down to a trough
    for x in (-0.2, 0.2):
        m.box((0.04, 0.04, H + 0.2), (x, -R - 0.12, (H + 0.2) / 2 + 0.3), "iron")
    for k in range(int(H / 0.35)):
        m.box((0.4, 0.03, 0.03), (0, -R - 0.12, 0.6 + k * 0.35), "iron")
    m.board((R * 0.7, -R * 0.7, 1.2), (R + 0.9, -R - 0.6, 0.55), 0.3, 0.06, "galv2", up=(0, 0, 1))
    m.box((1.8, 0.5, 0.4), (R + 1.0, -R - 0.9, 0.2), "old_wood2", top_m="straw2")
    ranch_small.text_mesh(m, "FEED", 0.42, (0, -R - 0.02, 3.6), "barn_red", depth=0.02)
    m.col((2 * R, 2 * R, H), (0, 0, H / 2))
    m.anchor("fill", (0, -R - 0.6, 0))
    m.save()


def feed_mill():
    m = P.Model("feed_mill")
    # a hand-cranked grist mill under a little roof: hopper, two stones, a flywheel crank, sacks
    W, D = 2.2, 1.8
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            m.box((0.12, 0.12, 2.2), (x, y, 1.1), "old_wood", top_m="old_dark")
    for side in (-1, 1):
        q = [(-W / 2 - 0.25, side * (D / 2 + 0.25), 2.15), (W / 2 + 0.25, side * (D / 2 + 0.25), 2.15), (W / 2 + 0.25, 0, 2.7), (-W / 2 - 0.25, 0, 2.7)]
        if side > 0:
            q = [q[1], q[0], q[3], q[2]]
        m.slab(q, 0.04, "shingle" if side < 0 else "shingle2", side_m="old_dark", bot_m="old_wood2")
    m.box((1.0, 0.8, 0.7), (0, 0, 0.35), "old_wood2", jitter=0.004)
    m.cyl(0.38, 0.38, 0.12, (0, 0, 0.7), "stone", seg=12)
    m.cyl(0.36, 0.36, 0.12, (0, 0, 0.83), "stone3", seg=12)
    m.cyl(0.3, 0.12, 0.4, (0, 0, 1.0), "old_wood", seg=8)
    m.part("crank", origin=(0.6, 0, 0.9))
    m.ring(0.35, 0.03, (0.6, 0, 0.9), "cast_iron", seg=12, tseg=4, rot=(0, 0, 90))
    for k in range(4):
        a = math.radians(45 * k)
        m.board((0.6, math.cos(a) * 0.33, 0.9 + math.sin(a) * 0.33), (0.6, -math.cos(a) * 0.33, 0.9 - math.sin(a) * 0.33), 0.025, 0.025, "cast_iron")
    m.board((0.62, 0.3, 0.9), (0.75, 0.3, 0.9), 0.04, 0.04, "walnut")
    m.part("body")
    m.board((-0.5, 0.0, 0.5), (-0.8, 0.0, 0.25), 0.15, 0.03, "old_wood2", up=(0, 0, 1))
    sack_geo(m, (-0.85, -0.4, 0.0), (0, 0, 70))
    sack_geo(m, (-0.85, 0.35, 0.0), (0, 0, 100))
    m.col((1.0, 0.8, 1.2), (0, 0, 0.6))
    m.anchor("use", (0, -1.1, 0))
    m.save()


def smokehouse():
    m = P.Model("smokehouse")
    W, D, H = 2.2, 2.2, 2.3
    # stone lower course, plank walls, a tin gable roof with a smoke vent cap, a hasp door
    m.box((W, D, 0.5), (0, 0, 0.25), "stone", top_m="stone3", jitter=0.03)
    for (y, out) in ((-D / 2, -1), (D / 2, 1)):
        x = -W / 2
        k = 0
        while x < W / 2 - 0.02:
            if not (out < 0 and -0.45 < x + 0.12 < 0.45):
                m.box((0.24, 0.04, H - 0.5), (x + 0.12, y, 0.5 + (H - 0.5) / 2), ("old_wood", "old_wood3", "old_wood2")[k % 3], jitter=0.003)
            x += 0.25
            k += 1
    for (x, out) in ((-W / 2, -1), (W / 2, 1)):
        y = -D / 2
        k = 0
        while y < D / 2 - 0.02:
            yc = y + 0.12
            top = H + 0.9 * (1 - abs(yc) / (D / 2)) - 0.05
            m.box((0.04, 0.24, top - 0.5), (x, yc, 0.5 + (top - 0.5) / 2), ("old_wood2", "old_wood")[k % 2], jitter=0.003)
            y += 0.25
            k += 1
    for side in (-1, 1):
        q = [(-W / 2 - 0.3, side * (D / 2 + 0.3), H - 0.15), (W / 2 + 0.3, side * (D / 2 + 0.3), H - 0.15), (W / 2 + 0.3, 0, H + 0.95), (-W / 2 - 0.3, 0, H + 0.95)]
        if side > 0:
            q = [q[1], q[0], q[3], q[2]]
        m.slab(q, 0.04, "tin_rust", side_m="rust", bot_m="old_dark")
    m.box((0.5, 0.5, 0.35), (0, 0, H + 1.05), "old_wood2")
    for side in (-1, 1):
        m.slab([(-0.4, side * 0.4, H + 1.2), (0.4, side * 0.4, H + 1.2), (0.4, 0, H + 1.4), (-0.4, 0, H + 1.4)][:: (1 if side < 0 else -1)], 0.03, "tin_rust", side_m="rust")
    m.box((0.9, 0.05, 1.7), (0, -D / 2 - 0.02, 0.5 + 0.85), "old_dark")
    for z in (0.75, 1.9):
        m.box((0.85, 0.06, 0.12), (0, -D / 2 - 0.05, z), "old_wood2")
    m.box((0.12, 0.08, 0.06), (0.35, -D / 2 - 0.08, 1.35), "iron")
    m.col((W, D, H), (0, 0, H / 2))
    m.anchor("door", (0, -D / 2 - 0.8, 0))
    m.save()


def beehive():
    m = P.Model("beehive_stand")
    # a stand with two painted box hives (stacked supers, landing boards, telescoping lids)
    m.box((1.6, 0.6, 0.06), (0, 0, 0.42), "old_wood2")
    for x in (-0.7, 0.7):
        for y in (-0.22, 0.22):
            m.box((0.08, 0.08, 0.42), (x, y, 0.21), "old_wood")
    for (x, cols) in ((-0.4, ("paint_cream", "fabric_mustard", "paint_cream")), (0.4, ("paint_blue", "paint_cream", "paint_blue"))):
        z = 0.45
        for k, c in enumerate(cols):
            h = 0.24 if k == 0 else 0.17
            m.box((0.5, 0.42, h), (x, 0, z + h / 2), c, jitter=0.002)
            z += h + 0.005
        m.box((0.56, 0.48, 0.07), (x, 0, z + 0.035), "tin")
        m.box((0.4, 0.12, 0.02), (x, -0.27, 0.46), "old_wood3")
        m.box((0.3, 0.012, 0.025), (x, -0.211, 0.49), "hole")
    m.save()


def honey_jar():
    m = P.Model("honey_jar")
    m.cyl(0.05, 0.048, 0.1, (0, 0, 0), "honey", seg=10, cap_m="honey")
    m.cyl(0.052, 0.052, 0.02, (0, 0, 0.1), "brass", seg=10)
    m.cyl(0.06, 0.03, 0.03, (0, 0, 0.12), "fabric_cream", seg=10)
    m.ring(0.053, 0.004, (0, 0, 0.115), "twine", seg=10, tseg=3, rot=(90, 0, 0))
    m.box((0.05, 0.004, 0.04), (0, -0.05, 0.05), "paper_light")
    m.save()


def cheese_wheel():
    m = P.Model("cheese_wheel")
    m.cyl(0.18, 0.18, 0.1, (0, 0, 0), "fabric_mustard", seg=14, cap_m="honey")
    m.cyl(0.183, 0.183, 0.012, (0, 0, 0.045), "maple2", seg=14)
    m.save()


def cheese_press():
    m = P.Model("cheese_press")
    m.box((0.7, 0.45, 0.06), (0, 0, 0.62), "maple2")
    for x in (-0.3, 0.3):
        for y in (-0.18, 0.18):
            m.box((0.06, 0.06, 0.6), (x, y, 0.3), "walnut")
    for x in (-0.25, 0.25):
        m.box((0.06, 0.06, 0.75), (x, 0, 1.0), "walnut2")
    m.box((0.62, 0.1, 0.1), (0, 0, 1.38), "walnut")
    m.cyl(0.02, 0.02, 0.5, (0, 0, 0.92), "steel2", seg=6)
    m.cyl(0.14, 0.14, 0.04, (0, 0, 0.98), "walnut2", seg=10)
    m.cyl(0.16, 0.16, 0.22, (0, 0, 0.65), "maple", seg=12)
    m.board((-0.18, 0, 1.47), (0.18, 0, 1.47), 0.03, 0.03, "cast_iron")
    m.anchor("use", (0, -0.6, 0))
    m.save()


def cheese_rack():
    m = P.Model("cheese_rack")
    W, D, H = 1.2, 0.45, 1.6
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            m.box((0.05, 0.05, H), (x, y, H / 2), "walnut")
    for z in (0.3, 0.75, 1.2):
        for k in range(4):
            m.box((W, 0.08, 0.025), (0, -D / 2 + 0.06 + k * 0.11, z), "maple2")
        for x in (-0.35, 0.0, 0.35):
            if not (z > 1 and x > 0.2):
                m.cyl(0.16, 0.16, 0.1, (x, 0, z + 0.013), "fabric_mustard", seg=12, cap_m="honey")
    m.save()


def chainsaw():
    m = P.Model("chainsaw")
    # orange body, rear handle, wrap handle, chain bar along +Z (front), lying on its side? no: standing on its foot
    m.box((0.14, 0.32, 0.2), (0, 0.05, 0.12), "fabric_mustard", jitter=0.002)
    m.box((0.12, 0.1, 0.12), (0, 0.28, 0.15), "cast_iron")
    m.board((0, 0.22, 0.24), (0, 0.4, 0.24), 0.04, 0.04, "cast_iron")
    m.ring(0.12, 0.016, (0.0, -0.02, 0.2), "cast_iron", seg=10, tseg=4, rot=(0, 90, 0), arc=200)
    m.box((0.02, 0.5, 0.08), (0.05, -0.33, 0.12), "steel")
    m.cyl(0.04, 0.04, 0.022, (0.04, -0.58, 0.12), "steel", rot=(0, 90, 0), seg=10)
    m.box((0.024, 0.5, 0.012), (0.05, -0.33, 0.165), "steel2")
    m.box((0.024, 0.5, 0.012), (0.05, -0.33, 0.075), "steel2")
    m.box((0.015, 0.12, 0.06), (-0.075, 0.04, 0.12), "cast_iron")
    m.box((0.04, 0.08, 0.04), (0, 0.1, 0.235), "paint_cream")
    m.save()


ALL = {f.__name__: f for f in (saw_bench_shelter, hand_pump, silo_feeder, feed_mill, smokehouse, beehive, honey_jar,
                               cheese_wheel, cheese_press, cheese_rack, chainsaw)}

if __name__ == "__main__":
    P.reset()
    want = [a for a in P.args() if not a.startswith("--")] or list(ALL.keys())
    for nm in want:
        ALL[nm]()
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for key in list(P.REG.keys()):
            if key != "tmp_sb":
                P.pics(key, cam)
