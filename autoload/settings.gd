extends Node
## Player settings, input map, graphics presets, local character appearance, command-line args.

const SETTINGS_PATH := "user://settings.json"

var player_name: String = ""
var graphics_preset: int = 1  # 0 Low, 1 Medium, 2 High
var mouse_sensitivity: float = 0.0025
var fov: float = 75.0
var master_volume: float = 0.8
var music_volume: float = 0.6
var fx_strength: float = 1.0
## Unpainted ragged paper edge around the picture (part of the painted look).
var fx_paper_edge: bool = true
var fullscreen: bool = false
var vsync: bool = true
var invert_y: bool = false            # mouse up looks down (and the other way round)
var map_chips: Array = ["all"]         # --- ui1 seat --- the map screen's chosen filter chips (this PC)
var minimap_north_up := false          # --- ui1 seat --- the minimap stays north up instead of turning
var window_size: Vector2i = Vector2i.ZERO   # windowed size the player picked (ZERO = the project default)
const WINDOW_SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
var appearance: Dictionary = {}
var tutorial_step: int = 0
# --- story seat --- one-time hints this player has already seen (never shown twice; "Show hints again" clears it)
var hints_seen: Array = []
var voice_mode: int = 1        # 0 off, 1 push-to-talk (hold C), 2 open mic
var voice_volume: float = 1.0
var radio_volume: float = 0.8
var sfx_volume: float = 0.9      # sound effects + UI + ambience (SFX bus)
var mic_gain: float = 2.0
var mic_threshold: float = 0.05
var cl_voice_test: bool = false
var cl_radio_test: bool = false
var cl_radio_dir: String = ""
var mic_device: String = "Default"

const TUTORIAL := [
	["till", "Walk to the brown field squares by the ranch house and press E to till the soil"],
	["plant", "Press E again to plant carrot seeds (Q picks a different seed)"],
	["water", "Press E once more to water the seeds"],
	["feed", "Fill an animal trough with feed (E at the troughs by the pens)"],
	["map", "Press M to open the map of the valley"],
	["drive", "Hop in a car (E) and drive to Old Town (east along the road)"],
	["snowball", "Throw a snowball: hold and release the left mouse button"],
	["sell", "Back at the ranch, sell produce at your Ranch Stand by the road"],
]

# command-line (after `--`)
var cl_host: bool = false
var cl_join: String = ""
var cl_bot: bool = false
var cl_quit_after: float = 0.0
var cl_window: Rect2i = Rect2i()
var cl_autostart: bool = false
var cl_sandbox: bool = false
var cl_shot: String = ""
var cl_drive_test: String = ""
var cl_new: bool = false
var cl_steam_host: bool = false
var cl_flow: bool = false
var cl_menu_msg: String = ""
var cl_port: int = 0
var cl_nosave: bool = false
## --- yard --- `--yard`: a small test world (the ranch on a patch of snow, no towns, traffic, people or places)
## that is ready in seconds; `--yard-land` adds the wild-land forest round the ranch. For feature tests only.
var cl_yard: bool = false
var cl_yard_land: bool = false

const SKIN_TONES: Array[String] = ["#ffe0c4", "#f6c9a2", "#e3a979", "#c68456", "#9a6239", "#6e4426"]
const HAIR_COLORS: Array[String] = ["#2b2016", "#5a3a22", "#a0632f", "#d9a54a", "#f1d98a", "#c94a2a", "#9b9b9b", "#f4f4f4", "#3b5bd6", "#e35d9a"]
const CLOTH_COLORS: Array[String] = ["#3d6fb6", "#c0392b", "#2e8b57", "#f1c40f", "#8e44ad", "#e67e22", "#ecf0f1", "#34495e", "#e84393", "#16a085", "#7f8c8d", "#6d4c41"]
const HAIR_STYLES: Array[String] = ["spiky", "short", "long", "ponytail", "bun", "curly", "mohawk", "none"]
const HATS: Array[String] = ["cap", "cowboy", "beanie", "santa", "elf", "antlers", "none"]
const FACIAL: Array[String] = ["none", "mustache_classic", "mustache_handlebar", "beard_full"]
const EYE_STYLES: Array[String] = ["googly", "normal", "sleepy", "wonky"]
const DERPS: Array[String] = ["none", "buck_teeth", "tongue", "both"]
const NOSES: Array[String] = ["button", "big", "long"]
const TOPS: Array[String] = ["tee_overalls", "sweater", "tank_jeans"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in ["Music", "SFX", "Voice", "UI", "Ambience"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	_register_inputs()
	_parse_cmdline()
	load_settings()
	if appearance.is_empty():
		appearance = random_appearance()
	if OutfitsExt.ON:
		appearance = OutfitsExt.cli_outfit(appearance)
	if player_name == "":
		player_name = "Rancher%d" % (randi() % 900 + 100)
	_apply_window()
	apply_graphics()


func _parse_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a: String = args[i]
		match a:
			"--host":
				cl_host = true
			"--join":
				if i + 1 < args.size():
					cl_join = args[i + 1]
					i += 1
			"--name":
				if i + 1 < args.size():
					player_name = args[i + 1].substr(0, 20)
					i += 1
			"--bot":
				cl_bot = true
			"--sandbox":
				cl_sandbox = true
			"--new":
				cl_new = true
				cl_nosave = true
			"--nosave":
				cl_nosave = true
			"--yard":   # --- yard ---
				cl_yard = true
			"--yard-land":   # --- yard ---
				cl_yard = true
				cl_yard_land = true
			"--steam-host":
				cl_steam_host = true
			"--flow-test":
				cl_flow = true
			"--voice-test":
				cl_voice_test = true
			"--radio-test":
				cl_radio_test = true
			"--radio-dir":
				if i + 1 < args.size():
					cl_radio_dir = args[i + 1]
			"--port":
				if i + 1 < args.size():
					cl_port = clampi(int(args[i + 1]), 1024, 65535)
					i += 1
			"--quit-after-sec":
				if i + 1 < args.size():
					cl_quit_after = float(args[i + 1])
					i += 1
			"--window":
				if i + 1 < args.size():
					var p := args[i + 1].split(",")
					if p.size() == 4:
						cl_window = Rect2i(int(p[0]), int(p[1]), int(p[2]), int(p[3]))
					i += 1
			"--low":
				graphics_preset = 0
			"--high":
				graphics_preset = 2
			"--drive-test":
				if i + 1 < args.size():
					cl_drive_test = args[i + 1]
					cl_bot = true
					i += 1
			"--shot":
				if i + 1 < args.size():
					cl_shot = args[i + 1]
					i += 1
			"--menu-msg":   # a message for the main menu after the game restarted itself (main.gd end_session)
				if i + 1 < args.size():
					cl_menu_msg = String(args[i + 1]).substr(0, 300)
					i += 1
		i += 1
	cl_autostart = cl_host or cl_join != ""


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if cl_window.size.x > 0:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(cl_window.size)
		DisplayServer.window_set_position(cl_window.position)
	elif fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif window_size.x > 0:
		_set_window_size(window_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


func set_vsync(on: bool) -> void:
	vsync = on
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)


## Windowed only: step to the next size that fits on this screen, centred.
func next_window_size() -> void:
	if DisplayServer.get_name() == "headless" or fullscreen:
		return
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	var cur := DisplayServer.window_get_size()
	var fits: Array[Vector2i] = []
	for ws: Vector2i in WINDOW_SIZES:
		if ws.x <= screen.x and ws.y <= screen.y:
			fits.append(ws)
	if fits.is_empty():
		return
	var pick: Vector2i = fits[0]
	for i in fits.size():
		if fits[i].x > cur.x:
			pick = fits[i]
			break
	window_size = pick
	_set_window_size(pick)


func _set_window_size(ws: Vector2i) -> void:
	var scr := DisplayServer.window_get_current_screen()
	var r := DisplayServer.screen_get_usable_rect(scr)
	ws = Vector2i(mini(ws.x, r.size.x), mini(ws.y, r.size.y))
	DisplayServer.window_set_size(ws)
	DisplayServer.window_set_position(r.position + (r.size - ws) / 2)


func _add_key(action: String, keys: Array, mouse_buttons: Array = [], joy_buttons: Array = [], joy_axes: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for mb in mouse_buttons:
		var ev2 := InputEventMouseButton.new()
		ev2.button_index = mb
		InputMap.action_add_event(action, ev2)
	for jb in joy_buttons:
		var ev3 := InputEventJoypadButton.new()
		ev3.button_index = jb
		InputMap.action_add_event(action, ev3)
	for ja in joy_axes:
		var ev4 := InputEventJoypadMotion.new()
		ev4.axis = ja[0]
		ev4.axis_value = ja[1]
		InputMap.action_add_event(action, ev4)


func _register_inputs() -> void:
	_add_key("move_forward", [KEY_W, KEY_UP], [], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add_key("move_back", [KEY_S, KEY_DOWN], [], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add_key("move_left", [KEY_A, KEY_LEFT], [], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_add_key("move_right", [KEY_D, KEY_RIGHT], [], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_add_key("look_left", [], [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_add_key("look_right", [], [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_add_key("look_up", [], [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_add_key("look_down", [], [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_add_key("jump", [KEY_SPACE], [], [JOY_BUTTON_A])
	_add_key("sprint", [KEY_SHIFT], [], [JOY_BUTTON_LEFT_STICK])
	_add_key("interact", [KEY_E], [], [JOY_BUTTON_X])
	_add_key("camera_toggle", [KEY_V], [], [JOY_BUTTON_RIGHT_STICK])
	_add_key("throw", [], [MOUSE_BUTTON_LEFT], [JOY_BUTTON_RIGHT_SHOULDER])
	# --- ui2 seat --- Q / D-pad right: tap = the last thing you held, hold = the radial wheel (seeds are a slice)
	_add_key("cycle_seed", [], [], [])
	_add_key("wheel", [KEY_Q], [], [JOY_BUTTON_DPAD_RIGHT])
	# --- end ui2 seat ---
	_add_key("flop", [KEY_F], [], [JOY_BUTTON_DPAD_DOWN])
	_add_key("emote_wave", [KEY_G], [], [JOY_BUTTON_DPAD_UP])
	_add_key("emote_dance", [KEY_B], [], [JOY_BUTTON_DPAD_LEFT])
	_add_key("emote_cheer", [KEY_K], [], [])   # --- story seat --- cheer moved from H to K: H asks "What now?"
	_add_key("story_now", [KEY_H], [], [])
	_add_key("shove", [], [MOUSE_BUTTON_RIGHT], [JOY_BUTTON_LEFT_SHOULDER])
	_add_key("drop_item", [KEY_X], [], [JOY_BUTTON_Y])
	_add_key("backpack", [KEY_Z], [], [JOY_BUTTON_LEFT_SHOULDER])  # X is already "use"
	_add_key("build_mode", [KEY_T], [], [])
	_add_key("item_turn", [KEY_R], [], [])   # --- items seat --- turns the ghost of a thing you are placing (right mouse held)
	_add_key("map", [KEY_M], [], [JOY_BUTTON_BACK])
	_add_key("chat", [KEY_ENTER, KEY_KP_ENTER], [], [])
	_add_key("voice_ptt", [KEY_C], [], [])
	_add_key("radio", [KEY_N], [], [])
	# vehicles
	_add_key("accelerate", [KEY_W, KEY_UP], [], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_add_key("brake", [KEY_S, KEY_DOWN], [], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_add_key("steer_left", [KEY_A, KEY_LEFT], [], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_add_key("steer_right", [KEY_D, KEY_RIGHT], [], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_add_key("handbrake", [KEY_SPACE], [], [JOY_BUTTON_A])
	_add_key("horn", [KEY_H], [], [JOY_BUTTON_LEFT_SHOULDER])
	_add_key("flip_car", [KEY_R], [], [JOY_BUTTON_Y])
	_add_key("headlights", [KEY_L], [], [])
	# --- planes seat --- flying: nose up / nose down (throttle and turning use the driving keys)
	_add_key("plane_up", [KEY_SPACE], [], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add_key("plane_down", [KEY_SHIFT], [], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add_key("change_seat", [KEY_P], [], [])   # --- planes seat --- move to the next free seat of the vehicle you sit in (Q is the wheel now)
	# ui
	_add_key("pause", [KEY_ESCAPE], [], [JOY_BUTTON_START])
	_add_key("toggle_help", [KEY_F1], [], [])
	_add_key("admin_panel", [KEY_F10, KEY_QUOTELEFT], [], [])   # --- admin seat --- the owner's panel (only on the admin host's PC); F10 or ` (left of 1: works on keyboards whose F-keys need Fn)
	_add_key("player_list", [KEY_TAB], [], [])


func random_appearance() -> Dictionary:
	return {
		"body": randi() % (4 if CharacterRig.has_v3() else 2),
		"frame": "m" if randf() < 0.55 else "f",
		"char": HumanBody.PEOPLE[randi() % HumanBody.PEOPLE.size()] if randf() < 0.8 else HumanBody.ANIMALS[randi() % HumanBody.ANIMALS.size()],
		"skin": SKIN_TONES[randi() % SKIN_TONES.size()],
		"hair": HAIR_STYLES[randi() % 7],
		"hair_color": HAIR_COLORS[randi() % HAIR_COLORS.size()],
		"eye_color": ["#2b3a8c", "#3b2a1a", "#2e7d32", "#1d1d1d"][randi() % 4],
		"top": "tee_overalls",
		"shirt": CLOTH_COLORS[randi() % CLOTH_COLORS.size()],
		"pants": ["#3d6fb6", "#34495e", "#6d4c41", "#2e8b57"][randi() % 4],
		"shoes": CLOTH_COLORS[randi() % CLOTH_COLORS.size()],
		"hat": ["cap", "cap", "beanie", "santa", "cowboy", "elf", "antlers"][randi() % 7],
		"hat_color": CLOTH_COLORS[randi() % CLOTH_COLORS.size()],
		"facial": FACIAL[randi() % FACIAL.size()] if randf() < 0.4 else "none",
		"glasses": randf() < 0.2,
		"scarf": randf() < 0.3,
		"eyes": "normal",
		"derp": "none",
		"nose": "button",
	}


## Validate an appearance dictionary coming from the network or disk.
static func sanitize_appearance(a: Variant) -> Dictionary:
	var out := {
		"body": 0, "frame": "m", "char": "farmer", "skin": SKIN_TONES[1], "hair": "spiky", "hair_color": HAIR_COLORS[1],
		"eye_color": "#2b3a8c", "top": "tee_overalls", "shirt": "#c0392b", "pants": "#3d6fb6",
		"shoes": "#ecf0f1", "hat": "cap", "hat_color": "#c0392b", "facial": "none",
		"glasses": false, "scarf": false, "eyes": "normal", "derp": "none", "nose": "button",
	}
	if typeof(a) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = a
	if d.get("body") is int:
		out.body = clampi(d.body, 0, 3 if CharacterRig.has_v3() else 1)
	for key in ["skin", "hair_color", "eye_color", "shirt", "pants", "shoes", "hat_color"]:
		var v: Variant = d.get(key)
		if v is String and (v as String).length() <= 9 and Color.html_is_valid(v):
			out[key] = v
	if d.get("frame") is String and d.frame in ["m", "f"]:
		out.frame = d.frame
	if d.get("char") is String and HumanBody.MODELS.has(d.char):
		out.char = d.char
	if d.get("hair") is String and HAIR_STYLES.has(d.hair):
		out.hair = d.hair
	if d.get("hat") is String and HATS.has(d.hat):
		out.hat = d.hat
	if d.get("facial") is String and FACIAL.has(d.facial):
		out.facial = d.facial
	if d.get("top") is String and TOPS.has(d.top) and (d.top != "tank_jeans" or CharacterRig.has_v3()):
		out.top = d.top
	if d.get("glasses") is bool:
		out.glasses = d.glasses
	if d.get("scarf") is bool:
		out.scarf = d.scarf
	if OutfitsExt.ON:
		OutfitsExt.sanitize_into(d, out)
	return out


func tutorial_event(id: String) -> void:
	if StoryExt.ON:   # --- story seat --- retired: chapters 0 to 2 of the story teach the start
		return
	if tutorial_step >= TUTORIAL.size() or cl_bot:
		return
	var idx := -1
	for i in TUTORIAL.size():
		if TUTORIAL[i][0] == id:
			idx = i
	# the first three farm steps can happen in any order (fields may already be tilled)
	if idx < tutorial_step or idx > tutorial_step + 2:
		return
	tutorial_step = idx + 1
	save_settings()
	var ev := get_node_or_null("/root/Events")
	if ev:
		if tutorial_step >= TUTORIAL.size():
			ev.toast.emit("Getting started complete! Now try the Holiday jobs (top right) with your friends.")
		else:
			ev.toast.emit("Nice! Next: " + str(TUTORIAL[tutorial_step][1]))


# --- story seat --- hints are per player and local: shown once, kept in the settings file
func hint_seen(id: String) -> bool:
	return hints_seen.has(id)


func mark_hint(id: String) -> void:
	if not hints_seen.has(id):
		hints_seen.append(id)
		save_settings()


func reset_hints() -> void:
	hints_seen = []
	save_settings()


func skip_tutorial() -> void:
	tutorial_step = TUTORIAL.size()
	save_settings()


func tutorial_text() -> String:
	if StoryExt.ON or tutorial_step >= TUTORIAL.size():   # --- story seat ---
		return ""
	return "Getting started (%d/%d): %s" % [tutorial_step + 1, TUTORIAL.size(), TUTORIAL[tutorial_step][1]]


func save_settings() -> void:
	if cl_nosave or cl_bot or cl_flow or cl_shot != "" or cl_drive_test != "":
		return  # test instances never touch the player's real settings
	var d := {
		"version": 1, "player_name": player_name, "graphics_preset": graphics_preset, "tutorial_step": tutorial_step,
		"voice_mode": voice_mode, "voice_volume": voice_volume, "radio_volume": radio_volume, "mic_gain": mic_gain, "mic_threshold": mic_threshold, "mic_device": mic_device,
		"mouse_sensitivity": mouse_sensitivity, "fov": fov, "master_volume": master_volume,
		"music_volume": music_volume, "fx_strength": fx_strength, "fx_paper_edge": fx_paper_edge, "fullscreen": fullscreen,
		"vsync": vsync, "invert_y": invert_y, "window_w": window_size.x, "window_h": window_size.y,
		"appearance": appearance,
		"sfx_volume": sfx_volume,
		"hints_seen": hints_seen,   # --- story seat ---
		"map_chips": map_chips, "minimap_north_up": minimap_north_up,   # --- ui1 seat ---
	}
	var tmp := SETTINGS_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, SETTINGS_PATH)


func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var txt := FileAccess.get_file_as_string(SETTINGS_PATH)
	var d: Variant = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return
	if d.get("player_name") is String and player_name == "":
		player_name = (d.player_name as String).substr(0, 20)
	if d.has("graphics_preset") and graphics_preset == 1:
		graphics_preset = clampi(int(d.graphics_preset), 0, 2)
	mouse_sensitivity = clampf(float(d.get("mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.01)
	fov = clampf(float(d.get("fov", fov)), 55.0, 100.0)
	master_volume = clampf(float(d.get("master_volume", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(d.get("music_volume", music_volume)), 0.0, 1.0)
	fx_strength = clampf(float(d.get("fx_strength", fx_strength)), 0.0, 1.5)
	fx_paper_edge = bool(d.get("fx_paper_edge", fx_paper_edge))
	fullscreen = bool(d.get("fullscreen", false))
	vsync = bool(d.get("vsync", true))
	invert_y = bool(d.get("invert_y", false))
	if d.get("map_chips") is Array:   # --- ui1 seat ---
		var mc: Array = []
		for c: Variant in d.map_chips:
			if c is String and String(c) in ["all", "ranch", "shops", "food", "work", "fun", "wild", "story", "friends", "pins"] and not mc.has(c):
				mc.append(String(c))
		map_chips = mc if not mc.is_empty() else ["all"]
	minimap_north_up = bool(d.get("minimap_north_up", false))
	var ww := clampi(int(d.get("window_w", 0)), 0, 7680)
	var wh := clampi(int(d.get("window_h", 0)), 0, 4320)
	window_size = Vector2i(ww, wh) if ww >= 640 and wh >= 360 else Vector2i.ZERO
	tutorial_step = clampi(int(d.get("tutorial_step", 0)), 0, 99)
	# --- story seat ---
	hints_seen = []
	var hs: Variant = d.get("hints_seen", [])
	if hs is Array:
		for h: Variant in hs:
			if h is String and (h as String).length() <= 24 and hints_seen.size() < 64:
				hints_seen.append(h)
	voice_mode = clampi(int(d.get("voice_mode", voice_mode)), 0, 2)
	voice_volume = clampf(float(d.get("voice_volume", voice_volume)), 0.0, 2.0)
	radio_volume = clampf(float(d.get("radio_volume", radio_volume)), 0.0, 1.5)
	sfx_volume = clampf(float(d.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	mic_gain = clampf(float(d.get("mic_gain", mic_gain)), 0.5, 6.0)
	mic_threshold = clampf(float(d.get("mic_threshold", mic_threshold)), 0.005, 0.2)
	mic_device = str(d.get("mic_device", "Default")).substr(0, 120)
	if AudioServer.get_input_device_list().has(mic_device):
		AudioServer.input_device = mic_device
	if d.has("appearance") and not cl_bot:
		appearance = sanitize_appearance(d.appearance)


## How far props, trees and houses are drawn (Low = laptops). Applied when the world is built.
func view_scale() -> float:
	return [0.6, 1.0, 1.2][clampi(graphics_preset, 0, 2)]


func apply_graphics() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	match graphics_preset:
		0:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.scaling_3d_scale = 0.85
		1:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			vp.scaling_3d_scale = 1.0
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			vp.scaling_3d_scale = 1.0
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
	var mb := AudioServer.get_bus_index("Music")
	if mb >= 0:
		AudioServer.set_bus_volume_db(mb, linear_to_db(maxf(music_volume * 0.55, 0.0001)))
	var rb := AudioServer.get_bus_index("Radio")
	if rb >= 0:
		AudioServer.set_bus_volume_db(rb, linear_to_db(maxf(radio_volume * 0.6, 0.0001)))
	var vb := AudioServer.get_bus_index("Voice")
	if vb >= 0:
		AudioServer.set_bus_volume_db(vb, linear_to_db(maxf(voice_volume, 0.0001)) + 4.0)
	apply_sfx_volume()
	settings_changed_emit()


func apply_sfx_volume() -> void:
	var sb := AudioServer.get_bus_index("SFX")
	if sb >= 0:
		AudioServer.set_bus_volume_db(sb, linear_to_db(maxf(sfx_volume, 0.0001)))


func settings_changed_emit() -> void:
	if Engine.has_singleton("Events") or get_node_or_null("/root/Events"):
		get_node("/root/Events").settings_changed.emit()


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
