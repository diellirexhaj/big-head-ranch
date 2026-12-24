# The deer of the hunting grounds: a white-tailed doe and the buck (bigger, thick neck, antlers).
# All legs and neck, a short deep body, big ears, a tail that is brown above and white below (it goes up
# like a flag when the deer runs).
# Rebuild + pictures (doe is the default; "buck" builds the buck):
#   blender -b --factory-startup -P art_src/scripts/animals/deer.py -- [buck] [--pics | --quick] [--noexport]
#   python tools/art_wild_sheets.py doe      (or buck)
# Writes assets/models/toon/ranch/doe.glb / buck.glb: one skinned mesh, the pack's bone names, clips
# Idle, Idle_2, Idle_Headlow, Alert, Walk, Gallop (bounding), Eating, Rest, Death, Carcass.
import sys, os, math, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wildlib as W

FX, HX = 0.082, 0.092          # how far the front / hind legs stand from the middle

DOE = {
    "name": "doe",
    "palette": {"coat": "#a47a52", "dark": "#6f513a", "light": "#f1e8d6", "horn": "#bfa67a",
                "hoof": "#2a211c", "muzzle": "#2b2321", "eye": "#3a2a1c", "pupil": "#120e0c"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "horn": "Horns",
                  "hoof": "Hooves", "muzzle": "Muzzle", "eye": "Eye", "pupil": "Eye_Black"},
    # spine stations, rump -> nose. c = centre (y, z); tilt = how far the section leans back (deg);
    # hh = half height; w = half width; pear > 0 = wider low (belly), < 0 = wider high (hip bones)
    "trunk": [
        {"c": (0.522, 0.838), "tilt": 10, "hh": 0.046, "w": 0.038, "wt": {"Back": 1}},
        {"c": (0.488, 0.796), "tilt": 6, "hh": 0.126, "w": 0.096, "pear": -0.10, "wt": {"Back": 1}},
        {"c": (0.385, 0.792), "tilt": 2, "hh": 0.176, "w": 0.142, "pear": -0.08, "e": 2.3, "wt": {"Back": 1}},
        {"c": (0.235, 0.790), "tilt": 0, "hh": 0.152, "w": 0.142, "pear": 0.02, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.075, 0.760), "tilt": 0, "hh": 0.178, "w": 0.158, "pear": 0.12, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (-0.085, 0.742), "tilt": 0, "hh": 0.198, "w": 0.160, "pear": 0.10, "wt": {"Back": 0.15, "Torso": 0.85}},
        {"c": (-0.222, 0.738), "tilt": 2, "hh": 0.214, "w": 0.142, "pear": 0.02, "e": 2.2, "wt": {"Torso": 1}},
        {"c": (-0.300, 0.800), "tilt": 30, "hh": 0.185, "w": 0.112, "wt": {"Torso": 0.8, "Neck1": 0.2}},
        {"c": (-0.372, 0.890), "tilt": 48, "hh": 0.125, "w": 0.078, "wt": {"Torso": 0.4, "Neck1": 0.6}},
        {"c": (-0.432, 1.010), "tilt": 60, "hh": 0.082, "w": 0.058, "wt": {"Neck1": 0.6, "Neck2": 0.4}},
        {"c": (-0.466, 1.122), "tilt": 66, "hh": 0.064, "w": 0.050, "wt": {"Neck2": 1}},
        {"c": (-0.494, 1.202), "tilt": 36, "hh": 0.064, "w": 0.056, "wt": {"Neck2": 0.5, "Head": 0.5}},
        {"c": (-0.545, 1.235), "tilt": 0, "hh": 0.079, "w": 0.073, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.613, 1.215), "tilt": -16, "hh": 0.073, "w": 0.068, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.690, 1.173), "tilt": -22, "hh": 0.052, "w": 0.047, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.756, 1.140), "tilt": -24, "hh": 0.040, "w": 0.037, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.795, 1.121), "tilt": -26, "hh": 0.030, "w": 0.030, "e": 2.4, "wt": {"Head": 1}},
    ],
    # (first span, last span, rows, tone). rows: "spine", 0..4 from the back down the side, "belly"
    "paint": [
        (0, 10, ["spine"], "dark"),
        (1, 5, ["belly"], "light"), (2, 4, [4], "light"),
        (0, 0, [2, 3, 4, "belly"], "light"), (1, 1, [4], "light"),
        (10, 11, ["belly", 4], "light"),
        (12, 14, ["belly", 4], "light"),
        (12, 12, ["spine", 0], "dark"),
        (14, 14, [1, 2, 3], "light"),
        (15, 15, ["spine", 0, 1, 2, 3], "muzzle"), (15, 15, [4, "belly"], "light"),
    ],
    "rump_mat": "light",
    "nose_mat": "muzzle",
    "legs": [
        {   # front: shoulder blade, shoulder mass, elbow, forearm, knee, cannon, fetlock, pastern
            "mats": ["coat", "coat", "coat", "coat", "coat", "coat", "coat", "dark", "dark"],
            "hoof": 0.88,
            "pts": [
                {"p": (FX - 0.012, -0.288, 0.850), "rf": 0.072, "rs": 0.030, "wt": {"Torso": 1}},
                {"p": (FX + 0.002, -0.284, 0.730), "rf": 0.088, "rs": 0.048, "wt": {"Torso": 0.6, "FrontUpperLeg.L": 0.4}},
                {"p": (FX + 0.004, -0.262, 0.610), "rf": 0.060, "rs": 0.040, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.272, 0.490), "rf": 0.034, "rs": 0.029, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.278, 0.380), "rf": 0.025, "rs": 0.022, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.283, 0.338), "rf": 0.029, "rs": 0.025, "wt": {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}},
                {"p": (FX + 0.004, -0.277, 0.298), "rf": 0.019, "rs": 0.017, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (FX + 0.004, -0.275, 0.126), "rf": 0.016, "rs": 0.015, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (FX + 0.004, -0.277, 0.092), "rf": 0.023, "rs": 0.021, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}},
                {"p": (FX + 0.004, -0.289, 0.046), "rf": 0.020, "rs": 0.020, "wt": {"FrontFoot.L": 1}},
            ],
        },
        {   # hind: haunch, thigh, stifle, gaskin, hock (points back), cannon, fetlock, pastern
            "mats": ["coat", "coat", "coat", "coat", "coat", "coat", "coat", "dark", "dark"],
            "hoof": 0.88,
            "pts": [
                {"p": (HX - 0.016, 0.378, 0.895), "rf": 0.090, "rs": 0.030, "wt": {"Back": 1}},
                {"p": (HX + 0.000, 0.372, 0.785), "rf": 0.136, "rs": 0.052, "wt": {"Back": 0.6, "BackLeg.L": 0.4}},
                {"p": (HX + 0.002, 0.342, 0.670), "rf": 0.108, "rs": 0.050, "wt": {"BackLeg.L": 1}},
                {"p": (HX + 0.002, 0.332, 0.580), "rf": 0.062, "rs": 0.039, "wt": {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}},
                {"p": (HX + 0.002, 0.388, 0.488), "rf": 0.036, "rs": 0.029, "wt": {"BackUpperLeg.L": 1}},
                {"p": (HX + 0.002, 0.446, 0.404), "rf": 0.028, "rs": 0.024, "wt": {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}},
                {"p": (HX + 0.002, 0.448, 0.348), "rf": 0.020, "rs": 0.018, "wt": {"BackLowerLeg.L": 1}},
                {"p": (HX + 0.002, 0.436, 0.126), "rf": 0.017, "rs": 0.016, "wt": {"BackLowerLeg.L": 1}},
                {"p": (HX + 0.002, 0.430, 0.092), "rf": 0.024, "rs": 0.022, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}},
                {"p": (HX + 0.002, 0.418, 0.046), "rf": 0.021, "rs": 0.021, "wt": {"BackFoot.L": 1}},
            ],
        },
    ],
    "tubes": [
        {   # the tail: brown above, white below and along the edges; hangs, and stands up as the flag
            "sides": 6, "mats": ["dark"], "fmats": ("light", "dark", -0.5),
            "pts": [
                {"p": (0.0, 0.514, 0.852), "rf": 0.020, "rs": 0.036, "wt": {"Back": 1}, "t": (0.0, 0.5, -0.85)},
                {"p": (0.0, 0.552, 0.786), "rf": 0.024, "rs": 0.054, "wt": {"Back": 0.3, "Tail1": 0.7}},
                {"p": (0.0, 0.576, 0.694), "rf": 0.022, "rs": 0.052, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.588, 0.596), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
    ],
    "ears": [{"base": (0.057, -0.518, 1.288), "tip": (0.152, -0.470, 1.464), "W": 0.048, "D": 0.030, "face": (0.55, -0.80, 0.10),
              "mat_out": "coat", "mat_in": "light", "mat_tip": "dark", "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.0650, -0.611, 1.240), "r": 0.0240, "depth": 0.012, "mat": "pupil", "rim": "dark"}],
    # name, parent, head, tail  (.L bones are mirrored)
    "bones": [
        ("Body", None, (0, 0.06, 0.74), (0, 0.06, 0.84)),
        ("Back", "Body", (0, 0.10, 0.80), (0, 0.41, 0.83)),
        ("Torso", "Body", (0, 0.10, 0.80), (0, -0.30, 0.82)),
        ("Neck1", "Torso", (0, -0.345, 0.775), (0, -0.430, 1.000)),
        ("Neck2", "Neck1", (0, -0.430, 1.000), (0, -0.494, 1.202)),
        ("Head", "Neck2", (0, -0.494, 1.202), (0, -0.782, 1.127)),
        ("Ear.L", "Head", (0.057, -0.518, 1.288), (0.152, -0.470, 1.464)),
        ("Tail1", "Back", (0, 0.522, 0.838), (0, 0.588, 0.596)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.004, -0.270, 0.680), (FX + 0.004, -0.283, 0.338)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.004, -0.283, 0.338), (FX + 0.004, -0.277, 0.092)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.004, -0.277, 0.092), (FX + 0.004, -0.302, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.002, 0.368, 0.800), (HX + 0.002, 0.332, 0.580)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.002, 0.332, 0.580), (HX + 0.002, 0.446, 0.404)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.002, 0.446, 0.404), (HX + 0.002, 0.430, 0.092)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.002, 0.430, 0.092), (HX + 0.002, 0.406, 0.0)),
        # markers at the hooves under the pack's names: the game measures the stride from them
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.004, -0.298, 0.0), (FX + 0.004, -0.298, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.002, 0.408, 0.0), (HX + 0.002, 0.408, 0.03)),
    ],
    "contact": {"front": -0.298, "back": 0.408},
    # neighbours in the comparison picture: (file, its height in the game, place along the row)
    "lineup": [("assets/models/toon/people/farmer.glb", 1.75, -3.3), ("deer", 1.45, -1.7), ("assets/models/toon/ranch/goat.glb", 1.23, 1.7), ("stag", 1.9, 3.4)],
    "anim": {
        "idle": {"tail": 0.0},
        "walk": {"frames": 24, "stride": 0.52, "lift_f": 0.11, "lift_b": 0.085, "stance": 0.62,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.022, "bob": 0.006, "nod": 0.06},
        "gallop": {"frames": 12, "stride": 0.95, "lift_f": 0.30, "lift_b": 0.22, "stance": 0.28, "drop": 0.05, "bob": 0.05,
                   "pitch": 0.11, "flex": 0.10, "neck": 0.22, "tail": 2.5, "tail_wag": 0.25, "ear_back": 0.5},
        "alert": {"up": 0.20, "look": 0.32, "stamp": 0.11, "tail": 0.5, "tail_flick": 1.2, "tail_wag": 0.3, "ear_back": -0.08},
        "eat": {"torso": 0.15, "dz": 0.03, "neck2": 0.30, "head": -1.05, "step": 0.09},
        "rest": {"front_fold": (-0.04, 0.03, 0.3), "hind_fold": (-0.71, 1.29, -2.15, 0.1), "splay_h": 0.22, "splay_f": 0.10,
                 "neck1": -0.10, "head": 0.10, "look": 0.3},
        "death": {"roll": math.radians(90), "legs": (-0.45, 0.90, 0.4, -0.25, 0.35, -0.5, 0.3), "legs_up": (-0.15, 0.6, 0.3, 0.05, 0.2, -0.3, 0.3),
                  "neck1": 0.55, "neck2": 0.30, "head": -0.25, "neck_yaw": 0.5, "head_yaw": 0.2, "tail": 0.4},
    },
}


# a little more substance (next to the pack deer the first build read as sticks): legs 18% thicker below the
# shoulder and haunch, the barrel 6% wider
for _leg in DOE["legs"]:
    for _d in _leg["pts"][2:]:
        _d["rf"] *= 1.18
        _d["rs"] *= 1.18
for _i in range(1, 7):
    DOE["trunk"][_i]["w"] *= 1.06


def antler(pts, r0, sides=4):
    """One tine or beam through points, thick at the root, a point at the tip."""
    n = len(pts)
    out = []
    for i, p in enumerate(pts):
        r = r0 * (1.0 - i / float(n - 1)) ** 0.8 if i < n - 1 else 0.0
        out.append({"p": p, "rf": r, "rs": r, "wt": {"Head": 1}})
    return {"pair": True, "sides": sides, "mats": ["horn"], "pts": out}


def beam(pts, r0, r1):
    n = len(pts)
    out = []
    for i, p in enumerate(pts):
        r = r0 + (r1 - r0) * i / float(n - 1) if i < n - 1 else 0.0
        out.append({"p": p, "rf": r, "rs": r, "wt": {"Head": 1}})
    out[0]["t"] = (0.2, 0.25, 1.0)
    return {"pair": True, "sides": 5, "mats": ["horn"], "pts": out}


# the buck's antlers in the doe's own measures (they are scaled with the head): a main beam that rises,
# sweeps out and back and then curves forward over the face, with four tines standing up from it
ANTLERS = [
    beam([(0.036, -0.560, 1.285), (0.075, -0.545, 1.365), (0.165, -0.520, 1.445), (0.250, -0.535, 1.505),
          (0.292, -0.610, 1.540), (0.272, -0.705, 1.548), (0.208, -0.790, 1.528)], 0.030, 0.016),
    antler([(0.070, -0.548, 1.358), (0.060, -0.590, 1.420), (0.052, -0.610, 1.480)], 0.019),
    antler([(0.243, -0.532, 1.500), (0.258, -0.510, 1.620), (0.268, -0.498, 1.740)], 0.022),
    antler([(0.290, -0.610, 1.538), (0.303, -0.618, 1.635), (0.310, -0.624, 1.715)], 0.019),
    antler([(0.272, -0.702, 1.546), (0.278, -0.716, 1.606), (0.280, -0.726, 1.655)], 0.016),
]


def make_buck():
    """The buck from the doe's numbers: a tenth bigger, a neck half as thick again (the rut), a deeper
    chest, a heavier head, antlers."""
    b = copy.deepcopy(DOE)
    b["name"] = "buck"
    b["palette"] = dict(DOE["palette"], coat="#8d6a4b", dark="#5a4333")
    st = b["trunk"]
    for i, (kh, kw) in {6: (1.03, 1.06), 7: (1.14, 1.18), 8: (1.32, 1.40), 9: (1.64, 1.62), 10: (1.62, 1.55), 11: (1.32, 1.28),
                        12: (1.04, 1.06), 13: (1.04, 1.05), 14: (1.06, 1.08), 15: (1.06, 1.08), 16: (1.05, 1.06)}.items():
        st[i]["hh"] *= kh
        st[i]["w"] *= kw
    b["tubes"] = b["tubes"] + copy.deepcopy(ANTLERS)
    b["eyes"][0]["c"] = (DOE["eyes"][0]["c"][0] * 1.045, DOE["eyes"][0]["c"][1], DOE["eyes"][0]["c"][2])
    # the ears sit lower and wider, clear of the antlers
    b["ears"][0].update({"base": (0.066, -0.508, 1.272), "tip": (0.196, -0.452, 1.408)})
    b["bones"] = [(n, p, (0.066, -0.508, 1.272), (0.196, -0.452, 1.408)) if n == "Ear.L" else (n, p, h, t) for (n, p, h, t) in b["bones"]]
    b["palette"]["horn"] = "#d2bc8c"
    b = W.scaled(b, 1.10, "buck")
    b["lineup"] = [("assets/models/toon/people/farmer.glb", 1.75, -3.4), ("stag", 1.9, -1.8), ("assets/models/toon/ranch/doe.glb", 1.43, 1.7), ("deer", 1.45, 3.3)]
    A = b["anim"]
    A["alert"]["up"] = 0.16
    A["gallop"]["neck"] = 0.28
    # lying on its side the lower antler rests on the ground: the head turns up a little
    A["death"]["prop"] = {"neck_yaw": -0.45, "head_yaw": 0.0, "head_tilt": -0.8}
    return b


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    W.run(make_buck() if "buck" in args else DOE)
