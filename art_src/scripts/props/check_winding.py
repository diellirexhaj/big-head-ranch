# Checks that every closed primitive of proplib winds its faces OUTWARD (the game culls back faces; Blender's
# Workbench pictures do not, so an inside-out shape looks fine on the sheets and wrong in the game).
# Each primitive is built alone and its signed volume must be positive.
#   blender -b -P art_src/scripts/props/check_winding.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proplib as P
from mathutils import Vector


def signed_volume(part):
    vol = 0.0
    for (idx, _m) in part.f:
        p0 = part.v[idx[0]]
        for i in range(1, len(idx) - 1):
            a, b = part.v[idx[i]], part.v[idx[i + 1]]
            vol += p0.dot(a.cross(b)) / 6.0
    return vol


CASES = {
    "box": lambda m: m.box((1, 0.5, 0.3), (0.2, 0.1, 0.3), "stone", rot=(10, 20, 30)),
    "board": lambda m: m.board((0, 0, 0), (1, 0.3, 0.4), 0.2, 0.05, "stone"),
    "log_x": lambda m: m.log((0, 0, 0), (1, 0, 0), 0.15, "log"),
    "log_y": lambda m: m.log((0, 0, 0), (0, 1, 0), 0.15, "log"),
    "log_z": lambda m: m.log((0, 0, 0), (0, 0, 1), 0.15, "log"),
    "log_skew": lambda m: m.log((0.3, -0.2, 0.1), (-0.4, 0.5, 0.9), 0.1, "log"),
    "cyl": lambda m: m.cyl(0.3, 0.2, 0.5, (0, 0, 0), "stone", rot=(30, 0, 0)),
    "cone": lambda m: m.cyl(0.3, 0.0, 0.5, (0, 0, 0), "stone"),
    "ring": lambda m: m.ring(0.3, 0.05, (0, 0, 0), "iron", rot=(20, 40, 0)),
    "rock": lambda m: m.rock((0.4, 0.3, 0.3), (0, 0, 0), "stone"),
    "mound": lambda m: m.mound((1, 0.8, 0.4), (0, 0, 0), "snow"),
    "slab": lambda m: m.slab([(0, 0, 0.1), (1, 0, 0.1), (1, 1, 0.3), (0, 1, 0.3)], 0.05, "stone"),
    "prism": lambda m: m.prism([(-0.3, 0), (0.3, 0), (0, 0.4)], 0.5, (0, 0, 0), "stone"),
    "loft": lambda m: m.loft([[(0, __import__("math").cos(a * 0.785) * 0.2, __import__("math").sin(a * 0.785) * 0.2) for a in range(8)],
                              [(1, __import__("math").cos(a * 0.785) * 0.2, __import__("math").sin(a * 0.785) * 0.2) for a in range(8)]], "sack"),
}
bad = 0
for name, fn in CASES.items():
    m = P.Model("chk_" + name)
    fn(m)
    v = signed_volume(m.parts[0])
    ok = v > 0
    bad += 0 if ok else 1
    print("[winding] %-9s volume %+.4f %s" % (name, v, "ok" if ok else "INSIDE OUT"))
print("[winding] %d primitive(s) inside out" % bad)
