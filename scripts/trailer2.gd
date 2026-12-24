extends Node
## Trailer 2 director ("--shot trailer2"): films every shot of the beat-cut trailer as its own take.
##
## The edit is decided outside Godot: tools/trailer2_edit.py turns the beat map (data/trailer2_beats.json) and
## the edit list (data/trailer2_shots.json) into logs/trailer2_plan.json - for every shot the number of frames
## it lasts and the frames of the beats inside it. This script films the takes in film order, one after the
## other, in one Movie Maker run (tools/make_trailer2.sh records at a fixed 30 pictures a second):
##   [one magenta slate frame] [hidden lead-in: the place loads, cars reach speed, people start walking]
##   [the frames the film uses] [a few spare frames]
## and prints "[take] i name lead=L used=N spare=S" for each. The editor finds the slates in the recording and
## keeps only the used frames, so every cut lands on its beat to the frame and nothing ever pops in on screen.
## Everything moves per frame (no timers): the same take films the same way every time.
## `--shot trailer2:race_side,party` films only those takes (quick look).

const PLAN_PATH := "res://logs/trailer2_plan.json"
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const DT := 1.0 / 30.0
## Per shot: [clock (hours, -1 = keep the take's own), lens field of view, the lens the move was designed with
## (the camera is pushed back along its view line so the framing stays while the background compresses),
## depth-of-field focus distance in metres (0 = none)]. Golden hour, blue hour or night everywhere outside.
const LOOK := {
	"dawn": [7.6, 70.0, 50.0, 0.0], "babies": [7.7, 30.0, 30.0, 2.6], "chores": [7.8, 46.0, 50.0, 0.0],
	"town": [18.4, 30.0, 30.0, 7.0], "pickup": [17.8, 58.0, 50.0, 0.0], "zephyr": [17.8, 64.0, 50.0, 0.0],
	"drift": [17.95, 50.0, 50.0, 0.0], "snowball": [17.7, 36.0, 52.0, 8.5], "sled": [17.85, 56.0, 50.0, 0.0],
	"fishing": [17.9, 40.0, 40.0, 3.8], "market": [18.45, 40.0, 40.0, 4.5], "lights": [-1.0, 64.0, 50.0, 0.0],
	"race_pass": [17.7, 52.0, 52.0, 0.0], "race_side": [17.75, 62.0, 50.0, 0.0], "race_corner": [17.8, 50.0, 50.0, 0.0],
	"casino": [-1.0, 40.0, 40.0, 2.6], "arcade": [-1.0, 44.0, 50.0, 0.0], "jazz": [-1.0, 40.0, 50.0, 0.0],
	"cinema": [-1.0, 46.0, 50.0, 0.0], "boutique": [-1.0, 44.0, 50.0, 0.0], "diner": [-1.0, 44.0, 50.0, 0.0],
	"cafe": [-1.0, 44.0, 50.0, 0.0], "shop": [-1.0, 46.0, 50.0, 0.0],
	"city": [21.8, 22.0, 22.0, 0.0], "chase": [22.6, 60.0, 50.0, 0.0], "bear": [17.75, 30.0, 30.0, 13.0],
	"rink": [21.0, 38.0, 50.0, 6.5], "castle": [21.6, 62.0, 50.0, 0.0], "crew": [21.8, 30.0, 48.0, 8.0],
	"nightst": [21.9, 58.0, 50.0, 0.0], "party": [21.6, 44.0, 50.0, 14.0], "sky": [21.6, 70.0, 50.0, 0.0],
	"endcard": [21.7, 50.0, 50.0, 0.0],
}
const PAINT := [Color("#c0392b"), Color("#2e86de"), Color("#f1c40f"), Color("#27ae60"), Color("#8e44ad"), Color("#e67e22"), Color("#ecf0f1"), Color("#16a085")]

var main: Node
var world: Node3D
var player: Node3D
var cam: Camera3D
var pfx: PostFX
var plan: Dictionary = {}
var layer: CanvasLayer
var slate: ColorRect
var caption: Label
var logo: TextureRect
var tagline: Label
var credit: Label
var shade: ColorRect
var temp: Array = []          # nodes made for one take, freed after it
var hold_minutes := 600.0     # the clock is held still during a take
var speed_mps := 0.0          # fed to the speed lines every frame
var _hidden_once := false
var _restore: Array = []
var lens_push := 1.0          # camera pushed back along its view line (long lens, same framing)      # Callables run after a take (put back what it changed in the world)


func run(m: Node, w: Node3D, p: Node3D, ui: CanvasLayer) -> void:
	main = m
	world = w
	player = p
	ui.visible = false
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var col := p.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col:
		col.disabled = true
	if Settings.cl_shot.begins_with("trailer2scout"):
		await _scout()
		return
	var txt := FileAccess.get_file_as_string(ProjectSettings.globalize_path(PLAN_PATH))
	var parsed: Variant = JSON.parse_string(txt)
	if not parsed is Dictionary:
		push_error("[trailer2] no plan at %s - run: python tools/trailer2_edit.py plan" % PLAN_PATH)
		main.get_tree().quit(1)
		return
	plan = parsed
	for sh: Dictionary in plan.shots:
		var ints: Array = []
		for x in sh.beat_frames:
			ints.append(int(x))
		sh.beat_frames = ints
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.05
	cam.far = 1600.0
	world.add_child(cam)
	Settings.fx_paper_edge = false   # the film gets 2.39:1 black bars in the edit instead
	main._attach_fx(cam)
	pfx = cam.get_node_or_null("PostFX") as PostFX
	if pfx:
		pfx.apply_preset(2)
		pfx.set_strength(1.0)
	cam.current = true
	_build_overlay()
	print("[trailer2] window %s, render %s, preset %d" % [DisplayServer.window_get_size(), main.get_viewport().get_visible_rect().size, Settings.graphics_preset])
	var only := PackedStringArray()
	if Settings.cl_shot.contains(":"):
		only = Settings.cl_shot.get_slice(":", 1).split(",", false)
	await _warm_traffic()
	await _add_babies()
	for s: Dictionary in plan.shots:
		if only.is_empty() or only.has(String(s.name)):
			await _take(s)
	# closing slate: the editor checks the last take's length against it
	slate.visible = true
	await _frame()
	slate.visible = false
	await _frame()
	print("[trailer2] done")
	main.get_tree().quit()


## Composing help (not part of the film): `--shot trailer2scout` takes a still from every camera listed in
## logs/trailer2_scout.json ([{"n": name, "p": [x,y,z], "l": [x,y,z], "m": minutes, "fov": deg}]) into shots/trailer/scout/.
func _scout() -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://logs/trailer2_scout.json")))
	cam = Camera3D.new()
	cam.far = 1600.0
	world.add_child(cam)
	Settings.fx_paper_edge = true
	main._attach_fx(cam)
	pfx = cam.get_node_or_null("PostFX") as PostFX
	if pfx:
		pfx.apply_preset(2)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/trailer/scout"))
	if list is Array:
		for e: Dictionary in list:
			var pp: Array = e.p
			var ll: Array = e.l
			var pos := Vector3(pp[0], pp[1], pp[2])
			var look := Vector3(ll[0], ll[1], ll[2])
			if e.has("g"):   # heights above the ground
				pos.y += MapBuilder.height(pos.x, pos.z)
				look.y += MapBuilder.height(look.x, look.z)
			cam.fov = float(e.get("fov", 50.0))
			_park(look)
			for k in 24:
				Game.minutes = float(e.get("m", 720.0))
				_cam(pos, look)
				await _frame()
			main.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/trailer/scout/%s.png" % String(e.n)))
			print("[scout] ", e.n)
	main.get_tree().quit()


# ======================================================================== the take machine
func _frame() -> void:
	await main.get_tree().process_frame


func _take(s: Dictionary) -> void:
	var nm := String(s.name)
	var used := int(s.frames)
	var lead := int(s.lead)
	var spare := int(s.spare)
	_reset_take()
	if not has_method("_t_" + nm):
		push_error("[trailer2] no take function for %s" % nm)
		return
	var step: Callable = call("_t_" + nm, s)
	_apply_look(nm)
	slate.visible = true
	await _frame()
	slate.visible = false
	print("[take] %d %s lead=%d used=%d spare=%d" % [int(s.i), nm, lead, used, spare])
	for f in range(-lead, used + spare):
		Game.minutes = hold_minutes
		step.call(f)
		if pfx:
			pfx.set_speed(speed_mps)
		_overlay(s, f)
		if f == -lead + 2:
			LodHub.recheck()
		if f == -lead + 3 or f == -2:
			_hide_marks(world)
		if f == 0 or f == used - 1:
			for x in temp:
				if is_instance_valid(x) and x is Vehicle:
					var vv := x as Vehicle
					print("[car] %s f%d %s at (%.1f, %.1f, %.1f) %.1f m/s" % [nm, f, vv.vtype, vv.global_position.x, vv.global_position.y, vv.global_position.z, vv.linear_velocity.length()])
		await _frame()
	_end_take()


func _apply_look(nm: String) -> void:
	var lk: Array = LOOK.get(nm, [-1.0, 50.0, 50.0, 0.0])
	if float(lk[0]) > 0.0:
		hold_minutes = float(lk[0]) * 60.0
	cam.fov = float(lk[1])
	lens_push = tan(deg_to_rad(float(lk[2])) * 0.5) / tan(deg_to_rad(float(lk[1])) * 0.5)
	var focus := float(lk[3])
	if focus > 0.0:
		var ca := CameraAttributesPractical.new()
		ca.dof_blur_far_enabled = true
		ca.dof_blur_far_distance = focus * 1.3 + 2.0
		ca.dof_blur_far_transition = focus * 1.6
		ca.dof_blur_near_enabled = false
		ca.dof_blur_amount = 0.09
		cam.attributes = ca
	else:
		cam.attributes = null


## Frame step for animations: shorter while a shot runs in slow motion.
func _dt() -> float:
	return DT * Engine.time_scale


func _reset_take() -> void:
	Engine.time_scale = 1.0
	lens_push = 1.0
	speed_mps = 0.0
	_cf_fwd = Vector3.ZERO
	if pfx:
		pfx.set_speed(0.0)
	cam.fov = 50.0
	caption.visible = false
	logo.modulate.a = 0.0
	tagline.modulate.a = 0.0
	credit.modulate.a = 0.0
	shade.color = Color(0.05, 0.05, 0.12, 0.0)


func _end_take() -> void:
	Engine.time_scale = 1.0
	for cb: Callable in _restore:
		cb.call()
	_restore.clear()
	for n in temp:
		if is_instance_valid(n):
			(n as Node).queue_free()
	temp.clear()
	for t in _folk_hidden:
		if is_instance_valid(t):
			(t as Node3D).visible = true
			(t as Node).process_mode = Node.PROCESS_MODE_INHERIT
	_folk_hidden.clear()
	TrafficCar.level_override = 1.0
	if TireTracks.inst:
		TireTracks.inst.multimesh.visible_instance_count = 0


func _keep(n: Node) -> Node:
	temp.append(n)
	return n


## Billboard hints (name tags, "!" over animals, price tags) are for players, not for the film.
func _hide_marks(n: Node) -> void:
	for ch in n.get_children():
		if ch is Label3D:
			if (ch as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED and not ch.has_meta("t2_keep"):
				(ch as Label3D).visible = false
		elif ch.get_child_count() > 0:
			_hide_marks(ch)


## Traffic everywhere at the busy level, run forward a minute so it is spread over the roads.
func _warm_traffic() -> void:
	Game.minutes = 11.0 * 60.0
	_park(Vector3(120, 0, -40))
	TrafficCar.level_override = 1.0
	TrafficCar.rush_override = 0.0
	TrafficCar._manage(true)
	TrafficCar.fast = true
	for k in 1800:
		TrafficCar.step_all(DT)
		if k % 300 == 0:
			await _frame()
	TrafficCar.fast = false
	TrafficCar._manage(false)
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if tc.active:
			tc._show(0.0, true)
	await _frame()


## Baby animals for the ranch shots. Added as grown-ups and made young a frame later, so no body is built and
## replaced within one frame (the animation-LOD helper would complain about the vanished one).
func _add_babies() -> void:
	var babies := [["chicken", 0.15], ["chicken", 0.2], ["chicken", 0.12], ["duck", 0.15], ["duck", 0.2], ["chicken", 0.18],
		["sheep", 0.2], ["sheep", 0.25], ["cow", 0.2], ["pig", 0.2], ["pig", 0.15], ["goat", 0.2]]
	var made: Array = []
	for b: Array in babies:
		made.append([Game._add_animal(String(b[0])), float(b[1])])
	world._sync_animal_nodes()
	await _frame()
	await _frame()
	for m: Array in made:
		(m[0] as Dictionary)["age"] = m[1]
	world._sync_animal_nodes()
	await _frame()


## The hidden player decides where traffic is alive and smooth: keep it near the camera, high above the road.
func _park(at: Vector3) -> void:
	player.global_position = Vector3(at.x, MapBuilder.height(at.x, at.z) + 9.0, at.z)


## Take traffic cars off a corridor (our own cars drive there). Called in the lead-in, never on screen.
func _clear_corridor(pts: PackedVector3Array, half_w: float) -> void:
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if not tc.active:
			continue
		var q := Vector2(tc.global_position.x, tc.global_position.z)
		for i in range(0, pts.size() - 1):
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < half_w:
				tc._despawn()
				break


var _folk_hidden: Array = []
func _clear_folk(at: Vector3, radius: float) -> void:
	for t in world.find_children("*", "Node3D", true, false):
		if not (t is Townsfolk):
			continue
		var tf := t as Node3D
		if tf.visible and tf.global_position.distance_to(at) < radius:
			tf.visible = false
			tf.process_mode = Node.PROCESS_MODE_DISABLED
			_folk_hidden.append(tf)


func _no_traffic() -> void:
	TrafficCar.level_override = 0.0
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if tc.active:
			tc._despawn()


# ======================================================================== overlay
func _build_overlay() -> void:
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var font: Font = load(FONT) if ResourceLoader.exists(FONT) else null
	shade = ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.05, 0.12, 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)
	caption = Label.new()
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	caption.offset_left = -900
	caption.offset_right = 900
	caption.offset_top = -330
	caption.offset_bottom = -220
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if font:
		caption.add_theme_font_override("font", font)
	caption.add_theme_font_size_override("font_size", 84)
	caption.add_theme_color_override("font_color", Color("#fff7e8"))
	caption.add_theme_color_override("font_outline_color", Color("#2b2140"))
	caption.add_theme_constant_override("outline_size", 22)
	caption.add_theme_color_override("font_shadow_color", Color(0.1, 0.06, 0.15, 0.45))
	caption.add_theme_constant_override("shadow_offset_x", 0)
	caption.add_theme_constant_override("shadow_offset_y", 7)
	caption.pivot_offset = Vector2(900, 55)
	caption.visible = false
	layer.add_child(caption)
	logo = TextureRect.new()
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	logo.offset_left = -620
	logo.offset_right = 620
	logo.offset_top = -330
	logo.offset_bottom = 70
	logo.pivot_offset = Vector2(620, 200)
	logo.modulate.a = 0.0
	layer.add_child(logo)
	tagline = Label.new()
	tagline.text = "A cozy Christmas ranch for you and up to 9 friends"
	tagline.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	tagline.offset_left = -900
	tagline.offset_right = 900
	tagline.offset_top = 95
	tagline.offset_bottom = 185
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		tagline.add_theme_font_override("font", font)
	tagline.add_theme_font_size_override("font_size", 60)
	tagline.add_theme_color_override("font_color", Color("#fff7e8"))
	tagline.add_theme_color_override("font_outline_color", Color("#2b2140"))
	tagline.add_theme_constant_override("outline_size", 16)
	tagline.pivot_offset = Vector2(900, 45)
	tagline.modulate.a = 0.0
	layer.add_child(tagline)
	credit = Label.new()
	credit.text = "Music: \"Jingle Bells\" by Kevin MacLeod (incompetech.com), licensed under CC BY 4.0"
	credit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	credit.offset_left = -900
	credit.offset_right = 900
	credit.offset_top = -232
	credit.offset_bottom = -192
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		credit.add_theme_font_override("font", font)
	credit.add_theme_font_size_override("font_size", 26)
	credit.add_theme_color_override("font_color", Color(1, 0.97, 0.9, 0.9))
	credit.add_theme_color_override("font_outline_color", Color("#2b2140"))
	credit.add_theme_constant_override("outline_size", 8)
	credit.modulate.a = 0.0
	layer.add_child(credit)
	slate = ColorRect.new()
	slate.set_anchors_preset(Control.PRESET_FULL_RECT)
	slate.color = Color(1, 0, 1)
	slate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slate.visible = false
	layer.add_child(slate)


## Caption pops in on the cut (a quick overshoot) and stays until its last beat.
func _overlay(s: Dictionary, f: int) -> void:
	var text := String(s.get("caption", ""))
	if text == "" or f < 0:
		caption.visible = false
		return
	var to := int(s.get("cap_to", 0))
	if String(s.get("cap_pos", "")) == "top":
		caption.offset_top = -900
		caption.offset_bottom = -790
	else:
		caption.offset_top = -330
		caption.offset_bottom = -220
	caption.text = text
	caption.visible = f < to
	var k := clampf(float(f) / 5.0, 0.0, 1.0)
	var sc := 1.0 + 0.22 * (1.0 - k) * (1.0 - k) - 0.05 * sin(k * PI)
	caption.scale = Vector2(sc, sc)
	var out := 1.0
	if to < int(s.frames):
		out = clampf(float(to - f) / 4.0, 0.0, 1.0)
	caption.modulate.a = minf(clampf(float(f + 1) / 3.0, 0.0, 1.0), out)


## A logo / label pop: 0 before `at`, overshoot to 1 over 6 frames.
func _pop(c: Control, f: int, at: int) -> void:
	if f < at:
		c.modulate.a = 0.0
		return
	var k := clampf(float(f - at) / 6.0, 0.0, 1.0)
	c.modulate.a = clampf(float(f - at + 1) / 3.0, 0.0, 1.0)
	var sc := 0.82 + 0.18 * k + 0.08 * sin(k * PI)
	c.scale = Vector2(sc, sc)


# ======================================================================== helpers: camera
func _cam(pos: Vector3, look: Vector3) -> void:
	pos = look + (pos - look) * lens_push
	cam.global_position = pos
	if not pos.is_equal_approx(look):
		cam.look_at(look, Vector3.UP)


## Camera on a straight line a->b (looking la->lb) over the used frames, already moving at the cut:
## the move simply continues before frame 0 and after the last frame.
func _line(f: int, n: int, a: Vector3, b: Vector3, la: Vector3, lb: Vector3, pre: int = 15) -> void:
	var u := clampf(float(f + pre) / float(n + 2 * pre), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	var k := -float(pre) / float(n) + u * (1.0 + 2.0 * float(pre) / float(n))
	_cam(a.lerp(b, k), la.lerp(lb, k))


## Same, with a gentle ease (slow-in/slow-out) - for the calm opening only.
func _ease_line(f: int, n: int, a: Vector3, b: Vector3, la: Vector3, lb: Vector3) -> void:
	var k := clampf(float(f + 20) / float(n + 30), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	_cam(a.lerp(b, k), la.lerp(lb, k))


## Orbit round `c` from angle a0 to a1 (radians, 0 = +z side), radius r, height h, looking at c + up.
func _orbit(f: int, n: int, c: Vector3, a0: float, a1: float, r: float, h: float, look_up: float = 1.0) -> void:
	var k := float(maxi(f, -15)) / float(n)
	var a := lerpf(a0, a1, k)
	_cam(c + Vector3(sin(a) * r, h, cos(a) * r), c + Vector3(0, look_up, 0))


func _g(x: float, z: float, up: float = 0.0) -> Vector3:
	return Vector3(x, MapBuilder.height(x, z) + up, z)


# ======================================================================== helpers: people
func _rig(app_over: Dictionary, pos: Vector3, yaw: float, outfit: String = "") -> CharacterRig:
	var a := Settings.random_appearance()
	a.char = "casual"
	for k in app_over:
		a[k] = app_over[k]
	if outfit != "":
		a = OutfitsExt.wear_preset(a, outfit)
	var r := CharacterRig.new()
	world.add_child(r)
	r.build(a)
	r.global_position = pos
	r.rotation.y = yaw
	if r.human:
		r.human._lod_t = 1.0e9      # always full-rate animation, however far the camera is
	temp.append(r)
	return r


## Turn a rig to face a point (rigs face +z at yaw 0).
func _face(r: Node3D, target: Vector3) -> void:
	var d := target - r.global_position
	r.rotation.y = atan2(d.x, d.z)


## Walk/run a rig from a to b at `speed` m/s (frame f, 0 = at a when f == f0), feet on the ground.
func _walk(r: CharacterRig, f: int, a: Vector3, b: Vector3, speed: float, f0: int = 0, mode: String = "walk", on_map: bool = true) -> void:
	var d := b - a
	d.y = 0.0
	var len := d.length()
	var t := clampf(float(f - f0) * DT * speed, 0.0, len)
	var p := a + d.normalized() * t
	p.y = MapBuilder.height(p.x, p.z) if on_map else a.y
	r.global_position = p
	r.rotation.y = atan2(d.x, d.z)
	var moving := t > 0.0 and t < len
	r.animate(_dt(), Vector3(0, 0, speed if moving else 0.0), true, mode)
	_place_crate(r)


## Give a rig a crate to hug; _place_crate() puts it between the hands every frame.
func _give_crate(r: CharacterRig, item: String) -> void:
	var c := Props.goods_crate(item)
	world.add_child(c)
	temp.append(c)
	c.top_level = true
	c.scale = Vector3.ONE * 0.72
	var box := Props.bounds(c)
	box = AABB(box.position * 0.72, box.size * 0.72)
	r.carry_mode = "front"
	r.carry_grip = clampf(box.size.x + 0.05, 0.22, 0.75)
	r.set_meta("t2_crate", c)
	r.set_meta("t2_box", box)


func _place_crate(r: CharacterRig) -> void:
	if not r.has_meta("t2_crate") or r.wrists.size() < 2:
		return
	var c: Node3D = r.get_meta("t2_crate")
	var box: AABB = r.get_meta("t2_box")
	var yaw := Basis(Vector3.UP, r.global_rotation.y)
	var mid := (r.wrists[0].global_position + r.wrists[1].global_position) * 0.5
	var target := mid - yaw.z * (box.size.z * 0.12)
	c.global_transform = Transform3D(yaw * Basis.from_scale(Vector3.ONE * 0.72), target - yaw * box.get_center())


func _idle(r: CharacterRig, mode: String = "walk") -> void:
	r.animate(_dt(), Vector3.ZERO, true, mode)


func _hold(r: CharacterRig, node: Node3D, item: String) -> void:
	Player.seat_in_hand(r, node, item)


# ======================================================================== helpers: cars
func _car(type: String, col: Color, pos: Vector3, fwd: Vector3, mps: float, ups: bool = false) -> Vehicle:
	var v := Vehicle.new()
	world.add_child(v)
	var yaw := atan2(-fwd.x, -fwd.z)
	v.setup("T2_%s_%d" % [type, temp.size()], type, col, Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 0.9, 0)), 1.0)
	temp.append(v)
	if ups:
		v.apply_upgrades({"engine": 2, "tires": 2, "suspension": 2})
	_launch(v, mps)
	return v


## Already at speed: a pedal down (else the parking hold brakes it), the velocity, and no false jolt / groove.
func _launch(v: Vehicle, mps: float) -> void:
	v.test_input = {"t": 1.0}
	v.linear_velocity = -v.global_transform.basis.z * mps
	v.angular_velocity = Vector3.ZERO
	v.sleeping = false
	v._vis_prev_v = v.linear_velocity
	v._trk_last.fill(Vector3.INF)


## A driver (or passenger) rig that rides in a seat; call _ride() every frame.
func _seat(v: Vehicle, app_over: Dictionary, seat: int = 0, outfit: String = "") -> Dictionary:
	var h := Node3D.new()
	world.add_child(h)
	temp.append(h)
	var a := Settings.random_appearance()
	a.char = "casual"
	for k in app_over:
		a[k] = app_over[k]
	if outfit != "":
		a = OutfitsExt.wear_preset(a, outfit)
	var r := CharacterRig.new()
	r.rotation.y = PI
	h.add_child(r)
	r.build(a)
	r.seat_type = v.vtype
	if r.human:
		r.human._lod_t = 1.0e9
	return {"h": h, "r": r, "v": v, "seat": seat}


func _ride(d: Dictionary, state: String = "drive") -> void:
	var v: Vehicle = d.v
	var h: Node3D = d.h
	var r: CharacterRig = d.r
	h.global_transform = v.seat_transform(int(d.seat))
	r.steer = v.steer / maxf(float(v.def.get("steer", 0.55)), 0.1)
	r.animate(_dt(), Vector3.ZERO, true, state)


## Dense path (3 m steps) through points, on the ground.
func _path(pts: Array, step: float = 3.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var n := maxi(1, int(ceil(a.distance_to(b) / step)))
		for k in n:
			var p := a.lerp(b, float(k) / float(n))
			out.append(Vector3(p.x, MapBuilder.height(p.x, p.z), p.z))
	var e: Vector3 = pts[pts.size() - 1]
	out.append(Vector3(e.x, MapBuilder.height(e.x, e.z), e.z))
	return out


## Shift a path sideways (+ = to the right of the direction of travel).
func _offset_path(path: PackedVector3Array, side: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in path.size():
		var a := path[maxi(i - 1, 0)]
		var b := path[mini(i + 1, path.size() - 1)]
		var t := (b - a)
		t.y = 0.0
		t = t.normalized()
		var right := Vector3(-t.z, 0, t.x)
		var p := path[i] + right * side
		p.y = MapBuilder.height(p.x, p.z)
		out.append(p)
	return out


## The raceway centre line as a 3D path starting at index i0 (wraps), n points.
func _race_path(i0: int, n: int, side: float = 0.0) -> PackedVector3Array:
	var line := PoiRaceway.line()
	var out := PackedVector3Array()
	for k in n:
		var i := (i0 + k) % line.size()
		var q := line[i] + PoiRaceway.normal(i) * side
		out.append(Vector3(q.x, MapBuilder.height(q.x, q.y), q.y))
	return out


## A car on a path: placed at index i, facing along it, at speed, and steered by a Pilot every physics tick.
func _car_on(path: PackedVector3Array, i: int, type: String, col: Color, mps: float, want: float, ups: bool = false) -> Vehicle:
	var a := path[i]
	var b := path[mini(i + 2, path.size() - 1)]
	var v := _car(type, col, a, (b - a).normalized(), mps, ups)
	var pl := Pilot.new()
	pl.car = v
	pl.path = path
	pl.i = i
	pl.want = want
	add_child(pl)
	temp.append(pl)
	v.set_meta("pilot", pl)
	return v


func _pilot(v: Vehicle) -> Pilot:
	return v.get_meta("pilot") as Pilot


## Flat forward direction of a car (no pitch / roll), for steady cameras.
func _fwd(v: Node3D) -> Vector3:
	var f := -v.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


## Camera riding along with a car: offset in the car's flat frame (x right, y up, z back), looking at a point
## in the same frame. Smoothed so road bumps don't shake the picture.
var _cf_pos := Vector3.ZERO
var _cf_fwd := Vector3.ZERO
func _cam_follow(v: Node3D, off: Vector3, look: Vector3, f: int, smooth: float = 0.35) -> void:
	var fw := _fwd(v)
	if _cf_fwd == Vector3.ZERO:
		_cf_fwd = fw
	_cf_fwd = _cf_fwd.lerp(fw, smooth).normalized()
	var right := Vector3(-_cf_fwd.z, 0, _cf_fwd.x)
	var base := v.global_position
	var p := base + right * off.x + Vector3.UP * off.y - _cf_fwd * off.z
	var l := base + right * look.x + Vector3.UP * look.y - _cf_fwd * look.z
	_cam(p, l)


## Snow kicked up behind a car's rear wheels (cheap white puffs), every other frame.
func _spray(v: Vehicle, f: int, amount: int = 5, col: Color = Color(0.97, 0.98, 1.0)) -> void:
	if f % 2 != 0:
		return
	var fw := _fwd(v)
	var right := Vector3(-fw.z, 0, fw.x)
	var back := v.global_position - fw * (v.half_length() * 0.75)
	for side: float in [-1.0, 1.0]:
		var p := back + right * side * v.half_width() * 0.9
		p.y = MapBuilder.height(p.x, p.z) + 0.15
		Burst.spawn(world, p, col, amount, 2.6, 0.16, 0.55, -6.0, 0.0)


# ======================================================================== helpers: fireworks
func _firework(pos: Vector3, c: Color, big: bool = true) -> void:
	Burst.spawn(world, pos, c, 150 if big else 90, 14.0 if big else 10.0, 0.62 if big else 0.48, 1.9, -4.0, 6.0)
	var fl := OmniLight3D.new()
	fl.light_color = c
	fl.light_energy = 5.0
	fl.omni_range = 45.0
	world.add_child(fl)
	temp.append(fl)
	fl.global_position = pos
	fl.set_meta("t2_flash", 1.0)


func _fade_flashes() -> void:
	for n in temp:
		if is_instance_valid(n) and n is OmniLight3D and (n as Node).has_meta("t2_flash"):
			var l := n as OmniLight3D
			l.light_energy = maxf(0.0, l.light_energy - 5.0 * DT / 0.7)


# ======================================================================== the pilot
## Steers a car along a path every physics tick (like the game's own test drivers): aim a little ahead,
## throttle to a wanted speed. `extra` overrides the pedals (handbrake for a drift).
class Pilot extends Node:
	var car: Vehicle
	var path: PackedVector3Array
	var i := 0
	var want := 30.0
	var look := 0.5
	var gain := 2.0
	var extra: Dictionary = {}
	var grip_acc := 5.0
	var spin := 0.0

	func _physics_process(_d: float) -> void:
		if car == null or not is_instance_valid(car) or path.size() < 2:
			return
		var p := car.global_position
		var best := i
		var bd := INF
		for k in range(i, mini(i + 14, path.size())):
			var q := path[k]
			var d2 := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
			if d2 < bd:
				bd = d2
				best = k
		i = best
		var v := car.linear_velocity.length()
		var step := maxf(0.5, path[mini(i + 1, path.size() - 1)].distance_to(path[i]))
		var j := mini(i + int((5.0 + look * v) / step), path.size() - 1)
		var loc := car.global_transform.affine_inverse() * path[j]
		var s := clampf(atan2(-loc.x, -loc.z) * gain, -1.0, 1.0)
		var w := want
		var k0 := mini(i + 1, path.size() - 1)
		var k1 := mini(i + int(30.0 / step), path.size() - 1)
		var k2 := mini(k1 + 1, path.size() - 1)
		if k2 > k1 and k0 > i:
			var d0 := Vector2(path[k0].x - path[i].x, path[k0].z - path[i].z)
			var d1 := Vector2(path[k2].x - path[k1].x, path[k2].z - path[k1].z)
			var ang := absf(d0.angle_to(d1))
			if ang > 0.06:
				w = minf(w, maxf(9.0, sqrt(grip_acc * (30.0 / ang))))
		var inp := {"t": 1.0 if v < w else 0.15, "b": 1.0 if v > w + 2.5 else 0.0, "s": s, "hb": false}
		for k in extra:
			inp[k] = extra[k]
		car.test_input = inp
		if spin != 0.0:
			car.angular_velocity.y = spin


# ======================================================================== THE TAKES (film order)
# Each _t_<name>(s) sets the place up and returns the per-frame step: step(f), f < 0 = hidden lead-in,
# 0 .. s.frames-1 = what the film shows, s.beat_frames = the frames of the beats inside the shot.

## 1. Dawn over the ranch, the logo pops on the first downbeat of the verse.
func _t_dawn(s: Dictionary) -> Callable:
	hold_minutes = 7.7 * 60.0
	_park(Vector3(-200, 0, 0))
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var hand := _rig({"char": "farmer"}, _g(-196, 4), -PI * 0.5)
	var pup := _rig({"char": "shiba", "hat": "santa"}, _g(-195, 6), -PI * 0.5)
	return func(f: int) -> void:
		_ease_line(f, n, Vector3(-128, 34, 30), Vector3(-149, 11.5, 1.5), Vector3(-205, 2, -8), Vector3(-212, 4, -3))
		_walk(hand, f, _g(-188, 3), _g(-232, 3), 1.5, -60)
		_walk(pup, f, _g(-187, 5), _g(-231, 5), 1.5, -60)
		var at := int(bf[1]) if bf.size() > 1 else 20
		_pop(logo, f, at)
		if f > n - 16:
			logo.modulate.a = clampf(float(n - f) / 14.0, 0.0, 1.0)


## 2. Baby animals at chick height in the morning sun: chicks and ducklings toddle at the lens, a friend scatters feed.
func _t_babies(s: Dictionary) -> Callable:
	_park(Vector3(-205, 0, 46))
	var n := int(s.frames)
	var cam_at := _g(-205.0, 42.4, 0.15)
	var look_at_p := _g(-210.5, 46.4, 0.32)
	var dir := (look_at_p - cam_at)
	dir.y = 0.0
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var little: Array = []
	for id in world.animal_nodes:
		var an: Node3D = world.animal_nodes[id]
		for a in Game.animals:
			if int(a.id) == int(id) and float(a.get("age", 1.0)) < 1.0 and (String(a.type) in ["chicken", "duck"]):
				little.append(an)
	for k in little.size():
		var an: Node3D = little[k]
		an.global_position = cam_at + dir * (2.1 + (k % 3) * 0.7 + (0.5 if k >= 3 else 0.0)) + side * (float(k % 3) - 1.0) * 0.55 + side * (0.25 if k >= 3 else -0.25)
		an.global_position.y = MapBuilder.height(an.global_position.x, an.global_position.z)
	var friend := _rig({"char": "farmer"}, cam_at + dir * 7.6 + side * 0.4, 0.0)
	friend.global_position.y = MapBuilder.height(friend.global_position.x, friend.global_position.z)
	_face(friend, cam_at)
	var bucket: Node3D = Props.load_model("res://assets/models/items/feed_bucket.glb", 1.0, 0.0)
	if bucket:
		_hold(friend, bucket, "feed_bucket")
	return func(f: int) -> void:
		for k in little.size():
			var an: Node3D = little[k]
			an.set("idle_t", 0.0)
			an.set("target", cam_at + dir * 0.9 + side * (float(k % 3) - 1.0) * 0.7)
		if (f + 60) % 26 == 0:
			friend.play_emote("scoop")
			Burst.spawn(world, friend.global_position + dir * -0.6 + Vector3(0, 0.9, 0), Color("#e8c66a"), 14, 2.2, 0.06, 0.8, -9.0, 0.0)
		_idle(friend)
		_line(f, n, cam_at - dir * 0.4, cam_at + dir * 0.2, look_at_p, look_at_p + Vector3(0, 0.02, 0))


## 3. Friends at work on the field: watering, hoeing, a crate of carrots carried off, the dog trotting by.
func _t_chores(s: Dictionary) -> Callable:
	hold_minutes = 10.4 * 60.0
	_park(Vector3(-210, 0, -30))
	var n := int(s.frames)
	for i in Game.PLOT_COUNT:
		Game.plots[i] = {"t": true, "c": ["carrot", "cabbage", "potato", "wheat"][i % 4], "s": 2 + (i % 2), "g": 0.0, "w": true}
		Game._mark("plot", i)
	var c := _g(-212.5, -37.5)
	var waterer := _rig({"char": "casual", "hat": "beanie"}, c + Vector3(-1.0, 0, 1.2), PI * 0.8, "winter_parka")
	var can: Node3D = Props.load_model("res://assets/models/items/watering_can.glb", 1.0, 0.0)
	if can:
		_hold(waterer, can, "watering_can")
	var hoer := _rig({"char": "farmer"}, c + Vector3(2.6, 0, -1.6), -PI * 0.3)
	var hoe: Node3D = Props.load_model("res://assets/models/items/hoe.glb", 1.0, 0.0)
	if hoe:
		_hold(hoer, hoe, "hoe")
	var carrier := _rig({"char": "punk", "hat": "santa"}, c, 0.0, "lumberjack")
	_give_crate(carrier, "carrot")
	var dog := _rig({"char": "husky"}, c, 0.0)
	var st := {"w": 0, "h": 0}
	return func(f: int) -> void:
		_orbit(f, n, c + Vector3(0.6, 0, 0.2), -1.95, -1.55, 6.4, 1.9, 0.95)
		if (f + 60) % 36 == 0:
			waterer.play_emote("pour")
		if (f + 60) % 30 == 0:
			hoer.play_emote("chop")
		_idle(waterer)
		_idle(hoer)
		_walk(carrier, f, c + Vector3(-5.5, 0, -3.2), c + Vector3(5.5, 0, 3.5), 1.5, -50, "carry")
		_walk(dog, f, c + Vector3(-7.0, 0, 3.6), c + Vector3(7.5, 0, -2.0), 3.4, -10)


## 4. Old Town at sunset, lamps just on: low on the sidewalk with a long lens, friends walk right past the lens.
func _t_town(s: Dictionary) -> Callable:
	_park(Vector3(150, 0, 20))
	var n := int(s.frames)
	var folks: Array = []
	var looks := [["casual", "beanie", "xmas_sweater"], ["suit", "santa", "formal"], ["adventurer", "elf", ""], ["shiba", "santa", ""], ["hoodie", "cap", "skater"]]
	for i in looks.size():
		var lk: Array = looks[i]
		folks.append(_rig({"char": lk[0], "hat": lk[1]}, _g(140, 10), 0.0, String(lk[2])))
	return func(f: int) -> void:
		for i in folks.size():
			var r: CharacterRig = folks[i]
			var z := 9.7 + (i % 2) * 0.8
			_walk(r, f, _g(139.5 - i * 1.7, z), _g(170.0 - i * 1.7, z), 1.35 + 0.05 * i, -60)
		_line(f, n, _g(151.0, 11.2, 1.05), _g(149.6, 11.2, 1.1), _g(118.0, 7.6, 2.4), _g(118.0, 7.4, 2.6))


## 5. The old pickup on the country loop road, two friends riding in the back.
func _t_pickup(s: Dictionary) -> Callable:
	hold_minutes = 12.2 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	var pts: Array = []
	for k in 40:
		var t := -PI * 0.5 - 0.62 + k * 0.032
		var q := MapBuilder.loop_point(t)
		pts.append(Vector3(q.x, 0, q.y))
	var path := _offset_path(_path(pts), 2.4)
	var v := _car_on(path, 2, "bramble", Color("#c0392b"), 30.0, 30.0)
	var drv := _seat(v, {"char": "farmer"})
	var bed := v.cargo_bed()
	var bpos: Vector3 = bed.get("pos", Vector3(0, 1.0, 1.2))
	var r1 := _rig({"char": "casual", "hat": "santa"}, Vector3.ZERO, 0.0, "xmas_sweater")
	var r2 := _rig({"char": "husky", "hat": "elf"}, Vector3.ZERO, 0.0)
	_clear_corridor(path, 7.0)
	_park(path[path.size() / 2])
	return func(f: int) -> void:
		_ride(drv)
		var xf := v.global_transform
		var ms := v.mscale
		for i in 2:
			var r: CharacterRig = [r1, r2][i]
			var loc := Vector3((-0.36 if i == 0 else 0.38) * ms / 1.6, bpos.y * ms / 1.6 + 0.02, (bpos.z + (0.15 if i == 0 else 0.55)) * ms / 1.6)
			r.global_position = xf * loc
			r.rotation = Vector3(0, xf.basis.get_euler().y + (PI * 0.5 if i == 0 else -PI * 0.5), 0)
			r.animate(_dt(), Vector3.ZERO, true, "sit")
		if f == -12:
			r1.play_emote("wave")
		if f == 6:
			r2.play_emote("cheer")
		speed_mps = v.linear_velocity.length()
		_cam_follow(v, Vector3(-3.1, 2.1, -1.4), Vector3(0.3, 1.0, 1.4), f)


## 6. Zephyr GT flat out on the straight road between the ranch and town: low beside the front wheel, full speed lines.
func _t_zephyr(s: Dictionary) -> Callable:
	hold_minutes = 13.2 * 60.0
	var n := int(s.frames)
	var path := _path([Vector3(-128, 0, 2.4), Vector3(92, 0, 2.4)])
	var v := _car_on(path, 1, "zephyr", Color("#e84393"), 50.0, 50.0, true)
	var drv := _seat(v, {"char": "suit", "hat": "cap"}, 0, "racer")
	_clear_corridor(path, 7.0)
	_park(Vector3(-20, 0, 2.4))
	return func(f: int) -> void:
		_ride(drv)
		speed_mps = v.linear_velocity.length()
		_cam_follow(v, Vector3(-2.9, 0.62, -3.4), Vector3(0.3, 0.75, 1.6), f, 0.5)


## 7. Drift on the frozen winter lake: the tail kicks out on ice, the car slides past sideways close to the camera.
func _t_drift(s: Dictionary) -> Callable:
	hold_minutes = 14.0 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	var c := Vector3(-300, 0.12, 356)
	var v0 := 21.0
	var x_at0 := c.x - 13.0
	var path := _path([Vector3(x_at0 - float(lead) * DT * v0 - 6.0, 0, c.z), Vector3(c.x + 60.0, 0, c.z)])
	var v := _car_on(path, 1, "driftcar" if Defs.VEHICLES.has("driftcar") else "comet", Color("#f1c40f"), v0, v0, true)
	var drv := _seat(v, {"char": "punk", "hat": "beanie"}, 0, "racer")
	var pl := _pilot(v)
	_park(c)
	return func(f: int) -> void:
		if f == 0:
			Engine.time_scale = 0.4
		if f == -8:
			pl.extra = {"t": 0.6, "s": -1.0, "hb": true}
			pl.spin = -2.3
		elif f == -1:
			pl.spin = 0.0
			pl.extra = {"t": 0.55, "s": 0.0, "hb": false}
		_ride(drv)
		speed_mps = v.linear_velocity.length()
		if f > -10:
			_spray(v, f, 9, Color(0.98, 0.98, 1.0))
			_spray(v, f + 1, 6, Color(0.9, 0.95, 1.0))
		_cam(c + Vector3(-1.5 + f * 0.03, 0.55, 4.6), v.global_position + Vector3(0, 0.45, 0))


## 8. Snowball fight in the ranch yard: the throw lands on the beat, the friend flops in the snow, one comes back.
func _t_snowball(s: Dictionary) -> Callable:
	hold_minutes = 14.6 * 60.0
	_park(Vector3(-225, 0, 4))
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var hit_f := int(bf[1]) if bf.size() > 1 else 20
	var thrower := _rig({"char": "adventurer", "hat": "santa"}, _g(-222.6, 6.9), 0.0)
	var target := _rig({"char": "casual", "hat": "beanie"}, _g(-227.9, 5.4), 0.0, "skater")
	var other := _rig({"char": "king", "hat": "elf"}, _g(-229.4, 3.4), 0.0)
	var pal := _rig({"char": "shiba", "hat": "santa"}, _g(-223.6, 4.6), 0.0)
	_face(thrower, target.global_position)
	_face(target, thrower.global_position)
	_face(other, thrower.global_position)
	_face(pal, target.global_position)
	var balls: Array = []
	for k in 2:
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.22
		ball.mesh = sm
		ball.material_override = Toon.mat(Color(0.97, 0.98, 1.0), 0.0)
		world.add_child(ball)
		temp.append(ball)
		ball.visible = false
		balls.append(ball)
	# [ball, from rig, to rig, release frame, hit frame]
	var flights := [[balls[0], thrower, target, hit_f - 20, hit_f], [balls[1], other, thrower, hit_f + 2, hit_f + 21]]
	var st := {"from0": Vector3.ZERO, "from1": Vector3.ZERO}
	return func(f: int) -> void:
		_line(f, n, _g(-224.6, 10.6, 1.25), _g(-225.6, 10.2, 1.3), _g(-225.0, 5.2, 1.05), _g(-225.5, 5.0, 1.1))
		if f == hit_f - 36:
			thrower.play_emote("scoop")
		if f == hit_f - 23:
			thrower.play_emote("throw")
		if f == hit_f - 14:
			other.play_emote("scoop")
		if f == hit_f - 1:
			other.play_emote("throw")
		for k in flights.size():
			var fl: Array = flights[k]
			var ball: MeshInstance3D = fl[0]
			var from_r: CharacterRig = fl[1]
			var to_r: CharacterRig = fl[2]
			var t0 := int(fl[3])
			var t1 := int(fl[4])
			if f == t0:
				st["from%d" % k] = from_r.wrists[1].global_position if from_r.wrists.size() > 1 else from_r.global_position + Vector3(0, 1.4, 0)
				ball.visible = true
			if f >= t0 and f <= t1:
				var kk := float(f - t0) / float(t1 - t0)
				var p: Vector3 = (st["from%d" % k] as Vector3).lerp(to_r.global_position + Vector3(0, 1.35, 0), kk)
				p.y += sin(kk * PI) * 1.0
				ball.global_position = p
			if f == t1:
				ball.visible = false
				Burst.spawn(world, to_r.global_position + Vector3(0, 1.4, 0), Color(0.97, 0.98, 1.0), 26, 4.0, 0.16, 0.6, -6.0, 0.0)
				to_r.snow_splat()
				if k == 0:
					var dir := (target.global_position - thrower.global_position).normalized()
					target.start_ragdoll(dir * 3.0 + Vector3(0, 2.5, 0), dir * 150.0 + Vector3(0, 60, 0))
					pal.play_emote("cheer")
		if f == hit_f - 3:
			Engine.time_scale = 0.4
		if f == hit_f + 3:
			thrower.play_emote("cheer")
		for r: CharacterRig in [thrower, other, pal]:
			_idle(r)
		if f < hit_f:
			_idle(target)


## 9. Down Sled Hill: two sleds racing side by side, snow flying.
func _t_sled(s: Dictionary) -> Callable:
	hold_minutes = 15.0 * 60.0
	var n := int(s.frames)
	var top := MapBuilder.SLED_HILL
	var dir := Vector2(cos(-0.57), sin(-0.57))
	var sleds: Array = []
	var riders: Array = []
	for i in 2:
		var side := Vector2(-dir.y, dir.x) * (i * 3.2 - 1.6)
		var pts := []
		for k in 12:
			var q := top + dir * (6.0 + k * 9.0) + side
			pts.append(Vector3(q.x, 0, q.y))
		var path := _path(pts)
		var v := _car_on(path, 2, "sled", Color.WHITE, 9.0, 30.0)
		sleds.append(v)
		riders.append(_seat(v, {"char": ["casual", "husky"][i], "hat": ["santa", "elf"][i]}, 0, ["xmas_sweater", ""][i]))
	_park(Vector3(top.x, 0, top.y) + Vector3(dir.x, 0, dir.y) * 40.0)
	return func(f: int) -> void:
		for i in 2:
			_ride(riders[i])
			_spray(sleds[i], f, 4)
		var a: Vehicle = sleds[0]
		speed_mps = a.linear_velocity.length()
		_cam_follow(a, Vector3(-2.7, 1.25, 3.6), Vector3(0.8, 0.5, -7.0), f, 0.4)


## 10. Ice fishing on Frosty Pond: the golden fish comes out of the hole on the beat.
func _t_fishing(s: Dictionary) -> Callable:
	hold_minutes = 15.6 * 60.0
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var hit_f := int(bf[1]) if bf.size() > 1 else 20
	var spots: Array = MapDense.fish_spots()
	var sp: Vector3 = Vector3(30, 0.05, 52)
	var pc := Vector2(MapBuilder.POND_C.x, MapBuilder.POND_C.y)
	var bd := INF
	for q: Vector3 in spots:
		var dd := Vector2(q.x, q.z).distance_to(pc)
		if dd < bd:
			bd = dd
			sp = q
	_park(sp)
	_clear_folk(sp, 16.0)
	var away := (Vector3(MapBuilder.POND_C.x, sp.y, MapBuilder.POND_C.y) - sp)
	away.y = 0.0
	away = away.normalized()
	var side := away.cross(Vector3.UP)
	var angler := _rig({"char": "casual", "hat": "beanie"}, sp + away * 0.95, 0.0, "winter_parka")
	_face(angler, sp)
	angler.carry_mode = "rod"
	var rod: Node3D = FishingSession.make_rod()
	if rod and angler.wrists.size() > 1:
		angler.wrists[1].add_child(rod)
	var fish: Node3D = Props.load_model("res://assets/models/items/fish_golden.glb", 1.8, 0.0)
	var buddy := _rig({"char": "husky", "hat": "santa"}, sp + away * 0.8 + side * 1.4, 0.0)
	_face(buddy, sp)
	return func(f: int) -> void:
		_line(f, n, sp - away * 3.4 + side * 0.9 + Vector3(0, 0.95, 0), sp - away * 3.0 + side * 0.7 + Vector3(0, 1.0, 0), sp + away * 0.7 + Vector3(0, 0.75, 0), sp + away * 0.7 + Vector3(0, 0.85, 0))
		if f == hit_f:
			Burst.spawn(world, sp + Vector3(0, 0.15, 0), Color(0.75, 0.9, 1.0), 26, 3.8, 0.13, 0.6, -8.0, 0.0)
			if rod:
				rod.visible = false
			if fish and angler.wrists.size() > 1:
				Player.seat_in_hand(angler, fish, "fish_golden")
				temp.append(fish)
			angler.play_emote("cheer")
		if f == hit_f + 4:
			buddy.play_emote("cheer")
		if f < hit_f:
			angler.animate(_dt(), Vector3.ZERO, true, "carry")
		else:
			_idle(angler)
		_idle(buddy)


## 11. The Christmas market at dusk, stall lights on: friends with steaming cocoa stroll toward the lens.
func _t_market(s: Dictionary) -> Callable:
	_park(Vector3(176, 0, 46))
	var n := int(s.frames)
	var c := _g(176, 50)
	var friends: Array = []
	var mugs: Array = []
	for i in 4:
		var r := _rig({"char": ["casual", "suit", "farmer", "hoodie"][i], "hat": ["santa", "beanie", "", "elf"][i]}, c, 0.0, ["xmas_sweater", "formal", "", "winter_parka"][i])
		var mug := Props.food_item("cocoa", 3)
		if r.wrists.size() > 1:
			r.wrists[1].add_child(mug)
			mug.position = Vector3(0, -0.075, 0.015)
			mug.rotation = Vector3(0, PI, 0)
			mugs.append(mug)
		friends.append(r)
	var key := OmniLight3D.new()
	key.light_color = Color("#ffcf8a")
	key.light_energy = 1.8
	key.omni_range = 9.0
	world.add_child(key)
	temp.append(key)
	key.global_position = c + Vector3(5.0, 2.6, 8.4)
	return func(f: int) -> void:
		for i in friends.size():
			var r: CharacterRig = friends[i]
			var z := 9.0 + (i % 2) * 1.1
			_walk(r, f, c + Vector3(-1.2 - i * 1.3, 0, z), c + Vector3(9.0 - i * 1.3, 0, z), 1.05, -40)
			if f == 2 + i * 6:
				r.play_emote("eat" if i % 2 == 0 else "wave")
		if f % 5 == 0:
			for m in mugs:
				var mm := m as Node3D
				if is_instance_valid(mm):
					Burst.spawn(world, mm.global_position + Vector3(0, 0.12, 0), Color(1, 1, 1, 0.55), 3, 0.15, 0.06, 1.3, 0.6, 0.0)
		_line(f, n, c + Vector3(7.2, 1.55, 9.2), c + Vector3(6.4, 1.55, 9.3), c + Vector3(-3.0, 1.35, 10.6), c + Vector3(-3.0, 1.35, 10.4))


## 12. Dusk on main street: every string light and lamp switches on, on the beat.
func _t_lights(s: Dictionary) -> Callable:
	hold_minutes = 18.1 * 60.0
	_park(Vector3(125, 0, -14))
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var on_f := int(bf[1]) if bf.size() > 1 else 20
	return func(f: int) -> void:
		hold_minutes = 1100.0 if f >= on_f else 1088.0
		Game.minutes = hold_minutes
		_line(f, n, Vector3(112, 6.5, -7.5), Vector3(117, 5.6, -6.0), Vector3(190, 3.2, 1.5), Vector3(192, 3.0, 2.0))


## Raceway helpers: index of the centre-line point nearest a spot.
func _race_i(x: float, z: float) -> int:
	return PoiRaceway.nearest(Vector2(x, z))


## 13. "Jingle bells": Snowblast Dragway - engines screaming on the line, the light goes green on the beat, launch.
func _t_race_pass(s: Dictionary) -> Callable:
	hold_minutes = 16.6 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	if RaceNet.inst:
		RaceNet.inst.set_physics_process(false)
		RaceNet.inst.set_process(false)
	var cars: Array = []
	var specs := [["zephyr", Color("#e84393"), DragStrip.LANE_X[0]], ["dragcar" if Defs.VEHICLES.has("dragcar") else "comet", Color("#2e86de"), DragStrip.LANE_X[1]]]
	for sp: Array in specs:
		var v := Vehicle.new()
		world.add_child(v)
		v.setup("T2_drag_%d" % cars.size(), String(sp[0]), sp[1], Transform3D(Basis.IDENTITY, Vector3(float(sp[2]), MapBuilder.height(float(sp[2]), 220.8) + 0.9, 220.8)), 1.0)
		v.apply_upgrades({"engine": 2, "tires": 2, "suspension": 2})
		temp.append(v)
		cars.append(v)
	var drivers: Array = [_seat(cars[0], {"char": "punk"}, 0, "racer"), _seat(cars[1], {"char": "suit", "hat": "santa"}, 0, "racer")]
	_park(Vector3(377, 0, 200))
	return func(f: int) -> void:
		var step := -1
		if f >= -48:
			step = 0
		if f >= -32:
			step = 1
		if f >= -16:
			step = 2
		DragStrip.set_lights(step, f >= 0, [false, false])
		for k in cars.size():
			var v: Vehicle = cars[k]
			v.test_input = {"t": 0.0, "b": 0.0, "hb": true} if f < 0 else {"t": 1.0, "s": 0.0}
			_ride(drivers[k])
			if k == 0 and f >= -24 and f < 14 and f % 2 == 0:
				var fw := _fwd(v)
				var rt := Vector3(-fw.z, 0, fw.x)
				for sd: float in [-1.0, 1.0]:
					var p := v.global_position - fw * (v.half_length() * 0.85) + rt * sd * v.half_width() * 0.85
					p.y = MapBuilder.height(p.x, p.z) + 0.2
					Burst.spawn(world, p, Color(0.86, 0.87, 0.92), 5, 2.2, 0.28, 0.8, 1.2, 0.0)
		var a: Vehicle = cars[1]
		speed_mps = a.linear_velocity.length()
		var k := float(maxi(f, 0))
		_cam(_g(383.3, 226.4 - k * 0.12, 1.55), _g(376.6, 206.0 - k * 0.2, 2.1))


## 14. "Jingle bells": wheel to wheel down the dragway at 170 km/h, low beside them, full speed lines.
func _t_race_side(s: Dictionary) -> Callable:
	hold_minutes = 16.7 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	if RaceNet.inst:
		RaceNet.inst.set_physics_process(false)
		RaceNet.inst.set_process(false)
	var v0 := 46.0
	var z0 := 70.0 + float(lead) * DT * v0
	var p1 := _path([Vector3(DragStrip.LANE_X[0], 0, z0 + 6.0), Vector3(DragStrip.LANE_X[0], 0, -150.0)])
	var p2 := _path([Vector3(DragStrip.LANE_X[1], 0, z0 + 6.0), Vector3(DragStrip.LANE_X[1], 0, -150.0)])
	var a := _car_on(p1, 2, "zephyr", Color("#e84393"), v0, v0 + 0.6, false)
	var b := _car_on(p2, 2, "comet", Color("#2e86de"), v0, v0, false)
	var da := _seat(a, {"char": "punk"}, 0, "racer")
	var db := _seat(b, {"char": "suit", "hat": "santa"}, 0, "racer")
	_park(Vector3(377, 0, 60))
	return func(f: int) -> void:
		_ride(da)
		_ride(db)
		speed_mps = b.linear_velocity.length()
		_cam_follow(b, Vector3(3.6, 1.3, -5.6), Vector3(-3.6, 0.95, 1.5), f, 0.5)


## 15. "Jingle all the way": four friends slide through the big snowy sweep of Frostbite Raceway, snow flying.
func _t_race_corner(s: Dictionary) -> Callable:
	hold_minutes = 16.8 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	var cars: Array = []
	var specs := [["zephyr", Color("#e84393"), -1.8, -292.0], ["comet", Color("#2e86de"), 1.8, -292.0], ["driftcar" if Defs.VEHICLES.has("driftcar") else "woolly", Color("#f1c40f"), -1.8, -284.0], ["bramble", Color("#27ae60"), 1.8, -284.0]]
	for sp: Array in specs:
		var i0 := _race_i(-246, float(sp[3]))
		var path := _race_path(i0, 110, float(sp[2]))
		var car := _car_on(path, 0, String(sp[0]), sp[1], 17.0, 25.0, true)
		_pilot(car).grip_acc = 5.5
		cars.append(car)
		cars.append(_seat(car, {"char": ["punk", "suit", "adventurer", "farmer"][(cars.size() / 2) % 4]}, 0, "racer"))
	_park(Vector3(-262, 0, -330))
	return func(f: int) -> void:
		for k in range(0, cars.size(), 2):
			var car: Vehicle = cars[k]
			_ride(cars[k + 1])
			if k < 6:
				_spray(car, f, 4)
		var tail: Vehicle = cars[6]
		speed_mps = tail.linear_velocity.length()
		_cam_follow(tail, Vector3(3.0, 4.6, 10.5), Vector3(-0.8, 0.5, -11.0), f, 0.25)


## 16. Casino: the Wreath Wheel spinning, the winner cheering in its warm light (front three-quarter view).
func _t_casino(s: Dictionary) -> Callable:
	var n := int(s.frames)
	var hall: Node3D = world.get_node_or_null("CasinoHall")
	var gy: float = float(hall.get("gy")) if hall else 0.0
	_park(Vector3(326, gy, 278))
	var lucky := _rig({"char": "suit", "hat": "santa"}, Vector3(332.3, gy, 271.9), 0.0, "formal")
	var pal := _rig({"char": "casual", "hat": "elf"}, Vector3(333.6, gy, 272.9), 0.0, "xmas_sweater")
	var cam_p := Vector3(328.0, gy + 1.5, 275.2)
	_face(lucky, cam_p.lerp(Vector3(330.6, gy, 270.4), 0.45))
	_face(pal, cam_p)
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffcf7a")
	glow.light_energy = 2.2
	glow.omni_range = 4.5
	world.add_child(glow)
	temp.append(glow)
	glow.global_position = Vector3(331.2, gy + 2.0, 271.4)
	return func(f: int) -> void:
		if f == -36 and hall and hall.has_method("_wheel_go"):
			hall.call("_wheel_go", 7, 0, "", false)
		if f == 0:
			lucky.play_emote("cheer")
		if f == 4:
			pal.play_emote("cheer")
		_idle(lucky)
		_idle(pal)
		_line(f, n, cam_p, cam_p + Vector3(0.4, 0.05, -0.3), Vector3(331.6, gy + 1.75, 271.4), Vector3(331.6, gy + 1.8, 271.3))


func _t_arcade(s: Dictionary) -> Callable:
	hold_minutes = 21.0 * 60.0
	var n := int(s.frames)
	_park(Vector3(312, 0, 175))
	var gamer := _rig({"char": "hoodie", "hat": "cap"}, Vector3(322.0, 0.06, 172.4), PI * 0.5, "skater")
	var pal := _rig({"char": "shiba", "hat": "elf"}, Vector3(322.0, 0.06, 177.6), PI * 0.5)
	return func(f: int) -> void:
		if f == -24:
			pal.play_emote("dance")
		if f == 2:
			gamer.play_emote("cheer")
		_idle(gamer)
		_idle(pal)
		_line(f, n, Vector3(317.4, 1.55, 175.6), Vector3(318.6, 1.5, 174.9), Vector3(323.0, 1.4, 172.8), Vector3(323.0, 1.35, 172.9))


func _t_jazz(s: Dictionary) -> Callable:
	hold_minutes = 21.0 * 60.0
	var n := int(s.frames)
	var c := Vector3(-2600, 0, 2600)
	_park(c)
	return func(f: int) -> void:
		_line(f, n, c + Vector3(1.2, 1.5, -2.5), c + Vector3(0.6, 1.4, -4.6), c + Vector3(-0.4, 1.3, -10.3), c + Vector3(-0.5, 1.3, -10.3))


func _t_cinema(s: Dictionary) -> Callable:
	hold_minutes = 21.0 * 60.0
	var n := int(s.frames)
	var hall: Node3D = world.get_node_or_null("CinemaHall")
	var gy := hall.position.y if hall else 0.0
	_park(Vector3(252, gy, 236))
	if not world.has_meta("t2_film"):
		world.set_meta("t2_film", true)
		Game.request("cinema_load", [CinemaSync.BUILTIN])
	var seats: Array = []
	var r := 2
	for k in 4:
		var x := 252.0 + (-1.0 if k < 2 else 1.0) * (1.23 + 0.66 * (k % 2))
		var rig := _rig({"char": ["casual", "husky", "suit", "punk"][k], "hat": ["santa", "", "beanie", "elf"][k]}, Vector3(x, gy + 0.56 + 0.25 * r, 228.0 + 1.6 * r), PI)
		seats.append(rig)
	var screens: Array = []
	if hall:
		for x in hall.find_children("*", "", true, false):
			if x is CinemaScreen:
				screens.append(x)
	for sc: CinemaScreen in screens:
		_restore.append(func() -> void: sc.set_process(true))
	var corn := Props.food_item("gingerbread", 3)
	if seats[0].wrists.size() > 1:
		seats[0].wrists[1].add_child(corn)
	return func(f: int) -> void:
		for i in seats.size():
			(seats[i] as CharacterRig).animate(_dt(), Vector3.ZERO, true, "sit")
		if f == -6:
			for sc: CinemaScreen in screens:
				sc.set_process(false)
				if sc._vp:
					sc._vp.paused = true
		if f == 2:
			seats[0].play_emote("eat")
		_line(f, n, Vector3(254.0, gy + 2.85, 235.4), Vector3(253.4, gy + 2.75, 234.4), Vector3(252.0, gy + 2.6, 219.4), Vector3(252.0, gy + 2.6, 219.4))


func _room(shop: String) -> Vector3:
	return StoreInteriors.room_center(shop)


func _t_boutique(s: Dictionary) -> Callable:
	hold_minutes = 13.0 * 60.0
	var n := int(s.frames)
	var c := _room("clothes")
	_park(c)
	var model := _rig({"char": "casual", "hat": "santa"}, c + Vector3(0.6, 0, 0.4), 0.3, "xmas_sweater")
	var pal := _rig({"char": "suit"}, c + Vector3(-1.6, 0, 1.2), 0.9, "formal")
	return func(f: int) -> void:
		if f == -20:
			model.play_emote("dance")
		if f == 1:
			pal.play_emote("wave")
		_idle(model)
		_idle(pal)
		_line(f, n, c + Vector3(2.4, 1.5, 4.2), c + Vector3(1.6, 1.45, 3.6), c + Vector3(0.0, 1.2, 0.2), c + Vector3(0.0, 1.2, 0.2))


func _t_diner(s: Dictionary) -> Callable:
	hold_minutes = 12.5 * 60.0
	var n := int(s.frames)
	var c := _room("diner")
	_park(c)
	var eater := _rig({"char": "farmer"}, c + Vector3(-1.2, 0, -2.4), PI * 0.15, "")
	var burger := Props.food_item("burger", 3)
	if eater.wrists.size() > 1:
		eater.wrists[1].add_child(burger)
		burger.position = Vector3(0, -0.06, 0.02)
	var pal := _rig({"char": "casual", "hat": "beanie"}, c + Vector3(0.1, 0, -2.2), -PI * 0.2, "chef")
	return func(f: int) -> void:
		if f == -2:
			eater.play_emote("eat")
		if f == 6:
			pal.play_emote("cheer")
		_idle(eater)
		_idle(pal)
		_line(f, n, c + Vector3(-2.6, 1.6, 1.6), c + Vector3(-2.2, 1.55, 0.9), c + Vector3(-0.8, 1.3, -2.9), c + Vector3(-0.8, 1.3, -2.9))


func _t_cafe(s: Dictionary) -> Callable:
	hold_minutes = 16.0 * 60.0
	var n := int(s.frames)
	var c := _room("coffee")
	_park(c)
	var si: Node = world.get_node_or_null("StoreInteriors")
	var seats: Array = []
	if si:
		for sd: Dictionary in si.get("_seats"):
			if String(sd.get("shop", "")) == "coffee":
				seats.append(sd)
	var sitters: Array = []
	for k in mini(3, seats.size()):
		var sd: Dictionary = seats[k]
		var r := _rig({"char": ["casual", "king", "husky"][k], "hat": ["beanie", "", "santa"][k]}, sd.pos, float(sd.yaw) + PI, ["winter_parka", "", ""][k])
		var mug := Props.food_item("cocoa", 3)
		if r.wrists.size() > 1:
			r.wrists[1].add_child(mug)
			mug.position = Vector3(0, -0.075, 0.015)
			mug.rotation = Vector3(0, PI, 0)
		sitters.append(r)
	var look := c
	if sitters.size() > 0:
		look = (sitters[0] as Node3D).global_position
	return func(f: int) -> void:
		for i in sitters.size():
			(sitters[i] as CharacterRig).animate(_dt(), Vector3.ZERO, true, "sit")
		if f == 0 and sitters.size() > 0:
			sitters[0].play_emote("eat")
		_line(f, n, look + Vector3(2.4, 1.3, 2.4), look + Vector3(1.9, 1.2, 1.9), look + Vector3(0, 0.9, 0), look + Vector3(0, 0.9, 0))


func _t_shop(s: Dictionary) -> Callable:
	hold_minutes = 11.0 * 60.0
	var n := int(s.frames)
	var c := _room("general")
	_park(c)
	var buyer := _rig({"char": "punk", "hat": "santa"}, c, 0.0, "lumberjack")
	_give_crate(buyer, "cocoa_mix" if Defs.ITEMS.has("cocoa_mix") else "carrot")
	return func(f: int) -> void:
		_walk(buyer, f, c + Vector3(-3.2, 0, -1.4), c + Vector3(3.2, 0, -0.6), 1.5, -36, "carry", false)
		_line(f, n, c + Vector3(0.6, 1.5, 3.6), c + Vector3(0.9, 1.45, 3.2), c + Vector3(-0.2, 1.1, -1.6), c + Vector3(0.4, 1.1, -1.6))


## 24. "Jingle bells": the freight-truck heist on Old Town main street at night - grab a crate and run.
func _t_heist(s: Dictionary) -> Callable:
	hold_minutes = 22.5 * 60.0
	var n := int(s.frames)
	var heist: Heist = main.get_tree().get_first_node_in_group("heist")
	if heist == null or heist.trucks.is_empty():
		return func(_f: int) -> void: pass
	var tr: CargoTruck = heist.trucks[0]
	# our truck stops on the main-street loop (route 2) under the string lights, the others are out of sight
	var keep := [tr.route, tr.s, tr._stop_t]
	var r2 := 2 if TrafficCar.routes.size() > 2 else tr.route
	var total: float = float((TrafficCar.routes[r2] as Dictionary).total)
	var best := 0.0
	var bd := INF
	var sv := 0.0
	while sv < total:
		var q := TrafficCar.pos_on(r2, sv)
		var dd := Vector2(q.x - 168.0, q.z - 2.4).length()
		if dd < bd:
			bd = dd
			best = sv
		sv += 1.0
	tr.route = r2
	tr.s = best
	tr._stop_t = 60.0
	tr.speed_now = 0.0
	tr._place(0.0)
	for other in heist.trucks:
		if other != tr:
			(other as Node3D).visible = false
	_restore.append(func() -> void:
		tr.route = int(keep[0])
		tr.s = float(keep[1])
		tr._stop_t = float(keep[2])
		tr._place(0.0)
		for other in heist.trucks:
			(other as Node3D).visible = true)
	if tr.get("_marker"):
		(tr.get("_marker") as Node3D).scale = Vector3.ZERO
	var rear := tr.rear_pos()
	var fwd := -tr.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0, fwd.x)
	_park(rear + Vector3(0, 0, 40))
	_clear_corridor(PackedVector3Array([rear + fwd * 60.0, rear - fwd * 60.0]), 7.5)
	_clear_folk(rear, 10.0)
	var thief := _rig({"char": "hoodie", "hat": "beanie", "hat_color": "#2d3436"}, rear, 0.0)
	thief.carry_mode = "front"
	var lookout := _rig({"char": "fox"}, rear - fwd * 3.4 - right * 2.6, 0.0)
	var st := {"has": false}
	print("[heist] truck rear at %s facing %s" % [rear, fwd])
	return func(f: int) -> void:
		var run_from := rear - fwd * 0.6
		var run_to := rear - fwd * 6.0 - right * 8.0
		if f < 2:
			thief.global_position = rear - fwd * 0.5
			_face(thief, rear + fwd * 2.0)
			if f == -14:
				thief.play_emote("pick")
			_idle(thief)
		else:
			if not st.has:
				_give_crate(thief, "potato")
				st.has = true
			_walk(thief, f, run_from, run_to, 5.6, 2, "carry")
		_face(lookout, thief.global_position)
		if f == 8:
			lookout.play_emote("wave")
		_idle(lookout)
		_line(f, n, rear - fwd * 7.2 + right * 3.4 + Vector3(0, 1.6, 0), rear - fwd * 6.8 + right * 3.0 + Vector3(0, 1.55, 0), rear + fwd * 1.0 + Vector3(0, 1.4, 0), rear - fwd * 2.0 - right * 1.5 + Vector3(0, 1.3, 0))


## 25. "Jingle bells": the getaway - two Sheriff cruisers on our tail, lights flashing.
func _t_chase(s: Dictionary) -> Callable:
	hold_minutes = 22.6 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	var heist: Heist = main.get_tree().get_first_node_in_group("heist")
	var v0 := 32.0
	var start_x := 190.0 - float(lead + 20) * DT * v0
	var path := _path([Vector3(start_x - 6.0, 0, 2.4), Vector3(330, 0, 2.4)])
	_no_traffic()
	var car := _car_on(path, 2, "puddle", Color("#f1c40f"), v0, v0)
	car.lights_on = true
	var drv := _seat(car, {"char": "hoodie", "hat": "beanie"}, 0)
	var cops: Array = []
	if heist:
		for k in 2:
			var cop := PoliceCar.new()
			cop.id = 990 + k
			heist.add_child(cop)
			cop.build(false)
			temp.append(cop)
			cops.append(cop)
	_park(Vector3(190, 0, 2.4))
	return func(f: int) -> void:
		_ride(drv)
		var cp := car.global_position
		var fw := _fwd(car)
		for k in cops.size():
			var cop: PoliceCar = cops[k]
			var back := 9.5 + k * 8.5
			var lat := (-1.2 if k == 0 else 1.3)
			var p := cp - fw * back + Vector3(-fw.z, 0, fw.x) * lat
			p.y = MapBuilder.height(p.x, p.z) + 0.05
			cop.yaw = atan2(-fw.x, -fw.z)
			cop.vel = car.linear_velocity
			cop.global_transform = Transform3D(Basis(Vector3.UP, cop.yaw), p)
		speed_mps = car.linear_velocity.length()
		_cam_follow(car, Vector3(-3.4, 1.0, -5.0), Vector3(0.4, 0.9, 6.0), f, 0.45)


## 26. "Jingle all the way": side-on with a long lens - the bear charges in through the ranch's back gate, rears up and
## swats the friend away from the lens on the beat, then gets a bat on the nose.
func _t_bear(s: Dictionary) -> Callable:
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var swat_f := int(bf[2]) if bf.size() > 2 else 40
	var bonk_f := int(bf[3]) if bf.size() > 3 else 60
	var bear: Node3D = world.get_node_or_null("CombatBear")
	_park(_g(-262, 0))
	_clear_folk(_g(-262, 0), 30.0)
	var west := -PI * 0.5
	var a := _rig({"char": "farmer"}, _g(-260.6, 0.0), west)
	var b := _rig({"char": "casual", "hat": "santa"}, _g(-259.1, 1.5), west, "winter_parka")
	var d := _rig({"char": "husky", "hat": "elf"}, _g(-257.6, 2.6), west)
	for pair: Array in [[a, "w_pan"], [b, "w_bat"]]:
		var g := CombatGear.model(String(pair[1]))
		if g:
			CombatGear.seat(pair[0], g, String(pair[1]))
	var st := {"flop": false}
	if bear:
		bear.set_physics_process(false)
	return func(f: int) -> void:
		if bear:
			var k := clampf(float(f + 30) / float(swat_f + 30 - 8), 0.0, 1.0)
			bear.global_position = _g(-273.0 + 10.4 * k, 0.0)
			bear.rotation.y = -PI * 0.5
			bear.set("st", "swipe" if (f >= swat_f - 9 and f < swat_f + 14) else ("charge" if k < 1.0 else "idle"))
			bear.call("_animate", _dt())
			if bear.get("_bar"):
				(bear.get("_bar") as Node3D).visible = false
			if f == bonk_f:
				bear.call("bear_fx", 6)
		# the swat: the friend flies off to the right and away from the lens, lands, sits dazed
		if f == swat_f and not st.flop:
			st.flop = true
			a.dizzy(2.4)
		if f >= swat_f and f < swat_f + 14:
			var kk := float(f - swat_f) / 14.0
			var p := _g(-260.6 + 2.6 * kk, 0.0 + 3.2 * kk)
			p.y += sin(kk * PI) * 1.3
			a.global_position = p
			a.rotation = Vector3(0, west, -0.9 * sin(kk * PI))
			a.animate(_dt(), Vector3(0, 2.0, -2.0), false, "walk")
		elif f >= swat_f + 14:
			a.rotation = Vector3(0, west, 0)
			a.animate(_dt(), Vector3.ZERO, true, "sit")
		else:
			_idle(a)
		if f == bonk_f - 7:
			b.play_emote("chop")
		if f == bonk_f + 6:
			d.play_emote("cheer")
		_idle(b)
		_idle(d)
		_line(f, n, _g(-262.6, -13.0, 2.7), _g(-261.8, -13.0, 2.7), _g(-262.2, 0.4, 1.25), _g(-261.4, 0.4, 1.25))


## 27. Garland Avenue at night: the Zephyr flies through the neon city.
func _t_city(s: Dictionary) -> Callable:
	hold_minutes = 21.8 * 60.0
	var n := int(s.frames)
	var lead := int(s.lead)
	var v0 := 36.0
	var start_x := 324.0 - float(lead + 20) * DT * v0
	var path := _path([Vector3(start_x - 6.0, 0, 328.4), Vector3(356, 0, 328.4)])
	var car := _car_on(path, 2, "zephyr", Color("#e74c3c"), v0, v0, true)
	car.lights_on = true
	var drv := _seat(car, {"char": "suit", "hat": "santa"}, 0, "formal")
	_no_traffic()
	_park(Vector3(300, 0, 330))
	var cpos := _g(339.0, 324.2, 0.8)
	return func(f: int) -> void:
		_ride(drv)
		speed_mps = car.linear_velocity.length() if car.global_position.distance_to(cpos) < 25.0 else 0.0
		var aim := car.global_position + Vector3(-3.0, 1.1, 0.0)
		aim = aim.lerp(_g(250.0, 327.0, 3.0), clampf((car.global_position.x - 318.0) / 30.0, 0.0, 0.55))
		_cam(cpos + Vector3(float(maxi(f, 0)) * 0.02, 0, 0), aim)


## 28. The village rink at night: friends gliding round under the string lights.
func _t_rink(s: Dictionary) -> Callable:
	hold_minutes = 21.0 * 60.0
	var n := int(s.frames)
	var c := Vector3(-252.0, 0.55, 177.0)
	_park(c)
	var skaters: Array = []
	var who := [["casual", "santa", "skater"], ["punk", "beanie", "winter_parka"], ["farmer", "", ""], ["adventurer", "elf", ""], ["suit", "beanie", "xmas_sweater"], ["husky", "santa", ""]]
	for i in who.size():
		var w: Array = who[i]
		skaters.append(_rig({"char": w[0], "hat": w[1]}, c, 0.0, String(w[2])))
	return func(f: int) -> void:
		for i in skaters.size():
			var r: CharacterRig = skaters[i]
			var ang := float(f) * DT * 0.32 + i * 0.36
			var rx := 24.0 - (i % 2) * 1.6
			var rz := 6.6 - (i % 2) * 1.2
			var p := c + Vector3(-cos(ang) * rx, 0, sin(ang) * rz)
			var tng := Vector3(sin(ang) * rx, 0, cos(ang) * rz).normalized()
			r.global_position = p
			r.rotation = Vector3(0.14, atan2(tng.x, tng.z), -0.08)
			r.animate(_dt(), Vector3(0, 0, 1.25), true, "walk")
		var lead_r: CharacterRig = skaters[2]
		var lp := lead_r.global_position
		_cam(lp + Vector3(0.0, 1.35, 4.8), lp + Vector3(-2.5, 1.0, -0.5))


## 29. Snowcrown Castle at night: up through the gate into the courtyard, friends at the tree, the beacon lit.
func _t_castle(s: Dictionary) -> Callable:
	hold_minutes = 21.6 * 60.0
	var n := int(s.frames)
	Game.missions["poi"] = {"castle": {"until": 1.0e9, "day": 0, "wins": 0, "by": ""}}
	_park(Vector3(345, 40, -350))
	var gy := 40.0
	var walkers: Array = []
	var looks := [["king", "", ""], ["casual", "santa", "xmas_sweater"], ["adventurer", "elf", ""]]
	for i in looks.size():
		var lk: Array = looks[i]
		walkers.append(_rig({"char": lk[0], "hat": lk[1]}, Vector3(340, gy, -350), 0.0, String(lk[2])))
	return func(f: int) -> void:
		for i in walkers.size():
			var r: CharacterRig = walkers[i]
			var a := Vector3(337.0 + i * 1.3, gy, -345.5 - i * 0.6)
			var b := Vector3(343.0 + i * 1.3, gy, -353.0 - i * 0.6)
			var t := clampf(float(f + 40) * DT * 1.3, 0.0, a.distance_to(b))
			r.global_position = a + (b - a).normalized() * t
			r.rotation.y = atan2(b.x - a.x, b.z - a.z)
			r.animate(_dt(), Vector3(0, 0, 1.3), true, "walk")
			if f == 10 + i * 6:
				r.play_emote("wave")
		_line(f, n, Vector3(330.6, 43.4, -345.4), Vector3(333.6, 43.9, -348.2), Vector3(368, 47, -358), Vector3(370, 48.5, -360))


## 30. Ten friends in their best outfits walking at you off the city plaza at night, the big tree behind them.
func _t_crew(s: Dictionary) -> Callable:
	hold_minutes = 21.8 * 60.0
	var n := int(s.frames)
	var c := _g(295, 334)
	_park(c)
	_no_traffic()
	_clear_folk(c, 14.0)
	var crew: Array = []
	var looks := [["casual", "santa", "xmas_sweater"], ["punk", "beanie", "racer"], ["farmer", "", ""], ["suit", "", "formal"], ["horse", "santa", ""],
		["adventurer", "elf", ""], ["hoodie", "cap", "skater"], ["king", "", ""], ["husky", "antlers", ""], ["casual", "cowboy", "cowboy"]]
	for i in looks.size():
		var lk: Array = looks[i]
		crew.append(_rig({"char": lk[0], "hat": lk[1]}, c, 0.0, String(lk[2])))
	var sp := 1.35
	var key := OmniLight3D.new()
	key.light_color = Color("#ffd9a6")
	key.light_energy = 2.2
	key.omni_range = 12.0
	world.add_child(key)
	temp.append(key)
	return func(f: int) -> void:
		var z0 := 332.4 - float(f + 40) * DT * sp
		for i in crew.size():
			var row := 0 if i < 5 else 1
			var r: CharacterRig = crew[i]
			var x := 295.0 + (float(i % 5) - 2.0) * 1.35 + (0.65 if row == 1 else 0.0)
			r.global_position = _g(x, z0 + row * 1.5 + absf(float(i % 5) - 2.0) * 0.35)
			r.rotation.y = PI
			r.animate(_dt(), Vector3(0, 0, sp), true, "walk")
			if f == 6 + i * 3 and i % 3 == 0:
				r.play_emote("wave")
		key.global_position = _g(295.0, z0 - 3.0, 3.0)
		_cam(_g(295.5, z0 - 4.8, 1.0), _g(295.0, z0 + 3.0, 2.2))


## 30b. Old Town main street at night: a slow rise down the street under the string lights, friends with cocoa.
func _t_nightst(s: Dictionary) -> Callable:
	hold_minutes = 21.9 * 60.0
	var n := int(s.frames)
	_park(Vector3(175, 0, -14))
	var friends: Array = []
	for i in 3:
		var r := _rig({"char": ["casual", "suit", "punk"][i], "hat": ["santa", "beanie", "elf"][i]}, _g(170, 9), 0.0, ["xmas_sweater", "formal", "winter_parka"][i])
		var mug := Props.food_item("cocoa", 3)
		if r.wrists.size() > 1:
			r.wrists[1].add_child(mug)
			mug.position = Vector3(0, -0.075, 0.015)
			mug.rotation = Vector3(0, PI, 0)
		friends.append(r)
	return func(f: int) -> void:
		for i in friends.size():
			var z := 9.4 + (i % 2) * 0.9
			_walk(friends[i], f, _g(171.0 - i * 1.3, z), _g(150.0 - i * 1.3, z), 1.25, -50)
		_line(f, n, Vector3(185.5, 2.2, 5.6), Vector3(181.0, 3.6, 4.6), Vector3(150, 2.6, 1.0), Vector3(150, 3.2, 1.5))


## 31. Fireworks over the town tree, ten friends dancing - a burst on every beat.
func _t_party(s: Dictionary) -> Callable:
	hold_minutes = 21.6 * 60.0
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var pl := MapBuilder.PLAZA
	var c := Vector3(pl.x, MapBuilder.height(pl.x, pl.z - 2.5), pl.z)
	_park(c)
	_clear_folk(c, 40.0)
	var key := OmniLight3D.new()
	key.light_color = Color("#ffd9a6")
	key.light_energy = 1.4
	key.omni_range = 14.0
	world.add_child(key)
	temp.append(key)
	key.global_position = c + Vector3(0, 3.6, -7.5)
	var crew: Array = []
	var who := ["shiba", "punk", "king", "husky", "farmer", "suit", "horse", "adventurer", "casual", "worker"]
	var hats := ["santa", "elf", "antlers", "santa", "cowboy", "beanie", "santa", "cap", "elf", "antlers"]
	var outfits := ["", "racer", "", "", "", "formal", "", "", "xmas_sweater", ""]
	for i in 10:
		var front := i < 5
		var x := (i - 2) * 1.7 if front else (i - 7) * 1.7 + 0.85
		crew.append(_rig({"hat": hats[i], "char": who[i]}, c + Vector3(x, 0, -3.4 if front else -1.5), PI, outfits[i]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var cols := [Color("#ff5a4f"), Color("#ffd166"), Color("#5ad18a"), Color("#6fb6ff"), Color("#ff8de1"), Color("#ffffff")]
	var moves := ["dance", "dance", "cheer", "dance", "wave", "dance", "cheer", "dance", "dance", "cheer"]
	return func(f: int) -> void:
		for i in crew.size():
			var r: CharacterRig = crew[i]
			if f == -40 + i * 2:
				r.play_emote(moves[i])
			if bf.has(f) and moves[i] == "cheer":
				r.play_emote("cheer")
			_idle(r)
		if bf.has(f) or bf.has(f - 10):
			var big := bf.has(f)
			var fp := pl + Vector3(rng.randf_range(-13, 13), rng.randf_range(9.5, 15.5), rng.randf_range(14, 24))
			_firework(fp, cols[rng.randi() % cols.size()], big)
		_fade_flashes()
		_line(f, n, c + Vector3(-2.8, 0.95, -9.0), c + Vector3(-0.9, 1.3, -7.6), c + Vector3(0.4, 3.0, 4.0), c + Vector3(0.2, 3.9, 6.0))


## 32. Up into the sky: the camera rises past the tree's star into the fireworks.
func _t_sky(s: Dictionary) -> Callable:
	hold_minutes = 21.6 * 60.0
	var n := int(s.frames)
	var bf: Array = s.beat_frames
	var pl := MapBuilder.PLAZA
	var c := Vector3(pl.x, MapBuilder.height(pl.x, pl.z), pl.z)
	_park(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var cols := [Color("#ffd166"), Color("#ff5a4f"), Color("#6fb6ff"), Color("#5ad18a"), Color("#ff8de1")]
	return func(f: int) -> void:
		if bf.has(f) or f == -12 or f == 10 or f == 30:
			var fp := c + Vector3(rng.randf_range(-11, 11), rng.randf_range(15, 24), rng.randf_range(4, 14))
			_firework(fp, cols[rng.randi() % cols.size()], bf.has(f))
		_fade_flashes()
		_line(f, n, c + Vector3(-2.0, 2.5, -14.0), c + Vector3(-1.0, 8.5, -12.0), c + Vector3(0, 6.0, 8.0), c + Vector3(0, 20.0, 14.0))


## 33. End card on the final hit: black, the logo, the line, the music credit.
func _t_endcard(s: Dictionary) -> Callable:
	hold_minutes = 21.7 * 60.0
	var n := int(s.frames)
	var pl := MapBuilder.PLAZA
	var c := Vector3(pl.x, MapBuilder.height(pl.x, pl.z), pl.z)
	_park(c)
	return func(f: int) -> void:
		shade.color = Color(0.0, 0.0, 0.0, 1.0 if f >= 0 else 0.0)
		_pop(logo, f, 0)
		_pop(tagline, f, 9)
		credit.modulate.a = clampf(float(f - 16) / 8.0, 0.0, 1.0)
		_line(f, n, c + Vector3(-6.0, 4.0, -36.0), c + Vector3(-5.0, 4.6, -33.0), c + Vector3(0, 9.0, 8.0), c + Vector3(0, 9.5, 8.0))