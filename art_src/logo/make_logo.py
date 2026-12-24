"""Render the Big Head Ranch logo outputs.

Usage (from the repo root):
  blender --background --factory-startup --python art_src/logo/make_logo.py -- [preview|final]

final writes:
  marketing/logo_4k.png               3840x2160, transparent
  marketing/logo_square_1024.png      1024x1024, transparent
  marketing/logo_small_test.png       logo 460 px wide on cream
  marketing/steam/library_logo_1280x720.png  transparent
  marketing/_build/logo_layer_*.png   logo layers used by make_steam.py for the capsules
"""
import bpy, os, sys, math, json, time
import numpy as np
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import common as C
import logo_build as LB
importlib.reload(C)
importlib.reload(LB)

PITCH = 12.0         # camera looks down a little so the snow-topped letter tops read in 3D
OUT_R = 0.085        # outer ink outline radius (units; cap height = 1)
CLOSE_R = 0.20       # gap-closing radius so the outline forms one sticker-like silhouette
SHADOW = dict(dx=0.035, dy=0.075, blur=0.06, alpha=0.38)
PAD = OUT_R + 0.16   # framing padding around the geometry (room for outline + shadow)

# layers the Steam capsule script composites: name -> (canvas w, h, rect x, y, w, h, supersample)
LAYERS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'layout.json')))


def setup_scene():
    C.reset()
    scn = bpy.context.scene
    C.eevee(scn, samples=48, transparent=True)
    w = bpy.data.worlds.new('w')
    scn.world = w
    L = LB.build()
    # outlines come from the 2D ID-edge pass (cleaner than inverted hulls at concave corners)
    for o in L.objs:
        for m in [m for m in o.modifiers if m.name == 'hull']:
            o.modifiers.remove(m)
    make_id_mats(L.objs)
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cd.clip_start = 0.1
    cd.clip_end = 200
    cam = C.link(bpy.data.objects.new('cam', cd))
    cam.rotation_euler = Euler((math.radians(90 - PITCH), 0, 0))
    scn.camera = cam
    return scn, cam, L


def cam_bounds(cam, objs):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    Ri = cam.rotation_euler.to_matrix().inverted()
    xs, ys, zs = [], [], []
    for o in objs:
        if o.type != 'MESH' or o.hide_render:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        mw = o.matrix_world
        n = len(me.vertices)
        co = np.empty(n * 3, np.float32)
        me.vertices.foreach_get('co', co)
        co = co.reshape(n, 3)
        M = np.array(Ri) @ np.array(mw)[:3, :3]
        t = np.array(Ri) @ np.array(mw)[:3, 3]
        p = co @ M.T + t
        xs += [p[:, 0].min(), p[:, 0].max()]
        ys += [p[:, 1].min(), p[:, 1].max()]
        zs += [p[:, 2].min(), p[:, 2].max()]
        ev.to_mesh_clear()
    return (min(xs), min(ys), max(xs), max(ys), max(zs))


def frame(cam, bounds, cw, ch, rect):
    """Place the ortho camera so the padded logo bounds fit centred in rect (x, y, w, h px, top-left origin)."""
    x0, y0, x1, y1, zmax = bounds
    bw, bh = (x1 - x0) + 2 * PAD, (y1 - y0) + 2 * PAD
    rx, ry, rw, rh = rect
    ppu = min(rw / bw, rh / bh)
    cam.data.ortho_scale = max(cw, ch) / ppu
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    camx = cx - ((rx + rw / 2) - cw / 2) / ppu
    camy = cy - (ch / 2 - (ry + rh / 2)) / ppu
    R = cam.rotation_euler.to_matrix()
    cam.location = R @ Vector((camx, camy, zmax + 40))
    return ppu


LINE_R = 0.013       # inner ink line half-width (units)


def make_id_mats(objs):
    import colorsys, random
    rnd = random.Random(5)
    for i, o in enumerate(objs):
        h = (i * 0.618034) % 1.0
        r, g, b = colorsys.hsv_to_rgb(h, rnd.uniform(0.55, 1.0), rnd.uniform(0.45, 1.0))
        m = C.flat_mat('id_%d' % i, '#%02x%02x%02x' % (int(r * 255), int(g * 255), int(b * 255)))
        o['id_mat'] = m.name


def id_pass(on):
    for o in bpy.context.scene.objects:
        if o.type != 'MESH' or 'id_mat' not in o:
            continue
        for sl in o.material_slots:
            if on:
                sl.link = 'OBJECT'
                sl.material = bpy.data.materials[o['id_mat']]
            else:
                sl.link = 'DATA'


def id_lines(idimg, ppu):
    """Ink lines wherever the per-object ID colour (or alpha) changes."""
    c = idimg[..., :3]
    a = idimg[..., 3]
    e = np.zeros(a.shape, np.float32)
    dx = np.abs(c[:, 1:] - c[:, :-1]).max(2)
    dy = np.abs(c[1:] - c[:-1]).max(2)
    dax = np.abs(a[:, 1:] - a[:, :-1])
    day = np.abs(a[1:] - a[:-1])
    ex = np.clip(np.maximum(dx, dax) * 4.0 - 0.3, 0, 1)
    ey = np.clip(np.maximum(dy, day) * 4.0 - 0.3, 0, 1)
    e[:, 1:] = np.maximum(e[:, 1:], ex)
    e[:, :-1] = np.maximum(e[:, :-1], ex)
    e[1:] = np.maximum(e[1:], ey)
    e[:-1] = np.maximum(e[:-1], ey)
    r = max(0.0, LINE_R * ppu - 1.0)
    if r >= 1:
        e = C.dilate(e, r)
    return C.blur(e, 1.2, passes=1)


def post(rgba, ppu):
    """Outer ink sticker outline + soft drop shadow, all in pixels at render resolution."""
    h, w = rgba.shape[:2]
    a = rgba[..., 3]
    t0 = time.time()
    R = CLOSE_R * ppu
    r = OUT_R * ppu
    blob = C.erode(C.dilate(a, R + r), R)
    blob = C.blur(blob, max(1.0, 0.004 * ppu), passes=1)
    sh = C.blur(C.shift(blob, SHADOW['dx'] * ppu, SHADOW['dy'] * ppu), SHADOW['blur'] * ppu)
    ink = C.srgb(C.PAL['ink'])
    out = C.solid(h, w, ink, sh * SHADOW['alpha'])
    out = C.over(C.solid(h, w, ink, blob), out)
    out = C.over(rgba, out)
    print('[post] %dx%d in %.1fs' % (w, h, time.time() - t0))
    return out


def render_layer(scn, cam, bounds, cw, ch, rect, k, name):
    ppu = frame(cam, bounds, cw * k, ch * k, [v * k for v in rect])
    tmp = os.path.join(C.BUILD, '_raw_' + name + '.png')
    C.render_to(scn, tmp, cw * k, ch * k)
    img = C.load_rgba(tmp)
    id_pass(True)
    scn.render.filter_size = 0.7
    C.render_to(scn, tmp, cw * k, ch * k)
    scn.render.filter_size = 1.2
    id_pass(False)
    ids = C.load_rgba(tmp)
    lines = id_lines(ids, ppu)
    h, w = img.shape[:2]
    img = C.over(C.solid(h, w, C.srgb(C.PAL['ink']), lines), img)
    img = post(img, ppu)
    img = C.downsample(img, k)
    return img


def main():
    mode = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'preview'
    scn, cam, L = setup_scene()
    bounds = cam_bounds(cam, L.objs)
    print('[bounds]', bounds)
    if mode == 'preview':
        img = render_layer(scn, cam, bounds, 1600, 900, (60, 60, 1480, 780), 1, 'preview')
        C.save_rgba(img, os.path.join(C.BUILD, 'preview_logo.png'))
        bg = C.solid(900, 1600, C.srgb(C.PAL['cream']), np.ones((900, 1600), np.float32))
        C.save_rgba(C.over(img, bg), os.path.join(C.BUILD, 'preview_logo_cream.png'))
        bg2 = C.solid(900, 1600, C.srgb('#2c4a6e'), np.ones((900, 1600), np.float32))
        C.save_rgba(C.over(img, bg2), os.path.join(C.BUILD, 'preview_logo_dusk.png'))
        return
    if mode in ('layers',):
        render_capsule_layers(scn, cam, bounds)
        return
    # ---- final outputs
    img = render_layer(scn, cam, bounds, 3840, 2160, (180, 160, 3480, 1840), 1, 'logo4k')
    C.save_rgba(img, os.path.join(C.MKT, 'logo_4k.png'))
    img = render_layer(scn, cam, bounds, 1024, 1024, (36, 36, 952, 952), 2, 'sq')
    C.save_rgba(img, os.path.join(C.MKT, 'logo_square_1024.png'))
    img = render_layer(scn, cam, bounds, 1280, 720, (60, 50, 1160, 620), 2, 'lib')
    C.save_rgba(img, os.path.join(C.STEAM, 'library_logo_1280x720.png'))
    # small readability test: logo exactly 460 px wide on the cream UI colour
    x0, y0, x1, y1, _ = bounds
    asp = ((y1 - y0) + 2 * PAD) / ((x1 - x0) + 2 * PAD)
    hh = int(round(460 * asp))
    cw, ch = 540, hh + 80
    img = render_layer(scn, cam, bounds, cw, ch, (40, 40, 460, hh), 4, 'small')
    bg = C.solid(ch, cw, C.srgb(C.PAL['cream']), np.ones((ch, cw), np.float32))
    C.save_rgba(C.over(img, bg), os.path.join(C.MKT, 'logo_small_test.png'))
    if mode == 'all':
        render_capsule_layers(scn, cam, bounds)
    cleanup()


def cleanup():
    for f in os.listdir(C.BUILD):
        if f.startswith('_raw_'):
            os.remove(os.path.join(C.BUILD, f))


def render_capsule_layers(scn, cam, bounds):
    for name, v in LAYERS.items():
        cw, ch, rx, ry, rw, rh, k = v
        img = render_layer(scn, cam, bounds, cw, ch, (rx, ry, rw, rh), k, name)
        C.save_rgba(img, os.path.join(C.BUILD, 'logo_layer_%s.png' % name))
    cleanup()


if __name__ == '__main__':
    main()
