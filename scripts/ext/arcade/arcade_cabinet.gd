class_name ArcadeCabinet
extends Node3D
## A stand-up arcade machine built from boxes. Its game is drawn into a tiny SubViewport that is shown on
## the screen through the old-TV shader. The viewport only runs while somebody is close.

const SCREEN_SHADER := "res://scripts/ext/arcade/crt_screen.gdshader"
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const NEAR := 22.0

var game: ArcadeGame
var vp: SubViewport
var playing := false
var _on := false


static func make(parent: Node3D, pos: Vector3, yaw: float, g: ArcadeGame, body_col: Color, trim: Color) -> ArcadeCabinet:
	var c := ArcadeCabinet.new()
	c.name = "Cabinet_%s_%d" % [g.game_id, parent.get_child_count()]
	c.game = g
	parent.add_child(c)
	c.position = pos
	c.rotation.y = yaw
	c._build(body_col, trim)
	return c


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = 90.0
	(parent if parent else self).add_child(mi)
	return mi


func _build(body_col: Color, trim: Color) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(ArcadeGame.W, ArcadeGame.H)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	vp.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED

	var dark := Toon.mat(Color("#14161f"), 0.0)
	var bm := Toon.mat(body_col, 0.0)
	var tm := Toon.mat(trim, 0.0)
	_box(Vector3(0.70, 0.92, 0.66), Vector3(0, 0.46, -0.02), bm)
	_box(Vector3(0.70, 1.02, 0.46), Vector3(0, 1.43, -0.12), bm)
	_box(Vector3(0.05, 1.98, 0.80), Vector3(-0.375, 0.99, 0.0), tm)
	_box(Vector3(0.05, 1.98, 0.80), Vector3(0.375, 0.99, 0.0), tm)
	# control deck with a stick and two buttons
	var deck := _box(Vector3(0.70, 0.07, 0.38), Vector3(0, 0.95, 0.2), dark)
	deck.rotation.x = 0.16
	_box(Vector3(0.025, 0.1, 0.025), Vector3(-0.16, 0.08, 0.0), Toon.mat(Color("#c9ccd6"), 0.0), deck)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.038
	sm.height = 0.076
	sm.radial_segments = 12
	sm.rings = 6
	ball.mesh = sm
	ball.material_override = Toon.mat(Color("#e8323f"), 0.0)
	ball.position = Vector3(-0.16, 0.15, 0.0)
	ball.visibility_range_end = 40.0
	deck.add_child(ball)
	_box(Vector3(0.06, 0.03, 0.06), Vector3(0.08, 0.045, 0.03), Toon.mat(Color("#ffd24a"), 0.0, 1.2), deck)
	_box(Vector3(0.06, 0.03, 0.06), Vector3(0.2, 0.045, -0.03), Toon.mat(Color("#4ae0ff"), 0.0, 1.2), deck)
	# screen: dark bezel, glass on top
	var bezel := _box(Vector3(0.66, 0.54, 0.04), Vector3(0, 1.39, 0.13), dark)
	bezel.rotation.x = -0.2
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.58, 0.435)
	scr.mesh = qm
	var sh := ShaderMaterial.new()
	sh.shader = load(SCREEN_SHADER)
	sh.set_shader_parameter("screen", vp.get_texture())
	scr.material_override = sh
	scr.position = Vector3(0, 0, 0.022)
	bezel.add_child(scr)
	# lit name board on top
	_box(Vector3(0.70, 0.24, 0.36), Vector3(0, 1.85, 0.2), Toon.mat(trim.lightened(0.15), 0.0, 1.1))
	var l := Label3D.new()
	l.text = game.title
	l.font_size = 40
	l.pixel_size = 0.0019
	l.outline_size = 0
	l.modulate = Color("#10142e")
	l.position = Vector3(0, 1.85, 0.383)
	if ResourceLoader.exists(FONT):
		l.font = load(FONT)
	l.visibility_range_end = 40.0
	add_child(l)
	# coin door
	_box(Vector3(0.24, 0.32, 0.02), Vector3(0, 0.46, 0.315), dark)
	_box(Vector3(0.03, 0.09, 0.012), Vector3(0, 0.52, 0.328), Toon.mat(Color("#ff4d5e"), 0.0, 1.6))
	_box(Vector3(0.70, 0.06, 0.70), Vector3(0, 0.03, 0.0), dark)
	_box(Vector3(0.74, 0.2, 0.03), Vector3(0, 0.12, 0.345), dark)
	var art := Toon.mat(body_col.lightened(0.3), 0.0)
	var art2 := Toon.mat(trim.darkened(0.25), 0.0)
	for sx: float in [-0.402, 0.402]:
		var s1 := _box(Vector3(0.006, 0.12, 0.95), Vector3(sx, 1.05, 0.0), art)
		s1.rotation.x = 0.75
		var s2 := _box(Vector3(0.006, 0.06, 0.95), Vector3(sx, 0.86, 0.0), art2)
		s2.rotation.x = 0.75
		_box(Vector3(0.006, 0.14, 0.8), Vector3(sx, 0.13, 0.0), dark)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.8, 2.0, 0.8)
	cs.shape = bs
	cs.position = Vector3(0, 1.0, 0)
	sb.add_child(cs)
	add_child(sb)

	Interactable.make(self, to_global(Vector3(0, 1.0, 0.85)), 1.5,
		func(_p: Node) -> String:
			if playing:
				return ""
			return "E: Play %s (a coin is %s)" % [game.title.capitalize(), ArcadeExt.COIN_TEXT],
		func(_p: Node) -> void:
			ArcadePlay.open(self))

	var tm2 := Timer.new()
	tm2.wait_time = 0.5
	tm2.autostart = true
	tm2.timeout.connect(_check)
	add_child(tm2)


## Run the screen only while a player (the camera) is close, or while somebody plays on it.
func _check() -> void:
	var cam := get_viewport().get_camera_3d()
	var want := playing or (cam != null and cam.global_position.distance_to(global_position) < NEAR)
	if want == _on:
		return
	_on = want
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if want else SubViewport.UPDATE_DISABLED
	game.process_mode = Node.PROCESS_MODE_INHERIT if want else Node.PROCESS_MODE_DISABLED
