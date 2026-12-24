extends Node3D
## Picture checks for the outfits (no game world): run
##   godot --path . res://scripts/ext/outfits/outfit_shots.tscn --resolution 1600x900 -- --outfit-shot <mode>
## modes: lineup (all outfits), grid (every outfit on every person, one picture per outfit),
##        three (3 bodies in one outfit, front + side), hold (mittens / gloves with things in the hand).
## Pictures land in shots/outfits_<name>.png.

var cam: Camera3D
var rigs: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--outfit-shot")
	var mode := args[i + 1] if i >= 0 and i + 1 < args.size() else "lineup"
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#e6d8bd")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#f3e6d0")
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.75, 0.45, 0)
	light.light_color = Color("#fff1dc")
	light.shadow_enabled = true
	add_child(light)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	ground.material_override = Toon.mat(Color("#f4f6fa"), 1.0)
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 30
	add_child(cam)
	cam.current = true
	await get_tree().process_frame
	match mode:
		"lineup":
			await _lineup()
		"grid":
			await _grid()
		"three":
			await _three()
		"hold":
			await _hold()
		"donors":
			await _donors()
		"selftest":
			var f := OutfitsExt.selftest()
			print("[outfits] selftest ", "PASS" if f.is_empty() else "FAIL " + str(f))
	get_tree().quit()


func _clear() -> void:
	for r in rigs:
		(r as Node).queue_free()
	rigs.clear()
	for c in get_children():
		if c is Label3D:
			c.queue_free()


func _rig(app: Dictionary, pos: Vector3, yaw: float = 0.0) -> CharacterRig:
	var r := CharacterRig.new()
	add_child(r)
	r.position = pos
	r.rotation.y = yaw
	r.build(app)
	rigs.append(r)
	return r


func _label(text: String, pos: Vector3, size: int = 48) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.modulate = Color("#2b3a8c")
	l.outline_size = 0
	l.position = pos
	add_child(l)


func _app(char_id: String, outfit: String) -> Dictionary:
	var a := Settings.sanitize_appearance({"char": char_id, "skin": Settings.SKIN_TONES[(char_id.length() * 3) % 6]})
	return OutfitsExt.wear_preset(a, outfit) if outfit != "" else OutfitsExt.reset(a)


func _save(n: String) -> void:
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	get_viewport().get_texture().get_image().save_png("res://shots/outfits_%s.png" % n)
	print("[outfits] saved ", n)


## All twelve outfits: two pictures of six, each outfit on a different person, plus all on one person.
func _lineup() -> void:
	var people: Array = ["casual", "hoodie", "suit", "punk", "beach", "worker", "casual", "hoodie", "suit", "punk", "beach", "casual"]
	for half in 2:
		_clear()
		await get_tree().process_frame
		for col in 6:
			var k := half * 6 + col
			var id: String = OutfitsExt.PRESET_ORDER[k]
			var pos := Vector3((col - 2.5) * 1.15, 0, 0)
			_rig(_app(people[k], id), pos, 0.25 if col % 2 == 0 else -0.25)
			_label(String(OutfitsExt.PRESETS[id].name).replace("Ugly Christmas sweater", "Christmas sweater"), pos + Vector3(0, 2.12 + (col % 2) * 0.14, 0), 28)
		cam.fov = 30
		cam.position = Vector3(0, 1.45, 8.6)
		cam.look_at(Vector3(0, 1.0, 0))
		await _save("lineup_%d" % (half + 1))
	_clear()
	await get_tree().process_frame
	for k in 12:
		var id: String = OutfitsExt.PRESET_ORDER[k]
		var pos := Vector3((k - 5.5) * 1.0, 0, 0)
		_rig(_app("casual", id), pos)
		_label(String(OutfitsExt.PRESETS[id].name).replace("Ugly Christmas sweater", "Xmas sweater"), pos + Vector3(0, 2.1 + (k % 2) * 0.18, 0), 26)
	cam.fov = 30
	cam.position = Vector3(0, 1.5, 14.0)
	cam.look_at(Vector3(0, 1.05, 0))
	await _save("lineup_all_one_person")


## Every outfit on every person: one picture per outfit, front then back row turned round.
func _grid() -> void:
	var only := ""
	var args := OS.get_cmdline_user_args()
	var i := args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = args[i + 1]
	for id in OutfitsExt.PRESET_ORDER:
		if only != "" and id != only:
			continue
		_clear()
		await get_tree().process_frame
		var n := HumanBody.PEOPLE.size()
		for k in n:
			var who: String = HumanBody.PEOPLE[k]
			var pos := Vector3((k - (n - 1) * 0.5) * 0.95, 0, 0)
			_rig(_app(who, id), pos, 0.0 if k % 2 == 0 else 0.6)
			_label(HumanBody.model_name(who), pos + Vector3(0, 2.1, 0), 26)
		_label(String(OutfitsExt.PRESETS[id].name), Vector3(0, 2.5, 0), 64)
		cam.fov = 40
		cam.position = Vector3(0, 1.6, 13.0)
		cam.look_at(Vector3(0, 0.95, 0))
		await _save("grid_" + id)


## Three different people in the same outfit, front and side.
func _three() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--only") + 1] if args.find("--only") >= 0 and args.find("--only") + 1 < args.size() else ""
	for id in ["winter_parka", "xmas_sweater", "racer", "chef", "skater"]:
		if only != "" and id != only:
			continue
		_clear()
		await get_tree().process_frame
		var who: Array = ["hoodie", "suit", "beach"]
		for k in 3:
			_rig(_app(who[k], id), Vector3((k - 1) * 1.1, 0, 0))
			_rig(_app(who[k], id), Vector3((k - 1) * 1.1 + 4.2, 0, 0), PI * 0.5)
		_label(String(OutfitsExt.PRESETS[id].name) + "  (front / side)", Vector3(2.1, 2.2, 0), 56)
		cam.position = Vector3(2.1, 1.4, 9.0)
		cam.look_at(Vector3(2.1, 0.95, 0))
		await _save("three_" + id)


## Mittens and gloves with things in the hand (the same seating code as the game): a tool, a
## snowball and a mug, on a slim top and on the wide padded parka.
func _hold() -> void:
	var sets := [["slim", "casual", "xmas_sweater"], ["wide", "hoodie", "winter_parka"]]
	for st in sets:
		_clear()
		await get_tree().process_frame
		var items := ["hoe", "snowball", "cocoa_mug"]
		for k in 3:
			var app := _app(String(st[1]), String(st[2]))
			app.o_mitts = true
			app.o_x_c = "#2e6b4f" if k != 1 else "#4a4f5a"
			var pos := Vector3((k - 1) * 0.95, 0, 0)
			var r := _rig(app, pos, -0.6)
			var it: String = items[k]
			var node: Node3D
			if it == "snowball":
				node = MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.07
				sm.height = 0.14
				(node as MeshInstance3D).mesh = sm
				(node as MeshInstance3D).material_override = Toon.char_mat(Color("#f4f6fa"))
			else:
				node = Props.load_model("res://assets/models/items/%s.glb" % it, 1.0, 0.0)
			if node and r.wrists.size() >= 2:
				Player.seat_in_hand(r, node, it)
			_label(it.replace("_", " "), pos + Vector3(0, 2.05, 0), 26)
		_label("%s body, mittens on" % st[0], Vector3(0, 2.35, 0), 34)
		cam.fov = 30
		cam.position = Vector3(1.2, 1.25, 5.6)
		cam.look_at(Vector3(0.1, 0.95, 0))
		await _save("hold_v3_" + String(st[0]))


## Every person in their own clothes (to see which cloth is which).
func _donors() -> void:
	var n := HumanBody.PEOPLE.size()
	for k in n:
		var who: String = HumanBody.PEOPLE[k]
		var pos := Vector3((k - (n - 1) * 0.5) * 0.95, 0, 0)
		_rig(_app(who, ""), pos)
		_label(who, pos + Vector3(0, 2.05, 0), 30)
	cam.fov = 40
	cam.position = Vector3(0, 1.3, 12.5)
	cam.look_at(Vector3(0, 0.95, 0))
	await _save("donors")
