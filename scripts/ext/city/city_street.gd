class_name CityStreet
extends RefCounted
## New Evergreen (city seat): street life - lamps, light strings over the avenue, the plaza and its big tree.
## Small coloured bulbs from every part of the city are collected here and drawn as a few MultiMeshes
## (one per stretch of street), and the warm pools of light on the ground as ONE mesh - no real lamps needed.

const SCHEMES: Array = [
	["#ffe2a8"], ["#ff3b30", "#2fbf5a"], ["#ff3b30", "#ffd23a", "#2fbf5a", "#3a8dff"], ["#bfe6ff", "#ffffff"],
	["#ffc23a", "#fff0c0"], ["#ff6fb0", "#3ad6c8"], ["#3a8dff", "#bfe6ff"], ["#ff3b30", "#ffffff"],
]
## Real lamps are expensive: the whole district gets at most this many (the rest is glowing paint).
const MAX_LIGHTS := 8
static var _bulbs: Dictionary = {}
static var _pools: SurfaceTool = null
static var _lights := 0


static func begin() -> void:
	_bulbs = {}
	_pools = CityBuild.glow_begin()
	_lights = 0


## One small glowing ball. far = part of something big (the plaza tree, strings over the avenue).
static func bulb(p: Vector3, hex: String, s: float = 1.0, far: bool = false) -> void:
	var key: int = (1000 if far else 0) + int(p.x / 48.0)
	if not _bulbs.has(key):
		_bulbs[key] = []
	var c := Color(hex)
	c.a = 0.5
	(_bulbs[key] as Array).append([Transform3D(Basis().scaled(Vector3(s, s, s)), p), c])


## A sagging string of bulbs from a to b in the colours of a scheme.
static func bulb_string(trim: SurfaceTool, a: Vector3, b: Vector3, scheme: int, sag: float, spacing: float = 0.6, s: float = 1.0, far: bool = false) -> void:
	var cols: Array = SCHEMES[scheme % SCHEMES.size()]
	var n: int = maxi(2, int(a.distance_to(b) / spacing))
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		if trim != null and (i % 3 == 0 or i == n):
			Props.vc_beam(trim, prev, p, 0.025, Color(0.02, 0.02, 0.02))
			prev = p
		if i < n:
			bulb(p - Vector3(0, 0.07, 0), cols[i % cols.size()], s, far)


## A round pool of warm light on the ground (shows only after dark).
static func pool(p: Vector3, radius: float, hex: String) -> void:
	CityBuild.ground_quad(_pools, Transform3D(Basis(), p), radius * 2.0, radius * 2.0, Color(hex), Vector2(0, 0))


## Light falling out of a shop window onto the sidewalk. xf = foot of the wall, +z points away from it.
static func spill(xf: Transform3D, w: float, dep: float, col: Color) -> void:
	CityBuild.ground_quad(_pools, xf * CityBuild.T(0, 0.035, dep * 0.5), w, dep, col, Vector2(1, 0))


## One of the few real lamps (only on after dark, fades out 40-50 m away, no shadows).
static func night_light(city: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	if _lights >= MAX_LIGHTS:
		return
	_lights += 1
	var ol := OmniLight3D.new()
	ol.position = pos
	ol.light_color = col
	ol.light_energy = energy
	ol.omni_range = minf(rng, 12.0)
	ol.omni_attenuation = 1.2
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 40.0
	ol.distance_fade_length = 10.0
	ol.add_to_group("night_light")
	ol.visible = false
	city.add_child(ol)


static func flush(city: Node3D) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	mesh.radial_segments = 5
	mesh.rings = 2
	for key: int in _bulbs:
		var rows: Array = _bulbs[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = rows.size()
		for i in rows.size():
			mm.set_instance_transform(i, rows[i][0])
			mm.set_instance_color(i, rows[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = CityBuild.glow_mat()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = (280.0 if key >= 1000 else 130.0) * Settings.view_scale()
		mmi.visibility_range_end_margin = 10.0
		city.add_child(mmi)
	_bulbs = {}
	var pm := MeshInstance3D.new()
	pm.mesh = _pools.commit()
	pm.material_override = CityBuild.pool_mat()
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pm.visibility_range_end = 160.0 * Settings.view_scale()
	pm.visibility_range_end_margin = 12.0
	city.add_child(pm)
	_pools = null


static func build(city: Node3D) -> void:
	var trim := Props.vc_begin()
	var body := Props.vc_begin()
	var glow := CityBuild.glow_begin()
	_lamps(city, trim, glow)
	_avenue_strings(trim)
	_tree(city, trim, body, glow)
	_manholes(city, trim)
	CityProps.build(city, trim, body, glow)
	Props.vc_commit(body, city, 0.6, 220.0)
	Props.vc_commit(trim, city, 0.15, 130.0, false)
	var mi := Props.vc_commit(glow, city, 0.0, 300.0, false)
	mi.material_override = CityBuild.glow_mat()
	flush(city)


## Where the street lamps stand: Vector3(x, z, yaw) with the arm pointing over the road.
static func lamp_spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var stops: Array[float] = [205.0, 250.0, 295.0, 340.0]
	var x := 181.0
	var k := 0
	while x < 357.0:
		var ok := true
		for s: float in stops:
			if absf(x - s) < 7.5:
				ok = false
		if ok:
			if k % 2 == 0:
				out.append(Vector3(x, CityPlan.N_Z1 - 0.55, 0.0))
			elif x < 277.0 or x > 313.0:
				out.append(Vector3(x, CityPlan.S_Z0 + 0.55, PI))
			if k % 3 == 0 and x > 209.0 and x < 336.0 and absf(x - 295.0) > 8.0:
				out.append(Vector3(x + 3.0, CityPlan.N_Z0 + 0.55, PI))
		k += 1
		x += 8.0
	for cx: float in CityPlan.CROSS_X:
		out.append(Vector3(cx - 4.55, 345.0, PI * 0.5))
		out.append(Vector3(cx + 4.55, 309.0, -PI * 0.5))
	return out


static func _lamps(city: Node3D, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var iron := CityBuild.lin("#1f3a2e")
	var real: Array[int] = [197, 229, 261, 325]
	for sp: Vector3 in lamp_spots():
		var xf := Transform3D(Basis(Vector3.UP, sp.z), Vector3(sp.x, CityPlan.SLAB_Y, sp.y))
		Props.vc_box(trim, Vector3(0.3, 0.5, 0.3), xf * CityBuild.T(0, 0.25, 0), iron)
		Props.vc_box(trim, Vector3(0.13, 5.2, 0.13), xf * CityBuild.T(0, 2.6, 0), iron)
		Props.vc_beam(trim, xf * Vector3(0, 5.1, 0), xf * Vector3(0, 5.35, 1.3), 0.09, iron)
		Props.vc_box(trim, Vector3(0.5, 0.08, 0.5), xf * CityBuild.T(0, 5.3, 1.3), iron)
		var lamp := Color("#ffd89a")
		lamp.a = 0.5
		Props.vc_box(glow, Vector3(0.36, 0.42, 0.36), xf * CityBuild.T(0, 5.05, 1.3), lamp)
		wreath(trim, xf * CityBuild.T(0, 3.6, 0.1), 0.42)
		pool(xf * Vector3(0, 0.05, 0.9), 5.2, "#ffcf8f")
		if is_zero_approx(sp.z) and int(sp.x) in real:
			night_light(city, xf * Vector3(0, 4.6, 1.3), Color("#ffcf8f"), 2.0, 12.0)


## A green ring with a red bow, facing +z of xf.
static func wreath(trim: SurfaceTool, xf: Transform3D, r: float) -> void:
	var green := CityBuild.lin("#1f6b3a")
	for i in 10:
		var a := TAU * float(i) / 10.0
		var p := Vector3(cos(a) * r, sin(a) * r, 0)
		Props.vc_box(trim, Vector3(r * 0.62, r * 0.36, r * 0.36), xf * Transform3D(Basis(Vector3(0, 0, 1), a + PI * 0.5), p), green)
	var red := CityBuild.lin("#c21f2b")
	Props.vc_box(trim, Vector3(r * 0.7, r * 0.35, r * 0.3), xf * CityBuild.T(0, -r, 0.08), red)
	Props.vc_box(trim, Vector3(r * 0.22, r * 0.7, r * 0.2), xf * CityBuild.T(0, -r * 1.35, 0.08), red)


## Zig-zag strings of lights high over Garland Avenue, from house front to house front.
static func _avenue_strings(trim: SurfaceTool) -> void:
	var x := 181.0
	var k := 0
	while x < 352.0:
		var x2 := x + 9.0
		if not (x < 300.5 and x2 > 289.5) and not (x2 > 277.0 and x < 313.0):
			var a := Vector3(x, 8.3, 317.1) if k % 2 == 0 else Vector3(x, 8.3, 334.9)
			var b := Vector3(x2, 8.3, 334.9) if k % 2 == 0 else Vector3(x2, 8.3, 317.1)
			bulb_string(trim, a, b, k % SCHEMES.size(), 1.3, 0.7, 1.25, true)
		k += 1
		x = x2


## How wide the plaza tree is at a height above its foot (the tiers overlap like a real fir).
static func tree_radius(y: float) -> float:
	var best := 0.0
	for i in 6:
		var t := float(i) / 6.0
		var y0 := 1.2 + 2.15 * float(i)
		if y < y0 or y > y0 + 3.6:
			continue
		var top := 0.0 if i == 5 else lerpf(1.6, 0.4, t)
		best = maxf(best, lerpf(lerpf(4.6, 1.3, t), top, (y - y0) / 3.6))
	return best


## The huge Christmas tree of Evergreen Plaza.
static func _tree(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	var c := Vector3(CityPlan.TREE_POS.x, CityPlan.SLAB_Y, CityPlan.TREE_POS.y)
	var green := Toon.mat(Color("#1d5a37"), 0.45)
	var tiers := 6
	for i in tiers:
		var cone := CylinderMesh.new()
		var t := float(i) / float(tiers)
		cone.top_radius = 0.0 if i == tiers - 1 else lerpf(1.6, 0.4, t)
		cone.bottom_radius = lerpf(4.6, 1.3, t)
		cone.height = 3.6
		cone.radial_segments = 14
		cone.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = green
		mi.position = c + Vector3(0, 3.0 + float(i) * 2.15, 0)
		city.add_child(mi)
	Props.vc_box(body, Vector3(1.0, 1.6, 1.0), CityBuild.T(c.x, c.y + 0.8, c.z), CityBuild.lin("#5a3b26"))
	# round stone planter you can lean on, with wrapped presents inside
	for i in 12:
		var a := TAU * float(i) / 12.0
		Props.vc_box(body, Vector3(1.75, 0.7, 0.5), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), c + Vector3(cos(a) * 3.2, 0.35, sin(a) * 3.2)), CityBuild.lin("#a9a092"))
	Props.collider_box(Vector3(5.0, 3.0, 5.0), CityBuild.T(c.x, c.y + 1.5, c.z), city)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1225
	var wrap: Array[String] = ["#c21f2b", "#1f6b3a", "#d9a441", "#2a5fa8", "#f1ead8", "#8a2f6b"]
	for i in 11:
		var a := TAU * float(i) / 11.0 + rng.randf_range(-0.15, 0.15)
		var gs := Vector3(rng.randf_range(0.55, 1.0), rng.randf_range(0.45, 0.9), rng.randf_range(0.55, 1.0))
		var gx := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + Vector3(cos(a) * 2.1, gs.y * 0.5 + 0.05, sin(a) * 2.1))
		var wi := rng.randi_range(0, wrap.size() - 1)
		Props.vc_box(body, gs, gx, CityBuild.lin(wrap[wi]))
		var rib := CityBuild.lin(wrap[(wi + 2) % wrap.size()])
		Props.vc_box(trim, Vector3(gs.x + 0.03, gs.y + 0.03, 0.14), gx, rib)
		Props.vc_box(trim, Vector3(0.14, gs.y + 0.03, gs.z + 0.03), gx, rib)
	# bulbs wound round the branches, big baubles, and a star
	var cols: Array = SCHEMES[2]
	var n := 440
	for i in n:
		var t := float(i) / float(n)
		var y := 1.45 + t * 13.7
		var r := tree_radius(y) + 0.1
		var a := t * 15.0 * TAU
		bulb(c + Vector3(cos(a) * r, y, sin(a) * r), cols[i % cols.size()], 1.5, true)
	var balls: Array[String] = ["#e0242f", "#ffc23a", "#f4f0e6", "#3a8dff"]
	for i in 70:
		var y := rng.randf_range(1.6, 13.6)
		var r := tree_radius(y) + 0.05
		var a := rng.randf() * TAU
		bulb(c + Vector3(cos(a) * r, y - 0.25, sin(a) * r), balls[i % balls.size()], 3.0, true)
	var gold := Color("#ffd75a")
	gold.a = 0.5
	_star(glow, c + Vector3(0, 16.25, 0), 1.25, 0.52, gold)
	pool(c + Vector3(0, 0.06, 0), 13.0, "#ffd9a0")
	night_light(city, c + Vector3(0, 5.0, 5.2), Color("#ffd9a0"), 2.6, 12.0)
	# strings of lights from the tree top out to four poles at the plaza corners
	var iron := CityBuild.lin("#1f3a2e")
	var k2 := 0
	for off: Vector2 in [Vector2(-15.5, -6.5), Vector2(15.5, -6.5), Vector2(-15.5, 4.2), Vector2(15.5, 4.2)]:
		var pp := c + Vector3(off.x, 0, off.y)
		Props.vc_box(trim, Vector3(0.16, 7.0, 0.16), CityBuild.T(pp.x, pp.y + 3.5, pp.z), iron)
		bulb_string(trim, c + Vector3(0, 13.5, 0), pp + Vector3(0, 6.9, 0), k2 + 3, 1.6, 0.6, 1.3, true)
		k2 += 1


## A five-point star that reads from every side (two crossed flat stars).
static func _star(glow: SurfaceTool, c: Vector3, big: float, small: float, col: Color) -> void:
	for yaw: float in [0.0, PI * 0.5]:
		var b := Basis(Vector3.UP, yaw)
		var pts: Array[Vector3] = []
		for i in 10:
			var a := PI * 0.5 + TAU * float(i) / 10.0
			var rr := big if i % 2 == 0 else small
			pts.append(c + b * Vector3(cos(a) * rr, sin(a) * rr, 0))
		var nrm := b * Vector3(0, 0, 1)
		for i in 10:
			var p0 := pts[i]
			var p1 := pts[(i + 1) % 10]
			for tri: Array in [[c, p0, p1], [c, p1, p0]]:
				for v: Vector3 in tri:
					glow.set_color(col)
					glow.set_normal(nrm)
					glow.add_vertex(v)
	Props.vc_box(glow, Vector3(0.3, 0.3, 0.3), Transform3D(Basis(), c), col)


## Manhole covers in the avenue with steam drifting up, like a big city in winter.
static func manhole_spots() -> Array[Vector3]:
	return [Vector3(222, 0.1, 327.4), Vector3(268, 0.1, 324.3), Vector3(318, 0.1, 327.6), Vector3(250, 0.1, 311.0)]


static func _manholes(city: Node3D, trim: SurfaceTool) -> void:
	var soft := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.5))
	g.set_color(1, Color(1, 1, 1, 0.0))
	soft.gradient = g
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 64
	soft.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	mat.albedo_color = Color(0.92, 0.94, 1.0, 0.5)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.5, 1.5)
	qm.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 0.8))
	fade.set_color(2, Color(1, 1, 1, 0.0))
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	for p: Vector3 in manhole_spots():
		for yaw: float in [0.0, PI * 0.25]:
			Props.vc_box(trim, Vector3(0.82, 0.03, 0.82), Transform3D(Basis(Vector3.UP, yaw), p), CityBuild.lin("#2b2d31"))
		var cp := CPUParticles3D.new()
		cp.mesh = qm
		cp.amount = 9
		cp.lifetime = 4.0
		cp.preprocess = 4.0
		cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		cp.emission_sphere_radius = 0.25
		cp.direction = Vector3(0.25, 1, 0.1)
		cp.spread = 14.0
		cp.gravity = Vector3(0.12, 0.25, 0.0)
		cp.initial_velocity_min = 0.7
		cp.initial_velocity_max = 1.1
		cp.scale_amount_min = 0.7
		cp.scale_amount_max = 1.3
		cp.scale_amount_curve = grow
		cp.color_ramp = fade
		cp.position = p + Vector3(0, 0.2, 0)
		cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cp.visibility_range_end = 70.0 * Settings.view_scale()
		city.add_child(cp)
