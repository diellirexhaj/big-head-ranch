"""Build assets/models/vehicle_kits/attach_points.json from the real body geometry.

Usage: blender -b --factory-startup -P attach_points.py

All values are in each model's OWN native glTF units/axes (+Y up, front = +Z, model left = +X),
exactly as the .glb is exported (before the game's per-vehicle scale and its 180 deg yaw).
Hand-picked stations (z of roof edges, y of grille, ...) are snapped onto the real surface with
ray casts so every point sits on the paint.
"""
import bpy, sys, os, json, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from measure_bodies import BODIES, ROOT, import_body, mesh_tris_g, bounds, WHEELS  # noqa

OUT = os.path.join(ROOT, 'assets', 'models', 'vehicle_kits', 'attach_points.json')
WHEEL_ORDER = ['wheel-front-left', 'wheel-front-right', 'wheel-back-left', 'wheel-back-right']
IGNORE = ('character', 'spoiler')   # kart driver (hidden in game); sedan-sports' own spoiler

# roof: (z0, z1) flat roof span along the length; ws: z of the windshield top edge
# hood: z of hood sample; grille/bumper/rear: y of the ray; rear_top: z of the sample (x = 0)
SPEC = {
    'hatchback-sports': dict(roof=(-0.93, 0.17), ws=0.16, hood=0.93, grille=0.53, bumper=0.27, rear=0.33, rear_top=-0.90),
    'truck':            dict(roof=(-0.02, 0.36), ws=0.36, hood=1.05, grille=0.57, bumper=0.25, rear=0.25, rear_top=-1.42,
                             cargo_bed=(-1.38, -0.26), bed_w=0.9),
    'sedan':            dict(roof=(-0.46, 0.16), ws=0.16, hood=0.86, grille=0.57, bumper=0.25, rear=0.25, rear_top=-1.12),
    'sedan-sports':     dict(roof=(-0.54, 0.16), ws=0.16, hood=0.74, grille=0.53, bumper=0.25, rear=0.25, rear_top=-1.10),
    'delivery':         dict(roof=(-1.55, 0.43), ws=0.88, hood=1.30, grille=0.57, bumper=0.25, rear=0.33, rear_top=-1.52),
    'van':              dict(roof=(-1.06, 0.56), ws=0.64, hood=1.04, grille=0.55, bumper=0.25, rear=0.25, rear_top=-1.06),
    'delivery-flat':    dict(roof=(0.51, 1.03), ws=1.03, hood=1.35, grille=0.57, bumper=0.25, rear=0.33, rear_top=-1.55,
                             cargo_bed=(-1.57, 0.45), bed_w=1.2),
    'tractor':          dict(roof=(-0.72, 0.12), ws=0.10, hood=0.62, grille=0.72, bumper=0.51, rear=0.51, rear_top=-0.70),
    'kart-oobi':        dict(roof=(-0.48, -0.32), ws=None, hood=0.50, grille=0.32, bumper=0.20, rear=0.24, rear_top=-0.48,
                             ws_fixed=(0.17, 0.50, -0.38), roof_w=0.36),
    'suv':              dict(roof=(-0.93, 0.29), ws=0.40, hood=0.88, grille=0.62, bumper=0.34, rear=0.32, rear_top=-0.92),
    'snowmobile':       dict(roof=(-0.57, 0.03), ws=None, hood=0.50, grille=0.33, bumper=0.19, rear=0.18, rear_top=-0.66,
                             ws_fixed=(0.17, 0.68, 0.27), roof_w=0.42),
}
NOTES = {
    'truck': 'cab roof is short (0.4 long); cargo_bed = centre of the open bed floor, good for presents',
    'delivery': 'roof_top is the cargo-box top (vent bump +0.05 at z -1.0..-0.65); windshield points are the cab',
    'delivery-flat': 'roof_top is the small cab roof; cargo_bed = centre of the flat deck',
    'sedan-sports': "has its own 'spoiler' node: hide it when showing spoiler_wing (rear_top is the deck under it)",
    'tractor': 'open cab with pillars; rear wheels are big (r 0.53), front small (r 0.33)',
    'kart-oobi': "no roof: roof_top = top of the seat back (behind the driver's head); hide node 'character' as the game does",
    'snowmobile': 'roof_top = middle of the seat; wheels are hidden-ish bogie wheels (r 0.13) inside the track',
}


def r3(v):
    if any(c is None for c in v):
        raise ValueError('None in %r' % (v,))
    return [round(float(c), 3) for c in v]


def build(stem):
    objs = import_body(os.path.join(ROOT, BODIES[stem]))
    V, T = [], []
    wheels = {}
    allv = []
    for o in objs:
        if o.type != 'MESH':
            continue
        chain, p = [], o
        while p:
            chain.append(p.name.split('.')[0].lower())
            p = p.parent
        v, t = mesh_tris_g(o)
        if any(c.startswith(IGNORE[0]) for c in chain):
            continue
        wn = next((c for c in chain if c in WHEELS), None)
        if wn:
            wheels.setdefault(wn, []).extend(v)
            continue
        allv += v
        if any(c.startswith(IGNORE[1]) for c in chain):
            continue
        off = len(V)
        V += v
        T += [(a + off, b + off, c + off) for a, b, c in t]
    return BVHTree.FromPolygons(V, T), bounds(allv), wheels


def down(bvh, x, z, top=10.0):
    h = bvh.ray_cast(Vector((x, top, z)), Vector((0, -1, 0)))
    return h[0].y if h[0] else None


def fwd(bvh, y, x=0.0, sign=1):
    h = bvh.ray_cast(Vector((x, y, sign * 10.0)), Vector((0, 0, -sign)))
    return h[0].z if h[0] else None


def side(bvh, y, z):
    h = bvh.ray_cast(Vector((10.0, y, z)), Vector((-1, 0, 0)))
    return h[0].x if h[0] else None


def body_width(bvh, mn, mx, wheels):
    zs = [w['center'][2] for w in wheels]
    z0, z1 = min(zs), max(zs)
    xs = []
    for i in range(12):
        for j in range(8):
            z = z0 + (z1 - z0) * (i + 0.5) / 12
            y = mn.y + (mx.y - mn.y) * (0.2 + 0.4 * j / 7)
            x = side(bvh, y, z)
            if x is not None:
                xs.append(x)
    xs.sort()
    return 2 * xs[int(len(xs) * 0.5)]   # median ignores mirrors / steps


def main():
    res = {}
    for stem, sp in SPEC.items():
        bvh, (mn, mx), wraw = build(stem)
        d = {'front_dir': '+Z'}
        # wheels
        wl, ww = [], []
        winfo = []
        for n in WHEEL_ORDER:
            a, b = bounds(wraw[n])
            c = (a + b) / 2
            wl.append(r3([c.x, c.y, c.z, (b.y - a.y) / 2]))
            ww.append(round(b.x - a.x, 3))
            winfo.append({'center': c})
        # roof
        z0, z1 = sp['roof']
        zc = (z0 + z1) / 2
        if 'roof_w' in sp:
            ry = down(bvh, 0.0, zc)
            rw = sp['roof_w']
        else:
            hist = {}
            for i in range(7):
                for j in range(7):
                    y = down(bvh, -0.3 + 0.1 * i, z0 + 0.05 + (z1 - z0 - 0.1) * j / 6)
                    if y is not None:
                        hist[round(y, 2)] = hist.get(round(y, 2), 0) + 1
            ry = max(hist.items(), key=lambda kv: (kv[1], kv[0]))[0]
            ry = down(bvh, 0.0, zc) if abs(down(bvh, 0.0, zc) - ry) < 0.015 else ry
            hx = side(bvh, ry - 0.07, zc)
            rw = 2 * hx
        d['roof_top'] = r3([0, ry, zc])
        d['roof_size'] = [round(rw, 3), round(z1 - z0, 3)]
        # windshield top corners (left = +X)
        if sp.get('ws') is not None:
            zw = sp['ws']
            wy = down(bvh, 0.0, zw)
            hx = side(bvh, wy - 0.05, zw - 0.08) or side(bvh, wy - 0.05, zw - 0.16) or rw / 2
            d['windshield_top_l'] = r3([hx, wy, zw])
            d['windshield_top_r'] = r3([-hx, wy, zw])
        else:
            x, y, z = sp['ws_fixed']
            d['windshield_top_l'] = r3([x, y, z])
            d['windshield_top_r'] = r3([-x, y, z])
        d['hood_top'] = r3([0, down(bvh, 0.0, sp['hood']), sp['hood']])
        hn = bvh.ray_cast(Vector((0.0, 10.0, sp['hood'])), Vector((0, -1, 0)))[1]
        if hn.y < 0:
            hn = -hn
        d['hood_normal'] = r3(hn.normalized())
        d['front_grille'] = r3([0, sp['grille'], fwd(bvh, sp['grille'])])
        d['front_bumper'] = r3([0, sp['bumper'], fwd(bvh, sp['bumper'])])
        d['rear_bumper'] = r3([0, sp['rear'], fwd(bvh, sp['rear'], sign=-1)])
        d['rear_top'] = r3([0, down(bvh, 0.0, sp['rear_top']), sp['rear_top']])
        d['wheels'] = wl
        d['wheel_width'] = ww
        d['body_width'] = round(body_width(bvh, mn, mx, [{'center': list(w['center'])} for w in winfo]), 3)
        d['bounds_min'] = r3(mn)
        d['bounds_max'] = r3(mx)
        if 'cargo_bed' in sp:
            a, b = sp['cargo_bed']
            zc = (a + b) / 2
            d['cargo_bed'] = r3([0, down(bvh, 0.0, zc), zc])
            d['cargo_bed_size'] = [sp['bed_w'], round(b - a, 3)]
        if stem in NOTES:
            d['note'] = NOTES[stem]
        res[stem] = d
        print('[attach]', stem, json.dumps(d))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as f:
        json.dump(res, f, indent=1)
    print('[attach] wrote', OUT)


if __name__ == '__main__':
    main()
