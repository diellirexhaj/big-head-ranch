# The ranch goat (an Alpine-type milk goat: tan coat, dark back stripe and stockings, pale belly).
# Rebuild + pictures:
#   blender -b --factory-startup -P art_src/scripts/animals/goat.py -- [--pics] [--noexport]
#   python tools/art_animal_sheets.py goat
# Writes assets/models/toon/ranch/goat.glb (one skinned mesh, 9 clips) and, with --pics, the picture
# frames into shots/full/goat_frames/; the second command lays them out as shots/full/art_goat_*.png.
# A NEW ANIMAL: copy this file, rename GOAT and "name", change the numbers, run, look, change again.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import quadlib as Q

FX, HX = 0.096, 0.106          # how far the front / hind legs stand from the middle

GOAT = {
    "name": "goat",
    "palette": {"coat": "#b07a45", "dark": "#3a2a20", "light": "#ead9b8", "horn": "#8f8468",
                "hoof": "#2a211c", "muzzle": "#4b3b36", "eye": "#d8a13a", "pupil": "#100d0c"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "horn": "Horns",
                  "hoof": "Hooves", "muzzle": "Muzzle", "eye": "Eye", "pupil": "Eye_Black"},
    # colour sets on the same model (the game recolours by material name): Alpine tan (the file), Saanen white,
    # black with tan stockings, grey
    "coat_name": "alpine",
    "coats": {
        "white": {"coat": "#ebe5d8", "dark": "#d6cebf", "light": "#f4f0e7", "muzzle": "#d4b4a4", "horn": "#c9bfa4"},
        "black": {"coat": "#2b2725", "dark": "#a0703f", "light": "#3a332f", "muzzle": "#2c2422"},
        "grey": {"coat": "#8a867f", "dark": "#4a4642", "light": "#b3afa7", "muzzle": "#3c3735"},
    },
    # spine stations, rump -> nose. c = centre (y, z); tilt = how far the section leans back (deg);
    # hh = half height; w = half width; pear > 0 = wider low (belly), < 0 = wider high (hip bones)
    "trunk": [
        {"c": (0.462, 0.648), "tilt": 6, "hh": 0.058, "w": 0.046, "wt": {"Back": 1}},
        {"c": (0.430, 0.622), "tilt": 4, "hh": 0.124, "w": 0.100, "pear": -0.10, "wt": {"Back": 1}},
        {"c": (0.330, 0.622), "tilt": 2, "hh": 0.174, "w": 0.152, "pear": -0.08, "e": 2.3, "wt": {"Back": 1}},
        {"c": (0.185, 0.592), "tilt": 0, "hh": 0.196, "w": 0.180, "pear": 0.12, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.030, 0.570), "tilt": 0, "hh": 0.208, "w": 0.196, "pear": 0.17, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (-0.110, 0.584), "tilt": 0, "hh": 0.198, "w": 0.176, "pear": 0.10, "wt": {"Back": 0.15, "Torso": 0.85}},
        {"c": (-0.240, 0.612), "tilt": 3, "hh": 0.196, "w": 0.142, "pear": 0.02, "e": 2.2, "wt": {"Torso": 1}},
        {"c": (-0.320, 0.650), "tilt": 14, "hh": 0.182, "w": 0.110, "wt": {"Torso": 1}},
        {"c": (-0.372, 0.725), "tilt": 32, "hh": 0.148, "w": 0.078, "wt": {"Torso": 0.6, "Neck1": 0.4}},
        {"c": (-0.425, 0.835), "tilt": 52, "hh": 0.084, "w": 0.058, "wt": {"Neck1": 0.5, "Neck2": 0.5}},
        {"c": (-0.470, 0.930), "tilt": 56, "hh": 0.066, "w": 0.051, "wt": {"Neck2": 1}},
        {"c": (-0.500, 0.985), "tilt": 30, "hh": 0.064, "w": 0.055, "wt": {"Neck2": 0.5, "Head": 0.5}},
        {"c": (-0.545, 1.000), "tilt": 0, "hh": 0.078, "w": 0.066, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.600, 0.985), "tilt": -22, "hh": 0.070, "w": 0.065, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.655, 0.940), "tilt": -30, "hh": 0.052, "w": 0.047, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-0.715, 0.900), "tilt": -32, "hh": 0.038, "w": 0.037, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.748, 0.878), "tilt": -35, "hh": 0.025, "w": 0.027, "e": 2.4, "wt": {"Head": 1}},
    ],
    # (first span, last span, rows, tone). rows: "spine", 0..4 from the back down the side, "belly"
    "paint": [
        (0, 10, ["spine"], "dark"),
        (1, 7, ["belly", 4], "light"),
        (0, 0, [2, 3, 4, "belly"], "light"),
        (11, 14, ["belly", 4], "light"),
        (12, 14, ["spine"], "dark"),
        (15, 15, [2, 3, 4, "belly"], "light"),
        (15, 15, ["spine", 0, 1], "muzzle"),
    ],
    "rump_mat": "light",
    "nose_mat": "muzzle",
    "legs": [
        {   # front: shoulder mass, elbow, forearm, knee, cannon, fetlock, pastern
            "mats": ["coat", "coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark"],
            "pts": [
                {"p": (FX - 0.012, -0.275, 0.705), "rf": 0.070, "rs": 0.034, "wt": {"Torso": 1}},
                {"p": (FX + 0.002, -0.270, 0.600), "rf": 0.082, "rs": 0.052, "wt": {"Torso": 0.6, "FrontUpperLeg.L": 0.4}},
                {"p": (FX + 0.004, -0.248, 0.500), "rf": 0.060, "rs": 0.046, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.262, 0.400), "rf": 0.040, "rs": 0.034, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.268, 0.305), "rf": 0.030, "rs": 0.027, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (FX + 0.004, -0.272, 0.265), "rf": 0.034, "rs": 0.030, "wt": {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}},
                {"p": (FX + 0.004, -0.266, 0.228), "rf": 0.024, "rs": 0.022, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (FX + 0.004, -0.264, 0.112), "rf": 0.021, "rs": 0.020, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (FX + 0.004, -0.266, 0.085), "rf": 0.028, "rs": 0.026, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}},
                {"p": (FX + 0.004, -0.276, 0.050), "rf": 0.024, "rs": 0.024, "wt": {"FrontFoot.L": 1}},
            ],
        },
        {   # hind: haunch, thigh, stifle, gaskin, hock (points back), cannon, fetlock, pastern
            "mats": ["coat", "coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark"],
            "pts": [
                {"p": (HX - 0.016, 0.330, 0.730), "rf": 0.085, "rs": 0.034, "wt": {"Back": 1}},
                {"p": (HX + 0.000, 0.325, 0.630), "rf": 0.118, "rs": 0.054, "wt": {"Back": 0.6, "BackLeg.L": 0.4}},
                {"p": (HX + 0.002, 0.300, 0.530), "rf": 0.098, "rs": 0.052, "wt": {"BackLeg.L": 1}},
                {"p": (HX + 0.002, 0.297, 0.455), "rf": 0.062, "rs": 0.042, "wt": {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}},
                {"p": (HX + 0.002, 0.346, 0.380), "rf": 0.040, "rs": 0.032, "wt": {"BackUpperLeg.L": 1}},
                {"p": (HX + 0.002, 0.396, 0.315), "rf": 0.031, "rs": 0.027, "wt": {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}},
                {"p": (HX + 0.002, 0.398, 0.268), "rf": 0.023, "rs": 0.021, "wt": {"BackLowerLeg.L": 1}},
                {"p": (HX + 0.002, 0.390, 0.112), "rf": 0.021, "rs": 0.020, "wt": {"BackLowerLeg.L": 1}},
                {"p": (HX + 0.002, 0.386, 0.085), "rf": 0.028, "rs": 0.026, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}},
                {"p": (HX + 0.002, 0.376, 0.050), "rf": 0.024, "rs": 0.024, "wt": {"BackFoot.L": 1}},
            ],
        },
    ],
    "tubes": [
        {   # horns: swept up and back, drifting apart
            "pair": True, "sides": 5, "mats": ["horn"],
            "pts": [
                {"p": (0.030, -0.538, 1.060), "rf": 0.025, "rs": 0.018, "wt": {"Head": 1}, "t": (0.1, 0.1, 1.0)},
                {"p": (0.038, -0.527, 1.130), "rf": 0.022, "rs": 0.015, "wt": {"Head": 1}},
                {"p": (0.050, -0.497, 1.188), "rf": 0.017, "rs": 0.012, "wt": {"Head": 1}},
                {"p": (0.062, -0.450, 1.224), "rf": 0.011, "rs": 0.008, "wt": {"Head": 1}},
                {"p": (0.071, -0.392, 1.232), "rf": 0.0, "rs": 0.0, "wt": {"Head": 1}},
            ],
        },
        {   # beard
            "sides": 4, "mats": ["dark"],
            "pts": [
                {"p": (0.0, -0.662, 0.890), "rf": 0.016, "rs": 0.012, "wt": {"Head": 1}, "t": (0.0, 0.1, -1.0)},
                {"p": (0.0, -0.652, 0.842), "rf": 0.019, "rs": 0.012, "wt": {"Head": 1}},
                {"p": (0.0, -0.640, 0.795), "rf": 0.012, "rs": 0.008, "wt": {"Head": 1}},
                {"p": (0.0, -0.630, 0.758), "rf": 0.0, "rs": 0.0, "wt": {"Head": 1}},
            ],
        },
        {   # tail: short, carried up
            "sides": 5, "mats": ["dark"],
            "pts": [
                {"p": (0.0, 0.452, 0.690), "rf": 0.030, "rs": 0.028, "wt": {"Back": 1}, "t": (0.0, 0.6, 0.8)},
                {"p": (0.0, 0.490, 0.738), "rf": 0.025, "rs": 0.023, "wt": {"Back": 0.3, "Tail1": 0.7}},
                {"p": (0.0, 0.514, 0.790), "rf": 0.017, "rs": 0.015, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.522, 0.828), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
    ],
    "ears": [{"base": (0.056, -0.527, 1.012), "tip": (0.176, -0.500, 0.992), "hh": 0.030, "th": 0.009, "droop": -0.004, "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.0590, -0.603, 1.004), "r": 0.0200, "depth": 0.013, "wt": {"Head": 1}}],
    # name, parent, head, tail  (.L bones are mirrored)
    "bones": [
        ("Body", None, (0, 0.05, 0.62), (0, 0.05, 0.72)),
        ("Back", "Body", (0, 0.10, 0.66), (0, 0.36, 0.70)),
        ("Torso", "Body", (0, 0.10, 0.66), (0, -0.28, 0.69)),
        ("Neck1", "Torso", (0, -0.345, 0.665), (0, -0.425, 0.835)),
        ("Neck2", "Neck1", (0, -0.425, 0.835), (0, -0.500, 0.985)),
        ("Head", "Neck2", (0, -0.500, 0.985), (0, -0.735, 0.885)),
        ("Ear.L", "Head", (0.056, -0.527, 1.012), (0.176, -0.500, 0.992)),
        ("Tail1", "Back", (0, 0.470, 0.712), (0, 0.522, 0.828)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.004, -0.262, 0.585), (FX + 0.004, -0.272, 0.265)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.004, -0.272, 0.265), (FX + 0.004, -0.266, 0.085)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.004, -0.266, 0.085), (FX + 0.004, -0.292, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.002, 0.325, 0.640), (HX + 0.002, 0.297, 0.455)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.002, 0.297, 0.455), (HX + 0.002, 0.396, 0.315)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.002, 0.396, 0.315), (HX + 0.002, 0.386, 0.085)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.002, 0.386, 0.085), (HX + 0.002, 0.362, 0.0)),
        # markers at the hooves under the pack's names: the game measures the stride from them
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.004, -0.288, 0.0), (FX + 0.004, -0.288, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.002, 0.364, 0.0), (HX + 0.002, 0.364, 0.03)),
    ],
    "contact": {"front": -0.288, "back": 0.364},
    # pack animals to stand beside in the comparison picture: (file, its height in the game, place along the row)
    "lineup": [("cow", 1.55, -2.0), ("deer", 1.45, 2.0)],
    "anim": {
        "walk": {"frames": 24, "stride": 0.36, "lift_f": 0.075, "lift_b": 0.058, "stance": 0.62,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.020, "bob": 0.006, "nod": 0.05},
        "trot": {"frames": 14, "stride": 0.50, "lift_f": 0.115, "lift_b": 0.095, "stance": 0.46,
                 "phases": {"HL": 0.0, "FR": 0.0, "HR": 0.5, "FL": 0.5}, "drop": 0.035, "bob": 0.014, "nod": 0.03,
                 "neck": 0.10, "bob_ph": 1.0},
        "eat": {"torso": 0.14, "neck1": 1.60, "neck2": 0.26, "head": -1.13},
        "rest": {"down": 0.335, "front_fold": (0.06, 0.03), "hind_fold": (-0.87, 0.25, -0.91, -0.3)},
        "death": {"roll": math.radians(90), "down": 0.445, "legs": (-0.25, 0.3, 0.2, 0.2, -0.15, 0.2, 0.2)},
    },
}


if __name__ == "__main__":
    Q.run(GOAT)
