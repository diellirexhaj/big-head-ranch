# The two MUST trailers with a ramp that folds: the Bramble Stockman (stock trailer: 2 cows or horses, 4 small
# animals) and the Timberline Flatdeck (flat trailer: 12 slots, 8 logs lying long). Fictional brands. Blender 5.2:
#   blender -b -P art_src/scripts/props/trailers.py -- [--pics]
# Out: assets/models/full/art/trailer_stock.glb (+ _ramp_down), trailer_flat.glb (+ _ramp_down).
# Origin: on the ground under the middle of the tandem axles; the tongue (hitch) points to +Z in Godot (-Y here).
# Node `ramp` pivots on its hinge at the rear deck edge: turn it about X to lower it (angles in the manifest).
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
P.NO_COLLIDERS = True        # carried / towed: the game gives these their own physics
from mathutils import Vector

WHEEL_R = 0.34


def wheel(m, x, y, side):
    """A trailer wheel: tyre (12-sided), steel rim with hub, standing in the YZ plane at (x, y)."""
    with m.at((x, y, WHEEL_R), (0, 90, 0)):
        m.cyl(WHEEL_R, WHEEL_R, 0.2, (0, 0, -0.1), "iron", seg=12, cap_m="iron2", bot_m="iron2")
        m.cyl(WHEEL_R * 0.62, WHEEL_R * 0.62, 0.012, (0, 0, side * 0.1 - (0.012 if side < 0 else 0)), "galv", seg=10)
        m.cyl(0.07, 0.06, 0.04, (0, 0, side * 0.1 + (0.0 if side > 0 else -0.04)), "steel2", seg=6)


def chassis(m, L, W, deck_z, axles=(-0.45, 0.45), tongue=1.5, frame="iron"):
    hw = W / 2
    y0, y1 = -L / 2, L / 2                     # front (-y), rear (+y)
    # main rails and cross members
    for x in (-hw + 0.12, hw - 0.12):
        m.board((x, y0, deck_z - 0.1), (x, y1, deck_z - 0.1), 0.1, 0.16, frame)
    k = 0
    y = y0
    while y <= y1 + 0.01:
        m.board((-hw + 0.05, y, deck_z - 0.08), (hw - 0.05, y, deck_z - 0.08), 0.07, 0.1, frame)
        y += 0.6
    # A-frame tongue to the coupler
    tip = (0.0, y0 - tongue, deck_z - 0.04)
    for x in (-hw + 0.15, hw - 0.15):
        m.board((x, y0 + 0.3, deck_z - 0.12), tip, 0.09, 0.12, frame, up=(0, 0, 1))
    m.box((0.14, 0.32, 0.1), (0.0, tip[1] + 0.12, tip[2]), "iron2")
    m.cyl(0.07, 0.06, 0.06, (0.0, tip[1] - 0.02, tip[2] - 0.08), "iron", seg=8)
    # jack stand with a small wheel
    jy = tip[1] + 0.55
    m.box((0.08, 0.08, deck_z + 0.25), (0.25, jy, (deck_z + 0.25) / 2 + 0.06), "iron2")
    m.cyl(0.02, 0.02, 0.18, (0.25, jy, deck_z + 0.3), "iron", seg=5, rot=(0, 90, 0))
    with m.at((0.25, jy, 0.08), (0, 90, 0)):
        m.cyl(0.08, 0.08, 0.06, (0, 0, -0.03), "iron", seg=8)
    # safety chains
    for x in (-0.12, 0.12):
        m.board((x, tip[1] + 0.3, tip[2] - 0.05), (x * 1.4, tip[1] + 0.05, tip[2] - 0.25), 0.02, 0.02, "steel2")
    # axles, springs, wheels, fenders
    for ay in axles:
        m.board((-hw - 0.05, ay, WHEEL_R), (hw + 0.05, ay, WHEEL_R), 0.07, 0.07, "iron")
        for s in (-1, 1):
            wheel(m, s * (hw + 0.08), ay, s)
            m.box((0.08, 0.9, 0.06), (s * (hw - 0.12), ay, deck_z - 0.22), "steel2")
    for s in (-1, 1):
        fy0, fy1 = axles[0] - WHEEL_R - 0.12, axles[-1] + WHEEL_R + 0.12
        m.slab([(s * (hw + 0.2), fy0, WHEEL_R * 2 + 0.08), (s * (hw + 0.2), fy1, WHEEL_R * 2 + 0.08), (s * (hw - 0.02), fy1, WHEEL_R * 2 + 0.08), (s * (hw - 0.02), fy0, WHEEL_R * 2 + 0.08)][:: (1 if s < 0 else -1)],
               0.03, "iron2")
    # lights at the rear corners
    for s in (-1, 1):
        m.box((0.14, 0.04, 0.08), (s * (hw - 0.12), y1 + 0.04, deck_z - 0.12), "red")
    return tip


def brand_plate(m, text, at, w, h, rot=(90, 0, 0)):
    with m.at(at):
        m.box((w, 0.02, h), (0, 0, 0), "paint_cream")
    try:
        import ranch_small
        ranch_small.text_mesh(m, text, h * 0.62, (at[0], at[1] - 0.012, at[2] - h * 0.04), "ink", depth=0.008, rot=rot)
    except Exception as e:
        print("[prop] no letters:", e)


def stock_trailer(name, ramp_down, L=4.4, axles=(-0.45, 0.45), brand="BRAMBLE"):
    m = P.Model(name)
    W, deck = 2.0 if L < 5 else 2.2, 0.46
    hw = W / 2
    H = 1.8                                    # side height above the deck
    y0, y1 = -L / 2, L / 2
    tip = chassis(m, L, W, deck, axles=axles)
    # floor: rubber-matted planks
    for k in range(10):
        x = -hw + 0.1 + (k + 0.5) * (W - 0.2) / 10
        m.board((x, y0 + 0.05, deck), (x, y1 - 0.05, deck), (W - 0.2) / 10 - 0.01, 0.04, ("old_wood", "old_wood2")[k % 2])
    # corner and side posts, top rails, horizontal slats with gaps, green kick panels
    posts = [y0 + (y1 - y0) * k / max(4, round(L / 1.1)) for k in range(max(4, round(L / 1.1)) + 1)]
    for x in (-hw, hw):
        for y in posts:
            m.box((0.07, 0.07, H), (x, y, deck + H / 2), "galv2")
        m.box((0.08, L, 0.07), (x, 0, deck + H), "galv2")
        m.box((0.04, L, 0.6), (x, 0, deck + 0.32), "paint_green")
        for k in range(4):
            z = deck + 0.75 + k * 0.27
            m.box((0.035, L - 0.02, 0.12), (x, 0, z), "galv")
    # front wall: solid with a little window grid
    m.box((W, 0.05, H), (0, y0, deck + H / 2), "galv", jitter=0.002)
    m.box((W + 0.02, 0.06, 0.6), (0, y0 - 0.01, deck + 0.32), "paint_green")
    for k in range(4):
        m.box((W - 0.4, 0.06, 0.04), (0, y0 - 0.01, deck + 1.0 + k * 0.18), "galv2")
    # roof with a small curve
    for s in (-1, 1):
        m.slab([(s * (hw + 0.05), y0 - 0.05, deck + H + 0.03), (s * (hw + 0.05), y1 + 0.05, deck + H + 0.03),
                (0.0, y1 + 0.05, deck + H + 0.18), (0.0, y0 - 0.05, deck + H + 0.18)][:: (-1 if s < 0 else 1)], 0.025, "galv", side_m="galv2", bot_m="galv2")
    # brand plate on the front
    brand_plate(m, brand, (0.0, y0 - 0.04, deck + 1.55), 1.0 if len(brand) < 9 else 1.5, 0.2)
    # the rear ramp gate (part 'ramp', pivot on the hinge at the rear deck edge)
    m.part("ramp", origin=(0.0, y1 + 0.03, deck))
    with m.at((0.0, y1 + 0.03, deck), (-104, 0, 0) if ramp_down else (0, 0, 0)):
        rh = H - 0.06
        m.box((W - 0.06, 0.06, rh), (0, 0, rh / 2), "galv", jitter=0.002)
        m.box((W - 0.04, 0.07, 0.5), (0, 0.005, 0.28), "paint_green")
        for k in range(6):
            m.box((W - 0.2, 0.04, 0.04), (0, -0.05, 0.22 + k * 0.26), "galv2")         # cleats on the inside face
        for s in (-1, 1):
            m.box((0.06, 0.08, rh), (s * (W / 2 - 0.06), 0.01, rh / 2), "galv2")
            m.box((0.1, 0.1, 0.06), (s * (W / 2 - 0.12), 0.06, rh - 0.12), "iron")      # latches
    m.part("body")
    m.col((W, L, deck), (0, 0, deck / 2))
    m.col((0.1, L, H), (-hw, 0, deck + H / 2))
    m.col((0.1, L, H), (hw, 0, deck + H / 2))
    m.col((W, 0.1, H), (0, y0, deck + H / 2))
    m.anchor("hitch", tip)
    m.anchor("ramp_foot", (0.0, y1 + 1.75 if True else 0, 0.0))
    m.anchor("pen_middle", (0.0, 0.0, deck))
    m.save()
    return m


def flat_trailer(name, ramp_down):
    m = P.Model(name)
    L, W, deck = 5.2, 2.2, 0.6
    hw = W / 2
    y0, y1 = -L / 2, L / 2
    tip = chassis(m, L, W, deck, axles=(-0.1, 0.8), tongue=1.6)
    # deck boards along the length, steel edge rails with stake pockets
    for k in range(11):
        x = -hw + (k + 0.5) * W / 11
        m.board((x, y0, deck + 0.02), (x, y1, deck + 0.02), W / 11 - 0.012, 0.05, ("new_wood2", "old_wood3", "new_wood")[k % 3], end_m="log_end", jitter=0.003)
    for x in (-hw, hw):
        m.box((0.08, L, 0.14), (x, 0, deck - 0.02), "iron")
        y = y0 + 0.4
        while y < y1 - 0.3:
            m.box((0.1, 0.1, 0.1), (x * 1.03, y, deck - 0.02), "iron2")
            y += 0.9
    m.box((W, 0.1, 0.14), (0, y0, deck - 0.02), "iron")
    # a few wooden stakes standing in the pockets, a headboard rail at the front
    for (x, y) in ((-hw * 1.03, y0 + 0.4), (hw * 1.03, y0 + 0.4), (-hw * 1.03, y0 + 2.2), (hw * 1.03, y0 + 2.2)):
        m.box((0.07, 0.07, 0.9), (x, y, deck + 0.45), "old_wood", top_m="log_end")
    for z in (0.35, 0.75, 1.05):
        m.box((W - 0.1, 0.06, 0.06), (0, y0 + 0.05, deck + z), "iron2")
    for x in (-hw + 0.1, hw - 0.1, 0.0):
        m.box((0.07, 0.07, 1.08), (x, y0 + 0.05, deck + 0.54), "iron")
    m.box((W - 0.2, 0.03, 0.2), (0, y0 + 0.02, deck + 0.85), "red")
    brand_plate(m, "TIMBERLINE", (0.0, y0 - 0.01, deck + 0.58), 1.2, 0.18)
    # dovetail ramps at the rear (part 'ramp', both leaves, pivot on the rear deck edge)
    m.part("ramp", origin=(0.0, y1 + 0.02, deck + 0.04))
    with m.at((0.0, y1 + 0.02, deck + 0.04), (-108, 0, 0) if ramp_down else (0, 0, 0)):
        for s in (-1, 1):
            cx = s * 0.6
            m.box((0.7, 0.07, 1.6), (cx, 0, 0.8), "iron2")
            for k in range(7):
                m.box((0.66, 0.05, 0.035), (cx, -0.05, 0.12 + k * 0.22), "galv")
            for xx in (-0.33, 0.33):
                m.box((0.05, 0.1, 1.6), (cx + xx, 0, 0.8), "iron")
    m.part("body")
    m.col((W, L, deck + 0.05), (0, 0, (deck + 0.05) / 2))
    m.anchor("hitch", tip)
    m.anchor("deck_middle", (0.0, 0.0, deck + 0.07))
    m.save()
    return m


if __name__ == "__main__":
    P.reset()
    stock_trailer("trailer_stock", False)
    stock_trailer("trailer_stock_ramp_down", True)
    flat_trailer("trailer_flat", False)
    flat_trailer("trailer_flat_ramp_down", True)
    stock_trailer("trailer_big", False, L=7.2, axles=(-0.9, 0.0, 0.9), brand="LONGHORN")
    stock_trailer("trailer_big_ramp_down", True, L=7.2, axles=(-0.9, 0.0, 0.9), brand="LONGHORN")
    if "--pics" in P.args():
        cam = P.studio()
        P.person()
        for nm in ("trailer_stock", "trailer_flat", "trailer_big"):
            P.pics(nm, cam)
        P.lineup(["trailer_stock", "trailer_stock_ramp_down", "trailer_flat", "trailer_flat_ramp_down"], cam, "trailers",
                 ((0, 0.5, 1.0), 4.6), views=(("rear34", (-0.9, 1.0, 0.45)),))
