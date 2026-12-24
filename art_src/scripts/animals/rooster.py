# The ranch rooster: the hen's anatomy, taller and prouder (longer shanks with spurs, a longer upright neck),
# a big five-point comb, long wattles, orange-gold hackles and saddle, black breast, and the black-green tail
# with its sickle feathers arching over and down.
# Rebuild + pictures:   tools/art_animal_build.sh rooster
# Writes assets/models/toon/ranch/rooster.glb (same bones and clips as the hen). Coats: red (the file), white, black.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B
from hen import HEN

K = 1.13                         # overall size against the hen


def grow(p):
    """Hen point -> rooster point: bigger, shanks 25 mm longer, the neck and head lifted 22 mm."""
    x, y, z = p
    leg = 0.025 * min(1.0, max(0.0, (z - 0.02) / 0.07))           # everything above the ankle rides higher
    neck = 0.022 * min(1.0, max(0.0, (z - 0.27) / 0.09)) if y < -0.085 else 0.0
    return (x * K, y * K + neck * 0.15, z * K + leg + neck)


R = B.remap(HEN, grow, K, "rooster")
R["palette"] = {"coat": "#7a2a1a", "speck": "#69231a", "light": "#d47f2a", "dark": "#1c2321", "beak": "#d6ae58",
                "leg": "#d6ad46", "comb": "#c82f26", "eye": "#c9742a", "pupil": "#120d0b"}
R["coats"] = {
    "white": {"coat": "#efe9dc", "speck": "#e0d9ca", "light": "#f6f0e2", "dark": "#d8d1c2", "beak": "#e3c66e", "leg": "#e3c35c"},
    "black": {"coat": "#202226", "speck": "#253129", "light": "#2e3a33", "dark": "#151a18", "beak": "#4a4442", "leg": "#3d3a3c"},
}
R["paint"] = [
    (7, 11, ["spine", 0, 1, 2, 3, 4, "belly"], "light"),      # hackles over the whole neck
    (6, 6, ["spine", 0, 1, 2], "light"),
    (1, 3, ["spine", 0], "light"),                             # saddle hackles in front of the tail
    (4, 7, ["belly", 4, 3], "dark"),                           # black breast
    (2, 3, ["belly", 4], "dark"),
    (12, 13, [3, 4, "belly"], "comb"),
]
R["rump_mat"] = "dark"
HX = 0.0030
# comb and wattles drawn on the hen's head (hen coordinates), carried over by grow()
COMB = [(HX, -0.179, 0.380), (HX, -0.183, 0.396), (HX, -0.178, 0.414), (HX, -0.170, 0.406), (HX, -0.163, 0.428),
        (HX, -0.154, 0.410), (HX, -0.145, 0.432), (HX, -0.136, 0.411), (HX, -0.127, 0.427), (HX, -0.120, 0.405),
        (HX, -0.107, 0.413), (HX, -0.104, 0.395), (HX, -0.118, 0.388), (HX, -0.150, 0.394)]
WATTLE = [(0.0055, -0.181, 0.368), (0.0055, -0.186, 0.350), (0.0055, -0.182, 0.330), (0.0055, -0.173, 0.324),
          (0.0055, -0.166, 0.336), (0.0055, -0.167, 0.356), (0.0055, -0.171, 0.366)]
R["plates"] = [p for p in R["plates"] if p["mat"] != "comb"] + [
    {"pts": [grow(q) for q in COMB], "n": (1, 0, 0), "th": 0.0068, "bulge": 0.002, "mat": "comb", "wt": {"Head": 1}},
    {"pair": True, "pts": [grow(q) for q in WATTLE], "n": (1, 0, 0), "th": 0.0045, "bulge": 0.002, "mat": "comb", "wt": {"Head": 1}},
]
# tail: an upright tent of black-green feathers, coverts in the saddle colour, and the sickles
R["feathers"] = (B.tent((0.030, 0.158, 0.344), 4, 0.14, 0.036, (40, 74), 16, splay=0.04, mat="dark",
                        Ls=[0.120, 0.138, 0.150, 0.140])
                 + B.tent((0.036, 0.128, 0.360), 3, 0.08, 0.036, (16, 34), 24, splay=0.0, mat="light",
                          Ls=[0.080, 0.090, 0.084]))


def sickle(x0, pts, w):
    out = []
    n = len(pts)
    for i, (y, z) in enumerate(pts):
        u = i / (n - 1)
        out.append({"p": (x0 + 0.010 * u, y, z), "rf": w * (1.0 - 0.55 * u) if i < n - 1 else 0.0, "rs": 0.0035 if i < n - 1 else 0.0,
                    "wt": {"Tail1": 1}})
    return {"pair": True, "sides": 4, "mats": ["dark"], "pts": out}


R["tubes"] = [
    sickle(0.016, [(0.160, 0.352), (0.188, 0.430), (0.232, 0.486), (0.290, 0.500), (0.336, 0.470), (0.360, 0.414), (0.366, 0.360)], 0.013),
    sickle(0.022, [(0.164, 0.346), (0.196, 0.410), (0.240, 0.452), (0.286, 0.458), (0.318, 0.430), (0.334, 0.384), (0.336, 0.338)], 0.011),
    # spurs: short horn points on the back of the shank
    {"pair": True, "sides": 4, "mats": ["leg"], "pts": [
        {"p": (0.047, 0.020, 0.062), "rf": 0.0045, "rs": 0.0045, "wt": {"Shank.L": 1}, "t": (0.0, 1.0, 0.1)},
        {"p": (0.047, 0.034, 0.063), "rf": 0.0, "rs": 0.0, "wt": {"Shank.L": 1}}]},
]
R["lineup"] = [("assets/models/toon/ranch/hen.glb", 0.418, 0.55), ("assets/models/toon/ranch/goat.glb", 1.233, 1.45), ("shiba", 0.8, -1.0)]
R["lineup_cam"] = (0.1, 0.55, 11.0)
A = R["anim"]
A["rest"]["down"] = 0.138
A["death"]["down"] = 0.128
A["walk"]["frames"] = 18
A["eat"]["pitch"] = 0.58
A["eat"]["reach"] = 0.045

if __name__ == "__main__":
    B.run(R)
