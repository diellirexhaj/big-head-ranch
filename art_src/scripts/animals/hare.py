# The hare of the wild land: an egg of a body over long hind legs with long flat feet, thin short forelegs, a
# round head with big side eyes and long upright ears with black tips, a white puff of a tail. Early-winter coat:
# grey-brown back, white belly, legs and feet (it reads on snow and on earth).
# It hops: Walk is a slow hop, Gallop the long bounds (hind feet land in front of the forefeet's marks).
#   blender -b --factory-startup -P art_src/scripts/animals/hare.py -- [--pics | --quick] [--noexport]
#   python tools/art_wild_sheets.py hare hare
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wildlib as W
import quadlib as Q

FX, HX = 0.030, 0.046


def pts(fx, rows):
    return [{"p": (fx + r[0], r[1], r[2]), "rf": r[3], "rs": r[4], "wt": r[5]} for r in rows]


HARE = {
    "name": "hare",
    "palette": {"coat": "#8c7660", "dark": "#5f4f40", "light": "#efe9df", "tip": "#1c1918", "inner": "#e2cfc4",
                "paw": "#e6dccb", "muzzle": "#4a3a34", "eye": "#5a3a1c", "pupil": "#100c0a"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "tip": "Ear_Tips", "inner": "Ear_Inner",
                  "paw": "Paws", "muzzle": "Muzzle", "eye": "Eye", "pupil": "Eye_Black"},
    "trunk": [
        {"c": (0.215, 0.140), "tilt": 40, "hh": 0.030, "w": 0.030, "wt": {"Back": 1}},
        {"c": (0.200, 0.152), "tilt": 30, "hh": 0.075, "w": 0.064, "wt": {"Back": 1}},
        {"c": (0.150, 0.170), "tilt": 8, "hh": 0.096, "w": 0.076, "e": 2.2, "wt": {"Back": 1}},
        {"c": (0.080, 0.180), "tilt": 0, "hh": 0.096, "w": 0.072, "pear": 0.05, "e": 2.2, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.010, 0.180), "tilt": 0, "hh": 0.088, "w": 0.066, "pear": 0.08, "e": 2.2, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (-0.060, 0.176), "tilt": 0, "hh": 0.079, "w": 0.059, "pear": 0.06, "e": 2.2, "wt": {"Back": 0.1, "Torso": 0.9}},
        {"c": (-0.110, 0.168), "tilt": 10, "hh": 0.070, "w": 0.051, "wt": {"Torso": 1}},
        {"c": (-0.145, 0.178), "tilt": 35, "hh": 0.054, "w": 0.042, "wt": {"Torso": 0.5, "Neck1": 0.5}},
        {"c": (-0.170, 0.198), "tilt": 40, "hh": 0.045, "w": 0.039, "wt": {"Neck1": 0.5, "Neck2": 0.5}},
        {"c": (-0.190, 0.218), "tilt": 22, "hh": 0.043, "w": 0.041, "wt": {"Neck2": 0.5, "Head": 0.5}},
        {"c": (-0.214, 0.226), "tilt": 0, "hh": 0.046, "w": 0.043, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.240, 0.221), "tilt": -16, "hh": 0.040, "w": 0.038, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.262, 0.209), "tilt": -26, "hh": 0.030, "w": 0.030, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.277, 0.198), "tilt": -32, "hh": 0.022, "w": 0.023, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.285, 0.191), "tilt": -34, "hh": 0.016, "w": 0.017, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.289, 0.187), "tilt": -34, "hh": 0.011, "w": 0.012, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.291, 0.185), "tilt": -34, "hh": 0.006, "w": 0.007, "e": 2.4, "wt": {"Head": 1}},
    ],
    "paint": [
        (0, 9, ["spine"], "dark"),
        (0, 1, [3, 4, "belly"], "light"), (1, 6, ["belly", 4], "light"), (2, 5, [3], "light"),
        (6, 9, ["belly", 4, 3], "light"),
        (11, 13, [3, 4, "belly"], "light"), (12, 14, [2], "light"),
        (15, 15, ["spine", 0, 1, 2, 3, 4, "belly"], "muzzle"),
    ],
    "rump_mat": "light",
    "nose_mat": "muzzle",
    "legs": [
        {"mats": ["coat", "coat", "light", "light", "light", "light", "light", "light", "light"],
         "foot": "paw", "paw": {"L": 0.032, "W": 0.011, "heel": 0.008},
         "pts": pts(FX, [(-0.005, -0.112, 0.160, 0.024, 0.012, {"Torso": 1}),
                         (0.000, -0.106, 0.122, 0.022, 0.015, {"Torso": 0.6, "FrontUpperLeg.L": 0.4}),
                         (0.002, -0.100, 0.092, 0.015, 0.012, {"FrontUpperLeg.L": 1}),
                         (0.002, -0.102, 0.066, 0.010, 0.009, {"FrontUpperLeg.L": 1}),
                         (0.002, -0.104, 0.046, 0.008, 0.008, {"FrontUpperLeg.L": 1}),
                         (0.002, -0.105, 0.036, 0.008, 0.008, {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}),
                         (0.002, -0.106, 0.028, 0.0075, 0.0075, {"FrontLowerLeg.L": 1}),
                         (0.002, -0.108, 0.020, 0.0075, 0.0075, {"FrontLowerLeg.L": 1}),
                         (0.002, -0.110, 0.015, 0.008, 0.008, {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}),
                         (0.002, -0.112, 0.013, 0.008, 0.008, {"FrontFoot.L": 1})])},
        {"mats": ["coat", "coat", "coat", "light", "light", "light", "light", "light", "light"],
         "foot": "paw", "paw": {"L": 0.118, "W": 0.016, "heel": 0.010},
         "pts": pts(HX, [(-0.010, 0.160, 0.200, 0.050, 0.020, {"Back": 1}),
                         (0.000, 0.150, 0.160, 0.065, 0.030, {"Back": 0.6, "BackLeg.L": 0.4}),
                         (0.002, 0.125, 0.125, 0.050, 0.028, {"BackLeg.L": 1}),
                         (0.002, 0.105, 0.095, 0.032, 0.022, {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}),
                         (0.002, 0.150, 0.065, 0.020, 0.015, {"BackUpperLeg.L": 1}),
                         (0.002, 0.195, 0.036, 0.016, 0.013, {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}),
                         (0.002, 0.198, 0.027, 0.014, 0.012, {"BackLowerLeg.L": 1}),
                         (0.002, 0.196, 0.021, 0.014, 0.012, {"BackLowerLeg.L": 1}),
                         (0.002, 0.194, 0.017, 0.014, 0.012, {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}),
                         (0.002, 0.192, 0.015, 0.013, 0.012, {"BackFoot.L": 1})])},
    ],
    "tubes": [
        {   # the white puff of a tail, dark on top
            "sides": 6, "mats": ["light", "light"], "fmats": ("dark", "light", 0.55),
            "pts": [
                {"p": (0.0, 0.205, 0.150), "rf": 0.016, "rs": 0.018, "wt": {"Back": 1}, "t": (0.0, 0.7, 0.7)},
                {"p": (0.0, 0.226, 0.170), "rf": 0.022, "rs": 0.022, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.240, 0.186), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
    ],
    "ears": [{"base": (0.017, -0.196, 0.258), "tip": (0.040, -0.172, 0.392), "W": 0.021, "D": 0.012, "face": (0.30, -0.95, 0.0),
              "prof": [(0.0, 0.55), (0.20, 0.95), (0.55, 1.0), (0.82, 0.72), (1.0, 0.0)],
              "mat_out": "coat", "mat_in": "inner", "mat_tip": "tip", "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.034, -0.232, 0.236), "r": 0.0105, "depth": 0.006, "tall": 0.90, "fwd": -0.05, "mat": "pupil", "rim": "eye"}],
    "bones": [
        ("Body", None, (0, 0.03, 0.16), (0, 0.03, 0.20)),
        ("Back", "Body", (0, 0.03, 0.18), (0, 0.21, 0.15)),
        ("Torso", "Body", (0, 0.03, 0.18), (0, -0.13, 0.17)),
        ("Neck1", "Torso", (0, -0.140, 0.172), (0, -0.172, 0.200)),
        ("Neck2", "Neck1", (0, -0.172, 0.200), (0, -0.195, 0.222)),
        ("Head", "Neck2", (0, -0.195, 0.222), (0, -0.290, 0.186)),
        ("Ear.L", "Head", (0.017, -0.196, 0.258), (0.040, -0.172, 0.392)),
        ("Tail1", "Back", (0, 0.205, 0.150), (0, 0.240, 0.186)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.002, -0.104, 0.112), (FX + 0.002, -0.105, 0.036)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.002, -0.105, 0.036), (FX + 0.002, -0.110, 0.015)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.002, -0.110, 0.015), (FX + 0.002, -0.132, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.002, 0.150, 0.160), (HX + 0.002, 0.105, 0.095)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.002, 0.105, 0.095), (HX + 0.002, 0.195, 0.036)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.002, 0.195, 0.036), (HX + 0.002, 0.194, 0.017)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.002, 0.194, 0.017), (HX + 0.002, 0.080, 0.0)),
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.002, -0.126, 0.0), (FX + 0.002, -0.126, 0.01)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.002, 0.140, 0.0), (HX + 0.002, 0.140, 0.01)),
    ],
    "contact": {"front": -0.126, "back": 0.192},
    "lineup": [("assets/models/toon/people/farmer.glb", 1.75, -1.6), ("fox", 0.75, -0.7), ("assets/models/toon/ranch/goat.glb", 1.23, 0.9)],
    "lineup_view": (0.0, 0.0, 0.45, 8.0),
    "anim": {
        "idle": {"tail": 0.0, "wag": 0.3},
        "walk": {"frames": 16, "stride": 0.16, "lift_f": 0.03, "lift_b": 0.035, "stance": 0.55, "drop": 0.004, "bob": 0.02,
                 "pitch": 0.10, "flex": 0.08, "neck": 0.0, "tail": 0.2, "tail_wag": 0.0, "ear_back": 0.1,
                 "phases": {"HL": 0.0, "HR": 0.03, "FL": 0.50, "FR": 0.58}, "curl_f": 0.8, "hock": -0.3, "curl_b": 0.5},
        "gallop": {"frames": 10, "stride": 0.55, "lift_f": 0.08, "lift_b": 0.07, "stance": 0.30, "drop": 0.01, "bob": 0.03,
                   "pitch": 0.16, "flex": 0.16, "neck": 0.05, "tail": 0.6, "tail_wag": 0.0, "ear_back": 0.9,
                   "phases": {"HL": 0.0, "HR": 0.04, "FL": 0.48, "FR": 0.58}, "curl_f": 0.9, "hock": -0.3, "curl_b": 0.6},
        "alert": {"up": 0.07, "look": 0.30, "stamp": 0.0, "tail": 0.3, "tail_flick": 0.0, "tail_wag": 0.0, "ear_back": -0.15},
        "eat": {"torso": 0.08, "dz": 0.01, "neck2": 0.20, "head": -0.40, "step": 0.02, "wag": 0.0, "nose": 0.012},
        "rest": {"front_fold": (-0.03, 0.006, 0.0), "hind_fold": (-0.45, 0.9, -1.0, 0.3), "splay_h": 0.10, "splay_f": 0.02,
                 "neck1": 0.10, "head": 0.05, "look": 0.15, "front_gap": 0.01},
        "death": {"roll": math.radians(90), "legs": (-0.40, 0.50, 0.3, -0.40, 0.80, -0.6, 0.4), "legs_up": (-0.2, 0.4, 0.2, -0.2, 0.6, -0.5, 0.3),
                  "neck1": 0.20, "neck2": 0.10, "head": -0.10, "neck_yaw": 0.2, "head_yaw": 0.1, "tail": 0.0, "sink": 0.002},
    },
}


def hare_clips(spec, rig):
    A = spec["anim"]
    hop = dict(A, gallop=A["walk"])
    return [("Idle", 80, lambda t: W.w_idle(rig, t, A)),
            ("Idle_2", 80, lambda t: W.w_idle(rig, t, A, look=0.45)),
            ("Idle_Headlow", 80, lambda t: W.w_idle(rig, t, A, low=1.0)),
            ("Alert", 80, lambda t: W.w_alert(rig, t, A)),
            ("Walk", A["walk"]["frames"], lambda t: W.w_bound(rig, t, hop)),
            ("Gallop", A["gallop"]["frames"], lambda t: W.w_bound(rig, t, A)),
            ("Eating", 144, lambda t: W.w_eat(rig, t, A)),
            ("Rest", 80, lambda t: W.w_rest(rig, t, A)),
            ("Hit", 12, lambda t: W.w_hit(rig, t, A)),
            ("Death", 24, lambda t: W.w_death(rig, t, A)),
            ("Carcass", 1, lambda t: W.w_death(rig, 1.0, A))]


if __name__ == "__main__":
    W.clip_table = hare_clips
    _cw = Q.clip_walk
    # the proof frames call clip_walk for the walk strip: the hare's walk is its hop
    Q.clip_walk = lambda rig, t, g: W.w_bound(rig, t, dict(HARE["anim"], gallop=HARE["anim"]["walk"])) if g is HARE["anim"]["walk"] else _cw(rig, t, g)
    W.run(HARE)
