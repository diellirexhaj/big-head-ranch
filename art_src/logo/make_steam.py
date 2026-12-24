"""Render the Steam store capsules: snowy dusk ranch scene + the logo layers from make_logo.py.

Usage (from the repo root; run make_logo.py -- all first so marketing/_build/logo_layer_*.png exist):
  blender --background --factory-startup --python art_src/logo/make_steam.py -- [preview|final]
"""
import bpy, os, sys, math, json, time
import numpy as np
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import common as C
import scene_build as SB
importlib.reload(C)
importlib.reload(SB)

LAYERS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'layout.json')))

# name: (w, h, cam loc, look-at, lens mm, supersample, logo layer or None, output file)
SHOTS = {
    'header':   (920, 430, (0.3, -21.0, 2.4), (1.0, 8, 4.6), 31, 2, 'header', 'header_capsule_920x430.png'),
    'small':    (462, 174, (0.3, -21.0, 2.4), (1.0, 8, 4.4), 30, 3, 'small', 'small_capsule_462x174.png'),
    'main':     (1232, 706, (0.0, -20.0, 2.5), (1.0, 8, 5.4), 28, 2, 'main', 'main_capsule_1232x706.png'),
    'vertical': (748, 896, (0.4, -17.0, 6.2), (0.6, 4, 1.6), 32, 2, 'vertical', 'vertical_capsule_748x896.png'),
    'library':  (600, 900, (0.2, -17.0, 6.4), (0.4, 4, 1.4), 31, 2, 'library', 'library_capsule_600x900.png'),
    'hero':     (3840, 1240, (0.0, -22.0, 2.6), (1.0, 8, 3.6), 30, 1, None, 'library_hero_3840x1240.png'),
    'page':     (1438, 810, (0.0, -20.0, 2.5), (1.0, 8, 4.6), 28, 1, None, 'page_background_1438x810.png'),
}


def setup():
    C.reset()
    scn = bpy.context.scene
    C.eevee(scn, samples=64, transparent=False, filt=1.5)
    try:
        scn.view_settings.view_transform = 'AgX'
        scn.view_settings.look = 'AgX - Punchy'
    except Exception as e:
        print('[cm] fallback', e)
    scn.view_settings.exposure = 0.0
    ee = scn.eevee
    for k, v in (('use_shadows', True), ('shadow_ray_count', 2), ('shadow_step_count', 8),
                 ('use_raytracing', True), ('shadow_pool_size', '1024'), ('use_fast_gi', True), ('fast_gi_distance', 2.0)):
        try:
            setattr(ee, k, v)
        except Exception:
            pass
    SB.build()
    cd = bpy.data.cameras.new('cam')
    cd.clip_start = 0.1
    cd.clip_end = 600
    cam = C.link(bpy.data.objects.new('cam', cd))
    scn.camera = cam
    return scn, cam


def aim(cam, loc, tgt, lens):
    cam.location = Vector(loc)
    d = Vector(tgt) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.data.sensor_width = 36


def bloom(img, w):
    rgb = img[..., :3]
    bright = np.clip(rgb - 0.72, 0, None)
    lum = bright.max(2)
    g1 = np.stack([C.blur(bright[..., i], w * 0.006) for i in range(3)], 2)
    g2 = np.stack([C.blur(bright[..., i], w * 0.025) for i in range(3)], 2)
    out = rgb + g1 * 0.7 + g2 * 0.55
    grey = out.mean(2, keepdims=True)
    out = grey + (out - grey) * 1.12
    return np.concatenate([np.clip(out, 0, 1), img[..., 3:4]], 2)


def vignette(img, amt=0.22):
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = ((xx / w - 0.5) ** 2 + (yy / h - 0.5) ** 2 * 0.8) / 0.5
    f = 1 - amt * np.clip(r, 0, 1) ** 1.5
    out = img.copy()
    out[..., :3] *= f[..., None]
    return out


def soften(img, w):
    """page background: blurred, low contrast, slightly darker and cooler so text reads on it."""
    rgb = np.stack([C.blur(img[..., i], w * 0.006) for i in range(3)], 2)
    mean = np.array([0.20, 0.27, 0.40], np.float32)
    rgb = mean + (rgb - mean) * 0.42
    rgb *= 0.85
    return np.concatenate([np.clip(rgb, 0, 1), img[..., 3:4]], 2)


def render_shot(scn, cam, name, scale=1.0):
    w, h, loc, tgt, lens, k, layer, fname = SHOTS[name]
    aim(cam, loc, tgt, lens)
    portrait = h > w
    for o in scn.objects:
        if o.get('portrait_only'):
            o.hide_render = not portrait
    rw, rh = int(w * k * scale), int(h * k * scale)
    tmp = os.path.join(C.BUILD, '_scene_%s.png' % name)
    t0 = time.time()
    C.render_to(scn, tmp, rw, rh)
    print('[render] %s %dx%d %.1fs' % (name, rw, rh, time.time() - t0))
    img = C.load_rgba(tmp)
    img = bloom(img, rw)
    img = C.downsample(img, k) if scale == 1.0 else img
    img = vignette(img, 0.18 if layer else 0.12)
    if name == 'page':
        img = soften(img, img.shape[1])
    if layer:
        lp = os.path.join(C.BUILD, 'logo_layer_%s.png' % layer)
        if os.path.exists(lp):
            lg = C.load_rgba(lp)
            if lg.shape[:2] != img.shape[:2]:
                lg = C.resize(lg, img.shape[1], img.shape[0])
            img = C.over(lg, img)
    img[..., 3] = 1.0
    return img


def main():
    mode = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'preview'
    only = sys.argv[sys.argv.index('--') + 2:] if '--' in sys.argv else []
    scn, cam = setup()
    if mode == 'preview':
        scn.eevee.taa_render_samples = 24
        for name in (only or ['header', 'vertical']):
            img = render_shot(scn, cam, name, scale=0.5)
            C.save_rgba(img, os.path.join(C.BUILD, 'preview_%s.png' % name))
        return
    for name in (only or list(SHOTS.keys())):
        img = render_shot(scn, cam, name)
        C.save_rgba(img, os.path.join(C.STEAM, SHOTS[name][7]))
    for f in os.listdir(C.BUILD):
        if f.startswith('_scene_'):
            os.remove(os.path.join(C.BUILD, f))


if __name__ == '__main__':
    main()
