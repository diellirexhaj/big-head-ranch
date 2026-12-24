class_name MenuDiorama
extends SubViewportContainer
## The main menu lives in the 3D world: a snowy little scene with big-head ranchers goofing
## around a tree, and a hand-made wooden signpost whose planks ARE the menu buttons
## (hover = the plank wiggles, click = go). The game title is painted on the top board.

signal plank_pressed(id: String)

const PLANKS := [
	["host", "Host a game"], ["join", "Join a friend"], ["creator", "Character"],
	["settings", "Settings"], ["help", "How to play"], ["quit", "Quit"],
]
const WOODS := [Color("#c99a63"), Color("#b98552"), Color("#d4a873"), Color("#c08d58"), Color("#cc9f6a"), Color("#b07a4a")]
const SIGN_POS := Vector3(-1.75, 0, 1.7)
const CAM_POS := Vector3(0.8, 2.0, 7.9)
const CAM_LOOK := Vector3(1.0, 1.85, 0.0)

var vp: SubViewport
var cam: Camera3D
var rigs: Array[CharacterRig] = []
var planks: Dictionary = {}   # id -> Node3D (the swinging plank)
var _t := 0.0
var _emote_t := 1.0
var _selected := ""
var _paint: Dictionary = {}   # id -> [material, base colour] of the plank wood
var _font: Font
var _kb := -1          # plank highlighted with the keyboard (-1 = none)
var _hovered := ""
var _under := ""       # plank under the mouse pointer right now
var _mouse_ms := -100000  # when the mouse last really moved
var _mouse_tick := -100   # ... and in which physics step (the pointing test runs in the next one)
var _by_mouse := false  # the lit plank was picked with the mouse (not the keyboard)
var signpost := true   # false: no 3D signpost (the kit title screen draws the menu in 2D)
var cam_shift := Vector3.ZERO


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.physics_object_picking = true
	add_child(vp)
	if ResourceLoader.exists("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"):
		_font = load("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf")
	_environment()
	_scene()
	if signpost:
		_signpost()
	else:   # the kit title screen: the menu is a paper page on the left, so the scene moves right
		cam_shift = Vector3(-1.9, 0.0, 0.4)
	cam = Camera3D.new()
	cam.fov = 45
	vp.add_child(cam)
	cam.current = true
	cam.position = CAM_POS + cam_shift
	cam.look_at(CAM_LOOK + cam_shift)
	if ResourceLoader.exists("res://scenes/fx/snowfall.tscn"):
		var sf: Node = load("res://scenes/fx/snowfall.tscn").instantiate()
		vp.add_child(sf)
		if sf.has_method("apply_preset"):
			sf.apply_preset(1)


func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	if ResourceLoader.exists("res://shaders/sky/winter_sky.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/sky/winter_sky.gdshader")
		sm.set_shader_parameter("day_amount", 0.55)
		sm.set_shader_parameter("sunset_amount", 0.75)
		sky.sky_material = sm
	else:
		sky.sky_material = ProceduralSkyMaterial.new()
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.15
	# only a breath of haze on the far trees: the signpost and the ranchers stay crisp
	e.fog_enabled = true
	e.fog_light_color = Color("#e9d8d6")
	e.fog_density = 0.004
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.45, 0.8, 0)
	sun.light_color = Color("#ffd2a8")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	vp.add_child(sun)


func _scene() -> void:
	var ground := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 16.0
	cm.bottom_radius = 16.0
	cm.height = 0.4
	cm.radial_segments = 48
	ground.mesh = cm
	ground.material_override = Toon.mat(Color("#e8eef6"), 1.0)
	ground.position.y = -0.2
	vp.add_child(ground)
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 2.6)
	if tree:
		vp.add_child(tree)
		tree.position = Vector3(2.6, 0, -2.6)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(2.6, 3.0, -1.6)
	lamp.light_color = Color("#ffcf8a")
	lamp.light_energy = 1.5
	lamp.omni_range = 8.0
	vp.add_child(lamp)
	var decor := [["props/snowman_cartoon", Vector3(5.0, 0, -0.9), 1.0], ["props/gift_pile", Vector3(1.6, 0, -1.5), 1.0],
		["reindeer", Vector3(5.6, 0, -2.6), 1.6], ["sled", Vector3(3.9, 0, 2.1), 1.6], ["props/lamp_post_cartoon", Vector3(-0.2, 0, -1.4), 0.9]]
	for d in decor:
		var dn: String = d[0]
		var m := Props.load_model("res://assets/models/" + dn + ".glb", d[2], 0.3) if dn.begins_with("props/") else Props.kenney("holiday-kit", dn, d[2])
		if m:
			vp.add_child(m)
			m.position = d[1]
			m.rotation.y = randf_range(-0.6, 0.6)
	for i in 26:
		var a := PI * 1.02 + float(i) / 25.0 * PI * 0.96
		var r := randf_range(7.5, 13.0)
		var pine := Props.load_model(["res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb", "res://assets/models/cartoon/kaykit-forest-nature/Tree_4_A_Color1.glb", "res://assets/models/cartoon/tinytreats-homely-house/tree_large.glb"][i % 3], randf_range(0.9, 1.4))
		if pine:
			vp.add_child(pine)
			pine.position = Vector3(cos(a) * r + 1.5, 0, sin(a) * r - 3.0)
	# four ranchers: the player's own look + three random friends
	var looks: Array = [Settings.appearance]
	for i in 3:
		looks.append(Settings.random_appearance())
	for i in 4:
		var rig := CharacterRig.new()
		vp.add_child(rig)
		rig.build(looks[i])
		rig.position = Vector3(1.0 + i * 1.05, 0, 0.7 - absf(float(i) - 1.5) * 0.35)
		rig.rotation.y = lerpf(0.35, -0.45, float(i) / 3.0)
		rigs.append(rig)


# ======================================================================== the signpost menu
func _signpost() -> void:
	var root := Node3D.new()
	root.name = "Signpost"
	root.position = SIGN_POS
	vp.add_child(root)
	root.rotation.y = atan2(CAM_POS.x - SIGN_POS.x, CAM_POS.z - SIGN_POS.z) * 0.85
	var wood_dark := Color("#7a5236")
	_box(root, Vector3(0.2, 3.9, 0.2), wood_dark, Vector3(0, 1.95, 0), 0.6)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.24
	cap.mesh = sm
	cap.material_override = Toon.mat(Color("#f4f8fc"), 1.0)
	cap.position = Vector3(0, 3.92, 0)
	root.add_child(cap)
	# title board
	var board := Node3D.new()
	board.position = Vector3(0.55, 3.35, 0.13)
	board.rotation.z = 0.03
	root.add_child(board)
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		# the game logo (assets/ui/logo.png, made in Blender: art_src/logo) hung on the post
		var logo := Sprite3D.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.pixel_size = 3.1 / 1400.0
		logo.shaded = false
		logo.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		logo.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		logo.position = Vector3(0, 0.18, 0.06)
		board.add_child(logo)
		# subtitle on its own dark little board, clear of the post and readable against the snow
		_box(board, Vector3(1.86, 0.2, 0.05), Color("#5a3a26"), Vector3(0.52, -0.45, 0.0), 0.0)
		_text(board, "Full version  ·  co-op for up to 10", 27, Color("#ffeacc"), Vector3(0.52, -0.45, 0.032), 4, Color("#2e1d12"))
	else:
		_box(board, Vector3(2.5, 0.78, 0.09), Color("#a8713f"), Vector3.ZERO, 0.0)
		_box(board, Vector3(2.62, 0.1, 0.13), Color("#f4f8fc"), Vector3(0, 0.42, 0), 1.0)  # snow on top
		_text(board, "BIG HEAD RANCH", 112, Color("#fff4e0"), Vector3(0, 0.05, 0.05), 12, Color("#4a2e1c"))
		_text(board, "christmas playtest  ·  co-op for up to 10", 40, Color("#ffe3b0"), Vector3(0, -0.25, 0.05), 6, Color("#4a2e1c"))
	# direction planks
	for i in PLANKS.size():
		var id: String = PLANKS[i][0]
		var y := 2.55 - i * 0.43
		var left := i % 2 == 1
		var pivot := Node3D.new()
		pivot.position = Vector3(0, y, 0.12)
		pivot.rotation.z = randf_range(-0.03, 0.03)   # hand-nailed, but never enough to touch its neighbour
		pivot.rotation.y = 0.12 if left else -0.06
		root.add_child(pivot)
		var plank := Node3D.new()
		plank.position = Vector3(0.82, 0, 0)
		pivot.add_child(plank)
		var col: Color = WOODS[i % WOODS.size()]
		if id == "quit":
			col = Color("#b5654a")
		var wood := _box(plank, Vector3(1.64, 0.34, 0.07), col, Vector3.ZERO, 0.0)
		# arrow tip
		var tip := _box(plank, Vector3(0.24, 0.24, 0.07), col, Vector3(0.82, 0, 0), 0.0)
		tip.rotation.z = PI * 0.25
		# each plank owns its paint, so the one you point at can brighten on its own
		var paint: Material = wood.material_override.duplicate()
		wood.material_override = paint
		tip.material_override = paint
		_paint[id] = [paint, col]
		_text(plank, String(PLANKS[i][1]), 72, Color("#3b2416"), Vector3(0, 0, 0.042), 0, Color.BLACK)
		var area := Area3D.new()
		area.input_ray_pickable = true
		# only the mouse looks for a plank; the plank itself never has to watch for bodies. A watching area
		# keeps the menu's own little physics world busy on every tick of the game (0.1 ms each), even while hidden.
		area.monitoring = false
		area.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.9, 0.38, 0.2)
		cs.shape = bs
		area.add_child(cs)
		plank.add_child(area)
		area.mouse_entered.connect(_mouse_hover.bind(id, true))
		area.mouse_exited.connect(_mouse_hover.bind(id, false))
		area.input_event.connect(func(_c: Node, ev: InputEvent, _p: Vector3, _n: Vector3, _s: int) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_click(id))
		planks[id] = pivot
	# a little lantern hanging off the post
	var lant := Props.load_model("res://assets/models/cartoon/kaykit-holiday-bits/lantern_mini.glb", 1.4, 0.0)
	if lant:
		root.add_child(lant)
		lant.position = Vector3(-0.16, 2.9, 0.1)


func _box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, snow: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.mat(col, snow)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _text(parent: Node3D, s: String, size: int, col: Color, pos: Vector3, outline: int, outline_col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = s
	if _font:
		l.font = _font
	l.font_size = size
	l.pixel_size = 0.0028
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = outline_col
	l.position = pos
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(l)
	return l


func _hover(id: String, on: bool) -> void:
	var p: Node3D = planks[id]
	if on:
		if _hovered != "" and _hovered != id:
			_hover(_hovered, false)
		_hovered = id
		_kb = _index_of(id)
	elif _hovered == id:
		_hovered = ""
	# calm: the plank leans forward a touch and its paint brightens; no wobble
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector3.ONE * (1.05 if on else 1.0), 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_repaint(id)
	if on:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		if UIJuice.inst:
			UIJuice.inst.play(UIJuice.HOVER, -20.0, randf_range(0.9, 1.1))
	else:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## The plank you point at (mouse or keyboard) and the plank of the open card are painted brighter.
func _repaint(id: String) -> void:
	if not _paint.has(id):
		return
	var m: Material = _paint[id][0]
	var base: Color = _paint[id][1]
	var to := base.lerp(Color("#fff6e0"), 0.62) if (id == _hovered or id == _selected) else base
	var from := base
	if m is ShaderMaterial:
		from = (m as ShaderMaterial).get_shader_parameter("albedo")
	elif m is StandardMaterial3D:
		from = (m as StandardMaterial3D).albedo_color
	var tw := (planks[id] as Node3D).create_tween()
	tw.tween_method(func(c: Color) -> void:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("albedo", c)
		elif m is StandardMaterial3D:
			(m as StandardMaterial3D).albedo_color = c, from, to, 0.14)


func _click(id: String) -> void:
	var p: Node3D = planks[id]
	var tw := p.create_tween()
	tw.tween_property(p, "rotation:y", p.rotation.y - 0.1, 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "rotation:y", p.rotation.y, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if UIJuice.inst:
		UIJuice.inst.play_click()
	plank_pressed.emit(id)


## The mouse lights a plank, or puts the light out, only while it is really moving. A plank
## that leans or slides under a resting pointer must not take the highlight from the keyboard.
func _mouse_hover(id: String, on: bool) -> void:
	if on:
		_under = id
	elif _under == id:
		_under = ""
	_mouse_sync()


func _mouse_sync() -> void:
	if Time.get_ticks_msec() - _mouse_ms > 300 and Engine.get_physics_frames() - _mouse_tick > 3:
		return
	if _under != "" and _hovered != _under:
		_hover(_under, true)
		_by_mouse = true
	elif _under == "" and _hovered != "" and _by_mouse:
		_hover(_hovered, false)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 0.5 and is_visible_in_tree():
		_mouse_ms = Time.get_ticks_msec()
		_mouse_tick = Engine.get_physics_frames()
		_mouse_sync()


## Keyboard / controller: Up/Down move the highlight along the planks (wraps around).
func nav(step: int) -> void:
	var n := PLANKS.size()
	var i := _kb
	if i < 0:
		i = 0 if step > 0 else n - 1
	else:
		i = (i + step + n) % n
	_hover(String(PLANKS[i][0]), true)
	_kb = i
	_by_mouse = false


func nav_to(id: String) -> void:
	_hover(id, true)
	_by_mouse = false


func nav_id() -> String:
	return String(PLANKS[_kb][0]) if _kb >= 0 else ""


## Enter / Space on the highlighted plank.
func activate() -> void:
	if _kb >= 0:
		_click(String(PLANKS[_kb][0]))


func _index_of(id: String) -> int:
	for i in PLANKS.size():
		if PLANKS[i][0] == id:
			return i
	return -1


## Keeps the plank of the open card (Host / Join) pushed out a little.
func set_selected(id: String) -> void:
	_selected = id
	for k in planks:
		var p: Node3D = planks[k]
		p.position.z = 0.32 if k == id else 0.12
		_repaint(String(k))


## Rebuild the first rancher after the creator changes the player's look.
func refresh_player_look() -> void:
	if rigs.size() > 0:
		rigs[0].build(Settings.appearance)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	cam.position = CAM_POS + cam_shift + Vector3(sin(_t * 0.31) * 0.07, sin(_t * 0.23) * 0.035, 0)
	cam.look_at(CAM_LOOK + cam_shift)
	_emote_t -= delta
	if _emote_t <= 0.0:
		_emote_t = randf_range(0.8, 2.2)
		var r: CharacterRig = rigs[randi() % rigs.size()]
		r.play_emote(["wave", "dance", "cheer", "wave"][randi() % 4])
	for r in rigs:
		r.animate(delta, Vector3.ZERO, true, "walk")
