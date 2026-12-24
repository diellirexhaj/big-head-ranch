# The ranch hen (a red-brown laying hen: deep keel, back sloping up to a tented tail, golden hackles on the
# neck, small single comb, short wattles, yellow legs with three toes forward and one back).
# Rebuild + pictures:   tools/art_animal_build.sh hen
#   (blender -b --factory-startup -P art_src/scripts/animals/hen.py -- --pics ; python tools/art_animal_sheets.py hen)
# Writes assets/models/toon/ranch/hen.glb (one skinned mesh, 9 clips). Coats (the game recolours by material
# name): red-brown (the file), white, speckled grey, black - see "coats" and quadlib.coat_table(HEN).
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B

LX = 0.042                      # how far each leg stands from the middle

T = B.st                        # station from (top point), (under point), half width, weights
HEN = {
    "name": "hen",
    "palette": {"coat": "#8a4122", "speck": "#7a3820", "light": "#c27a3a", "dark": "#3b2119", "beak": "#d9b25a",
                "leg": "#d8b04a", "comb": "#c4352b", "eye": "#c8762a", "pupil": "#120d0b"},
    "mat_names": {"coat": "Main", "speck": "Main_Speck", "light": "Main_Light", "dark": "Main_Dark", "beak": "Beak",
                  "leg": "Legs", "comb": "Comb", "eye": "Eye", "pupil": "Eye_Black"},
    "coats": {
        "white": {"coat": "#ece6d8", "speck": "#ddd6c6", "light": "#f4efe2", "dark": "#cfc8b8", "beak": "#e3c66e", "leg": "#e3c35c"},
        "speckled": {"coat": "#6e7178", "speck": "#bdbab3", "light": "#9a9da3", "dark": "#3e4046", "beak": "#cdb89a", "leg": "#bfb6a3"},
        "black": {"coat": "#24252a", "speck": "#2d3a33", "light": "#30333a", "dark": "#18191d", "beak": "#4a4442", "leg": "#3d3a3c"},
    },
    "speck": {"on": ["coat"], "pct": 24},
    # tail root -> beak base. T(top, under, half width): the two points of each cross-section in a side photo
    "trunk": [
        T((0.160, 0.310), (0.163, 0.298), 0.006, {"Body": 0.4, "Tail1": 0.6}),
        T((0.146, 0.314), (0.158, 0.274), 0.018, {"Body": 0.6, "Tail1": 0.4}),
        T((0.118, 0.324), (0.150, 0.214), 0.056, {"Body": 1}),
        T((0.072, 0.318), (0.104, 0.150), 0.080, {"Body": 1}, pear=0.12),
        T((0.020, 0.309), (0.036, 0.122), 0.092, {"Body": 1}, pear=0.15),
        T((-0.034, 0.300), (-0.034, 0.118), 0.094, {"Body": 0.5, "Torso": 0.5}, pear=0.12),
        T((-0.078, 0.296), (-0.094, 0.132), 0.086, {"Torso": 1}, pear=0.05),
        T((-0.100, 0.300), (-0.138, 0.182), 0.070, {"Torso": 1}),
        T((-0.110, 0.314), (-0.160, 0.242), 0.054, {"Torso": 0.6, "Neck1": 0.4}),
        T((-0.112, 0.338), (-0.160, 0.300), 0.042, {"Neck1": 1}),
        T((-0.116, 0.364), (-0.160, 0.334), 0.034, {"Neck1": 0.5, "Neck2": 0.5}),
        T((-0.126, 0.388), (-0.166, 0.354), 0.030, {"Neck2": 0.5, "Head": 0.5}),
        T((-0.146, 0.400), (-0.171, 0.360), 0.028, {"Head": 1}),
        T((-0.166, 0.396), (-0.180, 0.364), 0.022, {"Head": 1}),
        T((-0.181, 0.386), (-0.185, 0.372), 0.008, {"Head": 1}),
    ],
    # (first span, last span, rows, tone): rows "spine", 0..4 from the back down, "belly"
    "paint": [
        (6, 10, ["spine", 0, 1, 2, 3, 4, "belly"], "light"),     # golden hackles over the neck
        (5, 5, ["spine", 0, 1], "light"),
        (11, 12, [3, 4, "belly"], "comb"),                       # bare red face under the eye
    ],
    "rump_mat": "dark",
    "nose_mat": "comb",
    "beak": {"base": (-0.179, 0.380), "tip": (-0.204, 0.368), "w": 0.0095, "h": 0.0105, "hook": 0.35},
    "legs": [{
        "mats": ["coat", "coat", "coat", "leg", "leg", "leg"], "sides": 6,
        "pts": [
            {"p": (LX - 0.004, -0.010, 0.190), "rf": 0.030, "rs": 0.026, "wt": {"Body": 1}},
            {"p": (LX, 0.002, 0.140), "rf": 0.034, "rs": 0.029, "wt": {"Body": 0.3, "Leg.L": 0.7}},
            {"p": (LX, 0.016, 0.104), "rf": 0.021, "rs": 0.018, "wt": {"Leg.L": 1}},
            {"p": (LX, 0.019, 0.100), "rf": 0.0085, "rs": 0.0085, "wt": {"Leg.L": 1}},
            {"p": (LX, 0.022, 0.088), "rf": 0.0095, "rs": 0.009, "wt": {"Leg.L": 0.5, "Shank.L": 0.5}},
            {"p": (LX, 0.012, 0.050), "rf": 0.0075, "rs": 0.0075, "wt": {"Shank.L": 1}},
            {"p": (LX, 0.002, 0.020), "rf": 0.0085, "rs": 0.0085, "wt": {"Shank.L": 0.5, "Foot.L": 0.5}},
        ],
        "toes": [
            {"pts": [{"p": (LX, 0.0, 0.014), "rf": 0.0065, "rs": 0.006, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.001, -0.030, 0.006), "rf": 0.0045, "rs": 0.0045, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.002, -0.052, 0.003), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.0, 0.014), "rf": 0.006, "rs": 0.0055, "wt": {"Foot.L": 1}},
                     {"p": (LX - 0.011, -0.022, 0.006), "rf": 0.004, "rs": 0.004, "wt": {"Foot.L": 1}},
                     {"p": (LX - 0.018, -0.038, 0.003), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.0, 0.014), "rf": 0.006, "rs": 0.0055, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.013, -0.021, 0.006), "rf": 0.004, "rs": 0.004, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.021, -0.036, 0.003), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.002, 0.014), "rf": 0.005, "rs": 0.005, "wt": {"Foot.L": 1}},
                     {"p": (LX - 0.001, 0.016, 0.006), "rf": 0.0035, "rs": 0.0035, "wt": {"Foot.L": 1}},
                     {"p": (LX - 0.002, 0.026, 0.003), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
        ],
    }],
    "plates": [
        {   # single comb: four points, set on the crown from the beak back
            "pts": [(0.0032, -0.178, 0.382), (0.0032, -0.181, 0.398), (0.0032, -0.175, 0.413), (0.0032, -0.166, 0.405),
                    (0.0032, -0.158, 0.420), (0.0032, -0.149, 0.408), (0.0032, -0.140, 0.418), (0.0032, -0.133, 0.405),
                    (0.0032, -0.123, 0.410), (0.0032, -0.126, 0.392), (0.0032, -0.150, 0.394)],
            "n": (1, 0, 0), "th": 0.0064, "bulge": 0.0015, "mat": "comb", "wt": {"Head": 1}},
        {   # wattles: two short lobes under the beak
            "pair": True,
            "pts": [(0.0055, -0.181, 0.368), (0.0055, -0.184, 0.355), (0.0055, -0.179, 0.344), (0.0055, -0.172, 0.343),
                    (0.0055, -0.167, 0.352), (0.0055, -0.170, 0.364)],
            "n": (1, 0, 0), "th": 0.004, "bulge": 0.0015, "mat": "comb", "wt": {"Head": 1}},
        {   # flight feathers (secondaries and primaries), under the coverts, a feather step on the back edge
            "pair": True,
            "pts": [(0.090, -0.030, 0.200), (0.098, 0.010, 0.176), (0.096, 0.050, 0.178), (0.090, 0.080, 0.190),
                    (0.092, 0.090, 0.204), (0.082, 0.118, 0.210), (0.083, 0.128, 0.224), (0.068, 0.156, 0.238),
                    (0.064, 0.130, 0.256), (0.062, 0.080, 0.264), (0.068, 0.020, 0.258)],
            "n": (1, 0, 0.42), "th": 0.007, "bulge": 0.008, "mat": "dark", "wt": {"Wing.L": 1}},
        {   # wing coverts: the shoulder of the folded wing
            "pair": True,
            "pts": [(0.058, -0.074, 0.272), (0.079, -0.090, 0.240), (0.092, -0.070, 0.200), (0.099, -0.020, 0.186),
                    (0.098, 0.030, 0.192), (0.092, 0.064, 0.206), (0.082, 0.074, 0.228), (0.070, 0.070, 0.256),
                    (0.060, 0.030, 0.274), (0.056, -0.030, 0.284)],
            "n": (1, 0, 0.42), "th": 0.008, "bulge": 0.017, "mat": "speck", "wt": {"Wing.L": 1}},
    ],
    # the tail: a tent of dark feathers, the coverts in the coat colour lying over its root
    "feathers": B.tent((0.030, 0.140, 0.296), 4, 0.11, 0.036, (26, 56), 20, splay=0.04, mat="dark",
                       Ls=[0.092, 0.108, 0.118, 0.110])
                + B.tent((0.034, 0.112, 0.312), 3, 0.07, 0.034, (12, 30), 24, splay=0.0, mat="coat",
                         Ls=[0.070, 0.078, 0.074]),
    "eyes": [{"c": (0.0255, -0.157, 0.384), "r": 0.0068, "depth": 0.0035, "wt": {"Head": 1}, "rim_mat": "comb", "rim": 1.5}],
    "studs": [{"c": (0.0265, -0.141, 0.368), "n": (1, 0.1, -0.2), "r": 0.0062, "depth": 0.003, "mat": "comb", "wt": {"Head": 1}, "sides": 5}],
    # name, parent, head, tail  (.L bones are mirrored)
    "bones": [
        ("Body", None, (0, 0.0, 0.200), (0, 0.0, 0.260)),
        ("Torso", "Body", (0, -0.020, 0.220), (0, -0.100, 0.250)),
        ("Neck1", "Torso", (0, -0.124, 0.262), (0, -0.136, 0.322)),
        ("Neck2", "Neck1", (0, -0.136, 0.322), (0, -0.142, 0.366)),
        ("Head", "Neck2", (0, -0.142, 0.366), (0, -0.200, 0.374)),
        ("Wing.L", "Torso", (0.062, -0.060, 0.262), (0.072, 0.120, 0.236)),
        ("Tail1", "Body", (0, 0.140, 0.296), (0, 0.196, 0.372)),
        ("Leg.L", "Body", (LX, -0.006, 0.178), (LX, 0.022, 0.088)),
        ("Shank.L", "Leg.L", (LX, 0.022, 0.088), (LX, 0.002, 0.020)),
        ("Foot.L", "Shank.L", (LX, 0.002, 0.020), (LX, -0.046, 0.004)),
        ("IKBackLeg.L", "Foot.L", (LX, -0.012, 0.0), (LX, -0.012, 0.03)),
    ],
    "contact": {},
    "lineup": [("assets/models/toon/ranch/goat.glb", 1.233, 1.05), ("shiba", 0.8, -1.0)],
    "lineup_cam": (0.0, 0.55, 11.0),
    "anim": {
        "walk": {"frames": 16, "stride": 0.105, "lift": 0.034, "stance": 0.62, "drop": 0.006, "bob": 0.004,
                 "waddle": 0.035, "yaw": 0.03, "bob_head": 0.034, "hold": 0.72},
        "run": {"frames": 10, "stride": 0.19, "lift": 0.055, "stance": 0.42, "drop": 0.018, "bob": 0.010,
                "waddle": 0.05, "yaw": 0.02, "bob_head": 0.008, "hold": 0.5, "pitch": 0.22, "neck": 0.25,
                "wing": 0.45, "flap": 0.30},
        "eat": {"pitch": 0.52, "neck1": 0.62, "neck2": 0.55, "head": -0.18, "reach": 0.035, "dz": 0.024, "peck_n": 0.20, "tail": -0.35},
        "rest": {"down": 0.104, "fold": (1.15, -2.55, 1.35), "neck1": 0.30, "neck2": -0.20, "head": -0.12, "sink": 0.022},
        "death": {"roll": math.radians(88), "down": 0.112, "dx": 0.02, "legs": (-0.45, 0.9, 0.7)},
    },
}

if __name__ == "__main__":
    B.run(HEN)
