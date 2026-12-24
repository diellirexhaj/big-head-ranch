"""Big Head Ranch - the bear of Bear Woods (combat seat). Same family and part layout as build_animals.py
(body / head / leg + sockets json) so the game can move head and legs on their own: a chunky,
round-shouldered brown bear with a cream muzzle, small serious eyes under a heavy brow, round ears
and big soft paws. Blender Z-up, faces -Y. Authored at real size (about 1.3 m at the shoulder).
Run:
  blender --background --factory-startup --python build_bear.py
Outputs assets/models/animals/bear_{body,head,leg}.glb + bear_sockets.json
"""
import bpy, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_animals as A
F = A.F
from farmlib import sphere, tube, lathe
from build_animals import qbox, bvh_of, hit, ydir, face_to, eyes, brow, stubby_leg, decal

F.PALETTE.update({
    'bearfur': (0.47, 0.30, 0.18),
    'beardark': (0.33, 0.21, 0.13),
    'bearmuzzle': (0.86, 0.71, 0.52),
    'bearpaw': (0.24, 0.16, 0.11),
    'claw': (0.93, 0.88, 0.76),
})


def bear():
    L = 0.46
    # ---- body: a heavy rounded loaf, high shoulder hump, low rump
    BC = Vector((0, 0.12, 0.92))
    bod = qbox(BC, (1.02, 1.62, 0.92), 'bearfur', 0.72, 8)
    F.deform(bod, lambda v: v + Vector((0, 0, 0.10 * max(0.0, -(v.y - BC.y) / 0.81) * (1 if v.z > BC.z - 0.1 else 0.4))))
    body = [bod]
    body.append(qbox((0, -0.42, 1.18), (0.92, 0.66, 0.62), 'bearfur', 0.8, 6))     # shoulder hump
    body.append(decal(bod, BC, (0, 0.02, BC.z - 0.47), 0.36, 'bearmuzzle', seed=7, seg=16, rings=3, off=0.01))  # pale belly
    body.append(sphere((0, 0.95, 1.06), (0.13, 0.11, 0.12), 'beardark', 10, 6))   # stubby tail
    # ---- head (pivot = neck joint)
    neck = (0, -0.70, 1.12)
    HC = Vector((0, -1.0, 1.20))
    hd = qbox(HC, (0.74, 0.64, 0.62), 'bearfur', 0.82, 7)
    head = [sphere(neck, (0.36, 0.3, 0.32), 'bearfur', 10, 6), hd]
    bvh = bvh_of(hd)
    # muzzle: a soft cream block, black nose on top of its tip, a small mouth line
    MC = Vector((0, -1.34, 1.10))
    mz = qbox(MC, (0.38, 0.34, 0.27), 'bearmuzzle', 0.75, 6)
    head.append(mz)
    mb = bvh_of(mz)
    P, N = hit(mb, MC, ydir(0, 22))
    no = sphere((0, 0, 0), (0.085, 0.06, 0.055), 'black', 10, 6)
    face_to(no, P + N * 0.01 + Vector((0, -0.01, 0.0)), (N + Vector((0, -0.6, 0))).normalized())
    head.append(no)
    sm = []
    for k in range(5):
        P, N = hit(mb, MC, ydir(-26 + 13 * k, -26 - 8 * math.sin(k / 4 * math.pi)))
        sm.append(P + N * 0.004)
    head.append(tube(sm, [0.008, 0.011, 0.012, 0.011, 0.008], 'beardark', 5))
    # round ears with a darker inside
    for s in (-1, 1):
        P, N = hit(bvh, HC, ydir(s * 48, 52))
        e = sphere((0, 0, 0), (0.12, 0.06, 0.12), 'bearfur', 12, 6)
        face_to(e, P - N * 0.02, (N + Vector((0, -0.9, 0.2))).normalized())
        head.append(e)
        e2 = sphere((0, 0, 0), (0.075, 0.03, 0.075), 'beardark', 10, 5)
        face_to(e2, P - N * 0.02 + (N + Vector((0, -0.9, 0.2))).normalized() * -0.035, (N + Vector((0, -0.9, 0.2))).normalized())
        head.append(e2)
    # small, serious eyes (no big cartoon whites) and a heavy brow
    eyes(bvh, HC, 24, 16, 0.048, head, pupil=0.86, sink=0.5)
    for s in (-1, 1):
        brow(bvh, HC, 12, 36, 30, 25, s, 0.024, head, m='beardark', lift=0.01)
    # ---- leg (pivot = hip, hangs down to z = -L): thick furry leg, dark paw pad, three cream claws
    leg = stubby_leg(L, 0.155, 'bearfur', 'bearpaw', 0.085, flare=1.18, seg=12, bulge=1.15)
    for a in (-32, 0, 32):
        d = Vector((math.sin(math.radians(a)), -math.cos(math.radians(a)), 0))
        c = sphere((0, 0, 0), (0.026, 0.05, 0.024), 'claw', 6, 4)
        face_to(c, d * 0.17 + Vector((0, 0, -L + 0.022)), d)
        leg.append(c)
    hips = [(-0.30, -0.50, L), (0.30, -0.50, L), (-0.30, 0.62, L), (0.30, 0.62, L)]
    return A.build('bear', body, head, leg, neck, hips, L)


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    F.reset()
    A.LIMIT = 9000
    bear()
    print('\n'.join(['[farm] ' + r for r in F.REPORT]))
