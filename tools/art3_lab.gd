extends Node3D
## Art seat 3 lab: the batch-3 models (assets/models/full/art, items, hunt, farm) in the game's own light,
## Toon look and snow, without loading the world, so they can be judged as players will see them.
##   bash /e/rg-wt/gslot.sh art3 "$G" --path . res://tools/art3_lab.tscn < /dev/null
## Pictures: shots/full/art3_game_<view>.png. Prints "[art3lab] ..." lines (every model loaded, triangles).

const OUT := "res://shots/full/art3_game_%s.png"
const ART := "res://assets/models/full/art/%s.glb"
var _cam: Camera3D
var _env: Environment
var _sun: DirectionalLight3D
var _lights: Array[Node3D] = []
var _missing := 0


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	_stage()
	# 1 the start: the home yard as a new player finds it
	var y0 := Vector3(0, 0, 0)
	_put("cabin_broken", y0)
	_put("barn_stage0_rubble", y0 + Vector3(-24, 0, -6))
	_put("coop_broken", y0 + Vector3(15, 0, -4), 0.0)
	_put("well", y0 + Vector3(8, 0, 9))
	_put("saw_bench", y0 + Vector3(-9, 0, 9), 20.0)
	_put("log_pile_6", y0 + Vector3(-9, 0, 12.5), 20.0)
	_put("mailbox_fallen", y0 + Vector3(4, 0, 30))
	_put("gate_arch_leaning", y0 + Vector3(0, 0, 33))
	_put("bramble_bed", y0 + Vector3(24, 0, 14))
	_put("bramble_bed", y0 + Vector3(24, 0, 21))
	# 2 the same yard mended, one hundred metres to the east
	var y1 := Vector3(100, 0, 0)
	_put("cabin_mended", y1)
	_put("barn_stage3_roof", y1 + Vector3(-24, 0, -6))
	_put("coop_mended", y1 + Vector3(15, 0, -4))
	_put("well", y1 + Vector3(8, 0, 9))
	_put("saw_bench", y1 + Vector3(-9, 0, 9), 20.0)
	_put("plank_pile_40", y1 + Vector3(-9, 0, 12.5), 20.0)
	_put("mailbox_standing", y1 + Vector3(4, 0, 30))
	_put("gate_arch_straight", y1 + Vector3(0, 0, 33))
	_put("trailer_stock", y1 + Vector3(-12, 0, 20), 90.0)
	# 3 the cabin furnished (inside the mended cabin): spots from the manifest
	var c := y1
	_put("furn_wood_stove", c + Vector3(2.71, 0.46, 0.0), -90.0)
	_put("furn_single_bed", c + Vector3(-2.81, 0.46, -0.9))
	_put("furn_chest", c + Vector3(-2.81, 0.46, 0.5))
	_put("furn_pantry_shelf", c + Vector3(-1.2, 0.46, -2.35))
	_put("coffee_tin", c + Vector3(-1.62, 0.46 + 0.935, -2.36))
	_put("furn_table", c + Vector3(0.9, 0.46, -1.0))
	_put("furn_chair", c + Vector3(0.9, 0.46, -0.35), 180.0)
	_put("furn_chair", c + Vector3(1.95, 0.46, -1.0), -90.0)
	_put("furn_radio", c + Vector3(0.55, 0.46 + 0.76, -1.15))
	_put("furn_rug_braided", c + Vector3(0.2, 0.46, 0.9))
	_put("furn_floor_lamp", c + Vector3(-2.0, 0.46, 0.75))
	_put("furn_armchair", c + Vector3(1.25, 0.46, 1.25), 70.0)
	_put("toolbox_chest", c + Vector3(2.87, 0.46, 1.6), -90.0)
	_put("bedroll_open", c + Vector3(-0.6, 0.46, 1.7), 90.0)
	_light(c + Vector3(2.5, 0.85, 0.0), Color("#ffb066"), 2.2, 4.5)
	_light(c + Vector3(-2.0, 1.75, 0.75), Color("#ffd9a0"), 1.6, 4.0)
	_light(c + Vector3(0.6, 1.6, -1.0), Color("#ffe2b8"), 0.6, 5.0)
	# 4 a row of the items, piles and furniture on the snow (x 200..)
	var row := ["plank", "log", "stone", "feed_sack", "bucket", "bucket_water", "bucket_milk", "jerry_can", "egg_crate", "poultry_crate",
		"lantern", "crate", "firewood", "hay_bale", "metal"]
	var x := 200.0
	for k in row:
		_put_path("res://assets/models/full/items/%s.glb" % k, Vector3(x, 0, 0), 30.0)
		x += 1.1
	x = 200.0
	for k in ["plank_bundle", "plank_pile_10", "plank_pile_20", "plank_pile_30", "plank_pile_40", "log_pile_6", "log_pile_12", "stone_pair", "stone_pile_30", "feed_pile_10", "cooler_box", "bedroll", "coffee_tin"]:
		_put(k, Vector3(x, 0, -3.5), 30.0)
		x += 2.1
	x = 200.0
	for k in ["butcher_table", "butcher_post", "parcel", "parcel_crate"]:
		_put_path("res://assets/models/full/hunt/%s.glb" % k, Vector3(x, 0, -8.0), 0.0)
		x += 3.2
	x = 200.0
	for k in ["furn_sofa", "furn_armchair", "furn_cook_stove", "furn_rug_stripe", "furn_rug_patch", "furn_chair", "furn_table", "furn_chest", "furn_single_bed"]:
		_put(k, Vector3(x, 0, -13.0), 0.0)
		x += 2.8
	# 5 animal houses and trailers (x 300..)
	_put("hen_house_stage3", Vector3(300, 0, 0), 180.0)
	_put("pig_house_stage3", Vector3(312, 0, 0), 180.0)
	_put("stock_shed_stage3", Vector3(326, 0, 0), 180.0)
	_put("cow_shed_stage3", Vector3(344, 0, 0), 180.0)
	_put("trailer_flat_ramp_down", Vector3(305, 0, 14), 90.0)
	_put("trailer_stock_ramp_down", Vector3(320, 0, 14), 90.0)
	# 6 story props and the Star (x 400..)
	x = 400.0
	for k in ["story_tin_box", "story_photo", "story_brass_key", "story_ledger", "story_flight_chart"]:
		_put(k, Vector3(x, 0, 0), 20.0)
		x += 0.7
	_put("story_plane_part_crate", Vector3(400.5, 0, -2.0), 20.0)
	_put("story_bell", Vector3(402.2, 0, -2.0), 20.0)
	_put("story_clockwork", Vector3(403.8, 0, -2.0), 20.0)
	_put("story_lens_crate", Vector3(405.4, 0, -2.0), 20.0)
	_put("story_winter_star_frame", Vector3(399.5, 0, -6.0))
	_put("story_winter_star_lit", Vector3(404.5, 0, -6.0))
	print("[art3lab] models missing: %d" % _missing)
	var views := [
		["start_yard", Vector3(18, 16, 44), Vector3(-4, 1, 2), 55.0],
		["start_cabin", Vector3(6, 4.5, 15), Vector3(-0.5, 2.6, 0), 50.0],
		["start_barn", Vector3(-12, 6, 10), Vector3(-24, 1.2, -6), 50.0],
		["start_coop", Vector3(19, 4, 6), Vector3(15, 0.8, -4), 50.0],
		["start_gate", Vector3(4, 2.4, 44), Vector3(0, 2.6, 33), 50.0],
		["mended_yard", Vector3(118, 16, 44), Vector3(96, 1, 2), 55.0],
		["mended_cabin", Vector3(106, 4.5, 15), Vector3(99.5, 2.6, 0), 50.0],
		["mended_barn", Vector3(-12 + 100, 6, 10), Vector3(76, 2.5, -6), 50.0],
		["inside_1", Vector3(101.6, 2.0, 2.1), Vector3(99.2, 0.9, -1.4), 75.0],
		["inside_2", Vector3(98.0, 1.9, 1.9), Vector3(102.4, 0.9, -0.6), 75.0],
		["items", Vector3(208, 3.2, 6.5), Vector3(208, 0.3, -4.0), 55.0],
		["furniture", Vector3(211, 3.0, -6.5), Vector3(211, 0.5, -13.0), 55.0],
		["houses", Vector3(322, 18, 30), Vector3(322, 0.5, 2), 55.0],
		["story", Vector3(402.5, 2.6, 4.5), Vector3(402.5, 0.6, -2.5), 50.0],
		["star", Vector3(402, 3.0, 2.0), Vector3(402, 2.4, -6.0), 55.0],
	]
	await _shots(views)
	get_tree().quit()


func _put(name: String, pos: Vector3, yaw := 0.0) -> Node3D:
	return _put_path(ART % name, pos, yaw)


func _put_path(path: String, pos: Vector3, yaw := 0.0) -> Node3D:
	if not ResourceLoader.exists(path):
		print("[art3lab] MISSING ", path)
		_missing += 1
		return null
	var n: Node3D = load(path).instantiate()
	add_child(n)
	n.position = pos
	n.rotation_degrees.y = yaw
	var indoor := path.get_file().begins_with("furn_") or path.get_file().begins_with("story_")
	Toon.apply(n, 0.0 if indoor else 1.0)
	_indoor_pass(n)
	return n


## Materials named in_* (floors, inner boards) take no snow, as the manifest asks of the game.
func _indoor_pass(root: Node) -> void:
	for c in root.get_children():
		_indoor_pass(c)
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root
		if mi.mesh == null:
			return
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src and src.resource_name.to_lower().begins_with("in_") and src is BaseMaterial3D:
				mi.set_surface_override_material(s, Toon.mat((src as BaseMaterial3D).albedo_color, 0.0))


func _light(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos
	_lights.append(l)


func _stage() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#bfd3e6")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#cfd9e6")
	_env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42, -28, 0)
	_sun.light_color = Color("#fff1d6")
	_sun.light_energy = 1.15
	_sun.shadow_enabled = true
	add_child(_sun)
	Props.box(Vector3(700, 0.2, 200), Color("#eef2f5"), Vector3(200, -0.1, 0), self)
	_cam = Camera3D.new()
	_cam.fov = 50
	add_child(_cam)
	_cam.current = true
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = load("res://scenes/fx/post_fx.tscn").instantiate()
		_cam.add_child(pfx)
		if pfx.has_method("apply_preset"):
			pfx.apply_preset(Settings.graphics_preset)


func _shots(views: Array) -> void:
	for i in 20:
		await get_tree().process_frame
	for v: Array in views:
		var nm := String(v[0])
		_cam.fov = float(v[3])
		_cam.global_position = v[1]
		_cam.look_at(v[2])
		var night := nm == "star"
		_sun.light_energy = 0.15 if night else 1.15
		_env.ambient_light_energy = 0.25 if night else (0.45 if nm.begins_with("inside") else 0.7)
		_env.background_color = Color("#1c2433") if night else Color("#bfd3e6")
		for i in 8:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT % nm)
		print("[art3lab] saved ", nm)
