# The foal, matched to the pack horse it grows into (same bay coat, black mane and tail, the same material
# names): very long legs under a short barrel, an upright short neck with a fuzzy brush of a mane, a small
# head, a short bushy tail, single hooves. Built on the goat's frame (same joints), made equine by the numbers.
# Rebuild + pictures:   tools/art_animal_build.sh horse_young     -> assets/models/toon/ranch/horse_young.glb
import sys, os, math, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from goat import GOAT

ALL = ["spine", 0, 1, 2, 3, 4, "belly"]


def S(top, bot, w, wt, pear=0.0, e=2.2):
    dy, dz = top[0] - bot[0], top[1] - bot[1]
    return {"c": ((top[0] + bot[0]) * 0.5, (top[1] + bot[1]) * 0.5), "tilt": math.degrees(math.atan2(dy, dz)),
            "hh": math.hypot(dy, dz) * 0.5, "w": w, "pear": pear, "e": e, "wt": wt}


def legmap(p):
    return (p[0] * 1.25, p[1] * 0.9, p[2] * 1.45)


F = copy.deepcopy(GOAT)
F["name"] = "horse_young"
# the pack horse's own colours (assets/models/toon/animals/horse.glb)
F["palette"] = {"coat": "#6f4b2d", "dark": "#543923", "light": "#8c6038", "hair": "#323232", "hoof": "#5f5a51",
                "muzzle": "#362e20", "eye": "#1a1410", "pupil": "#0a0806", "horn": "#5f5a51"}
F["mat_names"] = {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "hair": "Hair", "hoof": "Hooves",
                  "muzzle": "Muzzle", "eye": "Eye_White", "pupil": "Eye_Black", "horn": "Horns"}
F["coat_name"] = "bay"
F["coats"] = {"white": {"coat": "#a0a191", "dark": "#8a8a7c", "light": "#b4b4a6", "hair": "#9a8f79", "muzzle": "#887058", "hoof": "#847649"},
              "chestnut": {"coat": "#8a4a24", "dark": "#6a3818", "light": "#a8643a", "hair": "#a86a3a", "muzzle": "#4a3020"}}
F["trunk"] = [
    S((0.420, 1.060), (0.432, 0.962), 0.050, {"Back": 1}),
    S((0.400, 1.086), (0.420, 0.862), 0.112, {"Back": 1}, -0.05),
    S((0.320, 1.096), (0.330, 0.782), 0.148, {"Back": 1}, -0.04, 2.3),
    S((0.190, 1.082), (0.190, 0.738), 0.158, {"Back": 0.7, "Torso": 0.3}, 0.08),
    S((0.040, 1.072), (0.040, 0.718), 0.162, {"Back": 0.4, "Torso": 0.6}, 0.10),
    S((-0.100, 1.082), (-0.100, 0.722), 0.156, {"Back": 0.15, "Torso": 0.85}, 0.06),
    S((-0.220, 1.102), (-0.215, 0.748), 0.136, {"Torso": 1}, 0.02),
    S((-0.300, 1.124), (-0.302, 0.786), 0.112, {"Torso": 1}),
    S((-0.340, 1.180), (-0.404, 0.872), 0.092, {"Torso": 0.6, "Neck1": 0.4}),
    S((-0.372, 1.266), (-0.456, 0.996), 0.076, {"Neck1": 0.5, "Neck2": 0.5}),
    S((-0.402, 1.342), (-0.494, 1.104), 0.066, {"Neck2": 1}),
    S((-0.428, 1.400), (-0.520, 1.196), 0.060, {"Neck2": 0.5, "Head": 0.5}),
    S((-0.472, 1.424), (-0.556, 1.236), 0.070, {"Head": 1}, 0.06, 2.4),
    S((-0.548, 1.398), (-0.598, 1.232), 0.060, {"Head": 1}, 0.0, 2.4),
    S((-0.618, 1.356), (-0.646, 1.224), 0.050, {"Head": 1}, 0.0, 2.4),
    S((-0.676, 1.316), (-0.690, 1.216), 0.048, {"Head": 1}, 0.04, 2.3),
    S((-0.708, 1.292), (-0.712, 1.222), 0.042, {"Head": 1}, 0.0, 2.2),
]
F["paint"] = [(15, 15, ALL, "muzzle"), (14, 14, ["belly", 4, 3], "muzzle"), (1, 6, ["belly"], "light")]
F["rump_mat"] = "coat"
F["nose_mat"] = "muzzle"
for leg in F["legs"]:
    leg["mats"] = ["coat", "coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark"]
    for d in leg["pts"]:
        d["p"] = legmap(d["p"])
        d["rf"] *= 1.10
        d["rs"] *= 1.10
    leg["solid"] = True
    leg["hoof"] = 1.15
    leg["pts"][-1]["p"] = (leg["pts"][-1]["p"][0], leg["pts"][-1]["p"][1], 0.040)
F["legs"][0]["pts"][0]["p"] = (0.098, -0.250, 1.000)
F["legs"][1]["pts"][0]["p"] = (0.106, 0.300, 1.020)


# a short fuzzy brush of a mane along the top of the neck (a flat tube standing on the crest)
MANE = [(-0.436, 1.416), (-0.412, 1.356), (-0.382, 1.280), (-0.350, 1.196), (-0.312, 1.140), (-0.280, 1.128)]
F["tubes"] = [
    {"sides": 6, "mats": ["hair"], "cap_start": True, "tip": False,
     "pts": [{"p": (0.0, y, z), "rf": 0.024 if 0 < i < len(MANE) - 1 else 0.012, "rs": 0.013,
              "wt": {"Head": 0.5, "Neck2": 0.5} if i == 0 else ({"Neck2": 1} if i < 3 else ({"Neck1": 1} if i < 5 else {"Torso": 1}))}
             for i, (y, z) in enumerate(MANE)]},
    {"sides": 6, "mats": ["hair"],          # a short bushy tail
     "pts": [{"p": (0.0, 0.420, 1.050), "rf": 0.030, "rs": 0.026, "wt": {"Back": 1}, "t": (0.0, 0.6, -0.4)},
             {"p": (0.0, 0.458, 0.990), "rf": 0.040, "rs": 0.030, "wt": {"Back": 0.3, "Tail1": 0.7}},
             {"p": (0.0, 0.478, 0.900), "rf": 0.042, "rs": 0.030, "wt": {"Tail1": 1}},
             {"p": (0.0, 0.482, 0.820), "rf": 0.030, "rs": 0.022, "wt": {"Tail1": 1}},
             {"p": (0.0, 0.478, 0.770), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}}]},
]
F["ears"] = [{"base": (0.034, -0.458, 1.398), "tip": (0.058, -0.438, 1.512), "hh": 0.036, "th": 0.012, "droop": 0.0,
              "wide": (0.0, -1.0, 0.0), "mat_out": "coat", "mat_in": "dark", "wt": {"Ear.L": 1}}]
F["eyes"] = [{"c": (0.0640, -0.512, 1.356), "r": 0.0185, "depth": 0.011, "pupil": "none", "wt": {"Head": 1}}]
F["studs"] = [{"c": (0.021, -0.713, 1.252), "n": (0.35, -1.0, 0.0), "r": 0.009, "depth": 0.004, "mat": "pupil", "wt": {"Head": 1}}]
bones = []
for (n, par, h, t) in GOAT["bones"]:
    if "Leg" in n or "Foot" in n:
        h, t = legmap(h), legmap(t)
    bones.append((n, par, h, t))
spine = {"Body": ((0, 0.05, 0.90), (0, 0.05, 1.00)), "Back": ((0, 0.10, 0.95), (0, 0.40, 1.00)),
         "Torso": ((0, 0.10, 0.95), (0, -0.28, 0.98)), "Neck1": ((0, -0.33, 0.98), (0, -0.40, 1.18)),
         "Neck2": ((0, -0.40, 1.18), (0, -0.46, 1.33)), "Head": ((0, -0.46, 1.33), (0, -0.71, 1.25)),
         "Ear.L": ((0.034, -0.458, 1.398), (0.058, -0.438, 1.512)), "Tail1": ((0, 0.430, 1.030), (0, 0.480, 0.780))}
F["bones"] = [(n, par, spine[n][0], spine[n][1]) if n in spine else (n, par, h, t) for (n, par, h, t) in bones]
F["contact"] = {k: v * 0.9 for k, v in GOAT["contact"].items()}
F["lineup"] = [("horse", 1.85, -2.2), ("assets/models/toon/ranch/goat.glb", 1.233, 1.8)]
A = F["anim"]
for g in ("walk", "trot"):
    A[g]["stride"] *= 1.45
    A[g]["lift_f"] *= 1.45
    A[g]["lift_b"] *= 1.45
A["walk"]["frames"] = 28
A["eat"] = {"torso": 0.16, "neck1": 1.75, "neck2": 0.30, "head": -1.05, "step": 1.8, "dz": 0.03}
A["rest"]["down"] = 0.69
A["rest"]["front_fold"] = (0.09, 0.04)
A["death"]["down"] = 0.73
FOAL = F

if __name__ == "__main__":
    Q.run(FOAL)
