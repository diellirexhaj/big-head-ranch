# The wild boar: built like a wedge - heavy high shoulders under a bristle ridge, narrow hindquarters, short thin
# legs on small hooves, a long wedge of a head carried low that ends in a flat snout disc, small tusks curling up,
# small upright ears, a thin tail with a tuft (it stands up when the boar runs). Grizzled dark grey-brown.
#   blender -b --factory-startup -P art_src/scripts/animals/boar.py -- [--pics | --quick] [--noexport]
#   python tools/art_wild_sheets.py boar boar
# Writes assets/models/toon/ranch/boar.glb: clips Idle, Idle_2, Idle_Headlow, Alert, Walk, Gallop, Eating (rooting),
# Rest, Death, Carcass, Attack (the charge-and-toss).
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wildlib as W

FX, HX = 0.085, 0.080


def leg(fx, pts, hoof=0.80, mats=None):
    return {"mats": mats or ["coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark", "dark"], "hoof": hoof,
            "pts": [{"p": (fx + d[0], d[1], d[2]), "rf": d[3], "rs": d[4], "wt": d[5]} for d in pts]}


BOAR = {
    "name": "boar",
    "palette": {"coat": "#5f4d40", "dark": "#33281f", "light": "#8c7766", "snout": "#6a5048",
                "hoof": "#1c1714", "muzzle": "#3d2c27", "horn": "#e6dac2", "eye": "#2a1e18", "pupil": "#0f0b09"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "snout": "Snout",
                  "hoof": "Hooves", "muzzle": "Muzzle", "horn": "Tusks", "eye": "Eye", "pupil": "Eye_Black"},
    "trunk": [
        {"c": (0.620, 0.580), "tilt": 25, "hh": 0.050, "w": 0.040, "wt": {"Back": 1}},
        {"c": (0.585, 0.565), "tilt": 14, "hh": 0.150, "w": 0.115, "pear": -0.04, "wt": {"Back": 1}},
        {"c": (0.460, 0.560), "tilt": 4, "hh": 0.190, "w": 0.145, "pear": 0.02, "e": 2.2, "wt": {"Back": 1}},
        {"c": (0.300, 0.562), "tilt": 0, "hh": 0.215, "w": 0.165, "pear": 0.10, "e": 2.2, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.120, 0.568), "tilt": 0, "hh": 0.240, "w": 0.185, "pear": 0.12, "e": 2.2, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (-0.060, 0.588), "tilt": 0, "hh": 0.268, "w": 0.188, "pear": 0.08, "e": 2.2, "wt": {"Back": 0.15, "Torso": 0.85}},
        {"c": (-0.220, 0.612), "tilt": -2, "hh": 0.288, "w": 0.176, "pear": 0.0, "e": 2.2, "wt": {"Torso": 1}},
        {"c": (-0.360, 0.602), "tilt": 14, "hh": 0.250, "w": 0.160, "wt": {"Torso": 0.6, "Neck1": 0.4}},
        {"c": (-0.460, 0.572), "tilt": 22, "hh": 0.200, "w": 0.145, "wt": {"Neck1": 0.6, "Neck2": 0.4}},
        {"c": (-0.550, 0.535), "tilt": 26, "hh": 0.160, "w": 0.125, "wt": {"Neck2": 0.5, "Head": 0.5}},
        {"c": (-0.630, 0.500), "tilt": 28, "hh": 0.142, "w": 0.112, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.705, 0.468), "tilt": 28, "hh": 0.120, "w": 0.094, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.775, 0.438), "tilt": 25, "hh": 0.096, "w": 0.074, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.840, 0.412), "tilt": 18, "hh": 0.074, "w": 0.060, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.885, 0.400), "tilt": 10, "hh": 0.062, "w": 0.054, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.912, 0.396), "tilt": 4, "hh": 0.058, "w": 0.052, "e": 2.6, "wt": {"Head": 1}},
        {"c": (-0.924, 0.396), "tilt": 0, "hh": 0.056, "w": 0.051, "e": 2.6, "wt": {"Head": 1}},
    ],
    "paint": [
        (2, 6, [1], "light"), (3, 5, [2], "light"),       # grizzled flanks
        (0, 12, ["spine"], "dark"), (4, 8, [0], "dark"),
        (1, 6, ["belly"], "dark"),
        (9, 12, [3, 4, "belly"], "dark"),
        (15, 15, ["spine", 0, 1, 2, 3, 4, "belly"], "snout"),
    ],
    "rump_mat": "coat",
    "nose_mat": "snout",
    "legs": [
        leg(FX, [(-0.015, -0.240, 0.660, 0.100, 0.040, {"Torso": 1}),
                 (0.000, -0.230, 0.520, 0.110, 0.060, {"Torso": 0.6, "FrontUpperLeg.L": 0.4}),
                 (0.004, -0.215, 0.400, 0.070, 0.050, {"FrontUpperLeg.L": 1}),
                 (0.004, -0.220, 0.310, 0.042, 0.036, {"FrontUpperLeg.L": 1}),
                 (0.004, -0.225, 0.220, 0.031, 0.027, {"FrontUpperLeg.L": 1}),
                 (0.004, -0.228, 0.185, 0.032, 0.029, {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}),
                 (0.004, -0.228, 0.155, 0.024, 0.022, {"FrontLowerLeg.L": 1}),
                 (0.004, -0.232, 0.080, 0.022, 0.021, {"FrontLowerLeg.L": 1}),
                 (0.004, -0.236, 0.058, 0.026, 0.024, {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}),
                 (0.004, -0.246, 0.032, 0.022, 0.022, {"FrontFoot.L": 1})]),
        leg(HX, [(-0.015, 0.470, 0.640, 0.110, 0.035, {"Back": 1}),
                 (0.000, 0.460, 0.520, 0.140, 0.060, {"Back": 0.6, "BackLeg.L": 0.4}),
                 (0.002, 0.430, 0.420, 0.100, 0.055, {"BackLeg.L": 1}),
                 (0.002, 0.410, 0.350, 0.060, 0.042, {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}),
                 (0.002, 0.445, 0.270, 0.038, 0.030, {"BackUpperLeg.L": 1}),
                 (0.002, 0.475, 0.190, 0.032, 0.027, {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}),
                 (0.002, 0.475, 0.160, 0.024, 0.022, {"BackLowerLeg.L": 1}),
                 (0.002, 0.466, 0.080, 0.022, 0.021, {"BackLowerLeg.L": 1}),
                 (0.002, 0.460, 0.058, 0.026, 0.024, {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}),
                 (0.002, 0.452, 0.032, 0.022, 0.022, {"BackFoot.L": 1})]),
    ],
    "tubes": [
        {   # the bristle ridge from the nape to the middle of the back
            "sides": 4, "mats": ["dark"], "tip": True, "cap_start": True,
            "pts": [
                {"p": (0.0, -0.500, 0.715), "rf": 0.012, "rs": 0.008, "wt": {"Neck1": 1}},
                {"p": (0.0, -0.380, 0.835), "rf": 0.030, "rs": 0.013, "wt": {"Neck1": 0.5, "Torso": 0.5}},
                {"p": (0.0, -0.220, 0.888), "rf": 0.030, "rs": 0.014, "wt": {"Torso": 1}},
                {"p": (0.0, -0.060, 0.842), "rf": 0.024, "rs": 0.013, "wt": {"Torso": 0.8, "Back": 0.2}},
                {"p": (0.0, 0.140, 0.790), "rf": 0.0, "rs": 0.0, "wt": {"Back": 1}},
            ],
        },
        {   # the tail with its tuft
            "sides": 4, "mats": ["coat", "coat", "dark"],
            "pts": [
                {"p": (0.0, 0.618, 0.600), "rf": 0.014, "rs": 0.014, "wt": {"Back": 1}, "t": (0.0, 0.3, -0.95)},
                {"p": (0.0, 0.640, 0.500), "rf": 0.011, "rs": 0.011, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.648, 0.430), "rf": 0.020, "rs": 0.020, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.650, 0.375), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
        {   # the tusks: out of the side of the snout, curling up and back
            "pair": True, "sides": 4, "mats": ["horn"],
            "pts": [
                {"p": (0.044, -0.835, 0.375), "rf": 0.012, "rs": 0.011, "wt": {"Head": 1}},
                {"p": (0.066, -0.845, 0.408), "rf": 0.010, "rs": 0.009, "wt": {"Head": 1}},
                {"p": (0.070, -0.828, 0.442), "rf": 0.007, "rs": 0.006, "wt": {"Head": 1}},
                {"p": (0.064, -0.802, 0.458), "rf": 0.0, "rs": 0.0, "wt": {"Head": 1}},
            ],
        },
    ],
    "ears": [{"base": (0.072, -0.565, 0.630), "tip": (0.115, -0.530, 0.745), "W": 0.040, "D": 0.022, "face": (0.40, -0.90, 0.10),
              "prof": [(0.0, 0.85), (0.30, 1.0), (0.65, 0.65), (1.0, 0.0)],
              "mat_out": "dark", "mat_in": "coat", "mat_tip": "dark", "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.072, -0.665, 0.535), "r": 0.013, "depth": 0.007, "tall": 0.75, "fwd": 0.30, "mat": "pupil", "rim": "dark"}],
    "bones": [
        ("Body", None, (0, 0.10, 0.56), (0, 0.10, 0.66)),
        ("Back", "Body", (0, 0.10, 0.60), (0, 0.60, 0.60)),
        ("Torso", "Body", (0, 0.10, 0.60), (0, -0.30, 0.64)),
        ("Neck1", "Torso", (0, -0.340, 0.620), (0, -0.480, 0.570)),
        ("Neck2", "Neck1", (0, -0.480, 0.570), (0, -0.560, 0.530)),
        ("Head", "Neck2", (0, -0.560, 0.530), (0, -0.922, 0.396)),
        ("Ear.L", "Head", (0.072, -0.565, 0.630), (0.115, -0.530, 0.745)),
        ("Tail1", "Back", (0, 0.620, 0.600), (0, 0.650, 0.375)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.004, -0.220, 0.470), (FX + 0.004, -0.228, 0.185)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.004, -0.228, 0.185), (FX + 0.004, -0.236, 0.058)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.004, -0.236, 0.058), (FX + 0.004, -0.256, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.002, 0.455, 0.500), (HX + 0.002, 0.410, 0.350)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.002, 0.410, 0.350), (HX + 0.002, 0.475, 0.190)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.002, 0.475, 0.190), (HX + 0.002, 0.460, 0.058)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.002, 0.460, 0.058), (HX + 0.002, 0.440, 0.0)),
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.004, -0.250, 0.0), (FX + 0.004, -0.250, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.002, 0.448, 0.0), (HX + 0.002, 0.448, 0.03)),
    ],
    "contact": {"front": -0.250, "back": 0.448},
    "lineup": [("assets/models/toon/people/farmer.glb", 1.75, -2.8), ("assets/models/toon/ranch/doe.glb", 1.46, -1.4),
               ("assets/models/toon/ranch/wolf_pack.glb", 1.0, 1.4), ("cow", 1.55, 3.1)],
    "lineup_view": (0.0, 0.0, 0.70, 17.0),
    "anim": {
        "idle": {"tail": 0.0, "wag": 0.6},
        "walk": {"frames": 22, "stride": 0.42, "lift_f": 0.07, "lift_b": 0.06, "stance": 0.60,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.008, "bob": 0.008, "nod": 0.04},
        "gallop": {"frames": 12, "stride": 0.85, "lift_f": 0.16, "lift_b": 0.13, "stance": 0.36, "drop": 0.03, "bob": 0.03,
                   "pitch": 0.08, "flex": 0.08, "neck": 0.10, "tail": -1.3, "tail_wag": 0.1, "ear_back": 0.4,
                   "phases": {"HL": 0.0, "HR": 0.10, "FL": 0.50, "FR": 0.60}},
        "alert": {"up": 0.10, "look": 0.30, "stamp": 0.05, "tail": -0.6, "tail_flick": 0.5, "tail_wag": 0.3, "ear_back": -0.1},
        "eat": {"torso": 0.10, "dz": 0.03, "neck2": 0.10, "head": -0.25, "step": 0.06, "wag": 0.5, "nose": 0.03},
        "rest": {"front_fold": (-0.03, 0.03, 0.3), "hind_fold": (-0.71, 1.29, -2.15, 0.1), "splay_h": 0.22, "splay_f": 0.10,
                 "neck1": 0.10, "head": 0.05, "look": 0.2},
        "death": {"roll": math.radians(90), "legs": (-0.40, 0.70, 0.3, -0.25, 0.35, -0.4, 0.3), "legs_up": (-0.15, 0.5, 0.2, 0.05, 0.2, -0.3, 0.3),
                  "neck1": 0.20, "neck2": 0.10, "head": -0.10, "neck_yaw": 0.2, "head_yaw": 0.1, "tail": 0.3},
        "lunge": {"frames": 24, "back": 0.06, "reach": 0.32, "sink": 0.05, "rise": 0.06, "rear": 0.03, "paw_up": 0.10, "tail": -1.0,
                  "neck_fly": -0.30, "head_fly": 0.0},
    },
}

# sturdier legs below the elbow and the stifle (the first build stood on a deer's sticks)
for _leg in BOAR["legs"]:
    for _d in _leg["pts"][3:]:
        _d["rf"] *= 1.25
        _d["rs"] *= 1.25

if __name__ == "__main__":
    W.run(BOAR)
