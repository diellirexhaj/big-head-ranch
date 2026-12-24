"""Big Head Ranch - ammo boxes for the six ammo kinds of the gun shop (art seat; icons and shop shelves).
Run (from the project root):
  blender -b --factory-startup -P art_src/scripts/items/build_ammo.py
Writes assets/models/items/am_<kind>.glb (origin = middle of the box's foot). Blender Z up, front +Y.
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itemlib as I
from itemlib import F, P, sphere, rbox, cyl

F.PALETTE.update({
    'brass': (0.88, 0.68, 0.30), 'copper': (0.80, 0.46, 0.26), 'lead': (0.46, 0.46, 0.50),
    'ammogreen': (0.27, 0.40, 0.30), 'ammotan': (0.74, 0.62, 0.44), 'label': (0.97, 0.92, 0.80),
    'shellred': (0.78, 0.18, 0.16), 'shellbox': (0.30, 0.34, 0.46), 'flare': (0.92, 0.36, 0.14),
    'flarebox': (0.94, 0.78, 0.30), 'rocket': (0.80, 0.18, 0.20), 'rocketbox': (0.24, 0.40, 0.62),
    'starburst': (0.98, 0.84, 0.30), 'stick': (0.72, 0.56, 0.34), 'potato': (0.80, 0.62, 0.40),
    'crate': (0.70, 0.52, 0.32), 'inkband': (0.23, 0.16, 0.12),
})


def box(size, body, band, band_h=0.38, lid=True):
    """Card box standing on its foot: body, a printed label band round the middle, a lid line."""
    sx, sy, sz = size
    o = [P.soft_box((0, 0, sz / 2), (sx, sy, sz), body, r=0.004, seg=2)]
    o.append(P.soft_box((0, 0, sz * 0.48), (sx + 0.002, sy + 0.002, sz * band_h), band, r=0.002, seg=1))
    if lid:
        o.append(P.soft_box((0, 0, sz - 0.006), (sx + 0.004, sy + 0.004, 0.012), body, r=0.003, seg=1))
    return o


def round_(loc, r, h, case='brass', tip='copper', pointed=False, lie=False):
    """One cartridge standing (or lying along X) with its foot at loc."""
    x, y, z = loc
    rot = (0, 90, 0) if lie else (0, 0, 0)
    o = []
    if lie:
        o.append(cyl((x + h * 0.36, y, z + r), r, h * 0.72, case, 12, rot=rot, bevel=r * 0.15))
        o.append(cyl((x + h * 0.86, y, z + r), r * 0.9, h * 0.28, tip, 12, r2=r * (0.25 if pointed else 0.7), rot=rot))
    else:
        o.append(cyl((x, y, z + h * 0.36), r, h * 0.72, case, 12, bevel=r * 0.15))
        o.append(cyl((x, y, z + h * 0.86), r * 0.9, h * 0.28, tip, 12, r2=r * (0.25 if pointed else 0.7)))
    return o


def am_pistol():
    o = box((0.11, 0.075, 0.05), 'ammogreen', 'label')
    for x in (-0.03, -0.01, 0.01):
        o += round_((x, -0.052, 0), 0.0085, 0.045)
    return o


def am_rifle():
    o = box((0.15, 0.06, 0.05), 'ammotan', 'shellred', band_h=0.3)
    for x in (-0.035, -0.013, 0.009):
        o += round_((x, -0.046, 0), 0.0085, 0.1, pointed=True)
    return o


def am_shell():
    o = box((0.12, 0.07, 0.065), 'shellbox', 'label')
    for x in (-0.03, 0.0):
        o.append(cyl((x, -0.056, 0.008), 0.0145, 0.016, 'brass', 16, bevel=0.003))
        o.append(cyl((x, -0.056, 0.045), 0.0135, 0.06, 'shellred', 16, bevel=0.003))
    return o


def am_flare():
    o = box((0.1, 0.07, 0.07), 'flarebox', 'shellred', band_h=0.26)
    o.append(cyl((-0.012, -0.06, 0.008), 0.022, 0.016, 'brass', 18, bevel=0.003))
    o.append(cyl((-0.012, -0.06, 0.05), 0.021, 0.07, 'flare', 18, bevel=0.003))
    o.append(cyl((-0.012, -0.06, 0.088), 0.016, 0.008, 'label', 18, bevel=0.002))
    return o


def am_spud():
    o = []
    sx, sy, sz = 0.16, 0.11, 0.06
    for k, z in enumerate((0.012, 0.042)):                       # slatted crate
        for s in (-1, 1):
            o.append(P.soft_box((0, s * sy / 2, z), (sx, 0.008, 0.022), 'crate', r=0.002, seg=1))
            o.append(P.soft_box((s * sx / 2, 0, z), (0.008, sy, 0.022), 'crate', r=0.002, seg=1))
    for sx_ in (-1, 1):
        for sy_ in (-1, 1):
            o.append(P.soft_box((sx_ * (sx / 2 - 0.004), sy_ * (sy / 2 - 0.004), sz / 2), (0.012, 0.012, sz), 'darkwood', r=0.002, seg=1))
    o.append(P.soft_box((0, 0, 0.004), (sx, sy, 0.008), 'crate', r=0.002, seg=1))
    spots = [(-0.05, -0.022, 0.05, 20), (-0.005, -0.025, 0.052, -30), (0.045, -0.02, 0.05, 60), (-0.035, 0.025, 0.055, 5),
             (0.015, 0.022, 0.058, -70), (0.055, 0.03, 0.05, 35), (-0.015, 0.0, 0.075, 80), (0.03, 0.0, 0.074, -15)]
    for x, y, z, a in spots:
        o.append(rbox((x, y, z), (0.045, 0.034, 0.03), 'potato', p=0.8, seg=10, ring=6, rot=(0, 0, a)))
    return o


def am_rocket():
    o = box((0.12, 0.08, 0.06), 'rocketbox', 'starburst', band_h=0.3)
    for x in (-0.03, 0.0):
        o.append(cyl((x, -0.058, 0.055), 0.015, 0.075, 'rocket', 14, bevel=0.002))
        o.append(cyl((x, -0.058, 0.104), 0.0155, 0.026, 'starburst', 14, r2=0.001))
        o.append(cyl((x + 0.017, -0.058, 0.04), 0.0025, 0.08, 'stick', 6))
    return o


KINDS = [('am_pistol', am_pistol), ('am_rifle', am_rifle), ('am_shell', am_shell), ('am_flare', am_flare),
         ('am_spud', am_spud), ('am_rocket', am_rocket)]

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    for stem, fn in KINDS:
        if argv and stem not in argv:
            continue
        I.finish(fn(), stem, 'ammo', (0, 0, 0), 'Box on its foot (origin); the rounds lie in front, Godot -Z', 'two_hand_box')
    I.write_json()
