# The calf, matched to the pack cow it grows into (same brown, the same pale socks and face, the same material
# names, so the cow's colour sets fit it too): long legs under a short deep body, a big broad head with a wide
# muzzle and no horns yet, ears out to the side, a thin tail with a tuft down to the hocks.
# Built on the goat's frame (both are cloven-hoofed with the same joints), then made bovine by the numbers below.
# Rebuild + pictures:   tools/art_animal_build.sh cow_young     -> assets/models/toon/ranch/cow_young.glb
import sys, os, math, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from goat import GOAT

ALL = ["spine", 0, 1, 2, 3, 4, "belly"]
C = copy.deepcopy(GOAT)
C["name"] = "cow_young"
# the pack cow's own colours (measured from assets/models/toon/animals/cow.glb)
C["palette"] = {"coat": "#7a5328", "dark": "#5e3e1e", "light": "#a99a85", "horn": "#9c9268",
                "hoof": "#5a4630", "muzzle": "#9e6a48", "eye": "#1c1410", "pupil": "#0a0806"}
C["mat_names"] = {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "horn": "Horns", "hoof": "Hooves",
                  "muzzle": "Muzzle", "eye": "Eye_White", "pupil": "Eye_Black"}
C["coat_name"] = "brown"
C["coats"] = {
    "black": {"coat": "#262524", "dark": "#1c1b1a", "light": "#2e2d2b", "muzzle": "#3e3632"},
    "red": {"coat": "#8a3c20", "dark": "#6a2c16", "light": "#e6ddcf", "muzzle": "#d6a68e"},
    "cream": {"coat": "#ddd0b6", "dark": "#cfc0a2", "light": "#ece4d4", "muzzle": "#d6b49c"},
}
def S(top, bot, w, wt, pear=0.0, e=2.2):
    """A spine station from a side photo: its top point and its under point (y, z), and the half width."""
    dy, dz = top[0] - bot[0], top[1] - bot[1]
    return {"c": ((top[0] + bot[0]) * 0.5, (top[1] + bot[1]) * 0.5), "tilt": math.degrees(math.atan2(dy, dz)),
            "hh": math.hypot(dy, dz) * 0.5, "w": w, "pear": pear, "e": e, "wt": wt}


# a calf's side outline, rump -> nose: level back, deep chest, the neck going forward, the head hanging from it
C["trunk"] = [
    S((0.445, 0.842), (0.458, 0.716), 0.058, {"Back": 1}),
    S((0.420, 0.860), (0.440, 0.604), 0.128, {"Back": 1}, -0.06),
    S((0.330, 0.870), (0.336, 0.522), 0.172, {"Back": 1}, -0.04, 2.3),
    S((0.190, 0.860), (0.190, 0.482), 0.190, {"Back": 0.7, "Torso": 0.3}, 0.08),
    S((0.030, 0.852), (0.030, 0.458), 0.200, {"Back": 0.4, "Torso": 0.6}, 0.12),
    S((-0.110, 0.860), (-0.110, 0.466), 0.194, {"Back": 0.15, "Torso": 0.85}, 0.08),
    S((-0.240, 0.874), (-0.235, 0.492), 0.172, {"Torso": 1}, 0.02, 2.3),
    S((-0.330, 0.882), (-0.322, 0.516), 0.146, {"Torso": 1}),
    S((-0.400, 0.880), (-0.392, 0.566), 0.118, {"Torso": 0.6, "Neck1": 0.4}),
    S((-0.468, 0.888), (-0.470, 0.642), 0.096, {"Neck1": 0.5, "Neck2": 0.5}),
    S((-0.532, 0.906), (-0.544, 0.700), 0.084, {"Neck2": 1}),
    S((-0.575, 0.936), (-0.604, 0.744), 0.090, {"Neck2": 0.5, "Head": 0.5}),
    S((-0.618, 0.948), (-0.658, 0.758), 0.098, {"Head": 1}, 0.0, 2.4),
    S((-0.680, 0.912), (-0.702, 0.752), 0.084, {"Head": 1}, 0.0, 2.4),
    S((-0.740, 0.864), (-0.746, 0.742), 0.074, {"Head": 1}, 0.0, 2.4),
    S((-0.790, 0.834), (-0.792, 0.730), 0.072, {"Head": 1}, 0.05, 2.4),
    S((-0.818, 0.818), (-0.816, 0.740), 0.058, {"Head": 1}, 0.0, 2.2),
]


def legmap(p):
    return (p[0] * 1.32, p[1], p[2] * 1.12)


C["paint"] = [
    (1, 7, ["belly"], "light"),
    (12, 14, ["spine", 0], "light"),        # pale blaze down the face
    (15, 15, ALL, "muzzle"),
]
C["rump_mat"] = "coat"
C["nose_mat"] = "muzzle"
for leg in C["legs"]:
    leg["mats"] = ["coat", "coat", "coat", "coat", "light", "light", "light", "light", "light"]
    for d in leg["pts"]:
        d["p"] = legmap(d["p"])
        d["rf"] *= 1.22
        d["rs"] *= 1.22
    leg["hoof"] = 1.30
C["legs"][0]["pts"][0]["p"] = (0.110, -0.275, 0.800)
C["legs"][1]["pts"][0]["p"] = (0.120, 0.330, 0.820)
# no horns yet (two small buds), no beard; a long thin tail with a dark tuft
buds = {"pair": True, "sides": 5, "mats": ["horn"], "pts": [            # horn buds
    {"p": (0.046, -0.600, 0.930), "rf": 0.016, "rs": 0.014, "wt": {"Head": 1}, "t": (0.3, 0.1, 1.0)},
    {"p": (0.052, -0.597, 0.950), "rf": 0.011, "rs": 0.010, "wt": {"Head": 1}},
    {"p": (0.055, -0.594, 0.962), "rf": 0.0, "rs": 0.0, "wt": {"Head": 1}}]}
C["tubes"] = [
    buds,
    {"sides": 5, "mats": ["coat", "coat", "coat", "dark", "dark"],
     "pts": [{"p": (0.0, 0.448, 0.800), "rf": 0.026, "rs": 0.024, "wt": {"Back": 1}, "t": (0.0, 0.6, -0.5)},
             {"p": (0.0, 0.470, 0.740), "rf": 0.015, "rs": 0.014, "wt": {"Back": 0.3, "Tail1": 0.7}},
             {"p": (0.0, 0.478, 0.600), "rf": 0.012, "rs": 0.011, "wt": {"Tail1": 1}},
             {"p": (0.0, 0.480, 0.480), "rf": 0.013, "rs": 0.012, "wt": {"Tail1": 1}},
             {"p": (0.0, 0.480, 0.440), "rf": 0.024, "rs": 0.022, "wt": {"Tail1": 1}},
             {"p": (0.0, 0.478, 0.380), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}}]},
]
FX, HX = GOAT["legs"][0]["pts"][2]["p"][0] * 1.32, GOAT["legs"][1]["pts"][2]["p"][0] * 1.32
bones = []
for (n, par, h, t) in GOAT["bones"]:
    if "Leg" in n or "Foot" in n:
        h, t = legmap(h), legmap(t)
        if n.startswith("FrontUpperLeg"):
            h = (h[0], h[1], 0.700)
        if n.startswith("BackLeg"):
            h = (h[0], h[1], 0.740)
    bones.append((n, par, h, t))
spine = {"Body": ((0, 0.05, 0.70), (0, 0.05, 0.80)), "Back": ((0, 0.10, 0.74), (0, 0.42, 0.78)),
         "Torso": ((0, 0.10, 0.74), (0, -0.30, 0.76)), "Neck1": ((0, -0.36, 0.74), (0, -0.47, 0.77)),
         "Neck2": ((0, -0.47, 0.77), (0, -0.585, 0.84)), "Head": ((0, -0.585, 0.84), (0, -0.815, 0.785)),
         "Ear.L": ((0.086, -0.598, 0.900), (0.236, -0.582, 0.868)), "Tail1": ((0, 0.455, 0.790), (0, 0.478, 0.390))}
C["bones"] = [(n, par, spine[n][0], spine[n][1]) if n in spine else (n, par, h, t) for (n, par, h, t) in bones]
C["ears"] = [{"base": (0.086, -0.598, 0.900), "tip": (0.236, -0.582, 0.868), "hh": 0.040, "th": 0.012, "droop": -0.006,
              "mat_out": "coat", "mat_in": "muzzle", "wt": {"Ear.L": 1}}]
C["eyes"] = [{"c": (0.0905, -0.652, 0.866), "r": 0.0200, "depth": 0.013, "pupil": "none", "wt": {"Head": 1}}]
C["studs"] = [{"c": (0.030, -0.818, 0.784), "n": (0.35, -1.0, 0.0), "r": 0.010, "depth": 0.004, "mat": "pupil", "wt": {"Head": 1}}]
C["lineup"] = [("cow", 1.55, -2.0), ("assets/models/toon/ranch/goat_young.glb", 0.624, 1.6)]
A = C["anim"]
A["walk"]["frames"] = 26
A["rest"]["down"] = 0.43
A["death"]["down"] = 0.50
A["eat"] = {"torso": 0.12, "neck1": 1.15, "neck2": 0.20, "head": -0.55}
CALF = C

if __name__ == "__main__":
    Q.run(CALF)
