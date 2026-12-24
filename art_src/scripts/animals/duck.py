# The ranch duck (a Pekin-type farm duck: long boat-shaped body carried a little upright, a short upturned tail,
# a rounded head on a medium neck, a broad flat bill with a nail at the tip, short legs set far back,
# webbed orange feet). Rebuild + pictures:   tools/art_animal_build.sh duck
# Coats (by material name): white Pekin (the file), khaki, black.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B

LX = 0.050
T = B.st


def toe(tx, ty):
    return {"pts": [{"p": (LX, 0.010, 0.008), "rf": 0.006, "rs": 0.006, "wt": {"Foot.L": 1}},
                    {"p": (LX + tx * 0.55, 0.010 + ty * 0.55, 0.005), "rf": 0.004, "rs": 0.004, "wt": {"Foot.L": 1}},
                    {"p": (LX + tx, 0.010 + ty, 0.003), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]}


DUCK = {
    "name": "duck",
    "palette": {"coat": "#efe8d6", "speck": "#e4dcc8", "light": "#f7f2e6", "dark": "#d9d0bc", "beak": "#e8983a",
                "leg": "#e88a32", "comb": "#d07a2a", "eye": "#1d1712", "pupil": "#0b0907"},
    "mat_names": {"coat": "Main", "speck": "Main_Speck", "light": "Main_Light", "dark": "Main_Dark", "beak": "Beak",
                  "leg": "Legs", "comb": "Comb", "eye": "Eye", "pupil": "Eye_Black"},
    "coat_name": "pekin",
    "coats": {
        "khaki": {"coat": "#9a7a52", "speck": "#8a6a46", "light": "#b4956a", "dark": "#6a5034", "beak": "#5e6440", "leg": "#c8822e", "comb": "#4a5030"},
        "black": {"coat": "#24272b", "speck": "#2a3a33", "light": "#30363a", "dark": "#17191b", "beak": "#2c2c2a", "leg": "#3a3532", "comb": "#1c1c1a"},
    },
    "speck": {"on": ["coat"], "pct": 18},
    "trunk": [
        T((0.216, 0.240), (0.219, 0.226), 0.008, {"Body": 0.3, "Tail1": 0.7}),
        T((0.196, 0.250), (0.206, 0.200), 0.036, {"Body": 0.6, "Tail1": 0.4}),
        T((0.160, 0.252), (0.176, 0.140), 0.080, {"Body": 1}),
        T((0.100, 0.256), (0.110, 0.098), 0.110, {"Body": 1}, pear=0.12),
        T((0.030, 0.266), (0.035, 0.088), 0.120, {"Body": 1}, pear=0.15),
        T((-0.040, 0.282), (-0.040, 0.096), 0.115, {"Body": 0.5, "Torso": 0.5}, pear=0.12),
        T((-0.088, 0.298), (-0.110, 0.128), 0.095, {"Torso": 1}, pear=0.05),
        T((-0.104, 0.312), (-0.146, 0.190), 0.070, {"Torso": 1}),
        T((-0.104, 0.336), (-0.150, 0.272), 0.046, {"Torso": 0.4, "Neck1": 0.6}),
        T((-0.108, 0.362), (-0.150, 0.322), 0.037, {"Neck1": 1}),
        T((-0.114, 0.392), (-0.154, 0.350), 0.035, {"Neck1": 0.4, "Neck2": 0.6}),
        T((-0.126, 0.418), (-0.162, 0.372), 0.037, {"Neck2": 0.4, "Head": 0.6}),
        T((-0.148, 0.430), (-0.176, 0.380), 0.036, {"Head": 1}),
        T((-0.172, 0.424), (-0.190, 0.384), 0.027, {"Head": 1}),
        T((-0.188, 0.412), (-0.196, 0.390), 0.017, {"Head": 1}),
    ],
    "paint": [(0, 1, ["spine", 0, 1], "dark")],
    "rump_mat": "dark",
    "nose_mat": "beak",
    "legs": [{
        "mats": ["coat", "leg", "leg", "leg", "leg"], "sides": 6,
        "pts": [
            {"p": (LX - 0.006, 0.040, 0.140), "rf": 0.030, "rs": 0.026, "wt": {"Body": 1}},
            {"p": (LX, 0.036, 0.096), "rf": 0.024, "rs": 0.020, "wt": {"Body": 0.4, "Leg.L": 0.6}},
            {"p": (LX, 0.034, 0.080), "rf": 0.010, "rs": 0.009, "wt": {"Leg.L": 1}},
            {"p": (LX, 0.036, 0.062), "rf": 0.0095, "rs": 0.009, "wt": {"Leg.L": 0.5, "Shank.L": 0.5}},
            {"p": (LX, 0.022, 0.032), "rf": 0.0085, "rs": 0.0085, "wt": {"Shank.L": 1}},
            {"p": (LX, 0.012, 0.012), "rf": 0.009, "rs": 0.009, "wt": {"Shank.L": 0.5, "Foot.L": 0.5}},
        ],
        "toes": [toe(0.002, -0.058), toe(-0.022, -0.046), toe(0.026, -0.046)],
    }],
    "tubes": [
        {   # the bill: broad and flat, a little down-tilted, the nail at the tip
            "sides": 6, "mats": ["beak"], "tip": False,
            "pts": [
                {"p": (0.0, -0.186, 0.400), "rf": 0.0135, "rs": 0.0175, "wt": {"Head": 1}, "t": (0.0, -1.0, -0.22)},
                {"p": (0.0, -0.208, 0.394), "rf": 0.0085, "rs": 0.0200, "wt": {"Head": 1}},
                {"p": (0.0, -0.228, 0.388), "rf": 0.0062, "rs": 0.0215, "wt": {"Head": 1}},
                {"p": (0.0, -0.242, 0.383), "rf": 0.0052, "rs": 0.0180, "wt": {"Head": 1}},
                {"p": (0.0, -0.248, 0.380), "rf": 0.0032, "rs": 0.0100, "wt": {"Head": 1}},
            ],
        },
    ],
    "plates": [
        {   # webs between the toes
            "pair": True,
            "pts": [(LX, 0.010, 0.004), (LX + 0.025, -0.036, 0.003), (LX + 0.002, -0.056, 0.003), (LX - 0.021, -0.036, 0.003)],
            "n": (0, 0, 1), "th": 0.0025, "bulge": 0.0, "mat": "leg", "wt": {"Foot.L": 1}},
        {   # flight feathers: long, lying along the back, crossing over the tail root
            "pair": True,
            "pts": [(0.104, -0.020, 0.200), (0.112, 0.040, 0.170), (0.106, 0.110, 0.166), (0.092, 0.160, 0.186),
                    (0.080, 0.200, 0.214), (0.060, 0.216, 0.236), (0.062, 0.180, 0.246), (0.074, 0.110, 0.252),
                    (0.086, 0.030, 0.250)],
            "n": (1, 0, 0.5), "th": 0.007, "bulge": 0.008, "mat": "dark", "wt": {"Wing.L": 1}},
        {   # wing coverts
            "pair": True,
            "pts": [(0.082, -0.076, 0.262), (0.100, -0.088, 0.228), (0.114, -0.050, 0.186), (0.120, 0.020, 0.172),
                    (0.114, 0.090, 0.180), (0.100, 0.130, 0.200), (0.086, 0.140, 0.228), (0.076, 0.100, 0.256),
                    (0.074, 0.010, 0.272)],
            "n": (1, 0, 0.5), "th": 0.008, "bulge": 0.016, "mat": "speck", "wt": {"Wing.L": 1}},
    ],
    # the short tail: a flat fan of rounded feathers, tipped up
    "feathers": [{"base": (0.010 + 0.012 * i, 0.196, 0.238), "d": (0.22 * i, 0.90, 0.30), "s": (1.0, 0.0, 0.0),
                  "L": 0.050 - 0.005 * i, "w": 0.026, "mat": "coat", "wt": {"Tail1": 1}, "shape": "round"} for i in range(3)],
    "eyes": [{"c": (0.0330, -0.160, 0.406), "r": 0.0062, "depth": 0.0034, "wt": {"Head": 1}, "rim_mat": "pupil", "rim": 1.25}],
    "studs": [{"c": (0.0085, -0.214, 0.4010), "n": (0.3, 0.0, 1.0), "r": 0.0028, "depth": 0.0012, "mat": "comb", "wt": {"Head": 1}}],
    "bones": [
        ("Body", None, (0, 0.030, 0.180), (0, 0.030, 0.240)),
        ("Torso", "Body", (0, -0.010, 0.200), (0, -0.090, 0.240)),
        ("Neck1", "Torso", (0, -0.122, 0.270), (0, -0.130, 0.345)),
        ("Neck2", "Neck1", (0, -0.130, 0.345), (0, -0.140, 0.390)),
        ("Head", "Neck2", (0, -0.140, 0.390), (0, -0.250, 0.384)),
        ("Wing.L", "Torso", (0.086, -0.060, 0.250), (0.080, 0.200, 0.220)),
        ("Tail1", "Body", (0, 0.190, 0.236), (0, 0.240, 0.262)),
        ("Leg.L", "Body", (LX, 0.034, 0.130), (LX, 0.036, 0.062)),
        ("Shank.L", "Leg.L", (LX, 0.036, 0.062), (LX, 0.012, 0.012)),
        ("Foot.L", "Shank.L", (LX, 0.012, 0.012), (LX, -0.046, 0.003)),
        ("IKBackLeg.L", "Foot.L", (LX, -0.010, 0.0), (LX, -0.010, 0.03)),
    ],
    "contact": {},
    "lineup": [("assets/models/toon/ranch/hen.glb", 0.418, 0.50), ("assets/models/toon/ranch/goat.glb", 1.233, 1.4), ("shiba", 0.8, -1.0)],
    "lineup_cam": (0.1, 0.55, 11.0),
    "anim": {
        "walk": {"frames": 14, "stride": 0.075, "lift": 0.026, "stance": 0.60, "drop": 0.004, "bob": 0.004,
                 "waddle": 0.10, "yaw": 0.07, "bob_head": 0.008, "hold": 0.6, "sway": 0.010},
        "run": {"frames": 10, "stride": 0.15, "lift": 0.045, "stance": 0.42, "drop": 0.012, "bob": 0.008,
                "waddle": 0.12, "yaw": 0.05, "bob_head": 0.004, "hold": 0.5, "pitch": 0.12, "neck": 0.25,
                "wing": 0.35, "flap": 0.35},
        "eat": {"pitch": 0.48, "neck1": 0.70, "neck2": 0.35, "head": -0.20, "reach": 0.030, "dz": 0.014, "peck_n": 0.12, "tail": -0.2},
        "rest": {"down": 0.082, "fold": (1.0, -2.4, 1.3), "neck1": 0.25, "neck2": -0.25, "head": -0.05, "sink": 0.030},
        "death": {"roll": math.radians(86), "down": 0.092, "dx": 0.02, "legs": (-0.4, 0.9, 0.7)},
    },
}



def _low(p):
    """Short legs: everything above the ankle sits 22 mm lower."""
    x, y, z = p
    return (x, y, z - 0.022 * min(1.0, max(0.0, (z - 0.014) / 0.05)))


DUCK = B.remap(DUCK, _low, 1.0, "duck")
DUCK["anim"]["rest"]["down"] = 0.062
DUCK["anim"]["death"]["down"] = 0.072

if __name__ == "__main__":
    B.run(DUCK)
