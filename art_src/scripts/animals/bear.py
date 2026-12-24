# The castle bear (Bear Woods): a brown bear at real size. Heavy, low-slung head, the shoulder hump higher than
# the hips, thick straight legs on big flat paws with pale claws, small round ears, a dished face with a long
# muzzle, a stub of a tail. Dark brown with grizzled (paler) hump and back, darker legs, a tan muzzle.
# Fight clips for scripts/ext/combat/combat_bear.gd: Idle, Idle_2, Walk, Gallop (the charge), Flee, Rear (rears
# up and roars), Attack (the swat with the right forepaw), Hit (flinch), Eating, Rest (asleep), Death, Carcass.
#   blender -b --factory-startup -P art_src/scripts/animals/bear.py -- [--pics | --quick] [--noexport]
#   python tools/art_wild_sheets.py bear bear
# Writes assets/models/toon/ranch/bear.glb (pack bone names, like the other animals).
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wildlib as W
import quadlib as Q
from quadlib import smooth, bump
from mathutils import Vector

FX, HX = 0.165, 0.165


def front_leg():
    return {   # shoulder blade, shoulder, elbow, forearm, forearm low, wrist, paw
        "mats": ["coat", "coat", "dark", "dark", "dark", "dark", "dark", "dark", "dark"],
        "foot": "paw", "paw": {"L": 0.165, "W": 0.074, "heel": 0.050},
        "pts": [
            {"p": (FX - 0.035, -0.400, 0.900), "rf": 0.140, "rs": 0.060, "wt": {"Torso": 1}},
            {"p": (FX + 0.000, -0.380, 0.720), "rf": 0.170, "rs": 0.100, "wt": {"Torso": 0.6, "FrontUpperLeg.L": 0.4}},
            {"p": (FX + 0.010, -0.360, 0.560), "rf": 0.135, "rs": 0.100, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (FX + 0.010, -0.372, 0.420), "rf": 0.110, "rs": 0.092, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (FX + 0.010, -0.380, 0.260), "rf": 0.092, "rs": 0.082, "wt": {"FrontUpperLeg.L": 1}},
            {"p": (FX + 0.010, -0.385, 0.150), "rf": 0.086, "rs": 0.078, "wt": {"FrontUpperLeg.L": 0.5, "FrontLowerLeg.L": 0.5}},
            {"p": (FX + 0.010, -0.390, 0.125), "rf": 0.082, "rs": 0.076, "wt": {"FrontLowerLeg.L": 1}},
            {"p": (FX + 0.010, -0.395, 0.108), "rf": 0.080, "rs": 0.075, "wt": {"FrontLowerLeg.L": 1}},
            {"p": (FX + 0.010, -0.400, 0.098), "rf": 0.079, "rs": 0.075, "wt": {"FrontLowerLeg.L": 0.5, "FrontFoot.L": 0.5}},
            {"p": (FX + 0.010, -0.402, 0.092), "rf": 0.077, "rs": 0.073, "wt": {"FrontFoot.L": 1}},
        ],
    }


def hind_leg():
    return {   # haunch, thigh, stifle, shin, hock (low: the bear walks on its soles), long flat foot
        "mats": ["coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark", "dark"],
        "foot": "paw", "paw": {"L": 0.215, "W": 0.074, "heel": 0.060},
        "pts": [
            {"p": (HX - 0.035, 0.760, 0.860), "rf": 0.170, "rs": 0.060, "wt": {"Back": 1}},
            {"p": (HX + 0.000, 0.740, 0.700), "rf": 0.220, "rs": 0.110, "wt": {"Back": 0.6, "BackLeg.L": 0.4}},
            {"p": (HX + 0.010, 0.690, 0.555), "rf": 0.180, "rs": 0.110, "wt": {"BackLeg.L": 1}},
            {"p": (HX + 0.010, 0.630, 0.450), "rf": 0.130, "rs": 0.100, "wt": {"BackLeg.L": 0.55, "BackUpperLeg.L": 0.45}},
            {"p": (HX + 0.010, 0.665, 0.320), "rf": 0.100, "rs": 0.086, "wt": {"BackUpperLeg.L": 1}},
            {"p": (HX + 0.010, 0.715, 0.180), "rf": 0.088, "rs": 0.078, "wt": {"BackUpperLeg.L": 0.5, "BackLowerLeg.L": 0.5}},
            {"p": (HX + 0.010, 0.718, 0.140), "rf": 0.082, "rs": 0.074, "wt": {"BackLowerLeg.L": 1}},
            {"p": (HX + 0.010, 0.712, 0.112), "rf": 0.080, "rs": 0.072, "wt": {"BackLowerLeg.L": 1}},
            {"p": (HX + 0.010, 0.705, 0.100), "rf": 0.079, "rs": 0.072, "wt": {"BackLowerLeg.L": 0.5, "BackFoot.L": 0.5}},
            {"p": (HX + 0.010, 0.700, 0.094), "rf": 0.077, "rs": 0.070, "wt": {"BackFoot.L": 1}},
        ],
    }


def claws(x, y, z, L, n=5, spread=0.11, wt=None):
    """Pale claws at the front edge of a paw, pointing forward and down (a tube each, pairs mirror)."""
    out = []
    for i in range(n):
        dx = (i - (n - 1) * 0.5) * spread / (n - 1)
        y0 = y - L + 0.012 + abs(dx) * 0.35
        out.append({"pair": True, "sides": 3, "mats": ["claw"], "pts": [
            {"p": (x + dx, y0, z), "rf": 0.009, "rs": 0.009, "wt": wt},
            {"p": (x + dx * 1.05, y0 - 0.035, z - 0.025), "rf": 0.006, "rs": 0.006, "wt": wt},
            {"p": (x + dx * 1.08, y0 - 0.052, z - 0.050), "rf": 0.0, "rs": 0.0, "wt": wt}]})
    return out


BEAR = {
    "name": "bear",
    "palette": {"coat": "#6b4a33", "dark": "#432d20", "light": "#9b7756", "tan": "#b08a62",
                "paw": "#2c211b", "muzzle": "#1b1513", "eye": "#2a1c14", "pupil": "#0f0b09", "claw": "#d9ccb2"},
    "mat_names": {"coat": "Main", "dark": "Main_Dark", "light": "Main_Light", "tan": "Muzzle_Light",
                  "paw": "Paws", "muzzle": "Muzzle", "eye": "Eye", "pupil": "Eye_Black", "claw": "Claws"},
    "trunk": [
        {"c": (0.930, 0.690), "tilt": 30, "hh": 0.060, "w": 0.055, "wt": {"Back": 1}},
        {"c": (0.885, 0.695), "tilt": 18, "hh": 0.175, "w": 0.160, "pear": -0.04, "wt": {"Back": 1}},
        {"c": (0.740, 0.692), "tilt": 4, "hh": 0.270, "w": 0.265, "pear": 0.02, "e": 2.2, "wt": {"Back": 1}},
        {"c": (0.500, 0.700), "tilt": 0, "hh": 0.280, "w": 0.290, "pear": 0.08, "e": 2.2, "wt": {"Back": 0.7, "Torso": 0.3}},
        {"c": (0.250, 0.705), "tilt": 0, "hh": 0.300, "w": 0.310, "pear": 0.12, "e": 2.2, "wt": {"Back": 0.4, "Torso": 0.6}},
        {"c": (0.000, 0.722), "tilt": 0, "hh": 0.325, "w": 0.300, "pear": 0.10, "e": 2.2, "wt": {"Back": 0.15, "Torso": 0.85}},
        {"c": (-0.220, 0.775), "tilt": -2, "hh": 0.358, "w": 0.280, "pear": 0.02, "e": 2.3, "wt": {"Torso": 1}},
        {"c": (-0.410, 0.782), "tilt": 8, "hh": 0.322, "w": 0.250, "pear": -0.02, "e": 2.2, "wt": {"Torso": 1}},
        {"c": (-0.560, 0.735), "tilt": 22, "hh": 0.255, "w": 0.215, "wt": {"Torso": 0.3, "Neck1": 0.7}},
        {"c": (-0.680, 0.712), "tilt": 16, "hh": 0.215, "w": 0.195, "wt": {"Neck1": 0.5, "Neck2": 0.5}},
        {"c": (-0.775, 0.702), "tilt": 6, "hh": 0.198, "w": 0.200, "e": 2.3, "wt": {"Neck2": 0.6, "Head": 0.4}},
        {"c": (-0.855, 0.702), "tilt": 0, "hh": 0.180, "w": 0.188, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-0.935, 0.690), "tilt": -6, "hh": 0.148, "w": 0.158, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-1.005, 0.664), "tilt": -12, "hh": 0.096, "w": 0.094, "e": 2.3, "wt": {"Head": 1}},
        {"c": (-1.075, 0.648), "tilt": -8, "hh": 0.076, "w": 0.070, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-1.135, 0.640), "tilt": -6, "hh": 0.060, "w": 0.055, "e": 2.4, "wt": {"Head": 1}},
        {"c": (-1.165, 0.638), "tilt": -6, "hh": 0.044, "w": 0.040, "e": 2.4, "wt": {"Head": 1}},
    ],
    "paint": [
        (3, 8, ["spine", 0], "light"),                    # grizzled hump and back
        (1, 7, ["belly", 4], "dark"),                      # darker under the barrel
        (7, 10, ["belly"], "dark"),
        (12, 12, ["spine"], "coat"),
        (13, 14, [2, 3, 4, "belly"], "tan"), (14, 14, ["spine", 0, 1], "tan"),
        (15, 15, ["spine", 0, 1, 2, 3, 4, "belly"], "muzzle"),
    ],
    "rump_mat": "coat",
    "nose_mat": "muzzle",
    "legs": [front_leg(), hind_leg()],
    "tubes": [
        {   # the stub of a tail
            "sides": 5, "mats": ["coat", "dark"],
            "pts": [
                {"p": (0.0, 0.905, 0.760), "rf": 0.045, "rs": 0.045, "wt": {"Back": 1}, "t": (0.0, 0.8, -0.6)},
                {"p": (0.0, 0.950, 0.715), "rf": 0.040, "rs": 0.040, "wt": {"Tail1": 1}},
                {"p": (0.0, 0.970, 0.665), "rf": 0.0, "rs": 0.0, "wt": {"Tail1": 1}},
            ],
        },
    ] + claws(FX + 0.010, -0.402 - 0.0, 0.040, 0.165 - 0.004, wt={"FrontFoot.L": 1})
      + claws(HX + 0.010, 0.700, 0.034, 0.215 - 0.010, spread=0.10, wt={"BackFoot.L": 1}),
    "ears": [{"base": (0.105, -0.800, 0.842), "tip": (0.138, -0.795, 0.935), "W": 0.052, "D": 0.030, "face": (0.35, -0.93, 0.10),
              "prof": [(0.0, 0.75), (0.30, 1.0), (0.66, 0.90), (0.90, 0.48), (1.0, 0.0)],
              "mat_out": "coat", "mat_in": "dark", "wt": {"Ear.L": 1}}],
    "eyes": [{"c": (0.098, -0.950, 0.738), "r": 0.017, "depth": 0.009, "tall": 0.80, "fwd": 0.45, "mat": "pupil", "rim": "dark"}],
    "bones": [
        ("Body", None, (0, 0.15, 0.70), (0, 0.15, 0.82)),
        ("Back", "Body", (0, 0.15, 0.74), (0, 0.92, 0.73)),
        ("Torso", "Body", (0, 0.15, 0.74), (0, -0.46, 0.78)),
        ("Neck1", "Torso", (0, -0.500, 0.775), (0, -0.680, 0.712)),
        ("Neck2", "Neck1", (0, -0.680, 0.712), (0, -0.790, 0.702)),
        ("Head", "Neck2", (0, -0.790, 0.702), (0, -1.160, 0.640)),
        ("Ear.L", "Head", (0.105, -0.800, 0.842), (0.138, -0.795, 0.935)),
        ("Tail1", "Back", (0, 0.940, 0.755), (0, 0.995, 0.665)),
        ("FrontUpperLeg.L", "Torso", (FX + 0.010, -0.370, 0.640), (FX + 0.010, -0.385, 0.150)),
        ("FrontLowerLeg.L", "FrontUpperLeg.L", (FX + 0.010, -0.385, 0.150), (FX + 0.010, -0.400, 0.098)),
        ("FrontFoot.L", "FrontLowerLeg.L", (FX + 0.010, -0.400, 0.098), (FX + 0.010, -0.540, 0.0)),
        ("BackLeg.L", "Back", (HX + 0.010, 0.740, 0.700), (HX + 0.010, 0.630, 0.450)),
        ("BackUpperLeg.L", "BackLeg.L", (HX + 0.010, 0.630, 0.450), (HX + 0.010, 0.715, 0.180)),
        ("BackLowerLeg.L", "BackUpperLeg.L", (HX + 0.010, 0.715, 0.180), (HX + 0.010, 0.705, 0.100)),
        ("BackFoot.L", "BackLowerLeg.L", (HX + 0.010, 0.705, 0.100), (HX + 0.010, 0.560, 0.0)),
        ("IKFrontLeg.L", "FrontFoot.L", (FX + 0.010, -0.460, 0.0), (FX + 0.010, -0.460, 0.03)),
        ("IKBackLeg.L", "BackFoot.L", (HX + 0.010, 0.620, 0.0), (HX + 0.010, 0.620, 0.03)),
    ],
    "contact": {"front": -0.460, "back": 0.620},
    "lineup": [("assets/models/toon/people/farmer.glb", 1.75, -3.6), ("stag", 1.9, -1.9), ("assets/models/toon/ranch/wolf_pack.glb", 1.0, 1.9),
               ("horse", 1.85, 3.9)],
    "lineup_view": (0.0, 0.0, 0.85, 22.0),
    "anim": {
        "idle": {"tail": 0.0, "wag": 0.2},
        "walk": {"frames": 32, "stride": 0.72, "lift_f": 0.15, "lift_b": 0.12, "stance": 0.62,
                 "phases": {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, "drop": 0.012, "bob": 0.014, "nod": 0.05, "neck": 0.10},
        "gallop": {"frames": 14, "stride": 1.55, "lift_f": 0.30, "lift_b": 0.24, "stance": 0.36, "drop": 0.05, "bob": 0.06,
                   "pitch": 0.10, "flex": 0.10, "neck": 0.22, "tail": 0.0, "tail_wag": 0.0, "ear_back": 0.6,
                   "phases": {"HL": 0.0, "HR": 0.10, "FL": 0.50, "FR": 0.60}, "curl_f": 0.9, "hock": -0.2, "curl_b": 0.5},
        "flee": {"frames": 12, "stride": 1.40, "lift_f": 0.26, "lift_b": 0.22, "stance": 0.36, "drop": 0.07, "bob": 0.05,
                 "pitch": 0.08, "flex": 0.12, "neck": 0.40, "tail": 0.0, "tail_wag": 0.0, "ear_back": 0.9,
                 "phases": {"HL": 0.0, "HR": 0.12, "FL": 0.52, "FR": 0.62}, "curl_f": 0.9, "hock": -0.2, "curl_b": 0.5},
        "alert": {"up": 0.12, "look": 0.3, "stamp": 0.0, "tail": 0.0, "tail_flick": 0.0, "tail_wag": 0.0, "ear_back": -0.1},
        "eat": {"torso": 0.14, "dz": 0.06, "neck2": 0.20, "head": -0.55, "step": 0.12, "wag": 0.0},
        "rest": {"front_fold": (-0.42, 0.04, 0.0), "hind_fold": (-0.85, 1.45, -1.6, 0.6), "splay_h": 0.30, "splay_f": 0.06,
                 "neck1": 0.42, "neck2": 0.10, "head": 0.25, "look": 0.04, "tail": 0.0, "doze": 1.0, "front_gap": 0.10},
        "death": {"roll": math.radians(88), "legs": (-0.30, 0.40, 0.3, -0.30, 0.40, -0.3, 0.3), "legs_up": (-0.15, 0.3, 0.2, 0.0, 0.25, -0.2, 0.2),
                  "neck1": 0.35, "neck2": 0.20, "head": -0.10, "neck_yaw": 0.25, "head_yaw": 0.1, "tail": 0.0, "drop_f": 0.35, "drop_h": 0.30},
        "rear": {"pitch": 1.30, "hip": 0.88, "neck1": 0.70, "head": 0.35, "roar": 0.30},
        "swat": {"pitch": 0.55, "hip": 0.95},
    },
}


# ---------------------------------------------------------------- the fight clips
def _body_for(rig, p, hip_h, hip_y=None):
    """Offsets (dy, dz) that keep the hips over the hind feet when the body pitches by p (negative = rears)."""
    R = rig.rest
    pb = R["Body"][0]
    hip = R["BackLeg.L"][0]
    rotd = Q.rot2(hip - pb, p)
    ty = rig.contact["back"] if hip_y is None else hip_y
    tgt = Vector((ty, hip.y * hip_h))
    off = tgt - pb - rotd
    return off.x, off.y


def _shoulder(rig, c):
    R = rig.rest
    pb = R["Body"][0]
    off = Vector((c.get("dy", 0.0), c.get("dz", 0.0)))
    return pb + off + Q.rot2(R["FrontUpperLeg.L"][0] - pb, c.get("pitch", 0.0) + c.get("torso", 0.0))


def _paws_up(rig, c, k, lift=(-0.30, -0.52), droop=0.9, right=None):
    """Front paws from the ground (k = 0) to hanging in front of the chest (k = 1). right: an IK target that
    replaces the right paw's (the swat)."""
    sh = _shoulder(rig, c)
    cf = rig.contact["front"]
    for key, extra in (("FL", 0.0), ("FR", 0.04)):
        gy, gz = cf + extra * k, 0.0
        hy, hz = sh.x + lift[0] + extra, max(0.0, sh.y + lift[1])
        y = gy + (hy - gy) * k
        z = gz + (hz - gz) * k
        c[key] = ("ik", y, z, droop * k)
    if right is not None:
        c["FR"] = right


def w_rear(rig, t, A):
    """Rears up on the hind legs, holds, roars (head up and swinging), comes down. One shot, 48 pictures."""
    g = A["rear"]
    k = smooth(t / 0.30) * (1.0 - smooth((t - 0.76) / 0.22))
    p = -g["pitch"] * k
    dy, dz = _body_for(rig, p, 1.0 - (1.0 - g["hip"]) * k)
    roar = Q.bump(t, 0.36, 0.70)
    c = {"pitch": p, "dy": dy, "dz": dz, "back": -0.10 * k, "torso": -0.08 * k,
         "neck1": g["neck1"] * k - 0.25 * roar, "neck2": 0.10 * k, "head": g["head"] * k - g["roar"] * roar,
         "head_yaw": 0.18 * math.sin(math.tau * 3.0 * t) * roar, "ear_back": 0.7 * roar, "blink": 0.0}
    _paws_up(rig, c, k)
    return Q.stand(rig, c)


def w_swat(rig, t, A):
    """Half rears, the right forepaw goes up and back, sweeps down and forward hard, the bear drops back onto its
    paws. 30 pictures. The game plays the hit at about 0.55."""
    g = A["swat"]
    k = smooth(t / 0.22) * (1.0 - smooth((t - 0.70) / 0.26))
    p = -g["pitch"] * k
    dy, dz = _body_for(rig, p, 1.0 - (1.0 - g["hip"]) * k)
    c = {"pitch": p, "dy": dy - 0.10 * Q.bump(t, 0.40, 0.75), "dz": dz, "back": -0.06 * k,
         "torso": -0.06 * k + 0.10 * Q.bump(t, 0.42, 0.70),
         "neck1": 0.45 * k + 0.20 * Q.bump(t, 0.42, 0.68), "head": 0.15 * k - 0.15 * Q.bump(t, 0.30, 0.50),
         "torso_yaw": 0.25 * Q.bump(t, 0.20, 0.50) - 0.30 * Q.bump(t, 0.45, 0.75), "neck_yaw": -0.25 * Q.bump(t, 0.42, 0.72),
         "ear_back": 0.8 * k}
    sh = _shoulder(rig, c)
    # the swing: wind up above the shoulder, then down and well forward, then back to the ground
    up = smooth((t - 0.14) / 0.24)
    strike = smooth((t - 0.40) / 0.14)
    back = smooth((t - 0.66) / 0.30)
    wy = sh.x - 0.05 + 0.10 * up - 0.85 * strike
    wz = sh.y - 0.40 + 0.75 * up - 1.00 * strike
    gy, gz = rig.contact["front"] + 0.04, 0.0
    ry = wy + (gy - wy) * back
    rz = max(0.0, wz + (gz - wz) * back)
    _paws_up(rig, c, k, right=("ik", ry, rz, 0.6 * (1.0 - back) - 0.4 * strike * (1.0 - back)))
    return Q.stand(rig, c)


def w_hit(rig, t, A):
    """Flinches: the head and shoulders jerk back and to the side, a stagger, then square again. 16 pictures."""
    j = Q.bump(t, 0.0, 0.55)
    s = Q.bump(t, 0.25, 0.95)
    c = {"dy": 0.09 * j, "dz": -0.03 * s, "pitch": -0.10 * j, "roll": 0.06 * s, "torso": -0.08 * j,
         "neck1": -0.25 * j, "head": 0.10 * j, "head_yaw": 0.35 * j, "neck_yaw": 0.25 * j, "ear_back": 0.9 * j,
         "blink": Q.bump(t, 0.05, 0.40)}
    return Q.stand(rig, c, fl=0.05 * j, fr=-0.03 * s)


def w_flee(rig, t, A):
    return W.w_bound(rig, t, dict(A, gallop=A["flee"]))


def bear_clips(spec, rig):
    A = spec["anim"]
    return [("Idle", 80, lambda t: W.w_idle(rig, t, A)),
            ("Idle_2", 80, lambda t: W.w_idle(rig, t, A, look=0.45)),
            ("Walk", A["walk"]["frames"], lambda t: Q.clip_walk(rig, t, A["walk"])),
            ("Gallop", A["gallop"]["frames"], lambda t: W.w_bound(rig, t, A)),
            ("Flee", A["flee"]["frames"], lambda t: w_flee(rig, t, A)),
            ("Rear", 48, lambda t: w_rear(rig, t, A)),
            ("Attack", 30, lambda t: w_swat(rig, t, A)),
            ("Hit", 16, lambda t: w_hit(rig, t, A)),
            ("Eating", 144, lambda t: W.w_eat(rig, t, A)),
            ("Rest", 80, lambda t: W.w_rest(rig, t, A)),
            ("Death", 30, lambda t: W.w_death(rig, t, A)),
            ("Carcass", 1, lambda t: W.w_death(rig, 1.0, A))]


# thicker columns of legs (the first build stood on posts too thin for the barrel)
for _leg, _from, _k in ((BEAR["legs"][0], 2, 1.18), (BEAR["legs"][1], 3, 1.15)):
    for _d in _leg["pts"][_from:]:
        _d["rf"] *= _k
        _d["rs"] *= _k
    _leg["paw"]["W"] *= 1.12

import bpy

if __name__ == "__main__":
    W.clip_table = bear_clips
    _orig = W.pictures
    W.pictures = lambda spec, ob, arm, rig, quick=False: (_orig(spec, ob, arm, rig, quick=quick), bear_extra(spec, ob, arm, rig))[0]

    def bear_extra(spec, ob, arm, rig):
        name = spec["name"]
        fr = os.path.join(W.ROOT, "shots", "full", name + "_frames")
        A = spec["anim"]
        ys = [v.co.y for v in ob.data.vertices]
        zs = [v.co.z for v in ob.data.vertices]
        k = max(max(zs) - min(zs), (max(ys) - min(ys)) * 0.95) / 1.233
        cy = (max(ys) + min(ys)) * 0.5
        cam = bpy.context.scene.camera
        for o in bpy.data.objects:
            if o.type in ("MESH", "ARMATURE") and o not in (ob, arm) and o.name != "Ground":
                o.hide_render = True
        for nm, fn, ts in (("rear", w_rear, (0.0, 0.15, 0.30, 0.50, 0.85, 1.0)), ("swat", w_swat, (0.0, 0.20, 0.38, 0.48, 0.56, 0.80)),
                           ("hit", w_hit, (0.0, 0.2, 0.45, 0.8)), ("flee", w_flee, (0.0, 0.25, 0.5, 0.75))):
            for i, t in enumerate(ts):
                W.set_pose(arm, rig, fn(rig, t, A))
                Q.shoot(cam, os.path.join(fr, "%s_%d.png" % (nm, i)), (0.0, cy - 0.2, 0.75 * k), (1, -0.25, 0.08), 8.0 * k, (560, 560))

    W.run(BEAR)
