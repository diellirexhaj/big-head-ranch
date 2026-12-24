"""Builds the 3D 'BIG HEAD RANCH' logo in the current (empty) Blender scene.

All geometry is procedural: Fredoka Bold text objects (OFL font from the repo) converted to
meshes, snow caps = boolean(inflated glyph, wavy drip mask) -> voxel remesh -> smooth,
hand-built cowboy hat (lathe + curled brim), holly sprig and a wooden plank sign.
Coordinates: the logo is built in a local 'sign plane' (x right, y up, z toward viewer)
and mapped to world with a +90 deg X rotation (world Z up, camera looks along +Y).
"""
import bpy, bmesh, math, random
from mathutils import Vector, Matrix
import common as C

RX = Matrix.Rotation(math.radians(90), 4, 'X')
P = C.PAL

# letter settings (cap height == 1.0 unit)
EXT, BEV = 0.12, 0.05
HULL = 0.026

TITLE = [  # char, tilt deg, dy, scale, snow drips [(x frac of width, length)]
    ('B', 4.0, 0.02, 1.06, None),
    ('I', -2.0, 0.07, 1.00, [(0.05, 0.15)]),
    ('G', 2.5, -0.01, 1.05, [(-0.18, 0.09), (0.16, 0.16)]),
    ('H', -2.5, 0.05, 1.02, [(-0.33, 0.16), (0.34, 0.07)]),
    ('E', 2.0, -0.02, 0.98, [(-0.36, 0.17), (0.12, 0.05)]),
    ('A', -2.5, 0.06, 1.05, [(0.02, 0.11), (-0.16, 0.05)]),
    ('D', 4.0, -0.02, 1.03, [(-0.34, 0.14), (0.10, 0.07)]),
]
ARC_R = 15.0
WORD_GAP = 0.30
LETTER_GAP = 0.06


def sign_to_world(x, y, z, tilt_deg=0.0, s=1.0, extra=None):
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(tilt_deg), 4, 'Z') @ Matrix.Scale(s, 4)
    if extra is not None:
        m = m @ extra
    return RX @ m


class Logo:
    def __init__(self):
        self.font = bpy.data.fonts.load(C.FONT_FREDOKA)
        self.objs = []
        self.ink = C.ink_mat('ink')
        self.ink_thin = self.ink
        self.m_red = C.toon_mat('red', '#8e3324', '#b4462f', '#d4583d', hi='#ffd9c4', hi_amt=0.45, hi_thr=0.985,
                                grad=(0.0, 1.0, 0.86, 1.10), rim=('#ef8a68', 0.55))
        self.m_snow = C.toon_mat('snow', '#a9c2dc', '#d6e5f2', '#fdfdfb', t1=-0.15, t2=0.30)
        self.m_wood = C.toon_mat('wood', '#6e3f22', '#8f5630', '#ad6d3b', grain=(2.6, 0.22),
                                 rim=('#c98a52', 0.6))
        self.m_wood_dark = C.toon_mat('wood_dark', '#4e2c18', '#6b3c20', '#7f4a28')
        self.m_cream = C.toon_mat('cream', '#d7c09a', '#efe2c8', P['cream'], hi='#ffffff', hi_amt=0.6,
                                  grad=(0.0, 1.0, 0.95, 1.03))
        self.m_hat = C.toon_mat('hat', '#7c4a26', '#a3683a', '#c48a50', hi='#f0c690', hi_amt=0.7,
                                rim=('#dca46a', 0.5))
        self.m_band = C.toon_mat('band', '#8e3324', '#b4462f', '#d4583d')
        self.m_gold = C.toon_mat('gold', '#9a6116', '#c4841f', P['gold'], hi='#fff1c9', hi_thr=0.93)
        self.m_leaf = C.toon_mat('leaf', '#24503a', '#33694c', '#4b8c62', hi='#a9d9a0', hi_amt=0.6,
                                 hi_thr=0.94)
        self.m_berry = C.toon_mat('berry', '#8a2a20', '#b23a2c', '#d24a35', hi='#ffffff', hi_thr=0.93)

    # ------------------------------------------------------------ text helpers
    def text_mesh(self, ch, size, ext, bev, offset=0.0, res=6, name='t'):
        cu = bpy.data.curves.new(name, 'FONT')
        cu.body = ch
        cu.font = self.font
        cu.size = size
        cu.extrude = ext
        cu.bevel_depth = bev
        cu.bevel_resolution = res
        cu.offset = offset
        cu.resolution_u = 20
        ob = C.link(bpy.data.objects.new(name, cu))
        return C.bake(ob, name)

    def glyph_size(self):
        h = self.text_mesh('H', 1.0, 0.0, 0.0, name='probe')
        mn, mx = C.bbox_local(h)
        bpy.data.objects.remove(h, do_unlink=True)
        return 1.0 / (mx.y - mn.y)

    # ------------------------------------------------------------ snow
    def snow_cap(self, src_mesh_obj, mn, mx, drips, seed, depth=0.15, wave=0.02, voxel=0.011,
                 smooth_iter=6, name='snow'):
        """src_mesh_obj: inflated shape (local coords). Keeps the part above a wavy drip line."""
        rnd = random.Random(seed)
        ph1, ph2 = rnd.uniform(0, 6.28), rnd.uniform(0, 6.28)
        w = mx.x - mn.x
        ytop = mx.y
        pts = []
        x0, x1 = mn.x - 0.4, mx.x + 0.4
        n = 220
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            d = depth + wave * math.sin(x * 13.0 + ph1) + wave * 0.6 * math.sin(x * 29.0 + ph2)
            for fx, L in drips:
                xc = (mn.x + mx.x) / 2 + fx * w
                ww = 0.045 + 0.12 * L
                d += L * math.exp(-((x - xc) / ww) ** 2 * 1.6)
            pts.append((x, ytop - d))
        pts += [(x1, ytop + 2.0), (x0, ytop + 2.0)]
        # polygon goes left->right along the bottom then back across the top: CCW
        mask = C.prism(name + '_mask', pts, -2.0, 2.0)
        mask.hide_render = True
        b = src_mesh_obj.modifiers.new('cut', 'BOOLEAN')
        b.operation = 'INTERSECT'
        b.solver = 'EXACT'
        b.object = mask
        r = src_mesh_obj.modifiers.new('rm', 'REMESH')
        r.mode = 'VOXEL'
        r.voxel_size = voxel
        r.adaptivity = 0.0
        s = src_mesh_obj.modifiers.new('sm', 'SMOOTH')
        s.factor = 0.9
        s.iterations = smooth_iter
        ob = C.bake(src_mesh_obj, name)
        bpy.data.objects.remove(mask, do_unlink=True)
        C.smooth_by_angle(ob.data, 180)
        ob.data.materials.clear()
        ob.data.materials.append(self.m_snow)
        return ob

    def recentre(self, ob, dx):
        for v in ob.data.vertices:
            v.co.x -= dx

    # ------------------------------------------------------------ pieces
    def letter(self, ch, size, mat, ext=EXT, bev=BEV, hull=HULL, snow=None, seed=0, name=None):
        name = name or 'L_' + ch
        ob = self.text_mesh(ch, size, ext, bev, name=name)
        C.smooth_by_angle(ob.data, 50, merge=1e-5)
        mn, mx = C.bbox_local(ob)
        cx = (mn.x + mx.x) / 2
        self.recentre(ob, cx)
        mn.x -= cx
        mx.x -= cx
        ob.data.materials.append(mat)
        C.add_hull(ob, hull, self.ink)
        parts = [ob]
        if snow is not None:
            inf = self.text_mesh(ch, size, ext + 0.03, bev + 0.02, offset=0.03, res=3, name=name + '_inf')
            self.recentre(inf, cx)
            sn = self.snow_cap(inf, mn, mx, snow, seed, name=name + '_snow')
            C.add_hull(sn, hull, self.ink)
            parts.append(sn)
        return parts, mn, mx

    def place(self, parts, M):
        for p in parts:
            p.matrix_world = M
            self.objs.append(p)

    def build_title(self):
        size = self.glyph_size()
        self.size = size
        built = []
        for i, (ch, tilt, dy, s, drips) in enumerate(TITLE):
            parts, mn, mx = self.letter(ch, size * s, self.m_red, snow=drips, seed=i * 7 + 3)
            built.append((ch, tilt, dy, s, parts, mn, mx))
        # horizontal layout
        widths = [b[6].x - b[5].x for b in built]
        xs, x = [], 0.0
        for i, wdt in enumerate(widths):
            if i > 0:
                x += widths[i - 1] / 2 + wdt / 2 + LETTER_GAP
                if i == 3:
                    x += WORD_GAP
                if i == 4:
                    x += 0.07  # H-E: the E's arms + snow cap reach left
            xs.append(x)
        mid = (xs[0] + xs[-1]) / 2
        self.title_letters = []
        for i, (ch, tilt, dy, s, parts, mn, mx) in enumerate(built):
            xl = xs[i] - mid
            arc_y = math.sqrt(ARC_R ** 2 - xl ** 2) - ARC_R
            arc_rot = -math.degrees(math.asin(xl / ARC_R))
            z = 0.05 if i % 2 == 0 else -0.04
            M = sign_to_world(xl, arc_y + dy, z, tilt + arc_rot, 1.0)
            self.place(parts, M)
            self.title_letters.append(dict(ch=ch, x=xl, y=arc_y + dy, tilt=tilt + arc_rot, mn=mn, mx=mx, z=z))
        self.title_half = (xs[-1] - xs[0]) / 2 + widths[-1] / 2

    def build_plank(self):
        W, H = 4.25, 0.80
        cy = -0.50
        tilt = -1.8
        pts = [(-W / 2, -H / 2 + 0.02), (W / 2 - 0.06, -H / 2), (W / 2, H / 2 - 0.03), (-W / 2 + 0.05, H / 2)]
        T = 0.09
        pl = C.prism('plank', pts, -T, T)
        bv = pl.modifiers.new('bv', 'BEVEL')
        bv.width = 0.06
        bv.segments = 5
        bv.limit_method = 'NONE'
        pl = C.bake(pl, 'plank')
        C.smooth_by_angle(pl.data, 50)
        pl.data.materials.append(self.m_wood)
        C.add_hull(pl, HULL, self.ink)
        zb = -0.26
        M = sign_to_world(0.0, cy, zb, tilt)
        parts = [pl]
        # snow along the top of the plank
        inf = C.prism('plank_inf', [(x * 1.012, y + (0.03 if y > 0 else -0.03)) for x, y in pts], -T - 0.04, T + 0.04)
        bv = inf.modifiers.new('bv', 'BEVEL')
        bv.width = 0.08
        bv.segments = 3
        bv.limit_method = 'NONE'
        inf = C.bake(inf, 'plank_inf')
        mn, mx = C.bbox_local(inf)
        sn = self.snow_cap(inf, mn, mx, [(-0.36, 0.10), (-0.05, 0.07), (0.22, 0.13), (0.41, 0.06)], 99,
                           depth=0.11, wave=0.018, name='plank_snow')
        C.add_hull(sn, HULL, self.ink)
        parts.append(sn)
        self.place(parts, M)
        # RANCH letters on the plank
        word = 'RANCH'
        cap = 0.50
        lparts, ws = [], []
        for i, ch in enumerate(word):
            p, mn, mx = self.letter(ch, self.size * cap, self.m_cream, ext=0.035, bev=0.022, hull=0.018,
                                    name='R_' + ch + str(i))
            lparts.append(p)
            ws.append(mx.x - mn.x)
        track = 0.07
        total = sum(ws) + track * (len(ws) - 1)
        x = -total / 2
        jit = [(1.5, 0.01), (-1.0, -0.005), (1.0, 0.012), (-1.5, 0.0), (1.2, 0.008)]
        for i, p in enumerate(lparts):
            xc = x + ws[i] / 2
            x += ws[i] + track
            # letters sit on the plank face (local to plank frame)
            Ml = Matrix.Translation((xc, -cap / 2 - 0.035 + jit[i][1], T + 0.03)) @ Matrix.Rotation(
                math.radians(jit[i][0]), 4, 'Z')
            self.place(p, M @ Ml)
        # nails
        for nx in (-W / 2 + 0.17, W / 2 - 0.17):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.055)
            n = bpy.context.active_object
            n.scale = (1, 1, 0.55)
            bpy.ops.object.transform_apply(scale=True)
            n.data.materials.append(self.m_gold)
            C.smooth_by_angle(n.data, 180)
            C.add_hull(n, 0.014, self.ink)
            n.matrix_world = M @ Matrix.Translation((nx, -0.02, T + 0.02))
            self.objs.append(n)
        self.plank_M = M
        self.plank_W = W
        self.plank_T = T

    def build_hat(self):
        """Cowboy hat perched on the B, built in hat-local coords (z up), then placed in the world."""
        segs = 64
        bm = bmesh.new()
        # crown: lathe of a profile (r, z); oval in x; pinched crease on top
        prof = [(0.0, 0.40), (0.10, 0.415), (0.20, 0.44), (0.27, 0.42), (0.31, 0.36), (0.325, 0.22),
                (0.33, 0.08), (0.335, 0.0)]
        rings = []
        for (r, z) in prof:
            ring = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                x, y = math.cos(a) * r * 1.22, math.sin(a) * r * 0.98
                zz = z
                if z > 0.3:
                    zz -= 0.09 * math.exp(-(x / 0.10) ** 2) * min(1.0, r / 0.15)  # centre crease
                    zz -= 0.05 * max(0.0, -y / 0.3)  # front pinch dips toward the viewer
                ring.append(bm.verts.new((x, y, zz)))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(segs):
                k2 = (k + 1) % segs
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        bot = rings[-1]
        bm.faces.new(list(reversed(bot)))
        crown_me = bpy.data.meshes.new('crown')
        bm.to_mesh(crown_me)
        bm.free()
        crown = C.mesh_obj('crown', crown_me)
        sub = crown.modifiers.new('sub', 'SUBSURF')
        sub.levels = 1
        sub.render_levels = 1
        crown = C.bake(crown, 'crown')
        C.smooth_by_angle(crown.data, 180, merge=1e-5)
        crown.data.materials.append(self.m_hat)
        # brim: annulus with curled sides
        bm = bmesh.new()
        radii = [0.30, 0.38, 0.46, 0.54, 0.60, 0.64]
        rings = []
        for r in radii:
            ring = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                x, y = math.cos(a) * r * 1.30, math.sin(a) * r * 1.0
                t = max(0.0, (abs(x) - 0.38) / (0.64 * 1.30 - 0.38))
                z = 0.24 * t ** 2.2 - 0.05 * (y / 0.64) ** 2 * (1 - t)
                ring.append(bm.verts.new((x, y, z)))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(segs):
                k2 = (k + 1) % segs
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        brim_me = bpy.data.meshes.new('brim')
        bm.to_mesh(brim_me)
        bm.free()
        brim = C.mesh_obj('brim', brim_me)
        so = brim.modifiers.new('so', 'SOLIDIFY')
        so.thickness = 0.045
        so.offset = 0.0
        sub = brim.modifiers.new('sub', 'SUBSURF')
        sub.levels = 2
        sub.render_levels = 2
        brim = C.bake(brim, 'brim')
        C.smooth_by_angle(brim.data, 180, merge=1e-5)
        brim.data.materials.append(self.m_hat)
        # band
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=0.338, depth=0.085, location=(0, 0, 0.065))
        band = bpy.context.active_object
        band.scale = (1.22, 0.98, 1.0)
        bpy.ops.object.transform_apply(scale=True, location=True)
        bvm = band.modifiers.new('bv', 'BEVEL')
        bvm.width = 0.012
        bvm.segments = 2
        band = C.bake(band, 'band')
        C.smooth_by_angle(band.data, 50)
        band.data.materials.append(self.m_band)
        # little gold star buckle on the band (front)
        star_pts = []
        for k in range(10):
            a = math.pi / 2 + k * math.pi / 5
            r = 0.055 if k % 2 == 0 else 0.024
            star_pts.append((math.cos(a) * r, math.sin(a) * r))
        star = C.prism('star', star_pts, -0.012, 0.012)
        bvm = star.modifiers.new('bv', 'BEVEL')
        bvm.width = 0.008
        bvm.segments = 2
        star = C.bake(star, 'star')
        star.data.materials.append(self.m_gold)
        star.matrix_world = Matrix.Translation((0.0, -0.335, 0.065)) @ Matrix.Rotation(math.radians(90), 4, 'X')
        star.data.transform(star.matrix_world)
        star.matrix_world = Matrix.Identity(4)
        parts = [crown, brim, band, star]
        for p in parts:
            C.add_hull(p, 0.022 if p is not star else 0.010, self.ink)
        # place on top of the B
        b = self.title_letters[0]
        top_local = Vector((0.02, b['mx'].y + 0.03, b['z']))
        Mb = Matrix.Translation((b['x'], b['y'], 0)) @ Matrix.Rotation(math.radians(b['tilt']), 4, 'Z')
        p_sign = Mb @ top_local
        world = RX @ p_sign
        S = 0.98
        Mh = (Matrix.Translation(world) @ Matrix.Rotation(math.radians(-10), 4, 'Y')
              @ Matrix.Rotation(math.radians(9), 4, 'X') @ Matrix.Scale(S, 4))
        for p in parts:
            p.matrix_world = Mh
            self.objs.append(p)

    def build_holly(self):
        """Holly sprig pinned to the right end of the plank."""
        M = self.plank_M
        base = Vector((self.plank_W / 2 - 0.12, -0.20, self.plank_T + 0.07))
        parts = []

        def leaf(angle, length, name):
            pts = []
            n = 60
            for i in range(n + 1):
                t = i / n
                w = 0.125 * math.sin(math.pi * t) ** 0.75
                w *= 1.0 - 0.22 * abs(math.sin(3.0 * math.pi * t)) ** 0.6
                pts.append((t * length, w))
            for i in range(n, -1, -1):
                t = i / n
                w = 0.125 * math.sin(math.pi * t) ** 0.75
                w *= 1.0 - 0.22 * abs(math.sin(3.0 * math.pi * t + 0.4)) ** 0.6
                pts.append((t * length, -w))
            pts = pts[:-1]
            pts = [pts[0]] + [p for i, p in enumerate(pts[1:]) if (p[0] - pts[i][0]) ** 2 + (p[1] - pts[i][1]) ** 2 > 1e-8]
            ob = C.prism(name, pts, -0.018, 0.018)
            # fold along the midrib
            for v in ob.data.vertices:
                v.co.z += 0.10 * abs(v.co.y)
            bvm = ob.modifiers.new('bv', 'BEVEL')
            bvm.width = 0.012
            bvm.segments = 2
            bvm.limit_method = 'ANGLE'
            ob = C.bake(ob, name)
            C.smooth_by_angle(ob.data, 60, merge=1e-5)
            ob.data.materials.append(self.m_leaf)
            C.add_hull(ob, 0.016, self.ink)
            ob.matrix_world = M @ Matrix.Translation(base) @ Matrix.Scale(1.3, 4) @ Matrix.Rotation(math.radians(angle), 4, 'Z')
            return ob

        parts.append(leaf(20, 0.46, 'leaf1'))
        parts.append(leaf(145, 0.44, 'leaf2'))
        parts.append(leaf(-35, 0.36, 'leaf3'))
        for k, (dx, dy) in enumerate([(-0.02, 0.06), (0.08, 0.0), (0.0, -0.07)]):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.075)
            s = bpy.context.active_object
            s.data.materials.append(self.m_berry)
            C.smooth_by_angle(s.data, 180)
            C.add_hull(s, 0.016, self.ink)
            s.matrix_world = M @ Matrix.Translation(base + Vector((dx, dy, 0.07)) * 1.3) @ Matrix.Scale(1.3, 4)
            parts.append(s)
        self.objs += parts

    def build(self):
        self.build_title()
        self.build_plank()
        self.build_hat()
        self.build_holly()
        for o in self.objs:
            o.hide_render = False
        return self.objs


def build():
    L = Logo()
    L.build()
    return L
