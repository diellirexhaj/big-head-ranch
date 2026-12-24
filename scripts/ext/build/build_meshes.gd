class_name BuildMeshes
extends RefCounted
## Build seat: every model of the building system, made in code (no AI art, no downloaded models).
## PIECES are small meshes painted with grey vertex colours; the real colour (bare material or a paint pot)
## comes per copy from the MultiMesh, so 400 pieces of one kind are one draw call. Vertex alpha = how much
## snow lands on a face (roofs and fences yes, floors and walls no - they are indoors).
## STRUCTURES are lists of boxes in the order a carpenter would put them up: showing the first N of them
## is the building at N hammer blows.

const C := BuildDefs.CELL
const H := BuildDefs.STOREY
const FT := BuildDefs.FLOOR_TOP

## The bare colour of each look, and of the things that have no look.
const NATURAL := [Color("#8f6243"), Color("#d6b07f"), Color("#aaa69d")]
const NAT_FLOOR := [Color("#9b6f4b"), Color("#c9a273"), Color("#9f9b93")]
const NAT_ROOF := Color("#8a4b3c")
const NAT_FENCE := Color("#a8794f")

static var _cache: Dictionary = {}
static var _mat: Material = null
static var _shapes: Dictionary = {}


## The one material of all pieces: toon shader, colour from the vertices times the copy's colour.
static func material() -> Material:
	if _mat == null:
		var m := Toon.mat(Color.WHITE, 1.0)
		if m is ShaderMaterial:
			m = (m as ShaderMaterial).duplicate()
			(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
			(m as ShaderMaterial).set_shader_parameter("vertex_color_srgb", true)
		else:
			m = (m as StandardMaterial3D).duplicate()
			(m as StandardMaterial3D).vertex_color_use_as_albedo = true
		_mat = m
	return _mat


## Colour of one copy: the paint pot, or the bare material when unpainted.
static func tint(type: int, look: int, paint: int) -> Color:
	if paint > 0:
		return BuildDefs.paint_color(paint)
	if BuildDefs.is_roof(type):
		return NAT_ROOF
	if type == BuildDefs.FENCE or type == BuildDefs.GATE:
		return NAT_FENCE
	if type == BuildDefs.FLOOR or type == BuildDefs.STAIRS:
		return NAT_FLOOR[clampi(look, 0, 2)]
	return NATURAL[clampi(look, 0, 2)]


# ------------------------------------------------------------------ tiny geometry helpers
static func _g(v: float, snow: float = 0.0) -> Color:
	return Color(v, v, v, snow)


## Axis-aligned box from its centre and size.
static func _b(st: SurfaceTool, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
	Props.vc_box(st, Vector3(sx, sy, sz), Transform3D(Basis(), Vector3(cx, cy, cz)), col)


## Box between two corners.
static func _bb(st: SurfaceTool, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color) -> void:
	if x1 - x0 < 0.004 or y1 - y0 < 0.004 or z1 - z0 < 0.004:
		return
	_b(st, (x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5, x1 - x0, y1 - y0, z1 - z0, col)


## Four corners, counter-clockwise seen from outside.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(d - a).normalized()
	for p: Vector3 in [a, c, b, a, d, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for p: Vector3 in [a, c, b]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


## A triangle that shows from both sides (gable ends: seen from the garden and from the attic).
static func _tri2(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, b, col)


static func _quad2(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_quad(st, a, b, c, d, col)
	_quad(st, d, c, b, a, col)


static func _hash(i: int, j: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + float(j) * 78.233) * 43758.5453, 1.0)


# ------------------------------------------------------------------ wall surfaces
## Fill the rectangle x0..x1, y0..y1 of a wall (thickness along z) with the look's pattern.
static func _panel(st: SurfaceTool, look: int, x0: float, x1: float, y0: float, y1: float) -> void:
	if x1 - x0 < 0.01 or y1 - y0 < 0.01:
		return
	match look:
		BuildDefs.LOOK_LOG:
			_bb(st, x0, y0, -0.07, x1, y1, 0.07, _g(0.5))
			var rows := int(ceil(H / 0.35))
			for i in rows:
				var a := maxf(y0, float(i) * 0.35 + 0.025)
				var b := minf(y1, float(i + 1) * 0.35 - 0.025)
				_bb(st, x0, a, -0.14, x1, b, 0.14, _g(1.0 if i % 2 == 0 else 0.9))
		BuildDefs.LOOK_STONE:
			_bb(st, x0, y0, -0.1, x1, y1, 0.1, _g(0.62))
			var srows := int(ceil(H / 0.7))
			for i in srows:
				var a := maxf(y0, float(i) * 0.7 + 0.02)
				var b := minf(y1, float(i + 1) * 0.7 - 0.02)
				var off := 0.5 if i % 2 == 1 else 0.0
				for j in 5:
					var bx0 := maxf(x0, -C * 0.5 - off + float(j) * 1.0 + 0.02)
					var bx1 := minf(x1, -C * 0.5 - off + float(j + 1) * 1.0 - 0.02)
					_bb(st, bx0, a, -0.145, bx1, b, 0.145, _g(0.86 + 0.14 * _hash(i, j)))
		_:
			_bb(st, x0, y0, -0.06, x1, y1, 0.06, _g(0.6))
			for j in 6:
				var bx0 := maxf(x0, -C * 0.5 + float(j) * 0.5 + 0.012)
				var bx1 := minf(x1, -C * 0.5 + float(j + 1) * 0.5 - 0.012)
				_bb(st, bx0, y0, -0.1, bx1, y1, 0.1, _g(1.0 if j % 2 == 0 else 0.93))
			# a baseboard along the foot of the boards (painted with them; the top plate is trim)
			if y0 < 0.01:
				_bb(st, x0, y0, -0.125, x1, y0 + 0.16, 0.125, _g(0.84))


# ------------------------------------------------------------------ pieces
## The mesh of a piece type in a look. variant 1 = a floor on the ground (foundation with a skirt).
static func piece_mesh(type: int, look: int, variant: int = 0) -> ArrayMesh:
	var id := type | (look << 5) | (variant << 7)
	if _cache.has(id):
		return _cache[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match type:
		BuildDefs.FLOOR:
			_floor(st, look, variant == 1)
		BuildDefs.WALL:
			_panel(st, look, -C * 0.5, C * 0.5, 0.0, H)
		BuildDefs.WALL_DOOR:
			_panel(st, look, -C * 0.5, -0.62, 0.0, H)
			_panel(st, look, 0.62, C * 0.5, 0.0, H)
			_panel(st, look, -0.62, 0.62, 2.26, H)
		BuildDefs.WALL_WINDOW:
			_panel(st, look, -C * 0.5, -0.62, 0.0, H)
			_panel(st, look, 0.62, C * 0.5, 0.0, H)
			_panel(st, look, -0.62, 0.62, 0.0, 1.0)
			_panel(st, look, -0.62, 0.62, 2.1, H)
		BuildDefs.HALF_WALL:
			if look == BuildDefs.LOOK_STONE:
				_panel(st, look, -C * 0.5, C * 0.5, 0.0, 1.0)
				_bb(st, -C * 0.5, 0.98, -0.18, C * 0.5, 1.08, 0.18, _g(0.9, 1.0))
			else:
				# a real railing: the spindles (painted); posts and rails are trim (trim_mesh)
				for i in 10:
					var sx := -C * 0.5 + 0.2 + float(i) * (C - 0.4) / 9.0
					if absf(sx) > 0.12:
						_bb(st, sx - 0.03, FT + 0.14, -0.03, sx + 0.03, 1.02, 0.03, _g(0.96))
		BuildDefs.PILLAR:
			if look == BuildDefs.LOOK_STONE:
				for i in 4:
					_bb(st, -0.19, float(i) * 0.7 + 0.015, -0.19, 0.19, float(i + 1) * 0.7 - 0.015, 0.19, _g(0.86 + 0.14 * _hash(i, 3)))
				_bb(st, -0.15, 0.0, -0.15, 0.15, H, 0.15, _g(0.6))
			else:
				_bb(st, -0.14, 0.0, -0.14, 0.14, H, 0.14, _g(1.0))
				_bb(st, -0.19, 0.0, -0.19, 0.19, FT + 0.2, 0.19, _g(0.82))
				_bb(st, -0.19, H - 0.2, -0.19, 0.19, H, 0.19, _g(0.82))
		BuildDefs.STAIRS:
			# Stairs that turn back on themselves inside ONE cell: walk in at the front (+z) on the right,
			# four steps up to a landing at the back, turn, four more steps up on the left - and you step
			# out at the front again, one storey higher. So a house needs no extra room for them.
			var rise := H / 8.0
			for i in 4:
				var top := FT + float(i + 1) * rise
				var z1 := C * 0.5 - float(i) * 0.5
				_bb(st, 0.12, top - 0.07, z1 - 0.5 - 0.02, 1.38, top, z1 + 0.04, _g(1.0 if i % 2 == 0 else 0.92))
				_bb(st, 0.16, top - rise, z1 - 0.035, 1.34, top - 0.07, z1, _g(0.72))
				var top2 := FT + H * 0.5 + float(i + 1) * rise
				var za := -0.5 + float(i) * 0.5
				_bb(st, -1.38, top2 - 0.07, za - 0.04, -0.12, top2, za + 0.5 + 0.02, _g(1.0 if i % 2 == 1 else 0.92))
				_bb(st, -1.34, top2 - rise, za, -0.16, top2 - 0.07, za + 0.035, _g(0.72))
			# landing with its four posts
			_bb(st, -1.38, FT + H * 0.5 - 0.1, -C * 0.5 + 0.02, 1.38, FT + H * 0.5, -0.5, _g(0.96))
			for px: float in [-1.32, 1.32]:
				for pz: float in [-C * 0.5 + 0.08, -0.56]:
					_bb(st, px - 0.06, FT, pz - 0.06, px + 0.06, FT + H * 0.5 - 0.1, pz + 0.06, _g(0.8))
			# stringers under both flights, the newel post in the middle, posts under the top step
			for sx: float in [0.14, 1.36]:
				Props.vc_beam(st, Vector3(sx, FT - 0.02, C * 0.5 + 0.1), Vector3(sx, FT + H * 0.5 - 0.14, -0.5), 0.14, _g(0.8))
			for sx: float in [-0.14, -1.36]:
				Props.vc_beam(st, Vector3(sx, FT + H * 0.5 - 0.14, -0.5), Vector3(sx, FT + H - 0.14, C * 0.5 - 0.06), 0.14, _g(0.8))
			_bb(st, -0.07, FT, -0.57, 0.07, FT + H * 0.5 + 1.0, -0.43, _g(0.84))
			for px: float in [-1.32, -0.18]:
				_bb(st, px - 0.06, FT, C * 0.5 - 0.14, px + 0.06, FT + H - 0.12, C * 0.5 - 0.02, _g(0.8))
			# a hand rail between the two flights
			Props.vc_beam(st, Vector3(0.0, FT + H * 0.5 + 0.95, -0.5), Vector3(0.0, FT + H + 0.95, C * 0.5 - 0.08), 0.08, _g(0.9))
			_bb(st, -0.05, FT + H - 0.1, C * 0.5 - 0.13, 0.05, FT + H + 0.99, C * 0.5 - 0.03, _g(0.84))
		BuildDefs.ROOF:
			_roof_slope(st)
		BuildDefs.ROOF_RIDGE:
			_roof_ridge(st)
		BuildDefs.ROOF_CORNER:
			_roof_corner(st)
		BuildDefs.ROOF_FLAT:
			_bb(st, -C * 0.5, -0.1, -C * 0.5, C * 0.5, FT - 0.02, C * 0.5, _g(0.78))
			_bb(st, -C * 0.5 - 0.12, -0.02, -C * 0.5 - 0.12, C * 0.5 + 0.12, FT, C * 0.5 + 0.12, _g(1.0, 1.0))
		BuildDefs.FENCE:
			for px: float in [-C * 0.5, 0.0, C * 0.5]:
				_bb(st, px - 0.07, -0.3, -0.07, px + 0.07, 1.12 if px != 0.0 else 1.0, 0.07, _g(0.86, 1.0))
			_bb(st, -C * 0.5, 0.78, -0.035, C * 0.5, 0.92, 0.035, _g(1.0, 1.0))
			_bb(st, -C * 0.5, 0.36, -0.035, C * 0.5, 0.5, 0.035, _g(0.94, 1.0))
		BuildDefs.GATE:
			for px: float in [-C * 0.5, C * 0.5]:
				_bb(st, px - 0.09, -0.3, -0.09, px + 0.09, 1.4, 0.09, _g(0.82, 1.0))
				_bb(st, px - 0.12, 1.4, -0.12, px + 0.12, 1.48, 0.12, _g(1.0, 1.0))
	st.index()
	var m := st.commit()
	_cache[id] = m
	return m


static func _floor(st: SurfaceTool, look: int, on_ground: bool) -> void:
	var h := C * 0.5
	_bb(st, -h, -0.14, -h, h, FT - 0.03, h, _g(0.72))
	if on_ground:
		# foundation skirt: reaches into the ground so small dips never show a gap
		_bb(st, -h - 0.04, -0.9, -h - 0.04, h + 0.04, FT - 0.06, h + 0.04, _g(0.6, 0.6))
	else:
		# joists underneath: from the room below it is a proper ceiling
		for jx: float in [-1.0, 0.0, 1.0]:
			_bb(st, jx - 0.07, -0.3, -h, jx + 0.07, -0.14, h, _g(0.58))
		for jz: float in [-h + 0.07, h - 0.07]:
			_bb(st, -h, -0.3, jz - 0.07, h, -0.14, jz + 0.07, _g(0.58))
	if look == BuildDefs.LOOK_STONE:
		for i in 3:
			for j in 3:
				_bb(st, -h + float(i) + 0.02, FT - 0.03, -h + float(j) + 0.02, -h + float(i + 1) - 0.02, FT, -h + float(j + 1) - 0.02, _g(0.86 + 0.14 * _hash(i, j)))
	else:
		var n := 4 if look == BuildDefs.LOOK_LOG else 6
		for i in n:
			var x0 := -h + float(i) * C / float(n)
			_bb(st, x0 + 0.01, FT - 0.03, -h, x0 + C / float(n) - 0.01, FT, h, _g(1.0 if i % 2 == 0 else 0.92))


## Rises towards -z: eave at z = +C/2 (with an overhang), high side 1.5 m up at z = -C/2.
static func _roof_slope(st: SurfaceTool) -> void:
	var h := C * 0.5
	var rise := BuildDefs.ROOF_RISE
	var p0 := Vector3(0, -0.2, h + 0.4)
	var p1 := Vector3(0, rise, -h)
	_slats(st, p0, p1, -h - 0.02, h + 0.02, 6)
	# closed sides and back, so no gap shows above the walls
	var trim := _g(0.95)
	_tri2(st, Vector3(h, 0, h), Vector3(h, 0, -h), Vector3(h, rise, -h), trim)
	_tri2(st, Vector3(-h, 0, -h), Vector3(-h, 0, h), Vector3(-h, rise, -h), trim)
	_quad2(st, Vector3(h, 0, -h), Vector3(-h, 0, -h), Vector3(-h, rise, -h), Vector3(h, rise, -h), trim)


## Rows of shingles from the eave point p0 up to p1 (both on the centre line), between x0 and x1.
static func _slats(st: SurfaceTool, p0: Vector3, p1: Vector3, x0: float, x1: float, rows: int) -> void:
	var d := p1 - p0
	var l := d.length()
	var dir := d / l
	var ang := atan2(dir.y, -dir.z)
	var basis := Basis(Vector3.RIGHT, ang)
	var nrm := basis.y
	var cx := (x0 + x1) * 0.5
	# the boards under the shingles
	Props.vc_box(st, Vector3(x1 - x0, 0.06, l), Transform3D(basis, p0 + dir * l * 0.5 + Vector3(cx, 0, 0)), _g(0.7))
	for i in rows:
		var mid := p0 + dir * (float(i) + 0.5) * l / float(rows) + nrm * (0.075 + 0.012 * float(i % 2)) + Vector3(cx, 0, 0)
		Props.vc_box(st, Vector3(x1 - x0, 0.08, l / float(rows) + 0.06), Transform3D(basis, mid), _g(0.88 if i % 2 == 0 else 1.0, 1.0))


## A little gable: ridge along x in the middle, 1.5 m up.
static func _roof_ridge(st: SurfaceTool) -> void:
	var h := C * 0.5
	var rise := BuildDefs.ROOF_RISE
	_slats(st, Vector3(0, -0.3, h + 0.3), Vector3(0, rise, 0), -h - 0.02, h + 0.02, 4)
	# the other side: the same rows mirrored through the ridge
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	_slats(st2, Vector3(0, -0.3, h + 0.3), Vector3(0, rise, 0), -h - 0.02, h + 0.02, 4)
	st.append_from(st2.commit(), 0, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	_bb(st, -h - 0.04, rise - 0.02, -0.12, h + 0.04, rise + 0.12, 0.12, _g(0.8, 1.0))
	var trim := _g(0.95)
	_tri2(st, Vector3(h, 0, h), Vector3(h, 0, -h), Vector3(h, rise, 0), trim)
	_tri2(st, Vector3(-h, 0, -h), Vector3(-h, 0, h), Vector3(-h, rise, 0), trim)


## Outer corner of a hipped roof: eaves on the +z and +x sides, top at the (-x, -z) corner.
static func _roof_corner(st: SurfaceTool) -> void:
	var h := C * 0.5
	var rise := BuildDefs.ROOF_RISE
	var top := Vector3(-h, rise, -h)
	var e := 0.4
	var sw := Vector3(-h, -0.2, h + e)
	var se := Vector3(h + e, -0.2, h + e)
	var ne := Vector3(h + e, -0.2, -h)
	# the boards under the shingles, then the same rows of shingles as on a slope, on both faces
	_tri(st, sw, se, top, _g(0.7))
	_tri(st, se, ne, top, _g(0.7))
	_hip_rows(st, sw, se, top, 6)
	_hip_rows(st, se, ne, top, 6)
	_tri(st, se + Vector3(0, -0.07, 0), sw + Vector3(0, -0.07, 0), top + Vector3(0, -0.07, 0), _g(0.7))
	_tri(st, ne + Vector3(0, -0.07, 0), se + Vector3(0, -0.07, 0), top + Vector3(0, -0.07, 0), _g(0.7))
	# the hip board over the joint
	Props.vc_beam(st, top + Vector3(0, 0.13, 0), se + Vector3(0, 0.13, 0), 0.14, _g(0.8, 1.0))
	var trim := _g(0.95)
	_tri2(st, Vector3(-h, 0, -h), Vector3(-h, 0, h), top, trim)
	_tri2(st, Vector3(h, 0, -h), Vector3(-h, 0, -h), top, trim)


## Rows of shingles on a triangular roof face: eave from a to b, running up to the top (a, b, top are
## counter-clockwise seen from outside). Each row is a thin step, so snow and ink lines sit as on a slope.
static func _hip_rows(st: SurfaceTool, a: Vector3, b: Vector3, top: Vector3, rows: int) -> void:
	var n := (b - a).cross(top - a).normalized()
	for i in rows:
		var t0 := float(i) / float(rows)
		var t1 := minf(1.0, float(i + 1) / float(rows) + 0.02)
		var lift := n * (0.075 + 0.012 * float(i % 2))
		var col := _g(0.88 if i % 2 == 0 else 1.0, 1.0)
		var p0 := a.lerp(top, t0)
		var p1 := b.lerp(top, t0)
		var p2 := b.lerp(top, t1)
		var p3 := a.lerp(top, t1)
		if i == rows - 1:
			_tri(st, p0 + lift, p1 + lift, top + lift, col)
		else:
			_quad(st, p0 + lift, p1 + lift, p2 + lift, p3 + lift, col)
		_quad(st, p0, p1, p1 + lift, p0 + lift, _g(0.74, 0.3))


# ------------------------------------------------------------------ trim (keeps its wood tone under any paint)
const TRIM_WALL := 28        # corner posts and top plate of a log or plank wall
const TRIM_DOOR := 27        # the door frame
const TRIM_WINDOW := 26      # window frame, sill board and glazing bars
const TRIM_RAIL := 25        # posts and rails of a railing
## The wood tone of trim on a log / plank / stone wall.
const TRIM_TONE := [Color("#6d4a31"), Color("#a67c50"), Color("#7a573a")]


## Paint tints the boards of a wall, not its trim: the trim of all walls is drawn as a few MultiMeshes of
## its own (one per trim kind), in the wood tone that goes with the wall's look.
static func trim_mesh(kind: int) -> ArrayMesh:
	var id := "trim%d" % kind
	if _cache.has(id):
		return _cache[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		TRIM_WALL:
			for sx: float in [-1.0, 1.0]:
				_bb(st, sx * C * 0.5 - 0.09, 0.0, -0.16, sx * C * 0.5 + 0.09, H, 0.16, _g(1.0))
			_bb(st, -C * 0.5, H - 0.13, -0.15, C * 0.5, H, 0.15, _g(0.92))
		TRIM_DOOR:
			_bb(st, -0.71, FT, -0.165, -0.6, 2.26, 0.165, _g(1.0))
			_bb(st, 0.6, FT, -0.165, 0.71, 2.26, 0.165, _g(1.0))
			_bb(st, -0.76, 2.2, -0.175, 0.76, 2.33, 0.175, _g(0.92))
		TRIM_WINDOW:
			_bb(st, -0.71, 0.94, -0.165, -0.6, 2.16, 0.165, _g(1.0))
			_bb(st, 0.6, 0.94, -0.165, 0.71, 2.16, 0.165, _g(1.0))
			_bb(st, -0.76, 2.08, -0.175, 0.76, 2.21, 0.175, _g(0.92))
			_bb(st, -0.82, 0.9, -0.21, 0.82, 1.0, 0.21, _g(1.0, 0.6))
			_bb(st, -0.03, 1.0, -0.05, 0.03, 2.08, 0.05, _g(0.92))
			_bb(st, -0.6, 1.5, -0.05, 0.6, 1.56, 0.05, _g(0.92))
		TRIM_RAIL:
			for px: float in [-C * 0.5 + 0.06, 0.0, C * 0.5 - 0.06]:
				_bb(st, px - 0.06, 0.0, -0.06, px + 0.06, 1.12, 0.06, _g(0.9))
			_bb(st, -C * 0.5, 1.02, -0.08, C * 0.5, 1.12, 0.08, _g(1.0, 1.0))
			_bb(st, -C * 0.5, FT + 0.06, -0.04, C * 0.5, FT + 0.14, 0.04, _g(0.9))
	st.index()
	var m := st.commit()
	_cache[id] = m
	return m


## The trim kinds a piece has (drawn besides its own mesh).
static func trims_of(type: int, look: int) -> Array:
	match type:
		BuildDefs.WALL:
			return [TRIM_WALL] if look != BuildDefs.LOOK_STONE else []
		BuildDefs.WALL_DOOR:
			return [TRIM_WALL, TRIM_DOOR] if look != BuildDefs.LOOK_STONE else [TRIM_DOOR]
		BuildDefs.WALL_WINDOW:
			return [TRIM_WALL, TRIM_WINDOW] if look != BuildDefs.LOOK_STONE else [TRIM_WINDOW]
		BuildDefs.HALF_WALL:
			return [TRIM_RAIL] if look != BuildDefs.LOOK_STONE else []
	return []


# ------------------------------------------------------------------ window glass
static var _pane: ArrayMesh = null
static var _pane_mat: Material = null


## The glass of a wall with window, in the space of that wall. All panes of the ranch are one MultiMesh.
static func pane_mesh() -> ArrayMesh:
	if _pane == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_bb(st, -0.6, 1.0, -0.025, 0.6, 2.08, 0.025, Color.WHITE)
		st.index()
		_pane = st.commit()
	return _pane


## Glass that is pale blue by day and glows warm at night - the same switch the windows in town use
## (toon shader "window_glow": it looks for the glass blue in the colour texture, so the pane gets a
## little flat texture of exactly that blue, made here in code).
static func pane_material() -> Material:
	if _pane_mat == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.60, 0.70, 0.92))
		var m := Toon.tex_mat(ImageTexture.create_from_image(img), Color.WHITE, 0.0)
		if m is ShaderMaterial:
			m = (m as ShaderMaterial).duplicate()
			(m as ShaderMaterial).set_shader_parameter("window_glow", 1.0)
		_pane_mat = m
	return _pane_mat


# ------------------------------------------------------------------ doors and gates (the part that swings)
## The leaf, hinged at its x = 0 edge, reaching towards +x. Grey shades like the pieces: the colour comes
## per copy (all door leaves of the ranch are one MultiMesh, all gate leaves another).
static func leaf_mesh(type: int) -> ArrayMesh:
	var id := "leaf%d" % type
	if _cache.has(id):
		return _cache[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var snow := 1.0 if type == BuildDefs.GATE else 0.0
	var base := _g(1.0, snow)
	var dark := _g(0.78, snow)
	if type == BuildDefs.GATE:
		var w := C - 0.3
		for y: float in [0.3, 0.62, 0.94]:
			_bb(st, 0.0, y - 0.06, -0.03, w, y + 0.06, 0.03, base)
		for x: float in [0.05, w * 0.5, w - 0.05]:
			_bb(st, x - 0.05, 0.16, -0.045, x + 0.05, 1.06, 0.045, dark)
		Props.vc_beam(st, Vector3(0.08, 0.3, 0.05), Vector3(w - 0.08, 0.94, 0.05), 0.07, dark)
	else:
		var w := 1.2
		for i in 3:
			_bb(st, float(i) * w / 3.0 + 0.01, 0.0, -0.03, float(i + 1) * w / 3.0 - 0.01, 2.06, 0.03, base if i != 1 else _g(0.94))
		for y: float in [0.3, 1.75]:
			_bb(st, 0.03, y - 0.07, -0.05, w - 0.03, y + 0.07, 0.05, dark)
		Props.vc_beam(st, Vector3(0.08, 0.38, 0.045), Vector3(w - 0.08, 1.68, 0.045), 0.1, dark)
		_bb(st, w - 0.2, 1.0, -0.09, w - 0.12, 1.08, 0.09, _g(0.3))
	st.index()
	var m := st.commit()
	_cache[id] = m
	return m


# ------------------------------------------------------------------ collision (simple boxes; wedges for roofs and stairs)
static func _box_shape(size: Vector3) -> BoxShape3D:
	var id := "b%s" % size
	if not _shapes.has(id):
		var bs := BoxShape3D.new()
		bs.size = size
		_shapes[id] = bs
	return _shapes[id]


static func _hull(id: String, pts: PackedVector3Array) -> ConvexPolygonShape3D:
	if not _shapes.has(id):
		var s := ConvexPolygonShape3D.new()
		s.points = pts
		_shapes[id] = s
	return _shapes[id]


## Collision of a piece: Array of [Shape3D, local Transform3D]. `ground` = a floor on the ground.
static func piece_shapes(type: int, ground: bool) -> Array:
	var h := C * 0.5
	var rise := BuildDefs.ROOF_RISE
	match type:
		BuildDefs.FLOOR:
			if ground:
				return [[_box_shape(Vector3(C, 0.9, C)), Transform3D(Basis(), Vector3(0, FT - 0.45, 0))]]
			return [[_box_shape(Vector3(C, 0.28, C)), Transform3D(Basis(), Vector3(0, 0, 0))]]
		BuildDefs.ROOF_FLAT:
			return [[_box_shape(Vector3(C, 0.24, C)), Transform3D(Basis(), Vector3(0, FT - 0.12, 0))]]
		BuildDefs.WALL, BuildDefs.WALL_WINDOW:
			return [[_box_shape(Vector3(C, H, 0.26)), Transform3D(Basis(), Vector3(0, H * 0.5, 0))]]
		BuildDefs.WALL_DOOR:
			return [[_box_shape(Vector3(0.88, H, 0.26)), Transform3D(Basis(), Vector3(-1.06, H * 0.5, 0))],
				[_box_shape(Vector3(0.88, H, 0.26)), Transform3D(Basis(), Vector3(1.06, H * 0.5, 0))],
				[_box_shape(Vector3(1.24, H - 2.26, 0.26)), Transform3D(Basis(), Vector3(0, (H + 2.26) * 0.5, 0))]]
		BuildDefs.HALF_WALL:
			return [[_box_shape(Vector3(C, 1.1, 0.16)), Transform3D(Basis(), Vector3(0, 0.55, 0))]]
		BuildDefs.PILLAR:
			return [[_box_shape(Vector3(0.36, H, 0.36)), Transform3D(Basis(), Vector3(0, H * 0.5, 0))]]
		BuildDefs.FENCE:
			return [[_box_shape(Vector3(C, 1.1, 0.14)), Transform3D(Basis(), Vector3(0, 0.55, 0))]]
		BuildDefs.GATE:
			return [[_box_shape(Vector3(0.2, 1.4, 0.2)), Transform3D(Basis(), Vector3(-h, 0.7, 0))],
				[_box_shape(Vector3(0.2, 1.4, 0.2)), Transform3D(Basis(), Vector3(h, 0.7, 0))]]
		BuildDefs.STAIRS:
			# two gentle ramps and the landing between them (see the mesh): 31 and 39 degrees, easy to walk
			var mid := FT + H * 0.5
			return [[_hull("stairs_a", PackedVector3Array([Vector3(0.12, FT - 0.05, h + 0.3), Vector3(1.38, FT - 0.05, h + 0.3), Vector3(0.12, FT - 0.05, -0.5), Vector3(1.38, FT - 0.05, -0.5),
					Vector3(0.12, mid, -0.5), Vector3(1.38, mid, -0.5)])), Transform3D()],
				[_box_shape(Vector3(2.76, 0.3, 1.0)), Transform3D(Basis(), Vector3(0, mid - 0.15, -1.0))],
				[_hull("stairs_b", PackedVector3Array([Vector3(-1.38, mid, -0.5), Vector3(-0.12, mid, -0.5), Vector3(-1.38, mid - 0.3, -0.5), Vector3(-0.12, mid - 0.3, -0.5),
					Vector3(-1.38, FT + H, 1.2), Vector3(-0.12, FT + H, 1.2), Vector3(-1.38, FT + H, h), Vector3(-0.12, FT + H, h),
					Vector3(-1.38, FT + H - 0.3, h), Vector3(-0.12, FT + H - 0.3, h)])), Transform3D()],
				[_box_shape(Vector3(0.1, 1.0, 2.0)), Transform3D(Basis(Vector3.RIGHT, -atan2(H * 0.5, 2.0)), Vector3(0.0, mid + H * 0.25 + 0.5, 0.5))]]
		BuildDefs.ROOF:
			return [[_hull("roof", PackedVector3Array([Vector3(-h, -0.1, h + 0.4), Vector3(h, -0.1, h + 0.4), Vector3(-h, 0, -h), Vector3(h, 0, -h),
				Vector3(-h, rise + 0.1, -h), Vector3(h, rise + 0.1, -h)])), Transform3D()]]
		BuildDefs.ROOF_RIDGE:
			return [[_hull("ridge", PackedVector3Array([Vector3(-h, -0.1, h + 0.3), Vector3(h, -0.1, h + 0.3), Vector3(-h, -0.1, -h - 0.3), Vector3(h, -0.1, -h - 0.3),
				Vector3(-h, rise + 0.1, 0), Vector3(h, rise + 0.1, 0)])), Transform3D()]]
		BuildDefs.ROOF_CORNER:
			return [[_hull("corner", PackedVector3Array([Vector3(-h, -0.1, h + 0.4), Vector3(h + 0.4, -0.1, h + 0.4), Vector3(h + 0.4, -0.1, -h), Vector3(-h, 0, -h),
				Vector3(-h, rise + 0.1, -h)])), Transform3D()]]
	return []


## Collision of a closed door or gate leaf, in the hinge's space.
static func leaf_shape(type: int) -> Array:
	if type == BuildDefs.GATE:
		return [_box_shape(Vector3(C - 0.3, 1.0, 0.1)), Transform3D(Basis(), Vector3((C - 0.3) * 0.5, 0.6, 0))]
	return [_box_shape(Vector3(1.2, 2.06, 0.1)), Transform3D(Basis(), Vector3(0.6, 1.03, 0))]
