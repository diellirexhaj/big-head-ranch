# The chick (about two weeks old): a round fluffy body with no tail to speak of, a big round head on a short
# thick neck, a small beak, big dark eyes, wing stubs, short legs. Same bones and clips as the hen, so the game
# drives it the same way; it is the young model of the hen ("hen_young" -> chick.glb).
# Rebuild + pictures:   tools/art_animal_build.sh chick
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B

LX = 0.016
T = B.st
CHICK = {
    "name": "chick",
    "palette": {"coat": "#f4be3e", "speck": "#eeb437", "light": "#fbdc84", "dark": "#e0a032", "beak": "#d98a30",
                "leg": "#e6aa4a", "comb": "#d98a30", "eye": "#17110c", "pupil": "#070504"},
    "mat_names": {"coat": "Main", "speck": "Main_Speck", "light": "Main_Light", "dark": "Main_Dark", "beak": "Beak",
                  "leg": "Legs", "comb": "Comb", "eye": "Eye", "pupil": "Eye_Black"},
    "coats": {
        "brown": {"coat": "#8c6236", "speck": "#6b4527", "light": "#e2c48c", "dark": "#5a3a20"},
        "black": {"coat": "#2c2925", "speck": "#3a3530", "light": "#d8c79c", "dark": "#1d1b19", "beak": "#5a4a3c", "leg": "#6a5a48"},
    },
    "speck": {"on": ["coat"], "pct": 16},
    "trunk": [
        T((0.047, 0.074), (0.049, 0.064), 0.006, {"Body": 0.4, "Tail1": 0.6}),
        T((0.040, 0.084), (0.044, 0.048), 0.021, {"Body": 1}),
        T((0.025, 0.093), (0.028, 0.034), 0.031, {"Body": 1}, pear=0.10),
        T((0.005, 0.097), (0.005, 0.028), 0.034, {"Body": 1}, pear=0.12),
        T((-0.016, 0.095), (-0.018, 0.030), 0.033, {"Body": 0.5, "Torso": 0.5}, pear=0.08),
        T((-0.031, 0.091), (-0.040, 0.043), 0.027, {"Torso": 1}),
        T((-0.030, 0.094), (-0.050, 0.058), 0.029, {"Torso": 0.5, "Neck1": 0.5}),
        T((-0.026, 0.103), (-0.058, 0.068), 0.030, {"Neck1": 0.5, "Neck2": 0.5}),
        T((-0.028, 0.115), (-0.064, 0.077), 0.030, {"Neck2": 0.4, "Head": 0.6}),
        T((-0.040, 0.122), (-0.071, 0.083), 0.029, {"Head": 1}),
        T((-0.055, 0.121), (-0.077, 0.088), 0.023, {"Head": 1}),
        T((-0.068, 0.113), (-0.080, 0.093), 0.013, {"Head": 1}),
        T((-0.0755, 0.106), (-0.079, 0.099), 0.0045, {"Head": 1}),
    ],
    "paint": [
        (1, 5, ["belly", 4], "light"),
        (6, 7, ["belly", 4, 3], "light"),
        (9, 11, [4, "belly"], "light"),
    ],
    "rump_mat": "coat",
    "nose_mat": "light",
    "beak": {"base": (-0.0760, 0.1030), "tip": (-0.0905, 0.0980), "w": 0.0052, "h": 0.0058, "hook": 0.2},
    "legs": [{
        "mats": ["coat", "coat", "leg", "leg", "leg"], "sides": 6,
        "pts": [
            {"p": (LX - 0.002, -0.002, 0.046), "rf": 0.011, "rs": 0.010, "wt": {"Body": 1}},
            {"p": (LX, 0.002, 0.032), "rf": 0.010, "rs": 0.009, "wt": {"Body": 0.3, "Leg.L": 0.7}},
            {"p": (LX, 0.004, 0.027), "rf": 0.0032, "rs": 0.0032, "wt": {"Leg.L": 1}},
            {"p": (LX, 0.005, 0.022), "rf": 0.0036, "rs": 0.0035, "wt": {"Leg.L": 0.5, "Shank.L": 0.5}},
            {"p": (LX, 0.002, 0.012), "rf": 0.0030, "rs": 0.0030, "wt": {"Shank.L": 1}},
            {"p": (LX, 0.001, 0.006), "rf": 0.0032, "rs": 0.0032, "wt": {"Shank.L": 0.5, "Foot.L": 0.5}},
        ],
        "toes": [
            {"pts": [{"p": (LX, 0.0, 0.004), "rf": 0.0025, "rs": 0.0024, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.0005, -0.015, 0.001), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.0, 0.004), "rf": 0.0024, "rs": 0.0022, "wt": {"Foot.L": 1}},
                     {"p": (LX - 0.007, -0.011, 0.001), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.0, 0.004), "rf": 0.0024, "rs": 0.0022, "wt": {"Foot.L": 1}},
                     {"p": (LX + 0.008, -0.011, 0.001), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
            {"pts": [{"p": (LX, 0.001, 0.004), "rf": 0.002, "rs": 0.002, "wt": {"Foot.L": 1}},
                     {"p": (LX, 0.008, 0.001), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]},
        ],
    }],
    "plates": [
        {   # wing stubs
            "pair": True,
            "pts": [(0.030, -0.022, 0.078), (0.034, -0.026, 0.064), (0.036, -0.012, 0.050), (0.035, 0.008, 0.048),
                    (0.031, 0.026, 0.056), (0.027, 0.030, 0.064), (0.027, 0.012, 0.076), (0.028, -0.008, 0.080)],
            "n": (1, 0, 0.35), "th": 0.004, "bulge": 0.006, "mat": "dark", "wt": {"Wing.L": 1}},
    ],
    "feathers": [],
    "eyes": [{"c": (0.0250, -0.051, 0.1080), "r": 0.0056, "depth": 0.0030, "wt": {"Head": 1}, "rim_mat": "pupil", "rim": 1.18}],
    "bones": [
        ("Body", None, (0, 0.0, 0.060), (0, 0.0, 0.080)),
        ("Torso", "Body", (0, -0.010, 0.062), (0, -0.034, 0.070)),
        ("Neck1", "Torso", (0, -0.040, 0.076), (0, -0.043, 0.088)),
        ("Neck2", "Neck1", (0, -0.043, 0.088), (0, -0.046, 0.095)),
        ("Head", "Neck2", (0, -0.046, 0.095), (0, -0.082, 0.100)),
        ("Wing.L", "Torso", (0.030, -0.016, 0.072), (0.030, 0.026, 0.062)),
        ("Tail1", "Body", (0, 0.040, 0.070), (0, 0.052, 0.080)),
        ("Leg.L", "Body", (LX, -0.002, 0.042), (LX, 0.005, 0.022)),
        ("Shank.L", "Leg.L", (LX, 0.005, 0.022), (LX, 0.001, 0.006)),
        ("Foot.L", "Shank.L", (LX, 0.001, 0.006), (LX, -0.014, 0.001)),
        ("IKBackLeg.L", "Foot.L", (LX, -0.004, 0.0), (LX, -0.004, 0.012)),
    ],
    "contact": {},
    "lineup": [("assets/models/toon/ranch/hen.glb", 0.418, 0.42), ("assets/models/toon/ranch/rooster.glb", 0.533, -0.45)],
    "lineup_cam": (0.0, 0.24, 4.2),
    "anim": {
        "walk": {"frames": 10, "stride": 0.030, "lift": 0.011, "stance": 0.60, "drop": 0.002, "bob": 0.002,
                 "waddle": 0.05, "yaw": 0.04, "bob_head": 0.008, "hold": 0.70},
        "run": {"frames": 8, "stride": 0.052, "lift": 0.018, "stance": 0.42, "drop": 0.004, "bob": 0.004,
                "waddle": 0.06, "yaw": 0.03, "bob_head": 0.002, "hold": 0.5, "pitch": 0.15, "neck": 0.10,
                "wing": 0.45, "flap": 0.45},
        "eat": {"pitch": 0.45, "neck1": 0.45, "neck2": 0.30, "head": -0.10, "reach": 0.004, "dz": 0.006, "peck_n": 0.22, "tail": -0.2},
        "rest": {"down": 0.024, "fold": (1.1, -2.5, 1.3), "neck1": 0.25, "neck2": -0.15, "head": -0.1, "sink": 0.006},
        "death": {"roll": math.radians(86), "down": 0.030, "dx": 0.006, "legs": (-0.45, 0.9, 0.7)},
    },
}

if __name__ == "__main__":
    B.run(CHICK)
