"""Measure the cabin of every drivable body in vehicle space (see bodies.py) -> cabins.json.

Usage: blender -b --factory-startup -P measure_cabins.py [-- type type ...]

Per type: body bounds, the window glass (windscreen / side / rear: base and top edges), and the hollow
around each seat found by casting rays from the sitter's chest (walls, roof, floor, front, back) plus a
floor / width / front-wall profile along the cabin. build_interiors.py reads these numbers.
"""
import bpy, sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bodies as B
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def r3(v):
    return [round(v.x, 3), round(v.y, 3), round(v.z, 3)]


def cast(bvh, o, d, far=6.0):
    hit = bvh.ray_cast(o, d, far)
    if hit[0] is None:
        return None
    return hit[3]


def measure(vtype):
    B.reset()
    root, meshes = B.load_body(vtype)
    verts, tris, glass = B.body_tris(meshes)
    bvh = BVHTree.FromPolygons(verts, tris)
    mn = Vector((min(v.x for v in verts), min(v.y for v in verts), min(v.z for v in verts)))
    mx = Vector((max(v.x for v in verts), max(v.y for v in verts), max(v.z for v in verts)))
    out = {'bounds': [r3(mn), r3(mx)], 'glass': {}}
    # ---- glass by the way it faces
    groups = {'front': [], 'rear': [], 'side': [], 'top': []}
    for ti, t in enumerate(tris):
        if not glass[ti]:
            continue
        a, b, c = verts[t[0]], verts[t[1]], verts[t[2]]
        n = (b - a).cross(c - a)
        if n.length < 1e-9:
            continue
        n.normalize()
        if abs(n.x) > 0.6:
            key = 'side'
        elif n.y > 0.3:
            key = 'front'
        elif n.y < -0.3:
            key = 'rear'
        else:
            key = 'top'
        groups[key].extend([a, b, c])
    for key, pts in groups.items():
        if not pts:
            continue
        zs = [p.z for p in pts]
        lo, hi = min(zs), max(zs)
        base = [p for p in pts if p.z < lo + 0.03]
        top = [p for p in pts if p.z > hi - 0.03]
        out['glass'][key] = {
            'z': [round(lo, 3), round(hi, 3)],
            'y': [round(min(p.y for p in pts), 3), round(max(p.y for p in pts), 3)],
            'x_half': round(max(abs(p.x) for p in pts), 3),
            'base_y': [round(min(p.y for p in base), 3), round(max(p.y for p in base), 3)],
            'base_x_half': round(max(abs(p.x) for p in base), 3),
            'top_y': [round(min(p.y for p in top), 3), round(max(p.y for p in top), 3)],
            'top_x_half': round(max(abs(p.x) for p in top), 3),
        }
    # ---- the hollow round each seat
    seats = []
    for s in B.BODIES[vtype][2]:
        p = B.game_to_b(s)
        chest = p + Vector((0, 0, 0.35))
        row = {'seat': r3(p)}
        for name, d in (('left', (-1, 0, 0)), ('right', (1, 0, 0)), ('up', (0, 0, 1)), ('down', (0, 0, -1)), ('fwd', (0, 1, 0)), ('back', (0, -1, 0))):
            h = cast(bvh, chest, Vector(d))
            row[name] = round(h, 3) if h is not None else None
        # floor under the legs, from the seat forward
        fl = []
        for k in range(-4, 13):
            y = p.y + k * 0.1
            h = cast(bvh, Vector((p.x, y, p.z + 0.25)), Vector((0, 0, -1)))
            fl.append([round(y, 2), round(p.z + 0.25 - h, 3) if h is not None else None])
        row['floor'] = fl
        # how far forward the hollow goes at several heights (firewall, dash, windscreen)
        fw = []
        for k in range(0, 10):
            z = p.z - 0.3 + k * 0.12
            h = cast(bvh, Vector((p.x, p.y, z)), Vector((0, 1, 0)))
            fw.append([round(z, 2), round(p.y + h, 3) if h is not None else None])
        row['front'] = fw
        bk = []
        for k in range(0, 10):
            z = p.z - 0.3 + k * 0.12
            h = cast(bvh, Vector((p.x, p.y, z)), Vector((0, -1, 0)))
            bk.append([round(z, 2), round(p.y - h, 3) if h is not None else None])
        row['rear'] = bk
        # the door side wall at several heights and stations
        outw = -1.0 if p.x <= 0 else 1.0
        if abs(p.x) < 0.05:
            outw = -1.0
        wl = []
        for dy in (-0.3, 0.0, 0.3, 0.6):
            col = []
            for k in range(0, 9):
                z = p.z - 0.3 + k * 0.12
                h = cast(bvh, Vector((0.0, p.y + dy, z)), Vector((outw, 0, 0)))
                col.append(round(h, 3) if h is not None else None)
            wl.append([round(p.y + dy, 2), col])
        row['wall'] = wl
        # roof above the head along the cabin
        rf = []
        for k in range(-5, 9):
            y = p.y + k * 0.1
            h = cast(bvh, Vector((p.x, y, p.z + 0.3)), Vector((0, 0, 1)))
            rf.append([round(y, 2), round(p.z + 0.3 + h, 3) if h is not None else None])
        row['roof'] = rf
        seats.append(row)
    out['seats'] = seats
    return out


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    types = argv or list(B.BODIES.keys())
    path = os.path.join(B.HERE, 'cabins.json')
    data = {}
    if os.path.exists(path):
        with open(path, 'r', encoding='utf-8') as f:
            data = json.load(f)
    for t in types:
        data[t] = measure(t)
        print('[measure]', t, 'bounds', data[t]['bounds'], 'glass', list(data[t]['glass'].keys()))
    with open(path, 'w', encoding='utf-8', newline='') as f:
        json.dump(data, f, indent=1)
    print('[measure] wrote', path)


main()
