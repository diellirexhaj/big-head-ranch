class_name BuildStructs
extends RefCounted
## Build seat: the ready-made ranch structures, made in code as lists of boxes IN THE ORDER A CARPENTER
## PUTS THEM UP (stone sill, posts, top beams, rafters, wall boards, roof, fittings). Showing the first N
## boxes is the building after N parts of the work - so the frame really grows with every hammer blow.
## Local space: the middle of the footprint on the ground, the front (door) faces -z.
## Box = [size, Transform3D, Color]; colour alpha = how much snow lands on it (roofs 1, the rest 0).

const WOOD := Color("#b98a5b", 0.0)
const WOOD_D := Color("#7b5536", 0.0)
const CREAM := Color("#eadab4", 0.0)
const RED := Color("#a8483b", 0.0)
const GREEN := Color("#5c7d68", 0.0)
const LOG := Color("#8f6243", 0.0)
const LOG2 := Color("#7f5639", 0.0)
const STONE := Color("#9d9a93", 0.3)
const STONE2 := Color("#8b8881", 0.3)
const ROOF := Color("#7d4638", 1.0)
const ROOF2 := Color("#8c5244", 1.0)
const SLATE := Color("#5d6b78", 1.0)
const SLATE2 := Color("#687786", 1.0)
const GLASS := Color("#bfe0ea", 0.0)
const TRIM := Color("#f3ead6", 0.0)
const IRON := Color("#3b3a3c", 0.0)

static var _parts: Dictionary = {}
static var _frames: Dictionary = {}
static var _glass: Dictionary = {}       # structure -> its window panes (drawn with the glass that glows at night)
static var _glass_now: Array = []


## What to build: the hut recipe of each structure (the well, stall and carport have their own).
const HUTS := {
	"shed": {"wall_h": 2.2, "rise": 1.1, "wall": WOOD, "wall2": Color("#ad7f52", 0.0), "roof": ROOF, "roof2": ROOF2, "door": [0.0, 1.2, 1.95], "windows": [[1, 0.0]]},
	"coop": {"wall_h": 1.9, "rise": 1.2, "wall": RED, "wall2": Color("#9c4136", 0.0), "roof": SLATE, "roof2": SLATE2, "door": [-1.6, 1.1, 1.7], "windows": [[0, 1.4], [2, 0.0]], "trim": true},
	"stable": {"wall_h": 2.6, "rise": 1.6, "wall": RED, "wall2": Color("#9c4136", 0.0), "roof": SLATE, "roof2": SLATE2, "bays": 3, "trim": true},
	"greenhouse": {"wall_h": 2.0, "rise": 1.2, "glass": true, "door": [0.0, 1.2, 1.9]},
	"cabin": {"wall_h": 2.5, "rise": 1.7, "wall": LOG, "wall2": LOG2, "logs": true, "roof": ROOF, "roof2": ROOF2, "door": [-1.2, 1.2, 2.0], "windows": [[0, 1.5], [1, 0.0], [3, 0.0]], "chimney": true},
}


static func _add(p: Array, sx: float, sy: float, sz: float, x: float, y: float, z: float, col: Color) -> void:
	p.append([Vector3(sx, sy, sz), Transform3D(Basis(), Vector3(x, y, z)), col])


## Box between two corners.
static func _bb(p: Array, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color) -> void:
	if x1 - x0 < 0.004 or y1 - y0 < 0.004 or z1 - z0 < 0.004:
		return
	_add(p, x1 - x0, y1 - y0, z1 - z0, (x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5, col)


static func _beam(p: Array, a: Vector3, b: Vector3, thick: float, col: Color, wide: float = -1.0) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var z := d / l
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	p.append([Vector3(thick if wide < 0.0 else wide, thick, l), Transform3D(Basis(x, y, z), (a + b) * 0.5), col])


## The parts of a structure, in building order. Cached.
static func parts(type_id: String) -> Array:
	if _parts.has(type_id):
		return _parts[type_id]
	var p: Array = []
	_glass_now = []
	var size: Vector2 = BuildDefs.STRUCTS[type_id].size
	if FarmHouseParts.is_house(type_id):   # --- farm seat --- an animal house: yard, hut, troughs (farm_house_parts.gd)
		FarmHouseParts.build(p, type_id)
		_parts[type_id] = p
		_frames[type_id] = FarmHouseParts.frame_count(type_id)
		_glass[type_id] = []
		return p
	match type_id:
		"well":
			_well(p)
		"stall":
			_stall(p, size.x, size.y)
		"garage":
			_carport(p, size.x, size.y)
		_:
			_hut(p, size.x - 0.5, size.y - 0.5, HUTS[type_id])
	_parts[type_id] = p
	_frames[type_id] = _frame_mark
	_glass[type_id] = _glass_now
	return p


## The window glass of a finished structure as one mesh (null when it has no windows): pale blue by day,
## warm at night - the same glass as the windows of the snap-together walls.
static func glass_mesh(type_id: String) -> ArrayMesh:
	parts(type_id)
	var boxes: Array = _glass.get(type_id, [])
	if boxes.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in boxes:
		Props.vc_box(st, b[0], b[1], Color.WHITE)
	st.index()
	return st.commit()


## Where the two beds of the guest cabin stand (local space, on the floor): head against the back wall,
## each with standing room on its left (-x) side - that is where the sleeper gets in.
static func cabin_beds() -> Array:
	return [Vector3(-1.5, 0.1, 1.55), Vector3(0.3, 0.1, 1.55)]


## From a bed's middle to the spot beside it where the sleeper stands (the life seat's bed measures).
const BED_STAND := Vector3(-0.85, 0.0, -0.05)


## How many of the parts are the bare frame (sill, posts, beams, rafters): the "frame" stage ends there.
static func frame_count(type_id: String) -> int:
	parts(type_id)
	return int(_frames.get(type_id, 0))


static var _frame_mark := 0


static func _hut(p: Array, w: float, d: float, cfg: Dictionary) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var wh: float = cfg.wall_h
	var rise: float = cfg.rise
	var glass: bool = cfg.get("glass", false)
	var bays: int = cfg.get("bays", 0)
	var door: Array = cfg.get("door", [])
	var wall: Color = cfg.get("wall", WOOD)
	var wall2: Color = cfg.get("wall2", wall)
	var roof: Color = cfg.get("roof", ROOF)
	var roof2: Color = cfg.get("roof2", roof)
	var frame_col := TRIM if glass or cfg.get("trim", false) else WOOD_D
	# 1 stone sill (the front one leaves the doorway free)
	var dx0 := -99.0
	var dx1 := -99.0
	if not door.is_empty():
		dx0 = float(door[0]) - float(door[1]) * 0.5
		dx1 = float(door[0]) + float(door[1]) * 0.5
	var sill_h := 0.5 if glass else 0.16
	_bb(p, -hw, 0.0, hd - 0.26, hw, sill_h, hd, STONE)
	_bb(p, -hw, 0.0, -hd + 0.26, -hw + 0.26, sill_h, hd - 0.26, STONE2)
	_bb(p, hw - 0.26, 0.0, -hd + 0.26, hw, sill_h, hd - 0.26, STONE2)
	if bays > 0:
		pass
	elif door.is_empty():
		_bb(p, -hw, 0.0, -hd, hw, sill_h, -hd + 0.26, STONE)
	else:
		_bb(p, -hw, 0.0, -hd, dx0, sill_h, -hd + 0.26, STONE)
		_bb(p, dx1, 0.0, -hd, hw, sill_h, -hd + 0.26, STONE)
	# 2 floor
	_bb(p, -hw + 0.26, 0.0, -hd + 0.26, hw - 0.26, 0.1, hd - 0.26, STONE2 if glass or bays > 0 else WOOD)
	# 3 posts: corners first, then along the walls
	var px: Array = [-hw + 0.1, hw - 0.1]
	var n := maxi(1, int(round(w / (1.0 if glass else 1.5))))
	for i in range(1, n):
		px.append(-hw + 0.1 + (w - 0.2) * float(i) / float(n))
	var holes: Array = [[], [], [], []]       # per side (front, right, back, left): [from, to] along the wall
	for wdw: Array in cfg.get("windows", []):
		(holes[int(wdw[0])] as Array).append([float(wdw[1]) - 0.62, float(wdw[1]) + 0.62])
	if not door.is_empty():
		(holes[0] as Array).append([dx0 - 0.05, dx1 + 0.05])
	for x: float in px:
		for z: float in [-hd + 0.1, hd - 0.1]:
			if _in_hole(holes[0 if z < 0.0 else 2], x):
				continue
			_bb(p, x - 0.09, sill_h, z - 0.09, x + 0.09, wh, z + 0.09, frame_col)
	var nz := maxi(1, int(round(d / (1.0 if glass else 1.5))))
	for i in range(1, nz):
		var z := -hd + 0.1 + (d - 0.2) * float(i) / float(nz)
		for x: float in [-hw + 0.1, hw - 0.1]:
			if _in_hole(holes[3 if x < 0.0 else 1], z):
				continue
			_bb(p, x - 0.09, sill_h, z - 0.09, x + 0.09, wh, z + 0.09, frame_col)
	if not door.is_empty():
		_bb(p, dx0 - 0.1, 0.0, -hd + 0.02, dx0, float(door[2]) + 0.1, -hd + 0.2, frame_col)
		_bb(p, dx1, 0.0, -hd + 0.02, dx1 + 0.1, float(door[2]) + 0.1, -hd + 0.2, frame_col)
		_bb(p, dx0 - 0.1, float(door[2]), -hd + 0.02, dx1 + 0.1, float(door[2]) + 0.12, -hd + 0.2, frame_col)
	# 4 top beams
	_bb(p, -hw - 0.05, wh, -hd, hw + 0.05, wh + 0.14, -hd + 0.2, frame_col)
	_bb(p, -hw - 0.05, wh, hd - 0.2, hw + 0.05, wh + 0.14, hd, frame_col)
	_bb(p, -hw, wh, -hd + 0.2, -hw + 0.2, wh + 0.14, hd - 0.2, frame_col)
	_bb(p, hw - 0.2, wh, -hd + 0.2, hw, wh + 0.14, hd - 0.2, frame_col)
	# 5 ridge beam and rafters
	var top := wh + 0.14 + rise
	_bb(p, -hw - 0.3, top - 0.16, -0.08, hw + 0.3, top, 0.08, frame_col)
	var nr := maxi(2, int(round(w / 1.1)))
	for i in nr + 1:
		var x := -hw + 0.08 + (w - 0.16) * float(i) / float(nr)
		for sgn: float in [-1.0, 1.0]:
			_beam(p, Vector3(x, wh + 0.1, sgn * (hd + 0.3)), Vector3(x, top - 0.06, 0.0), 0.11, frame_col)
	_frame_mark = p.size()
	# 6 walls
	var back_open: Array = []
	var front_open: Array = []
	var left_open: Array = []
	var right_open: Array = []
	if not door.is_empty():
		front_open.append([dx0 + hw, dx1 + hw, 0.0, float(door[2])])
	for wdw: Array in cfg.get("windows", []):
		var side := int(wdw[0])
		var along := (w if side % 2 == 0 else d) * 0.5 + float(wdw[1])
		var o := [along - 0.5, along + 0.5, wh * 0.42, wh * 0.82]
		[front_open, right_open, back_open, left_open][side].append(o)
	var y0 := sill_h
	if glass:
		_glass_wall(p, Vector3(-hw, 0, -hd + 0.1), Vector3(1, 0, 0), w, y0, wh, front_open)
		_glass_wall(p, Vector3(-hw, 0, hd - 0.1), Vector3(1, 0, 0), w, y0, wh, back_open)
		_glass_wall(p, Vector3(-hw + 0.1, 0, -hd), Vector3(0, 0, 1), d, y0, wh, left_open)
		_glass_wall(p, Vector3(hw - 0.1, 0, -hd), Vector3(0, 0, 1), d, y0, wh, right_open)
	else:
		var logs: bool = cfg.get("logs", false)
		if bays > 0:
			# open front: low doors in each bay, a board above
			for b in bays:
				var bx0 := -hw + 0.2 + (w - 0.4) * float(b) / float(bays)
				var bx1 := -hw + 0.2 + (w - 0.4) * float(b + 1) / float(bays)
				_bb(p, bx0 + 0.12, 0.12, -hd + 0.06, bx1 - 0.12, 1.15, -hd + 0.14, wall2)
				_bb(p, bx0 + 0.12, 1.15, -hd + 0.04, bx1 - 0.12, 1.25, -hd + 0.16, TRIM)
				_beam(p, Vector3(bx0 + 0.16, 0.2, -hd + 0.03), Vector3(bx1 - 0.16, 1.1, -hd + 0.03), 0.04, TRIM, 0.12)
				_beam(p, Vector3(bx0 + 0.16, 1.1, -hd + 0.03), Vector3(bx1 - 0.16, 0.2, -hd + 0.03), 0.04, TRIM, 0.12)
			_bb(p, -hw, wh - 0.5, -hd + 0.04, hw, wh, -hd + 0.14, wall)
		else:
			_wall(p, Vector3(-hw, 0, -hd + 0.1), Vector3(1, 0, 0), w, y0, wh, front_open, wall, wall2, logs)
		_wall(p, Vector3(-hw, 0, hd - 0.1), Vector3(1, 0, 0), w, y0, wh, back_open, wall, wall2, logs)
		_wall(p, Vector3(-hw + 0.1, 0, -hd), Vector3(0, 0, 1), d, y0, wh, left_open, wall, wall2, logs)
		_wall(p, Vector3(hw - 0.1, 0, -hd), Vector3(0, 0, 1), d, y0, wh, right_open, wall, wall2, logs)
		if bays > 0:
			for b in range(1, bays):
				var bx := -hw + 0.2 + (w - 0.4) * float(b) / float(bays)
				_bb(p, bx - 0.05, 0.1, -hd + 0.2, bx + 0.05, 1.5, hd - 0.2, wall2)
	# 7 gable ends: boards that get shorter towards the ridge
	# (each board is as wide as the roof line at its lower edge, so no chink of sky shows from inside; the
	# corners that poke up a little are inside the thickness of the roof)
	var steps := 12
	for i in steps:
		var ya := wh + 0.14 + rise * float(i) / float(steps)
		var yb := wh + 0.14 + rise * float(i + 1) / float(steps)
		var half := maxf(0.06, (hd + 0.02) * (1.0 - float(i) / float(steps)))
		for sx: float in [-hw + 0.1, hw - 0.1]:
			_bb(p, sx - 0.05, ya, -half, sx + 0.05, yb, half, GLASS if glass else (wall if (i / 2) % 2 == 0 else wall2))
	# 8 roof, row by row from the eaves up
	var rows := maxi(3, int(round(d * 0.5 / 0.7)))
	var e0 := Vector3(0, wh + 0.06, hd + 0.38)
	var e1 := Vector3(0, top + 0.02, 0.0)
	var dir := (e1 - e0)
	var l := dir.length()
	dir /= l
	var nrm := Vector3(0, -dir.z, dir.y)
	for i in rows:
		for sgn: float in [1.0, -1.0]:
			var a := e0 + dir * l * float(i) / float(rows) + nrm * (0.1 + 0.015 * float(i % 2))
			var b := e0 + dir * (l * float(i + 1) / float(rows) + 0.05) + nrm * (0.1 + 0.015 * float(i % 2))
			a.z *= sgn
			b.z *= sgn
			var col := (GLASS if glass else (roof if i % 2 == 0 else roof2))
			if glass:
				col.a = 0.4
			_beam(p, a, b, 0.07, col, w + 0.7)
	_bb(p, -hw - 0.38, top + 0.04, -0.14, hw + 0.38, top + 0.2, 0.14, frame_col if glass else roof.darkened(0.18))
	# 9 fittings
	if not door.is_empty() and not glass:
		# the door stands open, swung outwards
		var hinge := Vector3(dx0, 0.0, -hd + 0.05)
		var swing := Basis(Vector3.UP, deg_to_rad(105.0))
		var dw := float(door[1])
		var dh := float(door[2])
		p.append([Vector3(dw, dh - 0.06, 0.06), Transform3D(swing, hinge + swing * Vector3(dw * 0.5, dh * 0.5, 0)), WOOD_D if not cfg.get("trim", false) else TRIM])
	for wdw: Array in cfg.get("windows", []):
		var side := int(wdw[0])
		var off := float(wdw[1])
		var gy0 := wh * 0.42
		var gy1 := wh * 0.82
		match side:
			0:
				_bb(_glass_now, off - 0.5, gy0, -hd + 0.08, off + 0.5, gy1, -hd + 0.12, GLASS)
				_bb(p, off - 0.58, gy0 - 0.08, -hd + 0.0, off + 0.58, gy0, -hd + 0.2, TRIM)
			2:
				_bb(_glass_now, off - 0.5, gy0, hd - 0.12, off + 0.5, gy1, hd - 0.08, GLASS)
				_bb(p, off - 0.58, gy0 - 0.08, hd - 0.2, off + 0.58, gy0, hd, TRIM)
			1:
				_bb(_glass_now, hw - 0.12, gy0, off - 0.5, hw - 0.08, gy1, off + 0.5, GLASS)
				_bb(p, hw - 0.2, gy0 - 0.08, off - 0.58, hw, gy0, off + 0.58, TRIM)
			3:
				_bb(_glass_now, -hw + 0.08, gy0, off - 0.5, -hw + 0.12, gy1, off + 0.5, GLASS)
				_bb(p, -hw, gy0 - 0.08, off - 0.58, -hw + 0.2, gy0, off + 0.58, TRIM)
	if cfg.get("chimney", false):
		for i in 7:
			_bb(p, hw - 1.3, float(i) * 0.7, hd - 1.1, hw - 0.5, float(i + 1) * 0.7 - 0.02, hd - 0.3, STONE if i % 2 == 0 else STONE2)
		_bb(p, hw - 1.38, 4.86, hd - 1.18, hw - 0.42, 4.98, hd - 0.22, Color(STONE2.r, STONE2.g, STONE2.b, 1.0))
		# two beds along the back wall: frame, mattress, quilt, pillow
		for bp: Vector3 in cabin_beds():
			_bb(p, bp.x - 0.5, 0.1, bp.z - 1.0, bp.x + 0.5, 0.44, bp.z + 1.0, WOOD_D)
			_bb(p, bp.x - 0.5, 0.44, bp.z + 0.9, bp.x + 0.5, 1.0, bp.z + 1.0, WOOD_D)
			_bb(p, bp.x - 0.5, 0.44, bp.z - 1.0, bp.x + 0.5, 0.74, bp.z - 0.92, WOOD_D)
			_bb(p, bp.x - 0.44, 0.44, bp.z - 0.92, bp.x + 0.44, 0.6, bp.z + 0.9, TRIM)
			_bb(p, bp.x - 0.46, 0.54, bp.z - 0.92, bp.x + 0.46, 0.65, bp.z + 0.3, RED if bp.x < 0.0 else GREEN)
			_bb(p, bp.x - 0.3, 0.6, bp.z + 0.48, bp.x + 0.3, 0.72, bp.z + 0.84, CREAM)


static func _in_hole(holes: Array, at: float) -> bool:
	for h: Array in holes:
		if at > float(h[0]) and at < float(h[1]):
			return true
	return false


## One wall from `from` along `dir` (x or z axis), `len` metres: boards (or logs) with openings left free.
## openings: [from metre, to metre, bottom, top].
static func _wall(p: Array, from: Vector3, dir: Vector3, length: float, y0: float, y1: float, openings: Array, col: Color, col2: Color, logs: bool) -> void:
	var along_x := absf(dir.x) > 0.5
	if logs:
		var rows := int(ceil((y1 - y0) / 0.3))
		for i in rows:
			var a := y0 + float(i) * 0.3
			var b := minf(y1, a + 0.28)
			var cuts: Array = [[0.0, length]]
			for o: Array in openings:
				if b > float(o[2]) + 0.01 and a < float(o[3]) - 0.01:
					var nxt: Array = []
					for c: Array in cuts:
						if float(o[0]) > float(c[0]):
							nxt.append([float(c[0]), minf(float(c[1]), float(o[0]))])
						if float(o[1]) < float(c[1]):
							nxt.append([maxf(float(c[0]), float(o[1])), float(c[1])])
					cuts = nxt
			for c: Array in cuts:
				if float(c[1]) - float(c[0]) < 0.02:
					continue
				var m := (float(c[0]) + float(c[1])) * 0.5
				var ln := float(c[1]) - float(c[0])
				var pos := from + dir * m + Vector3(0, (a + b) * 0.5, 0)
				p.append([Vector3(ln, b - a, 0.24) if along_x else Vector3(0.24, b - a, ln), Transform3D(Basis(), pos), col if i % 2 == 0 else col2])
		return
	var n := int(ceil(length / 0.5))
	for i in n:
		var s0 := float(i) * 0.5
		var s1 := minf(length, s0 + 0.5)
		var spans: Array = [[y0, y1]]
		for o: Array in openings:
			if s1 > float(o[0]) + 0.01 and s0 < float(o[1]) - 0.01:
				var nxt: Array = []
				for c: Array in spans:
					if float(o[2]) > float(c[0]) + 0.02:
						nxt.append([float(c[0]), minf(float(c[1]), float(o[2]))])
					if float(o[3]) < float(c[1]) - 0.02:
						nxt.append([maxf(float(c[0]), float(o[3])), float(c[1])])
				spans = nxt
		for c: Array in spans:
			var pos := from + dir * ((s0 + s1) * 0.5) + Vector3(0, (float(c[0]) + float(c[1])) * 0.5, 0)
			var hgt := float(c[1]) - float(c[0])
			p.append([Vector3(s1 - s0 - 0.02, hgt, 0.08) if along_x else Vector3(0.08, hgt, s1 - s0 - 0.02), Transform3D(Basis(), pos), col if i % 2 == 0 else col2])


static func _glass_wall(p: Array, from: Vector3, dir: Vector3, length: float, y0: float, y1: float, openings: Array) -> void:
	var along_x := absf(dir.x) > 0.5
	var n := maxi(1, int(round(length / 1.0)))
	for i in n:
		var s0 := length * float(i) / float(n)
		var s1 := length * float(i + 1) / float(n)
		var skip := false
		for o: Array in openings:
			if (s0 + s1) * 0.5 > float(o[0]) and (s0 + s1) * 0.5 < float(o[1]):
				skip = true
		if skip:
			continue
		var pos := from + dir * ((s0 + s1) * 0.5) + Vector3(0, (y0 + y1) * 0.5, 0)
		p.append([Vector3(s1 - s0 - 0.16, y1 - y0, 0.03) if along_x else Vector3(0.03, y1 - y0, s1 - s0 - 0.16), Transform3D(Basis(), pos), GLASS])
		var bar := from + dir * ((s0 + s1) * 0.5) + Vector3(0, y0 + (y1 - y0) * 0.55, 0)
		p.append([Vector3(s1 - s0 - 0.16, 0.05, 0.06) if along_x else Vector3(0.06, 0.05, s1 - s0 - 0.16), Transform3D(Basis(), bar), TRIM])


static func _well(p: Array) -> void:
	# ring of stones, row by row
	for row in 3:
		for i in 8:
			var a := (float(i) + (0.5 if row % 2 == 1 else 0.0)) * TAU / 8.0
			var c := Vector3(cos(a) * 0.82, 0.16 + float(row) * 0.3, sin(a) * 0.82)
			p.append([Vector3(0.62, 0.28, 0.34), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), c), STONE if (i + row) % 2 == 0 else STONE2])
	_frame_mark = p.size()
	p.append([Vector3(1.3, 0.06, 1.3), Transform3D(Basis(), Vector3(0, 0.5, 0)), Color("#3f5f7a", 0.0)])
	for sx: float in [-0.95, 0.95]:
		_bb(p, sx - 0.08, 0.0, -0.08, sx + 0.08, 2.3, 0.08, WOOD_D)
	_bb(p, -1.05, 1.62, -0.05, 1.05, 1.72, 0.05, WOOD)
	_bb(p, 1.03, 1.5, -0.04, 1.11, 1.84, 0.04, IRON)
	_bb(p, 1.07, 1.78, -0.04, 1.32, 1.86, 0.04, IRON)
	_bb(p, -0.02, 1.0, -0.02, 0.02, 1.62, 0.02, CREAM)
	_bb(p, -0.16, 0.74, -0.16, 0.16, 1.02, 0.16, WOOD)
	for sgn: float in [-1.0, 1.0]:
		_beam(p, Vector3(0, 2.28, sgn * 0.95), Vector3(0, 2.9, 0.0), 0.07, ROOF if sgn > 0.0 else ROOF2, 2.5)
	_bb(p, -1.28, 2.88, -0.08, 1.28, 3.0, 0.08, ROOF.darkened(0.18))


static func _stall(p: Array, w: float, d: float) -> void:
	var hw := w * 0.5 - 0.2
	var hd := d * 0.5 - 0.3
	for x: float in [-hw, hw]:
		_bb(p, x - 0.08, 0.0, hd - 0.08, x + 0.08, 2.1, hd + 0.08, WOOD_D)
		_bb(p, x - 0.08, 0.0, -hd - 0.08, x + 0.08, 2.5, -hd + 0.08, WOOD_D)
	_bb(p, -hw, 2.02, hd - 0.06, hw, 2.14, hd + 0.06, WOOD_D)
	_bb(p, -hw, 2.42, -hd - 0.06, hw, 2.54, -hd + 0.06, WOOD_D)
	for x: float in [-hw, 0.0, hw]:
		_beam(p, Vector3(x, 2.6, -hd - 0.5), Vector3(x, 2.1, hd + 0.3), 0.08, WOOD_D)
	_frame_mark = p.size()
	# back wall, counter, shelf
	_wall(p, Vector3(-hw, 0, hd), Vector3(1, 0, 0), hw * 2.0, 0.0, 2.0, [], WOOD, Color("#ad7f52", 0.0), false)
	_bb(p, -hw, 0.0, -hd - 0.1, hw, 0.92, -hd + 0.1, WOOD)
	_bb(p, -hw - 0.12, 0.92, -hd - 0.3, hw + 0.12, 1.0, -hd + 0.42, CREAM)
	_bb(p, -hw + 0.1, 1.2, hd - 0.4, hw - 0.1, 1.26, hd - 0.06, WOOD_D)
	# striped awning, strip by strip
	var n := 6
	for i in n:
		var x0 := -hw - 0.25 + (hw * 2.0 + 0.5) * float(i) / float(n)
		var x1 := -hw - 0.25 + (hw * 2.0 + 0.5) * float(i + 1) / float(n)
		var col := Color("#b0483a", 1.0) if i % 2 == 0 else Color("#f1e4c4", 1.0)
		_beam(p, Vector3((x0 + x1) * 0.5, 2.68, -hd - 0.62), Vector3((x0 + x1) * 0.5, 2.16, hd + 0.36), 0.05, col, x1 - x0)
	# a few crates of produce on the counter
	_bb(p, -hw + 0.2, 1.0, -hd - 0.16, -hw + 0.8, 1.26, -hd + 0.3, WOOD_D)
	_bb(p, -hw + 0.26, 1.22, -hd - 0.1, -hw + 0.74, 1.32, -hd + 0.24, Color("#d9822b", 0.0))
	_bb(p, hw - 0.8, 1.0, -hd - 0.16, hw - 0.2, 1.26, -hd + 0.3, WOOD_D)
	_bb(p, hw - 0.74, 1.22, -hd - 0.1, hw - 0.26, 1.32, -hd + 0.24, Color("#7fa35a", 0.0))


static func _carport(p: Array, w: float, d: float) -> void:
	var hw := w * 0.5 - 0.3
	var hd := d * 0.5 - 0.3
	for z: float in [-hd, 0.0, hd]:
		for x: float in [-hw, hw]:
			_bb(p, x - 0.2, 0.0, z - 0.2, x + 0.2, 0.3, z + 0.2, STONE)
			_bb(p, x - 0.1, 0.3, z - 0.1, x + 0.1, 2.9 if x < 0.0 else 2.5, z + 0.1, WOOD_D)
	_bb(p, -hw - 0.1, 2.9, -hd - 0.3, -hw + 0.1, 3.04, hd + 0.3, WOOD_D)
	_bb(p, hw - 0.1, 2.5, -hd - 0.3, hw + 0.1, 2.64, hd + 0.3, WOOD_D)
	var nr := 6
	for i in nr + 1:
		var z := -hd - 0.2 + (hd * 2.0 + 0.4) * float(i) / float(nr)
		_beam(p, Vector3(-hw - 0.5, 3.16, z), Vector3(hw + 0.5, 2.68, z), 0.1, WOOD_D)
	for x: float in [-hw, hw]:
		for z: float in [-hd, hd]:
			var top := 2.9 if x < 0.0 else 2.5
			_beam(p, Vector3(x, top - 0.7, z), Vector3(x, top, z + (0.7 if z < 0.0 else -0.7)), 0.07, WOOD_D)
	_frame_mark = p.size()
	# roof boards, strip by strip
	var rows := 9
	for i in rows:
		var z0 := -hd - 0.45 + (hd * 2.0 + 0.9) * float(i) / float(rows)
		var z1 := -hd - 0.45 + (hd * 2.0 + 0.9) * float(i + 1) / float(rows)
		_beam(p, Vector3(-hw - 0.6, 3.28, (z0 + z1) * 0.5), Vector3(hw + 0.6, 2.78, (z0 + z1) * 0.5), 0.06, SLATE if i % 2 == 0 else SLATE2, z1 - z0 - 0.02)
	# a low back wall keeps the wind out
	_wall(p, Vector3(-hw, 0, hd), Vector3(1, 0, 0), hw * 2.0, 0.0, 1.3, [], WOOD, Color("#ad7f52", 0.0), false)


# ------------------------------------------------------------------ meshes
## The structure with the first `count` parts put up.
static func mesh(type_id: String, count: int) -> ArrayMesh:
	var all := parts(type_id)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in mini(count, all.size()):
		var b: Array = all[i]
		Props.vc_box(st, b[0], b[1], b[2])
	if count <= 0:
		return null
	st.index()
	return st.commit()


## Stakes and string round the footprint and a little sign: the marked-out site.
static func marker_mesh(type_id: String) -> ArrayMesh:
	var size: Vector2 = BuildDefs.STRUCTS[type_id].size
	var hw := size.x * 0.5
	var hd := size.y * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stake := Color("#c9a273", 0.0)
	var cs: Array = [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(hw, 0, hd), Vector3(-hw, 0, hd)]
	for i in 4:
		var c: Vector3 = cs[i]
		Props.vc_box(st, Vector3(0.09, 0.75, 0.09), Transform3D(Basis(), c + Vector3(0, 0.3, 0)), stake)
		Props.vc_beam(st, c + Vector3(0, 0.6, 0), (cs[(i + 1) % 4] as Vector3) + Vector3(0, 0.6, 0), 0.025, Color("#d9962b", 0.0))
	# sign by the front left stake
	var sp := Vector3(-hw + 0.5, 0, -hd - 0.35)
	Props.vc_box(st, Vector3(0.08, 1.1, 0.08), Transform3D(Basis(), sp + Vector3(0, 0.55, 0)), stake)
	Props.vc_box(st, Vector3(0.8, 0.5, 0.05), Transform3D(Basis(), sp + Vector3(0, 1.1, -0.05)), Color("#f6ecda", 0.0))
	Props.vc_box(st, Vector3(0.6, 0.06, 0.02), Transform3D(Basis(), sp + Vector3(0, 1.2, -0.085)), Color("#3b2a20", 0.0))
	Props.vc_box(st, Vector3(0.44, 0.05, 0.02), Transform3D(Basis(), sp + Vector3(-0.08, 1.05, -0.085)), Color("#3b2a20", 0.0))
	st.index()
	return st.commit()


## Collision of a FINISHED structure: Array of [size, local Transform3D] boxes.
static func solids(type_id: String) -> Array:
	var size: Vector2 = BuildDefs.STRUCTS[type_id].size
	var out: Array = []
	if FarmHouseParts.is_house(type_id):   # --- farm seat --- fence, hut walls and troughs, the gateway stays open
		return FarmHouseParts.solids(type_id)
	match type_id:
		"well":
			out.append([Vector3(1.9, 1.0, 1.9), Transform3D(Basis(), Vector3(0, 0.5, 0))])
		"stall":
			var hw := size.x * 0.5 - 0.2
			var hd := size.y * 0.5 - 0.3
			out.append([Vector3(hw * 2.0 + 0.2, 1.0, 0.7), Transform3D(Basis(), Vector3(0, 0.5, -hd))])
			out.append([Vector3(hw * 2.0, 2.0, 0.16), Transform3D(Basis(), Vector3(0, 1.0, hd))])
		"garage":
			var hw := size.x * 0.5 - 0.3
			var hd := size.y * 0.5 - 0.3
			for z: float in [-hd, 0.0, hd]:
				for x: float in [-hw, hw]:
					out.append([Vector3(0.36, 2.6, 0.36), Transform3D(Basis(), Vector3(x, 1.3, z))])
			out.append([Vector3(hw * 2.0, 1.3, 0.16), Transform3D(Basis(), Vector3(0, 0.65, hd))])
		_:
			var cfg: Dictionary = HUTS[type_id]
			var w := size.x - 0.5
			var d := size.y - 0.5
			var hw := w * 0.5
			var hd := d * 0.5
			var wh: float = cfg.wall_h
			out.append([Vector3(w, wh, 0.2), Transform3D(Basis(), Vector3(0, wh * 0.5, hd - 0.1))])
			out.append([Vector3(0.2, wh, d), Transform3D(Basis(), Vector3(-hw + 0.1, wh * 0.5, 0))])
			out.append([Vector3(0.2, wh, d), Transform3D(Basis(), Vector3(hw - 0.1, wh * 0.5, 0))])
			var door: Array = cfg.get("door", [])
			if int(cfg.get("bays", 0)) > 0:
				var bays := int(cfg.bays)
				for b in range(1, bays):
					var bx := -hw + 0.2 + (w - 0.4) * float(b) / float(bays)
					out.append([Vector3(0.14, 1.5, d - 0.4), Transform3D(Basis(), Vector3(bx, 0.75, 0))])
			elif door.is_empty():
				out.append([Vector3(w, wh, 0.2), Transform3D(Basis(), Vector3(0, wh * 0.5, -hd + 0.1))])
			else:
				var dx0 := float(door[0]) - float(door[1]) * 0.5
				var dx1 := float(door[0]) + float(door[1]) * 0.5
				out.append([Vector3(dx0 + hw, wh, 0.2), Transform3D(Basis(), Vector3((dx0 - hw) * 0.5, wh * 0.5, -hd + 0.1))])
				out.append([Vector3(hw - dx1, wh, 0.2), Transform3D(Basis(), Vector3((dx1 + hw) * 0.5, wh * 0.5, -hd + 0.1))])
				out.append([Vector3(dx1 - dx0, wh - float(door[2]), 0.2), Transform3D(Basis(), Vector3(float(door[0]), (wh + float(door[2])) * 0.5, -hd + 0.1))])
	return out
