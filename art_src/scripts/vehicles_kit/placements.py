"""Placement rules for the vehicle kits, derived ONLY from attach_points.json.

Pure Python (no bpy). `python placements.py` writes assets/models/vehicle_kits/kits.json, which
lists for every kit x body the transform to use as a child of the vehicle's model node:
  pos = [x, y, z] native model units, rot_deg = [x, y, z] (Euler, degrees), scale = [x, y, z].
The dressed-car preview render uses exactly these numbers.
"""
import json, math, os

ROOT = r"C:\Users\Admin\ranch game"
KIT_DIR = os.path.join(ROOT, 'assets', 'models', 'vehicle_kits')
AP_PATH = os.path.join(KIT_DIR, 'attach_points.json')

RIDER_SEAT_ROOF = ('kart-oobi', 'snowmobile')   # roof_top is where people sit -> move roof gear

KIT_INFO = {
    'antlers': ('windshield_top_l/_r midpoint', 'uniform = distance between windshield_top_l and _r'),
    'red_nose': ('front_grille', 'uniform = body_width'),
    'wreath_grille': ('front_grille', 'uniform = body_width'),
    'roof_snow_cap_<stem>': ('roof_top', 'none (built for that body)'),
    'roof_rack_presents': ('roof_top (cargo_bed on truck / delivery-flat, rear_top on kart / snowmobile)',
                           'uniform = min(body_width, 1.19*roof_w, roof_l/0.72)'),
    'string_lights_roof_<stem>': ('roof_top', 'none (built for that body)'),
    'string_lights_roof': ('roof_top', 'non-uniform = [roof_w, 1, roof_l] (generic fallback)'),
    'candy_antenna': ('roof_top + rear-right roof corner', 'uniform = 0.85*body_width'),
    'hood_scoop': ('hood_top, pitched to hood_normal', 'uniform = body_width'),
    'chrome_exhaust_twin': ('rear_bumper', 'uniform = body_width'),
    'snow_chain_ring': ('each wheel centre (child of the spinning wheel pivot)',
                        'non-uniform = [wheel_width, radius, radius]'),
    'lift_kit_springs': ('each wheel: [x, y + 0.5*radius, z]; raise the body ~0.5*radius so they show',
                         'uniform = 1.2*radius'),
    'spoiler_wing': ('rear_top', 'uniform = body_width'),
    'roof_light_bar': ('roof_top + front roof edge (hood_top on kart / snowmobile)',
                       'uniform = min(body_width, 1.1*roof_w)'),
    'bullbar': ('front_bumper', 'uniform = body_width'),
}


def _u(s):
    return [round(s, 3)] * 3


def _p(v):
    return [round(c, 3) for c in v]


def place(kit, stem, a):
    bw = a['body_width']
    rw, rl = a['roof_size']
    rt = a['roof_top']
    if kit == 'antlers':
        l, r = a['windshield_top_l'], a['windshield_top_r']
        return dict(pos=_p([(l[i] + r[i]) / 2 for i in range(3)]), rot_deg=[0, 0, 0], scale=_u(abs(l[0] - r[0])))
    if kit in ('red_nose', 'wreath_grille'):
        return dict(pos=_p(a['front_grille']), rot_deg=[0, 0, 0], scale=_u(bw))
    if kit.startswith('roof_snow_cap') or kit.startswith('string_lights_roof_'):
        return dict(pos=_p(rt), rot_deg=[0, 0, 0], scale=[1, 1, 1])
    if kit == 'string_lights_roof':
        return dict(pos=_p(rt), rot_deg=[0, 0, 0], scale=_p([rw, 1, rl]))
    if kit == 'roof_rack_presents':
        if 'cargo_bed' in a:
            bwid, blen = a['cargo_bed_size']
            s = min(bw, 1.19 * bwid, blen / 0.72)
            return dict(pos=_p(a['cargo_bed']), rot_deg=[0, 0, 0], scale=_u(s))
        if stem in RIDER_SEAT_ROOF:
            return dict(pos=_p(a['rear_top']), rot_deg=[0, 0, 0], scale=_u(0.6 * bw))
        s = min(bw, 1.19 * rw, max(rl, 0.4) / 0.72)
        return dict(pos=_p(rt), rot_deg=[0, 0, 0], scale=_u(s))
    if kit == 'candy_antenna':
        s = 0.85 * bw
        if stem in RIDER_SEAT_ROOF:
            p = a['rear_top']
            return dict(pos=_p([p[0] - 0.12 * bw, p[1], p[2]]), rot_deg=[0, 0, 0], scale=_u(s))
        m = 0.07
        return dict(pos=_p([rt[0] - (rw / 2 - m), rt[1], rt[2] - (rl / 2 - m)]), rot_deg=[0, 0, 0], scale=_u(s))
    if kit == 'hood_scoop':
        n = a['hood_normal']
        return dict(pos=_p(a['hood_top']), rot_deg=[round(math.degrees(math.atan2(n[2], n[1])), 2), 0, 0],
                    scale=_u(bw))
    if kit in ('chrome_exhaust_twin',):
        return dict(pos=_p(a['rear_bumper']), rot_deg=[0, 0, 0], scale=_u(bw))
    if kit == 'bullbar':
        return dict(pos=_p(a['front_bumper']), rot_deg=[0, 0, 0], scale=_u(bw))
    if kit == 'spoiler_wing':
        return dict(pos=_p(a['rear_top']), rot_deg=[0, 0, 0], scale=_u(bw))
    if kit == 'roof_light_bar':
        if stem in RIDER_SEAT_ROOF:
            return dict(pos=_p(a['hood_top']), rot_deg=[0, 0, 0], scale=_u(0.8 * bw))
        s = min(bw, 1.1 * rw)
        return dict(pos=_p([rt[0], rt[1], rt[2] + rl / 2 - 0.09 * s]), rot_deg=[0, 0, 0], scale=_u(s))
    if kit == 'snow_chain_ring':
        return [dict(pos=_p(w[:3]), rot_deg=[0, 0, 0], scale=_p([ww, w[3], w[3]]))
                for w, ww in zip(a['wheels'], a['wheel_width'])]
    if kit == 'lift_kit_springs':
        return [dict(pos=_p([w[0], w[1] + 0.5 * w[3], w[2]]), rot_deg=[0, 0, 0], scale=_u(1.2 * w[3]))
                for w in a['wheels']]
    raise KeyError(kit)


GENERIC = ['antlers', 'red_nose', 'wreath_grille', 'roof_rack_presents', 'string_lights_roof', 'candy_antenna',
           'hood_scoop', 'chrome_exhaust_twin', 'snow_chain_ring', 'lift_kit_springs', 'spoiler_wing',
           'roof_light_bar', 'bullbar']


def load_ap():
    return json.load(open(AP_PATH))


def write_kits_json():
    ap = load_ap()
    out = {'_conventions': {
        'units': 'native model units of each body (as exported), +Y up, front = +Z, model left = +X',
        'parent': "add each kit as a child of the vehicle's model node (the one that gets the per-vehicle "
                  "scale and the 180 deg yaw) so these numbers apply unchanged",
        'wheel_order': ['front-left', 'front-right', 'back-left', 'back-right'],
        'glow': "every glowing material name starts with 'bulb' (bulb, bulb_red, bulb_green, bulb_blue, bulb_gold)",
    }, 'kits': {}}
    for kit in GENERIC + ['roof_snow_cap_<stem>', 'string_lights_roof_<stem>']:
        anchor, rule = KIT_INFO[kit]
        entry = {'file': kit + '.glb', 'anchor': anchor, 'scale_rule': rule, 'bodies': {}}
        for stem, a in ap.items():
            k = kit.replace('<stem>', stem)
            entry['bodies'][stem] = place(k, stem, a)
            if '<stem>' in kit:
                entry['bodies'][stem]['file'] = k + '.glb'
        out['kits'][kit] = entry
    path = os.path.join(KIT_DIR, 'kits.json')
    with open(path, 'w') as f:
        json.dump(out, f, indent=1)
    print('[placements] wrote', path)


if __name__ == '__main__':
    write_kits_json()
