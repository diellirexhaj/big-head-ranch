class_name RoadLook
extends RefCounted
## The look of every road surface (shaders/road/road.gdshader): asphalt wear, cracks, patches, potholes,
## manhole covers, centre / edge / stop lines, zebras, turn arrows, dirt ruts and stones, sidewalk paving.
## Only the material changes: the road meshes and their collision stay exactly as MapBuilder builds them.
##
## Junctions: every road is registered first (add()), then finish() works out where other roads cross
## or join it and writes that into one small float texture (one row per road), so the shader can leave
## gaps in the edge lines at a junction mouth, stop the centre line inside a crossing, put a stop line
## in front of it, and hide the part of a smaller road that lies under a bigger one (no doubled-up
## strips that flicker from far away).

const SHADER_PATH := "res://shaders/road/road.gdshader"
const MAX_ROWS := 256
const MAX_CUTS := 64
const CELL := 16.0
## road_info.y flags (see the shader)
const F_CENTRE := 1
const F_EDGES := 2
const F_STOPS := 4
const F_ARROWS := 8
const F_ZEBRA_ROOM := 16
const F_MANHOLES := 32
const F_ZEBRA := 64
const KIND_ASPHALT := 0
const KIND_DIRT := 1
const KIND_WALK := 2

static var _roads: Array = []        # {pts, closed, hw, rank, cum, flags}
static var _grid: Dictionary = {}    # Vector2i -> Array of Vector2i(road, segment)
static var _img: Image
static var _tex: ImageTexture
static var _mats: Dictionary = {}
static var _shader: Shader


static func enabled() -> bool:
	# "-- --oldroads" shows the roads as they were (for before / after pictures)
	return Toon.shader() != null and ResourceLoader.exists(SHADER_PATH) and not OS.get_cmdline_user_args().has("--oldroads")


## Forget the roads of an earlier world (a new game builds the map again).
static func reset() -> void:
	_roads.clear()
	_grid.clear()
	_img = Image.create(MAX_CUTS, MAX_ROWS, false, Image.FORMAT_RGBAF)
	_img.fill(Color(-1, -1, 0, 0))
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


## Register one road (centre line). rank: bigger roads win a junction. Returns its row.
static func add(points: PackedVector2Array, width: float, closed: bool, rank: float, flags: int) -> int:
	if _img == null:
		reset()
	if _roads.size() >= MAX_ROWS:
		return -1
	var cum := PackedFloat32Array()
	var acc := 0.0
	for i in points.size():
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		cum.append(acc)
	if closed:
		acc += points[0].distance_to(points[points.size() - 1])
		cum.append(acc)
	var idx := _roads.size()
	_roads.append({"pts": points, "closed": closed, "hw": width * 0.5, "rank": rank - float(idx) * 0.00001, "cum": cum, "len": acc, "flags": flags})
	var n := points.size()
	var segs := n if closed else n - 1
	var grow := width * 0.5 + 1.6
	for si in segs:
		var a := points[si]
		var b := points[(si + 1) % n]
		var lo := Vector2(minf(a.x, b.x) - grow, minf(a.y, b.y) - grow)
		var hi := Vector2(maxf(a.x, b.x) + grow, maxf(a.y, b.y) + grow)
		for cx in range(int(floor(lo.x / CELL)), int(floor(hi.x / CELL)) + 1):
			for cz in range(int(floor(lo.y / CELL)), int(floor(hi.y / CELL)) + 1):
				var key := Vector2i(cx, cz)
				if not _grid.has(key):
					_grid[key] = []
				(_grid[key] as Array).append(Vector2i(idx, si))
	return idx


## Work out the junction texture rows for the roads in [from, to) (all of them by default).
static func finish(from: int = 0, to: int = -1) -> void:
	if to < 0:
		to = _roads.size()
	for r in range(from, to):
		var cuts := _cuts(r)
		for k in mini(cuts.size(), MAX_CUTS):
			var c: Vector3 = cuts[k]
			_img.set_pixel(k, r, Color(c.x, c.y, c.z, 0.0))
	_tex.update(_img)


static func flags_of(row: int) -> int:
	return int(_roads[row].flags) if row >= 0 and row < _roads.size() else 0


## Shared material per look and colour (so the engine can batch the roads).
static func material(kind: int, color: Color) -> ShaderMaterial:
	var key := "%d|%s" % [kind, color.to_html()]
	if _mats.has(key):
		var m: ShaderMaterial = _mats[key]
		m.set_shader_parameter("cuts_tex", _tex)
		return m
	if _shader == null:
		_shader = load(SHADER_PATH)
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	sm.set_shader_parameter("albedo", color)
	sm.set_shader_parameter("snow_receive", 0.0)
	sm.set_shader_parameter("road_kind", kind)
	sm.set_shader_parameter("cuts_tex", _tex)
	_mats[key] = sm
	return sm


## Put the road look on a ribbon mesh.
static func apply(mi: MeshInstance3D, kind: int, color: Color, row: int, width: float) -> void:
	if _img == null:
		reset()
	mi.material_override = material(kind, color)
	mi.set_instance_shader_parameter("road_row", float(row))
	mi.set_instance_shader_parameter("road_info", Vector4(width, float(flags_of(row)) if kind == KIND_ASPHALT else 0.0, float(maxi(row, 0)) * 13.7 + 3.1, 0.0))


# ------------------------------------------------------------------ junction maths
## Is p on road b (its ribbon, flat ends), with the ribbon grown by `grow` metres each side?
static func _inside(p: Vector2, b: int, si: int, grow: float) -> bool:
	var rd: Dictionary = _roads[b]
	var pts: PackedVector2Array = rd.pts
	var n := pts.size()
	var a := pts[si]
	var c := pts[(si + 1) % n]
	var ab := c - a
	var l2 := maxf(ab.length_squared(), 0.000001)
	var t := (p - a).dot(ab) / l2
	if not rd.closed:
		if (t < 0.0 and si == 0) or (t > 1.0 and si == n - 2):
			return false
	t = clampf(t, 0.0, 1.0)
	return p.distance_to(a + ab * t) <= float(rd.hw) + grow


## Point and direction on road r, s metres along it.
static func _at(r: int, s: float) -> Array:
	var rd: Dictionary = _roads[r]
	var pts: PackedVector2Array = rd.pts
	var cum: PackedFloat32Array = rd.cum
	var n := pts.size()
	var segs := cum.size() - 1
	var lo := 0
	var hi := segs - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var a := pts[lo]
	var b := pts[(lo + 1) % n]
	var seg := maxf(cum[lo + 1] - cum[lo], 0.0001)
	var t := clampf((s - cum[lo]) / seg, 0.0, 1.0)
	return [a.lerp(b, t), (b - a) / seg]


## Bit mask at s metres along road r (bits as in the shader).
static func _mask(r: int, s: float) -> int:
	var rd: Dictionary = _roads[r]
	var at := _at(r, s)
	var c: Vector2 = at[0]
	var dir: Vector2 = at[1]
	var nrm := Vector2(-dir.y, dir.x)
	var hw: float = rd.hw
	var right := c + nrm * maxf(hw - 0.4, 0.1)   # u = 0 side of the ribbon
	var left := c - nrm * maxf(hw - 0.4, 0.1)
	var m := 0
	var seen := {}
	for q in [c, right, left]:
		var key := Vector2i(int(floor(q.x / CELL)), int(floor(q.y / CELL)))
		if not _grid.has(key):
			continue
		for e: Vector2i in _grid[key]:
			if e.x == r:
				continue
			var tag := e.x * 100000 + e.y
			if seen.has(tag):
				continue
			seen[tag] = true
			if _inside(right, e.x, e.y, 1.2):
				m |= 1
			if _inside(left, e.x, e.y, 1.2):
				m |= 2
			if _inside(c, e.x, e.y, 0.6):
				m |= 4
			if float(_roads[e.x].rank) > float(rd.rank) and _inside(c, e.x, e.y, -0.03):
				m |= 8
	return m


## Intervals (from, to, bit) along road r, per bit, boundaries found to about 1 cm.
static func _cuts(r: int) -> Array:
	var rd: Dictionary = _roads[r]
	var length: float = rd.len
	var steps := maxi(2, int(ceil(length / 1.0)))
	var out: Array = []
	var prev := _mask(r, 0.0)
	var start := [0.0, 0.0, 0.0, 0.0]
	for i in range(1, steps + 1):
		var s1 := length * float(i) / float(steps)
		var m := _mask(r, s1)
		var diff := m ^ prev
		if diff != 0:
			var s0 := length * float(i - 1) / float(steps)
			for b in 4:
				var bit := 1 << b
				if diff & bit == 0:
					continue
				# bisect for this bit
				var lo := s0
				var hi := s1
				var lo_on := prev & bit != 0
				for _k in 8:
					var mid := (lo + hi) * 0.5
					if (_mask(r, mid) & bit != 0) == lo_on:
						lo = mid
					else:
						hi = mid
				var edge := (lo + hi) * 0.5
				if lo_on:
					out.append(Vector3(start[b], edge, float(bit)))
				else:
					start[b] = edge
		prev = m
	for b in 4:
		if prev & (1 << b) != 0:
			out.append(Vector3(start[b], length + 1.0, float(1 << b)))
	# the shader stops reading at the first unused texel; keep the big ones (hide / crossing) first
	out.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.z > q.z if p.z != q.z else p.x < q.x)
	for i in out.size():
		var v: Vector3 = out[i]
		if v.x <= 0.001:
			out[i] = Vector3(-0.5, v.y, v.z)   # starts at the road end: keep it valid (x >= -0.5 means "used")
	return out


## Rule check for the junction maths (run by `--shot roads`, safe in a running game). Empty = pass.
static func selftest() -> Array:
	var fails: Array = []
	# work on a scratch copy: the roads of the running world stay as they are
	var keep_roads := _roads
	var keep_grid := _grid
	var keep_img := _img
	_roads = []
	_grid = {}
	_img = Image.create(MAX_CUTS, MAX_ROWS, false, Image.FORMAT_RGBAF)
	_img.fill(Color(-1, -1, 0, 0))
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	# a big road along x and a small one joining it from the side (T), and one crossing it (+)
	var main := add(PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), 10.0, false, 5.0, F_CENTRE | F_EDGES)
	var tee := add(PackedVector2Array([Vector2(0, -2), Vector2(0, -40)]), 8.0, false, 1.0, F_CENTRE | F_EDGES | F_STOPS)
	var cross := add(PackedVector2Array([Vector2(30, 30), Vector2(30, -30)]), 8.0, false, 1.0, F_CENTRE | F_EDGES)
	finish()
	if _mask(tee, 1.0) & 8 == 0:
		fails.append("road_look: the joining road is not hidden inside the big road")
	if _mask(tee, 4.0) & 8 != 0:
		fails.append("road_look: the joining road is hidden outside the big road")
	if _mask(main, 50.0) & 3 == 0:
		fails.append("road_look: no edge line gap where the side road joins")
	if _mask(main, 30.0) & 8 != 0:
		fails.append("road_look: the big road is hidden at a crossing")
	if _mask(main, 20.0) != 0:
		fails.append("road_look: junction found on a plain stretch")
	if _mask(cross, 30.0) & 8 == 0:
		fails.append("road_look: the crossing small road is not hidden in the crossing")
	var cuts := _cuts(tee)
	var found := false
	for c: Vector3 in cuts:
		if int(c.z) == 8 and absf(c.y - 2.97) < 0.05:
			found = true
	if not found:
		fails.append("road_look: hidden part of the joining road does not end at the big road edge (%s)" % str(cuts))
	_roads = keep_roads
	_grid = keep_grid
	_img = keep_img
	if _img != null:
		_tex.update(_img)
	return fails


# ------------------------------------------------------------------ reflector posts on country roads
## White reflector posts (orange reflector on top) along the country stretch of the loop road and the
## wide dirt roads, every 32 m on both sides, never near a junction, in town or on the ranch.
## Two shared materials, one MultiMesh per kind per 100 m block (far blocks are skipped). No colliders.
static func build_posts(root: Node3D) -> void:
	if _roads.is_empty():
		return
	var blocks: Dictionary = {}
	var banks: Dictionary = {}
	var count := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for r in _roads.size():
		var rd: Dictionary = _roads[r]
		var hw: float = rd.hw
		var country: bool = (bool(rd.closed) and hw >= 4.9) or (int(rd.flags) == 0 and hw >= 3.4 and float(rd.rank) < 1.0)
		var open_main: bool = float(rd.rank) > 4.5
		if not country and not open_main:
			continue
		var length: float = rd.len
		var s := 16.0
		while country and s < length - 16.0:
			var at := _at(r, s)
			var c: Vector2 = at[0]
			var dir: Vector2 = at[1]
			var nrm := Vector2(-dir.y, dir.x)
			for side: float in [1.0, -1.0]:
				var q := c + nrm * side * (hw + 1.9)
				if _post_ok(r, q):
					var y := MapBuilder.height(q.x, q.y)
					var key := Vector2i(int(floor(q.x / 100.0)), int(floor(q.y / 100.0)))
					if not blocks.has(key):
						blocks[key] = []
					(blocks[key] as Array).append(Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(q.x, y, q.y)))
					count += 1
			s += 32.0
		# ploughed snow banks: low soft lumps pushed off the road, broken at junctions like the posts
		s = 8.0
		while s < length - 8.0:
			var at2 := _at(r, s)
			var c2: Vector2 = at2[0]
			var dir2: Vector2 = at2[1]
			var nrm2 := Vector2(-dir2.y, dir2.x)
			for side: float in [1.0, -1.0]:
				var q2 := c2 + nrm2 * side * (hw + 1.15 + rng.randf_range(-0.1, 0.2))
				if _post_ok(r, q2):
					var key2 := Vector2i(int(floor(q2.x / 100.0)), int(floor(q2.y / 100.0)))
					if not banks.has(key2):
						banks[key2] = []
					var sc := Vector3(rng.randf_range(3.4, 4.4), rng.randf_range(0.62, 0.85), rng.randf_range(1.1, 1.4))
					var bas := Basis(Vector3.UP, atan2(dir2.x, dir2.y) + PI * 0.5 + rng.randf_range(-0.08, 0.08)) * Basis.from_scale(sc)
					(banks[key2] as Array).append(Transform3D(bas, Vector3(q2.x, MapBuilder.height(q2.x, q2.y) - 0.12, q2.y)))
			s += 2.2
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 12
	lump.rings = 5
	var snow_mat := Toon.mat(Color("#f3f6fb"), 1.0)
	var bank_node := Node3D.new()
	bank_node.name = "RoadSnowBanks"
	root.add_child(bank_node)
	for key in banks:
		_mm(bank_node, lump, banks[key], snow_mat)
	var post := BoxMesh.new()
	post.size = Vector3(0.11, 1.0, 0.11)
	var cap := BoxMesh.new()
	cap.size = Vector3(0.125, 0.16, 0.125)
	var post_mat := Toon.mat(Color("#eef0f2"), 0.0)
	var cap_mat := Toon.mat(Color("#ff7a1a"), 0.0, 1.4)
	var node := Node3D.new()
	node.name = "RoadPosts"
	root.add_child(node)
	for key in blocks:
		var xs: Array = blocks[key]
		var tp: Array = []
		var tc: Array = []
		for t: Transform3D in xs:
			tp.append(t.translated_local(Vector3(0, 0.5, 0)))
			tc.append(t.translated_local(Vector3(0, 0.88, 0)))
		_mm(node, post, tp, post_mat)
		_mm(node, cap, tc, cap_mat)
	print("[roads] reflector posts: %d in %d blocks" % [count, blocks.size()])


static func _post_ok(r: int, q: Vector2) -> bool:
	if MapBuilder.TOWN.grow(10.0).has_point(q) or MapBuilder.RANCH.grow(10.0).has_point(q):
		return false
	for z in Ext.flat_rects():
		if (z as Rect2).grow(6.0).has_point(q):
			return false
	for z in MapBuilder.EXTRA_FLAT:
		if (z as Rect2).grow(6.0).has_point(q):
			return false
	if Vector2(q.x - MapBuilder.POND_C.x, q.y - MapBuilder.POND_C.y).length() < MapBuilder.POND_R + 8.0:
		return false
	var key := Vector2i(int(floor(q.x / CELL)), int(floor(q.y / CELL)))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k2 := key + Vector2i(dx, dz)
			if not _grid.has(k2):
				continue
			for e: Vector2i in _grid[k2]:
				if e.x != r and _inside(q, e.x, e.y, 9.0):
					return false
	return true


static func _mm(parent: Node3D, mesh: Mesh, xforms: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	Props.set_vis_range(mmi, 160.0)


# ------------------------------------------------------------------ traffic light junctions
## The signal junctions of scripts/traffic_lights.gd (sprint/traffic, FINDINGS 02:20): centre and one point per arm
## = middle of the incoming lane where the car stops (7 m before the centre, 2.4 m right of the centre line).
const SIGNALS: Array = [
	[Vector2(210, 0), [Vector2(203.0, 2.4), Vector2(217.0, -2.4), Vector2(212.1, 7.2), Vector2(207.3, -6.8)]],
	[Vector2(199, -46), [Vector2(193.1, -50.9), Vector2(203.8, -40.6), Vector2(191.6, -43.6), Vector2(205.6, -48.4)]],
	[Vector2(205, 326), [Vector2(198.0, 328.4), Vector2(212.0, 323.6), Vector2(202.6, 319.0), Vector2(207.4, 333.0)]],
	[Vector2(250, 326), [Vector2(243.0, 328.4), Vector2(257.0, 323.6), Vector2(247.6, 319.0), Vector2(252.4, 333.0)]],
	[Vector2(100, 0), [Vector2(93.0, 2.4), Vector2(107.0, -2.4), Vector2(97.6, -7.0)]],
	[Vector2(250, 0), [Vector2(243.0, 2.4), Vector2(257.0, -2.4), Vector2(247.6, -7.0)]],
	[Vector2(295, 297), [Vector2(292.6, 290.0), Vector2(288.0, 299.4), Vector2(302.0, 294.6)]],
	[Vector2(340, 326), [Vector2(333.0, 328.4), Vector2(337.6, 319.0), Vector2(342.4, 333.0)]],
	[Vector2(-130, 0), [Vector2(-137.0, 2.4), Vector2(-123.0, -2.4), Vector2(-127.3, 6.8), Vector2(-132.1, -7.2)]],
	[Vector2(295, 0), [Vector2(288.0, 2.4), Vector2(302.0, -2.4), Vector2(292.6, -7.0), Vector2(297.4, 7.0)]],
]


## Is p within `r` metres of a traffic light junction centre?
static func signal_near(p: Vector2, r: float = 11.0) -> bool:
	if MapPlan.on():   # --- mape seat --- new map: the plan's signal junctions (their zebras lie 10 to 13 m out)
		for n: Dictionary in MapPlan.signals():
			if Vector2(float(n["x"]), float(n["z"])).distance_to(p) < r + 4.0:
				return true
		return false
	for j in SIGNALS:
		if (j[0] as Vector2).distance_to(p) < r:
			return true
	return false


## Stop lines exactly where the traffic lights stop the cars, and a zebra between each stop line and the junction
## (the city keeps its own zebras). One mesh, the shared road-paint material, 0.8 cm above the road surface.
static func build_signal_marks(root: Node3D) -> void:
	if MapPlan.on():   # --- mape seat --- new map: stop lines where the plan's lights stop the cars
		_plan_signal_marks(root)
		return
	if _roads.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := 0
	var zebras := 0
	for j in SIGNALS:
		var cj: Vector2 = j[0]
		var city := cj.y > 280.0
		for arm: Vector2 in j[1]:
			# the road this lane belongs to: its centre line runs about 2.4 m from the stop point, towards the junction
			var best := Vector3(-1, -1, INF)
			var key := Vector2i(int(floor(arm.x / CELL)), int(floor(arm.y / CELL)))
			for e: Vector2i in _grid.get(key, []):
				var pts: PackedVector2Array = _roads[e.x].pts
				var a := pts[e.y]
				var b := pts[(e.y + 1) % pts.size()]
				var ab := b - a
				var t := clampf((arm - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var f := a + ab * t
				var d := absf(arm.distance_to(f) - 2.4)
				if d < best.z and absf(ab.normalized().dot((cj - f).normalized())) > 0.7:
					best = Vector3(e.x, e.y, d)
			if best.z > 1.0:
				continue
			var rd: Dictionary = _roads[int(best.x)]
			var pts2: PackedVector2Array = rd.pts
			var a2 := pts2[int(best.y)]
			var b2 := pts2[(int(best.y) + 1) % pts2.size()]
			var dir := (b2 - a2).normalized()
			var foot := a2 + dir * (arm - a2).dot(dir)
			if dir.dot(cj - foot) < 0.0:
				dir = -dir
			var right := Vector2(-dir.y, dir.x)
			if right.dot(arm - foot) < 0.0:
				right = -right
			var hw: float = rd.hw
			var y_off := 0.075 if float(rd.rank) > 4.5 else (0.07 if bool(rd.closed) else 0.085)
			y_off += 0.008
			# old town: the raised sidewalk crossing already runs here, it does the job
			if MapBuilder.TOWN.has_point(foot) and absf(foot.y) > 6.0 and absf(foot.y) < 11.0:
				continue
			# edge of the crossing road, metres ahead of the stop point
			var k := 0.3
			var edge := -1.0
			while k < 6.0:
				var q := foot + dir * k
				var inside := false
				for e2: Vector2i in _grid.get(Vector2i(int(floor(q.x / CELL)), int(floor(q.y / CELL))), []):
					if e2.x != int(best.x) and _inside(q, e2.x, e2.y, 0.0):
						inside = true
						break
				if inside:
					edge = k
					break
				k += 0.1
			var line_at := foot
			if city and edge >= 0.0 and edge < 4.2:
				# the city paints a 3 m zebra 0.9 m before the crossing road: the stop line goes just behind it
				line_at = foot + dir * (edge - 4.2)
				print("[roads] city stop line set back %.1f m behind the city zebra at (%.1f, %.1f)" % [4.2 - edge, line_at.x + right.x * 2.4, line_at.y + right.y * 2.4])
			_quad(st, line_at - dir * 0.2 + right * (hw * 0.5), dir, 0.2, hw * 0.5 - 0.3, y_off)
			lines += 1
			if city or edge < 0.0:
				continue
			var z0 := 0.3
			var z1 := edge - 0.2
			if z1 - z0 < 1.1:
				continue
			var zc := foot + dir * (z0 + z1) * 0.5
			var n := int(floor(hw - 0.4))
			for s in range(-n, n):
				_quad(st, zc + right * (float(s) + 0.5), dir, (z1 - z0) * 0.5, 0.25, y_off)
			zebras += 1
	var mi := MeshInstance3D.new()
	mi.name = "SignalMarks"
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#eef1f6"), 0.0, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	print("[roads] traffic light junctions: %d stop lines, %d zebras" % [lines, zebras])


## --- mape seat --- New map: a stop line across every lane that comes up to a traffic light, just in front of
## where the first car stops (behind the zebra). The lanes must stand (scripts/mapplan/plan_traffic.gd calls this).
## The zebras are the road builder's (MapPlan.crossings()).
static func _plan_signal_marks(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := 0
	for row: Dictionary in (load("res://scripts/mapplan/plan_traffic.gd") as GDScript).call("stop_points"):
		if not bool(row["light"]):
			continue
		var p: Vector3 = row["pos"]
		var d3: Vector3 = row["dir"]
		var dir := Vector2(d3.x, d3.z).normalized()
		var right := Vector2(-dir.y, dir.x)
		var a := -float(row["left"]) + 0.2          # from just right of the centre line ...
		var b := float(row["right"]) - 0.3           # ... to just before the kerb
		var c := Vector2(p.x, p.z) + dir * 0.45 + right * (a + b) * 0.5
		_quad(st, c, dir, 0.2, (b - a) * 0.5, 0.035)
		lines += 1
	if lines == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "SignalMarks"
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#eef1f6"), 0.0, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# (no draw distance: one small mesh for the whole region, and a draw distance is measured to its middle)
	print("[roads] traffic light junctions of the plan: %d stop lines" % lines)


## Flat painted rectangle centred on c, long side `half_a` along `along`.
static func _quad(st: SurfaceTool, c: Vector2, along: Vector2, half_a: float, half_b: float, y_off: float) -> void:
	var side := Vector2(-along.y, along.x)
	var v: Array = []
	for q: Vector2 in [c - along * half_a - side * half_b, c - along * half_a + side * half_b, c + along * half_a + side * half_b, c + along * half_a - side * half_b]:
		v.append(Vector3(q.x, MapBuilder.height(q.x, q.y) + y_off, q.y))
	st.set_normal(Vector3.UP)
	for i in [1, 0, 2, 0, 3, 2]:
		st.add_vertex(v[i])
