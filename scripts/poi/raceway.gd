class_name PoiRaceway
extends Node3D
## Frostbite Raceway: a snow rally circuit in the north-west woods with a timed start gate, one
## stretch of glare ice, a best-lap board and a paddock with parking. Built from code, so it is the
## same on every peer. Lap times are measured on the driver's own PC and recorded by the host
## (PoiRules.handle): the board shows the same names for everybody, late joiners and after a reload.

const NAME := "Frostbite Raceway"
## Centreline control points (x, z), in driving order. Point 0 is the start/finish line.
const CTRL: Array[Vector2] = [
	Vector2(-246, -296), Vector2(-246, -314), Vector2(-254, -334), Vector2(-276, -345),
	Vector2(-306, -345), Vector2(-330, -338), Vector2(-342, -318), Vector2(-340, -292),
	Vector2(-330, -268), Vector2(-338, -244), Vector2(-340, -222), Vector2(-330, -204),
	Vector2(-312, -203), Vector2(-300, -218), Vector2(-294, -240), Vector2(-280, -256),
	Vector2(-262, -260), Vector2(-250, -266), Vector2(-246, -278),
]
const STEP := 3.0          # metres between centreline samples
const HALF_W := 6.5        # half the driving width
const BANK_W := 2.3        # snow bank outside each edge
const FLAT_HALF := 10.5    # the ground is levelled this far from the centreline
const Y_TRACK := 0.10
const BOUNDS := Rect2(-356, -358, 206, 168)     # everything of the place is inside this
static var TRACK_BOX := Rect2(-352, -354, 118, 160)  # the circuit alone (the plan's circuit on the new map)
const PADDOCK := Rect2(-241, -300, 35, 38)
const TRAIL: Array[Vector2] = [Vector2(-151, -226), Vector2(-178, -236), Vector2(-198, -248), Vector2(-212, -262)]
static var ICE_FROM := Vector2(-341, -300)
static var ICE_TO := Vector2(-338, -244)
const GATES := 6           # checkpoints a lap must pass, in order
const GATE_R := 11.0
const BOARD_POS := Vector3(-234.0, 0.0, -268.0)
const TOWER_POS := Vector3(-232.5, 0.0, -296.6)
const WOOD := Color("#6b4a32")
const WOOD_DARK := Color("#4a3426")
const CREAM := Color("#f3ead6")
const INK := Color("#2b3a8c")
const GOLD := Color("#f2b33d")
const SNOW := Color("#f4f8fc")
const STEEL := Color("#4b5262")
const K := "res://assets/models/kenney/"
const KR := "res://assets/models/cartoon/kaykit-resource-bits/"

## --- rh2 seat --- Re-housing (docs/full/MAP_PLAN.md section 5): on the new map the circuit is the plan's own
## "circuit" feature (world numbers, point 0 = the start line by the paddock pad); the paddock (board, tower, fence,
## parking, pit dressing) is built in today's numbers carried by PX = MapPlan.rehouse_xf("raceway") onto its pad.
## Track pieces stand on the ground under their centreline sample (_frame); the North Pole trail is not built.
var PX := Transform3D.IDENTITY

static var _line := PackedVector2Array()
static var _coarse := PackedVector2Array()
static var _outer := 1.0
static var _length := 0.0

var _rows: Array = []          # [[name Label3D, time Label3D, car Label3D], ...]
var _last_lbl: Label3D = null
var _board_sig := ""
var _font: Font = null
var _player: Node = null
var _racing := false
var _time := 0.0
var _gate := 0
var _prev_d := 0.0
var _has_prev := false
var _gate_idx := PackedInt32Array()
var _my_best := 0.0
var laps_done := 0             # read by the self-test
var last_lap := 0.0


# ------------------------------------------------------------------ centreline
## The centreline as evenly spaced points (closed loop, STEP apart).
static func line() -> PackedVector2Array:
	if _line.is_empty():
		_make_line()
	return _line


static func coarse() -> PackedVector2Array:
	if _line.is_empty():
		_make_line()
	return _coarse


static func lap_length() -> float:
	line()
	return _length


## --- rh2 seat --- the control points: CTRL today, the plan's circuit on the new map (sets ICE_* and TRACK_BOX too).
static func _ctrl() -> Array:
	if not MapPlan.on():
		return CTRL
	var out: Array = []
	for f: Dictionary in MapPlan.features():
		if String(f.get("id", "")) == "circuit" and f.get("pts") is Array:
			for q: Array in f["pts"]:
				out.append(Vector2(float(q[0]), float(q[1])))
	if out.size() < 8:
		return CTRL
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q: Vector2 in out:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	TRACK_BOX = Rect2(lo, hi - lo).grow(4.0)
	ICE_FROM = out[int(out.size() * 0.45)]   # one stretch of glare ice on the far side, as today
	ICE_TO = out[int(out.size() * 0.53)]
	return out


static func _make_line() -> void:
	var dense := PackedVector2Array()
	var ctrl := _ctrl()
	var n := ctrl.size()
	for i in n:
		var p0: Vector2 = ctrl[(i - 1 + n) % n]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[(i + 1) % n]
		var p3: Vector2 = ctrl[(i + 2) % n]
		for k in 16:
			dense.append(p1.cubic_interpolate(p2, p0, p3, float(k) / 16.0))
	var m := dense.size()
	var total := 0.0
	for i in m:
		total += dense[i].distance_to(dense[(i + 1) % m])
	var count := int(round(total / STEP))
	var step := total / float(count)
	var out := PackedVector2Array()
	var seg := 0
	var seg_start := 0.0
	var seg_len := dense[0].distance_to(dense[1])
	for i in count:
		var target := i * step
		while seg_start + seg_len < target and seg < m - 1:
			seg_start += seg_len
			seg += 1
			seg_len = dense[seg].distance_to(dense[(seg + 1) % m])
		out.append(dense[seg].lerp(dense[(seg + 1) % m], clampf((target - seg_start) / maxf(seg_len, 0.0001), 0.0, 1.0)))
	var area := 0.0
	for i in count:
		var a := out[i]
		var b := out[(i + 1) % count]
		area += a.x * b.y - b.x * a.y
	_outer = 1.0 if area < 0.0 else -1.0
	_length = total
	_coarse = PackedVector2Array()
	for i in range(0, count, 3):
		_coarse.append(out[i])
	_line = out


static func tangent(i: int) -> Vector2:
	var l := line()
	var n := l.size()
	return (l[(i + 1) % n] - l[(i - 1 + n) % n]).normalized()


## Sideways unit vector at sample i; `normal(i) * _outer` points away from the infield.
static func normal(i: int) -> Vector2:
	var t := tangent(i)
	return Vector2(-t.y, t.x)


static func nearest(p: Vector2) -> int:
	var l := line()
	var best := 0
	var bd := INF
	for i in l.size():
		var d := p.distance_squared_to(l[i])
		if d < bd:
			bd = d
			best = i
	return best


## 0 where the outer snow bank opens to the paddock (the pit gap just before the start line).
static func _gap_factor(i: int, n: int) -> float:
	var back := (n - i) % n
	if back >= 2 and back <= 7:
		return 0.0
	if back == 1 or back == 8:
		return 0.5
	return 1.0


# ------------------------------------------------------------------ map hooks
## Distance from p to the levelled ground of the raceway (0 inside), for MapBuilder.flat_dist.
static func flat_dist(p: Vector2) -> float:
	var rd := MapBuilder._rect_dist(BOUNDS, p)
	if rd > 60.0:
		return rd
	var d := MapBuilder._rect_dist(PADDOCK, p)
	for i in TRAIL.size() - 1:
		d = minf(d, MapBuilder._seg_dist(p, TRAIL[i], TRAIL[i + 1]) - 4.0)
	var c := coarse()
	var n := c.size()
	var best := INF
	for i in n:
		best = minf(best, MapBuilder._seg_dist(p, c[i], c[(i + 1) % n]))
	return maxf(minf(d, best - FLAT_HALF), 0.0)


## Rectangles the house/tree/clutter generators must leave empty.
static func keep_clear() -> Array:
	var out: Array = [PADDOCK.grow(3.0)]
	for p in coarse():
		out.append(Rect2(p - Vector2(10.5, 10.5), Vector2(21.0, 21.0)))
	for q in _trail_pts():
		out.append(Rect2(q - Vector2(5.5, 5.5), Vector2(11.0, 11.0)))
	return out


## Lines for the paper map: [points, width in metres, colour, closed].
static func map_lines() -> Array:
	if MapPlan.on():
		return [[line(), HALF_W * 2.0, Color("#8fa3c0"), true]]   # --- rh2 seat --- Paddock Lane reaches the paddock
	return [[line(), HALF_W * 2.0, Color("#8fa3c0"), true], [_trail_pts(), 6.0, Color("#8a7a66"), false]]


static func _trail_pts() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := TRAIL.size()
	for i in n - 1:
		var p0: Vector2 = TRAIL[maxi(i - 1, 0)]
		var p1: Vector2 = TRAIL[i]
		var p2: Vector2 = TRAIL[i + 1]
		var p3: Vector2 = TRAIL[mini(i + 2, n - 1)]
		var steps := maxi(2, int(p1.distance_to(p2) / 4.0))
		for k in steps:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(k) / float(steps)))
	out.append(TRAIL[n - 1])
	return out


# ------------------------------------------------------------------ build
static func build(root: Node3D) -> void:
	var n := PoiRaceway.new()
	n.name = "FrostbiteRaceway"
	n._construct()
	root.add_child(n)


func _construct() -> void:
	PX = MapPlan.rehouse_xf("raceway")   # --- rh2 seat --- identity on today's map
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		_font = load(MapBuilder.SIGN_FONT)
	_build_surfaces()
	_build_banks()
	_build_paint()
	_build_gantry()
	_build_masts()
	_build_board()
	_build_paddock()
	_build_tower()
	_build_trees()


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


## Local frame at centreline sample i: +x = normal(i), -z = driving direction.
static func _frame(i: int) -> Transform3D:
	var l := line()
	var t := tangent(i)
	var nn := normal(i)
	var gy := MapBuilder.height(l[i].x, l[i].y) if MapPlan.on() else 0.0   # --- rh2 seat --- the plan's ground under the line
	return Transform3D(Basis(Vector3(nn.x, 0, nn.y), Vector3.UP, Vector3(-t.x, 0, -t.y)), Vector3(l[i].x, gy, l[i].y))


## --- rh2 seat --- the paddock's today numbers on its pad: a transform, a level point, a point for helpers.
func _pa(x: float, y: float, z: float) -> Transform3D:
	return PX * Transform3D(Basis(), Vector3(x, y, z))


func _p2(q: Vector2) -> Vector2:
	var w := PX * Vector3(q.x, 0.0, q.y)
	return Vector2(w.x, w.z)


## A today point with y 0 -> the world; on the new map y is the pad's floor (never exactly 0: helpers keep it).
func _pw(v: Vector3) -> Vector3:
	var w := PX * v
	if PX != Transform3D.IDENTITY and w.y == 0.0:
		w.y = 0.001
	return w


func _build_surfaces() -> void:
	var l := line()
	# trail from the North Pole road
	var tp := _trail_pts()
	if not MapPlan.on():   # --- rh2 seat --- Paddock Lane reaches the paddock on the new map
		MapBuilder._ribbon(tp, 8.5, 0.05, Color("#f7f9fc"), false, self, "snow", false)
		MapBuilder._ribbon(tp, 6.0, 0.065, Color("#8a7a66"), false, self, "dirt", true)
	# paddock pad
	var pad := PackedVector2Array()
	var cx := PADDOCK.position.x + PADDOCK.size.x * 0.5
	var z := PADDOCK.position.y
	while z < PADDOCK.end.y - 0.01:
		pad.append(_p2(Vector2(cx, z)))
		z += 4.0
	pad.append(_p2(Vector2(cx, PADDOCK.end.y)))
	MapBuilder._ribbon(pad, PADDOCK.size.x, 0.08, Color("#c2cddc"), false, self, "snow", true)
	# the circuit: packed snow all the way round, one stretch of glare ice on the west side
	MapBuilder._ribbon(l, HALF_W * 2.0, Y_TRACK, Color("#b7c6da"), true, self, "snow", true)
	var a := nearest(ICE_FROM)
	var b := nearest(ICE_TO)
	var ice := PackedVector2Array()
	for i in range(a, b + 1):
		ice.append(l[i])
	if ice.size() > 2:
		MapBuilder._ribbon(ice, HALF_W * 2.0 - 0.8, Y_TRACK + 0.015, Color("#a9d6f0"), false, self, "ice", true)


## Snow banks along both edges: a steep face towards the track that keeps sliding cars in, a
## walkable slope on the outside so nobody on foot is ever trapped. The outer bank opens at the pit gap.
func _build_banks() -> void:
	var l := line()
	var n := l.size()
	var prof: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.15, 0.62), Vector2(0.6, 0.85), Vector2(1.15, 0.74), Vector2(BANK_W, 0.0)]
	var cols: Array[Color] = [Color("#c3d0e0"), Color("#d6e0ec"), SNOW, SNOW, Color("#e4ebf4")]
	var st := Props.vc_begin()
	for side: float in [1.0, -1.0]:
		var rings: Array = []
		var hf := PackedFloat32Array()
		for i in n:
			var f := _gap_factor(i, n) if side == _outer else 1.0
			hf.append(f)
			var nn := normal(i) * side
			var base := l[i] + nn * HALF_W
			var ring := PackedVector3Array()
			for k in prof.size():
				var q := base + nn * prof[k].x
				ring.append(Vector3(q.x, MapBuilder.height(q.x, q.y) + 0.02 + prof[k].y * f, q.y))
			rings.append(ring)
		for i in n:
			var j := (i + 1) % n
			if hf[i] <= 0.0 and hf[j] <= 0.0:
				continue
			var ri: PackedVector3Array = rings[i]
			var rj: PackedVector3Array = rings[j]
			for k in prof.size() - 1:
				var verts: Array = [ri[k], rj[k], ri[k + 1], rj[k], rj[k + 1], ri[k + 1]]
				var ks: Array = [k, k, k + 1, k, k + 1, k + 1]
				if side < 0.0:
					verts = [ri[k], ri[k + 1], rj[k], ri[k + 1], rj[k + 1], rj[k]]
					ks = [k, k + 1, k, k + 1, k + 1, k]
				for q in 6:
					st.set_color(cols[ks[q]])
					st.add_vertex(verts[q])
	st.generate_normals()
	var mi := Props.vc_commit(st, self, 1.0, 0.0, false)
	mi.name = "SnowBanks"
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "snow")
	var cs := CollisionShape3D.new()
	var shape := mi.mesh.create_trimesh_shape()
	(shape as ConcavePolygonShape3D).backface_collision = true
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)


## Flat painted details: red/white kerbs inside the bends, the chequered start line, grid slots, parking bays.
func _build_paint() -> void:
	var l := line()
	var n := l.size()
	var st := Props.vc_begin()
	var y := Y_TRACK + 0.02
	for i in n:
		var turn := tangent(i).cross(tangent((i + 1) % n))
		if absf(turn) < 0.075:
			continue
		var f := _frame(i)
		var side := signf(turn)
		Props.vc_box(st, Vector3(1.2, 0.03, STEP + 0.15), f * _at(side * (HALF_W - 0.6), y, 0.0), Color("#c8463c") if i % 2 == 0 else Color("#f2f2ee"))
	var f0 := _frame(0)
	for r in 2:
		for c in 13:
			Props.vc_box(st, Vector3(1.0, 0.03, 1.0), f0 * _at(float(c - 6), y + 0.005, float(r) - 0.5), Color("#22252c") if (r + c) % 2 == 0 else Color("#f6f6f2"))
	for s in 4:
		var gx := 2.9 if s % 2 == 0 else -2.9
		var gz := 5.0 + 6.5 * float(s)
		Props.vc_box(st, Vector3(3.4, 0.03, 0.22), f0 * _at(gx, y, gz), Color("#f6f6f2"))
		for sx: float in [-1.7, 1.7]:
			Props.vc_box(st, Vector3(0.22, 0.03, 1.6), f0 * _at(gx + sx, y, gz + 0.8), Color("#f6f6f2"))
	# parking bays along the east fence of the paddock
	var px := PADDOCK.end.x - 1.2
	for b in 7:
		var bz := PADDOCK.position.y + 2.5 + 3.6 * float(b)
		Props.vc_box(st, Vector3(5.6, 0.03, 0.2), _pa(px - 2.8, 0.105, bz), Color("#56607a"))
	Props.vc_commit(st, self, 0.0, 320.0, false).name = "Paint"


## Timber start gate across the track at the line.
func _build_gantry() -> void:
	var f := _frame(0)
	var half := HALF_W + BANK_W + 0.9
	var st := Props.vc_begin()
	for sx: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.9, 9.0, 0.9), f * _at(sx * half, 4.5, 0.0), WOOD)
		Props.vc_box(st, Vector3(1.6, 0.5, 1.6), f * _at(sx * half, 0.25, 0.0), WOOD_DARK)
		Props.vc_beam(st, f * Vector3(sx * half, 4.6, 0.0), f * Vector3(sx * (half - 2.8), 6.8, 0.0), 0.3, WOOD_DARK)
		Props.vc_box(st, Vector3(1.2, 0.16, 1.2), f * _at(sx * half, 9.08, 0.0), SNOW)
		Props.collider_box(Vector3(1.3, 9.0, 1.3), f * _at(sx * half, 4.5, 0.0), self)
	var span := half * 2.0 + 1.6
	Props.vc_box(st, Vector3(span, 0.45, 0.7), f * _at(0.0, 6.95, 0.0), WOOD)
	Props.vc_box(st, Vector3(span, 0.45, 0.7), f * _at(0.0, 8.75, 0.0), WOOD)
	Props.vc_box(st, Vector3(span + 0.1, 0.14, 0.8), f * _at(0.0, 9.04, 0.0), SNOW)
	Props.vc_box(st, Vector3(13.6, 1.35, 0.24), f * _at(0.0, 7.85, 0.0), CREAM)
	Props.vc_box(st, Vector3(13.9, 0.08, 0.3), f * _at(0.0, 7.14, 0.0), GOLD)
	var cn := 30
	for c in cn:
		for r in 2:
			Props.vc_box(st, Vector3(0.46, 0.46, 0.14), f * _at((float(c) - float(cn - 1) * 0.5) * 0.46, 6.5 - 0.46 * float(r), 0.0), Color("#22252c") if (c + r) % 2 == 0 else Color("#f6f6f2"))
	Props.vc_commit(st, self, 0.0, 0.0, true).name = "StartGate"
	for side in 2:
		var lbl := _label("FROSTBITE RACEWAY", 96, 0.0, INK)
		var w := 760.0
		if _font:
			w = _font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
		lbl.pixel_size = 12.2 / maxf(w, 1.0)
		lbl.transform = Transform3D(f.basis * Basis(Vector3.UP, PI * float(side)), f * Vector3(0.0, 7.85, 0.15 if side == 0 else -0.15))
		lbl.visibility_range_end = 260.0
		add_child(lbl)
	MapBuilder._night_light(self, f * Vector3(0.0, 5.6, 2.0), Color(1.0, 0.93, 0.8), 2.4, 24.0)
	MapBuilder.string_lights(self, [[f * Vector3(-half, 8.4, 0.5), f * Vector3(half, 8.4, 0.5)]], 0.5, 0.8, false)


## Tall floodlights on the outside of the circuit: the landmark you see over the trees, and the light to race by at night.
func _build_masts() -> void:
	var l := line()
	var n := l.size()
	var st := Props.vc_begin()
	var heads: Array = []
	for fr: float in [0.115, 0.30, 0.475, 0.64, 0.83]:
		var i := int(fr * float(n)) % n
		var f := _frame(i)
		var off := _outer * (HALF_W + BANK_W + 2.4)
		var top := 14.0
		Props.vc_box(st, Vector3(0.5, top, 0.5), f * _at(off, top * 0.5, 0.0), STEEL)
		Props.vc_box(st, Vector3(1.2, 0.7, 1.2), f * _at(off, 0.35, 0.0), STEEL.darkened(0.25))
		Props.vc_box(st, Vector3(0.3, 0.3, 4.4), f * _at(off, top - 0.9, 0.0), STEEL)
		Props.vc_box(st, Vector3(1.0, 1.7, 4.2), f * _at(off - _outer * 0.25, top + 0.3, 0.0), STEEL.darkened(0.3))
		Props.vc_box(st, Vector3(1.1, 0.16, 4.3), f * _at(off - _outer * 0.25, top + 1.23, 0.0), SNOW)
		heads.append(f * Transform3D(Basis(Vector3(0, 0, 1), -_outer * 0.28), Vector3(off - _outer * 0.78, top + 0.3, 0.0)))
		Props.collider_box(Vector3(0.9, top, 0.9), f * _at(off, top * 0.5, 0.0), self)
		MapBuilder._night_light(self, f * Vector3(off - _outer * 5.0, 10.0, 0.0), Color(0.93, 0.96, 1.0), 2.8, 38.0)
	Props.vc_commit(st, self, 0.0, 0.0, true).name = "Floodlights"
	_glow_boxes(Vector3(0.1, 1.4, 3.8), heads, Color("#fff3cf"), 3.0)


func _label(text: String, size: int, px: float, col: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = size
	if px > 0.0:
		lbl.pixel_size = px
	lbl.outline_size = 5
	lbl.modulate = col
	lbl.outline_modulate = CREAM
	lbl.double_sided = false
	if _font:
		lbl.font = _font
	lbl.visibility_range_end = 70.0
	return lbl


## The best-lap board in the paddock (faces east, towards the parking).
func _build_board() -> void:
	var f := PX * Transform3D(Basis(Vector3.UP, PI * 0.5), BOARD_POS)   # --- rh2 seat ---
	var st := Props.vc_begin()
	for sx: float in [-2.85, 2.85]:
		Props.vc_box(st, Vector3(0.3, 5.0, 0.3), f * _at(sx, 2.5, -0.1), WOOD_DARK)
	Props.vc_box(st, Vector3(6.1, 3.7, 0.16), f * _at(0.0, 3.05, 0.0), WOOD)
	Props.vc_box(st, Vector3(5.8, 3.4, 0.2), f * _at(0.0, 3.05, 0.0), CREAM)
	Props.vc_box(st, Vector3(5.0, 0.05, 0.24), f * _at(0.0, 4.02, 0.0), GOLD)
	Props.vc_box(st, Vector3(6.8, 0.2, 1.2), f * _at(0.0, 5.05, 0.0), WOOD_DARK)
	Props.vc_box(st, Vector3(6.9, 0.14, 1.3), f * _at(0.0, 5.22, 0.0), SNOW)
	Props.vc_commit(st, self, 0.0, 0.0, true).name = "LapBoard"
	Props.collider_box(Vector3(6.2, 5.2, 0.6), f * _at(0.0, 2.6, 0.0), self)
	var zf := 0.125
	var title := _label("BEST LAPS", 72, 0.0075, INK)
	title.transform = f * _at(0.0, 4.38, zf)
	add_child(title)
	for r in 5:
		var y := 3.66 - 0.44 * float(r)
		var who := _label("", 48, 0.0068, INK)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		who.transform = f * _at(-2.7, y, zf)
		add_child(who)
		var tm := _label("", 48, 0.0068, INK)
		tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tm.transform = f * _at(0.95, y, zf)
		add_child(tm)
		var car := _label("", 40, 0.0058, INK.lightened(0.25))
		car.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		car.transform = f * _at(1.12, y - 0.02, zf)
		add_child(car)
		_rows.append([who, tm, car])
	_last_lbl = _label("", 44, 0.0062, INK)
	_last_lbl.transform = f * _at(0.0, 1.62, zf)
	add_child(_last_lbl)
	MapBuilder._lamp(self, _pw(Vector3(BOARD_POS.x + 1.6, 0.0, BOARD_POS.z + 4.6)), Color(1.0, 0.85, 0.6))
	Props.collider_box(Vector3(0.4, 3.6, 0.4), _pa(BOARD_POS.x + 1.6, 1.8, BOARD_POS.z + 4.6), self)
	MapBuilder._night_light(self, PX * (BOARD_POS + Vector3(2.6, 3.6, 1.5)), Color(1.0, 0.82, 0.55), 1.8, 14.0)


func _build_paddock() -> void:
	var east := PADDOCK.end.x + 0.5
	var north := PADDOCK.position.y - 0.5
	var st := Props.vc_begin()
	var south := PADDOCK.end.y + 0.5
	MapBuilder._rail_fence(st, self, _p2(Vector2(east, north)), _p2(Vector2(east, south - 4.5)))
	MapBuilder._rail_fence(st, self, _p2(Vector2(-229.0, north)), _p2(Vector2(east, north)))
	MapBuilder._rail_fence(st, self, _p2(Vector2(-240.0, south)), _p2(Vector2(-219.5, south)))
	# light poles + a chain of coloured bulbs round the parking
	var poles: Array[Vector3] = [Vector3(-229.0, 0, north), Vector3(-217.0, 0, north), Vector3(east, 0, north), Vector3(east, 0, -283.0), Vector3(east, 0, south - 4.5), Vector3(-219.5, 0, south), Vector3(-240.0, 0, south)]
	var segs: Array = []
	for i in poles.size():
		var p := poles[i]
		Props.vc_box(st, Vector3(0.2, 5.0, 0.2), _pa(p.x, 2.5, p.z), WOOD_DARK)
		if i > 0 and i != 5:
			segs.append([PX * (poles[i - 1] + Vector3(0, 4.9, 0)), PX * (p + Vector3(0, 4.9, 0))])
	Props.vc_commit(st, self, 0.6, 300.0, true).name = "PaddockFence"
	MapBuilder.string_lights(self, segs, 1.0, 0.9, true)
	# signs: the name where the trail arrives, parking, and a signpost on the North Pole road
	var pyaw := PX.basis.get_euler().y   # --- rh2 seat --- 0 today
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(self, _pw(Vector3(-200.5, 0.0, -258.0)), "FROSTBITE RACEWAY", PI * 0.25 + pyaw, 1.5, 2.7)
	MapBuilder._sign(self, _pw(Vector3(east - 0.7, 0.0, -270.4)), "PARKING", -PI * 0.5 + pyaw, 0.8, 2.6)
	if not MapPlan.on():
		MapBuilder._sign(self, Vector3(-156.5, 0.0, -219.5), "<- Frostbite Raceway", 0.0, 0.9, 2.3)
	# lamps
	for lp: Vector3 in [Vector3(east - 0.8, 0.0, north + 1.2), Vector3(-218.3, 0.0, south - 1.0)]:
		MapBuilder._lamp(self, _pw(lp), Color(1.0, 0.85, 0.6))
		Props.collider_box(Vector3(0.4, 3.6, 0.4), _pa(lp.x, 1.8, lp.z), self)
	MapBuilder._night_light(self, PX * Vector3(east - 4.0, 4.4, -284.0), Color(1.0, 0.82, 0.55), 1.9, 22.0)
	# pit-lane dressing: cones on both sides of the gap, tyre stacks at the bank ends, barrels by the board
	var cones: Array = []
	for k in 4:
		cones.append(PX * _fit_xf(K + "car-kit/cone.glb", Vector3(-236.6 + 1.5 * float(k), 0.08, -291.5), 0.0, 0.75))
		cones.append(PX * _fit_xf(K + "car-kit/cone.glb", Vector3(-236.6 + 1.5 * float(k), 0.08, -274.5), 0.0, 0.75))
	MapDressing.scatter(self, K + "car-kit/cone.glb", cones, 0.0, true, 160.0)
	var barrels: Array = []
	for b: Vector3 in [Vector3(-237.2, 0.08, -263.9), Vector3(-236.0, 0.08, -263.5), Vector3(-236.7, 0.08, -265.0)]:
		barrels.append(PX * _fit_xf(KR + "Fuel_A_Barrel.glb", b, b.x * 1.7, 1.15))
		Props.collider_box(Vector3(0.8, 1.2, 0.8), _pa(b.x, 0.6, b.z), self)
	MapDressing.scatter(self, KR + "Fuel_A_Barrel.glb", barrels, 0.3, true, 160.0)
	# stacks of old tyres where the snow bank opens for the pit lane
	var l := line()
	var n := l.size()
	var tyres: Array = []
	for back: int in [1, 8]:
		var i := n - back
		for w in 2:
			var q := l[i] + normal(i) * _outer * (HALF_W + 0.9 + 1.05 * float(w))
			var ty := MapBuilder.height(q.x, q.y) if MapPlan.on() else 0.0   # --- rh2 seat ---
			for h in 3 - w:
				tyres.append(Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5).scaled(Vector3.ONE * 1.5), Vector3(q.x, ty + 0.36 + 0.53 * float(h), q.y)))
			Props.collider_box(Vector3(1.0, 0.55 * float(3 - w) + 0.1, 1.0), _at(q.x, ty + 0.1 + 0.275 * float(3 - w), q.y), self)
	MapDressing.scatter(self, K + "car-kit/debris-tire.glb", tyres, 0.25, true, 200.0)


## The race-control tower: a timber look-out with a lit cabin and a chequered flag, tall enough to show over the trees.
func _build_tower() -> void:
	var o := TOWER_POS
	var half := 1.9
	var deck := 8.6
	var st := Props.vc_begin()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.4, deck, 0.4), _pa(o.x + sx * half, deck * 0.5, o.z + sz * half), WOOD_DARK)
			Props.vc_box(st, Vector3(0.8, 0.4, 0.8), _pa(o.x + sx * half, 0.2, o.z + sz * half), STEEL)
	for lvl in 2:
		var y0 := 0.6 + 4.0 * float(lvl)
		var y1 := y0 + 3.7
		for s: float in [-1.0, 1.0]:
			Props.vc_beam(st, PX * Vector3(o.x - half, y0, o.z + s * half), PX * Vector3(o.x + half, y1, o.z + s * half), 0.2, WOOD)
			Props.vc_beam(st, PX * Vector3(o.x + half, y0, o.z + s * half), PX * Vector3(o.x - half, y1, o.z + s * half), 0.2, WOOD)
			Props.vc_beam(st, PX * Vector3(o.x + s * half, y0, o.z - half), PX * Vector3(o.x + s * half, y1, o.z + half), 0.2, WOOD)
			Props.vc_beam(st, PX * Vector3(o.x + s * half, y0, o.z + half), PX * Vector3(o.x + s * half, y1, o.z - half), 0.2, WOOD)
		Props.vc_box(st, Vector3(half * 2.0 + 0.4, 0.22, half * 2.0 + 0.4), _pa(o.x, y1 + 0.2, o.z), WOOD_DARK)
	# deck with a rail, cabin, roof
	Props.vc_box(st, Vector3(6.0, 0.3, 6.0), _pa(o.x, deck + 0.15, o.z), WOOD)
	for s2: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(6.0, 0.12, 0.12), _pa(o.x, deck + 1.3, o.z + s2 * 2.94), WOOD_DARK)
		Props.vc_box(st, Vector3(0.12, 0.12, 6.0), _pa(o.x + s2 * 2.94, deck + 1.3, o.z), WOOD_DARK)
		for s3: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.14, 1.0, 0.14), _pa(o.x + s2 * 2.94, deck + 0.8, o.z + s3 * 2.94), WOOD_DARK)
	Props.vc_box(st, Vector3(4.2, 2.8, 4.2), _pa(o.x, deck + 1.7, o.z), Color("#8d6a47"))
	Props.vc_box(st, Vector3(4.3, 0.5, 4.3), _pa(o.x, deck + 0.75, o.z), CREAM)
	Props.vc_box(st, Vector3(6.2, 0.3, 6.2), _pa(o.x, deck + 3.25, o.z), WOOD_DARK)
	Props.vc_box(st, Vector3(6.3, 0.16, 6.3), _pa(o.x, deck + 3.48, o.z), SNOW)
	Props.vc_box(st, Vector3(4.2, 0.55, 4.2), _pa(o.x, deck + 3.8, o.z), WOOD_DARK)
	Props.vc_box(st, Vector3(4.3, 0.16, 4.3), _pa(o.x, deck + 4.15, o.z), SNOW)
	# flag pole and chequered flag
	var tip := deck + 4.2 + 4.8
	Props.vc_box(st, Vector3(0.16, 4.8, 0.16), _pa(o.x, tip - 2.4, o.z), STEEL)
	for c in 7:
		for r in 4:
			Props.vc_box(st, Vector3(0.42, 0.42, 0.06), _pa(o.x - 0.3 - 0.42 * float(c), tip - 0.3 - 0.42 * float(r), o.z), Color("#22252c") if (c + r) % 2 == 0 else Color("#f6f6f2"))
	Props.vc_commit(st, self, 0.0, 0.0, true).name = "RaceControl"
	var wins: Array = []
	for a in 4:
		wins.append(PX * Transform3D(Basis(Vector3.UP, PI * 0.5 * float(a)), Vector3(o.x, deck + 2.15, o.z)) * _at(0.0, 0.0, 2.11))
	_glow_boxes(Vector3(3.2, 1.2, 0.06), wins, Color("#ffd98a"), 1.5)
	for a2 in 2:
		var lbl := _label("RACE CONTROL", 64, 0.0058, INK)
		lbl.transform = PX * Transform3D(Basis(Vector3.UP, PI * 0.5 * float(a2)), Vector3(o.x, deck + 0.75, o.z)) * _at(0.0, 0.0, 2.17)
		lbl.visibility_range_end = 90.0
		add_child(lbl)
	Props.collider_box(Vector3(4.4, deck, 4.4), _pa(o.x, deck * 0.5, o.z), self)
	Props.collider_box(Vector3(6.0, 4.2, 6.0), _pa(o.x, deck + 2.1, o.z), self)
	MapBuilder._night_light(self, PX * Vector3(o.x + 3.6, 5.5, o.z + 3.6), Color(1.0, 0.82, 0.55), 2.0, 18.0)


## A handful of glowing boxes (lamp panels, lit windows) drawn as one MultiMesh.
func _glow_boxes(size: Vector3, xforms: Array, col: Color, strength: float) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0, strength)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Transform that stands a model at `pos` scaled so it is `height` tall.
static func _fit_xf(path: String, pos: Vector3, yaw: float, height: float) -> Transform3D:
	var s := 1.0
	var m := Props.load_model(path)
	if m:
		var bb := Props.bounds(m)
		s = height / maxf(bb.size.y, 0.01)
		m.free()
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)


## Pines hugging the outside and the infield edge, so the circuit runs through the woods.
func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24750
	var l := line()
	var c := coarse()
	var xfs: Array = []
	var col := StaticBody3D.new()
	col.name = "RacewayTrees"
	col.collision_layer = 1
	col.collision_mask = 0
	add_child(col)
	var tries := 0
	while xfs.size() < 90 and tries < 2500:
		tries += 1
		var i := rng.randi() % l.size()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := l[i] + normal(i) * side * rng.randf_range(13.0, 19.5)
		var ok := not PADDOCK.grow(7.0).has_point(p)
		if MapPlan.on():   # --- rh2 seat --- the paddock's pad, roads and lots of the plan
			var tq := PX.affine_inverse() * Vector3(p.x, 0.0, p.y)
			ok = not PADDOCK.grow(7.0).has_point(Vector2(tq.x, tq.z)) and MapPlan.free_ground(p.x, p.y, 1.5)
		for q in c:
			if p.distance_to(q) < 12.2:
				ok = false
				break
		for k in TRAIL.size() - 1:
			if not MapPlan.on() and MapBuilder._seg_dist(p, TRAIL[k], TRAIL[k + 1]) < 7.0:
				ok = false
		if p.distance_to(l[0]) < 16.0 or not ok:
			continue
		for x: Transform3D in xfs:
			if Vector2(x.origin.x, x.origin.z).distance_to(p) < 3.2:
				ok = false
				break
		if not ok:
			continue
		var s := rng.randf_range(1.7, 2.5)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.15, s, s * 1.15)), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.05, p.y)))
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.45
		cyl.height = 5.0
		cs.shape = cyl
		cs.position = Vector3(p.x, MapBuilder.height(p.x, p.y) + 2.5, p.y)
		col.add_child(cs)
	MapDressing.scatter(self, MapDressing.PP, xfs, 1.0, true, 640.0)


# ------------------------------------------------------------------ runtime
func _ready() -> void:
	var n := line().size()
	for k in GATES:
		_gate_idx.append(int(float(n) * float(k + 1) / float(GATES + 1)))
	Events.missions_changed.connect(_refresh_board)
	Interactable.make(self, PX * (BOARD_POS + Vector3(2.6, 1.2, 0.0)), 3.6, _board_prompt, _board_use, "RacewayBoard")   # --- rh2 seat ---
	_refresh_board()


func _exit_tree() -> void:
	Poi.hud = ""


func _poi_state() -> Dictionary:
	var m: Variant = Game.missions.get("poi")
	if m is Dictionary:
		return m
	return {}


func _board_prompt(_p: Node) -> String:
	return "E: Frostbite Raceway - how to race"


func _board_use(_p: Node) -> void:
	var r := PoiRules.race(_poi_state().duplicate(true))
	var sub := "Drive any vehicle through the start gate - every lap is timed."
	if float(r.record) > 0.0:
		sub += "  Lap record: %s by %s." % [PoiRules.fmt(float(r.record)), str(r.record_by)]
	Events.big_message.emit("FROSTBITE RACEWAY", sub)


func _refresh_board() -> void:
	if _rows.is_empty():
		return
	var poi := _poi_state().duplicate(true)
	var top := PoiRules.top(poi, _rows.size())
	for i in _rows.size():
		var row: Array = _rows[i]
		if i < top.size():
			var e: Array = top[i]
			(row[0] as Label3D).text = "%d.  %s" % [i + 1, str(e[0]).substr(0, 12)]
			(row[1] as Label3D).text = PoiRules.fmt(float(e[1]))
			(row[2] as Label3D).text = PoiRules.car_name(str(e[2])).substr(0, 20)
		else:
			(row[0] as Label3D).text = "%d.  - - -" % (i + 1)
			(row[1] as Label3D).text = ""
			(row[2] as Label3D).text = ""
	var r := PoiRules.race(poi)
	var last: Array = r.last
	if last.size() >= 2:
		_last_lbl.text = "Last lap:  %s  %s" % [str(last[0]).substr(0, 14), PoiRules.fmt(float(last[1]))]
	else:
		_last_lbl.text = "No laps yet - be the first!"
	_my_best = PoiRules.best_of(poi, Net.player_name(Net.my_id()))
	var sig := "%d laps, record %s %s" % [int(r.laps), str(r.record_by), PoiRules.fmt(float(r.record))]
	if sig != _board_sig and int(r.laps) > 0:
		print("[poi] raceway board: ", sig)
	_board_sig = sig


## The vehicle the local player is driving (null when on foot or a passenger).
func _driven() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("local_player")
		if _player == null:
			return null
	var sv: Variant = _player.get("seat_vehicle")
	if sv is Node3D and is_instance_valid(sv) and int(_player.get("seat_index")) == 0:
		return sv
	return null


func _stop() -> void:
	_racing = false
	_has_prev = false
	if Poi.hud != "":
		Poi.hud = ""


func _physics_process(dt: float) -> void:
	var v := _driven()
	if v == null:
		_stop()
		return
	var p3 := v.global_position
	var p := Vector2(p3.x, p3.z)
	if MapBuilder._rect_dist(TRACK_BOX, p) > 40.0:
		_stop()
		return
	var l := line()
	var rel := p - l[0]
	var d := rel.dot(tangent(0))
	var crossed := _has_prev and _prev_d < 0.0 and d >= 0.0 and d - _prev_d < 6.0 and absf(rel.dot(normal(0))) < HALF_W + 2.5
	var frac := 0.0
	if crossed:
		frac = clampf(-_prev_d / maxf(d - _prev_d, 0.0001), 0.0, 1.0)
	_prev_d = d
	_has_prev = true
	if _racing:
		if crossed:
			if _gate >= GATES:
				_finish(_time + frac * dt, p3)
			elif _time > 6.0:
				Events.toast.emit("Lap not counted - follow the whole track round")
			_time = (1.0 - frac) * dt
			_gate = 0
		else:
			_time += dt
			if _time > PoiRules.LAP_MAX:
				_stop()
				return
			if _gate < GATES and p.distance_to(l[_gate_idx[_gate]]) < GATE_R:
				_gate += 1
				SoundDirector.at("pop", p3)
	elif crossed:
		_racing = true
		_time = (1.0 - frac) * dt
		_gate = 0
		SoundDirector.at("pop", p3)
		Events.toast.emit("Lap started - go!")
	if _racing:
		Poi.hud = "LAP  %s   ·   %s" % [PoiRules.fmt(_time), ("best " + PoiRules.fmt(_my_best)) if _my_best > 0.0 else "first lap"]


func _finish(lap: float, pos: Vector3) -> void:
	last_lap = lap
	laps_done += 1
	var sub := "First timed lap!"
	if _my_best > 0.0:
		sub = "New personal best!" if snappedf(lap, 0.01) < _my_best else "Your best: %s" % PoiRules.fmt(_my_best)
	Events.big_message.emit("LAP  %s" % PoiRules.fmt(lap), sub)
	SoundDirector.at("pop", pos)
	if PoiRules.lap_valid(lap):
		Game.request("poi", ["lap", lap])
