class_name FarmHouseParts
extends RefCounted
## Farm seat: what an animal house looks like. One house = one staged structure of the build seat: a fenced yard
## with a gate, a hut at the back, a feed trough, a water trough, (birds) a nest box and a sign post.
## The boxes are listed IN THE ORDER THEY ARE PUT UP, like every structure in build_structs.gd, so the house
## grows with every hammer blow. Local space: the middle of the footprint on the ground, the gate faces -z.
## These are code-made stand-ins (docs/full/ART_MANIFEST.md): an art model can take their place later.

const FENCE_IN := 0.3          # the fence stands this far inside the footprint
const FENCE_H := 1.15
const GATE_W := 1.5

const POST := Color("#7b5536", 0.0)
const RAIL := Color("#b98a5b", 0.0)
const RAIL2 := Color("#a97c50", 0.0)
const BOARD := Color("#c59a68", 0.0)
const STRAW := Color("#e2c46a", 0.0)
const TIN := Color("#8b9aa5", 0.2)
const SIGN := Color("#f6ecda", 0.0)
const INK := Color("#3b2a20", 0.0)

## Structure id -> how it is laid out. hut = [x middle, width, depth, wall height, roof rise, floor height].
## style: "coop" (closed, on legs, ramp, nest box), "sty" (low, half open), "shed" (open front, lean-to roof).
const LAY := {
	"hen_house": {"hut": [0.0, 3.4, 2.6, 1.5, 0.9, 0.45], "style": "coop", "wall": Color("#a8483b", 0.0), "wall2": Color("#9c4136", 0.0), "roof": Color("#5d6b78", 1.0), "roof2": Color("#687786", 1.0), "slats": true},
	"pig_house": {"hut": [0.0, 4.4, 2.8, 1.3, 0.7, 0.0], "style": "sty", "wall": Color("#b98a5b", 0.0), "wall2": Color("#ad7f52", 0.0), "roof": Color("#7d4638", 1.0), "roof2": Color("#8c5244", 1.0), "mud": true},
	"stock_shed": {"hut": [0.0, 6.4, 3.4, 2.1, 0.8, 0.0], "style": "shed", "wall": Color("#5c7d68", 0.0), "wall2": Color("#547360", 0.0), "roof": Color("#7d4638", 1.0), "roof2": Color("#8c5244", 1.0)},
	"cow_shed": {"hut": [0.0, 9.6, 4.2, 2.6, 1.0, 0.0], "style": "shed", "wall": Color("#a8483b", 0.0), "wall2": Color("#9c4136", 0.0), "roof": Color("#5d6b78", 1.0), "roof2": Color("#687786", 1.0), "bays": 3},
}

static var _frame := {}


static func is_house(type_id: String) -> bool:
	return LAY.has(type_id)


static func size_of(type_id: String) -> Vector2:
	return BuildDefs.STRUCTS[type_id].size if BuildDefs.STRUCTS.has(type_id) else Vector2(9, 9)


## Where things are inside a house, in its local space (x right, z back, the gate at -z):
## yard = Rect2 the animals walk in, feed / water / nest / sign / gate = Vector2 spots, hut = Rect2.
static func spots(type_id: String) -> Dictionary:
	var size := size_of(type_id)
	var hw := size.x * 0.5 - FENCE_IN
	var hd := size.y * 0.5 - FENCE_IN
	var h: Array = LAY[type_id].hut
	var hut := Rect2(float(h[0]) - float(h[1]) * 0.5, hd - 0.25 - float(h[2]), float(h[1]), float(h[2]))
	# the animals keep off the strips along the side fences, where the troughs stand
	var yard := Rect2(-hw + 1.25, -hd + 0.35, hw * 2.0 - 2.5, hut.position.y - 0.45 - (-hd + 0.35))
	return {
		"yard": yard, "hut": hut,
		"feed": Vector2(-hw + 0.75, -hd + 2.6), "water": Vector2(hw - 0.75, -hd + 2.6),
		"nest": Vector2(hut.position.x - 0.42, hut.position.y + 0.75),
		"gate": Vector2(0.0, -hd), "sign": Vector2(-GATE_W * 0.5 - 1.1, -hd - 0.3),
	}


static func frame_count(type_id: String) -> int:
	return int(_frame.get(type_id, 0))


## The art seat's staged models (assets/models/full/art/<house>_stage1..3.glb, same frame and spots as below).
## When they are there, FarmYard draws them and the build seat's own boxes stay empty (only the steps count).
const ART_DIR := "res://assets/models/full/art/"
const ART_STEPS := 24


static func art_path(type_id: String, stage: int) -> String:
	return "%s%s_stage%d.glb" % [ART_DIR, type_id, stage]


static func art_ok(type_id: String) -> bool:
	return ResourceLoader.exists(art_path(type_id, 1)) and ResourceLoader.exists(art_path(type_id, 3))


## Which art stage a site shows: 0 = only marked out, 1 = frame, 2 = walls and rails, 3 = finished.
static func art_stage(s: Dictionary) -> int:
	if BuildExt.site_done(s):
		return 3
	var w := int(s.get("w", 0))
	if w <= 0:
		return 0
	var work := maxi(1, int(BuildDefs.STRUCTS.get(String(s.get("t", "")), {}).get("work", 1)))
	return 1 if float(w) / float(work) < 0.5 else 2


## The boxes of a house in building order: [size, Transform3D, Color] like BuildStructs.parts().
static func build(p: Array, type_id: String) -> void:
	if art_ok(type_id):
		# the look comes from the art seat's stage models (FarmYard); these empty steps only pace the hammering
		for i in ART_STEPS:
			p.append([Vector3(0.001, 0.001, 0.001), Transform3D(Basis(), Vector3(0, -2.0, 0)), Color(0, 0, 0, 0)])
		_frame[type_id] = 12
		return
	var size := size_of(type_id)
	var cfg: Dictionary = LAY[type_id]
	var sp := spots(type_id)
	var hw := size.x * 0.5 - FENCE_IN
	var hd := size.y * 0.5 - FENCE_IN
	var hut: Rect2 = sp.hut
	var h: Array = cfg.hut
	var wall_h := float(h[3])
	var rise := float(h[4])
	var floor_y := float(h[5])
	var style := String(cfg.style)
	# 1 fence posts (corners first), the gate posts taller
	var gx0 := -GATE_W * 0.5
	var gx1 := GATE_W * 0.5
	for c: Vector2 in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
		_bb(p, c.x - 0.08, 0.0, c.y - 0.08, c.x + 0.08, FENCE_H + 0.1, c.y + 0.08, POST)
	for gx: float in [gx0 - 0.09, gx1 + 0.09]:
		_bb(p, gx - 0.09, 0.0, -hd - 0.09, gx + 0.09, FENCE_H + 0.45, -hd + 0.09, POST)
	var nx := maxi(2, int(round(hw * 2.0 / 1.5)))
	for i in range(1, nx):
		var x := -hw + hw * 2.0 * float(i) / float(nx)
		if x < gx0 - 0.4 or x > gx1 + 0.4:
			_bb(p, x - 0.06, 0.0, -hd - 0.06, x + 0.06, FENCE_H, -hd + 0.06, POST)
		_bb(p, x - 0.06, 0.0, hd - 0.06, x + 0.06, FENCE_H, hd + 0.06, POST)
	var nz := maxi(2, int(round(hd * 2.0 / 1.5)))
	for i in range(1, nz):
		var z := -hd + hd * 2.0 * float(i) / float(nz)
		for x: float in [-hw, hw]:
			_bb(p, x - 0.06, 0.0, z - 0.06, x + 0.06, FENCE_H, z + 0.06, POST)
	# 2 rails (birds get a kick board and close slats so the run looks tight)
	var rails: Array = [0.34, 0.68, 1.02]
	for i in rails.size():
		var y := float(rails[i])
		var col := RAIL if i % 2 == 0 else RAIL2
		_bb(p, -hw, y - 0.045, -hd - 0.03, gx0 - 0.18, y + 0.045, -hd + 0.03, col)
		_bb(p, gx1 + 0.18, y - 0.045, -hd - 0.03, hw, y + 0.045, -hd + 0.03, col)
		_bb(p, -hw, y - 0.045, hd - 0.03, hw, y + 0.045, hd + 0.03, col)
		_bb(p, -hw - 0.03, y - 0.045, -hd, -hw + 0.03, y + 0.045, hd, col)
		_bb(p, hw - 0.03, y - 0.045, -hd, hw + 0.03, y + 0.045, hd, col)
	if cfg.get("slats", false):
		_bb(p, -hw, 0.0, -hd - 0.025, gx0 - 0.18, 0.26, -hd + 0.025, BOARD)
		_bb(p, gx1 + 0.18, 0.0, -hd - 0.025, hw, 0.26, -hd + 0.025, BOARD)
		_bb(p, -hw, 0.0, hd - 0.025, hw, 0.26, hd + 0.025, BOARD)
		_bb(p, -hw - 0.025, 0.0, -hd, -hw + 0.025, 0.26, hd, BOARD)
		_bb(p, hw - 0.025, 0.0, -hd, hw + 0.025, 0.26, hd, BOARD)
	# 3 the hut's frame: legs or sill, corner posts, top beams, rafters
	var x0 := hut.position.x
	var x1 := hut.end.x
	var z0 := hut.position.y
	var z1 := hut.end.y
	var top := floor_y + wall_h
	if floor_y > 0.05:
		for c: Vector2 in [Vector2(x0 + 0.1, z0 + 0.1), Vector2(x1 - 0.1, z0 + 0.1), Vector2(x1 - 0.1, z1 - 0.1), Vector2(x0 + 0.1, z1 - 0.1)]:
			_bb(p, c.x - 0.09, 0.0, c.y - 0.09, c.x + 0.09, floor_y, c.y + 0.09, POST)
		_bb(p, x0, floor_y - 0.08, z0, x1, floor_y, z1, BOARD)
	else:
		_bb(p, x0, 0.0, z1 - 0.2, x1, 0.14, z1, BuildStructs.STONE)
		_bb(p, x0, 0.0, z0, x0 + 0.2, 0.14, z1 - 0.2, BuildStructs.STONE2)
		_bb(p, x1 - 0.2, 0.0, z0, x1, 0.14, z1 - 0.2, BuildStructs.STONE2)
	var bays := int(cfg.get("bays", 1))
	for i in bays + 1:
		var x := x0 + 0.09 + (x1 - x0 - 0.18) * float(i) / float(bays)
		for z: float in [z0 + 0.09, z1 - 0.09]:
			_bb(p, x - 0.09, floor_y, z - 0.09, x + 0.09, top, z + 0.09, POST)
	_bb(p, x0 - 0.05, top, z0, x1 + 0.05, top + 0.12, z0 + 0.18, POST)
	_bb(p, x0 - 0.05, top, z1 - 0.18, x1 + 0.05, top + 0.12, z1, POST)
	# lean-to roof: high at the front (the open side), low at the back
	var r_front := Vector3(0, top + 0.12 + rise, z0 - 0.35)
	var r_back := Vector3(0, top + 0.1, z1 + 0.3)
	var nr := maxi(2, int(round((x1 - x0) / 1.2)))
	for i in nr + 1:
		var x := x0 + 0.08 + (x1 - x0 - 0.16) * float(i) / float(nr)
		_beam(p, Vector3(x, r_front.y - 0.1, r_front.z), Vector3(x, r_back.y - 0.1, r_back.z), 0.1, POST)
	_frame[type_id] = p.size()
	# 4 walls: back and sides (boards in two tones), the front by style
	var wall: Color = cfg.wall
	var wall2: Color = cfg.wall2
	_boards(p, x0, x1, floor_y, top, z1 - 0.1, true, wall, wall2)
	_boards(p, z0, z1, floor_y, top, x0 + 0.1, false, wall, wall2)
	_boards(p, z0, z1, floor_y, top, x1 - 0.1, false, wall, wall2)
	# the wedge between the side walls and the sloping roof
	for sx: float in [x0 + 0.1, x1 - 0.1]:
		var steps := 4
		for i in steps:
			var za := z0 + (z1 - z0) * float(i) / float(steps)
			var zb := z0 + (z1 - z0) * float(i + 1) / float(steps)
			var ya := top + 0.12 + rise * (1.0 - float(i + 1) / float(steps))
			_bb(p, sx - 0.05, top, za, sx + 0.05, ya, zb, wall2 if i % 2 == 0 else wall)
	match style:
		"coop":
			# closed front with a pop door and a ramp for the hens
			var dw := 0.5
			_boards(p, x0, -dw * 0.5, floor_y, top, z0 + 0.1, true, wall, wall2)
			_boards(p, dw * 0.5, x1, floor_y, top, z0 + 0.1, true, wall, wall2)
			_bb(p, -dw * 0.5, floor_y + 0.62, z0 + 0.05, dw * 0.5, top, z0 + 0.15, wall)
			_bb(p, x0, top, z0 + 0.05, x1, top + 0.12 + rise - 0.06, z0 + 0.15, wall2)
			_bb(p, -dw * 0.5 - 0.06, floor_y, z0 + 0.02, -dw * 0.5, floor_y + 0.68, z0 + 0.18, BuildStructs.TRIM)
			_bb(p, dw * 0.5, floor_y, z0 + 0.02, dw * 0.5 + 0.06, floor_y + 0.68, z0 + 0.18, BuildStructs.TRIM)
			_bb(p, -dw * 0.5 - 0.06, floor_y + 0.62, z0 + 0.02, dw * 0.5 + 0.06, floor_y + 0.68, z0 + 0.18, BuildStructs.TRIM)
			_beam(p, Vector3(0, floor_y - 0.02, z0 + 0.05), Vector3(0, 0.03, z0 - 1.1), 0.05, BOARD, 0.46)
			for i in 4:
				var t := (float(i) + 0.5) / 4.0
				var at := Vector3(0, floor_y - 0.02, z0 + 0.05).lerp(Vector3(0, 0.03, z0 - 1.1), t)
				_bb(p, -0.23, at.y + 0.02, at.z - 0.025, 0.23, at.y + 0.06, at.z + 0.025, POST)
		"sty":
			# half-open front: a low board, the pigs walk in at the right
			_boards(p, x0, x0 + (x1 - x0) * 0.55, floor_y, top, z0 + 0.1, true, wall, wall2)
			_bb(p, x0 + (x1 - x0) * 0.55, top - 0.3, z0 + 0.05, x1, top, z0 + 0.15, wall2)
			_bb(p, x0 + 0.25, 0.02, z0 + 0.3, x1 - 0.25, 0.1, z1 - 0.3, STRAW)
		_:
			# open front: a head board under the roof, straw on the floor, a rail between the bays
			_bb(p, x0, top - 0.35, z0 + 0.05, x1, top + 0.12 + rise - 0.06, z0 + 0.15, wall)
			_bb(p, x0 + 0.25, 0.02, z0 + 0.3, x1 - 0.25, 0.1, z1 - 0.3, STRAW)
			for i in range(1, bays):
				var x := x0 + 0.09 + (x1 - x0 - 0.18) * float(i) / float(bays)
				_bb(p, x - 0.04, 0.3, z0 + 0.3, x + 0.04, 1.2, z1 - 0.2, wall2)
	# 5 roof boards, row by row from the low back edge up
	var rows := maxi(3, int(round((z1 - z0 + 0.65) / 0.7)))
	var roof: Color = cfg.roof
	var roof2: Color = cfg.roof2
	for i in rows:
		var a := r_back.lerp(r_front, float(i) / float(rows)) + Vector3(0, 0.02 + 0.012 * float(i % 2), 0)
		var b := r_back.lerp(r_front, minf(1.0, float(i + 1) / float(rows) + 0.03)) + Vector3(0, 0.02 + 0.012 * float(i % 2), 0)
		_beam(p, a, b, 0.07, roof if i % 2 == 0 else roof2, (x1 - x0) + 0.6)
	# 6 fittings: feed trough, water trough, nest box, mud, gate, sign
	var f: Vector2 = sp.feed
	_trough(p, f.x, f.y, BOARD, POST)
	var w: Vector2 = sp.water
	_trough(p, w.x, w.y, TIN, Color("#6f7e88", 0.0))
	if style == "coop":
		var n: Vector2 = sp.nest
		_bb(p, n.x - 0.34, floor_y + 0.1, n.y - 0.6, n.x + 0.42, floor_y + 0.16, n.y + 0.6, BOARD)
		_bb(p, n.x - 0.34, floor_y + 0.16, n.y - 0.6, n.x - 0.28, floor_y + 0.4, n.y + 0.6, wall2)    # low front: you see the eggs
		_bb(p, n.x - 0.34, floor_y + 0.16, n.y - 0.6, n.x + 0.42, floor_y + 0.62, n.y - 0.54, wall2)
		_bb(p, n.x - 0.34, floor_y + 0.16, n.y + 0.54, n.x + 0.42, floor_y + 0.62, n.y + 0.6, wall2)
		_bb(p, n.x - 0.28, floor_y + 0.16, n.y - 0.03, n.x + 0.42, floor_y + 0.5, n.y + 0.03, wall2)
		_bb(p, n.x - 0.28, floor_y + 0.16, n.y - 0.54, n.x + 0.42, floor_y + 0.24, n.y + 0.54, STRAW)
		# the lid stands open against the wall
		_beam(p, Vector3(n.x + 0.4, floor_y + 0.64, n.y), Vector3(n.x + 0.3, floor_y + 1.3, n.y), 0.04, roof, 1.28)
	if cfg.get("mud", false):
		_bb(p, 1.0, 0.0, -hd + 1.2, 3.4, 0.035, -hd + 3.0, Color("#6b4a35", 0.0))
		_bb(p, 1.4, 0.0, -hd + 1.0, 3.0, 0.03, -hd + 3.2, Color("#6b4a35", 0.0))
	# the gate: a frame with a cross brace (it swings for real in farm_yard.gd; this one is the closed leaf)
	var s: Vector2 = sp.sign
	_bb(p, s.x - 0.05, 0.0, s.y - 0.05, s.x + 0.05, 1.5, s.y + 0.05, POST)
	_bb(p, s.x - 0.72, 1.05, s.y - 0.09, s.x + 0.72, 1.6, s.y - 0.05, SIGN)
	_bb(p, s.x - 0.74, 1.02, s.y - 0.1, s.x + 0.74, 1.05, s.y - 0.04, POST)
	_bb(p, s.x - 0.74, 1.6, s.y - 0.1, s.x + 0.74, 1.63, s.y - 0.04, POST)


## The gate leaf as its own little box list (hinge at x = 0, the leaf runs towards +x), drawn by farm_yard.gd.
static func gate_leaf() -> Array:
	var p: Array = []
	var w := GATE_W - 0.04
	_bb(p, 0.0, 0.2, -0.03, 0.07, FENCE_H, 0.03, POST)
	_bb(p, w - 0.07, 0.2, -0.03, w, FENCE_H, 0.03, POST)
	_bb(p, 0.0, 0.2, -0.03, w, 0.29, 0.03, RAIL)
	_bb(p, 0.0, 0.62, -0.03, w, 0.71, 0.03, RAIL2)
	_bb(p, 0.0, FENCE_H - 0.09, -0.03, w, FENCE_H, 0.03, RAIL)
	_beam(p, Vector3(0.05, 0.27, 0.0), Vector3(w - 0.05, FENCE_H - 0.07, 0.0), 0.035, RAIL2, 0.08)
	return p


## Collision of a finished house: the fence (not the gateway), the hut's walls, the troughs.
static func solids(type_id: String) -> Array:
	var out: Array = []
	var size := size_of(type_id)
	var sp := spots(type_id)
	var hw := size.x * 0.5 - FENCE_IN
	var hd := size.y * 0.5 - FENCE_IN
	var gx0 := -GATE_W * 0.5 - 0.18
	var gx1 := GATE_W * 0.5 + 0.18
	var fh := FENCE_H + 0.3
	out.append([Vector3(gx0 + hw, fh, 0.14), Transform3D(Basis(), Vector3((gx0 - hw) * 0.5, fh * 0.5, -hd))])
	out.append([Vector3(hw - gx1, fh, 0.14), Transform3D(Basis(), Vector3((gx1 + hw) * 0.5, fh * 0.5, -hd))])
	out.append([Vector3(hw * 2.0, fh, 0.14), Transform3D(Basis(), Vector3(0, fh * 0.5, hd))])
	out.append([Vector3(0.14, fh, hd * 2.0), Transform3D(Basis(), Vector3(-hw, fh * 0.5, 0))])
	out.append([Vector3(0.14, fh, hd * 2.0), Transform3D(Basis(), Vector3(hw, fh * 0.5, 0))])
	var hut: Rect2 = sp.hut
	var h: Array = LAY[type_id].hut
	var top := float(h[5]) + float(h[3])
	out.append([Vector3(hut.size.x, top, 0.2), Transform3D(Basis(), Vector3(hut.get_center().x, top * 0.5, hut.end.y - 0.1))])
	out.append([Vector3(0.2, top, hut.size.y), Transform3D(Basis(), Vector3(hut.position.x + 0.1, top * 0.5, hut.get_center().y))])
	out.append([Vector3(0.2, top, hut.size.y), Transform3D(Basis(), Vector3(hut.end.x - 0.1, top * 0.5, hut.get_center().y))])
	if String(LAY[type_id].style) == "coop":
		out.append([Vector3(hut.size.x, top, 0.2), Transform3D(Basis(), Vector3(hut.get_center().x, top * 0.5, hut.position.y + 0.1))])
	for key: String in ["feed", "water"]:
		var t: Vector2 = sp[key]
		out.append([Vector3(0.6, 0.55, 1.6), Transform3D(Basis(), Vector3(t.x, 0.275, t.y))])
	return out


# ------------------------------------------------------------------ small helpers
static func _bb(p: Array, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color) -> void:
	BuildStructs._bb(p, x0, y0, z0, x1, y1, z1, col)


static func _beam(p: Array, a: Vector3, b: Vector3, thick: float, col: Color, wide: float = -1.0) -> void:
	BuildStructs._beam(p, a, b, thick, col, wide)


## A wall of upright boards in two tones. along_x: from a..b on x at depth `at`; else from a..b on z at x = `at`.
static func _boards(p: Array, a: float, b: float, y0: float, y1: float, at: float, along_x: bool, col: Color, col2: Color) -> void:
	var n := maxi(1, int(round((b - a) / 0.42)))
	for i in n:
		var u0 := a + (b - a) * float(i) / float(n)
		var u1 := a + (b - a) * float(i + 1) / float(n)
		var c := col if i % 2 == 0 else col2
		if along_x:
			_bb(p, u0, y0, at - 0.05, u1, y1, at + 0.05, c)
		else:
			_bb(p, at - 0.05, y0, u0, at + 0.05, y1, u1, c)


## A trough 1.5 m long along z on two feet: open on top (what is in it is drawn by farm_yard.gd).
static func _trough(p: Array, x: float, z: float, col: Color, foot: Color) -> void:
	for dz: float in [-0.55, 0.55]:
		_bb(p, x - 0.24, 0.0, z + dz - 0.06, x + 0.24, 0.2, z + dz + 0.06, foot)
	_bb(p, x - 0.27, 0.2, z - 0.76, x + 0.27, 0.25, z + 0.76, col)
	_bb(p, x - 0.27, 0.25, z - 0.76, x - 0.22, 0.5, z + 0.76, col)
	_bb(p, x + 0.22, 0.25, z - 0.76, x + 0.27, 0.5, z + 0.76, col)
	_bb(p, x - 0.22, 0.25, z - 0.76, x + 0.22, 0.5, z - 0.71, col)
	_bb(p, x - 0.22, 0.25, z + 0.71, x + 0.22, 0.5, z + 0.76, col)
