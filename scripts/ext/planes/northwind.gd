class_name Northwind
extends RefCounted
## Northwind Airfield and the other strips on the new map (MapPlan on), all placed from the plan's data:
## runway 09/27 (760 m, feature "runway"), taxiway, apron with numbered stands, the office (place "terminal":
## Juno's flight desk, the freight board, the control tower), hangars 1 to 4 (place "hangars"; hangar 3 holds the
## Barn Swallow as a repair site), fuel, windsocks, approach lights; a packed-snow lane on Glimmerfrost Lake and a
## windsock on Far Meadow. The Starfall strip is drawn by the places seat with the mansion (feature "sf_strip").
## Strip ids (story "landed" notes): air_strip, sf_strip, lake, ranch_strip.

const ASPHALT := Color("#4a4d55")
const CONCRETE := Color("#a3a19b")
const PAINT := Color("#f1ead8")
const YELLOW := Color("#d9a032")
const POST := Color("#3b2a20")
const WALL := Color("#e7d9bd")
const TRIM := Color("#7a3b2e")
const GLASS := Color("#8fb6cc")
const CORK := Color("#b88a5a")
const NOTE := Color("#fff6e0")
const BLUE_LAMP := Color("#7fb2ff")
const STANDS := 10
const LAKE_Z := -775.0
const LIFT := 0.12           # the ramp is drawn this far over the ground sum (the drawn ground cuts corners between its points)


static func on() -> bool:
	return MapPlan.on() and not MapPlan.feature("runway").is_empty()


## The runway's two ends on the ground (west, east) and its width.
static func runway() -> Array:
	var f := MapPlan.feature("runway")
	var p: Array = f.pts
	var y := field_y()
	return [Vector3(float(p[0][0]), y, float(p[0][1])), Vector3(float(p[1][0]), y, float(p[1][1])), float(f.w)]


static func field_y() -> float:
	for fl: Dictionary in MapPlan.flats():
		if String(fl.id) == "airfield":
			return float(fl.y)
	return MapPlan.height(1632.0, 630.0)


## Stand i (0..STANDS-1) on the apron: where a plane stands, nose to the taxiway (south).
static func stand(i: int) -> Transform3D:
	var r: Array = MapPlan.feature("apron").rect
	var x0 := float(r[0]) + 168.0
	var z := float(r[1]) + float(r[3]) * 0.5
	return Transform3D(Basis(Vector3.UP, PI), Vector3(x0 + 20.0 * i, field_y() + 0.12, z))


## Hangar n (1..4): the transform of its door line (origin on the floor, -Z = out through the door to the apron).
static func hangar_xf(n: int) -> Transform3D:
	var a := MapPlan.anchor("hangars")
	var lx := [-26.25, -8.75, 8.75, 26.25][clampi(n - 1, 0, 3)] as float
	return a * Transform3D(Basis.IDENTITY, Vector3(lx, -0.2, -10.0))


## Where the Barn Swallow waits in hangar 3 (nose out towards the apron).
static func swallow_xf() -> Transform3D:
	var h := hangar_xf(3)
	return Transform3D(h.basis, h * Vector3(0, 0.6, 9.0))


## The strips a plane can be "landed" on: {id: [centre Vector2, along Vector2 (unit), half length, half width]}.
static func strips() -> Dictionary:
	var out := {}
	for pair: Array in [["air_strip", "runway"], ["sf_strip", "sf_strip"], ["ranch_strip", "ranch_strip"]]:
		var f := MapPlan.feature(String(pair[1]))
		if f.is_empty():
			continue
		var p: Array = f.pts
		var a := Vector2(float(p[0][0]), float(p[0][1]))
		var b := Vector2(float(p[1][0]), float(p[1][1]))
		out[pair[0]] = [(a + b) * 0.5, (b - a).normalized(), a.distance_to(b) * 0.5 + 40.0, float(f.w) * 0.5 + 12.0]
	var lk: Dictionary = (MapPlan.data().get("water", {}) as Dictionary).get("lake", {})
	if not lk.is_empty():
		out["lake"] = [Vector2(float(lk.c[0]), float(lk.c[1])), Vector2.RIGHT, float(lk.rx), float(lk.rz)]
	return out


## The strip id under a point ("" if none).
static func strip_at(pos: Vector3) -> String:
	if not on():
		return ""
	var s := strips()
	var q := Vector2(pos.x, pos.z)
	for id: String in s:
		var r: Array = s[id]
		var d: Vector2 = q - (r[0] as Vector2)
		if id == "lake":
			var ex := d.x / float(r[2])
			var ez := d.y / float(r[3])
			if ex * ex + ez * ez < 1.0:
				return id
			continue
		var along: Vector2 = r[1]
		if absf(d.dot(along)) < float(r[2]) and absf(d.dot(Vector2(-along.y, along.x))) < float(r[3]):
			return id
	return ""


## Juno's lesson: five rings - straight out over runway 27, a right turn to the north-west, a left teardrop back
## round to the east, the last ring on the final approach to runway 09 (the east end is too near the map's rim
## for a landing the other way).
static func lesson_rings() -> Array:
	var out: Array = []
	var y := field_y()
	for r: Array in [[1500.0, 630.0, 30.0], [1080.0, 560.0, 50.0], [800.0, 380.0, 65.0], [560.0, 470.0, 60.0], [960.0, 630.0, 34.0]]:
		var x := float(r[0])
		var z := float(r[1])
		out.append(Vector3(x, maxf(y + float(r[2]), MapPlan.height(x, z) + 28.0), z))
	return out


# ============================================================================================ building
static func build(world: Node3D) -> void:
	if not on() or world.get_node_or_null("Northwind") != null:
		return
	var root := Node3D.new()
	root.name = "Northwind"
	world.add_child(root)
	var t0 := Time.get_ticks_msec()
	_runway(root)
	_taxiway(root)
	_apron(root)
	_terminal(root)
	_hangars(root)
	_strips(world)
	print("[planes] Northwind Airfield and the strips built in %d ms" % (Time.get_ticks_msec() - t0))


static func _label(parent: Node3D, text: String, pos: Vector3, size: int, col: Color, basis: Basis = Basis.IDENTITY) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	if ResourceLoader.exists("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"):
		l.font = load("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
	l.transform = Transform3D(basis, pos)
	parent.add_child(l)
	return l


static func _runway(root: Node3D) -> void:
	var rw := runway()
	var a: Vector3 = rw[0]
	var b: Vector3 = rw[1]
	var w: float = rw[2]
	var half := a.distance_to(b) * 0.5
	var yaw_e := -PI * 0.5   # looking east
	AirfieldKit.runway(root, a, yaw_e, half, w, "asphalt", true)
	AirfieldKit.runway(root, b, yaw_e + PI, half, w, "asphalt", true)
	# approach lights: a row of lamps on posts beyond each end, and a windsock beside the touchdown zone
	var lamps := AirfieldKit.Build.new()
	# the numbers in the paint, the tall blocky digits of a real runway, read on the way in: "09" at the west end
	# (tops to the east), "27" at the east end (tops to the west)
	_digits(lamps, "09", Vector3(26.0, 0.0, 0.0), Vector3.RIGHT, Vector3.BACK)
	_digits(lamps, "27", (b - a) + Vector3(-26.0, 0.0, 0.0), Vector3.LEFT, Vector3.FORWARD)
	for side: Array in [[a, -1.0], [b, 1.0]]:
		var end: Vector3 = side[0]
		var k: float = side[1]
		for i in range(1, 6):
			var x := end.x + k * 30.0 * i
			if not MapPlan.bounds().grow(-20.0).has_point(Vector2(x, end.z)):
				break
			var gy := MapPlan.height(x, end.z) - end.y
			lamps.box(Vector3(0.16, 1.4 + gy, 0.16), Vector3(x - end.x + (end.x - a.x), (1.4 + gy) * 0.5, 0), POST)
			for j in [-2, -1, 0, 1, 2]:
				lamps.box(Vector3(0.3, 0.2, 0.3), Vector3(x - end.x + (end.x - a.x), 1.5 + gy, float(j) * 1.6), Color("#ffe6a8"), 0.0, Basis.IDENTITY, 1.4)
			lamps.box(Vector3(0.1, 0.1, 6.8), Vector3(x - end.x + (end.x - a.x), 1.42 + gy, 0), POST)
	var ln := Node3D.new()
	ln.name = "ApproachLights"
	ln.position = a
	root.add_child(ln)
	lamps.finish(ln)
	AirfieldKit.windsock(root, Vector3(a.x + 200.0, a.y, a.z - w * 0.5 - 14.0), -PI * 0.5)
	AirfieldKit.windsock(root, Vector3(b.x - 200.0, b.y, b.z + w * 0.5 + 14.0), -PI * 0.5)


## Seven-stroke digits painted flat on the runway: `at` is the middle of the number (relative to the runway's west
## end), `up` the way the tops point, `right` the way the text runs. 9 m tall, like real runway numbers.
const SEGS := {"0": "abcdef", "2": "abged", "7": "abc", "9": "abcdfg"}
static func _digits(bb: AirfieldKit.Build, text: String, at: Vector3, up: Vector3, right: Vector3) -> void:
	var w := 3.0
	var h := 9.0
	var t := 0.9
	var seg := {"a": [0.0, h * 0.5 - t * 0.5, w, t], "b": [w * 0.5 - t * 0.5, h * 0.25, t, h * 0.5], "c": [w * 0.5 - t * 0.5, -h * 0.25, t, h * 0.5],
		"d": [0.0, -h * 0.5 + t * 0.5, w, t], "e": [-w * 0.5 + t * 0.5, -h * 0.25, t, h * 0.5], "f": [-w * 0.5 + t * 0.5, h * 0.25, t, h * 0.5], "g": [0.0, 0.0, w, t]}
	for i in text.length():
		var u0 := (float(i) - (text.length() - 1) * 0.5) * (w + 1.6)
		for k: String in String(SEGS.get(text[i], "")).split(""):
			var g: Array = seg[k]
			var pos := at + right * (u0 + float(g[0])) + up * float(g[1]) + Vector3(0, 0.125, 0)
			var su := float(g[2])
			var sv := float(g[3])
			var size := Vector3(absf(right.x) * su + absf(up.x) * sv, 0.02, absf(right.z) * su + absf(up.z) * sv)
			bb.box(size, pos, PAINT, 0.1)


## A solid paved ribbon from p to q (same top height as the runway, so wheels roll from one to the other).
## `drop` sinks it a centimetre or two so overlapping pavings never flicker (the runway is the top one).
static func _pave(root: Node3D, p: Vector3, q: Vector3, w: float, col: Color, name: String, centre: Color = Color(0, 0, 0, 0), lamps: Color = Color(0, 0, 0, 0), drop: float = 0.01) -> void:
	var d := q - p
	d.y = 0.0
	var len := d.length()
	var yaw := atan2(-d.x, -d.z)
	var n := AirfieldKit._root(root, p - Vector3(0, drop, 0), yaw, name, true)
	n.set_meta("surface", "asphalt")
	var ext := w * 0.5
	AirfieldKit._solid(n, Vector3(w, 1.0, len + ext * 2.0), Vector3(0, -0.38, -len * 0.5))
	var bb := AirfieldKit.Build.new()
	bb.box(Vector3(w, 0.12, len + ext * 2.0), Vector3(0, 0.06, -len * 0.5), col, 0.12)
	if centre.a > 0.0:
		bb.box(Vector3(0.3, 0.02, len), Vector3(0, 0.125, -len * 0.5), centre, 0.1)
	if lamps.a > 0.0:
		var z := -20.0
		while z > -len + 12.0:
			for sx: float in [-1.0, 1.0]:
				bb.box(Vector3(0.1, 0.32, 0.1), Vector3(sx * (w * 0.5 + 0.3), 0.28, z), POST)
				bb.box(Vector3(0.18, 0.12, 0.18), Vector3(sx * (w * 0.5 + 0.3), 0.48, z), lamps, 0.0, Basis.IDENTITY, 1.2)
			z -= 24.0
	bb.finish(n)


static func _taxiway(root: Node3D) -> void:
	var f := MapPlan.feature("taxiway")
	var p: Array = f.pts
	var y := field_y()
	for i in p.size() - 1:
		_pave(root, Vector3(float(p[i][0]), y, float(p[i][1])), Vector3(float(p[i + 1][0]), y, float(p[i + 1][1])), float(f.w), ASPHALT, "Taxiway%d" % i, YELLOW, BLUE_LAMP)


static func _apron(root: Node3D) -> void:
	var r: Array = MapPlan.feature("apron").rect
	var y := field_y()
	var x0 := float(r[0])
	var z0 := float(r[1])
	var w := float(r[2])
	var d := float(r[3])
	_pave(root, Vector3(x0 + d * 0.5, y, z0 + d * 0.5), Vector3(x0 + w - d * 0.5, y, z0 + d * 0.5), d, CONCRETE, "Apron", Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0.02)
	for i in STANDS:
		var s := stand(i)
		AirfieldKit.parking(root, s.origin, PI, i + 1)
	AirfieldKit.fuel(root, Vector3(x0 + w - 12.0, y + 0.12, z0 + 4.0), PI)
	AirfieldKit.fuel(root, Vector3(x0 + 14.0, y + 0.12, z0 + 4.0), PI)
	# the footpath from the office's back door down to the apron
	var t := MapPlan.anchor("terminal")
	var back := t * Vector3(0, 0, -10.0)
	_pave(root, Vector3(back.x, y, back.z), Vector3(back.x, y, z0 + 0.5), 4.0, CONCRETE, "OfficePath", Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0.03)


# ============================================================================================ the office
static func _terminal(root: Node3D) -> void:
	var t := MapPlan.anchor("terminal")
	var n := StaticBody3D.new()
	n.name = "NorthwindOffice"
	n.collision_layer = 1
	n.collision_mask = 0
	n.transform = t
	root.add_child(n)
	var b := AirfieldKit.Build.new()
	var hw := 16.0
	var hd := 8.0
	var h := 5.2
	# floor
	b.box(Vector3(hw * 2.0, 0.14, hd * 2.0), Vector3(0, -0.06, 0), Color("#c9b48f"), 0.0)
	AirfieldKit._solid(n, Vector3(hw * 2.0 + 1.0, 1.0, hd * 2.0 + 1.0), Vector3(0, -0.51, 0))
	# long walls with big windows (street side +Z, apron side -Z), a door in the middle of each
	for sz: float in [-1.0, 1.0]:
		var z := sz * hd
		for half: float in [-1.0, 1.0]:
			var x_in := 1.7 * half
			var x_out := hw * half
			var mid := (x_in + x_out) * 0.5
			var len := absf(x_out - x_in)
			b.box(Vector3(len, 1.0, 0.3), Vector3(mid, 0.5, z), WALL.darkened(0.08), 0.0)
			b.box(Vector3(len, h - 3.6, 0.3), Vector3(mid, 3.6 + (h - 3.6) * 0.5, z), WALL, 0.0)
			b.box(Vector3(len, 2.6, 0.12), Vector3(mid, 2.3, z), GLASS, 0.0)
			var x := x_in
			while absf(x) <= hw + 0.01:
				b.box(Vector3(0.24, 2.6, 0.36), Vector3(x, 2.3, z), TRIM)
				x += 2.0 * half
			AirfieldKit._solid(n, Vector3(len, h, 0.3), Vector3(mid, h * 0.5, z))
		b.box(Vector3(3.4, h - 3.0, 0.3), Vector3(0, 3.0 + (h - 3.0) * 0.5, z), WALL, 0.0)
		AirfieldKit._solid(n, Vector3(3.4, h - 3.0, 0.3), Vector3(0, 3.0 + (h - 3.0) * 0.5, z))
		b.box(Vector3(3.8, 0.24, 0.4), Vector3(0, 3.0, z), TRIM)
		# a little roof over each door and the airfield's name over it
		b.box(Vector3(5.0, 0.16, 2.0), Vector3(0, 3.3, z + sz * 1.1), TRIM, 1.0)
		for px: float in [-2.3, 2.3]:
			b.box(Vector3(0.14, 3.3, 0.14), Vector3(px, 1.65, z + sz * 2.0), POST)
		b.box(Vector3(12.0, 1.1, 0.12), Vector3(0, 4.35, z + sz * 0.2), Color("#f6ecda"), 0.0)
		_label(n, "NORTHWIND AIRFIELD", Vector3(0, 4.35, z + sz * 0.27), 110, POST, Basis(Vector3.UP, 0.0 if sz > 0.0 else PI))
	# end walls
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(0.3, h, hd * 2.0), Vector3(sx * hw, h * 0.5, 0), WALL, 0.0)
		if sx > 0.0:
			b.box(Vector3(0.36, 1.6, 4.0), Vector3(sx * hw, 2.6, 0), GLASS, 0.0)
		AirfieldKit._solid(n, Vector3(0.3, h, hd * 2.0), Vector3(sx * hw, h * 0.5, 0))
	# roof with snow, deep eaves
	b.box(Vector3(hw * 2.0 + 1.6, 0.4, hd * 2.0 + 1.6), Vector3(0, h + 0.2, 0), TRIM, 1.0)
	AirfieldKit._solid(n, Vector3(hw * 2.0 + 1.6, 0.4, hd * 2.0 + 1.6), Vector3(0, h + 0.2, 0))
	# a light ceiling under the roof, and lamps in it
	b.box(Vector3(hw * 2.0 - 0.4, 0.06, hd * 2.0 - 0.4), Vector3(0, h - 0.05, 0), Color("#efe4cc"), 0.0)
	for lx: float in [-10.0, -4.0, 2.0, 8.0]:
		b.box(Vector3(1.6, 0.12, 0.6), Vector3(lx, h - 0.12, 0), Color("#ffe6b0"), 0.0, Basis.IDENTITY, 1.2)
	# --- the control tower at the east end (+X): a square shaft, a glass cab, a beacon
	var tx := hw + 4.0
	b.box(Vector3(6.0, 12.0, 6.0), Vector3(tx, 6.0, 0), WALL, 0.0)
	for ty: float in [3.0, 6.5, 10.0]:
		b.box(Vector3(6.1, 0.9, 1.2), Vector3(tx, ty, 0), GLASS, 0.0)
	b.box(Vector3(7.6, 0.4, 7.6), Vector3(tx, 12.2, 0), TRIM)
	b.box(Vector3(7.2, 2.8, 7.2), Vector3(tx, 13.8, 0), GLASS, 0.0)
	for cx: float in [-3.5, 3.5]:
		for cz: float in [-3.5, 3.5]:
			b.box(Vector3(0.24, 2.8, 0.24), Vector3(tx + cx, 13.8, cz), TRIM)
	b.box(Vector3(8.2, 0.5, 8.2), Vector3(tx, 15.45, 0), TRIM, 1.0)
	b.box(Vector3(0.14, 2.6, 0.14), Vector3(tx, 17.0, 0), POST)
	b.box(Vector3(0.5, 0.5, 0.5), Vector3(tx, 18.4, 0), Color("#ff9f5a"), 0.0, Basis.IDENTITY, 2.0)
	AirfieldKit._solid(n, Vector3(6.0, 12.0, 6.0), Vector3(tx, 6.0, 0))
	AirfieldKit._solid(n, Vector3(7.6, 3.8, 7.6), Vector3(tx, 13.9, 0))
	# --- the freight shed at the west end (-X): low, a roll-up door to the apron, crates waiting by it
	var sx0 := -hw - 6.0
	b.box(Vector3(12.0, 4.0, 12.0), Vector3(sx0, 2.0, 0), Color("#c9b48f"), 0.0)
	b.box(Vector3(12.8, 0.35, 12.8), Vector3(sx0, 4.15, 0), TRIM, 1.0)
	b.box(Vector3(5.0, 3.2, 0.12), Vector3(sx0, 1.6, -6.02), Color("#8a8f94"), 0.0)
	for ry in 8:
		b.box(Vector3(5.0, 0.05, 0.16), Vector3(sx0, 0.3 + ry * 0.4, -6.06), Color("#6f7479"), 0.0)
	AirfieldKit._solid(n, Vector3(12.0, 4.0, 12.0), Vector3(sx0, 2.0, 0))
	for c: Array in [[-3.0, -7.8, 0.0], [-1.6, -7.9, 0.3], [-2.3, -7.8, 1.0], [2.8, -7.6, -0.2]]:
		var cy: float = 0.45 + float(c[2]) * 0.0
		var stack := 2 if float(c[2]) > 0.5 else 1
		for k in stack:
			b.box(Vector3(1.0, 0.9, 1.0), Vector3(sx0 + float(c[0]), cy + k * 0.9, float(c[1])), Color("#b07a45"), 0.0, Basis(Vector3.UP, float(c[2])))
			b.box(Vector3(1.04, 0.1, 1.04), Vector3(sx0 + float(c[0]), cy + k * 0.9 + 0.3, float(c[1])), POST, 0.0, Basis(Vector3.UP, float(c[2])))
		AirfieldKit._solid(n, Vector3(1.0, 0.9 * stack, 1.0), Vector3(sx0 + float(c[0]), 0.45 * stack, float(c[1])), Basis(Vector3.UP, float(c[2])))
	_label(n, "AIR FREIGHT", Vector3(sx0, 3.55, -6.1), 70, NOTE, Basis(Vector3.UP, PI))
	# --- inside: Juno's flight desk at the west end, the freight board beside it, benches, a model plane
	var dx := -hw + 4.5
	b.box(Vector3(0.9, 1.1, 6.0), Vector3(dx, 0.55, 0), Color("#8c5a3c"), 0.0)
	b.box(Vector3(1.1, 0.08, 6.2), Vector3(dx, 1.14, 0), Color("#5e3b28"), 0.0)
	AirfieldKit._solid(n, Vector3(0.9, 1.1, 6.0), Vector3(dx, 0.55, 0))
	b.box(Vector3(0.5, 0.35, 0.4), Vector3(dx, 1.35, -1.8), Color("#3e5a46"), 0.0)     # the radio
	b.box(Vector3(0.12, 0.12, 0.05), Vector3(dx + 0.26, 1.4, -1.8), Color("#9cff9c"), 0.0, Basis.IDENTITY, 1.5)
	b.box(Vector3(0.3, 0.02, 0.4), Vector3(dx, 1.19, 0.8), NOTE)                         # the log book
	b.box(Vector3(0.5, 2.2, 3.0), Vector3(-hw + 0.5, 1.1, -3.5), Color("#6b4a33"), 0.0)   # shelf of binders
	for k in 6:
		b.box(Vector3(0.3, 0.4, 0.12), Vector3(-hw + 0.7, 1.7, -4.6 + k * 0.4), [Color("#a8443a"), Color("#3d6fb6"), Color("#d9962b")][k % 3], 0.0)
	_label(n, "FLIGHT DESK", Vector3(dx + 0.6, 2.7, 0), 64, POST, Basis(Vector3.UP, PI * 0.5))
	b.box(Vector3(0.06, 0.9, 3.4), Vector3(dx + 0.52, 2.7, 0), Color("#f6ecda"))
	for rz: float in [-1.4, 1.4]:
		b.box(Vector3(0.04, h - 3.15, 0.04), Vector3(dx + 0.52, 3.15 + (h - 3.15) * 0.5, rz), POST)
	# the freight board on the west end wall, behind the desk
	var fb := Vector3(-hw + 0.25, 2.0, 4.0)
	b.box(Vector3(0.1, 2.3, 4.2), fb, CORK, 0.0)
	b.box(Vector3(0.14, 0.16, 4.4), fb + Vector3(0, 1.2, 0), TRIM)
	b.box(Vector3(0.14, 0.16, 4.4), fb + Vector3(0, -1.2, 0), TRIM)
	for nx in 4:
		for ny in 2:
			b.box(Vector3(0.03, 0.8, 0.7), fb + Vector3(0.07, 0.3 - ny * 0.95, -1.5 + nx * 1.0), NOTE.darkened(0.04 * ((nx + ny) % 2)), 0.0, Basis(Vector3.RIGHT, 0.04 * (nx - 1.5)))
	_label(n, "FREIGHT BOARD", fb + Vector3(0.08, 0.92, 0), 40, POST, Basis(Vector3.UP, PI * 0.5))
	# a planes-for-hire board over the apron-side door, inside
	var pb := Vector3(0, 4.15, -hd + 0.25)
	b.box(Vector3(3.6, 1.3, 0.1), pb, Color("#f6ecda"), 0.0)
	b.box(Vector3(3.8, 0.14, 0.14), pb + Vector3(0, 0.7, 0), YELLOW)
	_label(n, "PLANES FOR HIRE\nSkylark - Meadowlark - Firefly\nask at the flight desk", pb + Vector3(0, 0.0, 0.07), 30, POST)
	# benches looking out at the apron
	for bx: float in [2.0, 6.0, 10.0]:
		b.box(Vector3(3.0, 0.12, 0.6), Vector3(bx, 0.48, -4.5), Color("#8c5a3c"))
		b.box(Vector3(3.0, 0.5, 0.1), Vector3(bx, 0.8, -4.2), Color("#8c5a3c"))
		for lx2: float in [-1.3, 1.3]:
			b.box(Vector3(0.1, 0.45, 0.5), Vector3(bx + lx2, 0.22, -4.5), POST)
		AirfieldKit._solid(n, Vector3(3.0, 0.5, 0.6), Vector3(bx, 0.25, -4.5))
	# a model plane hangs over the hall
	var mp := Vector3(6.0, 4.0, 2.0)
	b.box(Vector3(0.5, 0.5, 2.6), mp, Color("#d9962b"))
	b.box(Vector3(4.2, 0.08, 0.7), mp + Vector3(0, 0.3, -0.3), Color("#f6ecda"))
	b.box(Vector3(1.6, 0.06, 0.4), mp + Vector3(0, 0.1, 1.15), Color("#f6ecda"))
	b.box(Vector3(0.06, 0.6, 0.4), mp + Vector3(0, 0.4, 1.15), Color("#a8443a"))
	b.box(Vector3(0.02, 0.9, 0.02), mp + Vector3(0, 0.75, -0.3), POST)
	b.finish(n)
	var desk_pos := t * Vector3(dx + 1.4, 1.0, 0)
	Interactable.make(n, desk_pos, 2.6, func(_p: Node) -> String:
		return "E: Flight desk - planes to buy or hire, the flying lesson",
		func(_p2: Node) -> void:
			PlaneDesk.open(n.get_tree(), "planes"))
	Interactable.make(n, t * (fb + Vector3(1.3, -1.0, 0)), 2.4, func(_p: Node) -> String:
		return "E: Freight board - air freight jobs",
		func(_p2: Node) -> void:
			PlaneDesk.open(n.get_tree(), "freight"))


# ============================================================================================ the hangars
static func _hangars(root: Node3D) -> void:
	var a := MapPlan.anchor("hangars")
	var hn := Node3D.new()
	hn.name = "NorthwindHangars"
	hn.transform = a
	root.add_child(hn)
	for i in 4:
		var lx := [-26.25, -8.75, 8.75, 26.25][i] as float
		var h := AirfieldKit.hangar(hn, Vector3(lx, -0.2, -10.0), 0.0, 16.8, 20.0, WALL if i != 2 else Color("#efe2c4"), Color("#a8443a") if i != 2 else Color("#7a3b2e"),
			"HANGAR %d" % (i + 1), false, true)
		h.name = "Hangar%d" % (i + 1)
		_label(h, "HANGAR %d" % (i + 1), Vector3(0, 6.05, 20.3), 60, POST)
	# the ramp: a concrete apron from the hangar doors down to the airfield's apron, following the ground
	var door_z := (a * Vector3(0, 0, -10.0)).z
	var apron: Array = MapPlan.feature("apron").rect
	var x0 := (a * Vector3(35.0, 0, 0)).x
	var x1 := (a * Vector3(-35.0, 0, 0)).x
	_ribbon(root, minf(x0, x1), maxf(x0, x1), door_z, float(apron[1]) + 1.0, CONCRETE, "HangarRamp")
	# hangar 3: the Barn Swallow's repair corner - a workbench, a parts rack, a painted square for the parts
	var h3 := hangar_xf(3)
	var w3 := Node3D.new()
	w3.name = "SwallowRepair"
	w3.transform = h3
	root.add_child(w3)
	var b := AirfieldKit.Build.new()
	b.box(Vector3(2.4, 0.9, 0.8), Vector3(-6.4, 0.6, 16.0), Color("#8c5a3c"))
	b.box(Vector3(2.5, 0.08, 0.9), Vector3(-6.4, 1.08, 16.0), Color("#5e3b28"))
	b.box(Vector3(0.5, 0.3, 0.3), Vector3(-6.9, 1.27, 16.0), Color("#a8443a"))
	b.box(Vector3(0.2, 1.8, 2.6), Vector3(-7.9, 1.1, 12.5), Color("#6b4a33"))
	for k in 3:
		b.box(Vector3(0.6, 0.06, 2.6), Vector3(-7.6, 0.6 + k * 0.6, 12.5), Color("#6b4a33"))
	b.box(Vector3(4.0, 0.02, 3.0), Vector3(5.0, 0.16, 15.0), YELLOW, 0.1)
	b.box(Vector3(3.6, 0.025, 2.6), Vector3(5.0, 0.165, 15.0), Color("#8c8c8a"), 0.0)
	b.finish(w3)
	_label(w3, "PARTS HERE", Vector3(5.0, 0.2, 13.3), 40, YELLOW, Basis(Vector3.RIGHT, -PI * 0.5))
	Interactable.make(w3, h3 * Vector3(0, 1.2, 4.0), 4.0, func(_p: Node) -> String:
		return PlanesExt.swallow_prompt(),
		func(_p2: Node) -> void:
			Game.request("planes_repair", []))


## A visual-only concrete patch laid on the ground between x0..x1 and z0..z1 (follows MapPlan.height).
static func _ribbon(root: Node3D, x0: float, x1: float, z0: float, z1: float, col: Color, name: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2.0
	var nx := int(ceil((x1 - x0) / step))
	var nz := int(ceil(absf(z1 - z0) / step))
	var zs := signf(z1 - z0)
	for i in nx:
		for j in nz:
			var xa := x0 + i * step
			var xb := minf(xa + step, x1)
			var za := z0 + zs * j * step
			var zb := z0 + zs * minf((j + 1) * step, absf(z1 - z0))
			var p := [Vector3(xa, MapPlan.height(xa, za) + LIFT, za), Vector3(xb, MapPlan.height(xb, za) + LIFT, za),
				Vector3(xb, MapPlan.height(xb, zb) + LIFT, zb), Vector3(xa, MapPlan.height(xa, zb) + LIFT, zb)]
			var nrm := ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[3] as Vector3) - (p[0] as Vector3)).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			for idx: int in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:   # both windings: seen from above whatever the order
				st.set_normal(nrm)
				st.add_vertex(p[idx])
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(col.darkened(0.12), 0.04)   # little snow on it: it is swept
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


# ============================================================================================ the other strips
static func _strips(world: Node3D) -> void:
	# the Starfall strip itself (surface, flags, windsock, shed) is built by the places seat with the mansion
	var lk: Dictionary = (MapPlan.data().get("water", {}) as Dictionary).get("lake", {})
	if not lk.is_empty():
		var cx := float(lk.c[0])
		var rx := float(lk.rx)
		var rz := float(lk.rz)
		var dz := LAKE_Z - float(lk.c[1])
		var half := rx * sqrt(maxf(1.0 - (dz / rz) * (dz / rz), 0.0)) - 30.0
		var y := float(lk.y)
		var ln := AirfieldKit.runway(world, Vector3(cx - half, y, LAKE_Z), -PI * 0.5, half * 2.0, 18.0, "snow")
		ln.name = "LakeStrip"
	var rs := MapPlan.feature("ranch_strip")
	if not rs.is_empty():
		var q: Array = rs.pts
		var e := Vector3(float(q[1][0]), 0.0, float(q[1][1]) - float(rs.w) * 0.5 - 6.0)
		e.y = MapPlan.height(e.x, e.z)
		AirfieldKit.windsock(world, e, -PI * 0.5)
