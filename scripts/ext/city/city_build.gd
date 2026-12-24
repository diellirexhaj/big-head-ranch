class_name CityBuild
extends RefCounted
## New Evergreen (city seat): turns the CityPlan into sidewalks, street paint and buildings.
## Everything is merged into a few meshes per block (body / trim / glowing glass) to stay cheap.

const GLOW_SHADER := "res://scripts/ext/city/city_glow.gdshader"
const LIT: Array[String] = ["#ffd08a", "#ffbf75", "#ffe4b5", "#ffc98f", "#ffd9a0"]
const POOL_SHADER := "res://scripts/ext/city/city_pool.gdshader"
static var _glow: ShaderMaterial = null
static var _pool: ShaderMaterial = null
static var _font: Font = null


static func lin(hex: String) -> Color:
	return Color(hex).srgb_to_linear()


static func glow_mat() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = load(GLOW_SHADER)
	return _glow


static func pool_mat() -> ShaderMaterial:
	if _pool == null:
		_pool = ShaderMaterial.new()
		_pool.shader = load(POOL_SHADER)
	return _pool


static func T(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


## A SurfaceTool for glowing pieces (windows, lamps): UVs are switched on before the first corner.
static func glow_begin() -> SurfaceTool:
	var st := Props.vc_begin()
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2.ZERO)
	return st


## One flat rectangle facing +z of xf (windows, sign lamps). Colour alpha = kind for the glow shader,
## uv2 = two numbers for the shader (random pair for a home window, size in metres for a shop window).
static func quad(st: SurfaceTool, xf: Transform3D, w: float, h: float, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var n := (xf.basis * Vector3(0, 0, 1)).normalized()
	var p: Array[Vector3] = [Vector3(-w * 0.5, -h * 0.5, 0), Vector3(w * 0.5, -h * 0.5, 0), Vector3(w * 0.5, h * 0.5, 0), Vector3(-w * 0.5, h * 0.5, 0)]
	var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uv[i])
		st.set_uv2(uv2)
		st.add_vertex(xf * p[i])


## One flat rectangle lying on the ground (facing up); UV.y runs 0..1 along +z of xf.
static func ground_quad(st: SurfaceTool, xf: Transform3D, w: float, dep: float, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var p: Array[Vector3] = [Vector3(-w * 0.5, 0, -dep * 0.5), Vector3(w * 0.5, 0, -dep * 0.5), Vector3(w * 0.5, 0, dep * 0.5), Vector3(-w * 0.5, 0, dep * 0.5)]
	var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv(uv[i])
		st.set_uv2(uv2)
		st.add_vertex(xf * p[i])


static func build(root: Node3D) -> void:
	var city := Node3D.new()
	city.name = "NewEvergreen"
	root.add_child(city)
	CityStreet.begin()
	_ground(city)
	_buildings(city)
	CityStreet.build(city)


# ---------------------------------------------------------------- sidewalks and paint
static func _ground(city: Node3D) -> void:
	var st := Props.vc_begin()
	var slab := lin("#b4b1a8")
	var kerb := lin("#7f7d79")
	for r: Rect2 in CityPlan.blocks():
		var c := r.get_center()
		Props.vc_box(st, Vector3(r.size.x + 0.3, 0.4, r.size.y + 0.3), T(c.x, CityPlan.SLAB_Y - 0.225, c.y), kerb)
		Props.vc_box(st, Vector3(r.size.x, 0.4, r.size.y), T(c.x, CityPlan.SLAB_Y - 0.2, c.y), slab)
		# paving joints every 3 m make it read as a sidewalk
		var x := r.position.x + 3.0
		while x < r.end.x - 1.0:
			Props.vc_box(st, Vector3(0.05, 0.02, r.size.y - 0.3), T(x, CityPlan.SLAB_Y, c.y), kerb)
			x += 3.0
		_slab_collider(city, r)
	Props.vc_commit(st, city, 0.3)
	# zebra crossings and parking bays
	var paint := Props.vc_begin()
	var hw := CityPlan.AVE_W * 0.5
	var hc := CityPlan.CROSS_W * 0.5
	var hr := CityPlan.RIVER_W * 0.5
	var hg := CityPlan.GATE_W * 0.5
	for x: float in CityPlan.CROSS_X:
		_zebra(paint, Vector2(x - hc - 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
		_zebra(paint, Vector2(x + hc + 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
		_zebra(paint, Vector2(x, CityPlan.AVE_Z - hw - 2.4), false, CityPlan.CROSS_W)
		_zebra(paint, Vector2(x, CityPlan.AVE_Z + hw + 2.4), false, CityPlan.CROSS_W)
		_zebra(paint, Vector2(x, CityPlan.RIVER_Z + hr + 2.4), false, CityPlan.CROSS_W)
		if x < 300.0:
			_zebra(paint, Vector2(x + hc + 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	_zebra(paint, Vector2(CityPlan.GATE_X - hg - 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
	_zebra(paint, Vector2(CityPlan.GATE_X + hg + 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
	_zebra(paint, Vector2(CityPlan.GATE_X, CityPlan.AVE_Z - hw - 2.4), false, CityPlan.GATE_W)
	_zebra(paint, Vector2(CityPlan.GATE_X, CityPlan.RIVER_Z - hr - 2.4), false, CityPlan.GATE_W)
	_zebra(paint, Vector2(CityPlan.GATE_X - hg - 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	_zebra(paint, Vector2(CityPlan.GATE_X + hg + 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	for bay: Vector2 in parking_bays():
		var side := 1.0 if bay.y > CityPlan.AVE_Z else -1.0
		Props.vc_box(paint, Vector3(0.12, 0.02, 2.3), T(bay.x - 2.8, 0.1, bay.y), Color(0.85, 0.85, 0.85))
		Props.vc_box(paint, Vector3(0.12, 0.02, 2.3), T(bay.x + 2.8, 0.1, bay.y), Color(0.85, 0.85, 0.85))
		Props.vc_box(paint, Vector3(5.6, 0.02, 0.12), T(bay.x, 0.1, bay.y - side * 1.15), Color(0.85, 0.85, 0.85))
	Props.vc_commit(paint, city, 0.0, 260.0, false)


## Centres of the parking bays along both kerbs of the avenue (x, z).
static func parking_bays() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var stops: Array[float] = [205.0, 250.0, 295.0, 340.0]
	var x := 180.0
	while x < 357.0:
		var ok := true
		for s: float in stops:
			if absf(x - s) < 12.5:
				ok = false
		if ok:
			out.append(Vector2(x, CityPlan.AVE_Z - CityPlan.AVE_W * 0.5 + 1.2))
			if x < 277.0 or x > 313.0:
				out.append(Vector2(x, CityPlan.AVE_Z + CityPlan.AVE_W * 0.5 - 1.2))
		x += 5.6
	return out


## White stripes across a road. along_x = the road being crossed runs east-west.
static func _zebra(st: SurfaceTool, at: Vector2, along_x: bool, road_w: float) -> void:
	var n := int(road_w - 0.6)
	for i in n:
		var off := -road_w * 0.5 + 0.8 + float(i) * (road_w - 1.6) / float(maxi(n - 1, 1))
		if along_x:
			Props.vc_box(st, Vector3(3.0, 0.02, 0.5), T(at.x, 0.1, at.y + off), Color(0.92, 0.92, 0.9))
		else:
			Props.vc_box(st, Vector3(0.5, 0.02, 3.0), T(at.x + off, 0.1, at.y), Color(0.92, 0.92, 0.9))


## Sidewalk collider with sloped edges, so feet and wheels roll up the kerb instead of bumping into it.
static func _slab_collider(city: Node3D, r: Rect2) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "asphalt")
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var top := CityPlan.SLAB_Y
	for sx: float in [0.0, 1.0]:
		for sz: float in [0.0, 1.0]:
			var x := r.position.x + r.size.x * sx
			var z := r.position.y + r.size.y * sz
			pts.append(Vector3(x, top, z))
			pts.append(Vector3(x + (sx * 2.0 - 1.0) * 0.4, -0.3, z + (sz * 2.0 - 1.0) * 0.4))
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	city.add_child(sb)


# ---------------------------------------------------------------- buildings
static func _buildings(city: Node3D) -> void:
	var chunks: Dictionary = {}
	var tanks: Array = []
	for d: Dictionary in CityPlan.buildings():
		var key: int = d["block"]
		if not chunks.has(key):
			chunks[key] = [Props.vc_begin(), Props.vc_begin(), glow_begin()]
		var c: Array = chunks[key]
		CityHouse.make(city, d, c[0], c[1], c[2], tanks)
	for key: int in chunks:
		var c: Array = chunks[key]
		Props.vc_commit(c[0], city, 1.0)
		Props.vc_commit(c[1], city, 0.25, 0.0, false)
		var mi := Props.vc_commit(c[2], city, 0.0, 0.0, false)
		mi.material_override = glow_mat()
	if not tanks.is_empty():
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.25
		cyl.bottom_radius = 1.35
		cyl.height = 2.6
		cyl.radial_segments = 10
		cyl.rings = 1
		MapDressing._mm_prim(city, cyl, tanks, Toon.mat(Color("#7a5236"), 1.0))
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 1.5
		cone.height = 0.9
		cone.radial_segments = 10
		cone.rings = 1
		var tops: Array = []
		for t: Transform3D in tanks:
			tops.append(t * T(0, 1.75, 0))
		MapDressing._mm_prim(city, cone, tops, Toon.mat(Color("#4a4f58"), 1.0))


static func font() -> Font:
	if _font == null and ResourceLoader.exists(MapBuilder.SIGN_FONT):
		_font = load(MapBuilder.SIGN_FONT)
	return _font


## A shop / street sign text that stays readable at night (not shaded).
static func label(parent: Node3D, xf: Transform3D, text: String, max_w: float, max_h: float, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = font()
	l.font_size = 64
	l.outline_size = 0
	var tw := float(text.length()) * 30.0
	if font() != null:
		tw = font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(max_w / maxf(tw, 1.0), max_h / 64.0)
	l.modulate = col
	l.double_sided = false
	l.visibility_range_end = 120.0
	l.transform = xf
	parent.add_child(l)
