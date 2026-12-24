class_name ArcadeHall
extends Node3D
## "Pixel Sleigh Arcade": a real walk-in hall on East Avenue (door faces the avenue, to the west).
## Everything is boxes + shared toon materials; the cabinets are ArcadeCabinet nodes.

const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const FONT_XMAS := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const X0 := 306.0   # front wall (west)
const X1 := 324.0   # back wall (east)
const Z0 := 168.0
const Z1 := 182.0
const HH := 4.6     # wall height (outside)
const CEIL := 3.5   # the lower ceiling inside (cosier than the full height)
const DOOR_W := 3.4
const DOOR_H := 3.0
const C_WALL := Color("#27325c")
const C_TRIM := Color("#f3e9d2")
const C_IN := Color("#1c1a3a")
const C_CARPET := Color("#2a2350")

var cabinets: Array[ArcadeCabinet] = []
var _boards: Dictionary = {}   # game id -> Label3D
var _body: StaticBody3D
var _decor: ArcadeDecor
var _snow: Node3D = null
var _hid_snow := false
var _chk_t := 0.0
var _time := 0.0


static func make(root: Node3D) -> ArcadeHall:
	var h := ArcadeHall.new()
	_clear_plot(root)
	h.name = "ArcadeHall"
	root.add_child(h)
	return h


## The avenue has a no-name filler office on this plot (map_expansion.gd, the row of offices for density).
## Take it and its wall box away so the arcade can stand here. Same result on every PC.
static func _clear_plot(root: Node3D) -> void:
	var ave := root.find_child("EastAvenue", true, false) as Node3D
	if ave == null or MapPlan.rehoused("arcade"):   # --- rh1 seat ---
		return
	for c: Node in ave.get_children():
		var n := c as Node3D
		if n == null:
			continue
		var p := n.position
		if p.x > X0 and p.x < X1 and p.z > Z0 and p.z < Z1:
			ave.remove_child(n)
			n.queue_free()


func _ready() -> void:
	if MapPlan.rehoused("arcade"):   # --- rh1 seat --- the whole hall on its pad of the new map, today's numbers inside
		transform = MapPlan.rehouse_xf("arcade")
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("surface", "wood")
	add_child(_body)
	_shell()
	_front()
	_inside()
	_decor = ArcadeDecor.build(self)
	Game.ext_changed.connect(_on_ext)
	refresh()


func _box(size: Vector3, pos: Vector3, mat: Material, solid: bool = false, far: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if far > 0.0:
		mi.visibility_range_end = far
	add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		_body.add_child(cs)
	return mi


func _label(text: String, pos: Vector3, yaw: float, size: int, px: float, col: Color, font: String = FONT) -> Label3D:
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
	add_child(l)
	return l


func _shell() -> void:
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	var dx := X1 - X0
	var dz := Z1 - Z0
	var wall := Toon.mat(C_WALL, 0.0)
	var inner := Toon.mat(C_IN, 0.0)
	# floor (carpet) and the paved forecourt
	_box(Vector3(dx, 0.12, dz), Vector3(cx, 0.0, cz), Toon.mat(C_CARPET, 0.0), true)
	_box(Vector3(4.0, 0.1, dz + 2.0), Vector3(X0 - 2.0, 0.0, cz), Toon.mat(Color("#8a90a3"), 0.35), true)
	# walls: back, sides, front with a doorway
	_box(Vector3(0.3, HH, dz + 0.3), Vector3(X1, HH * 0.5, cz), wall, true)
	_box(Vector3(dx, HH, 0.3), Vector3(cx, HH * 0.5, Z0), wall, true)
	_box(Vector3(dx, HH, 0.3), Vector3(cx, HH * 0.5, Z1), wall, true)
	var seg := (dz - DOOR_W) * 0.5
	_box(Vector3(0.3, HH, seg + 0.3), Vector3(X0, HH * 0.5, Z0 + seg * 0.5 - 0.15), wall, true)
	_box(Vector3(0.3, HH, seg + 0.3), Vector3(X0, HH * 0.5, Z1 - seg * 0.5 + 0.15), wall, true)
	_box(Vector3(0.3, HH - DOOR_H, DOOR_W), Vector3(X0, (HH + DOOR_H) * 0.5, cz), wall, true)
	# inside skin: plum wainscot with a gold rail, deep blue wallpaper above, a lower dark ceiling
	var wains := Toon.mat(Color("#3c2a5c"), 0.0)
	var paper := Toon.mat(Color("#25305e"), 0.0)
	var rail := Toon.mat(Color("#c9a24a"), 0.0)
	var wy := 1.1
	var skins := [
		[Vector3(0.04, 0, dz - 0.3), Vector3(X1 - 0.17, 0, cz)],
		[Vector3(dx - 0.3, 0, 0.04), Vector3(cx, 0, Z0 + 0.17)],
		[Vector3(dx - 0.3, 0, 0.04), Vector3(cx, 0, Z1 - 0.17)],
		[Vector3(0.04, 0, seg - 0.1), Vector3(X0 + 0.17, 0, Z0 + seg * 0.5 + 0.1)],
		[Vector3(0.04, 0, seg - 0.1), Vector3(X0 + 0.17, 0, Z1 - seg * 0.5 - 0.1)],
	]
	for sk: Array in skins:
		var sz: Vector3 = sk[0]
		var sp: Vector3 = sk[1]
		_box(Vector3(sz.x, wy, sz.z), Vector3(sp.x, wy * 0.5, sp.z), wains)
		_box(Vector3(sz.x, CEIL - wy, sz.z), Vector3(sp.x, (CEIL + wy) * 0.5, sp.z), paper)
		var rz := Vector3(sz.x + (0.04 if sz.x < 0.1 else 0.0), 0.07, sz.z + (0.04 if sz.z < 0.1 else 0.0))
		_box(rz, Vector3(sp.x, wy, sp.z), rail, false, 60.0)
		var skirt := Vector3(sz.x + (0.06 if sz.x < 0.1 else 0.0), 0.14, sz.z + (0.06 if sz.z < 0.1 else 0.0))
		_box(skirt, Vector3(sp.x, 0.13, sp.z), Toon.mat(Color("#1a1430"), 0.0), false, 60.0)
	_box(Vector3(0.3, HH - CEIL, DOOR_W), Vector3(X0 + 0.2, (HH + CEIL) * 0.5, cz), inner)
	_box(Vector3(dx - 0.3, 0.06, dz - 0.3), Vector3(cx, CEIL + 0.03, cz), Toon.mat(Color("#161634"), 0.0))
	for i in range(1, 6):
		_box(Vector3(0.08, 0.1, dz - 0.4), Vector3(X0 + i * dx / 6.0, CEIL - 0.04, cz), Toon.mat(Color("#2b2a52"), 0.0), false, 60.0)
	# roof with a cream cornice all round
	_box(Vector3(dx + 0.8, 0.3, dz + 0.8), Vector3(cx, HH + 0.15, cz), Toon.mat(Color("#39456f"), 1.0), true)
	var trim := Toon.mat(C_TRIM, 1.0)
	_box(Vector3(0.45, 0.4, dz + 1.1), Vector3(X0 - 0.3, HH + 0.35, cz), trim)
	_box(Vector3(0.45, 0.4, dz + 1.1), Vector3(X1 + 0.3, HH + 0.35, cz), trim)
	_box(Vector3(dx + 0.2, 0.4, 0.45), Vector3(cx, HH + 0.35, Z0 - 0.3), trim)
	_box(Vector3(dx + 0.2, 0.4, 0.45), Vector3(cx, HH + 0.35, Z1 + 0.3), trim)
	# corner posts
	for zc: float in [Z0, Z1]:
		_box(Vector3(0.5, HH, 0.5), Vector3(X0 - 0.05, HH * 0.5, zc), Toon.mat(C_TRIM, 0.0))


func _front() -> void:
	var cz := (Z0 + Z1) * 0.5
	var fx := X0 - 0.16      # outer face of the front wall
	var face := -PI * 0.5    # things on the front look west, at the avenue
	var trim := Toon.mat(C_TRIM, 0.0)
	# door frame + red awning + mat
	_box(Vector3(0.36, DOOR_H + 0.15, 0.22), Vector3(X0, (DOOR_H + 0.15) * 0.5, cz - DOOR_W * 0.5 - 0.1), trim)
	_box(Vector3(0.36, DOOR_H + 0.15, 0.22), Vector3(X0, (DOOR_H + 0.15) * 0.5, cz + DOOR_W * 0.5 + 0.1), trim)
	_box(Vector3(0.36, 0.22, DOOR_W + 0.42), Vector3(X0, DOOR_H + 0.11, cz), trim)
	var awn := _box(Vector3(1.5, 0.1, DOOR_W + 1.0), Vector3(X0 - 0.85, DOOR_H + 0.42, cz), Toon.mat(Color("#c92f3c"), 1.0))
	awn.rotation.z = 0.22
	_box(Vector3(1.4, 0.03, 2.6), Vector3(X0 - 1.1, 0.065, cz), Toon.mat(Color("#7a2230"), 0.0), false, 60.0)
	# two glowing shop windows
	var seg := (Z1 - Z0 - DOOR_W) * 0.5
	var wins := [[Z0 + seg * 0.5 + 0.1, Color("#ff7ad9"), "COIN GAMES"], [Z1 - seg * 0.5 - 0.1, Color("#5ad7ff"), "HIGH SCORES"]]
	for w: Array in wins:
		var wz: float = w[0]
		var wc: Color = w[1]
		_box(Vector3(0.08, 2.0, 4.4), Vector3(fx - 0.02, 1.9, wz), Toon.mat(wc.darkened(0.45), 0.0, 0.9))
		_box(Vector3(0.14, 0.14, 4.7), Vector3(fx - 0.04, 2.95, wz), trim)
		_box(Vector3(0.14, 0.14, 4.7), Vector3(fx - 0.04, 0.85, wz), trim)
		_box(Vector3(0.14, 2.1, 0.14), Vector3(fx - 0.04, 1.9, wz - 2.28), trim)
		_box(Vector3(0.14, 2.1, 0.14), Vector3(fx - 0.04, 1.9, wz + 2.28), trim)
		_box(Vector3(0.22, 0.1, 4.9), Vector3(fx - 0.1, 0.76, wz), Toon.mat(C_TRIM, 1.0))
		_label(String(w[2]), Vector3(fx - 0.08, 1.9, wz), face, 96, 0.0058, wc.lightened(0.55))
	# the big sign on the roof edge, with a ring of bulbs
	var sy := HH + 1.55
	_box(Vector3(0.3, 1.9, 13.0), Vector3(X0 - 0.3, sy, cz), Toon.mat(Color("#141a33"), 0.0))
	_box(Vector3(0.36, 0.12, 13.2), Vector3(X0 - 0.3, sy + 1.0, cz), Toon.mat(C_TRIM, 1.0))
	_box(Vector3(0.34, 0.1, 13.2), Vector3(X0 - 0.3, sy - 0.98, cz), Toon.mat(Color("#ffd24a"), 0.0, 1.4))
	_label("PIXEL SLEIGH ARCADE", Vector3(X0 - 0.47, sy + 0.02, cz), face, 160, 0.0066, Color("#ffd86b"), FONT_XMAS)
	var cols := [Color("#ff4d5e"), Color("#3ddc84"), Color("#ffd24a")]
	var spots: Array = [[], [], []]
	var n := 0
	for i in 27:
		var bz := cz - 6.25 + i * (12.5 / 26.0)
		spots[n % 3].append(Vector3(X0 - 0.48, sy + 0.82, bz))
		spots[(n + 1) % 3].append(Vector3(X0 - 0.48, sy - 0.8, bz))
		n += 1
	for k in 3:
		_bulbs(spots[k], cols[k])
	# two little Christmas trees in red pots at the front corners (clear of the window letters)
	for side: float in [-1.0, 1.0]:
		var tz := cz + side * (Z1 - Z0) * 0.5
		_box(Vector3(0.55, 0.5, 0.55), Vector3(X0 - 0.95, 0.3, tz), Toon.mat(Color("#b3273a"), 0.0), false, 80.0)
		for j in 3:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.55 - j * 0.13
			cm.height = 0.75
			cm.radial_segments = 10
			cm.rings = 1
			cone.mesh = cm
			cone.material_override = Toon.mat(Color("#2f8f5b"), 1.0)
			cone.position = Vector3(X0 - 0.95, 0.9 + j * 0.45, tz)
			cone.visibility_range_end = 80.0
			add_child(cone)
		_box(Vector3(0.14, 0.14, 0.14), Vector3(X0 - 0.95, 2.22, tz), Toon.mat(Color("#ffd24a"), 0.0, 1.8), false, 60.0)


func _bulbs(spots: Array, col: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.085
	sm.height = 0.17
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0, 2.4)
	mmi.visibility_range_end = 220.0
	add_child(mmi)


func _inside() -> void:
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	# two neon tubes on the ceiling, a pink and a blue glow
	for t: Array in [[X0 + 5.8, Color("#ff7ad9")], [X1 - 6.4, Color("#5ad7ff")]]:
		_box(Vector3(0.1, 0.06, 11.5), Vector3(float(t[0]), CEIL - 0.08, cz), Toon.mat(t[1], 0.0, 2.2), false, 70.0)
	for lp: Array in [[X0 + 5.8, Color("#ffb3e6")], [X1 - 6.4, Color("#a8e9ff")]]:
		var l := OmniLight3D.new()
		l.omni_range = 9.0
		l.omni_attenuation = 0.9
		l.light_energy = 0.9
		l.light_color = lp[1]
		l.shadow_enabled = false
		l.position = Vector3(float(lp[0]), CEIL - 0.5, cz)
		l.distance_fade_enabled = true
		l.distance_fade_begin = 70.0
		l.distance_fade_length = 20.0
		add_child(l)
	# machines: two on the back wall, a row on the north wall, an island of four back to back
	var west := -PI * 0.5   # front looks at the door
	for m: Array in machines():
		cabinets.append(ArcadeCabinet.make(self, m[0], float(m[1]), _new_game(String(m[2])), m[3], m[4]))
	# high-score boards: one per game, near its machines
	_score_board("parade", Vector3(X1 - 0.24, 2.3, cz), west, 3.4)
	_score_board("chimney", Vector3(319.4, 2.05, Z1 - 0.24), PI, 3.4)
	# a welcome line over the door, seen from inside
	_label("THANKS FOR PLAYING!", Vector3(X0 + 0.22, DOOR_H + 0.25, cz), PI * 0.5, 64, 0.0042, Color("#ff9be2"))
	# a decorated tree in the north-west corner, by the door
	var tree := Toon.model("res://assets/models/cartoon/kaykit-holiday-bits/christmas_tree_decorated.glb")
	if tree:
		Toon.apply(tree, 0.0)
		tree.position = Vector3(X0 + 1.0, 0.06, Z1 - 1.0)
		tree.scale = Vector3.ONE * 0.95
		add_child(tree)


## Every machine in the hall: [position, yaw, game id, body colour, trim colour]. Same on every PC.
static func machines() -> Array:
	var cz := (Z0 + Z1) * 0.5
	var west := -PI * 0.5
	var bx := X1 - 0.75
	var nz := Z1 - 0.75
	var rows := [
		[Vector3(bx, 0.06, cz - 2.6), west, "parade", Color("#b3273a"), Color("#ffd24a")],
		[Vector3(bx, 0.06, cz + 2.6), west, "parade", Color("#1f7a55"), Color("#f4fbff")],
		[Vector3(314.2, 0.06, nz), PI, "chimney", Color("#2a4fa8"), Color("#ffd24a")],
		[Vector3(315.2, 0.06, nz), PI, "chimney", Color("#6a3fa0"), Color("#ff8ad8")],
		[Vector3(316.2, 0.06, nz), PI, "chimney", Color("#c9632a"), Color("#f4fbff")],
		[Vector3(314.6, 0.06, cz + 2.0 - 0.41), PI, "parade", Color("#1f7a55"), Color("#ffd24a")],
		[Vector3(315.6, 0.06, cz + 2.0 - 0.41), PI, "chimney", Color("#b3273a"), Color("#f4fbff")],
		[Vector3(314.6, 0.06, cz + 2.0 + 0.41), 0.0, "chimney", Color("#2a4fa8"), Color("#f4fbff")],
		[Vector3(315.6, 0.06, cz + 2.0 + 0.41), 0.0, "parade", Color("#c9632a"), Color("#ffd24a")],
	]
	return rows


func _new_game(id: String) -> ArcadeGame:
	if id == "chimney":
		return ArcadeChimney.new()
	return ArcadeParade.new()


func _score_board(id: String, pos: Vector3, yaw: float, w: float) -> void:
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var b := _box(Vector3(w, 1.9, 0.08), pos, Toon.mat(Color("#0d1026"), 0.0))
	b.rotation.y = yaw
	var top := _box(Vector3(w + 0.16, 0.07, 0.1), pos + Vector3(0, 0.98, 0) + fwd * 0.01, Toon.mat(Color("#ffd24a"), 0.0, 1.6))
	top.rotation.y = yaw
	var bot := _box(Vector3(w + 0.16, 0.07, 0.1), pos + Vector3(0, -0.98, 0) + fwd * 0.01, Toon.mat(Color("#ffd24a"), 0.0, 1.6))
	bot.rotation.y = yaw
	_label("HIGH SCORES", pos + Vector3(0, 0.68, 0) + fwd * 0.06, yaw, 80, 0.005, Color("#ffd86b"))
	var l := _label("", pos + Vector3(0, -0.16, 0) + fwd * 0.06, yaw, 60, 0.0043, Color("#dff4ff"))
	l.line_spacing = 4.0
	_boards[id] = l


func _on_ext(seat: String) -> void:
	if seat == "arcade":
		print("[arcade] high scores now: ", ArcadeExt.scores)
		refresh()


## Put the shared high scores on the wall boards and on every machine's title screen.
func refresh() -> void:
	for id: String in _boards:
		var lines: PackedStringArray = [String(ArcadeExt.GAMES[id].title).to_upper()]
		var rows: Array = ArcadeExt.scores.get(id, [])
		for i in 3:
			if i < rows.size():
				lines.append("%d.  %s   %05d" % [i + 1, rows[i][0], int(rows[i][1])])
			else:
				lines.append("%d.  ---   -----" % (i + 1))
		(_boards[id] as Label3D).text = "
".join(lines)
	for c in cabinets:
		var top: Array = ArcadeExt.scores.get(c.game.game_id, [])
		c.game.top_name = String(top[0][0]) if not top.is_empty() else "---"
		c.game.top_score = int(top[0][1]) if not top.is_empty() else 0


## True when p is inside the hall (under its roof).
static func is_inside(p: Vector3) -> bool:
	p = MapPlan.to_today("arcade", p)   # --- rh1 seat --- today's numbers on either map
	return p.x > X0 - 0.05 and p.x < X1 and p.z > Z0 and p.z < Z1 and p.y < HH + 0.5


func _snowfall() -> Node3D:
	if is_instance_valid(_snow):
		return _snow
	_snow = null
	var root := get_parent()
	if root:
		for n in root.get_children():
			if n is Snowfall:
				_snow = n
	return _snow


## No snow falls inside the hall (like the walk-in shops); it comes back when you step out. The claws drift.
func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _decor and cam.global_position.distance_squared_to(MapPlan.from_today("arcade", ArcadeExt.HALL_POS)) < 1600.0:   # --- rh1 seat ---
		_time += delta
		_decor.animate(_time)
	_chk_t += delta
	if _chk_t < 0.15:
		return
	_chk_t = 0.0
	var inside := is_inside(cam.global_position)
	if not inside:
		var lp := get_tree().get_first_node_in_group("local_player") as Node3D
		inside = lp != null and is_inside(lp.global_position)
	var sf := _snowfall()
	if sf == null:
		return
	if inside:
		if sf.visible:
			sf.visible = false
			_hid_snow = true
	elif _hid_snow:
		_hid_snow = false
		if (sf as Snowfall).get_level() > 0 and StoreInteriors.room_of(cam.global_position) == "":
			sf.visible = true
