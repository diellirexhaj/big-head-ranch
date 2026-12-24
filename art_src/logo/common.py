"""Shared helpers for the Big Head Ranch logo + Steam art scripts (Blender 5.2, bpy + numpy only).

Everything here is procedural: toon materials built from shader nodes, meshes from bmesh,
and 2D post (outline, shadow, blur, alpha-over) done with numpy on the rendered pixels.
"""
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
FONT_FREDOKA = os.path.join(ROOT, 'assets', 'fonts', 'fredoka', 'Fredoka-Bold-Static.ttf')
FONT_NUNITO_XB = os.path.join(ROOT, 'assets', 'fonts', 'nunito', 'Nunito-ExtraBold-Static.ttf')
MKT = os.path.join(ROOT, 'marketing')
STEAM = os.path.join(MKT, 'steam')
BUILD = os.path.join(MKT, '_build')
MODELS = os.path.join(ROOT, 'assets', 'models')
for _d in (MKT, STEAM, BUILD):
    os.makedirs(_d, exist_ok=True)

PAL = dict(cream='#fff7e8', paper='#f6ecda', pine='#3e7a55', gold='#d9962b',
           red='#c4513a', ink='#3b2a20')


# ---------------------------------------------------------------- colour
def hex_rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def s2l(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin(h, a=1.0):
    """hex sRGB -> linear RGBA tuple (for shader colours)."""
    if isinstance(h, str):
        h = hex_rgb(h)
    return tuple(s2l(c) for c in h) + (a,)


def srgb(h):
    """hex -> sRGB float triple (for numpy compositing, which works on PNG values)."""
    return np.array(hex_rgb(h), np.float32)


# ---------------------------------------------------------------- scene basics
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh_obj(name, me):
    return link(bpy.data.objects.new(name, me))


def smooth_by_angle(me, angle_deg=40.0, merge=0.0):
    bm = bmesh.new()
    bm.from_mesh(me)
    if merge > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lim = math.radians(angle_deg)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2:
            try:
                e.smooth = e.calc_face_angle() < lim
            except ValueError:
                e.smooth = False
        else:
            e.smooth = False
    bm.to_mesh(me)
    bm.free()
    me.update()


def bake(ob, name=None, keep_mods=False):
    """Evaluate an object (curve/text/modifiers) into a plain mesh object; removes the source."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    new = mesh_obj(name or ob.name + '_m', me)
    new.matrix_world = ob.matrix_world.copy()
    bpy.data.objects.remove(ob, do_unlink=True)
    return new


def prism(name, pts2d, z0, z1):
    """Closed prism from a 2D polygon (CCW) between local z0..z1."""
    bm = bmesh.new()
    n = len(pts2d)
    bot = [bm.verts.new((x, y, z0)) for x, y in pts2d]
    top = [bm.verts.new((x, y, z1)) for x, y in pts2d]
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return mesh_obj(name, me)


def bbox_local(ob):
    vs = [v.co for v in ob.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return mn, mx


def add_hull(ob, thick, ink_mat):
    """Inverted-hull ink outline (solidify, flipped normals, back-face-culled ink material)."""
    if ink_mat.name not in [m.name for m in ob.data.materials if m]:
        ob.data.materials.append(ink_mat)
    idx = [m.name for m in ob.data.materials].index(ink_mat.name)
    mod = ob.modifiers.new('hull', 'SOLIDIFY')
    mod.thickness = thick
    mod.offset = 1.0
    mod.use_flip_normals = True
    mod.use_even_offset = False
    mod.use_quality_normals = True
    mod.use_rim = False
    mod.material_offset = idx
    mod.material_offset_rim = idx
    return mod


# ---------------------------------------------------------------- materials
def _new_mat(name):
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    m.node_tree.nodes.clear()
    return m


def ink_mat(name='ink', hexcol=PAL['ink']):
    m = _new_mat(name)
    nt = m.node_tree
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = lin(hexcol)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    m.use_backface_culling = True
    m.diffuse_color = lin(hexcol)
    return m


def flat_mat(name, hexcol, strength=1.0):
    m = _new_mat(name)
    nt = m.node_tree
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = lin(hexcol)
    em.inputs['Strength'].default_value = strength
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


class NT:
    """Tiny node-building helper."""

    def __init__(self, mat):
        self.nt = mat.node_tree
        self.n = self.nt.nodes
        self.l = self.nt.links

    def node(self, t, **kw):
        nd = self.n.new(t)
        for k, v in kw.items():
            setattr(nd, k, v)
        return nd

    def link(self, a, b):
        self.l.new(a, b)

    def vmath(self, op, a, b=None, c=None):
        nd = self.node('ShaderNodeVectorMath', operation=op)
        for i, x in enumerate((a, b, c)):
            if x is None:
                continue
            if isinstance(x, bpy.types.NodeSocket):
                self.link(x, nd.inputs[i])
            else:
                nd.inputs[i].default_value = tuple(x)[:3]
        return nd

    def math(self, op, a, b=None, clamp=False):
        nd = self.node('ShaderNodeMath', operation=op)
        nd.use_clamp = clamp
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, bpy.types.NodeSocket):
                self.link(x, nd.inputs[i])
            else:
                nd.inputs[i].default_value = x
        return nd.outputs[0]

    def maprange(self, x, a0, a1, b0, b1, smooth=False):
        nd = self.node('ShaderNodeMapRange')
        nd.clamp = True
        if smooth:
            nd.interpolation_type = 'SMOOTHSTEP'
        self.link(x, nd.inputs['Value'])
        nd.inputs['From Min'].default_value = a0
        nd.inputs['From Max'].default_value = a1
        nd.inputs['To Min'].default_value = b0
        nd.inputs['To Max'].default_value = b1
        return nd.outputs['Result']

    def lerp(self, a, b, f):
        """a + (b-a)*f on colour/vector sockets (f float socket or value)."""
        d = self.vmath('SUBTRACT', b, a).outputs[0]
        if isinstance(f, bpy.types.NodeSocket):
            sc = self.node('ShaderNodeVectorMath', operation='SCALE')
            self.link(d, sc.inputs[0])
            self.link(f, sc.inputs['Scale'])
        else:
            sc = self.node('ShaderNodeVectorMath', operation='SCALE')
            self.link(d, sc.inputs[0])
            sc.inputs['Scale'].default_value = f
        return self.vmath('ADD', a, sc.outputs[0]).outputs[0]

    def scale(self, v, f):
        sc = self.node('ShaderNodeVectorMath', operation='SCALE')
        self.link(v, sc.inputs[0])
        if isinstance(f, bpy.types.NodeSocket):
            self.link(f, sc.inputs['Scale'])
        else:
            sc.inputs['Scale'].default_value = f
        return sc.outputs[0]


LIGHT = Vector((-0.42, -0.66, 0.62)).normalized()
VIEW = Vector((0.0, -1.0, 0.25)).normalized()


def toon_mat(name, shadow, mid, lit, hi=None, hi_amt=0.9, hi_thr=0.955, t1=0.0, t2=0.38,
             grad=None, grain=None, ao=0.0, light=LIGHT, rim=None):
    """Flat-emission toon material with fake (light-independent) N.L banding.
    grad = (y0, y1, g0, g1): brightness multiplier along OBJECT local Y (letter height).
    grain = (scale, amount): darker wood-grain streaks along object X.
    """
    m = _new_mat(name)
    T = NT(m)
    geo = T.node('ShaderNodeNewGeometry')
    nl = T.vmath('DOT_PRODUCT', geo.outputs['Normal'], tuple(light)).outputs['Value']
    ramp = T.node('ShaderNodeValToRGB')
    cr = ramp.color_ramp
    cr.interpolation = 'CONSTANT'
    cr.elements[0].position = 0.0
    cr.elements[0].color = lin(shadow)
    e1 = cr.elements[1]
    e1.position = (t1 + 1) / 2
    e1.color = lin(mid)
    e2 = cr.elements.new((t2 + 1) / 2)
    e2.color = lin(lit)
    T.link(T.maprange(nl, -1, 1, 0, 1), ramp.inputs['Fac'])
    col = ramp.outputs['Color']
    tc = None
    if grad or grain:
        tc = T.node('ShaderNodeTexCoord')
        sep = T.node('ShaderNodeSeparateXYZ')
        T.link(tc.outputs['Object'], sep.inputs[0])
    if grad:
        y0, y1, g0, g1 = grad
        g = T.maprange(sep.outputs['Y'], y0, y1, g0, g1)
        col = T.scale(col, g)
    if grain:
        sc, amt = grain
        wave = T.node('ShaderNodeTexWave')
        wave.wave_type = 'BANDS'
        wave.bands_direction = 'Y'
        wave.inputs['Scale'].default_value = sc
        wave.inputs['Distortion'].default_value = 6.0
        wave.inputs['Detail'].default_value = 1.5
        wave.inputs['Detail Scale'].default_value = 0.6
        T.link(tc.outputs['Object'], wave.inputs['Vector'])
        line = T.maprange(wave.outputs['Fac'], 0.80, 0.86, 0.0, 1.0)
        col = T.scale(col, T.math('SUBTRACT', 1.0, T.math('MULTIPLY', line, amt)))
    if rim:
        # bright rim on edges facing up-left (gives a polished lip on bevels)
        rc, ramt = rim
        up = T.vmath('DOT_PRODUCT', geo.outputs['Normal'], (-0.35, -0.25, 0.9)).outputs['Value']
        f = T.maprange(up, 0.86, 0.90, 0.0, ramt)
        col = T.lerp(col, lin(rc), f)
    if hi:
        h = (light + VIEW).normalized()
        nh = T.vmath('DOT_PRODUCT', geo.outputs['Normal'], tuple(h)).outputs['Value']
        f = T.maprange(nh, hi_thr, hi_thr + 0.006, 0.0, hi_amt)
        col = T.lerp(col, lin(hi), f)
    if ao > 0:
        aon = T.node('ShaderNodeAmbientOcclusion')
        aon.inputs['Distance'].default_value = 0.12
        aof = T.maprange(aon.outputs['AO'], 0.0, 1.0, 1.0 - ao, 1.0)
        col = T.scale(col, aof)
    em = T.node('ShaderNodeEmission')
    T.link(col, em.inputs['Color'])
    out = T.node('ShaderNodeOutputMaterial')
    T.link(em.outputs[0], out.inputs['Surface'])
    m.diffuse_color = lin(lit)
    return m


# ---------------------------------------------------------------- render setup
def eevee(scn, samples=32, transparent=True, filt=1.2):
    scn.render.engine = 'BLENDER_EEVEE'
    scn.eevee.taa_render_samples = samples
    scn.render.film_transparent = transparent
    scn.render.filter_size = filt
    scn.render.image_settings.file_format = 'PNG'
    scn.render.image_settings.color_mode = 'RGBA'
    scn.render.image_settings.color_depth = '8'
    scn.render.resolution_percentage = 100
    scn.view_settings.view_transform = 'Standard'
    try:
        scn.view_settings.look = 'None'
    except Exception:
        pass
    scn.render.use_compositing = False
    scn.render.use_sequencer = False


def render_to(scn, path, w, h):
    scn.render.resolution_x, scn.render.resolution_y = int(w), int(h)
    scn.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


# ---------------------------------------------------------------- numpy image ops (top-down rows, sRGB straight alpha)
def load_rgba(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)[::-1].copy()


def save_rgba(arr, path):
    arr = np.clip(arr, 0, 1).astype(np.float32)
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1), np.float32)], 2)
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True, float_buffer=False)
    img.alpha_mode = 'STRAIGHT'
    img.pixels.foreach_set(arr[::-1].ravel())
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    print('[save]', path, w, 'x', h)
    return path


def _vmax(a):
    b = a.copy()
    np.maximum(b[1:], a[:-1], out=b[1:])
    np.maximum(b[:-1], a[1:], out=b[:-1])
    return b


def _hmax(a):
    b = a.copy()
    np.maximum(b[:, 1:], a[:, :-1], out=b[:, 1:])
    np.maximum(b[:, :-1], a[:, 1:], out=b[:, :-1])
    return b


def _cross(a):
    b = _vmax(a)
    np.maximum(b[:, 1:], a[:, :-1], out=b[:, 1:])
    np.maximum(b[:, :-1], a[:, 1:], out=b[:, :-1])
    return b


def dilate(a, r):
    """Near-circular grey dilation by r px (alternating cross / square steps)."""
    r = int(round(r))
    for i in range(r):
        a = _hmax(_vmax(a)) if (i % 5) in (1, 3) else _cross(a)
    return a


def erode(a, r):
    return 1.0 - dilate(1.0 - a, r)


def _box(a, r, axis):
    if r < 1:
        return a
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    p = np.pad(a, pad, mode='edge').astype(np.float64)
    c = np.cumsum(p, axis=axis)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return ((hi - lo) / (2 * r + 1)).astype(np.float32)


def blur(a, r, passes=3):
    r = max(0, int(round(r / math.sqrt(passes))))
    for _ in range(passes):
        a = _box(_box(a, r, 0), r, 1)
    return a


def shift(a, dx, dy):
    """Shift 2D/3D array by integer px (dx right, dy down), zero fill."""
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    dx, dy = int(round(dx)), int(round(dy))
    xs0, xs1 = max(0, -dx), min(w, w - dx)
    ys0, ys1 = max(0, -dy), min(h, h - dy)
    out[ys0 + dy:ys1 + dy, xs0 + dx:xs1 + dx] = a[ys0:ys1, xs0:xs1]
    return out


def solid(h, w, col, alpha):
    """RGBA layer of one colour with a given alpha map."""
    out = np.empty((h, w, 4), np.float32)
    out[..., :3] = col
    out[..., 3] = alpha
    return out


def over(top, bot):
    ta = top[..., 3:4]
    ba = bot[..., 3:4]
    oa = ta + ba * (1 - ta)
    rgb = top[..., :3] * ta + bot[..., :3] * ba * (1 - ta)
    rgb = np.where(oa > 1e-6, rgb / np.maximum(oa, 1e-6), 0)
    return np.concatenate([rgb, oa], 2).astype(np.float32)


def downsample(img, k):
    if k == 1:
        return img
    h, w = img.shape[:2]
    h2, w2 = h // k, w // k
    img = img[:h2 * k, :w2 * k]
    pm = img.copy()
    pm[..., :3] *= pm[..., 3:4]
    pm = pm.reshape(h2, k, w2, k, 4).mean(axis=(1, 3))
    a = pm[..., 3:4]
    pm[..., :3] = np.where(a > 1e-6, pm[..., :3] / np.maximum(a, 1e-6), 0)
    return pm.astype(np.float32)


def resize(img, w, h):
    """Bilinear-ish resize via Blender's Image.scale (premultiplied to avoid halos)."""
    ih, iw = img.shape[:2]
    pm = img.copy()
    pm[..., :3] *= pm[..., 3:4]
    im = bpy.data.images.new('rs', iw, ih, alpha=True, float_buffer=True)
    im.pixels.foreach_set(pm[::-1].ravel())
    im.scale(int(w), int(h))
    a = np.empty(int(w) * int(h) * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    a = a.reshape(int(h), int(w), 4)[::-1].copy()
    al = a[..., 3:4]
    a[..., :3] = np.where(al > 1e-6, a[..., :3] / np.maximum(al, 1e-6), 0)
    return np.clip(a, 0, 1)
