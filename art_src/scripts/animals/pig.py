# The ranch pig (a Large-White-type sow: long deep barrel, heavy ham, short stout legs, wedge head carried
# low with a jowl, dished face, flat snout disc, pricked cupped ears, one curl in the tail).
# Rebuild + pictures:
#   blender -b --factory-startup -P art_src/scripts/animals/pig.py -- [--pics] [--noexport]
#   python tools/art_animal_sheets.py pig          (or both at once: tools/art_animal_build.sh pig)
# Writes assets/models/toon/ranch/pig.glb (one skinned mesh, 9 clips) and, with --pics, the picture
# frames into shots/full/pig_frames/; the second command lays them out as shots/full/art_pig_*.png.
# Coats (the game recolours by material name): pink (the file), black, saddleback (Main_Band stays pink),
# ginger. See "coats" below and quadlib.coat_table(PIG).
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import quadlib as Q


def S(top, bot, w, wt, pear=0.0, e=2.2):
    """A spine station from the two points a side photo gives: the top line and the under line (y, z)."""
    dy, dz = top[0] - bot[0], top[1] - bot[1]
    return {"c": ((top[0] + bot[0]) * 0.5, (top[1] + bot[1]) * 0.5), "tilt": math.degrees(math.atan2(dy, dz)),
            "hh": math.hypot(dy, dz) * 0.5, "w": w, "pear": pear, "e": e, "wt": wt}


POLL = (-0.585, 0.600)        # where the head hinges on the neck (y, z)
HEAD_DROP = 13.0              # degrees the whole head is carried nose-down from the traced profile


def nod(p, deg=HEAD_DROP):
    """A head point (y, z) turned nose-down about the poll."""
    a = math.radians(deg)
    dy, dz = p[0] - POLL[0], p[1] - POLL[1]
    return (POLL[0] + dy * math.cos(a) - dz * math.sin(a), POLL[1] + dy * math.sin(a) + dz * math.cos(a))


def H(top, bot, w, wt, pear=0.0, e=2.2, deg=HEAD_DROP):
    return S(nod(top, deg), nod(bot, deg), w, wt, pear, e)


def h3(p, deg=HEAD_DROP):
    """A head point (x, y, z) carried with the head."""
    q = nod((p[1], p[2]), deg)
    return (p[0], q[0], q[1])


def hdir(n, deg=HEAD_DROP):
    a = math.radians(deg)
    return (n[0], n[1] * math.cos(a) - n[2] * math.sin(a), n[1] * math.sin(a) + n[2] * math.cos(a))


ALL = ["spine", 0, 1, 2, 3, 4, "belly"]
PINK, PINK_LIGHT, SNOUT = "#eeb2a3", "#f8d3c7", "#dc9085"
EAR_BASE = h3((0.080, -0.632, 0.662))
EAR_TIP = (EAR_BASE[0] + 0.105, EAR_BASE[1] - 0.105, EAR_BASE[2] + 0.200)     # pricked: up, forward and a little out

PIG = {
    "name": "pig",
    "palette": {"coat": PINK, "light": PINK_LIGHT, "band": PINK, "snout": SNOUT,
                "hoof": "#8d7868", "eye": "#2a1c18", "pupil": "#120e0d"},
    "mat_names": {"coat": "Main", "light": "Main_Light", "band": "Main_Band", "snout": "Muzzle",
                  "hoof": "Hooves", "eye": "Eye", "pupil": "Eye_Black"},
    "coat_name": "pink",
    "coats": {
        "black": {"coat": "#3b3432", "light": "#4a4240", "band": "#3b3432", "snout": "#5a4947", "hoof": "#2b2523"},
        "saddleback": {"coat": "#3b3432", "light": "#463e3c", "band": PINK, "snout": "#5a4947", "hoof": "#4a3f39"},
        "ginger": {"coat": "#b46a3f", "light": "#c88a5c", "band": "#b46a3f", "snout": "#a8685a", "hoof": "#5a473c"},
    },
    # spine stations, rump -> nose, each from its top-line point and under-line point (y, z), then half width
    "trunk": [
        S((0.600, 0.660), (0.590, 0.500), 0.050, {"Back": 1}),
        S((0.598, 0.748), (0.570, 0.410), 0.120, {"Back": 1}),
        S((0.560, 0.802), (0.535, 0.345), 0.180, {"Back": 1}),
        S((0.480, 0.838), (0.460, 0.312), 0.218, {"Back": 1}, 0.04),
        S((0.350, 0.866), (0.345, 0.300), 0.232, {"Back": 1}, 0.08),
        S((0.180, 0.878), (0.180, 0.262), 0.240, {"Back": 0.7, "Torso": 0.3}, 0.12),      # loin: the top of the arch
        S((0.010, 0.872), (0.010, 0.255), 0.242, {"Back": 0.4, "Torso": 0.6}, 0.13),      # the belly hangs lowest here
        S((-0.150, 0.852), (-0.150, 0.270), 0.236, {"Back": 0.15, "Torso": 0.85}, 0.10),
        S((-0.295, 0.826), (-0.290, 0.295), 0.228, {"Torso": 1}, 0.05),                   # shoulders, chest floor
        S((-0.420, 0.800), (-0.390, 0.318), 0.204, {"Torso": 0.7, "Neck1": 0.3}, 0.04),
        S((-0.520, 0.768), (-0.452, 0.334), 0.180, {"Neck1": 0.5, "Neck2": 0.5}, 0.10),
        H((-0.605, 0.738), (-0.515, 0.342), 0.162, {"Neck2": 0.5, "Head": 0.5}, 0.16, 2.2, HEAD_DROP * 0.5),   # poll over the jowl
        H((-0.680, 0.680), (-0.590, 0.350), 0.150, {"Head": 1}, 0.14),                    # brow, cheeks
        H((-0.745, 0.605), (-0.670, 0.368), 0.118, {"Head": 1}, 0.04),                    # eyes: the face dishes here
        H((-0.800, 0.548), (-0.742, 0.385), 0.082, {"Head": 1}),                          # snout
        H((-0.868, 0.508), (-0.822, 0.372), 0.066, {"Head": 1}),
        H((-0.880, 0.522), (-0.826, 0.356), 0.086, {"Head": 1}, 0.0, 2.0),                # the snout disc: rim
        H((-0.896, 0.516), (-0.842, 0.350), 0.084, {"Head": 1}, 0.0, 2.0),                # ... and its flat face
    ],
    # (first span, last span, rows, tone). rows: "spine", 0..4 from the back down the side, "belly"
    "paint": [
        (2, 9, ["belly", 4], "light"),
        (7, 8, ALL, "band"),                     # shoulder band: pink here, the white belt of the saddleback coat
        (15, 16, ALL, "snout"),
    ],
    "rump_mat": "coat",
    "nose_mat": "snout",
    "legs": [
        {   # front: the shoulder stays under the skin, the leg leaves the body at the elbow; knee, short cannon
            "mats": ["band"], "hoof": 1.6, "hoof_len": 0.74,
            "pts": [
                {"p": (0.100, -0.322, 0.640), "rf": 0.085, "rs": 0.040, "wt": {"Torso": 1}},
                {"p": (0.120, -0.320, 0.530), "rf": 0.110, "rs": 0.060, "wt": {"Torso": 0.6, "FrontUpperLeg.L": 0.4}},
                {"p": (0.132, -0.314, 0.415), "rf": 0.100, "rs": 0.060, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (0.138, -0.322, 0.320), "rf": 0.088, "rs": 0.064, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (0.138, -0.330, 0.240), "rf": 0.064, "rs": 0.054, "wt": {"FrontUpperLeg.L": 1}},
                {"p": (0.137, -0.334, 0.200), "rf": 0.066, "rs": 0.056, "wt": {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}},
                {"p": (0.136, -0.330, 0.165), "rf": 0.053, "rs": 0.048, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (0.135, -0.326, 0.105), "rf": 0.048, "rs": 0.045, "wt": {"FrontLowerLeg.L": 1}},
                {"p": (0.135, -0.328, 0.078), "rf": 0.055, "rs": 0.051, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}},
                {"p": (0.135, -0.340, 0.050), "rf": 0.047, "rs": 0.046, "wt": {"FrontFoot.L": 1}},
            ],
        },
        {   # hind: the ham (stands a little behind the rump: two lobes), stifle, gaskin, hock (points back), cannon
            "mats": ["coat"], "hoof": 1.6, "hoof_len": 0.74,
            "pts": [
                {"p": (0.105, 0.450, 0.700), "rf": 0.125, "rs": 0.050, "wt": {"Back": 1}},
                {"p": (0.134, 0.458, 0.580), "rf": 0.168, "rs": 0.080, "wt": {"Back": 0.6, "BackLeg.L": 0.4}},
                {"p": (0.142, 0.455, 0.465), "rf": 0.160, "rs": 0.080, "wt": {"BackLeg.L": 1}},
                {"p": (0.146, 0.435, 0.375), "rf": 0.118, "rs": 0.068, "wt": {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}},
                {"p": (0.144, 0.468, 0.312), "rf": 0.084, "rs": 0.060, "wt": {"BackUpperLeg.L": 1}},
                {"p": (0.142, 0.502, 0.262), "rf": 0.064, "rs": 0.052, "wt": {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}},
                {"p": (0.141, 0.498, 0.220), "rf": 0.052, "rs": 0.047, "wt": {"BackLowerLeg.L": 1}},
                {"p": (0.140, 0.482, 0.108), "rf": 0.048, "rs": 0.045, "wt": {"BackLowerLeg.L": 1}},
                {"p": (0.140, 0.478, 0.080), "rf": 0.055, "rs": 0.051, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}},
                {"p": (0.140, 0.466, 0.050), "rf": 0.047, "rs": 0.046, "wt": {"BackFoot.L": 1}},
            ],
        },
    ],
    "tubes": [
        {   # tail: thin, one curl
            "sides": 5, "mats": ["coat"],
            "pts": [
                {"p": (0.000, 0.592, 0.750), "rf": 0.026, "rs": 0.024, "wt": {"Back": 1}, "t": (0.0, 0.9, 0.4)},
                {"p": (0.000, 0.652, 0.780), "rf": 0.019, "rs": 0.018, "wt": {"Back": 0.3, "Tail1": 0.7}},
                {"p": (0.020, 0.696, 0.768), "rf": 0.016, "rs": 0.015, "wt": {"Tail1": 1}},
                {"p": (0.038, 0.692, 0.720), "rf": 0.014, "rs": 0.013, "wt": {"Tail1": 1}},
                {"p": (0.018, 0.658, 0.700), "rf": 0.012, "rs": 0.011, "wt": {"Tail1": 1}},
                {"p": (-0.012, 0.666, 0.732), "rf": 0.010, "rs": 0.009, "wt": {"Tail1": 1}},
                {"p": (-0.010, 0.706, 0.748), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
        {   # dew claws, front (two small points behind the fetlock)
            "pair": True, "sides": 4, "mats": ["hoof"],
            "pts": [
                {"p": (0.160, -0.280, 0.084), "rf": 0.014, "rs": 0.013, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}, "t": (0.0, 0.5, -1.0)},
                {"p": (0.161, -0.262, 0.044), "rf": 0.0, "rs": 0.0, "wt": {"FrontFoot.L": 1}},
            ],
        },
        {
            "pair": True, "sides": 4, "mats": ["hoof"],
            "pts": [
                {"p": (0.110, -0.280, 0.084), "rf": 0.014, "rs": 0.013, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}, "t": (0.0, 0.5, -1.0)},
                {"p": (0.109, -0.262, 0.044), "rf": 0.0, "rs": 0.0, "wt": {"FrontFoot.L": 1}},
            ],
        },
        {   # dew claws, hind
            "pair": True, "sides": 4, "mats": ["hoof"],
            "pts": [
                {"p": (0.165, 0.526, 0.086), "rf": 0.014, "rs": 0.013, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}, "t": (0.0, 0.5, -1.0)},
                {"p": (0.166, 0.544, 0.046), "rf": 0.0, "rs": 0.0, "wt": {"BackFoot.L": 1}},
            ],
        },
        {
            "pair": True, "sides": 4, "mats": ["hoof"],
            "pts": [
                {"p": (0.115, 0.526, 0.086), "rf": 0.014, "rs": 0.013, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}, "t": (0.0, 0.5, -1.0)},
                {"p": (0.114, 0.544, 0.046), "rf": 0.0, "rs": 0.0, "wt": {"BackFoot.L": 1}},
            ],
        },
    ],
    # pricked ears with a broad base, cupped, leaning forward with a nodding tip; the darker inside faces front
    "ears": [{"shape": "blade", "base": EAR_BASE, "tip": EAR_TIP, "bw": 0.058, "hh": 0.090,
              "th": 0.024, "cup": 0.016, "flop": 0.026, "wide": (0.8, 0.55, 0.0), "at": 0.40, "mat_in": "snout",
              "wt": {"Ear.L": 1}}],
    "eyes": [{"c": h3((0.084, -0.715, 0.585)), "r": 0.018, "depth": 0.010, "pupil": "none", "wt": {"Head": 1}}],
    # nostrils on the disc
    "studs": [{"c": h3((0.028, -0.8727, 0.4444)), "n": hdir((0.0, -0.951, -0.309)), "r": 0.011, "depth": 0.004, "tall": 1.4,
               "mat": "pupil", "wt": {"Head": 1}}],
    # name, parent, head, tail  (.L bones are mirrored)
    "bones": [
        ("Body", None, (0, 0.05, 0.58), (0, 0.05, 0.68)),
        ("Back", "Body", (0, 0.10, 0.62), (0, 0.46, 0.64)),
        ("Torso", "Body", (0, 0.10, 0.62), (0, -0.33, 0.62)),
        ("Neck1", "Torso", (0, -0.410, 0.590), (0, -0.500, 0.585)),
        ("Neck2", "Neck1", (0, -0.500, 0.585), (0, -0.585, 0.565)),
        ("Head", "Neck2", (0, -0.585, 0.565), h3((0, -0.875, 0.432))),
        ("Ear.L", "Head", EAR_BASE, EAR_TIP),
        ("Tail1", "Back", (0, 0.605, 0.752), (0, 0.705, 0.757)),
        ("FrontUpperLeg.L", "Torso", (0.140, -0.316, 0.460), (0.137, -0.334, 0.200)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (0.137, -0.334, 0.200), (0.135, -0.328, 0.078)),
        ("FrontFoot.L", "FrontLowerLeg.L", (0.135, -0.328, 0.078), (0.135, -0.352, 0.0)),
        ("BackLeg.L", "Back", (0.142, 0.455, 0.580), (0.146, 0.435, 0.375)),
        ("BackUpperLeg.L", "BackLeg.L", (0.146, 0.435, 0.375), (0.142, 0.502, 0.262)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (0.142, 0.502, 0.262), (0.140, 0.478, 0.080)),
        ("BackFoot.L", "BackLowerLeg.L", (0.140, 0.478, 0.080), (0.140, 0.454, 0.0)),
        # markers at the hooves under the pack's names: the game measures the stride from them
        ("IKFrontLeg.L", "FrontFoot.L", (0.135, -0.350, 0.0), (0.135, -0.350, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (0.140, 0.456, 0.0), (0.140, 0.456, 0.03)),
    ],
    "contact": {"front": -0.350, "back": 0.456},
    # stands between the pack cow and the new goat in the comparison picture
    "lineup": [("cow", 1.55, -2.1), ("assets/models/toon/ranch/goat.glb", 1.233, 1.9)],
    "anim": {
        "walk": {"frames": 24, "stride": 0.30, "lift_f": 0.050, "lift_b": 0.045, "stance": 0.64,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.016, "bob": 0.005, "nod": 0.035},
        "trot": {"frames": 14, "stride": 0.42, "lift_f": 0.085, "lift_b": 0.070, "stance": 0.46,
                 "phases": {"HL": 0.0, "FR": 0.0, "HR": 0.5, "FL": 0.5}, "drop": 0.028, "bob": 0.012, "nod": 0.02,
                 "neck": 0.04, "bob_ph": 1.0},
        # rooting: the shoulders dip a little, the neck does the rest, the snout works the ground
        "eat": {"torso": 0.09, "pitch": 0.035, "dz": 0.018, "neck1": 0.30, "neck2": 0.14, "head": 0.02, "step": 0.6},
        "headlow": 0.40,
        # lying on the belly: front legs stretched forward, chin low, hind legs folded alongside
        "rest": {"down": 0.235, "front_fold": (-0.36, 0.035), "hind_fold": (-0.87, 0.25, -0.91, -0.3),
                 "neck1": 0.16, "neck2": 0.08, "head": -0.10},
        "death": {"roll": math.radians(90), "down": 0.345, "legs": (-0.25, 0.3, 0.2, 0.2, -0.15, 0.2, 0.2)},
    },
}


if __name__ == "__main__":
    Q.run(PIG)
