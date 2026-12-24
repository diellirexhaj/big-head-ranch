class_name HouseDecor
extends RefCounted
## Christmas decoration for ONE house, chosen from one number (homes seat). PUBLIC: other seats may call it.
##
##   HouseDecor.decorate(house, seed, size)   # once per house
##   HouseDecor.flush(parent)                 # once after a group of houses (about 8-20): builds the batches
##
## house: the house node; its origin is on the ground in the middle of the house, the front looks along its +Z.
## seed:  any whole number. Give neighbours consecutive numbers (lot index): consecutive numbers never get the
##        same light colours, and the yard piece, wreath, fence and path change on their own rhythms.
## size:  Vector3(width, height of the eaves above the ground, depth) in metres.
## parent (flush): a node that sits at the world origin without rotation (for example the World or a street node).
## Everything is collected into a few MultiMeshes and merged meshes per flush: hundreds of houses stay cheap.
## Optional fine tuning: house.set_meta("home", {...}) with any of
##   door (Vector3, on the wall), floor_y, path_z, walk_z (where the sidewalk starts), lot_w, drive_x,
##   eaves (Array of [Vector3, Vector3] lines for the light strings), windows (Array of Vector3 sill points),
##   porch ([width, z, rail height]), number (house number on the mailbox).

const LIGHT_NAMES := ["warm white", "many colours", "icicles", "blue and white", "red and green"]
const LIGHT_COLS := [["#ffd9a0"], ["#ff5a4f", "#ffd166", "#5ad18a", "#6fb6ff"], ["#dff0ff"], ["#6fb6ff", "#f4f8ff"], ["#ff5a4f", "#5ad18a"]]
const RHYTHM_NAMES := ["even", "pairs", "scallops"]
const WREATH_NAMES := ["green wreath, red bow", "green wreath with lights, gold bow", "frosted wreath, blue bow", "gift ribbon on the door"]
const THEME_NAMES := ["snowman family", "reindeer pair", "candy-cane path", "present pile", "lit little tree", "sleigh",
	"star on a pole", "snow fort", "nutcracker guards", "gingerbread couple"]
const FENCE_NAMES := ["open yard", "white picket fence", "hedge with lights", "candy posts with rope"]
const BOX_COLS := ["#b3362d", "#2f6b4a", "#2c4a7a", "#3a3f4a", "#e0a43a", "#f3efe6"]
const PROPS := "res://assets/models/props/"
const HOL := "res://assets/models/kenney/holiday-kit/"

static var _bulbs: Dictionary = {}    # colour text -> Array of Transform3D
static var _models: Dictionary = {}   # model path -> Array of Transform3D
static var _labels: Array = []        # [Transform3D, text]
static var _snowy: SurfaceTool = null
static var _dry: SurfaceTool = null
static var _snowy_n := 0
static var _dry_n := 0
static var _mats: Dictionary = {}
static var _bulb_mesh: SphereMesh = null


## The choices for one number, as plain values.
static func plan(seed: int) -> Dictionary:
	var s := absi(seed)
	return {
		"light": s % 5,
		"rhythm": (s * 2 + s / 5) % 3,
		"door_lights": (s / 3) % 2 == 0,
		"wreath": (s * 3 + s / 4) % 4,
		"candles": (s / 2 + s) % 3,
		"theme": (s * 7 + s / 10) % 10,
		"fence": (s + s / 6) % 4,
		"path": (s + s / 3) % 3,
		"sled": s % 5 == 2,
		"box": (s * 5) % 6,
	}


## Short text naming the combination; the homes self-test checks that neighbours never share it.
static func signature(seed: int) -> String:
	var p := plan(seed)
	return "L%d R%d W%d T%d F%d P%d" % [p.light, p.rhythm, p.wreath, p.theme, p.fence, p.path]


## Plain-words description (for notes and debugging).
static func describe(seed: int) -> String:
	var p := plan(seed)
	return "%s lights (%s), %s, %s, %s" % [LIGHT_NAMES[p.light], RHYTHM_NAMES[p.rhythm], WREATH_NAMES[p.wreath], THEME_NAMES[p.theme], FENCE_NAMES[p.fence]]


static func decorate(house: Node3D, seed: int, size: Vector3) -> String:
	if house == null:
		return ""
	_ensure()
	var p := plan(seed)
	var hx := _world_xf(house)
	var m: Dictionary = house.get_meta("home", {}) if house.has_meta("home") else {}
	var w := maxf(size.x, 3.0)
	var fz := size.z * 0.5
	var floor_y: float = float(m.get("floor_y", 0.3 if m.has("door") else 0.15))
	var door: Vector3 = m.get("door", Vector3(0, 0, fz))
	var path_z: float = float(m.get("path_z", door.z + 1.65))
	var walk_z: float = maxf(float(m.get("walk_z", fz + 5.0)), path_z + 0.6)
	var lot_w: float = float(m.get("lot_w", w + 5.0))
	var drive_x: float = float(m.get("drive_x", w * 0.5 + 2.0))
	var eaves: Array = m.get("eaves", [])
	if eaves.is_empty():
		eaves = [[Vector3(-w * 0.5 - 0.3, size.y - 0.1, fz + 0.35), Vector3(w * 0.5 + 0.3, size.y - 0.1, fz + 0.35)]]
	var cols: Array = LIGHT_COLS[p.light]
	var k := 0

	# ---- light strings along the eaves
	for e in eaves:
		k = _string(hx, e[0], e[1], p, cols, k, 0.42)
	# ---- lights round the door frame
	if p.door_lights:
		var dl := Vector3(door.x - 0.78, floor_y, door.z + 0.14)
		var dr := Vector3(door.x + 0.78, floor_y, door.z + 0.14)
		var even := {"light": 0 if int(p.light) == 2 else p.light, "rhythm": 0}
		k = _string(hx, dl, dl + Vector3(0, 2.38, 0), even, cols, k, 0.34)
		k = _string(hx, dl + Vector3(0, 2.38, 0), dr + Vector3(0, 2.38, 0), even, cols, k, 0.34)
		k = _string(hx, dr + Vector3(0, 2.38, 0), dr, even, cols, k, 0.34)
	# ---- porch lamp beside the door
	var lamp_side := -1.0 if drive_x < door.x else 1.0
	_box(_dry, Vector3(0.14, 0.2, 0.14), hx, Vector3(door.x + lamp_side * 0.95, floor_y + 2.05, door.z + 0.12), Color("#2b2f36"))
	_bulb(hx * Vector3(door.x + lamp_side * 0.95, floor_y + 1.92, door.z + 0.14), "#ffd9a0", 1.5)

	# ---- wreath or gift ribbon on the door
	var wc := Vector3(door.x, floor_y + 1.62, door.z + 0.16)
	match int(p.wreath):
		3:
			_box(_dry, Vector3(0.16, 2.08, 0.03), hx, Vector3(door.x, floor_y + 1.05, door.z + 0.125), Color("#c8362d"))
			_box(_dry, Vector3(1.0, 0.16, 0.03), hx, Vector3(door.x, floor_y + 1.3, door.z + 0.125), Color("#c8362d"))
			_bow(hx, Vector3(door.x, floor_y + 1.3, door.z + 0.16), Color("#e0b84a"))
		_:
			var ring := Color("#2f6b3a") if int(p.wreath) != 2 else Color("#dfeaf0")
			for i in 12:
				var a := TAU * float(i) / 12.0
				Props.vc_box(_dry, Vector3(0.17, 0.15, 0.12), hx * Transform3D(Basis(Vector3(0, 0, 1), a), wc + Vector3(cos(a), sin(a), 0) * 0.33), ring.darkened(0.12 * float(i % 2)))
				_dry_n += 1
				if int(p.wreath) == 1 and i % 2 == 0:
					_bulb(hx * (wc + Vector3(cos(a) * 0.33, sin(a) * 0.33, 0.09)), String(cols[(i / 2) % cols.size()]), 0.7)
			_bow(hx, wc + Vector3(0, -0.33, 0.07), [Color("#c8362d"), Color("#e0b84a"), Color("#3b6fb5")][int(p.wreath)])

	# ---- candles in the front windows
	var wins: Array = m.get("windows", [])
	if int(p.candles) > 0:
		for wv in wins:
			var wp: Vector3 = wv
			var offs := [0.0] if int(p.candles) == 1 else [-0.22, 0.0, 0.22]
			for ox: float in offs:
				var ch := 0.2 if ox != 0.0 or int(p.candles) == 1 else 0.3
				_box(_dry, Vector3(0.05, ch, 0.05), hx, wp + Vector3(ox, -0.09 + ch * 0.5, -0.06), Color("#f4ecd8"))
				_bulb(hx * (wp + Vector3(ox, -0.09 + ch + 0.06, -0.06)), "#ffb347", 0.55)

	# ---- garland: on the porch rail if there is one, else (some houses) over the door
	var porch: Array = m.get("porch", [])
	if porch.size() >= 3:
		var pw: float = porch[0]
		var x := -pw * 0.5 + 0.15
		while x < pw * 0.5 - 0.6:
			var x2 := minf(x + 1.45, pw * 0.5 - 0.15)
			if not (x < 1.1 and x2 > -1.1):
				_swag(hx, Vector3(x, porch[2], float(porch[1]) + 0.1), Vector3(x2, porch[2], float(porch[1]) + 0.1), 0.26, cols, k)
				k += 1
			x = x2
	elif absi(seed) % 4 == 1:
		_swag(hx, Vector3(door.x - 0.95, floor_y + 2.5, door.z + 0.16), Vector3(door.x + 0.95, floor_y + 2.5, door.z + 0.16), 0.22, cols, k)

	# ---- shovelled path from the door to the sidewalk, with little snow banks
	var pc: Color = [Color("#b7b2a9"), Color("#a9a59c"), Color("#a8644f")][int(p.path)]
	var z := path_z
	var i2 := 0
	while z < walk_z - 0.05:
		var l := minf(1.0, walk_z - z)
		var gy := _gy(hx, door.x, z + l * 0.5)
		if int(p.path) == 1:
			_box_w(_dry, Vector3(0.85, 0.07, l * 0.72), hx, Vector3(door.x + (0.12 if i2 % 2 == 0 else -0.12), 0, z + l * 0.5), gy + 0.045, pc.darkened(0.06 * float(i2 % 3)))
		else:
			_box_w(_dry, Vector3(1.3, 0.07, l), hx, Vector3(door.x, 0, z + l * 0.5), gy + 0.04, pc.darkened(0.05 * float(i2 % 2)))
		for sx: float in [-1.0, 1.0]:
			_box_w(_snowy, Vector3(0.36, 0.2 + 0.07 * float((i2 + int(sx)) % 3), l), hx, Vector3(door.x + sx * 0.86, 0, z + l * 0.5), gy + 0.08, Color("#f4f7fb"))
		z += l
		i2 += 1

	# ---- the yard piece (side of the door away from the driveway)
	var side := -1.0 if drive_x > door.x else 1.0
	var yx := clampf(door.x + side * 3.1, -lot_w * 0.5 + 1.6, lot_w * 0.5 - 1.6)
	var yz := maxf(walk_z - 1.5, path_z - 0.6)
	match int(p.theme):
		0:
			_model(PROPS + "snowman_cartoon.glb", _g(hx, yx - 0.8 * side, yz, 0.2, 1.25))
			_model(PROPS + "snowman_cartoon.glb", _g(hx, yx + 0.45 * side, yz + 0.35, -0.3, 0.95))
			_model(PROPS + "snowman_cartoon.glb", _g(hx, yx + 1.35 * side, yz - 0.1, 0.5, 0.62))
		1:
			_model(HOL + "reindeer.glb", _g(hx, yx - 0.8, yz, 0.5, 2.0))
			_model(HOL + "reindeer.glb", _g(hx, yx + 0.9, yz + 0.2, -0.4, 1.7))
		2:
			var cz := path_z + 0.2
			var ci := 0
			while cz < walk_z - 0.2:
				for sx: float in [-1.0, 1.0]:
					_model(HOL + ("candy-cane-red.glb" if (ci + int(sx)) % 2 == 0 else "candy-cane-green.glb"), _g(hx, door.x + sx * 1.15, cz, sx * 0.4, 2.0))
				cz += 1.15
				ci += 1
			_model(HOL + "candy-cane-red.glb", _g(hx, yx, yz, 0.3, 3.4))
		3:
			_model(PROPS + "gift_pile.glb", _g(hx, yx, yz, 0.4, 1.4))
			_model(HOL + "present-a-cube.glb", _g(hx, yx + 1.25, yz + 0.3, 0.7, 2.0))
			_model(HOL + "present-b-round.glb", _g(hx, yx - 1.2, yz - 0.2, 0.2, 2.0))
		4:
			_model(HOL + "tree-decorated-snow.glb", _g(hx, yx, yz, 0.0, 2.3))
			var tb := hx * Vector3(yx, 0, yz)
			tb.y = _gy(hx, yx, yz)
			for j in 16:
				var t := float(j) / 15.0
				var a := float(j) * 2.4
				_bulb(tb + Vector3(cos(a), 0, sin(a)) * (0.85 * (1.0 - t) + 0.08) + Vector3(0, 0.45 + 1.9 * t, 0), String(cols[j % cols.size()]), 0.9)
			_bulb(tb + Vector3(0, 2.55, 0), "#ffd166", 2.2)
		5:
			_model(HOL + "sled-long.glb", _g(hx, yx, yz, PI * 0.5 * side, 2.4))
			_model(HOL + "present-a-rectangle.glb", _g(hx, yx, yz, 0.3, 1.5, 0.45))
			_model(HOL + "reindeer.glb", _g(hx, yx - 2.1 * side, yz, -PI * 0.5 * side, 1.9))
		6:
			var gy2 := _gy(hx, yx, yz)
			for j in 8:
				_box_w(_dry, Vector3(0.11, 0.4, 0.11), hx, Vector3(yx, 0, yz), gy2 + 0.2 + 0.4 * float(j), Color("#c8362d") if j % 2 == 0 else Color("#f6f3ea"))
			var sc := hx * Vector3(yx, 0, yz + 0.05)
			sc.y = gy2 + 3.5
			var right := hx.basis * Vector3(1, 0, 0)
			_bulb(sc, "#ffd166", 3.2)
			for j in 5:
				var a := TAU * float(j) / 5.0 + PI * 0.5
				_bulb(sc + right * cos(a) * 0.42 + Vector3(0, sin(a) * 0.42, 0), "#ffd166", 1.9)
				_bulb(sc + right * cos(a) * 0.72 + Vector3(0, sin(a) * 0.72, 0), "#fff0c8", 1.1)
		7:
			_model(HOL + "snow-bunker.glb", _g(hx, yx, yz, 0.0, 2.3))
			_model(HOL + "snow-pile.glb", _g(hx, yx + 1.5 * side, yz + 0.3, 0.8, 1.6))
			var gy3 := _gy(hx, yx, yz)
			_box_w(_dry, Vector3(0.06, 1.7, 0.06), hx, Vector3(yx - 0.9 * side, 0, yz - 0.3), gy3 + 0.85, Color("#7a5236"))
			_box_w(_dry, Vector3(0.5, 0.3, 0.03), hx, Vector3(yx - 0.9 * side + 0.28, 0, yz - 0.3), gy3 + 1.5, Color(String(BOX_COLS[p.box])))
		8:
			_model(HOL + "nutcracker.glb", _g(hx, door.x - 1.25, path_z + 0.5, 0.0, 2.6))
			_model(HOL + "nutcracker.glb", _g(hx, door.x + 1.25, path_z + 0.5, 0.0, 2.6))
			_model(HOL + "lantern.glb", _g(hx, yx, yz, 0.3, 2.2))
		_:
			_model(HOL + "gingerbread-man.glb", _g(hx, yx - 0.6, yz, 0.15, 2.4))
			_model(HOL + "gingerbread-woman.glb", _g(hx, yx + 0.6, yz, -0.15, 2.4))
			_model(HOL + "candy-cane-green.glb", _g(hx, yx - 1.5, yz + 0.2, 0.0, 2.2))
			_model(HOL + "candy-cane-red.glb", _g(hx, yx + 1.5, yz + 0.2, 0.0, 2.2))
	if p.sled:
		_model(HOL + "sled.glb", _g(hx, door.x - side * 1.7, path_z + 0.1, 0.7, 1.9))

	# ---- mailbox with the house number, beside the driveway
	var mx := clampf(drive_x - signf(drive_x - door.x) * 2.1, -lot_w * 0.5 + 0.5, lot_w * 0.5 - 0.5)
	var mz := walk_z - 0.35
	var my := _gy(hx, mx, mz)
	_box_w(_snowy, Vector3(0.1, 1.1, 0.1), hx, Vector3(mx, 0, mz), my + 0.55, Color("#7a5236"))
	_box_w(_snowy, Vector3(0.24, 0.26, 0.52), hx, Vector3(mx, 0, mz + 0.06), my + 1.2, Color(String(BOX_COLS[p.box])))
	_box_w(_dry, Vector3(0.03, 0.2, 0.08), hx, Vector3(mx + 0.135, 0, mz + 0.18), my + 1.3, Color("#d9372d"))
	_box_w(_dry, Vector3(0.4, 0.22, 0.03), hx, Vector3(mx, 0, mz + 0.34), my + 0.92, Color("#f6f3ea"))
	var lp := hx * Vector3(mx, 0, mz + 0.36)
	lp.y = my + 0.92
	_labels.append([Transform3D(Basis(Vector3.UP, _yaw(hx)), lp), str(int(m.get("number", 100 + (absi(seed) * 2) % 900)))])

	# ---- fence along the left edge of the lot and along the sidewalk
	if int(p.fence) > 0:
		var fx0 := -lot_w * 0.5 + 0.15
		var fzz := walk_z - 0.15
		_fence(hx, Vector2(fx0, door.z - 0.5), Vector2(fx0, fzz), int(p.fence), cols)
		if drive_x < door.x:
			if drive_x - 1.9 - fx0 > 1.2:
				_fence(hx, Vector2(fx0, fzz), Vector2(drive_x - 1.9, fzz), int(p.fence), cols)
			if door.x - 0.95 - (drive_x + 1.9) > 1.2:
				_fence(hx, Vector2(drive_x + 1.9, fzz), Vector2(door.x - 0.95, fzz), int(p.fence), cols)
		else:
			_fence(hx, Vector2(fx0, fzz), Vector2(door.x - 0.95, fzz), int(p.fence), cols)
	return signature(seed)


## Builds everything collected by decorate() since the last flush under `parent` (which must sit at the world origin).
static func flush(parent: Node3D) -> void:
	_ensure()
	var n := Node3D.new()
	n.name = "HouseDecor"
	parent.add_child(n)
	if _bulb_mesh == null:
		_bulb_mesh = SphereMesh.new()
		_bulb_mesh.radius = 0.075
		_bulb_mesh.height = 0.15
		_bulb_mesh.radial_segments = 6
		_bulb_mesh.rings = 3
	for col: String in _bulbs:
		var arr: Array = _bulbs[col]
		if arr.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _bulb_mesh
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Bulbs"
		mmi.multimesh = mm
		if not _mats.has(col):
			_mats[col] = Toon.mat(Color(col), 0.0, 6.0)
		mmi.material_override = _mats[col]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 240.0 * Settings.view_scale()
		n.add_child(mmi)
	if _snowy_n > 0:
		Props.vc_commit(_snowy, n, 1.0, 190.0, false)
	if _dry_n > 0:
		Props.vc_commit(_dry, n, 0.08, 190.0, false)
	for path: String in _models:
		MapDressing.scatter(n, path, _models[path], 0.35, false, 120.0)
	for row in _labels:
		var lbl := Label3D.new()
		lbl.text = row[1]
		lbl.font_size = 44
		lbl.pixel_size = 0.0042
		lbl.outline_size = 0
		lbl.modulate = Color("#2b2f36")
		lbl.transform = row[0]
		lbl.visibility_range_end = 38.0
		n.add_child(lbl)
	_bulbs = {}
	_models = {}
	_labels = []
	_snowy = null
	_dry = null
	_snowy_n = 0
	_dry_n = 0


# ------------------------------------------------------------------------------------------------ helpers
static func _ensure() -> void:
	if _snowy == null:
		_snowy = Props.vc_begin()
		_snowy_n = 0
	if _dry == null:
		_dry = Props.vc_begin()
		_dry_n = 0


## World placement of the house without any scale (works for scaled model nodes too).
static func _world_xf(house: Node3D) -> Transform3D:
	var t := house.transform
	if house.is_inside_tree():
		t = house.global_transform
	else:
		var p := house.get_parent()
		while p != null and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
	var zb := t.basis.z
	return Transform3D(Basis(Vector3.UP, atan2(zb.x, zb.z)), t.origin)


static func _yaw(hx: Transform3D) -> float:
	return atan2(hx.basis.z.x, hx.basis.z.z)


## Ground height under a point given in the house's own x / z.
static func _gy(hx: Transform3D, lx: float, lz: float) -> float:
	var wp := hx * Vector3(lx, 0, lz)
	return MapBuilder.height(wp.x, wp.z)


## Placement of a model standing on the ground at the house's own x / z.
static func _g(hx: Transform3D, lx: float, lz: float, yaw: float, s: float, y_off: float = 0.0) -> Transform3D:
	var wp := hx * Vector3(lx, 0, lz)
	wp.y = MapBuilder.height(wp.x, wp.z) + y_off
	return Transform3D(Basis(Vector3.UP, _yaw(hx) + yaw).scaled(Vector3.ONE * s), wp)


static func _model(path: String, xf: Transform3D) -> void:
	if not _models.has(path):
		_models[path] = []
	(_models[path] as Array).append(xf)


static func _bulb(world_pos: Vector3, col: String, s: float = 1.0) -> void:
	if not _bulbs.has(col):
		_bulbs[col] = []
	(_bulbs[col] as Array).append(Transform3D(Basis().scaled(Vector3.ONE * s), world_pos))


## Box at a point in the house's own space (y measured from the house origin).
static func _box(st: SurfaceTool, size: Vector3, hx: Transform3D, c: Vector3, col: Color) -> void:
	Props.vc_box(st, size, hx * Transform3D(Basis(), c), col)
	if st == _snowy:
		_snowy_n += 1
	else:
		_dry_n += 1


## Box at the house's own x / z but at a WORLD height (things that stand on the sloping ground).
static func _box_w(st: SurfaceTool, size: Vector3, hx: Transform3D, c: Vector3, world_y: float, col: Color) -> void:
	var wp := hx * Vector3(c.x, 0, c.z)
	wp.y = world_y
	Props.vc_box(st, size, Transform3D(hx.basis, wp), col)
	if st == _snowy:
		_snowy_n += 1
	else:
		_dry_n += 1


static func _bow(hx: Transform3D, c: Vector3, col: Color) -> void:
	_box(_dry, Vector3(0.12, 0.12, 0.08), hx, c, col)
	for sx: float in [-1.0, 1.0]:
		Props.vc_box(_dry, Vector3(0.22, 0.13, 0.05), hx * Transform3D(Basis(Vector3(0, 0, 1), sx * 0.35), c + Vector3(sx * 0.15, 0.03, 0)), col)
		Props.vc_box(_dry, Vector3(0.07, 0.24, 0.04), hx * Transform3D(Basis(Vector3(0, 0, 1), sx * 0.3), c + Vector3(sx * 0.08, -0.16, 0)), col.darkened(0.15))
		_dry_n += 2


## One string of bulbs from a to b (house space). Returns the running colour counter.
static func _string(hx: Transform3D, a: Vector3, b: Vector3, p: Dictionary, cols: Array, k: int, spacing: float) -> int:
	var length := a.distance_to(b)
	var n := maxi(2, int(length / spacing))
	var swags := maxf(1.0, roundf(length / 2.2))
	for i in n + 1:
		var t := float(i) / float(n)
		var pos := a.lerp(b, t)
		match int(p.rhythm):
			1:
				if i % 3 == 2:
					continue
			2:
				pos.y -= 0.26 * absf(sin(t * PI * swags))
		var col := String(cols[k % cols.size()])
		k += 1
		_bulb(hx * pos, col, 1.0)
		if int(p.light) == 2:
			var drops: int = [1, 3, 2, 4, 1, 2][i % 6]
			for d in drops:
				_bulb(hx * (pos - Vector3(0, 0.15 * float(d + 1), 0)), col, 0.72)
	return k


## A green garland hanging between two hooks, with a bow at each end and a few lights.
static func _swag(hx: Transform3D, a: Vector3, b: Vector3, sag: float, cols: Array, k: int) -> void:
	var prev := a
	for i in range(1, 6):
		var t := float(i) / 5.0
		var pt := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		Props.vc_beam(_dry, hx * prev, hx * pt, 0.13, Color("#2f6b3a").darkened(0.1 * float(i % 2)))
		_dry_n += 1
		if i < 5:
			_bulb(hx * (pt + Vector3(0, 0, 0.08)), String(cols[(k + i) % cols.size()]), 0.8)
		prev = pt
	_bow(hx, a + Vector3(0, 0, 0.08), Color("#c8362d"))
	_bow(hx, b + Vector3(0, 0, 0.08), Color("#c8362d"))


## A fence from a to b (house x / z) that follows the ground.
static func _fence(hx: Transform3D, a: Vector2, b: Vector2, kind: int, cols: Array) -> void:
	var length := a.distance_to(b)
	if length < 0.8:
		return
	var dir := (b - a) / length
	var wdir := (hx.basis * Vector3(dir.x, 0, dir.y)).normalized()
	var along := Basis(Vector3.UP, atan2(wdir.x, wdir.z))
	var step: float = [0.0, 0.45, 1.5, 1.5][kind]
	var n := maxi(1, int(roundf(length / step)))
	var prev_top := Vector3.ZERO
	for i in n + 1:
		var q := a + dir * (length * float(i) / float(n))
		var wp := hx * Vector3(q.x, 0, q.y)
		wp.y = MapBuilder.height(wp.x, wp.z)
		match kind:
			1:
				Props.vc_box(_snowy, Vector3(0.03, 0.85, 0.1), Transform3D(along, wp + Vector3(0, 0.45, 0)), Color("#f6f3ea"))
				_snowy_n += 1
				if i > 0:
					Props.vc_beam(_snowy, prev_top + Vector3(0, 0.3, 0), wp + Vector3(0, 0.3, 0), 0.06, Color("#ece7da"))
					Props.vc_beam(_snowy, prev_top + Vector3(0, 0.68, 0), wp + Vector3(0, 0.68, 0), 0.06, Color("#ece7da"))
			2:
				if i > 0:
					var mid := (prev_top + wp) * 0.5
					var seg := prev_top.distance_to(wp)
					Props.vc_box(_snowy, Vector3(0.55, 0.78, seg + 0.02), Transform3D(along, mid + Vector3(0, 0.39, 0)), Color("#3f6b3a").darkened(0.08 * float(i % 2)))
					_snowy_n += 1
					for j in 3:
						_bulb(prev_top.lerp(wp, (float(j) + 0.5) / 3.0) + Vector3(0, 0.55 + 0.1 * float(j % 2), 0) + hx.basis * Vector3(0, 0, 0.3), String(cols[(i + j) % cols.size()]), 0.85)
			3:
				for j in 4:
					Props.vc_box(_snowy, Vector3(0.13, 0.23, 0.13), Transform3D(along, wp + Vector3(0, 0.115 + 0.23 * float(j), 0)), Color("#c8362d") if j % 2 == 0 else Color("#f6f3ea"))
				_bulb(wp + Vector3(0, 1.0, 0), "#ffd9a0", 1.3)
				_snowy_n += 4
				if i > 0:
					var mid2 := (prev_top + wp) * 0.5 + Vector3(0, 0.58, 0)
					Props.vc_beam(_snowy, prev_top + Vector3(0, 0.8, 0), mid2, 0.05, Color("#c8362d"))
					Props.vc_beam(_snowy, mid2, wp + Vector3(0, 0.8, 0), 0.05, Color("#c8362d"))
		prev_top = wp
