class_name MapDressing
extends RefCounted
## Fills the map: chunked forests + ground clutter (MultiMesh), Maple Lane neighborhood, Newer City,
## neighbor farms, horse auction arena, race grandstand, roadside lamps/poles/signs, yard Christmas decor.
## Deterministic (seeded) so every peer builds the same world.

const CHUNK := 180.0
const FARMSTEADS := [Vector3(-320, 0, -150), Vector3(-330, 0, 180), Vector3(-236, 0, -206), Vector3(-205, 0, 205), Vector3(215, 0, 290), Vector3(250, 0, -340), Vector3(-40, 0, -330), Vector3(100, 0, 318)]
const K := "res://assets/models/kenney/"
const HOUSE_TINTS := [Color("#f6d3c4"), Color("#d4ecd9"), Color("#f7ebc4"), Color("#dcd2f0"), Color("#f9dcc0"), Color("#cfe3f4"), Color("#f2c9d3"), Color("#e9e4da")]
static var _parts_cache: Dictionary = {}


# ======================================================================== multimesh helpers
const PINE_TINT := Color(0.62, 0.86, 0.58)
const CF := "res://assets/models/cartoon/kaykit-forest-nature/"
const PROPS := "res://assets/models/props/"
## Rounded cartoon trees: [path, min scale, max scale, width factor]. Snowy teal pines dominate.
const PP := "res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb"
const TT := "res://assets/models/cartoon/tinytreats-homely-house/"
const TREES := [
	[PP, 1.7, 2.6, 1.15], [PP, 1.7, 2.6, 1.15], [PP, 1.5, 2.2, 1.2], [PP, 1.9, 2.8, 1.1],
	[TT + "tree.glb", 2.0, 3.0, 1.0], [TT + "tree_large.glb", 1.6, 2.4, 1.0], [TT + "tree_large.glb", 1.8, 2.6, 1.0],
	[CF + "Tree_4_B_Color1.glb", 1.1, 1.5, 1.45], [CF + "Tree_Bare_2_B_Color1.glb", 1.2, 1.6, 1.0],
]


static func _toon_copy(mat: Material, snow: float, tint: Color = Color.WHITE) -> Material:
	if mat is BaseMaterial3D:
		var b := mat as BaseMaterial3D
		if b.albedo_texture:
			return Toon.tex_mat(b.albedo_texture, b.albedo_color * tint, snow)
		var c := b.albedo_color
		# only tint the green foliage, keep trunks brown
		if c.g > c.r * 1.1:
			c = c * tint
		if b.emission_enabled:
			return Toon.mat(c, 0.0, 1.5)  # bulbs / lanterns keep glowing when scattered
		return Toon.mat(c, snow)
	return Toon.mat(Color(0.8, 0.8, 0.8), snow)


## [[Mesh with toon materials, Transform3D relative to model root], ...]
static func parts(path: String, snow: float = 1.0) -> Array:
	var tint := PINE_TINT if path.contains("nature-kit/tree") or path.contains("nature-kit/plant") else Color.WHITE
	if path.contains("kaykit-forest-nature/Tree_4") or path.contains("kaykit-forest-nature/Bush"):
		tint = Color(0.72, 0.88, 0.86)
	if path.contains("kaykit-forest-nature/Tree_Bare"):
		tint = Color(0.5, 0.74, 1.0)   # leafless trees are all trunk: bark brown instead of the pack's bright orange
	var key := "%s|%.2f" % [path, snow]
	if _parts_cache.has(key):
		return _parts_cache[key]
	var out: Array = []
	var inst := Toon.model(path)
	if inst:
		for mi in Toon._all_meshes(inst):
			var m := (mi as MeshInstance3D).mesh
			if m == null:
				continue
			var copy := m.duplicate() as Mesh
			for s in copy.get_surface_count():
				copy.surface_set_material(s, _toon_copy(m.surface_get_material(s), snow, tint))
			out.append([copy, MapBuilder._rel_xform(mi, inst)])
		inst.free()
	# a model made of several parts (the snowy pine has five) becomes ONE mesh: one MultiMesh per map chunk
	# instead of one per part, same look
	if out.size() > 1:
		var join: Array = []
		for pt: Array in out:
			var m: Mesh = pt[0]
			var mats: Array = []
			for s in m.get_surface_count():
				mats.append(m.surface_get_material(s))
			join.append([m, pt[1], mats])
		var joined := Props.join_meshes(join)
		if joined != null:
			out = [[joined, Transform3D.IDENTITY]]
	_parts_cache[key] = out
	return out


## Scatter a model many times, split into map chunks so each chunk is culled separately.
static func scatter(root: Node3D, path: String, xforms: Array, snow: float = 1.0, shadows: bool = true, vis_end: float = 0.0) -> void:
	if xforms.is_empty():
		return
	var ps := parts(path, snow)
	if ps.is_empty():
		return
	var chunks: Dictionary = {}
	for xf in xforms:
		var o: Vector3 = (xf as Transform3D).origin
		var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(xf)
	for key in chunks:
		var arr: Array = chunks[key]
		for p in ps:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = p[0]
			mm.instance_count = arr.size()
			for i in arr.size():
				mm.set_instance_transform(i, (arr[i] as Transform3D) * (p[1] as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			if not shadows:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mmi.visibility_range_end = vis_end * Settings.view_scale()
				mmi.visibility_range_end_margin = 20.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(mmi)


static func _rescale(xforms: Array, f: float) -> Array:
	var out: Array = []
	for xf in xforms:
		var t: Transform3D = xf
		out.append(Transform3D(t.basis.scaled(Vector3.ONE * f), t.origin))
	return out


static func _xf(x: float, z: float, yaw: float, s: float, y_off: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, MapBuilder.height(x, z) + y_off, z))


# ======================================================================== entry
static func build(root: Node3D) -> void:
	var d := Node3D.new()
	d.name = "Dressing"
	root.add_child(d)
	_neighborhood(d)
	_new_city(d)
	_farms(d)
	_horse_auction(d)
	_grandstand(d)
	_roadside(d)
	_candy_cane_court(d)
	_farmsteads(d)
	_pond_park(d)
	_chapel(d)
	_road_fences(d)
	_xmas_market(d)
	_water_tower(d)
	MapExpansion.build(d)
	MapDense.build(d, root)
	# nature last, so trees and rocks grow around every building instead of through them
	_forest(d)
	_clutter(d)
	_groves(d)
	_road_marks(d)
	_road_wear(d)


# ======================================================================== road markings
## White paint on the asphalt: a zebra crossing on every arm of every junction, and a stop line
## where a side street meets a bigger road. Worked out from the road table, nothing is placed by hand.
static func _road_marks(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# every paved road as [from, to, width, kind]; kind 1 = main street, 0 = side street
	var roads: Array = [[Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0), MapBuilder.ROAD_W, 1]]
	for sr in MapBuilder.SIDE_ROADS:
		if sr[2] == "asphalt":
			roads.append([sr[0][0], sr[0][1], float(sr[1]), 0])
	roads.append([Vector2(176, 4), Vector2(176, 37), 8.0, 0])   # plaza side street
	var n_real := roads.size()
	# the two places where the loop road crosses the main street (the loop runs straight north-south there)
	roads.append([Vector2(209.8, -24), Vector2(209.8, 24), MapBuilder.ROAD_W, 2])
	roads.append([Vector2(-129.8, -24), Vector2(-129.8, 24), MapBuilder.ROAD_W, 2])
	var loop := PackedVector2Array()
	for i in 161:
		loop.append(MapBuilder.loop_point(float(i % 160) / 160.0 * TAU))
	var zebras := 0
	for ri in roads.size():
		var r: Array = roads[ri]
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var w: float = r[2]
		var kind: int = r[3]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		# every place another road cuts this one: Vector3(metres along, room the other road takes, 1 if it is the main street)
		var cuts: Array = []
		for oi in n_real:
			if oi == ri:
				continue
			var o: Array = roads[oi]
			var hit := _road_cut(a, dir, length, o[0], o[1], 6.0)
			if hit.x != INF:
				cuts.append(Vector3(hit.x, float(o[2]) * 0.5 / hit.y + w * 0.5 * sqrt(maxf(0.0, 1.0 - hit.y * hit.y)) / hit.y, 1.0 if int(o[3]) == 1 else 0.0))
		if kind != 2:
			for li in 160:
				var hit2 := _road_cut(a, dir, length, loop[li], loop[li + 1], 0.01)
				if hit2.x != INF:
					cuts.append(Vector3(hit2.x, MapBuilder.ROAD_W * 0.5 / hit2.y + w * 0.5 * sqrt(maxf(0.0, 1.0 - hit2.y * hit2.y)) / hit2.y, 0.0))
		cuts.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
		var done: Array = []
		var last_zebra := -INF
		for cut in cuts:
			var s: float = cut.x
			var dup := false
			for prev in done:
				if absf(float(prev) - s) < 3.0:
					dup = true
			if dup:
				continue
			done.append(s)
			var at := a + dir * s
			# in the old town the sidewalk slab already runs across the side streets: paint the crossing on top of it
			var raised: bool = kind != 1 and cut.z > 0.5 and at.x > 94.0 and at.x < 256.0
			var off: float = 8.5 if raised else cut.y + 2.7
			for sgn: float in [-1.0, 1.0]:
				var sz: float = s + sgn * off
				if sz < 1.6 or sz > length - 1.6:
					continue
				# the main street gets one crossing at a small side street and two at a wide crossroads, not a ladder of them
				if kind == 1 and sz - last_zebra < 14.0:
					continue
				last_zebra = sz
				var zc := a + dir * sz
				if not raised and RoadLook.enabled() and RoadLook.signal_near(zc):
					continue   # traffic light junction: RoadLook paints its stop lines and zebras where the cars stop
				var stripes := int(floor(w * 0.5 - 0.5))
				for k in range(-stripes, stripes + 1):
					_paint(st, zc + Vector2(-dir.y, dir.x) * float(k), dir, 1.5, 0.25, 0.137 if raised else 0.105)
				zebras += 1
				# stop line for the lane that drives up to the junction (never on the main street: it has right of way)
				var ss: float = sz + sgn * 2.7
				if kind == 1 or ss < 0.4 or ss > length - 0.4:
					continue
				var toward := dir * -sgn
				var right := Vector2(-toward.y, toward.x)
				_paint(st, a + dir * ss + right * (w * 0.25 - 0.03), right, w * 0.25 - 0.2, 0.22, 0.105)
	var mi := MeshInstance3D.new()
	mi.name = "RoadMarks"
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#eef1f6"), 0.0, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	print("[map] road markings: %d zebra crossings" % zebras)


# ======================================================================== road wear
## Small signs of age on the asphalt: hairline cracks, repair patches with a tar seam and little
## frozen potholes. Seeded, so every player sees the same ones. Flat paint only: nothing bumps a car.
static func _road_wear(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 60606
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paths: Array = [[PackedVector2Array([Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0)]), MapBuilder.ROAD_W]]
	for sr in MapBuilder.SIDE_ROADS:
		if sr[2] == "asphalt":
			paths.append([PackedVector2Array([sr[0][0], sr[0][1]]), float(sr[1])])
	var loop := PackedVector2Array()
	for i in 161:
		loop.append(MapBuilder.loop_point(float(i % 160) / 160.0 * TAU))
	paths.append([loop, MapBuilder.ROAD_W])
	var crack := Color("#3f444d")
	var tar := Color("#363b44")
	var count := 0
	for p in paths:
		var pts: PackedVector2Array = p[0]
		var half: float = float(p[1]) * 0.5
		var next := rng.randf_range(5.0, 18.0)
		var walked := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var seg := a.distance_to(pts[i + 1])
			var dir := (pts[i + 1] - a) / seg
			var side := Vector2(-dir.y, dir.x)
			while next < walked + seg:
				var at := a + dir * (next - walked)
				next += rng.randf_range(14.0, 32.0)
				var lane := 1.0 if rng.randf() < 0.5 else -1.0
				var roll := rng.randf()
				count += 1
				if roll < 0.46:
					# hairline crack wandering along the lane (kept off the yellow centre line)
					var c := at + side * lane * rng.randf_range(1.7, half - 0.8)
					var head := dir.rotated(rng.randf_range(-0.5, 0.5))
					for _k in rng.randi_range(4, 7):
						var step := rng.randf_range(0.45, 1.0)
						var nxt := c + head * step
						_decal(st, (c + nxt) * 0.5, head, step * 0.5 + 0.02, rng.randf_range(0.025, 0.045), 0.094, crack)
						c = nxt
						head = dir.rotated(rng.randf_range(-0.75, 0.75))
				elif roll < 0.76:
					# repair patch: a slightly different grey with a dark tar seam around it
					var hl := rng.randf_range(0.7, 1.5)
					var hw := rng.randf_range(0.5, 0.8)
					var c2 := at + side * lane * rng.randf_range(1.5 + hw, maxf(1.6 + hw, half - 0.5 - hw))
					var al := dir.rotated(rng.randf_range(-0.1, 0.1))
					var sd := Vector2(-al.y, al.x)
					var shade := Color("#4f5560") if rng.randf() < 0.6 else Color("#6a717d")
					_decal(st, c2, al, hl, hw, 0.094, shade)
					_decal(st, c2 + sd * hw, al, hl + 0.04, 0.04, 0.097, tar)
					_decal(st, c2 - sd * hw, al, hl + 0.04, 0.04, 0.097, tar)
					_decal(st, c2 + al * hl, sd, hw, 0.04, 0.097, tar)
					_decal(st, c2 - al * hl, sd, hw, 0.04, 0.097, tar)
				else:
					# small pothole with a skin of ice in it
					var c3 := at + side * lane * rng.randf_range(1.9, half - 1.0)
					var rad := rng.randf_range(0.3, 0.52)
					var ring := PackedVector2Array()
					var turn := rng.randf() * TAU
					for k in 9:
						var ang := turn + TAU * float(k) / 9.0
						ring.append(Vector2(cos(ang) * 1.25, sin(ang)).rotated(dir.angle()) * rad * rng.randf_range(0.75, 1.1))
					_blob(st, c3, ring, 1.0, 0.096, Color("#3a3f47"))
					_blob(st, c3, ring, 0.6, 0.099, Color("#a9b9cc"))
			walked += seg
	var mi := MeshInstance3D.new()
	mi.name = "RoadWear"
	mi.mesh = st.commit()
	mi.material_override = Props.vc_mat(0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	root.add_child(mi)
	print("[map] road wear: %d cracks, patches and potholes" % count)


## One flat coloured rectangle on the road, centred on `c`, its long side along `along`.
static func _decal(st: SurfaceTool, c: Vector2, along: Vector2, half_len: float, half_wid: float, y_off: float, col: Color) -> void:
	var side := Vector2(-along.y, along.x)
	var v: Array = []
	for q in [c - along * half_len - side * half_wid, c - along * half_len + side * half_wid, c + along * half_len + side * half_wid, c + along * half_len - side * half_wid]:
		v.append(Vector3(q.x, MapBuilder.height(q.x, q.y) + y_off, q.y))
	st.set_normal(Vector3.UP)
	st.set_color(col.srgb_to_linear())   # the shared material reads vertex colours as they are, so store them linear
	for i in [1, 0, 2, 0, 3, 2]:
		st.add_vertex(v[i])


## One flat coloured many-cornered shape on the road: `ring` holds the corners around `c`, shrunk by `shrink`.
static func _blob(st: SurfaceTool, c: Vector2, ring: PackedVector2Array, shrink: float, y_off: float, col: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(col.srgb_to_linear())   # the shared material reads vertex colours as they are, so store them linear
	var mid := Vector3(c.x, MapBuilder.height(c.x, c.y) + y_off, c.y)
	for k in ring.size():
		var p := c + ring[k] * shrink
		var q := c + ring[(k + 1) % ring.size()] * shrink
		st.add_vertex(mid)
		st.add_vertex(Vector3(p.x, MapBuilder.height(p.x, p.y) + y_off, p.y))
		st.add_vertex(Vector3(q.x, MapBuilder.height(q.x, q.y) + y_off, q.y))


## Where does the road (a, dir, length) meet the road c -> e? Returns Vector2(metres along the first road,
## how square the two roads are to each other: 1 = a right angle), or Vector2(INF, 0) when they do not meet.
static func _road_cut(a: Vector2, dir: Vector2, length: float, c: Vector2, e: Vector2, slack: float) -> Vector2:
	var l2 := c.distance_to(e)
	var d2 := (e - c) / l2
	var cr := dir.x * d2.y - dir.y * d2.x
	if absf(cr) < 0.3:
		return Vector2(INF, 0)
	var ac := c - a
	var t := (ac.x * d2.y - ac.y * d2.x) / cr
	var u := (ac.x * dir.y - ac.y * dir.x) / cr
	if t < -slack or t > length + slack or u < -slack or u > l2 + slack:
		return Vector2(INF, 0)
	return Vector2(t, absf(cr))


## One flat painted rectangle on the road, centred on `c`, its long side along `along`.
static func _paint(st: SurfaceTool, c: Vector2, along: Vector2, half_len: float, half_wid: float, y_off: float) -> void:
	var side := Vector2(-along.y, along.x)
	var v: Array = []
	for q in [c - along * half_len - side * half_wid, c - along * half_len + side * half_wid, c + along * half_len + side * half_wid, c + along * half_len - side * half_wid]:
		v.append(Vector3(q.x, MapBuilder.height(q.x, q.y) + y_off, q.y))
	st.set_normal(Vector3.UP)
	for i in [1, 0, 2, 0, 3, 2]:
		st.add_vertex(v[i])


# ======================================================================== nature
static func _forest(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var groups: Dictionary = {}
	for t in TREES:
		groups[t[0]] = []
	var col := StaticBody3D.new()
	col.name = "ForestColliders"
	col.collision_layer = 1
	root.add_child(col)
	var dens := FastNoiseLite.new()
	dens.seed = 77
	dens.frequency = 0.012
	var placed := 0
	var tries := 0
	while placed < 8500 and tries < 140000:
		tries += 1
		var x := rng.randf_range(-440, 440)
		var z := rng.randf_range(-440, 440)
		var fd := MapBuilder.flat_dist(x, z)
		if fd < 9.0:
			continue
		# groves: noise decides density; near roads keep it sparse
		var g := dens.get_noise_2d(x, z) * 0.5 + 0.5
		if rng.randf() > g * g * 2.6 + 0.08:
			continue
		if fd < 20.0 and rng.randf() < 0.45:
			continue
		if MapDense.blocked(x, z, 1.8):
			continue
		var tr: Array = TREES[rng.randi() % TREES.size()]
		var txf := _xf(x, z, rng.randf() * TAU, rng.randf_range(tr[1], tr[2]), -0.05)
		txf.basis = txf.basis * Basis.from_scale(Vector3(tr[3], 1.0, tr[3]))
		if MapDense.on_car_lot(x, z, 2.0):
			placed += 1   # counted but not planted: the car lot stays empty and the rest of the forest does not move
			continue
		groups[tr[0]].append(txf)
		if absf(x) < 340 and absf(z) < 340 and fd < 120.0:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.45
			cyl.height = 5.0
			cs.shape = cyl
			cs.position = Vector3(x, MapBuilder.height(x, z) + 2.5, z)
			col.add_child(cs)
		placed += 1
	for k in groups:
		scatter(root, k, groups[k], 1.0, true, 640.0)


static func _clutter(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var kinds := {
		CF + "Bush_1_C_Color1.glb": [0.9, 1.4], CF + "Bush_3_B_Color1.glb": [0.9, 1.3], CF + "Bush_4_C_Color1.glb": [0.8, 1.2],
		CF + "Rock_3_E_Color1.glb": [1.2, 2.2], CF + "Rock_1_E_Color1.glb": [1.0, 1.8], CF + "Tree_Bare_1_A_Color1.glb": [0.8, 1.2],
		K + "holiday-kit/snow-pile.glb": [2.5, 4.0], CF + "Tree_4_A_Color1.glb": [0.45, 0.75], CF + "Bush_1_B_Color1.glb": [1.2, 1.8],
	}
	var groups: Dictionary = {}
	for k in kinds:
		groups[k] = []
	var keys := kinds.keys()
	for i in 6000:
		var x := rng.randf_range(-430, 430)
		var z := rng.randf_range(-430, 430)
		var fd := MapBuilder.flat_dist(x, z)
		if fd < 7.0 or MapDense.blocked(x, z, 1.0):
			continue
		var k: String = keys[rng.randi() % keys.size()]
		var r: Array = kinds[k]
		var cxf := _xf(x, z, rng.randf() * TAU, rng.randf_range(r[0], r[1]), -0.05)
		if not MapDense.on_car_lot(x, z, 1.0):
			groups[k].append(cxf)
	for k in groups:
		scatter(root, k, groups[k], 1.0, false, 260.0)


# ======================================================================== neighborhood (Maple Lane)
static func _house(root: Node3D, rng: RandomNumberGenerator, pos: Vector3, yaw: float, lights: bool) -> void:
	var types := ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u"]
	var t: String = types[rng.randi() % types.size()]
	var h: Node3D = null
	if rng.randf() < 0.35:
		# rounded storybook cottage (Tiny Treats, CC0) mixed in with the suburban houses
		h = Props.load_static(TT + "house.glb", rng.randf_range(1.05, 1.2), 1.0)
	if h == null:
		h = Props.kenney("city-kit-suburban", "building-type-" + t, MapBuilder.TOWN_SCALE, 1.0, HOUSE_TINTS[rng.randi() % HOUSE_TINTS.size()])
	if h == null:
		return
	root.add_child(h)
	h.position = Vector3(pos.x, MapBuilder.height(pos.x, pos.z), pos.z)
	h.rotation.y = yaw
	MapBuilder._box_collider_for(h, root)
	Props.set_vis_range(h, 340.0)
	var aabb := MapBuilder._world_aabb(h)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	if lights:
		var half := (absf(right.x) * aabb.size.x + absf(right.z) * aabb.size.z) * 0.45
		var depth := (absf(fwd.x) * aabb.size.x + absf(fwd.z) * aabb.size.z) * 0.5
		var front := aabb.get_center() + fwd * (depth + 0.15)
		var y := aabb.position.y + aabb.size.y * 0.52
		MapBuilder.string_lights(root, [[Vector3(front.x, y, front.z) - right * half, Vector3(front.x, y, front.z) + right * half]], 0.3, 0.6)
	# yard decoration in front
	var yard := h.position + fwd * 8.5 + right * rng.randf_range(-3.0, 3.0)
	var decos := ["snowman_cartoon", "snowman_cartoon", "gift_pile", "tree-decorated", "reindeer", "candy-cane-red", "sled"]
	var dk: String = decos[rng.randi() % decos.size()]
	var dm: Node3D = null
	if dk.contains("_"):
		dm = Props.load_model(PROPS + dk + ".glb", 1.25 if dk == "snowman_cartoon" else 1.4, 0.3)
	else:
		dm = Props.kenney("holiday-kit", dk, 2.0 if dk != "tree-decorated" else 2.2, 1.0)
	if dm:
		root.add_child(dm)
		dm.position = Vector3(yard.x, MapBuilder.height(yard.x, yard.z), yard.z)
		dm.rotation.y = yaw + rng.randf_range(-0.6, 0.6)
		Props.set_vis_range(dm, 170.0)
	# a parked car in the driveway for about half the houses
	if rng.randf() < 0.55:
		var cars := ["car_sedan", "car_hatchback", "car_stationwagon", "car_sedan", "car_hatchback"]
		var car := Props.load_model("res://assets/models/cartoon/kaykit-city-builder-bits/%s.glb" % cars[rng.randi() % cars.size()], 4.0, 0.3)
		if car:
			root.add_child(car)
			Props.set_vis_range(car, 230.0)
			var cp := h.position + fwd * 9.0 - right * 6.5
			var cy := MapBuilder.height(cp.x, cp.z)
			car.position = Vector3(cp.x, cy + MapBuilder.SCENERY_CAR_LIFT, cp.z)   # tyres on the snow, not in it
			car.rotation.y = yaw + PI * 0.5
			Props.collider_box(Vector3(2.3, 1.8, 4.2), Transform3D(Basis(Vector3.UP, car.rotation.y), Vector3(cp.x, cy + 1.0, cp.z)), root)
	# mailbox at the curb
	var mb := Props.load_model(PROPS + "mailbox_cartoon.glb", 1.0, 0.4)
	if mb == null:
		mb = Props.load_model(PROPS + "mailbox.glb", 1.1, 1.0)
	if mb:
		root.add_child(mb)
		Props.set_vis_range(mb, 110.0)
		var mp := h.position + fwd * 11.0 + right * 3.5
		mb.position = Vector3(mp.x, MapBuilder.height(mp.x, mp.z), mp.z)
		mb.rotation.y = yaw


static func _neighborhood(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2512
	var n := Node3D.new()
	n.name = "MapleLane"
	root.add_child(n)
	# houses along Maple Lane (z = -66), both sides
	var x := -52.0
	while x <= 84.0:
		if absf(x) > 9.0:
			_house(n, rng, Vector3(x, 0, -66.0 - 17.0), 0.0, rng.randf() < 0.7)
			_house(n, rng, Vector3(x, 0, -66.0 + 17.0), PI, rng.randf() < 0.7)
		x += 23.0
	# houses along Holly Street (x = 0) between main street and Maple Lane
	for z in [-30.0]:
		_house(n, rng, Vector3(17.0, 0, z), -PI * 0.5, true)
		_house(n, rng, Vector3(-17.0, 0, z), PI * 0.5, true)
	MapBuilder._sign(n, Vector3(6, 0, -58), "Maple Lane", 0.0, 1.0)
	MapBuilder._sign(n, Vector3(6, 0, -8), "Holly Street", PI * 0.5, 1.0)


# ======================================================================== Newer City
static func _new_city(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3030
	var c := Node3D.new()
	c.name = "NewerCity"
	root.add_child(c)
	var tall := ["building-skyscraper-a", "building-skyscraper-b", "building-skyscraper-c", "building-skyscraper-d", "building-skyscraper-e", "building-a", "building-d", "building-h", "building-i", "building-m", "building-n"]
	var tints := [Color("#e3eef8"), Color("#f4e6d8"), Color("#e8f0e2"), Color("#efe2ef"), Color.WHITE]
	for side in [-1, 1]:
		var x := 266.0
		while x <= 322.0:
			var mdl: String = tall[rng.randi() % tall.size()]
			var tint: Color = tints[rng.randi() % tints.size()]
			if absf(x - 295.0) < 8.5:   # East Avenue crosses here: no building in the road (town traffic)
				x += 11.5
				continue
			var b := Props.kenney("city-kit-commercial", mdl, MapBuilder.TOWN_SCALE, 1.0, tint)
			if b:
				c.add_child(b)
				b.position = Vector3(x, MapBuilder.height(x, side * 20.0), side * 20.0)
				b.rotation.y = 0.0 if side < 0 else PI
				MapBuilder._box_collider_for(b, c)
			x += 11.5
	# a back row of tall towers for a skyline
	for i in 6:
		var bx := 270.0 + i * 11.0
		if absf(bx - 295.0) < 10.3:
			continue   # East Avenue runs here: no tower in the road (town traffic)
		for side in [-1, 1]:
			var b2 := Props.kenney("city-kit-commercial", ["building-skyscraper-b", "building-skyscraper-d", "building-skyscraper-c"][(i + side + 3) % 3], MapBuilder.TOWN_SCALE * 1.15, 1.0, tints[(i + 1) % tints.size()])
			if b2:
				c.add_child(b2)
				b2.position = Vector3(bx, MapBuilder.height(bx, side * 36.0), side * 36.0)
				b2.rotation.y = 0.0 if side < 0 else PI
				MapBuilder._box_collider_for(b2, c)
	MapBuilder._sign(c, Vector3(262, 0, -9), "Welcome to\nNEWER CITY", PI * 0.5, 1.4, 3.0)
	# city Christmas lights across the avenue
	var segs: Array = []
	var x2 := 264.0
	var flip := 1.0
	while x2 < 326.0:
		segs.append([Vector3(x2, 7.0, -11.0 * flip), Vector3(x2 + 8.0, 7.0, 11.0 * flip)])
		x2 += 8.0
		flip = -flip
	MapBuilder.string_lights(c, segs, 1.2)
	# frozen fountain roundabout at the end of the avenue
	var basin := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.0
	cm.bottom_radius = 6.4
	cm.height = 0.8
	basin.mesh = cm
	basin.material_override = Toon.mat(Color("#cfd6df"), 0.6)
	basin.position = Vector3(336, MapBuilder.height(336, 0) + 0.4, 0)
	c.add_child(basin)
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 3.5)
	if tree:
		c.add_child(tree)
		tree.position = basin.position + Vector3(0, 0.4, 0)
	Props.collider_box(Vector3(12, 2, 12), Transform3D(Basis(), basin.position), c)


# ======================================================================== farms
static func _barn(root: Node3D, pos: Vector3, yaw: float, wall: Color, roof: Color, size: Vector3) -> void:
	var b := Node3D.new()
	root.add_child(b)
	b.position = Vector3(pos.x, MapBuilder.height(pos.x, pos.z), pos.z)
	b.rotation.y = yaw
	Props.box(size, wall, Vector3(0, size.y * 0.5, 0), b)
	Props.prism(Vector3(size.x + 1.0, size.y * 0.65, size.z + 0.6), roof, Vector3(0, size.y + size.y * 0.325, 0), b, 0.9)
	Props.box(Vector3(size.x * 0.45, size.y * 0.7, 0.3), Color("#f4efe6"), Vector3(0, size.y * 0.35, size.z * 0.5 + 0.1), b, 0.3)
	Props.collider_box(size, Transform3D(Basis(Vector3.UP, yaw), b.position + Vector3(0, size.y * 0.5, 0)), root)


static func _silo(root: Node3D, pos: Vector3, h: float, col: Color) -> void:
	var s := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.6
	cm.bottom_radius = 2.6
	cm.height = h
	s.mesh = cm
	s.material_override = Toon.mat(col, 0.4)
	var y := MapBuilder.height(pos.x, pos.z)
	s.position = Vector3(pos.x, y + h * 0.5, pos.z)
	root.add_child(s)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.7
	sm.height = 2.7
	sm.is_hemisphere = true
	dome.mesh = sm
	dome.material_override = Toon.mat(Color("#8c96a3"), 1.0)
	dome.position = Vector3(pos.x, y + h, pos.z)
	root.add_child(dome)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.6
	cyl.height = h
	cs.shape = cyl
	sb.add_child(cs)
	root.add_child(sb)
	sb.position = s.position


## Snowy crop-row field: raised brown rows peeking out of the snow (one mesh).
static func _field(root: Node3D, rect: Rect2, rows_along_x: bool, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int((rect.size.y if rows_along_x else rect.size.x) / 2.2)
	for i in n:
		var bm := BoxMesh.new()
		var t := (float(i) + 0.5) / float(n)
		var c: Vector3
		if rows_along_x:
			bm.size = Vector3(rect.size.x, 0.35, 0.9)
			c = Vector3(rect.position.x + rect.size.x * 0.5, 0.12, rect.position.y + rect.size.y * t)
		else:
			bm.size = Vector3(0.9, 0.35, rect.size.y)
			c = Vector3(rect.position.x + rect.size.x * t, 0.12, rect.position.y + rect.size.y * 0.5)
		c.y += MapBuilder.height(c.x, c.z)
		st.append_from(bm, 0, Transform3D(Basis(), c))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(col, 0.55)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _farms(root: Node3D) -> void:
	var f := Node3D.new()
	f.name = "Farms"
	root.add_child(f)
	# Snowberry Farm (inside the loop, west of the pond)
	_barn(f, Vector3(-68, 0, 36), PI * 0.5, Color("#c46a3a"), Color("#6b3d2a"), Vector3(10, 6, 12))
	_silo(f, Vector3(-74, 0, 50), 11.0, Color("#d9d4c8"))
	_field(f, Rect2(-58, 48, 32, 32), true, Color("#7a5a44"))
	MapBuilder._fence_rect(f, Rect2(-60, 46, 36, 36), "snowberry")
	MapBuilder._sign(f, Vector3(-50, 0, 28), "Snowberry Farm", 0.0, 1.2)
	var hay: Array = []
	for i in 10:
		hay.append(_xf(-80.0 + (i % 5) * 2.0, 26.0 + (i / 5) * 2.0, 0.0, 1.2))
	scatter(f, "res://assets/models/props/hay_bale.glb", hay, 1.0, true)
	# fields north and south of your ranch (neighbors' land, future purchasable plots)
	_field(f, Rect2(-262, -122, 40, 46), false, Color("#6f5644"))
	_field(f, Rect2(-212, -122, 40, 46), true, Color("#7d6450"))
	_field(f, Rect2(-262, 74, 40, 46), true, Color("#6f5644"))
	_barn(f, Vector3(-200, 0, 100), 0.0, Color("#6b8fb3"), Color("#3e4f63"), Vector3(9, 5.5, 11))
	_silo(f, Vector3(-186, 0, 92), 9.0, Color("#c9cfd8"))
	MapBuilder._sign(f, Vector3(-196, 0, 84), "Pinecrest Acres\n(for sale soon)", 0.0, 1.0)
	# orchard rows of leafy trees (bare-ish under snow)
	var orchard: Array = []
	for ix in 6:
		for iz in 4:
			orchard.append(_xf(-252.0 + ix * 7.0, 80.0 + iz * 9.0, ix * 0.7, 4.2))
	for i in orchard.size():
		var o: Transform3D = orchard[i]
		orchard[i] = Transform3D(o.basis.orthonormalized().scaled(Vector3.ONE * 1.05), o.origin)
	scatter(f, CF + "Tree_Bare_1_C_Color1.glb", orchard, 1.0, true)


static func _horse_auction(root: Node3D) -> void:
	var a := Node3D.new()
	a.name = "HorseAuction"
	root.add_child(a)
	MapBuilder._fence_rect(a, Rect2(126, -150, 44, 28), "auction")
	_barn(a, Vector3(184, 0, -138), -PI * 0.5, Color("#9b4d3b"), Color("#4b2a22"), Vector3(10, 6, 14))
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(a, Vector3(148, 0, -118), "Willow Creek Horse Auction", 0.0, 1.2)
	for i in 3:
		Props.box(Vector3(12, 0.5, 2.0), Color("#8b6a4e"), Vector3(148, 0.25 + i * 0.6, -114 + i * 1.6), a, 0.8)


static func _grandstand(root: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Grandstand"
	root.add_child(g)
	var p := MapBuilder.loop_point(PI * 0.5)
	var base := Vector3(p.x - 20, MapBuilder.height(p.x - 20, p.y + 16), p.y + 16)
	for i in 4:
		Props.box(Vector3(26, 0.5, 2.2), Color("#c0392b") if i % 2 == 0 else Color("#ecf0f1"), base + Vector3(0, 0.3 + i * 0.7, i * 2.0), g, 0.7)
	Props.collider_box(Vector3(26, 3.0, 9.0), Transform3D(Basis(), base + Vector3(0, 1.5, 3.0)), g)
	MapBuilder._sign(g, base + Vector3(0, 0, -2), "Snowy Sprint Grandstand", PI, 1.2, 4.0)


# ======================================================================== roadside
static func _roadside(root: Node3D) -> void:
	var r := Node3D.new()
	r.name = "Roadside"
	root.add_child(r)
	var poles: Array = []
	var lamps: Array = []
	# power poles along the outside of the loop
	var steps := 44
	for i in steps:
		var t := float(i) / float(steps) * TAU
		var p := MapBuilder.loop_point(t)
		var dir := (p - MapBuilder.LOOP_C).normalized()
		var pp := p + dir * 10.0
		if MapBuilder.flat_dist(pp.x, pp.y) > 30.0:
			continue
		poles.append(_xf(pp.x, pp.y, atan2(dir.x, dir.y), MapBuilder.TOWN_SCALE * 0.9))
	scatter(r, K + "city-kit-roads/electricity-pole.glb", poles, 1.0, true, 400.0)
	# street lamps along the main street extension, Maple Lane and inside the loop
	var x := -160.0
	while x <= 330.0:
		if x < 95.0 or x > 255.0:
			lamps.append(Vector3(x, 0, 7.5))
		x += 38.0
	var mx := -50.0
	while mx <= 90.0:
		lamps.append(Vector3(mx, 0, -60.0))
		mx += 30.0
	for i in 18:
		var p2 := MapBuilder.loop_point(float(i) / 18.0 * TAU + 0.12)
		var dir2 := (p2 - MapBuilder.LOOP_C).normalized()
		var lp := p2 - dir2 * 8.0
		lamps.append(Vector3(lp.x, 0, lp.y))
	# the same curly cartoon lamp post as in town (was a grey box + ball greybox), one MultiMesh per part
	var lamp_xf: Array = []
	for l in lamps:
		var v: Vector3 = l
		v.y = MapBuilder.height(v.x, v.z)
		lamp_xf.append(Transform3D(Basis(Vector3.UP, PI if v.z > 0.0 else 0.0), v))
	scatter(r, PROPS + "lamp_post_cartoon.glb", lamp_xf, 0.4, true, 320.0)
	# road signs at junctions
	MapBuilder._sign(r, Vector3(-125, 0, 9.5), "<-  Old Town\nBig Head Ranch  ->", PI, 1.0, 2.4)
	MapBuilder._sign(r, Vector3(252, 0, 9.5), "<-  Newer City", PI, 1.0, 2.4)
	MapBuilder._sign(r, Vector3(150, 0, -104), "Horse Auction  ^", 0.0, 1.0, 2.4)
	# candy canes along the Old Town sidewalks
	var canes: Array = []
	var cx := 104.0
	while cx < 250.0:
		# not in the plaza side street (x 172..180) and not in the loop road (x 205..215)
		var sx := cx
		if absf(sx - 176.0) < 5.5:
			sx = 181.5
		elif absf(sx - 210.0) < 6.5:
			sx = 202.5
		canes.append(_xf(sx, 10.6, 0.0, 2.2))
		canes.append(_xf(cx + 9.0, -10.6, PI, 2.2))
		cx += 18.0
	scatter(r, K + "holiday-kit/candy-cane-red.glb", canes, 0.3, true, 250.0)
	# benches
	var benches: Array = []
	for bx in [130.0, 168.5, 217.5]:   # south side, clear of the plaza side street and the loop road
		benches.append(_xf(bx, 10.2, PI, 2.2))
	for bx in [136.0, 178.0, 220.0]:
		benches.append(_xf(bx, -10.2, 0.0, 2.2))
	scatter(r, PROPS + "bench_cartoon.glb", _rescale(benches, 1.25 / 2.2), 0.4, true, 250.0)


# ======================================================================== more places
static func _candy_cane_court(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := Node3D.new()
	n.name = "CandyCaneCourt"
	root.add_child(n)
	var z := 24.0
	while z <= 96.0:
		_house(n, rng, Vector3(75.0 - 15.0, 0, z), PI * 0.5, rng.randf() < 0.8)
		_house(n, rng, Vector3(75.0 + 15.0, 0, z), -PI * 0.5, rng.randf() < 0.8)
		z += 24.0
	MapBuilder._sign(n, Vector3(81, 0, 9), "Candy Cane Court", PI * 0.5, 1.0)


static func _farmsteads(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var walls := [Color("#b5403a"), Color("#6b8fb3"), Color("#c46a3a"), Color("#8a9a5b"), Color("#9b4d3b")]
	for i in FARMSTEADS.size():
		var p: Vector3 = FARMSTEADS[i]
		var yaw := atan2(-p.x, -p.z)
		var f := Node3D.new()
		f.name = "Farmstead%d" % i
		root.add_child(f)
		_barn(f, p, yaw, walls[i % walls.size()], Color("#4b3a33"), Vector3(9, 6, 12))
		_silo(f, p + Vector3(cos(yaw) * 9.0, 0, -sin(yaw) * 9.0), rng.randf_range(8.0, 12.0), Color("#d9d4c8"))
		var hp := p + Vector3(-cos(yaw) * 16.0, 0, sin(yaw) * 16.0)
		_house(f, rng, hp, yaw, true)
		var fld := Rect2(p.x + sin(yaw) * 14.0 - 14.0, p.z + cos(yaw) * 14.0 - 12.0, 28, 24)
		_field(f, fld, i % 2 == 0, Color("#6f5644"))
		var hay: Array = []
		for k in 6:
			hay.append(_xf(p.x - sin(yaw) * 10.0 + k * 1.6, p.z - cos(yaw) * 10.0, yaw, 1.2))
		scatter(f, "res://assets/models/props/hay_bale.glb", hay, 1.0, true, 300.0)
		if i == 4 and CityExt.ON:
			f.queue_free()   # would stand on New Evergreen's Riverside Row (built first so the others stay the same)


static func _pond_park(root: Node3D) -> void:
	var pk := Node3D.new()
	pk.name = "PondPark"
	root.add_child(pk)
	var c := MapBuilder.POND_C
	var benches: Array = []
	var lamps_bulbs: Array = []
	for i in 10:
		var a := float(i) / 10.0 * TAU
		var p := c + Vector2(cos(a), sin(a)) * (MapBuilder.POND_R + 4.5)
		benches.append(_xf(p.x, p.y, atan2(c.x - p.x, c.y - p.y), 2.2))
		var lp := c + Vector2(cos(a + 0.3), sin(a + 0.3)) * (MapBuilder.POND_R + 6.5)
		lamps_bulbs.append([lp.x, lp.y])
	scatter(pk, PROPS + "bench_cartoon.glb", _rescale(benches, 1.25 / 2.2), 0.4, true, 250.0)
	var segs: Array = []
	for i in lamps_bulbs.size():
		var a2: Array = lamps_bulbs[i]
		var b2: Array = lamps_bulbs[(i + 1) % lamps_bulbs.size()]
		segs.append([Vector3(a2[0], MapBuilder.height(a2[0], a2[1]) + 3.2, a2[1]), Vector3(b2[0], MapBuilder.height(b2[0], b2[1]) + 3.2, b2[1])])
		Props.box(Vector3(0.14, 3.3, 0.14), Color("#7a5236"), Vector3(a2[0], MapBuilder.height(a2[0], a2[1]) + 1.65, a2[1]), pk, 0.6)
	MapBuilder.string_lights(pk, segs, 0.6, 0.8, true)
	# warming hut + campfire
	var hut := Vector3(c.x - 38, 0, c.y + 4)
	_barn(pk, hut, PI * 0.5, Color("#a86b3c"), Color("#5b3a22"), Vector3(6, 3.5, 6))
	var fire := Props.kenney("nature-kit", "campfire_logs", 3.0, 0.2)
	if fire:
		pk.add_child(fire)
		fire.position = Vector3(c.x - 30, MapBuilder.height(c.x - 30, c.y + 4), c.y + 4)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.6, 0.3)
		fl.light_energy = 2.0
		fl.omni_range = 9.0
		fl.position = Vector3(0, 0.8, 0)
		fl.add_to_group("always_light")
		fire.add_child(fl)
	MapBuilder._sign(pk, Vector3(c.x - 30, 0, c.y - 6), "Frosty Pond\nSkating & Drifting", 0.0, 1.0)


static func _chapel(root: Node3D) -> void:
	var ch := Node3D.new()
	ch.name = "Chapel"
	root.add_child(ch)
	var p := Vector3(-95, 0, -30)
	var y := MapBuilder.height(p.x, p.z)
	Props.box(Vector3(8, 6, 13), Color("#f1ece2"), Vector3(p.x, y + 3, p.z), ch)
	Props.prism(Vector3(9, 4, 13.6), Color("#7a3b3b"), Vector3(p.x, y + 8, p.z), ch, 0.9)
	Props.box(Vector3(3, 9, 3), Color("#f1ece2"), Vector3(p.x, y + 4.5, p.z + 7.5), ch)
	Props.prism(Vector3(3.4, 3.5, 3.4), Color("#7a3b3b"), Vector3(p.x, y + 10.75, p.z + 7.5), ch, 0.9)
	Props.box(Vector3(1.6, 2.6, 0.2), Color("#6b4226"), Vector3(p.x, y + 1.3, p.z + 9.05), ch, 0.0)
	Props.collider_box(Vector3(8, 6, 16), Transform3D(Basis(), Vector3(p.x, y + 3, p.z + 1.5)), ch)
	MapBuilder.string_lights(ch, [[Vector3(p.x - 4.2, y + 5.8, p.z - 6.5), Vector3(p.x - 4.2, y + 5.8, p.z + 6.5)], [Vector3(p.x + 4.2, y + 5.8, p.z - 6.5), Vector3(p.x + 4.2, y + 5.8, p.z + 6.5)]], 0.3)
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 2.4)
	if tree:
		ch.add_child(tree)
		tree.position = Vector3(p.x + 7, y, p.z + 10)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		MapBuilder._sign(ch, Vector3(p.x + 6, 0, p.z + 12), "Old Town Chapel\nCarols at dusk", 0.0, 1.0)


## Hand-placed pine groves inside the loop so no area feels empty.
static func _groves(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var spots := [
		[Vector2(-112, 30), 16.0, 40], [Vector2(-108, -40), 12.0, 22], [Vector2(25, 108), 18.0, 45], [Vector2(-30, 100), 15.0, 30],
		[Vector2(125, 78), 18.0, 45], [Vector2(118, -86), 16.0, 38], [Vector2(190, -80), 14.0, 30], [Vector2(-40, -112), 14.0, 25],
		[Vector2(210, 82), 14.0, 25], [Vector2(-128, -8), 9.0, 12], [Vector2(-20, 20), 10.0, 14], [Vector2(-115, 70), 10.0, 14],
	]
	var groups: Dictionary = {}
	for t in TREES:
		groups[t[0]] = []
	var col := StaticBody3D.new()
	col.collision_layer = 1
	root.add_child(col)
	for s in spots:
		var c: Vector2 = s[0]
		var r: float = s[1]
		for i in int(s[2]) * 2:
			var a := rng.randf() * TAU
			var dd := sqrt(rng.randf()) * r
			var x := c.x + cos(a) * dd
			var z := c.y + sin(a) * dd
			if MapBuilder.flat_dist(x, z) < 5.0 or MapDense.blocked(x, z, 1.6):
				continue
			var tr: Array = TREES[rng.randi() % TREES.size()]
			var gxf := _xf(x, z, rng.randf() * TAU, rng.randf_range(tr[1], tr[2]) * 0.85, -0.05)
			gxf.basis = gxf.basis * Basis.from_scale(Vector3(tr[3], 1.0, tr[3]))
			if MapDense.on_car_lot(x, z, 2.0):
				continue
			groups[tr[0]].append(gxf)
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.45
			cyl.height = 5.0
			cs.shape = cyl
			cs.position = Vector3(x, MapBuilder.height(x, z) + 2.5, z)
			col.add_child(cs)
	for t in groups:
		scatter(root, t, groups[t], 1.0, true, 720.0)


## Rustic rail fences lining stretches of the loop road and the country road to the ranch.
static func _road_fences(root: Node3D) -> void:
	var post_x: Array = []
	var rail_x: Array = []
	var steps := 220
	for side in [1.0, -1.0]:
		for i in steps:
			var t0 := float(i) / float(steps) * TAU
			var t1 := float(i + 1) / float(steps) * TAU
			# leave gaps (driveways, junctions) using a simple pattern
			if (i / 9) % 3 == 2:
				continue
			var a := MapBuilder.loop_point(t0)
			var b := MapBuilder.loop_point(t1)
			var na: Vector2 = (a - MapBuilder.LOOP_C).normalized() * side
			var pa: Vector2 = a + na * 9.5
			var pb: Vector2 = b + (b - MapBuilder.LOOP_C).normalized() * side * 9.5
			if MapBuilder.flat_dist(pa.x, pa.y) > 14.0:
				continue
			var near_zone := false
			for r in MapBuilder.EXTRA_FLAT:
				if (r as Rect2).grow(4.0).has_point(pa):
					near_zone = true
			if near_zone or MapBuilder.TOWN.grow(6.0).has_point(pa) or MapBuilder.RANCH.grow(6.0).has_point(pa):
				continue
			var ya := MapBuilder.height(pa.x, pa.y)
			var yb := MapBuilder.height(pb.x, pb.y)
			post_x.append(Transform3D(Basis(), Vector3(pa.x, ya + 0.6, pa.y)))
			var mid: Vector2 = (pa + pb) * 0.5
			var len := pa.distance_to(pb)
			var ang := atan2(pb.x - pa.x, pb.y - pa.y)
			for ry in [0.45, 0.95]:
				rail_x.append(Transform3D(Basis(Vector3.UP, ang).scaled(Vector3(1, 1, len)), Vector3(mid.x, (ya + yb) * 0.5 + ry, mid.y)))
	var pm := BoxMesh.new()
	pm.size = Vector3(0.2, 1.2, 0.2)
	_mm_prim(root, pm, post_x, Toon.mat(Color("#8b5e3c"), 1.0))
	var rm := BoxMesh.new()
	rm.size = Vector3(0.09, 0.12, 1.0)
	_mm_prim(root, rm, rail_x, Toon.mat(Color("#9b6b43"), 1.0))


## Little Christmas market around the town tree: striped stalls with lights.
static func _xmas_market(root: Node3D) -> void:
	var m := Node3D.new()
	m.name = "ChristmasMarket"
	root.add_child(m)
	var c := MapBuilder.PLAZA + Vector3(0, 0, 8)
	var cols := [Color("#c0392b"), Color("#2e8b57"), Color("#f1c40f"), Color("#3d6fb6")]
	for i in 7:
		var a := PI * 0.05 + float(i) / 6.0 * PI * 0.9
		var p := c + Vector3(cos(a), 0, sin(a)) * 14.0
		var s := Node3D.new()
		m.add_child(s)
		s.position = Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)
		s.rotation.y = atan2(c.x - p.x, c.z - p.z)
		Props.box(Vector3(3.2, 1.0, 1.4), Color("#a0703f"), Vector3(0, 0.5, 0.3), s, 0.4)
		Props.box(Vector3(3.2, 2.4, 0.15), Color("#8b5e3c"), Vector3(0, 1.2, -0.45), s, 0.4)
		for k in 4:
			Props.box(Vector3(0.8, 0.12, 2.0), cols[i % cols.size()] if k % 2 == 0 else Color("#fbfbf8"), Vector3(-1.2 + k * 0.8, 2.6, 0.2), s, 0.8)
		Props.box(Vector3(0.12, 2.6, 0.12), Color("#6b4226"), Vector3(-1.5, 1.3, 1.1), s, 0.4)
		Props.box(Vector3(0.12, 2.6, 0.12), Color("#6b4226"), Vector3(1.5, 1.3, 1.1), s, 0.4)
		MapBuilder.string_lights(s, [[Vector3(-1.6, 2.5, 1.2), Vector3(1.6, 2.5, 1.2)]], 0.15, 0.4)
		var goods := Props.kenney("holiday-kit", ["present-a-cube", "gingerbread-man", "candy-cane-green", "sock-red-cane", "nutcracker", "present-b-round", "lantern"][i % 7], 1.2, 0.0)
		if goods:
			s.add_child(goods)
			goods.position = Vector3(0, 1.0, 0.4)
		Props.collider_box(Vector3(3.4, 2.6, 1.8), Transform3D(Basis(Vector3.UP, s.rotation.y), s.position + Vector3(0, 1.3, 0)), m)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		MapBuilder._sign(m, MapBuilder.PLAZA + Vector3(14, 0, -4), "Christmas Market", -PI * 0.5, 1.2)


static func _water_tower(root: Node3D) -> void:
	var w := Node3D.new()
	w.name = "WaterTower"
	root.add_child(w)
	var p := Vector3(101, 0, -79)
	var y := MapBuilder.height(p.x, p.z)
	for lx in [-2.2, 2.2]:
		for lz in [-2.2, 2.2]:
			Props.box(Vector3(0.35, 14, 0.35), Color("#7f8c8d"), Vector3(p.x + lx, y + 7, p.z + lz), w, 0.3)
	var tank := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.2
	cm.bottom_radius = 4.2
	cm.height = 5.0
	tank.mesh = cm
	tank.material_override = Toon.mat(Color("#d9e4ee"), 0.5)
	tank.position = Vector3(p.x, y + 16.5, p.z)
	w.add_child(tank)
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.2
	rm.bottom_radius = 4.6
	rm.height = 2.2
	roof.mesh = rm
	roof.material_override = Toon.mat(Color("#c0392b"), 1.0)
	roof.position = Vector3(p.x, y + 20.1, p.z)
	w.add_child(roof)
	var lbl := Label3D.new()
	lbl.text = "OLD TOWN"
	lbl.font_size = 96
	lbl.pixel_size = 0.02
	lbl.modulate = Color("#2b3a8c")
	lbl.outline_size = 0
	lbl.position = Vector3(p.x, y + 16.6, p.z + 4.25)
	w.add_child(lbl)
	Props.collider_box(Vector3(5, 14, 5), Transform3D(Basis(), Vector3(p.x, y + 7, p.z)), w)


static func _mm_prim(root: Node3D, mesh: Mesh, xforms: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	root.add_child(mmi)
