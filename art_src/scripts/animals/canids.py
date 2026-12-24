# The predators of the wild land: the grey wolf and the wild (feral) dog.
# Wolf: long legs under a deep narrow chest, a level back, big wide skull with a long muzzle, short thick
# upright ears, a bushy tail that hangs; grey with a dark saddle, pale cheeks, throat and belly, amber eyes.
# Wild dog: a third smaller and lighter, short muzzle, big ears that stand, thin tail curled up over the back,
# sandy-red coat with a white chest and socks - it must read as "not a wolf" at a glance.
# Rebuild + pictures:
#   blender -b --factory-startup -P art_src/scripts/animals/canids.py -- [dog] [--pics | --quick] [--noexport]
#   python tools/art_wild_sheets.py wolf canids      (or wild_dog)
# Writes assets/models/toon/ranch/wolf.glb / wild_dog.glb: one skinned mesh, the pack's bone names, clips
# Idle, Idle_2, Idle_Headlow, Alert, Walk, Gallop, Eating, Rest, Death, Carcass, Stalk, Attack, Howl / Bark.
import sys, os, math, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wildlib as W

FX, HX = 0.070, 0.068          # how far the front / hind legs stand from the middle


def front_leg(fx):
    return {   # shoulder blade, shoulder, elbow, forearm, forearm low, wrist, pastern, paw
        "mats": ["coat", "coat", "coat", "coat", "coat", "coat", "coat", "coat", "coat"],
        "foot": "paw", "paw": {"L": 0.072, "W": 0.028, "heel": 0.018},
        "pts": [
            {"p": (fx - 0.012, -0.262, 0.700), "rf": 0.060, "rs": 0.028, "wt": {"Torso": 1}},
            {"p": (fx + 0.000, -0.250, 0.590), "rf": 0.074, "rs": 0.042, "wt": {"Torso": 0.6, "FrontUpperLeg.L": 0.4}},
            {"p": (fx + 0.004, -0.222, 0.480), "rf": 0.054, "rs": 0.038, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (fx + 0.004, -0.226, 0.390), "rf": 0.034, "rs": 0.029, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (fx + 0.004, -0.230, 0.250), "rf": 0.026, "rs": 0.024, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (fx + 0.004, -0.232, 0.168), "rf": 0.026, "rs": 0.024, "wt": {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}},
            {"p": (fx + 0.004, -0.236, 0.130), "rf": 0.021, "rs": 0.020, "wt": {"FrontLowerLeg.L": 1}},
            {"p": (fx + 0.004, -0.246, 0.074), "rf": 0.019, "rs": 0.019, "wt": {"FrontLowerLeg.L": 1}},
            {"p": (fx + 0.004, -0.254, 0.046), "rf": 0.021, "rs": 0.023, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}},
            {"p": (fx + 0.004, -0.258, 0.032), "rf": 0.019, "rs": 0.021, "wt": {"FrontFoot.L": 1}},
        ],
    }


def hind_leg(hx):
    return {   # haunch, thigh, thigh low, stifle, gaskin, hock (points back), cannon, paw
        "mats": ["coat", "coat", "coat", "coat", "coat", "coat", "coat", "coat", "coat"],
        "foot": "paw", "paw": {"L": 0.070, "W": 0.026, "heel": 0.016},
        "pts": [
            {"p": (hx - 0.016, 0.392, 0.710), "rf": 0.086, "rs": 0.030, "wt": {"Back": 1}},
            {"p": (hx + 0.000, 0.378, 0.610), "rf": 0.118, "rs": 0.050, "wt": {"Back": 0.6, "BackLeg.L": 0.4}},
            {"p": (hx + 0.002, 0.352, 0.515), "rf": 0.092, "rs": 0.046, "wt": {"BackLeg.L": 1}},
            {"p": (hx + 0.002, 0.334, 0.440), "rf": 0.054, "rs": 0.035, "wt": {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}},
            {"p": (hx + 0.002, 0.384, 0.330), "rf": 0.037, "rs": 0.027, "wt": {"BackUpperLeg.L": 1}},
            {"p": (hx + 0.002, 0.428, 0.218), "rf": 0.029, "rs": 0.023, "wt": {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}},
            {"p": (hx + 0.002, 0.428, 0.172), "rf": 0.021, "rs": 0.019, "wt": {"BackLowerLeg.L": 1}},
            {"p": (hx + 0.002, 0.414, 0.076), "rf": 0.019, "rs": 0.018, "wt": {"BackLowerLeg.L": 1}},
            {"p": (hx + 0.002, 0.404, 0.046), "rf": 0.021, "rs": 0.023, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}},
            {"p": (hx + 0.002, 0.400, 0.032), "rf": 0.019, "rs": 0.021, "wt": {"BackFoot.L": 1}},
        ],
    }


WOLF = {
    "name": "wolf",
    "palette": {"coat": "#8b867e", "dark": "#4f4a45", "light": "#ddd3c2", "tan": "#a88f6e",
                "paw": "#6a625a", "muzzle": "#1f1b19", "eye": "#c08c34", "pupil": "#14110f"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "tan": "Main_Tan",
                  "paw": "Paws", "muzzle": "Muzzle", "eye": "Eye", "pupil": "Eye_Black"},
    # spine stations, rump -> nose (see deer.py for what the numbers mean)
    "trunk": [
        {"c": (0.508, 0.700), "tilt": 14, "hh": 0.050, "w": 0.040, "wt": {"Back": 1}},
        {"c": (0.468, 0.672), "tilt": 8, "hh": 0.112, "w": 0.088, "pear": -0.08, "wt": {"Back": 1}},
        {"c": (0.370, 0.652), "tilt": 3, "hh": 0.140, "w": 0.108, "pear": -0.06, "e": 2.3, "wt": {"Back": 1}},
        {"c": (0.225, 0.648), "tilt": 0, "hh": 0.124, "w": 0.098, "pear": -0.04, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.065, 0.636), "tilt": 0, "hh": 0.160, "w": 0.118, "pear": 0.14, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (-0.095, 0.628), "tilt": 0, "hh": 0.190, "w": 0.124, "pear": 0.16, "wt": {"Back": 0.15, "Torso": 0.85}},
        {"c": (-0.225, 0.636), "tilt": 4, "hh": 0.196, "w": 0.114, "pear": 0.06, "e": 2.2, "wt": {"Torso": 1}},
        {"c": (-0.318, 0.690), "tilt": 34, "hh": 0.160, "w": 0.104, "wt": {"Torso": 0.8, "Neck1": 0.2}},
        {"c": (-0.392, 0.762), "tilt": 44, "hh": 0.128, "w": 0.090, "wt": {"Torso": 0.4, "Neck1": 0.6}},
        {"c": (-0.452, 0.826), "tilt": 42, "hh": 0.106, "w": 0.080, "wt": {"Neck1": 0.6, "Neck2": 0.4}},
        {"c": (-0.500, 0.866), "tilt": 24, "hh": 0.090, "w": 0.078, "wt": {"Neck2": 1}},
        {"c": (-0.546, 0.882), "tilt": 4, "hh": 0.086, "w": 0.084, "e": 2.4, "wt": {"Neck2": 0.4, "Head": 0.6}},
        {"c": (-0.600, 0.878), "tilt": -4, "hh": 0.078, "w": 0.082, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.656, 0.858), "tilt": -10, "hh": 0.056, "w": 0.054, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.718, 0.846), "tilt": -6, "hh": 0.044, "w": 0.040, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.770, 0.840), "tilt": -4, "hh": 0.036, "w": 0.031, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.800, 0.840), "tilt": -4, "hh": 0.026, "w": 0.022, "e": 2.4, "wt": {"Head": 1}},
    ],
    # (first span, last span, rows, tone): dark saddle and back of the neck, pale belly, throat, cheeks
    "paint": [
        (0, 9, ["spine"], "dark"), (2, 6, [0], "dark"),
        (1, 6, ["belly"], "light"), (3, 4, [4], "light"),
        (0, 0, [3, 4, "belly"], "light"),
        (6, 10, ["belly", 4], "light"), (7, 9, [3], "light"),
        (10, 12, [2], "tan"), (11, 13, [3, 4, "belly"], "light"),
        (13, 14, [2, 3, 4, "belly"], "light"), (12, 13, ["spine"], "dark"),
        (15, 15, ["spine", 0, 1, 2, 3, 4, "belly"], "muzzle"),
    ],
    "rump_mat": "coat",
    "nose_mat": "muzzle",
    "legs": [front_leg(FX), hind_leg(HX)],
    "tubes": [
        {   # the bushy tail: hangs to the hocks, dark tip
            "sides": 6, "mats": ["coat", "coat", "coat", "dark"],
            "pts": [
                {"p": (0.0, 0.498, 0.708), "rf": 0.030, "rs": 0.030, "wt": {"Back": 1}, "t": (0.0, 0.7, -0.7)},
                {"p": (0.0, 0.552, 0.646), "rf": 0.046, "rs": 0.044, "wt": {"Back": 0.3, "Tail1": 0.7}},
                {"p": (0.0, 0.590, 0.540), "rf": 0.058, "rs": 0.052, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.606, 0.420), "rf": 0.048, "rs": 0.044, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.610, 0.330), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
    ],
    "ears": [{"base": (0.050, -0.536, 0.940), "tip": (0.074, -0.524, 1.062), "W": 0.041, "D": 0.024, "face": (0.35, -0.94, 0.05),
              "mat_out": "dark", "mat_in": "light", "mat_tip": "dark", "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.058, -0.618, 0.908), "r": 0.0160, "depth": 0.008, "tall": 0.70, "fwd": 0.40, "mat": "pupil", "rim": "eye"}],
    # name, parent, head, tail  (.L bones are mirrored)
    "bones": [
        ("Body", None, (0, 0.06, 0.62), (0, 0.06, 0.72)),
        ("Back", "Body", (0, 0.08, 0.66), (0, 0.48, 0.68)),
        ("Torso", "Body", (0, 0.08, 0.66), (0, -0.28, 0.68)),
        ("Neck1", "Torso", (0, -0.330, 0.700), (0, -0.452, 0.826)),
        ("Neck2", "Neck1", (0, -0.452, 0.826), (0, -0.530, 0.880)),
        ("Head", "Neck2", (0, -0.530, 0.880), (0, -0.790, 0.840)),
        ("Ear.L", "Head", (0.050, -0.536, 0.940), (0.074, -0.524, 1.062)),
        ("Tail1", "Back", (0, 0.508, 0.700), (0, 0.610, 0.330)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.004, -0.240, 0.560), (FX + 0.004, -0.232, 0.168)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.004, -0.232, 0.168), (FX + 0.004, -0.254, 0.046)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.004, -0.254, 0.046), (FX + 0.004, -0.300, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.002, 0.372, 0.640), (HX + 0.002, 0.334, 0.440)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.002, 0.334, 0.440), (HX + 0.002, 0.428, 0.218)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.002, 0.428, 0.218), (HX + 0.002, 0.404, 0.046)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.002, 0.404, 0.046), (HX + 0.002, 0.350, 0.0)),
        # markers at the paws under the pack's names: the game measures the stride from them
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.004, -0.286, 0.0), (FX + 0.004, -0.286, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.002, 0.372, 0.0), (HX + 0.002, 0.372, 0.03)),
    ],
    "contact": {"front": -0.286, "back": 0.372},
    "lineup": [("assets/models/toon/people/farmer.glb", 1.75, -3.0), ("wolf", 1.0, -1.5), ("husky", 0.95, 1.5),
               ("assets/models/toon/ranch/goat.glb", 1.23, 3.0)],
    "lineup_view": (0.0, -0.1, 0.62, 15.0),
    "anim": {
        "idle": {"tail": 0.0},
        "walk": {"frames": 24, "stride": 0.44, "lift_f": 0.09, "lift_b": 0.075, "stance": 0.60,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.012, "bob": 0.006, "nod": 0.05, "neck": 0.12},
        "gallop": {"frames": 12, "stride": 1.05, "lift_f": 0.20, "lift_b": 0.17, "stance": 0.32, "drop": 0.05, "bob": 0.035,
                   "pitch": 0.09, "flex": 0.16, "neck": 0.18, "tail": 0.55, "tail_wag": 0.08, "ear_back": 0.55,
                   "phases": {"HL": 0.0, "HR": 0.08, "FL": 0.50, "FR": 0.58}},
        "alert": {"up": 0.10, "look": 0.34, "stamp": 0.0, "tail": 0.15, "tail_flick": 0.0, "tail_wag": 0.0, "ear_back": -0.12},
        "eat": {"torso": 0.20, "dz": 0.09, "neck2": 0.30, "head": -0.75, "step": 0.10, "wag": 0.0},
        "rest": {"front_fold": (-0.30, 0.03, 0.0), "hind_fold": (-0.75, 1.35, -2.15, 0.1), "splay_h": 0.26, "splay_f": 0.02,
                 "neck1": 0.30, "head": -0.20, "look": 0.15, "tail": 0.5},
        "death": {"roll": math.radians(90), "legs": (-0.35, 0.60, 0.3, -0.25, 0.35, -0.4, 0.3), "legs_up": (-0.10, 0.4, 0.2, 0.05, 0.2, -0.3, 0.3),
                  "neck1": 0.45, "neck2": 0.25, "head": -0.15, "neck_yaw": 0.3, "head_yaw": 0.1, "tail": 0.6},
        "stalk": {"frames": 36, "stride": 0.30, "lift_f": 0.06, "lift_b": 0.05, "stance": 0.66,
                  "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.12, "bob": 0.004, "nod": 0.0,
                  "neck1": 0.42, "neck2": 0.05, "head": -0.30, "tail": 0.1, "ear_back": -0.15, "pitch": 0.02},
        "lunge": {"frames": 28, "back": 0.08, "reach": 0.40, "sink": 0.10, "rise": 0.18, "rear": 0.12, "paw_up": 0.22, "tail": 0.5,
                  "neck_fly": -0.18, "head_fly": -0.10},       # the head stays forward at the target, jaws first
        "howl": {"neck1": 0.55, "neck2": 0.35, "head": 0.55, "tail": 0.1},
    },
}


def _fur(spec, trunk, legs, tail):
    """Fur on top of the bones: trunk {station: (height x, width x)}, legs [(front x, hind x) per station], tail x."""
    for i, (kh, kw) in trunk.items():
        spec["trunk"][i]["hh"] *= kh
        spec["trunk"][i]["w"] *= kw
    for leg, ks in zip(spec["legs"], legs):
        for d, k in zip(leg["pts"], ks):
            d["rf"] *= k
            d["rs"] *= k
    for d in spec["tubes"][0]["pts"]:
        d["rf"] *= tail
        d["rs"] *= tail


# the wolf's coat: a wider body, a ruff that makes the neck as thick as the head, broad cheeks, furry legs
_fur(WOLF, {1: (1.0, 1.10), 2: (1.0, 1.12), 3: (1.0, 1.12), 4: (1.02, 1.14), 5: (1.02, 1.16), 6: (1.04, 1.18),
            7: (1.12, 1.34), 8: (1.20, 1.40), 9: (1.22, 1.36), 10: (1.14, 1.26), 11: (1.04, 1.14), 12: (1.04, 1.10)},
     [(1.0, 1.1, 1.3, 1.36, 1.3, 1.25, 1.2, 1.2, 1.15, 1.15), (1.0, 1.12, 1.18, 1.25, 1.3, 1.25, 1.2, 1.2, 1.15, 1.15)], 1.28)


def make_dog():
    """The wild dog: a village dog gone feral. Built from the wolf's numbers, then changed where a dog is not a
    wolf: smaller and slighter, shorter muzzle with a clear stop, bigger standing ears, a thin tail curled
    over the back, sandy-red coat with a white chest and socks, dark muzzle, brown eyes."""
    d = copy.deepcopy(WOLF)
    d["name"] = "wild_dog"
    d["palette"] = {"coat": "#b3814e", "dark": "#7e5634", "light": "#efe4d0", "tan": "#c79a63",
                    "paw": "#e8dcc6", "muzzle": "#2a201b", "eye": "#5a3a1e", "pupil": "#14110f"}
    st = d["trunk"]
    # slimmer: narrower chest and a stronger tuck at the loin
    for i, (kh, kw) in {1: (0.95, 0.92), 2: (0.95, 0.90), 3: (0.84, 0.86), 4: (0.92, 0.90), 5: (0.94, 0.90), 6: (0.96, 0.92),
                        7: (0.90, 0.92), 8: (0.86, 0.90), 9: (0.86, 0.90)}.items():
        st[i]["hh"] *= kh
        st[i]["w"] *= kw
    # head: a rounder skull and a muzzle about a fifth shorter with a stop
    sk = {11: (-0.546, 0.890, 1.05, 1.0), 12: (-0.596, 0.882, 1.0, 0.96), 13: (-0.640, 0.852, 0.92, 0.95), 14: (-0.690, 0.842, 0.92, 0.95),
          15: (-0.730, 0.838, 0.95, 0.95), 16: (-0.755, 0.838, 0.95, 0.95)}
    for i, (y, z, kh, kw) in sk.items():
        st[i]["c"] = (y, z)
        st[i]["hh"] *= kh
        st[i]["w"] *= kw
    # the paint follows: white chest, throat and muzzle sides, dark muzzle tip, darker back line
    d["paint"] = [
        (0, 9, ["spine"], "dark"),
        (2, 5, ["belly"], "light"), (0, 0, [4, "belly"], "light"),
        (5, 10, ["belly", 4], "light"), (6, 9, [3], "light"),
        (11, 13, [3, 4, "belly"], "light"),
        (14, 14, ["spine", 0, 1], "dark"), (14, 14, [2, 3, 4, "belly"], "light"),
        (15, 15, ["spine", 0, 1, 2, 3, 4, "belly"], "muzzle"),
    ]
    # white socks; a dog's legs are a little heavier for its size than the wolf base
    for leg in d["legs"]:
        leg["mats"] = ["coat", "coat", "coat", "coat", "coat", "light", "light", "light", "light"]
        for pt in leg["pts"][2:]:
            pt["rf"] *= 1.15
            pt["rs"] *= 1.15
    # thin tail that curls up and over the back (a sickle), dark on top
    d["tubes"] = [{
        "sides": 5, "mats": ["coat", "coat", "coat", "coat", "light"],
        "pts": [
            {"p": (0.0, 0.498, 0.708), "rf": 0.028, "rs": 0.028, "wt": {"Back": 1}, "t": (0.0, 0.6, 0.8)},
            {"p": (0.0, 0.540, 0.770), "rf": 0.034, "rs": 0.032, "wt": {"Back": 0.3, "Tail1": 0.7}},
            {"p": (0.0, 0.552, 0.850), "rf": 0.036, "rs": 0.033, "wt": {"Tail1": 1}},
            {"p": (0.0, 0.520, 0.910), "rf": 0.030, "rs": 0.028, "wt": {"Tail1": 1}},
            {"p": (0.0, 0.462, 0.915), "rf": 0.020, "rs": 0.020, "wt": {"Tail1": 1}},
            {"p": (0.0, 0.430, 0.890), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
        ],
    }]
    d["bones"] = [(n, p, (0, 0.508, 0.700), (0, 0.540, 0.900)) if n == "Tail1" else (n, p, h, t) for (n, p, h, t) in d["bones"]]
    # big ears, wide at the base, standing a little out to the sides
    d["ears"] = [{"base": (0.052, -0.534, 0.948), "tip": (0.098, -0.528, 1.072), "W": 0.040, "D": 0.020, "face": (0.45, -0.88, 0.05),
                  "prof": [(0.0, 0.92), (0.30, 1.0), (0.62, 0.62), (0.86, 0.26), (1.0, 0.0)],
                  "mat_out": "coat", "mat_in": "light", "mat_tip": "dark", "wt": {"Ear.L": 1}}]
    d["bones"] = [(n, p, (0.052, -0.534, 0.948), (0.098, -0.528, 1.072)) if n == "Ear.L" else (n, p, h, t) for (n, p, h, t) in d["bones"]]
    d["bones"] = [(n, p, h, (0, -0.750, 0.840)) if n == "Head" else (n, p, h, t) for (n, p, h, t) in d["bones"]]
    d["eyes"] = [{"c": (0.058, -0.600, 0.912), "r": 0.0165, "depth": 0.008, "tall": 0.78, "fwd": 0.35, "mat": "pupil", "rim": "eye"}]
    # next to the pack husky and shiba the first build was a head too small on sticks: bigger head, deeper chest
    for i in range(10, 17):
        st[i]["hh"] *= 1.15
        st[i]["w"] *= 1.15
    for i in (4, 5, 6):
        st[i]["hh"] *= 1.05
        st[i]["w"] *= 1.06
    for leg in d["legs"]:
        for pt in leg["pts"][2:]:
            pt["rf"] *= 1.10
            pt["rs"] *= 1.10
    d = W.scaled(d, 0.80, "wild_dog")
    A = d["anim"]
    A["idle"]["tail"] = 0.0
    A["gallop"]["tail"] = 0.0
    A["gallop"]["stride"] *= 0.9
    A["rest"]["tail"] = 0.0
    A["death"]["tail"] = 0.0
    A["stalk"]["tail"] = -0.3
    A.pop("howl", None)
    A["bark"] = {"tail": 0.0}
    d["lineup"] = [("assets/models/toon/people/farmer.glb", 1.75, -2.6), ("husky", 0.95, -1.2), ("wolf", 1.0, 1.3),
                   ("shiba", 0.8, 2.7)]
    d["lineup_view"] = (0.0, 0.0, 0.55, 13.0)
    return d


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    W.run(make_dog() if "dog" in args else WOLF)
