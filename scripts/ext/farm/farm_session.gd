class_name FarmSession
extends Node3D
## Farm seat: what the two hands-on minigames share. A session exists only on the PC of the player who
## is doing the work: its own close-up camera (eased in from the player's camera), a slim journal panel
## at the bottom of the screen, and two stylised hands in the player's own skin and sleeve colours.
## FarmCtl starts it when the host has given the claim and ends it (camera and input go back).

const SKIN_FALLBACK := Color("#e8b88f")
const SLEEVE_FALLBACK := Color("#b8483a")
const INK := Color("#3b2f26")
const PAPER := Color("#f3e9d2")
const GOLD := Color("#d9962b")

var ctl: Node = null
var player: Player = null
var kind := ""
var id := -1
var finished := false      # the result went to the host; only the goodbye is left
var sent_done := false
var auto := false          # tests and pictures: the session plays itself
var alive_t := 0.0
var cam: Camera3D = null
var _cam_from := Transform3D.IDENTITY
var _cam_t := 0.0
var _ui: CanvasLayer = null
var _title: Label = null
var _keys: Label = null
var _box: VBoxContainer = null
var _bye_t := -1.0


## Where the player sits (hip height) and which way they face. Asked every physics frame.
func seat_pos() -> Vector3:
	return global_position


func seat_yaw() -> float:
	return 0.0


## Where the close-up camera should be right now (world space).
func cam_goal() -> Transform3D:
	return global_transform


## A hand button went down or up: side 0 = left, 1 = right.
func hand(_side: int, _down: bool) -> void:
	pass


## Aim moved (mouse pixels, or the right stick turned into pixels).
func aim(_rel: Vector2) -> void:
	pass


## Called by FarmCtl once the node is in the world.
func begin() -> void:
	cam = Camera3D.new()
	cam.name = "FarmCam"
	add_child(cam)
	cam.top_level = true
	var pc: Camera3D = player.camera if is_instance_valid(player) else null
	if pc != null and is_instance_valid(pc):
		_cam_from = pc.global_transform
		cam.fov = pc.fov
		cam.near = 0.03
		cam.far = pc.far
	else:
		_cam_from = cam_goal()
	# the same screen look as every other camera in the game
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = (load("res://scenes/fx/post_fx.tscn") as PackedScene).instantiate()
		cam.add_child(pfx)
		if pfx.has_method("apply_preset"):
			pfx.call("apply_preset", Settings.graphics_preset)
	cam.global_transform = _cam_from
	cam.make_current()
	_build_panel()


func _process(delta: float) -> void:
	alive_t += delta
	if cam != null:
		_cam_t = minf(1.0, _cam_t + delta / 0.7)
		var k := smoothstep(0.0, 1.0, _cam_t)
		var goal := cam_goal()
		cam.global_transform = _cam_from.interpolate_with(goal, k)
		cam.fov = lerpf(cam.fov, 58.0, minf(1.0, delta * 4.0))
	if _bye_t >= 0.0:
		_bye_t -= delta
		if _bye_t < 0.0 and ctl != null:
			ctl.call("end_session", false)


## The work is done and reported: show the outcome for a moment, then stand up.
func goodbye(text: String, secs: float = 1.7) -> void:
	finished = true
	say(text)
	_bye_t = secs


func say(text: String) -> void:
	if _title != null and _title.text != text:
		_title.text = text


func keys(text: String) -> void:
	if _keys != null:
		_keys.text = text


## Give the screen back. Safe to call twice.
func close() -> void:
	if cam != null and is_instance_valid(cam):
		cam.current = false
	if is_instance_valid(player) and is_instance_valid(player.camera):
		player.camera.make_current()
	if _ui != null and is_instance_valid(_ui):
		_ui.queue_free()
	_ui = null
	if not is_queued_for_deletion():
		queue_free()


func _build_panel() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 11
	add_child(_ui)
	var pc := PanelContainer.new()
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("theme_main"):
		pc.theme = gui.theme_main
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 1.0
	pc.anchor_bottom = 1.0
	pc.offset_left = -250
	pc.offset_right = 250
	pc.offset_top = -168
	pc.offset_bottom = -64
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# a quiet picture run hides the whole HUD; our panel is part of the minigame, so it stays
	_ui.add_child(pc)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(_box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 19)
	_box.add_child(_title)
	_fill_panel(_box)
	_keys = Label.new()
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys.add_theme_font_size_override("font_size", 13)
	_keys.modulate = Color(1, 1, 1, 0.72)
	_box.add_child(_keys)


## The middle of the panel (meters). Each minigame adds its own.
func _fill_panel(_v: VBoxContainer) -> void:
	pass


# ------------------------------------------------------------------ shared little builders
func skin_color() -> Color:
	return Color.from_string(String(Settings.appearance.get("skin", "")), SKIN_FALLBACK)


func sleeve_color() -> Color:
	return Color.from_string(String(Settings.appearance.get("shirt", "")), SLEEVE_FALLBACK)


static func mesh(parent: Node3D, m: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func ball(parent: Node3D, r: float, col: Color, pos: Vector3, squash: Vector3 = Vector3.ONE, character: bool = false) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	var mi := mesh(parent, sm, Toon.char_mat(col) if character else Toon.mat(col, 0.0), pos)
	mi.scale = squash
	return mi


static func tube(parent: Node3D, r_top: float, r_bottom: float, h: float, col: Color, pos: Vector3, cap_top: bool = true) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 20
	cm.cap_top = cap_top
	return mesh(parent, cm, Toon.mat(col, 0.0), pos)


## A stick from a to b (in the parent's space).
static func rod(parent: Node3D, a: Vector3, b: Vector3, r: float, col: Color, character: bool = false) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(r * 2.0, a.distance_to(b) + r * 2.0)
	cm.radial_segments = 12
	cm.rings = 4
	var mi := mesh(parent, cm, Toon.char_mat(col) if character else Toon.mat(col, 0.0), (a + b) * 0.5)
	var d := (b - a).normalized()
	if d.length() > 0.5 and absf(d.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, d))
	return mi


## One stylised hand gripping an upright thing (a teat, a dibber, a handle) that runs through `at`:
## the palm lies against its outer side, four fingers wrap round the back and their tips come round to
## the inner side, the thumb crosses the front, and a sleeve with a cuff runs off towards `from`.
## side: +1 = the palm is on the +z side, -1 = on the -z side. "Fingers" under the hand closes on a squeeze.
func make_hand(parent: Node3D, at: Vector3, from: Vector3, side: float, grip: float = 0.03) -> Node3D:
	var h := Node3D.new()
	h.position = at
	parent.add_child(h)
	var skin := skin_color()
	var shade := skin.darkened(0.1)
	var g := grip
	var d := (from - at).normalized()
	var w := Vector3(0.02, -0.012, side * (g + 0.02))        # where the wrist leaves the palm
	# palm: a rounded slab on the outer side, with the ball of the thumb on it
	ball(h, 0.05, skin, Vector3(0.0, -0.004, side * (g + 0.016)), Vector3(0.9, 1.0, 0.42), true)
	ball(h, 0.03, skin, Vector3(0.03, 0.012, side * (g + 0.014)), Vector3(1.0, 1.0, 0.7), true)
	rod(h, w, w + d * 0.1, 0.03, skin, true)
	var fingers := Node3D.new()
	fingers.name = "Fingers"
	h.add_child(fingers)
	for i in 4:
		var y := 0.034 - float(i) * 0.0225
		var r := 0.0112 if i < 3 else 0.0098
		var reach := 1.0 if i == 1 or i == 2 else 0.9
		var k0 := Vector3(-0.022, y, side * (g + 0.008))
		var k1 := Vector3(-(g + 0.014) * reach, y, side * 0.004)
		var k2 := Vector3(-(g + 0.002) * reach, y - 0.002, -side * (g + 0.006))
		var k3 := Vector3(0.008, y - 0.003, -side * (g + 0.012))
		rod(fingers, k0, k1, r, skin, true)
		rod(fingers, k1, k2, r, skin, true)
		rod(fingers, k2, k3, r * 0.95, shade, true)
	# thumb across the front
	var t0 := Vector3(0.026, 0.026, side * (g + 0.012))
	var t1 := Vector3(g + 0.016, 0.03, side * 0.004)
	var t2 := Vector3(g + 0.006, 0.036, -side * (g * 0.9))
	rod(fingers, t0, t1, 0.0135, skin, true)
	rod(fingers, t1, t2, 0.0125, shade, true)
	# sleeve and cuff
	var sleeve := sleeve_color()
	rod(h, w + d * 0.12, w + d * 0.85, 0.036, sleeve, true)
	var cuff := tube(h, 0.043, 0.043, 0.036, sleeve.lightened(0.3), w + d * 0.115)
	cuff.material_override = Toon.char_mat(sleeve.lightened(0.3))
	cuff.basis = Basis(Quaternion(Vector3.UP, d))
	return h


## A slim meter in the journal look: ink outline, one fill.
class Meter:
	extends Control
	var value := 0.0
	var fill := Color("#d9962b")
	var caption := ""
	var gold := true

	func _init(cap: String, is_gold: bool) -> void:
		caption = cap
		gold = is_gold
		custom_minimum_size = Vector2(440, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(v: float) -> void:
		v = clampf(v, 0.0, 1.0)
		if absf(v - value) > 0.002:
			value = v
			queue_redraw()

	func _draw() -> void:
		var ink := get_theme_color("font_color", "Label")
		var font := get_theme_default_font()
		var x0 := 96.0
		draw_string(font, Vector2(0, size.y - 3.0), caption, HORIZONTAL_ALIGNMENT_LEFT, x0 - 6.0, 13, ink)
		var r := Rect2(x0, 3.0, size.x - x0, size.y - 6.0)
		draw_rect(r, Color(ink.r, ink.g, ink.b, 0.12), true)
		if value > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), fill if gold else Color(ink.r, ink.g, ink.b, 0.5), true)
		draw_rect(r, ink, false, 1.5)
