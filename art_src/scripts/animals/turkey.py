# The ranch turkey (a Bronze tom at rest, not displaying): the hen's anatomy grown big and heavy-breasted, a
# long bare neck, small bare head (blue crown, red skin), the snood over the bill, a red dewlap, the black beard
# tuft on the breast, white-barred wings and a broad closed tail carried low. Its young is the poult.
# Rebuild + pictures:   tools/art_animal_build.sh turkey
# Coats (by material name): bronze (the file), white, black.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B
from hen import HEN

K = 2.05


def grow(p):
    """Hen point -> turkey point: twice the size, legs 30 mm longer, the neck 60 mm longer."""
    x, y, z = p
    leg = 0.030 * min(1.0, max(0.0, (z - 0.02) / 0.07))
    neck = 0.060 * min(1.0, max(0.0, (z - 0.27) / 0.09)) if y < -0.085 else 0.0
    return (x * K * (1.08 if z > 0.10 else 1.0), y * K - neck * 0.25, z * K + leg + neck)


T = B.remap(HEN, grow, K, "turkey")
T["palette"] = {"coat": "#4b3a2b", "speck": "#6a4e30", "light": "#c4b8a4", "dark": "#2a221c", "beak": "#cdb79c",
                "leg": "#c9a29a", "comb": "#c4362e", "skin": "#9fb9d6", "eye": "#3a2412", "pupil": "#0d0a08"}
T["mat_names"] = dict(HEN["mat_names"], skin="Skin")
T["coat_name"] = "bronze"
T["coats"] = {
    "white": {"coat": "#efeae0", "speck": "#e3ddd0", "light": "#f8f5ee", "dark": "#d6cfc2", "beak": "#e0cdb0", "leg": "#d9b4a8"},
    "black": {"coat": "#212328", "speck": "#2c3833", "light": "#3a3e44", "dark": "#151719", "beak": "#5a4f48", "leg": "#6a5a56"},
}
T["speck"] = {"on": ["coat"], "pct": 30}
T["paint"] = [
    (9, 10, [2, 3, 4, "belly"], "comb"),                     # bare red skin down the front of the neck
    (11, 11, ["spine", 0, 1, 2, 3, 4, "belly"], "comb"),
    (12, 13, ["spine", 0, 1], "skin"),                       # blue crown
    (12, 13, [2, 3, 4, "belly"], "comb"),
    (8, 8, [3, 4, "belly"], "comb"),
]
T["rump_mat"] = "dark"
T["nose_mat"] = "comb"
T["beak"]["mat"] = "beak"
# drop the hen's comb and wattles; snood, dewlap, caruncles instead
T["plates"] = [p for p in T["plates"] if p["mat"] != "comb"]
for p in T["plates"]:
    if p["mat"] == "dark":                                 # flight feathers: white-barred
        p["mat"] = "light"
H = lambda q: grow(q)
T["plates"] += [
    {"pair": True, "pts": [H((0.006, -0.172, 0.372)), H((0.006, -0.180, 0.352)), H((0.006, -0.176, 0.318)), H((0.006, -0.164, 0.300)),
                           H((0.006, -0.152, 0.318)), H((0.006, -0.155, 0.348)), H((0.006, -0.162, 0.366))],
     "n": (1, 0, 0), "th": 0.008, "bulge": 0.004, "mat": "comb", "wt": {"Head": 1}},
]
T["tubes"] = [
    {   # the snood: from the forehead, over and down past the bill
        "sides": 5, "mats": ["comb"],
        "pts": [{"p": H((0.0, -0.178, 0.392)), "rf": 0.009, "rs": 0.008, "wt": {"Head": 1}, "t": (0.0, -0.6, 0.2)},
                {"p": H((0.0, -0.192, 0.390)), "rf": 0.008, "rs": 0.007, "wt": {"Head": 1}},
                {"p": H((0.0, -0.203, 0.374)), "rf": 0.007, "rs": 0.006, "wt": {"Head": 1}},
                {"p": H((0.0, -0.206, 0.352)), "rf": 0.0, "rs": 0.0, "wt": {"Head": 1}}]},
    {   # the beard: a black tuft hanging from the breast
        "sides": 5, "mats": ["dark"],
        "pts": [{"p": H((0.0, -0.128, 0.215)), "rf": 0.012, "rs": 0.010, "wt": {"Torso": 1}, "t": (0.0, -0.2, -1.0)},
                {"p": H((0.0, -0.132, 0.190)), "rf": 0.010, "rs": 0.008, "wt": {"Torso": 1}},
                {"p": H((0.0, -0.130, 0.160)), "rf": 0.0, "rs": 0.0, "wt": {"Torso": 1}}]},
    {   # spurs
        "pair": True, "sides": 4, "mats": ["leg"],
        "pts": [{"p": (0.090, 0.030, 0.105), "rf": 0.008, "rs": 0.008, "wt": {"Shank.L": 1}, "t": (0.0, 1.0, 0.1)},
                {"p": (0.090, 0.052, 0.107), "rf": 0.0, "rs": 0.0, "wt": {"Shank.L": 1}}]},
]
T["studs"] = [  # caruncles on the neck
    {"c": H((0.026, -0.150, 0.330)), "n": (1, -0.2, 0), "r": 0.010, "depth": 0.006, "mat": "comb", "wt": {"Neck2": 1}, "sides": 5},
    {"c": H((0.027, -0.140, 0.312)), "n": (1, 0.1, 0), "r": 0.009, "depth": 0.005, "mat": "comb", "wt": {"Neck1": 1}, "sides": 5},
]
T["eyes"][0]["rim_mat"] = "skin"
# the tail: closed and carried low, a long dark tent pointing back and a little down; coverts over its root
T["feathers"] = (B.tent((0.040, 0.270, 0.630), 5, 0.30, 0.070, (-26, 4), 16, splay=0.03, mat="dark",
                        Ls=[0.26, 0.29, 0.31, 0.30, 0.27])
                 + B.tent((0.056, 0.236, 0.656), 3, 0.15, 0.064, (2, 20), 26, splay=0.0, mat="speck", Ls=[0.15, 0.17, 0.15]))
T["lineup"] = [("assets/models/toon/ranch/hen.glb", 0.418, 0.75), ("assets/models/toon/ranch/goat.glb", 1.233, 1.8), ("shiba", 0.8, -1.1)]
T["lineup_cam"] = (0.2, 0.6, 12.0)
A = T["anim"]
A["walk"]["frames"] = 22
A["walk"]["bob_head"] = 0.05
A["rest"]["down"] = 0.250
A["death"]["down"] = 0.270
A["eat"]["reach"] = 0.10
A["eat"]["pitch"] = 0.50
TURKEY = T

if __name__ == "__main__":
    B.run(TURKEY)
