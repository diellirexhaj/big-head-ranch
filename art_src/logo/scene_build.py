"""Snowy dusk ranch scene for the Steam capsules, assembled from the repo's own CC0 models.

Models used (read-only): Kenney Car Kit truck + the game's own vehicle kits (snow cap, roof
string lights, grille wreath, antlers, presents rack), Quaternius farm barn/silo/fence (CC0),
Tiny Treats house + pines (CC0), KayKit Forest pines + KayKit Holiday tree/lantern/presents (CC0),
the game's own Blender-made props (snowman, hay bales, gift pile) and animals (cow, pig).
Snow on roofs/branches is a shader trick (world-up normals blend to white), not new geometry.
"""
import bpy, bmesh, math, os, random, json
from mathutils import Vector, Matrix, Euler
import common as C

M = C.MODELS
_proto = {}


def g2b(v):
    """Godot (x, y up, z front) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


# ------------------------------------------------------------------ materials
SNOW_LIN = C.lin('#f3f7fc')
_snowified = set()


def snowify(mat, lo=0.50, hi=0.68, amount=1.0):
    if mat is None or mat.name in _snowified or not mat.node_tree:
        return
    _snowified.add(mat.name)
    T = C.NT(mat)
    bsdf = [n for n in T.n if n.type == 'BSDF_PRINCIPLED']
    if not bsdf:
        return
    bsdf = bsdf[0]
    bc = bsdf.inputs['Base Color']
    if bc.links:
        src = bc.links[0].from_socket
        T.l.remove(bc.links[0])
    else:
        rgb = T.node('ShaderNodeRGB')
        rgb.outputs[0].default_value = tuple(bc.default_value)
        src = rgb.outputs[0]
    geo = T.node('ShaderNodeNewGeometry')
    up = T.vmath('DOT_PRODUCT', geo.outputs['Normal'], (0, 0, 1)).outputs['Value']
    noise = T.node('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 1.6
    T.link(geo.outputs['Position'], noise.inputs['Vector'])
    upn = T.math('ADD', up, T.math('MULTIPLY', T.math('SUBTRACT', noise.outputs['Fac'], 0.5), 0.35))
    hi = max(hi, lo + 0.15)
    f = T.maprange(upn, lo, hi, 0.0, amount)
    col = T.lerp(src, SNOW_LIN, f)
    T.link(col, bc)
    try:
        bsdf.inputs['Roughness'].default_value = max(0.6, bsdf.inputs['Roughness'].default_value)
        bsdf.inputs['Specular IOR Level'].default_value = 0.25
    except Exception:
        pass


def repaint(mat, hexcol):
    """Recolour the near-white body paint of a palette-textured model (e.g. Kenney truck)."""
    if mat is None or not mat.node_tree or mat.get('repainted'):
        return
    mat['repainted'] = 1
    T = C.NT(mat)
    bsdf = [n for n in T.n if n.type == 'BSDF_PRINCIPLED'][0]
    bc = bsdf.inputs['Base Color']
    if not bc.links:
        bc.default_value = C.lin(hexcol)
        return
    src = bc.links[0].from_socket
    T.l.remove(bc.links[0])
    sep = T.node('ShaderNodeSeparateColor')
    T.link(src, sep.inputs[0])
    mx = T.math('MAXIMUM', T.math('MAXIMUM', sep.outputs[0], sep.outputs[1]), sep.outputs[2])
    mn = T.math('MINIMUM', T.math('MINIMUM', sep.outputs[0], sep.outputs[1]), sep.outputs[2])
    sat = T.math('SUBTRACT', mx, mn)
    m1 = T.maprange(mx, 0.45, 0.6, 0.0, 1.0)
    m2 = T.maprange(sat, 0.06, 0.14, 1.0, 0.0)
    f = T.math('MULTIPLY', m1, m2)
    paint = T.node('ShaderNodeRGB')
    paint.outputs[0].default_value = C.lin(hexcol)
    # keep the texture's shading variation: paint * (value / 0.8)
    shade = T.scale(paint.outputs[0], T.math('DIVIDE', mx, 0.8))
    col = T.lerp(src, shade, f)
    T.link(col, bc)


def matte(mat):
    if mat is None or not mat.node_tree:
        return
    for n in mat.node_tree.nodes:
        if n.type == 'BSDF_PRINCIPLED':
            try:
                n.inputs['Roughness'].default_value = max(0.55, n.inputs['Roughness'].default_value)
                n.inputs['Specular IOR Level'].default_value = 0.3
            except Exception:
                pass


def emit_mat(name, hexcol, strength):
    return C.flat_mat(name, hexcol, strength)


# ------------------------------------------------------------------ import helpers
def import_glb(rel):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(M, rel))
    new = [o for o in bpy.data.objects if o not in before]
    return new


def place(rel, loc, yaw=0.0, s=1.0, snow=True, snow_lo=0.50, name=None, parent=None, paint=None):
    """Import (first time) or duplicate (linked mesh data) a GLB and place it."""
    if rel not in _proto:
        objs = import_glb(rel)
        meshes = [o for o in objs if o.type == 'MESH']
        for o in meshes:
            # bake parent transforms into matrix_world, flatten hierarchy
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
            for m in o.data.materials:
                if paint:
                    repaint(m, paint)
                if snow:
                    snowify(m, lo=snow_lo)
                else:
                    matte(m)
        for o in objs:
            if o.type != 'MESH':
                bpy.data.objects.remove(o, do_unlink=True)
        for o in meshes:
            o.hide_render = True
            o.hide_viewport = True
        _proto[rel] = meshes
    root = bpy.data.objects.new(name or os.path.basename(rel), None)
    C.link(root)
    out = []
    for p in _proto[rel]:
        o = p.copy()
        C.link(o)
        o.hide_render = False
        o.hide_viewport = False
        o.parent = root
        out.append(o)
    root.location = loc
    root.rotation_euler = (0, 0, math.radians(yaw))
    root.scale = (s, s, s)
    if parent is not None:
        root.parent = parent
    return root, out


# ------------------------------------------------------------------ ground + sky
def height(x, y):
    h = 0.0
    if y > 16:
        t = (y - 16) / 40.0
        h += 9.0 * min(1.0, t) ** 1.6 * (0.55 + 0.45 * math.sin(x * 0.045 + 1.3) * math.cos(x * 0.021))
        h += 2.5 * min(1.0, t) * math.sin(x * 0.11 + y * 0.05)
    h += 0.18 * math.sin(x * 0.35 + 0.7) * math.cos(y * 0.28)
    return h


def ground():
    bm = bmesh.new()
    nx, ny = 150, 110
    x0, x1, y0, y1 = -110.0, 110.0, -30.0, 140.0
    vs = []
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * (j / ny) ** 1.35
        row = []
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            row.append(bm.verts.new((x, y, height(x, y))))
        vs.append(row)
    for j in range(ny):
        for i in range(nx):
            f = bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
            f.smooth = True
    me = bpy.data.meshes.new('ground')
    bm.to_mesh(me)
    bm.free()
    ob = C.mesh_obj('ground', me)
    m = bpy.data.materials.new('snow_ground')
    T = C.NT(m)
    bsdf = [n for n in T.n if n.type == 'BSDF_PRINCIPLED'][0]
    noise = T.node('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 0.35
    noise.inputs['Detail'].default_value = 3
    geo = T.node('ShaderNodeNewGeometry')
    T.link(geo.outputs['Position'], noise.inputs['Vector'])
    f = T.maprange(noise.outputs['Fac'], 0.35, 0.7, 0.0, 1.0)
    col = T.lerp(C.lin('#dde8f4'), C.lin('#f7f9fc'), f)
    T.link(col, bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.85
    bsdf.inputs['Specular IOR Level'].default_value = 0.2
    bump = T.node('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.15
    n2 = T.node('ShaderNodeTexNoise')
    n2.inputs['Scale'].default_value = 3.0
    T.link(geo.outputs['Position'], n2.inputs['Vector'])
    T.link(n2.outputs['Fac'], bump.inputs['Height'])
    T.link(bump.outputs['Normal'], bsdf.inputs['Normal'])
    ob.data.materials.append(m)
    return ob


def sky(world_strength=1.0):
    w = bpy.data.worlds.new('sky')
    bpy.context.scene.world = w
    try:
        w.use_nodes = True
    except Exception:
        pass
    nt = w.node_tree
    nt.nodes.clear()
    T = C.NT(w)
    tc = T.node('ShaderNodeTexCoord')
    sep = T.node('ShaderNodeSeparateXYZ')
    norm = T.vmath('NORMALIZE', tc.outputs['Generated'])
    T.link(norm.outputs[0], sep.inputs[0])
    ramp = T.node('ShaderNodeValToRGB')
    cr = ramp.color_ramp
    cr.interpolation = 'EASE'
    stops = [(0.0, '#f2c49a'), (0.50, '#f6c99e'), (0.53, '#f3b98f'), (0.58, '#c7b3c4'),
             (0.66, '#7f97c0'), (0.80, '#3f5f95'), (1.0, '#22396a')]
    cr.elements[0].position = stops[0][0]
    cr.elements[0].color = C.lin(stops[0][1])
    cr.elements[1].position = stops[1][0]
    cr.elements[1].color = C.lin(stops[1][1])
    for p, c in stops[2:]:
        e = cr.elements.new(p)
        e.color = C.lin(c)
    T.link(T.maprange(sep.outputs['Z'], -1, 1, 0, 1), ramp.inputs['Fac'])
    # warm sun glow toward the setting sun (back-left)
    sd = Vector((-0.75, 0.62, 0.10)).normalized()
    d = T.vmath('DOT_PRODUCT', norm.outputs[0], tuple(sd)).outputs['Value']
    glow = T.math('POWER', T.math('MAXIMUM', d, 0.0), 10.0)
    col = T.lerp(ramp.outputs['Color'], C.lin('#ffd59a'), T.math('MULTIPLY', glow, 0.75))
    bg = T.node('ShaderNodeBackground')
    T.link(col, bg.inputs['Color'])
    bg.inputs['Strength'].default_value = world_strength
    # lighting uses a calmer cool ambient, camera sees the gradient
    amb = T.node('ShaderNodeBackground')
    amb.inputs['Color'].default_value = C.lin('#8ea6cc')
    amb.inputs['Strength'].default_value = 0.85
    lp = T.node('ShaderNodeLightPath')
    mix = T.node('ShaderNodeMixShader')
    T.link(lp.outputs['Is Camera Ray'], mix.inputs[0])
    T.link(amb.outputs[0], mix.inputs[1])
    T.link(bg.outputs[0], mix.inputs[2])
    out = T.node('ShaderNodeOutputWorld')
    T.link(mix.outputs[0], out.inputs['Surface'])
    return w


def sun(name, rot_deg, color, energy, angle=3.0, shadow=True):
    ld = bpy.data.lights.new(name, 'SUN')
    ld.energy = energy
    ld.color = C.lin(color)[:3]
    ld.angle = math.radians(angle)
    ld.use_shadow = shadow
    ob = C.link(bpy.data.objects.new(name, ld))
    ob.rotation_euler = Euler([math.radians(a) for a in rot_deg])
    return ob


def point(name, loc, color, watts, radius=0.15):
    ld = bpy.data.lights.new(name, 'POINT')
    ld.energy = watts
    ld.color = C.lin(color)[:3]
    ld.shadow_soft_size = radius
    ob = C.link(bpy.data.objects.new(name, ld))
    ob.location = loc
    return ob


def spot(name, M_world, color, watts, size_deg=55):
    ld = bpy.data.lights.new(name, 'SPOT')
    ld.energy = watts
    ld.color = C.lin(color)[:3]
    ld.spot_size = math.radians(size_deg)
    ld.spot_blend = 0.6
    ld.shadow_soft_size = 0.1
    ob = C.link(bpy.data.objects.new(name, ld))
    ob.matrix_world = M_world
    return ob


# ------------------------------------------------------------------ string lights
BULB_COLS = ['#ff4a3a', '#ffc04a', '#4cff6a', '#5aa8ff', '#ffc04a']


def bulb_mats():
    return [emit_mat('bulb%d' % i, c, 9.0) for i, c in enumerate(BULB_COLS)]


def string_lights(p0, p1, sag, n, mats, r=0.07, wire=None):
    bm_list = {i: bmesh.new() for i in range(len(mats))}
    p0, p1 = Vector(p0), Vector(p1)
    pts = []
    for i in range(n):
        t = (i + 0.5) / n
        p = p0.lerp(p1, t)
        p.z -= sag * 4 * t * (1 - t) + 0.05
        pts.append(p)
        bm = bm_list[i % len(mats)]
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r,
                                   matrix=Matrix.Translation(p) @ Matrix.Scale(1.0, 4))
    obs = []
    for i, bm in bm_list.items():
        me = bpy.data.meshes.new('bulbs')
        bm.to_mesh(me)
        bm.free()
        for f in me.polygons:
            f.use_smooth = True
        ob = C.mesh_obj('bulbs', me)
        ob.data.materials.append(mats[i])
        obs.append(ob)
    # wire
    cu = bpy.data.curves.new('wire', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = 0.012
    sp = cu.splines.new('POLY')
    m = 24
    sp.points.add(m)
    for i in range(m + 1):
        t = i / m
        p = p0.lerp(p1, t)
        p.z -= sag * 4 * t * (1 - t)
        sp.points[i].co = (p.x, p.y, p.z, 1)
    wob = C.link(bpy.data.objects.new('wire', cu))
    if wire:
        cu.materials.append(wire)
    return obs


def catmull(pts, step=0.4):
    P = [Vector(p) for p in pts]
    P = [P[0] + (P[0] - P[1])] + P + [P[-1] + (P[-1] - P[-2])]
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        n = max(2, int((p2 - p1).length / step))
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-2])
    return out


def road(pts, width=3.4):
    """Trampled-snow farm track with two tyre ruts (procedural strip mesh + UV-driven shader)."""
    c = catmull([(x, y, 0) for x, y in pts])
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    nseg = 8
    rows = []
    for i, p in enumerate(c):
        a = c[max(0, i - 1)]
        b = c[min(len(c) - 1, i + 1)]
        t = (b - a).normalized()
        n = Vector((-t.y, t.x, 0))
        row = []
        for j in range(nseg + 1):
            u = j / nseg
            q = p + n * (u - 0.5) * width
            q.z = height(q.x, q.y) + 0.035
            row.append((bm.verts.new(q), u))
        rows.append(row)
    for i in range(len(rows) - 1):
        for j in range(nseg):
            vs = (rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j])
            f = bm.faces.new([v for v, _ in vs])
            f.smooth = True
            for loop, (_, u) in zip(f.loops, vs):
                loop[uvl].uv = (u, i * 0.1)
    me = bpy.data.meshes.new('road')
    bm.to_mesh(me)
    bm.free()
    ob = C.mesh_obj('road', me)
    m = bpy.data.materials.new('road')
    T = C.NT(m)
    bsdf = [n for n in T.n if n.type == 'BSDF_PRINCIPLED'][0]
    uv = T.node('ShaderNodeUVMap')
    sep = T.node('ShaderNodeSeparateXYZ')
    T.link(uv.outputs['UV'], sep.inputs[0])
    u = sep.outputs['X']
    ruts = T.math('MAXIMUM',
                  T.maprange(T.math('ABSOLUTE', T.math('SUBTRACT', u, 0.30)), 0.05, 0.085, 1.0, 0.0),
                  T.maprange(T.math('ABSOLUTE', T.math('SUBTRACT', u, 0.70)), 0.05, 0.085, 1.0, 0.0))
    edge = T.maprange(T.math('ABSOLUTE', T.math('SUBTRACT', u, 0.5)), 0.30, 0.5, 1.0, 0.0)
    col = T.lerp(C.lin('#d3dded'), C.lin('#a9b4c4'), ruts)
    col = T.lerp(C.lin('#eef3f9'), col, edge)
    T.link(col, bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.9
    bsdf.inputs['Specular IOR Level'].default_value = 0.15
    ob.data.materials.append(m)
    return ob


def flakes(n, box, seed=3):
    rnd = random.Random(seed)
    bm = bmesh.new()
    (x0, x1), (y0, y1), (z0, z1) = box
    for i in range(n):
        p = Vector((rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(z0, z1)))
        r = rnd.uniform(0.025, 0.055) * (1 + max(0, (8 - (p.y - y0))) * 0.03)
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r, matrix=Matrix.Translation(p))
    me = bpy.data.meshes.new('flakes')
    bm.to_mesh(me)
    bm.free()
    for f in me.polygons:
        f.use_smooth = True
    ob = C.mesh_obj('flakes', me)
    m = bpy.data.materials.new('flake')
    T = C.NT(m)
    T.n.clear()
    lw = T.node('ShaderNodeLayerWeight')
    lw.inputs['Blend'].default_value = 0.5
    em = T.node('ShaderNodeEmission')
    em.inputs['Color'].default_value = C.lin('#ffffff')
    em.inputs['Strength'].default_value = 1.4
    tr = T.node('ShaderNodeBsdfTransparent')
    mix = T.node('ShaderNodeMixShader')
    fac = T.maprange(lw.outputs['Facing'], 0.2, 0.85, 0.0, 1.0)
    T.link(fac, mix.inputs[0])
    T.link(em.outputs[0], mix.inputs[1])
    T.link(tr.outputs[0], mix.inputs[2])
    out = T.node('ShaderNodeOutputMaterial')
    T.link(mix.outputs[0], out.inputs['Surface'])
    try:
        m.surface_render_method = 'BLENDED'
    except Exception:
        pass
    ob.data.materials.append(m)
    ob.visible_shadow = False
    return ob


# ------------------------------------------------------------------ the ranch
def animal(name, loc, yaw, s=1.0):
    A = os.path.join('animals')
    sj = json.load(open(os.path.join(M, 'animals', name + '_sockets.json')))
    root = bpy.data.objects.new(name, None)
    C.link(root)
    r, o = place('animals/%s_body.glb' % name, (0, 0, 0), snow=False, parent=root)
    r, o = place('animals/%s_head.glb' % name, tuple(g2b(sj['head'])), snow=False, parent=root)
    for lp in sj['legs']:
        place('animals/%s_leg.glb' % name, tuple(g2b(lp)), snow=False, parent=root)
    root.location = loc
    root.rotation_euler = (0, 0, math.radians(yaw))
    root.scale = (s, s, s)
    return root


def truck(loc, yaw, s):
    root, parts = place('kenney/car-kit/truck.glb', loc, yaw, s, snow=True, snow_lo=0.75, name='truck',
                        paint=None)
    kits = json.load(open(os.path.join(M, 'vehicle_kits', 'kits.json')))['kits']
    ap = json.load(open(os.path.join(M, 'vehicle_kits', 'attach_points.json')))['truck']

    def kit(file, pos, scale):
        r, _ = place('vehicle_kits/' + file, tuple(g2b(pos)), 0, scale[0] if isinstance(scale, list) else scale,
                     snow=False, parent=root)
        return r

    kit('roof_snow_cap_truck.glb', ap['roof_top'], 1.0)
    kit('string_lights_roof_truck.glb', ap['roof_top'], 1.0)
    w = kits['wreath_grille']['bodies']['truck']
    kit('wreath_grille.glb', w['pos'], w['scale'])
    a = kits['antlers']['bodies']['truck']
    kit('antlers.glb', a['pos'], a['scale'])
    p = kits['roof_rack_presents']['bodies'].get('truck')
    if p:
        kit('roof_rack_presents.glb', p['pos'], p['scale'])
    bpy.context.view_layer.update()
    # brighten the kit bulbs
    for o in root.children_recursive:
        if o.type == 'MESH':
            for m in o.data.materials:
                if m and m.name.startswith('bulb'):
                    for n in m.node_tree.nodes:
                        if n.type == 'BSDF_PRINCIPLED':
                            n.inputs['Emission Strength'].default_value = 12.0
    # headlights
    for sx in (-1, 1):
        hp = root.matrix_world @ Vector((sx * 0.48, -1.47, 0.62))
        fwd = root.matrix_world.to_3x3() @ Vector((0, -1, -0.12))
        rot = fwd.to_track_quat('-Z', 'Z').to_matrix().to_4x4()
        spot('head%d' % sx, Matrix.Translation(hp) @ rot, '#ffe3a8', 260, 42)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.075 * s / 1.7, location=hp)
        g = bpy.context.active_object
        g.data.materials.append(emit_mat('headglow', '#fff1cc', 6.0))
    return root


def portrait_extras(rnd):
    """Foreground dressing only shown in the tall capsules (their lower third is otherwise empty)."""
    tagged = []

    def tag(root):
        for o in [root] + list(root.children_recursive):
            o['portrait_only'] = 1
            tagged.append(o)

    tag(place('vehicles/sled.glb', (-2.4, -8.0, 0), 28, 1.5, snow=False)[0])
    tag(place('props/gift_pile.glb', (-3.4, -9.3, 0), 15, 1.1, snow=False)[0])
    tag(place('props/hay_bale.glb', (4.4, -7.2, 0), 12, 1.3, snow_lo=0.55)[0])
    tag(place('props/hay_bale.glb', (4.9, -8.6, 0), -25, 1.3, snow_lo=0.55)[0])
    tag(animal('chicken', (4.6, -9.9, 0), -30, 1.3))
    tag(animal('chicken', (3.9, -10.6, 0), 15, 1.3))
    tag(animal('goat', (-0.6, -9.6, 0), 35, 1.2))
    return tagged


def build(seed=11):
    rnd = random.Random(seed)
    scn = bpy.context.scene
    ground()
    sky()
    # warm low sun from the front-right, blue dusk ambient from the sky
    sun('key', (72, 0, 38), '#ffc48a', 2.6, angle=4)
    sun('rim', (78, 0, 205), '#ffb070', 1.6, angle=6, shadow=False)
    # --- hero props
    truck((-1.2, -3.6, 0), 34, 1.75)
    barn, _ = place('cartoon/quaternius-farm-buildings/barn.glb', (7.5, 9.5, 0), -24, 1.0, snow_lo=0.45)
    place('cartoon/quaternius-farm-buildings/silo.glb', (13.6, 14.5, 0), 0, 1.0, snow_lo=0.45)
    house, _ = place('cartoon/tinytreats-homely-house/house.glb', (-10.0, 11.0, 0), 22, 1.0, snow_lo=0.45)
    place('cartoon/kaykit-holiday-bits/christmas_tree_decorated.glb', (-6.3, 6.0, 0), 0, 1.5, snow=False)
    # warm interiors (barn door + loft, house windows/porch)
    bpy.context.view_layer.update()
    bw = barn.matrix_world
    for (lx, ly, lz, w) in [(0, -3.0, 1.6, 900), (0, -3.4, 4.4, 300)]:
        point('barnlight', bw @ Vector((lx, ly, lz)), '#ffb35c', w, 0.6)
    point('barnfront', bw @ Vector((0, -5.6, 3.4)), '#ffb35c', 700, 0.4)
    point('porch', house.matrix_world @ Vector((0, -5.6, 2.4)), '#ffbe6e', 500, 0.3)
    point('housewin', house.matrix_world @ Vector((0, -3.2, 3.6)), '#ffbe6e', 250, 0.4)
    # fence line with string lights
    bulbs = bulb_mats()
    wire = emit_mat('wire', '#203024', 1.0)
    fy = -0.8
    road([(6.5, -22), (3.4, -10.5), (-1.2, -3.6), (-3.4, 0.2), (-3.6, 3.6), (-0.5, 5.6), (5.6, 5.4)])
    for i, fx in enumerate([-16.5, -10.6, 1.2, 7.1, 13.0]):
        place('cartoon/quaternius-farm-buildings/fence_2.glb', (fx, fy, 0), 0, 1.0, snow_lo=0.6)
        string_lights((fx - 2.9, fy - 0.12, 1.12), (fx + 2.9, fy - 0.12, 1.12), 0.28, 14, bulbs, wire=wire)
    # animals in the paddock
    animal('cow', (5.4, -3.2, 0), -42, 1.35)
    animal('pig', (1.0, 3.0, 0), 20, 1.2)
    animal('cow', (9.5, 4.0, 0), 25, 1.2)
    # foreground christmas bits
    place('props/snowman_cartoon.glb', (-7.8, -4.0, 0), 18, 1.35, snow=False)
    place('props/gift_pile.glb', (-6.4, -5.6, 0), -10, 1.2, snow=False)
    place('cartoon/kaykit-holiday-bits/lantern_decorated.glb', (2.4, -3.6, 0), -10, 0.85, snow=False)
    point('lantern', (2.4, -3.6, 3.15), '#ffc06a', 260, 0.15)
    for (x, y, yaw) in [(4.6, 5.8, 10), (5.6, 6.4, -20), (11.5, 6.0, 40)]:
        place('props/hay_bale.glb', (x, y, 0), yaw, 1.25, snow_lo=0.55)
    for (x, y, s) in [(-11.0, -9.0, 1.3), (10.5, -9.5, 1.4), (-14.5, -4.0, 1.6)]:
        place('cartoon/kaykit-forest-nature/Bush_1_C_Color1.glb', (x, y, 0.0), rnd.uniform(0, 360), s, snow_lo=0.25)
    # pines: framing + groves (CC0 Tiny Treats + KayKit Forest)
    pines = [('cartoon/tinytreats-homely-house/tree_large.glb', (-15.5, 6.0), 1.7),
             ('cartoon/tinytreats-homely-house/tree.glb', (-13.2, 15.5), 1.8),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (-5.5, 16.0), 1.9),
             ('cartoon/tinytreats-homely-house/tree.glb', (-2.2, 13.5), 1.5),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (2.0, 17.5), 2.0),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (17.0, 9.0), 1.9),
             ('cartoon/tinytreats-homely-house/tree.glb', (15.0, 3.0), 1.4),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (-19.0, -2.0), 1.6),
             ('cartoon/tinytreats-homely-house/tree.glb', (19.5, -1.0), 1.5),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (-24.0, 10.0), 2.0),
             ('cartoon/tinytreats-homely-house/tree_large.glb', (23.0, 14.0), 2.1)]
    for rel, (x, y), s in pines:
        place(rel, (x, y, 0), rnd.uniform(0, 360), s, snow_lo=0.35)
    # distant forest on the hills
    kk = ['cartoon/kaykit-forest-nature/Tree_4_A_Color1.glb', 'cartoon/kaykit-forest-nature/Tree_4_B_Color1.glb',
          'cartoon/tinytreats-homely-house/tree_large.glb']
    for i in range(150):
        x = rnd.uniform(-110, 110)
        y = rnd.uniform(32, 105)
        s = rnd.uniform(0.9, 1.6) * (1 + (y - 32) / 80)
        place(kk[i % 3], (x, y, height(x, y) - 0.3), rnd.uniform(0, 360), s, snow_lo=0.30)
    portrait_extras(rnd)
    # snowfall
    flakes(2600, ((-26, 26), (-15, 22), (0.2, 16)))
    return scn
