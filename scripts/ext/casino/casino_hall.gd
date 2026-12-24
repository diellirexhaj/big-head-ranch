class_name CasinoHall
extends Node3D
## "The Lucky Reindeer": a small walk-in casino on Riverside Row (door faces south, across from New Evergreen).
## Boxes + shared toon materials. Inside: carpet, warm lamps, a chip counter with a cashier, two Holly Jolly
## Reels machines, the Wreath Wheel, stools, a garland. The machines only PLAY the host's results.

const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const FONT_XMAS := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const SCREEN_SHADER := "res://scripts/ext/casino/casino_screen.gdshader"
const X0 := 316.0   # west wall
const X1 := 336.0   # east wall
const Z0 := 270.0   # back wall (north)
const Z1 := 286.0   # front wall (south) with the door
const HH := 3.9
const DOOR_W := 3.0
const DOOR_H := 3.0
const C_WALL := Color("#2d4a3b")
const C_TRIM := Color("#efe6d2")
const C_WOOD := Color("#6b3f2a")
const C_PLASTER := Color("#e6d3b0")
const C_CARPET := Color("#6a2430")
const C_GOLD := Color("#d9a441")
const WARM := Color("#ffcf8a")
## Where the machines stand (world x, z) and which way they look.
const SLOT_POS: Array[Vector2] = [Vector2(335.25, 273.3), Vector2(335.25, 274.8), Vector2(335.25, 276.3), Vector2(335.25, 277.8), Vector2(335.25, 279.3)]
const SLOT_COLS: Array[String] = ["#8a2a34", "#2f5a43", "#6b3f2a", "#8a2a34", "#2f5a43"]
const WHEEL_POS := Vector2(330.6, 270.42)
const COUNTER_POS := Vector2(320.6, 272.3)

var gy := 0.0
var reels: Array[CasinoReels] = []
var slot_vps: Array[SubViewport] = []
var slot_nodes: Array[Node3D] = []
var wheel_vp: SubViewport
var wheel_disc: Node3D
var wheel_angle := 0.0
var _w_from := 0.0
var _w_to := 0.0
var _w_t := -1.0
var _w_win := 0
var _w_who := ""
var _w_tick := 0
var _w_label: Label3D
var _seen: Array[int] = []
var _body: StaticBody3D
## Everything inside goes under _in, which is hidden unless the camera is in or right at the hall.
var _in: Node3D
var _target: Node3D
var _world: Node3D
var _snow_hidden := false
var _near := false
var _check_t := 0.0


static func make(root: Node3D) -> CasinoHall:
	var h := CasinoHall.new()
	h.name = "CasinoHall"
	h._world = root
	h.gy = 0.0 if MapPlan.rehoused("casino") else MapBuilder.height(CasinoExt.CENTER.x, CasinoExt.CENTER.z)   # --- rh1 seat ---
	root.add_child(h)
	return h


func _ready() -> void:
	position = Vector3(0, gy, 0)
	if MapPlan.rehoused("casino"):   # --- rh1 seat --- the whole hall on its pad of the new map, today's numbers inside
		transform = MapPlan.rehouse_xf("casino")
	for i in CasinoRules.MACHINES:
		_seen.append(-1)
	_in = Node3D.new()
	_in.name = "Inside"
	add_child(_in)
	_target = self
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("surface", "wood")
	add_child(_body)
	_shell()
	_front()
	_target = _in
	_inside()
	_machines()
	_cosy()
	_target = _in
	Game.ext_changed.connect(_on_ext)
	refresh()
	_clear_plot.call_deferred()


## Other builders (yard trees, filler scenery) do not know this plot. Hide whatever stands on it:
## tree instances in any MultiMesh, their trunk colliders, and loose scenery pieces. Same on every PC.
const PLOT := Rect2(313.0, 267.0, 26.0, 26.0)


func _clear_plot() -> void:
	if _world == null or MapPlan.rehoused("casino"):   # --- rh1 seat --- the plan's pad is clear already
		return
	var hidden := 0
	var stack: Array[Node] = [_world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == self:
			continue
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm and mm.transform_format == MultiMesh.TRANSFORM_3D:
				var gt := mmi.global_transform
				for i in mm.instance_count:
					var t := mm.get_instance_transform(i)
					var o := gt * t.origin
					if PLOT.has_point(Vector2(o.x, o.z)) and t.basis.get_scale().x > 0.01:
						mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), t.origin + Vector3.DOWN * 60.0))
						hidden += 1
		elif n is CollisionShape3D and (n as CollisionShape3D).shape is CylinderShape3D:
			var cp := (n as CollisionShape3D).global_position
			if PLOT.has_point(Vector2(cp.x, cp.z)):
				(n as CollisionShape3D).disabled = true
				hidden += 1
		for c: Node in n.get_children():
			stack.append(c)
	if hidden > 0:
		print("[casino] cleared %d scenery pieces off the casino plot" % hidden)


func _box(size: Vector3, pos: Vector3, mat: Material, solid: bool = false, far: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if far > 0.0:
		mi.visibility_range_end = far
	(parent if parent else _target).add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		_body.add_child(cs)
	return mi


func _cyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, far: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	if far > 0.0:
		mi.visibility_range_end = far
	(parent if parent else _target).add_child(mi)
	return mi


func _label(text: String, pos: Vector3, yaw: float, size: int, px: float, col: Color, font: String = FONT, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.position = pos
	l.rotation.y = yaw
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(font):
		l.font = load(font)
	(parent if parent else _target).add_child(l)
	return l


func _dots(spots: Array, col: Color, r: float, glow: float, far: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0, glow)
	mmi.visibility_range_end = far
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target.add_child(mmi)


func _light(pos: Vector3, energy: float, rng: float, col: Color = WARM) -> void:
	var l := OmniLight3D.new()
	l.omni_range = rng
	l.omni_attenuation = 0.9
	l.light_energy = energy
	l.light_color = col
	l.shadow_enabled = false
	l.position = pos
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 10.0
	_target.add_child(l)


# ------------------------------------------------------------------ building

func _shell() -> void:
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	var dx := X1 - X0
	var dz := Z1 - Z0
	var wall := Toon.mat(C_WALL, 0.0)
	# floor: carpet with a gold border, a stone forecourt and a path to Riverside Row
	_box(Vector3(dx, 0.12, dz), Vector3(cx, 0.0, cz), Toon.mat(C_CARPET, 0.0), true)
	for zb: float in [Z0 + 0.7, Z1 - 0.7]:
		_box(Vector3(dx - 1.2, 0.02, 0.12), Vector3(cx, 0.07, zb), Toon.mat(C_GOLD, 0.0), false, 50.0)
	for xb: float in [X0 + 0.7, X1 - 0.7]:
		_box(Vector3(0.12, 0.02, dz - 1.4), Vector3(xb, 0.07, cz), Toon.mat(C_GOLD, 0.0), false, 50.0)
	_box(Vector3(2.4, 0.02, dz - 4.0), Vector3(cx, 0.072, cz + 1.5), Toon.mat(Color("#3f6b4f"), 0.0), false, 50.0)
	_box(Vector3(7.0, 0.1, 3.2), Vector3(cx, 0.0, Z1 + 1.6), Toon.mat(Color("#a39a8c"), 0.35), true)
	_box(Vector3(3.0, 0.08, 4.4), Vector3(cx, 0.0, Z1 + 5.4), Toon.mat(Color("#a39a8c"), 0.6), true)
	# walls: back, sides, front with the doorway
	_box(Vector3(dx + 0.3, HH, 0.3), Vector3(cx, HH * 0.5, Z0), wall, true)
	_box(Vector3(0.3, HH, dz), Vector3(X0, HH * 0.5, cz), wall, true)
	_box(Vector3(0.3, HH, dz), Vector3(X1, HH * 0.5, cz), wall, true)
	var seg := (dx - DOOR_W) * 0.5
	_box(Vector3(seg + 0.3, HH, 0.3), Vector3(X0 + seg * 0.5 - 0.15, HH * 0.5, Z1), wall, true)
	_box(Vector3(seg + 0.3, HH, 0.3), Vector3(X1 - seg * 0.5 + 0.15, HH * 0.5, Z1), wall, true)
	_box(Vector3(DOOR_W, HH - DOOR_H, 0.3), Vector3(cx, (HH + DOOR_H) * 0.5, Z1), wall, true)
	# inside skin: dark wood below, warm plaster above, a cream rail between
	var wood := Toon.mat(C_WOOD, 0.0)
	var plaster := Toon.mat(C_PLASTER, 0.0)
	var rail := Toon.mat(C_TRIM, 0.0)
	var inner := [
		[Vector3(dx - 0.3, 0.0, 0.04), Vector3(cx, 0.0, Z0 + 0.17)],
		[Vector3(0.04, 0.0, dz - 0.3), Vector3(X0 + 0.17, 0.0, cz)],
		[Vector3(0.04, 0.0, dz - 0.3), Vector3(X1 - 0.17, 0.0, cz)],
		[Vector3(seg - 0.1, 0.0, 0.04), Vector3(X0 + seg * 0.5 + 0.1, 0.0, Z1 - 0.17)],
		[Vector3(seg - 0.1, 0.0, 0.04), Vector3(X1 - seg * 0.5 - 0.1, 0.0, Z1 - 0.17)],
	]
	for w: Array in inner:
		var sz: Vector3 = w[0]
		var p: Vector3 = w[1]
		_box(Vector3(sz.x, 1.2, sz.z), Vector3(p.x, 0.6, p.z), wood)
		_box(Vector3(sz.x, HH - 1.2, sz.z), Vector3(p.x, 1.2 + (HH - 1.2) * 0.5, p.z), plaster)
		_box(Vector3(sz.x + (0.06 if sz.x > 0.1 else 0.0), 0.08, sz.z + (0.06 if sz.z > 0.1 else 0.0)), Vector3(p.x, 1.22, p.z), rail, false, 50.0)
	# ceiling (dark wood) with beams
	_box(Vector3(dx - 0.3, 0.05, dz - 0.3), Vector3(cx, HH - 0.03, cz), Toon.mat(Color("#3b2418"), 0.0))
	for i in 4:
		_box(Vector3(dx - 0.3, 0.18, 0.22), Vector3(cx, HH - 0.14, Z0 + 3.2 + i * 3.2), Toon.mat(Color("#4a2c1c"), 0.0), false, 50.0)
	# roof and a cream cornice
	_box(Vector3(dx + 0.8, 0.3, dz + 0.8), Vector3(cx, HH + 0.15, cz), Toon.mat(Color("#3a4f45"), 1.0), true)
	var trim := Toon.mat(C_TRIM, 1.0)
	_box(Vector3(dx + 1.1, 0.4, 0.45), Vector3(cx, HH + 0.35, Z1 + 0.3), trim)
	_box(Vector3(dx + 1.1, 0.4, 0.45), Vector3(cx, HH + 0.35, Z0 - 0.3), trim)
	_box(Vector3(0.45, 0.4, dz + 0.2), Vector3(X0 - 0.3, HH + 0.35, cz), trim)
	_box(Vector3(0.45, 0.4, dz + 0.2), Vector3(X1 + 0.3, HH + 0.35, cz), trim)
	for xc: float in [X0, X1, cx - DOOR_W * 0.5 - 1.25, cx + DOOR_W * 0.5 + 1.25]:
		_box(Vector3(0.5, HH, 0.36), Vector3(xc, HH * 0.5, Z1 + 0.12), Toon.mat(C_TRIM, 0.0))
		_box(Vector3(0.62, 0.3, 0.46), Vector3(xc, 0.15, Z1 + 0.14), Toon.mat(Color("#4a3a32"), 0.6))
	var par := Toon.mat(Color("#2d4a3b"), 1.0)
	_box(Vector3(dx + 1.0, 0.55, 0.3), Vector3(cx, HH + 0.82, Z0 - 0.3), par)
	_box(Vector3(0.3, 0.55, dz + 0.6), Vector3(X0 - 0.3, HH + 0.82, cz), par)
	_box(Vector3(0.3, 0.55, dz + 0.6), Vector3(X1 + 0.3, HH + 0.82, cz), par)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(2.7, 0.55, 0.3), Vector3(cx + sx * (dx * 0.5 - 0.85), HH + 0.82, Z1 + 0.3), par)


func _front() -> void:
	var cx := (X0 + X1) * 0.5
	var fz := Z1 + 0.16
	var trim := Toon.mat(C_TRIM, 0.0)
	# door frame, green awning, red mat
	_box(Vector3(0.22, DOOR_H + 0.15, 0.36), Vector3(cx - DOOR_W * 0.5 - 0.1, (DOOR_H + 0.15) * 0.5, Z1), trim)
	_box(Vector3(0.22, DOOR_H + 0.15, 0.36), Vector3(cx + DOOR_W * 0.5 + 0.1, (DOOR_H + 0.15) * 0.5, Z1), trim)
	_box(Vector3(DOOR_W + 0.42, 0.22, 0.36), Vector3(cx, DOOR_H + 0.11, Z1), trim)
	var brass := Toon.mat(C_GOLD, 0.0)
	var cw := DOOR_W + 2.6
	_box(Vector3(cw, 0.22, 2.8), Vector3(cx, DOOR_H + 0.3, Z1 + 1.4), Toon.mat(Color("#1f3a2e"), 1.0))
	_box(Vector3(cw + 0.1, 0.12, 0.1), Vector3(cx, DOOR_H + 0.3, Z1 + 2.82), brass)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.1, 0.12, 2.8), Vector3(cx + sx * (cw * 0.5 + 0.02), DOOR_H + 0.3, Z1 + 1.4), brass)
		_cyl(0.07, 0.08, DOOR_H + 0.2, Vector3(cx + sx * (cw * 0.5 - 0.15), (DOOR_H + 0.2) * 0.5, Z1 + 2.65), brass, 160.0)
	var cb: Array = []
	for i in 13:
		cb.append(Vector3(cx - cw * 0.5 + 0.2 + i * (cw - 0.4) / 12.0, DOOR_H + 0.14, Z1 + 2.72))
	for i in 5:
		for sx: float in [-1.0, 1.0]:
			cb.append(Vector3(cx + sx * (cw * 0.5 - 0.08), DOOR_H + 0.14, Z1 + 0.5 + i * 0.5))
	_dots(cb, Color("#ffd27a"), 0.07, 2.6, 160.0)
	_box(Vector3(1.5, 0.03, 4.4), Vector3(cx, 0.075, Z1 + 3.9), Toon.mat(Color("#8a1f2a"), 0.0), false, 80.0)
	for sx: float in [-1.0, 1.0]:
		var posts: Array[Vector3] = []
		for k in 3:
			posts.append(Vector3(cx + sx * 1.15, 0, Z1 + 2.3 + k * 1.3))
		for pp: Vector3 in posts:
			_cyl(0.035, 0.05, 0.95, pp + Vector3(0, 0.48, 0), brass, 80.0)
			_dots([pp + Vector3(0, 0.98, 0)], C_GOLD, 0.06, 0.6, 80.0)
		for k in 2:
			var rope := _box(Vector3(0.05, 0.05, 1.3), (posts[k] + posts[k + 1]) * 0.5 + Vector3(0, 0.78, 0), Toon.mat(Color("#9e2229"), 0.0), false, 80.0)
			rope.scale = Vector3(1, 1, 1)
	# an entry screen just inside the door: from the street you look at a warm, lit wall, not into the dark
	var sz := Z1 - 2.3
	_box(Vector3(4.2, 2.7, 0.2), Vector3(cx, 1.35, sz), Toon.mat(Color("#5a3220"), 0.0), true)
	_box(Vector3(4.3, 0.1, 0.26), Vector3(cx, 2.72, sz), Toon.mat(C_GOLD, 0.0))
	_box(Vector3(2.6, 1.2, 0.04), Vector3(cx, 1.75, sz + 0.12), Toon.mat(Color("#18241e"), 0.0))
	_box(Vector3(2.7, 0.05, 0.05), Vector3(cx, 2.37, sz + 0.13), Toon.mat(C_GOLD, 0.0, 1.2))
	_box(Vector3(2.7, 0.05, 0.05), Vector3(cx, 1.13, sz + 0.13), Toon.mat(C_GOLD, 0.0, 1.2))
	_label("Welcome in from\nthe cold!", Vector3(cx, 1.78, sz + 0.15), 0.0, 96, 0.0046, Color("#ffd479"), FONT_XMAS)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.22, 0.3, 0.12), Vector3(cx + sx * 1.75, 2.0, sz + 0.16), Toon.mat(WARM, 0.0, 2.4), false, 60.0)
	_box(Vector3(4.2, 2.7, 0.04), Vector3(cx, 1.35, sz - 0.12), Toon.mat(Color("#5a3220"), 0.0))
	# a wreath over the door
	var wr := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.56
	tm.rings = 18
	tm.ring_segments = 8
	wr.mesh = tm
	wr.material_override = Toon.mat(Color("#2f7d4a"), 0.3)
	wr.position = Vector3(cx, DOOR_H + 0.95, fz + 0.06)
	wr.rotation.x = PI * 0.5
	wr.visibility_range_end = 120.0
	add_child(wr)
	_box(Vector3(0.36, 0.2, 0.08), Vector3(cx, DOOR_H + 0.55, fz + 0.14), Toon.mat(Color("#c8323a"), 0.0), false, 100.0)
	# two warm shop windows
	var seg := (X1 - X0 - DOOR_W) * 0.5
	var wins := [[X0 + seg * 0.5 + 0.1, "CHIPS & CHEER"], [X1 - seg * 0.5 - 0.1, "PLAY MONEY ONLY"]]
	for w: Array in wins:
		var wx: float = w[0]
		_box(Vector3(4.6, 1.75, 0.08), Vector3(wx, 1.6, fz + 0.0), Toon.mat(Color("#c98a4a"), 0.0, 0.7))
		_box(Vector3(4.5, 0.75, 0.04), Vector3(wx, 1.12, fz + 0.04), Toon.mat(Color("#7a1f2a"), 0.0, 0.35))
		for sxw: float in [-1.0, 1.0]:
			_box(Vector3(0.5, 1.75, 0.04), Vector3(wx + sxw * 2.05, 1.6, fz + 0.035), Toon.mat(Color("#5a1d22"), 0.0, 0.2), false, 120.0)
		_box(Vector3(4.6, 0.5, 0.06), Vector3(wx, 2.86, fz + 0.03), Toon.mat(Color("#18241e"), 0.0))
		_box(Vector3(4.9, 0.12, 0.16), Vector3(wx, 3.16, fz + 0.06), trim)
		_box(Vector3(4.9, 0.12, 0.16), Vector3(wx, 2.55, fz + 0.06), trim)
		_box(Vector3(4.9, 0.12, 0.16), Vector3(wx, 0.7, fz + 0.06), trim)
		for k in 5:
			_box(Vector3(0.1, 2.5, 0.14), Vector3(wx - 2.39 + k * 1.195, 1.9, fz + 0.06), trim)
		_box(Vector3(5.1, 0.1, 0.3), Vector3(wx, 0.62, fz + 0.14), Toon.mat(C_TRIM, 1.0))
		_label(String(w[1]), Vector3(wx, 2.86, fz + 0.08), 0.0, 72, 0.0048, Color("#ffd479"))
	# lanterns either side of the door
	for sx: float in [-1.0, 1.0]:
		var lx := cx + sx * (DOOR_W * 0.5 + 0.7)
		_box(Vector3(0.1, 0.5, 0.1), Vector3(lx, 2.55, fz + 0.12), Toon.mat(Color("#2b1d16"), 0.0), false, 90.0)
		_box(Vector3(0.3, 0.42, 0.3), Vector3(lx, 2.25, fz + 0.3), Toon.mat(WARM, 0.0, 2.2), false, 120.0)
		_box(Vector3(0.36, 0.06, 0.36), Vector3(lx, 2.49, fz + 0.3), Toon.mat(Color("#2b1d16"), 0.6), false, 90.0)
	_light(Vector3(cx, 2.6, Z1 + 1.6), 1.1, 7.0)
	# the sign: dark board on the roof edge, gold letters, a ring of warm bulbs
	var sy := HH + 1.45
	_box(Vector3(14.0, 1.9, 0.3), Vector3(cx, sy, Z1 + 0.3), Toon.mat(Color("#18241e"), 0.0))
	_box(Vector3(14.2, 0.12, 0.36), Vector3(cx, sy + 1.0, Z1 + 0.3), Toon.mat(C_TRIM, 1.0))
	_box(Vector3(14.2, 0.1, 0.34), Vector3(cx, sy - 0.98, Z1 + 0.3), Toon.mat(C_GOLD, 0.0, 1.2))
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.16, 1.2, 0.16), Vector3(cx + sx * 6.4, HH + 0.4, Z1 + 0.15), Toon.mat(Color("#2b1d16"), 0.5))
	_label("The Lucky Reindeer", Vector3(cx, sy + 0.04, Z1 + 0.47), 0.0, 176, 0.0068, Color("#ffd479"), FONT_XMAS)
	var gold: Array = []
	var red: Array = []
	for i in 29:
		var bx := cx - 6.8 + i * (13.6 / 28.0)
		(gold if i % 2 == 0 else red).append(Vector3(bx, sy + 0.82, Z1 + 0.49))
		(red if i % 2 == 0 else gold).append(Vector3(bx, sy - 0.8, Z1 + 0.49))
	_dots(gold, Color("#ffd27a"), 0.085, 2.6, 220.0)
	_dots(red, Color("#ff6a5a"), 0.085, 2.2, 220.0)
	# little trees in pots at the front corners
	for sx: float in [-1.0, 1.0]:
		var tx := cx + sx * (X1 - X0) * 0.5 - sx * 0.6
		_box(Vector3(0.55, 0.5, 0.55), Vector3(tx, 0.3, Z1 + 0.95), Toon.mat(Color("#b3273a"), 0.0), false, 80.0)
		for j in 3:
			_cyl(0.0, 0.55 - j * 0.13, 0.75, Vector3(tx, 0.9 + j * 0.45, Z1 + 0.95), Toon.mat(Color("#2f8f5b"), 1.0), 80.0)
		_box(Vector3(0.14, 0.14, 0.14), Vector3(tx, 2.22, Z1 + 0.95), Toon.mat(Color("#ffd24a"), 0.0, 1.8), false, 60.0)


func _inside() -> void:
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	var into_e := PI * 0.5   # things on the west wall look east
	# amber pendant lamps over both felt tables and the cashier desk, each with its own pool of warm light
	# (4 real lights inside incl. the bar, + the fire: 7 for the whole place, no shadows)
	for p: Vector2 in [Vector2(322.6, cz + 0.8), Vector2(329.4, 280.4), Vector2(COUNTER_POS.x, COUNTER_POS.y + 0.3)]:
		_box(Vector3(0.03, 0.9, 0.03), Vector3(p.x, HH - 0.5, p.y), Toon.mat(Color("#2b1d16"), 0.0), false, 40.0)
		_cyl(0.12, 0.42, 0.32, Vector3(p.x, HH - 1.05, p.y), Toon.mat(Color("#b8742a"), 0.0, 0.35), 50.0)
		_box(Vector3(0.22, 0.12, 0.22), Vector3(p.x, HH - 1.24, p.y), Toon.mat(WARM, 0.0, 2.6), false, 50.0)
	_light(Vector3(322.6, HH - 1.5, cz + 0.8), 2.0, 6.5)
	_light(Vector3(329.4, HH - 1.5, 280.4), 2.0, 6.5)
	_light(Vector3(COUNTER_POS.x, HH - 1.5, COUNTER_POS.y + 0.5), 1.8, 6.0)
	# ----- chip counter with the cashier (back wall, west part)
	var wood := Toon.mat(Color("#7a4a2e"), 0.0)
	var top := Toon.mat(Color("#3b2418"), 0.0)
	_box(Vector3(5.6, 1.05, 0.8), Vector3(COUNTER_POS.x, 0.55, COUNTER_POS.y), wood, true)
	_box(Vector3(5.8, 0.08, 0.95), Vector3(COUNTER_POS.x, 1.1, COUNTER_POS.y), top)
	_box(Vector3(5.62, 0.06, 0.02), Vector3(COUNTER_POS.x, 0.75, COUNTER_POS.y + 0.41), Toon.mat(C_GOLD, 0.0), false, 40.0)
	# chip stacks on the counter (red, green, gold)
	var chip_cols := [Color("#b8323a"), Color("#2f7d4a"), Color("#e0b04a"), Color("#f2ead8")]
	for i in 6:
		var h := 0.06 + (i * 37 % 5) * 0.035
		_cyl(0.07, 0.07, h, Vector3(COUNTER_POS.x - 2.3 + i * 0.17, 1.14 + h * 0.5, COUNTER_POS.y + 0.05 * (i % 2)), Toon.mat(chip_cols[i % 4], 0.0), 30.0)
	_box(Vector3(0.5, 0.3, 0.35), Vector3(COUNTER_POS.x + 1.9, 1.29, COUNTER_POS.y - 0.05), Toon.mat(Color("#3a3f48"), 0.0), false, 40.0)
	# board over the counter
	_box(Vector3(3.4, 0.62, 0.06), Vector3(COUNTER_POS.x, 2.6, Z0 + 0.22), Toon.mat(Color("#18241e"), 0.0))
	_box(Vector3(3.5, 0.06, 0.08), Vector3(COUNTER_POS.x, 2.93, Z0 + 0.23), Toon.mat(C_GOLD, 0.0, 1.0), false, 50.0)
	_label("CHIPS  ·  CASHIER", Vector3(COUNTER_POS.x, 2.62, Z0 + 0.27), 0.0, 84, 0.0048, Color("#ffd479"))
	_label("$1 a chip  ·  50 a day each  ·  play money only", Vector3(COUNTER_POS.x, 0.42, COUNTER_POS.y + 0.43), 0.0, 48, 0.0042, Color("#ffd479"))
	if _world and _world.has_method("_make_npc"):
		var app := {"char": "suit", "body": 1, "frame": "f", "skin": Settings.SKIN_TONES[2 % Settings.SKIN_TONES.size()],
			"hair": Settings.HAIR_STYLES[3 % Settings.HAIR_STYLES.size()], "hair_color": Settings.HAIR_COLORS[1 % Settings.HAIR_COLORS.size()],
			"shirt": "#7a2230", "pants": "#2b2b33", "shoes": "#2d3436", "hat": "none", "hat_color": "#c0392b", "top": "sweater"}
		var npc: Node3D = _world._make_npc("Clementine", app, Vector3(COUNTER_POS.x - 0.6, gy + 0.06, COUNTER_POS.y - 0.95), PI)
		if npc:
			npc.reparent(_in)
			var mark := npc.get_node_or_null("Mark")
			if mark:
				mark.queue_free()
	Interactable.make(self, to_global(Vector3(COUNTER_POS.x, 1.0, COUNTER_POS.y + 1.0)), 1.9,   # --- rh1 seat --- to_global: on its pad too
		func(_p: Node) -> String: return "E: Chips counter (buy or cash out)",
		func(_p: Node) -> void: CasinoPanel.open(self, -1), "CasinoCounter")
	# stools at the counter and a couple of little tables by the west wall
	var seat := Toon.mat(Color("#8a2a34"), 0.0)
	var leg := Toon.mat(Color("#2b1d16"), 0.0)
	for sx: float in [-1.6, 0.6]:
		_stool(Vector3(COUNTER_POS.x + sx, 0, COUNTER_POS.y + 1.15), seat, leg)
	for tz: float in [cz + 0.5, cz + 4.2]:
		_cyl(0.55, 0.55, 0.06, Vector3(X0 + 1.6, 0.82, tz), top, 50.0)
		_cyl(0.06, 0.06, 0.8, Vector3(X0 + 1.6, 0.42, tz), leg, 50.0)
		_cyl(0.07, 0.07, 0.11, Vector3(X0 + 1.5, 0.9, tz + 0.1), Toon.mat(Color("#f2ead8"), 0.0), 30.0)
		for sz: float in [-0.95, 0.95]:
			_stool(Vector3(X0 + 1.6, 0, tz + sz), seat, leg)
	# ----- garland round the room (green swags with red and gold bulbs), skipping the doorway
	var green: Array = []
	var bulbs_r: Array = []
	var bulbs_g: Array = []
	var runs := [
		[Vector3(X0 + 0.3, 0, Z0 + 0.3), Vector3(WHEEL_POS.x - 1.9, 0, Z0 + 0.3)],
		[Vector3(WHEEL_POS.x + 1.9, 0, Z0 + 0.3), Vector3(X1 - 0.3, 0, Z0 + 0.3)],
		[Vector3(X0 + 0.3, 0, Z0 + 0.3), Vector3(X0 + 0.3, 0, Z1 - 0.3)],
		[Vector3(X1 - 0.3, 0, Z0 + 0.3), Vector3(X1 - 0.3, 0, Z1 - 0.3)],
		[Vector3(X0 + 0.3, 0, Z1 - 0.3), Vector3(cx - DOOR_W * 0.5 - 0.4, 0, Z1 - 0.3)],
		[Vector3(cx + DOOR_W * 0.5 + 0.4, 0, Z1 - 0.3), Vector3(X1 - 0.3, 0, Z1 - 0.3)],
	]
	for r: Array in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var n := int(a.distance_to(b) / 0.26)
		for i in n + 1:
			var t := float(i) / maxf(n, 1)
			var swag := absf(sin(t * a.distance_to(b) / 2.4 * PI)) * 0.32
			var p := a.lerp(b, t) + Vector3(0, HH - 0.42 - swag, 0)
			green.append(p)
			if i % 4 == 0:
				(bulbs_r if i % 8 == 0 else bulbs_g).append(p + Vector3(0, -0.12, 0))
	_dots(green, Color("#2c6e45"), 0.15, 0.0, 45.0)
	_dots(bulbs_r, Color("#ff5a4a"), 0.06, 2.4, 45.0)
	_dots(bulbs_g, Color("#ffd27a"), 0.06, 2.4, 45.0)
	# a Christmas tree in the south-west corner
	var tx := X0 + 1.2
	var tz2 := Z1 - 1.3
	_box(Vector3(0.6, 0.4, 0.6), Vector3(tx, 0.26, tz2), Toon.mat(Color("#b3273a"), 0.0), false, 50.0)
	for j in 4:
		_cyl(0.0, 0.85 - j * 0.17, 0.9, Vector3(tx, 0.85 + j * 0.5, tz2), Toon.mat(Color("#2f8f5b"), 0.0), 50.0)
	_box(Vector3(0.18, 0.18, 0.18), Vector3(tx, 2.75, tz2), Toon.mat(Color("#ffd24a"), 0.0, 2.0), false, 50.0)
	var orn: Array = []
	for k in 14:
		var a := k * 2.4
		var hh := 0.7 + (k % 7) * 0.26
		var rr := 0.78 - (hh - 0.6) * 0.33
		orn.append(Vector3(tx + cos(a) * rr, hh, tz2 + sin(a) * rr))
	_dots(orn, Color("#ffcf6a"), 0.06, 2.0, 40.0)
	# a welcome line over the door, seen from inside
	_label("Come back soon!", Vector3(cx, DOOR_H + 0.4, Z1 - 0.22), PI, 64, 0.0046, Color("#3b2016"))
	# odds cards on the wall, by the games
	var card := Toon.mat(Color("#f6ecda"), 0.0)
	_box(Vector3(0.04, 0.9, 1.25), Vector3(X1 - 0.2, 1.75, 281.0), card, false, 40.0)
	_label("ODDS CARD\nHolly Jolly Reels\ngives back %s\nof all bets on average\n(full card: open the game)" % CasinoRules.pct(CasinoRules.slot_rtp_permille()),
		Vector3(X1 - 0.23, 1.75, 281.0), -into_e, 40, 0.0032, Color("#3b2016"))
	_box(Vector3(1.25, 0.9, 0.04), Vector3(WHEEL_POS.x + 2.35, 1.6, Z0 + 0.2), card, false, 40.0)
	_label("ODDS CARD\nWreath Wheel\ngives back %s\nof all bets on average\n(full card: open the game)" % CasinoRules.pct(CasinoRules.wheel_rtp_permille()),
		Vector3(WHEEL_POS.x + 2.35, 1.6, Z0 + 0.23), 0.0, 40, 0.0032, Color("#3b2016"))


## The things that make it cosy: a fireplace, a felt card table in the middle, an armchair corner,
## framed pictures, a plinth, steps, lamp posts and a bench outside.
func _cosy() -> void:
	_target = self
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	var stone := Toon.mat(Color("#6e5a4c"), 0.0)
	var dark := Toon.mat(Color("#2b1d16"), 0.0)
	# outside: a darker stone plinth all round, two steps at the door, lamp posts, a bench, planters
	var plinth := Toon.mat(Color("#4a3a32"), 0.6)
	_box(Vector3(X1 - X0 + 0.5, 0.55, 0.5), Vector3(cx, 0.27, Z1 + 0.1), plinth, false)
	_box(Vector3(X1 - X0 + 0.5, 0.55, 0.5), Vector3(cx, 0.27, Z0 - 0.1), plinth, false)
	_box(Vector3(0.5, 0.55, Z1 - Z0), Vector3(X0 - 0.1, 0.27, cz), plinth, false)
	_box(Vector3(0.5, 0.55, Z1 - Z0), Vector3(X1 + 0.1, 0.27, cz), plinth, false)
	_box(Vector3(DOOR_W + 0.1, 0.6, 0.62), Vector3(cx, 0.0, Z1 + 0.1), Toon.mat(Color("#7a2230"), 0.0), false)
	_box(Vector3(DOOR_W + 1.0, 0.16, 0.7), Vector3(cx, 0.08, Z1 + 0.75), Toon.mat(Color("#8c8378"), 0.7), true)
	_box(Vector3(DOOR_W + 1.6, 0.08, 0.7), Vector3(cx, 0.04, Z1 + 1.35), Toon.mat(Color("#8c8378"), 0.7), true)
	for lx: float in [cx - 5.0, cx + 5.0]:
		_cyl(0.07, 0.09, 3.2, Vector3(lx, 1.6, Z1 + 4.2), dark, 120.0)
		_box(Vector3(0.34, 0.44, 0.34), Vector3(lx, 3.35, Z1 + 4.2), Toon.mat(WARM, 0.0, 2.4), false, 160.0)
		_box(Vector3(0.44, 0.07, 0.44), Vector3(lx, 3.6, Z1 + 4.2), dark, false, 120.0)
	var bench_w := Toon.mat(Color("#7a4a2e"), 0.6)
	_box(Vector3(1.8, 0.08, 0.45), Vector3(cx + 7.0, 0.48, Z1 + 1.9), bench_w, false, 120.0)
	_box(Vector3(1.8, 0.4, 0.07), Vector3(cx + 7.0, 0.78, Z1 + 1.68), bench_w, false, 120.0)
	for bx: float in [-0.75, 0.75]:
		_box(Vector3(0.08, 0.46, 0.4), Vector3(cx + 7.0 + bx, 0.23, Z1 + 1.9), dark, false, 120.0)
	for px: float in [cx - 3.2, cx + 3.2]:
		_box(Vector3(1.4, 0.45, 0.5), Vector3(px, 0.25, Z1 + 0.75), Toon.mat(Color("#5a3a2a"), 0.5), false, 100.0)
		_dots([Vector3(px - 0.4, 0.58, Z1 + 0.75), Vector3(px, 0.64, Z1 + 0.75), Vector3(px + 0.4, 0.58, Z1 + 0.75)], Color("#2f6b3f"), 0.24, 0.0, 100.0)
	_light(Vector3(cx, 0.9, Z1 + 2.2), 0.8, 5.0)
	_target = _in
	# fireplace on the west wall
	var fz := cz + 2.6
	_box(Vector3(0.7, 1.5, 2.2), Vector3(X0 + 0.5, 0.75, fz), stone, true)
	_box(Vector3(0.9, 0.14, 2.5), Vector3(X0 + 0.55, 1.55, fz), Toon.mat(Color("#4a2c1c"), 0.0))
	_box(Vector3(0.12, 0.8, 1.2), Vector3(X0 + 0.82, 0.55, fz), Toon.mat(Color("#1a100c"), 0.0))
	_box(Vector3(0.16, 0.34, 0.9), Vector3(X0 + 0.8, 0.32, fz), Toon.mat(Color("#ff9a3a"), 0.0, 2.6), false, 50.0)
	_box(Vector3(0.12, 0.2, 0.5), Vector3(X0 + 0.84, 0.52, fz), Toon.mat(Color("#ffd27a"), 0.0, 3.0), false, 50.0)
	_light(Vector3(X0 + 1.4, 0.9, fz), 1.2, 6.0, Color("#ff9a4a"))
	for k in 5:
		var cc: Color = [Color("#c8323a"), Color("#f2ead8"), Color("#2f7d4a")][k % 3]
		_cyl(0.04, 0.04, 0.22 + (k % 2) * 0.08, Vector3(X0 + 0.55, 1.75 + (k % 2) * 0.04, fz - 0.9 + k * 0.45), Toon.mat(cc, 0.0, 0.6 if k % 2 == 0 else 0.0), 40.0)
	for k in 2:
		_box(Vector3(0.08, 0.38, 0.18), Vector3(X0 + 0.92, 1.3, fz - 0.4 + k * 0.8), Toon.mat(Color("#b8323a"), 0.0), false, 40.0)
		_box(Vector3(0.09, 0.1, 0.2), Vector3(X0 + 0.93, 1.48, fz - 0.4 + k * 0.8), Toon.mat(Color("#f2ead8"), 0.0), false, 40.0)
	# armchairs and a little rug by the fire
	_box(Vector3(2.4, 0.02, 2.6), Vector3(X0 + 2.4, 0.075, fz), Toon.mat(Color("#c99a4a"), 0.0), false, 40.0)
	var chair := Toon.mat(Color("#2f5a43"), 0.0)
	for k in 2:
		var az := fz - 1.1 + k * 2.2
		_box(Vector3(0.9, 0.42, 0.85), Vector3(X0 + 2.6, 0.3, az), chair, true)
		_box(Vector3(0.22, 0.9, 0.85), Vector3(X0 + 3.0, 0.6, az), chair)
		_box(Vector3(0.8, 0.5, 0.18), Vector3(X0 + 2.6, 0.65, az + (0.36 if k == 0 else -0.36)), chair)
	# a felt card table in the middle of the room, chips and cards on it
	var tx := 322.6
	var tz := cz + 0.8
	_cyl(1.0, 1.0, 0.1, Vector3(tx, 0.82, tz), Toon.mat(Color("#4a2c1c"), 0.0), 50.0)
	_cyl(0.88, 0.88, 0.02, Vector3(tx, 0.88, tz), Toon.mat(Color("#2a5a40"), 0.0), 50.0)
	_cyl(0.12, 0.2, 0.8, Vector3(tx, 0.4, tz), dark, 50.0)
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		_stool(Vector3(tx + cos(a) * 1.35, 0, tz + sin(a) * 1.35), Toon.mat(Color("#8a2a34"), 0.0), dark)
	for k in 5:
		var chc: Color = [Color("#b8323a"), Color("#2f7d4a"), Color("#e0b04a")][k % 3]
		_cyl(0.07, 0.07, 0.04 + k * 0.012, Vector3(tx - 0.3 + k * 0.15, 0.91, tz + 0.2), Toon.mat(chc, 0.0), 30.0)
	for k in 3:
		_box(Vector3(0.18, 0.01, 0.26), Vector3(tx + 0.25 + k * 0.08, 0.895, tz - 0.25), Toon.mat(Color("#f6ecda"), 0.0), false, 30.0)
	_extras(tx, tz, dark)
	# framed pictures (painted with boxes): a snowy hill under a night sky
	var frames := [[Vector3(X0 + 0.2, 2.25, cz - 3.4), PI * 0.5], [Vector3(cx - 3.0, 2.3, Z1 - 0.2), PI], [Vector3(325.6, 2.15, Z0 + 0.2), 0.0]]
	for f: Array in frames:
		var holder := Node3D.new()
		holder.position = f[0]
		holder.rotation.y = float(f[1])
		_target.add_child(holder)
		_box(Vector3(1.3, 0.95, 0.06), Vector3.ZERO, Toon.mat(C_GOLD, 0.0), false, 40.0, holder)
		_box(Vector3(1.12, 0.77, 0.02), Vector3(0, 0, 0.035), Toon.mat(Color("#2c3e63"), 0.0), false, 40.0, holder)
		_box(Vector3(1.12, 0.3, 0.02), Vector3(0, -0.235, 0.045), Toon.mat(Color("#eef2f6"), 0.0), false, 40.0, holder)
		_box(Vector3(0.12, 0.12, 0.02), Vector3(0.3, 0.2, 0.05), Toon.mat(Color("#f6e7b0"), 0.0, 1.0), false, 40.0, holder)
		_box(Vector3(0.22, 0.32, 0.02), Vector3(-0.28, -0.02, 0.05), Toon.mat(Color("#2f6b3f"), 0.0), false, 40.0, holder)


func _bars(spots: Array, h: float, col: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.018
	cm.height = h
	cm.radial_segments = 6
	cm.rings = 1
	mm.mesh = cm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0, 0.2)
	mmi.visibility_range_end = 45.0
	_target.add_child(mmi)


func _extras(_tx: float, _tz: float, dark: Material) -> void:
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	var brass := Toon.mat(C_GOLD, 0.0)
	# brass grille over the chip counter, with the cashier window open in the middle
	var gx0 := COUNTER_POS.x - 2.75
	var bars: Array = []
	var n := 34
	for i in n + 1:
		var bx := gx0 + i * 5.5 / n
		if absf(bx - (COUNTER_POS.x - 0.6)) < 0.55:
			continue
		bars.append(Vector3(bx, 1.62, COUNTER_POS.y))
	_bars(bars, 0.95, C_GOLD)
	_box(Vector3(5.7, 0.14, 0.12), Vector3(COUNTER_POS.x, 2.12, COUNTER_POS.y), brass)
	_box(Vector3(1.2, 0.05, 0.4), Vector3(COUNTER_POS.x - 0.6, 1.17, COUNTER_POS.y + 0.2), Toon.mat(Color("#2a5a40"), 0.0), false, 40.0)
	# a small bar in the south-east corner with stools and bottles
	var bxc := 332.6
	var bz := 284.7
	_box(Vector3(4.2, 1.05, 0.6), Vector3(bxc, 0.55, bz), Toon.mat(Color("#5a3220"), 0.0), true)
	_box(Vector3(4.4, 0.08, 0.75), Vector3(bxc, 1.1, bz - 0.05), Toon.mat(Color("#2b1d16"), 0.0))
	_box(Vector3(4.2, 0.05, 0.02), Vector3(bxc, 0.3, bz - 0.31), brass, false, 40.0)
	for k in 3:
		_stool(Vector3(bxc - 1.4 + k * 1.4, 0, bz - 0.95), Toon.mat(Color("#2f5a43"), 0.0), dark)
	_box(Vector3(4.0, 0.06, 0.3), Vector3(bxc, 1.85, Z1 - 0.32), Toon.mat(Color("#4a2c1c"), 0.0), false, 40.0)
	var bot_cols := [Color("#2f6b3f"), Color("#8a2a34"), Color("#c99a4a"), Color("#3a5a7a")]
	for k in 9:
		_cyl(0.05, 0.06, 0.32, Vector3(bxc - 1.8 + k * 0.45, 2.04, Z1 - 0.32), Toon.mat(bot_cols[k % 4], 0.0, 0.25), 35.0)
	for k in 3:
		_cyl(0.06, 0.05, 0.14, Vector3(bxc - 1.0 + k * 0.9, 1.21, bz - 0.1), Toon.mat(Color("#f2ead8"), 0.0), 30.0)
	# second felt table, by the slot row
	var t2 := Vector2(329.4, 280.4)
	_cyl(0.95, 0.95, 0.1, Vector3(t2.x, 0.82, t2.y), Toon.mat(Color("#4a2c1c"), 0.0), 50.0)
	_cyl(0.84, 0.84, 0.02, Vector3(t2.x, 0.88, t2.y), Toon.mat(Color("#2a5a40"), 0.0), 50.0)
	_cyl(0.12, 0.2, 0.8, Vector3(t2.x, 0.4, t2.y), dark, 50.0)
	for k in 4:
		var a := k * TAU / 4.0 + 0.8
		_stool(Vector3(t2.x + cos(a) * 1.3, 0, t2.y + sin(a) * 1.3), Toon.mat(Color("#8a2a34"), 0.0), dark)
	for k in 4:
		_cyl(0.07, 0.07, 0.05 + k * 0.015, Vector3(t2.x - 0.25 + k * 0.16, 0.91, t2.y - 0.2), Toon.mat([Color("#b8323a"), Color("#2f7d4a"), Color("#e0b04a")][k % 3], 0.0), 30.0)
	# plants in pots in the corners
	for pp: Vector2 in [Vector2(316.9, 270.9), Vector2(335.2, 271.2), Vector2(335.3, 282.8)]:
		_cyl(0.26, 0.2, 0.5, Vector3(pp.x, 0.3, pp.y), Toon.mat(Color("#8a4a2e"), 0.0), 40.0)
		_dots([Vector3(pp.x, 0.75, pp.y), Vector3(pp.x + 0.15, 0.95, pp.y + 0.05), Vector3(pp.x - 0.12, 1.05, pp.y - 0.08), Vector3(pp.x, 1.25, pp.y + 0.1)], Color("#2f6b3f"), 0.24, 0.0, 40.0)
	# the wheel stand: a wooden cabinet below, two posts up the sides, a brass cap
	var wood := Toon.mat(Color("#4a2c1c"), 0.0)
	_box(Vector3(2.2, 0.85, 0.55), Vector3(WHEEL_POS.x, 0.47, Z0 + 0.45), wood, true)
	_box(Vector3(2.3, 0.06, 0.6), Vector3(WHEEL_POS.x, 0.9, Z0 + 0.45), brass)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.18, 3.3, 0.2), Vector3(WHEEL_POS.x + sx * 1.55, 1.65, Z0 + 0.35), wood)
		_dots([Vector3(WHEEL_POS.x + sx * 1.55, 3.35, Z0 + 0.35)], C_GOLD, 0.12, 0.8, 50.0)
	_box(Vector3(3.3, 0.14, 0.24), Vector3(WHEEL_POS.x, 3.32, Z0 + 0.35), wood)
	# a fourth hanging lamp over the bar (glow only)
	_box(Vector3(0.03, 0.8, 0.03), Vector3(bxc, HH - 0.45, bz - 0.3), dark, false, 40.0)
	_cyl(0.1, 0.36, 0.28, Vector3(bxc, HH - 0.95, bz - 0.3), Toon.mat(Color("#b8742a"), 0.0, 0.35), 50.0)
	_box(Vector3(0.2, 0.1, 0.2), Vector3(bxc, HH - 1.12, bz - 0.3), Toon.mat(WARM, 0.0, 2.6), false, 50.0)
	_light(Vector3(bxc, HH - 1.4, bz - 0.6), 1.6, 5.5)
	# wallpaper: soft vertical stripes above the panelling
	var stripes: Array = []
	var sh := HH - 1.35
	var sy := 1.26 + sh * 0.5
	var x := X0 + 0.6
	while x < X1 - 0.4:
		if absf(x - cx) > DOOR_W * 0.5 + 0.2:
			stripes.append(Transform3D(Basis(), Vector3(x, sy, Z1 - 0.2)))
		stripes.append(Transform3D(Basis(), Vector3(x, sy, Z0 + 0.2)))
		x += 0.55
	var z := Z0 + 0.6
	while z < Z1 - 0.4:
		stripes.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(X0 + 0.2, sy, z)))
		stripes.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(X1 - 0.2, sy, z)))
		z += 0.55
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, sh, 0.01)
	mm.mesh = bm
	mm.instance_count = stripes.size()
	for i in stripes.size():
		mm.set_instance_transform(i, stripes[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(Color("#d2b88c"), 0.0)
	mmi.visibility_range_end = 40.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target.add_child(mmi)
	# carpet pattern: small gold diamonds on a grid
	var dia: Array = []
	var gx := X0 + 1.4
	while gx < X1 - 1.0:
		var gz := Z0 + 1.4
		while gz < Z1 - 1.0:
			dia.append(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(gx, 0.066, gz)))
			gz += 1.3
		gx += 1.3
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(0.26, 0.01, 0.26)
	mm2.mesh = bm2
	mm2.instance_count = dia.size()
	for i in dia.size():
		mm2.set_instance_transform(i, dia[i])
	var mmi2 := MultiMeshInstance3D.new()
	mmi2.multimesh = mm2
	mmi2.material_override = Toon.mat(Color("#a8743a"), 0.0)
	mmi2.visibility_range_end = 40.0
	mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target.add_child(mmi2)


func _stool(p: Vector3, seat: Material, leg: Material) -> void:
	_cyl(0.06, 0.08, 0.7, p + Vector3(0, 0.35, 0), leg, 40.0)
	_cyl(0.24, 0.22, 0.1, p + Vector3(0, 0.74, 0), seat, 50.0)
	_cyl(0.2, 0.2, 0.03, p + Vector3(0, 0.25, 0), leg, 30.0)


# ------------------------------------------------------------------ the games

func _machines() -> void:
	var shader: Shader = load(SCREEN_SHADER) if ResourceLoader.exists(SCREEN_SHADER) else null
	for i in SLOT_POS.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(CasinoReels.W, CasinoReels.H)
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		var r := CasinoReels.new()
		vp.add_child(r)
		var node := Node3D.new()
		node.position = Vector3(SLOT_POS[i].x, 0.06, SLOT_POS[i].y)
		node.rotation.y = -PI * 0.5      # faces west, into the room
		_in.add_child(node)
		var body := Toon.mat(Color(SLOT_COLS[i]), 0.0)
		var trim := Toon.mat(C_GOLD, 0.0)
		var dark := Toon.mat(Color("#1d1512"), 0.0)
		_box(Vector3(0.9, 1.0, 0.7), Vector3(0, 0.5, 0), body, false, 0.0, node)
		_box(Vector3(0.9, 1.15, 0.5), Vector3(0, 1.55, -0.1), body, false, 0.0, node)
		_box(Vector3(0.06, 2.2, 0.76), Vector3(-0.47, 1.1, 0.0), trim, false, 0.0, node)
		_box(Vector3(0.06, 2.2, 0.76), Vector3(0.47, 1.1, 0.0), trim, false, 0.0, node)
		var deck := _box(Vector3(0.9, 0.08, 0.36), Vector3(0, 1.0, 0.22), dark, false, 0.0, node)
		deck.rotation.x = 0.18
		_box(Vector3(0.16, 0.06, 0.1), Vector3(0.22, 1.06, 0.26), Toon.mat(Color("#ffcf6a"), 0.0, 1.6), false, 30.0, node)
		# lever on the side
		_cyl(0.025, 0.025, 0.6, Vector3(0.53, 1.35, 0.05), trim, 40.0, node)
		var knob := _cyl(0.07, 0.07, 0.14, Vector3(0.53, 1.68, 0.05), Toon.mat(Color("#c8323a"), 0.0), 40.0, node)
		knob.scale = Vector3(1, 1, 1)
		var bezel := _box(Vector3(0.8, 0.64, 0.04), Vector3(0, 1.55, 0.16), dark, false, 0.0, node)
		bezel.rotation.x = -0.12
		var scr := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.72, 0.54)
		scr.mesh = qm
		if shader:
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.set_shader_parameter("screen", vp.get_texture())
			scr.material_override = sm
		scr.position = Vector3(0, 0, 0.022)
		bezel.add_child(scr)
		# lit name board on top
		_box(Vector3(0.9, 0.26, 0.4), Vector3(0, 2.3, 0.02), Toon.mat(Color("#f3dfae"), 0.0, 1.0), false, 0.0, node)
		_label("HOLLY JOLLY", Vector3(0, 2.3, 0.23), 0.0, 44, 0.0042, Color("#5a1d22"), FONT, node)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.95, 2.2, 0.75)
		cs.shape = bs
		cs.position = Vector3(0, 1.1, 0)
		sb.add_child(cs)
		node.add_child(sb)
		_stool(Vector3(SLOT_POS[i].x - 1.15, 0, SLOT_POS[i].y), Toon.mat(Color("#8a2a34"), 0.0), Toon.mat(Color("#2b1d16"), 0.0))
		var mi := i
		Interactable.make(self, to_global(Vector3(SLOT_POS[i].x - 1.0, 1.0, SLOT_POS[i].y)), 1.5,   # --- rh1 seat ---
			func(_p: Node) -> String: return "E: Play Holly Jolly Reels (chips)",
			func(_p: Node) -> void: CasinoPanel.open(self, mi), "CasinoSlot%d" % i)
		var m := i
		r.reel_stopped.connect(func(_k: int) -> void: SoundDirector.at("slot_stop", node.global_position + Vector3(0, 1.4, 0)))
		r.done.connect(func(win: int) -> void: _slot_done(m, win))
		reels.append(r)
		slot_vps.append(vp)
		slot_nodes.append(node)
	# ----- the Wreath Wheel on the back wall
	wheel_vp = SubViewport.new()
	wheel_vp.size = Vector2i(CasinoWheelFace.S, CasinoWheelFace.S)
	wheel_vp.disable_3d = true
	wheel_vp.transparent_bg = true
	wheel_vp.gui_disable_input = true
	wheel_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(wheel_vp)
	wheel_vp.add_child(CasinoWheelFace.new())
	var wc := Vector3(WHEEL_POS.x, 2.1, WHEEL_POS.y)
	var back := _cyl(1.42, 1.42, 0.12, wc, Toon.mat(Color("#4a2c1c"), 0.0), 0.0)
	back.rotation.x = PI * 0.5
	wheel_disc = Node3D.new()
	wheel_disc.position = wc + Vector3(0, 0, 0.08)
	_in.add_child(wheel_disc)
	var face := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(2.6, 2.6)
	face.mesh = fq
	if shader:
		var fm := ShaderMaterial.new()
		fm.shader = shader
		fm.set_shader_parameter("screen", wheel_vp.get_texture())
		fm.set_shader_parameter("cut_alpha", true)
		face.material_override = fm
	wheel_disc.add_child(face)
	# pointer at the top, and pegs of light round the rim
	var ptr := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.32, 0.36, 0.12)
	ptr.mesh = pm
	ptr.material_override = Toon.mat(Color("#c8323a"), 0.0, 0.4)
	ptr.position = wc + Vector3(0, 1.45, 0.16)
	ptr.rotation.z = PI
	_in.add_child(ptr)
	var rim: Array = []
	for k in 24:
		var a := k * TAU / 24.0
		rim.append(wc + Vector3(cos(a) * 1.38, sin(a) * 1.38, 0.1))
	_dots(rim, Color("#ffd27a"), 0.045, 2.4, 50.0)
	_box(Vector3(1.3, 1.5, 0.05), Vector3(WHEEL_POS.x - 2.35, 1.75, Z0 + 0.2), Toon.mat(Color("#18241e"), 0.0), false, 50.0)
	_box(Vector3(1.4, 0.06, 0.08), Vector3(WHEEL_POS.x - 2.35, 2.52, Z0 + 0.22), Toon.mat(C_GOLD, 0.0, 1.0), false, 50.0)
	_label("Wreath\nWheel", Vector3(WHEEL_POS.x - 2.35, 2.12, Z0 + 0.24), 0.0, 96, 0.0042, Color("#ffd479"), FONT_XMAS)
	# a little rail and two stools in front of it
	_box(Vector3(2.6, 0.08, 0.08), Vector3(WHEEL_POS.x, 1.0, Z0 + 2.4), Toon.mat(C_GOLD, 0.0), false, 50.0)
	for sx: float in [-1.2, 1.2]:
		_cyl(0.04, 0.04, 1.0, Vector3(WHEEL_POS.x + sx, 0.5, Z0 + 2.4), Toon.mat(C_GOLD, 0.0), 50.0)
		_stool(Vector3(WHEEL_POS.x + sx * 0.6, 0, Z0 + 3.4), Toon.mat(Color("#2f5a43"), 0.0), Toon.mat(Color("#2b1d16"), 0.0))
	_w_label = _label("", Vector3(WHEEL_POS.x - 2.35, 1.35, Z0 + 0.24), 0.0, 40, 0.0032, Color("#f6ecda"))
	_w_label.width = 340.0
	_w_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Interactable.make(self, to_global(Vector3(WHEEL_POS.x, 1.0, Z0 + 3.0)), 1.8,   # --- rh1 seat ---
		func(_p: Node) -> String: return "E: Play the Wreath Wheel (chips)",
		func(_p: Node) -> void: CasinoPanel.open(self, CasinoRules.WHEEL_ID), "CasinoWheel")


func _on_ext(seat: String) -> void:
	if seat == "casino":
		refresh()


## Play every new host result once; a result seen for the first time (joining, loading) just shows.
func refresh() -> void:
	if CasinoExt.machines.size() != CasinoRules.MACHINES:
		return
	for m in CasinoRules.MACHINES:
		var row: Array = CasinoExt.machines[m]
		var seq := int(row[0])
		if seq == _seen[m]:
			continue
		var first := _seen[m] < 0
		_seen[m] = seq
		if CasinoRules.KIND[m] == "wheel":
			_wheel_go(int(row[1]), int(row[5]), String(row[6]), first or seq == 0)
		else:
			var r := reels[m]
			if first or seq == 0:
				r.snap([row[1], row[2], row[3]], int(row[5]), int(row[4]), String(row[6]))
			else:
				r.spin_to([row[1], row[2], row[3]], int(row[5]), int(row[4]), String(row[6]))
				SoundDirector.loop(slot_nodes[m], "slot_spin", true)
			slot_vps[m].render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _slot_done(m: int, win: int) -> void:
	SoundDirector.loop(slot_nodes[m], "slot_spin", false)
	if win > 0:
		var p := slot_nodes[m].global_position + Vector3(0, 1.6, 0)
		SoundDirector.at("slot_win", p)
		SoundDirector.at("chip", p)
		_float_text("%s won %d %s!" % [String(CasinoExt.machines[m][6]), win, "chip" if win == 1 else "chips"], p + Vector3(-0.6, 1.0, 0))


func _wheel_go(idx: int, win: int, who: String, snap: bool) -> void:
	var step := TAU / CasinoRules.WHEEL.size()
	var target := (idx + 0.5) * step
	_w_win = win
	_w_who = who
	if snap:
		wheel_angle = target
		wheel_disc.rotation.z = wheel_angle
		_w_label.text = ("%s won %d chips" % [who, win]) if win > 0 and who != "" else ""
		return
	_w_from = wheel_angle
	var d := fposmod(target - fposmod(_w_from, TAU), TAU)
	_w_to = _w_from + d + TAU * 3.0
	_w_t = 0.0
	_w_tick = floori(_w_from / step)
	_w_label.text = "spinning for %s..." % who if who != "" else ""


const WHEEL_DUR := 4.6


func spinning(m: int) -> bool:
	if m < 0:
		return false
	if CasinoRules.KIND[m] == "wheel":
		return _w_t >= 0.0
	return reels[m].spinning()


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.4
		_check_near()
	if _w_t >= 0.0:
		_w_t += delta
		var k := clampf(_w_t / WHEEL_DUR, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 4.0)
		wheel_angle = lerpf(_w_from, _w_to, e)
		wheel_disc.rotation.z = wheel_angle
		var step := TAU / CasinoRules.WHEEL.size()
		var seg := floori(wheel_angle / step)
		if seg != _w_tick:
			_w_tick = seg
			if _near:
				SoundDirector.at("wheel_tick", wheel_disc.global_position + Vector3(0, 1.3, 0))
		if k >= 1.0:
			_w_t = -1.0
			wheel_angle = fposmod(_w_to, TAU)
			if _w_win > 0:
				_w_label.text = "%s won %d %s!" % [_w_who, _w_win, "chip" if _w_win == 1 else "chips"]
				SoundDirector.at("slot_win", wheel_disc.global_position)
				SoundDirector.at("chip", wheel_disc.global_position)
				_float_text("%s won %d %s!" % [_w_who, _w_win, "chip" if _w_win == 1 else "chips"], wheel_disc.global_position + Vector3(0, 1.9, 0.4))
			else:
				_w_label.text = "the wheel keeps it - next time!"


func _float_text(text: String, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("#ffd479")
	l.outline_size = 10
	l.outline_modulate = Color("#2b1d16")
	l.no_depth_test = true
	if ResourceLoader.exists(FONT):
		l.font = load(FONT)
	add_child(l)
	l.global_position = at
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 0.7, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.2)
	tw.chain().tween_callback(l.queue_free)


## Screens run only while the camera is close; the snow and haze stay outside while the camera is in here.
func _check_near() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := to_local(cam.global_position) + Vector3(0, gy, 0)   # --- rh1 seat --- in the hall's own (today's) numbers
	_near = cp.distance_to(Vector3(CasinoExt.CENTER.x, gy, CasinoExt.CENTER.z)) < 30.0
	var open := get_tree().root.has_node("CasinoPanel")
	for i in slot_vps.size():
		var want := _near or open or reels[i].spinning()
		slot_vps[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if want else SubViewport.UPDATE_DISABLED
	var show_in := cp.x > X0 - 3.0 and cp.x < X1 + 3.0 and cp.z > Z0 - 3.0 and cp.z < Z1 + 7.0 and cp.y < gy + HH + 6.0
	if _in.visible != show_in:
		_in.visible = show_in
	var inside := cp.x > X0 and cp.x < X1 and cp.z > Z0 and cp.z < Z1 and cp.y < gy + HH + 0.5 and cp.y > gy - 2.0
	if inside == _snow_hidden or _world == null:
		return
	_snow_hidden = inside
	var sf: Variant = _world.get("_snowfall")
	if sf is Node3D and is_instance_valid(sf):
		(sf as Node3D).visible = not inside
	var env: Variant = _world.get("env")
	if env is WorldEnvironment and (env as WorldEnvironment).environment:
		(env as WorldEnvironment).environment.fog_enabled = not inside


func _exit_tree() -> void:
	if _snow_hidden and _world:
		var sf: Variant = _world.get("_snowfall")
		if sf is Node3D and is_instance_valid(sf):
			(sf as Node3D).visible = true
