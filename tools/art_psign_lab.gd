extends Node3D
## Place-sign lab (art seat): every sign kind of scripts/fronts/place_signs.gd in a row on a plain snowy street, by
## day and by night, in seconds and without the new map.
##   bash /e/rg-wt/gslot.sh art "$G" --path . res://tools/art_psign_lab.tscn < /dev/null
## Pictures: shots/full/art_psign_lab_<day|night>_<n>.png

const PS := preload("res://scripts/fronts/place_signs.gd")
const SHOW := ["casino", "hotel", "market", "dealer", "gas", "cityhall", "general", "livestock", "xmasmarket", "funfair",
	"station", "meadows_trailhead", "ranch", "castle_turnoff"]
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	_stage()
	var st := Props.vc_begin()
	var gl := Props.vc_begin()
	var x := 0.0
	var xs: Array = []
	for id: String in SHOW:
		var d: Dictionary
		if id == "ranch":
			d = PS.RANCH
		elif id.ends_with("_turnoff"):
			d = {"kind": "carved", "text": "Snowcrown Castle", "sub": "2.3 km", "font": "hand", "arrow": 1, "roofless": true}
		else:
			d = PS.DESIGNS[id]
		var lot := {"bld": {"w": 11.0, "d": 14.0}}
		var xf := Transform3D(Basis.IDENTITY, Vector3(x, 0, 0))
		if String(d.get("kind", "")) == "fascia":
			Props.box(Vector3(11.0, 7.0, 14.0), Color("#c9a487"), Vector3(x, 3.5, -7.0), self)
		PS._sign(st, gl, xf, d, id.hash() & 0xffff, lot)
		xs.append(x)
		x += 16.0
	Props.vc_commit(st, self, 0.8, 0.0, true)
	PS._commit_glow(gl, self)
	await _shots(xs, "day")
	_night()
	await _shots(xs, "night")
	get_tree().quit()


func _stage() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#bfd3e6")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#cfd9e6")
	_env.ambient_light_energy = 0.7
	_env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42, -28, 0)
	_sun.light_color = Color("#fff1d6")
	_sun.light_energy = 1.15
	_sun.shadow_enabled = true
	add_child(_sun)
	Props.box(Vector3(500, 0.2, 80), Color("#eef2f5"), Vector3(100, -0.1, -20), self)
	Props.box(Vector3(500, 0.1, 9.0), Color("#4c4f55"), Vector3(100, -0.04, 9.0), self, 0.0)
	_cam = Camera3D.new()
	_cam.fov = 50
	add_child(_cam)
	_cam.current = true
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = load("res://scenes/fx/post_fx.tscn").instantiate()
		_cam.add_child(pfx)


func _night() -> void:
	RenderingServer.global_shader_parameter_set("g_night", 1.0)
	_env.background_color = Color("#1c2440")
	_env.ambient_light_color = Color("#4a5a86")
	_env.ambient_light_energy = 0.35
	_sun.light_energy = 0.12


func _shots(xs: Array, tag: String) -> void:
	for i in 10:
		await get_tree().process_frame
	var k := 0
	for i in range(0, xs.size(), 2):
		var a := float(xs[i])
		var b := float(xs[mini(i + 1, xs.size() - 1)])
		var cx := (a + b) * 0.5
		_cam.global_position = Vector3(cx, 2.0, 22.0)
		_cam.look_at(Vector3(cx, 3.2, 0.0))
		for f in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://shots/full/art_psign_lab_%s_%d.png" % [tag, k])
		k += 1
	print("[psignlab] %s: %d pictures" % [tag, k])
