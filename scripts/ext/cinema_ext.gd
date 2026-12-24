class_name CinemaExt
extends RefCounted
## Feature seat "cinema": walk-in movie theater where the host plays the players own local video files for everyone.
## This file belongs to the cinema seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).
##
## "The Snow Globe Picture House" on Picture House Lane, just north of New Evergreen (off the road up from the
## Grand Bridge). Files: scripts/ext/cinema/ - cinema_sync.gd (name rules, movies folders, film clock maths),
## cinema_hall.gd (the building), cinema_screen.gd (video on the big screen), cinema_projector.gd +
## cinema_panel.gd (the host's projector), cinema_shots.gd (pictures + the host/friend test).
## Network: only the film's file NAME and the film clock travel; every PC plays its own copy of the file.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const LOT := Rect2(234, 216, 62, 50)


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return [] if MapPlan.rehoused("cinema") else [LOT]   # --- map seat --- the new map levels its pad itself


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
## None: Picture House Lane is the cinema's own paved drive (built in cinema_hall.gd), so the town's traffic
## does not drive into its dead end.
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var at := MapPlan.from_today("cinema", Vector3(252, 0, 240))   # --- map seat --- on its pad on the new map
	return [[CinemaHall.NAME, Vector2(at.x, at.z), "fun"]]


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	CinemaHall.make(root)


## Host only. A player asked for something: Game.request("cinema_<verb>", [args]) arrives here.
## Only the host runs the projector; every name is checked again here (plain .ogv name, inside the movies folder).
static func handle(peer: int, action: String, args: Array) -> bool:
	if not ["cinema_load", "cinema_play", "cinema_pause", "cinema_stop", "cinema_jump"].has(action):
		return false
	if peer != 1:
		return true
	match action:
		"cinema_load":
			if args.size() != 1 or typeof(args[0]) != TYPE_STRING:
				return true
			var n: String = args[0]
			if not CinemaSync.name_ok(n) or CinemaSync.resolve(n) == "":
				return true
			CinemaSync.film = n
			CinemaSync.length = 0.0
			CinemaSync.set_clock(0.0, true)
		"cinema_play":
			if CinemaSync.film == "":
				return true
			var p := CinemaSync.now_pos()
			if CinemaSync.length > 0.0 and p >= CinemaSync.length - 0.5:
				p = 0.0
			CinemaSync.set_clock(p, true)
		"cinema_pause":
			if CinemaSync.film == "":
				return true
			CinemaSync.set_clock(CinemaSync.now_pos(), false)
		"cinema_stop":
			CinemaSync.reset()
		"cinema_jump":
			var d := Game._float_arg(args, 0, -600.0, 600.0)
			if d < -600.0 or CinemaSync.film == "":
				return true
			CinemaSync.set_clock(CinemaSync.jumped(CinemaSync.now_pos(), d, CinemaSync.length), CinemaSync.playing)
	print("[cinema] host: %s %s -> film=%s second=%.2f playing=%s" % [action, str(args), CinemaSync.film, CinemaSync.pos, CinemaSync.playing])
	Game.ext_sync("cinema")
	return true


## Host: the film reached its end - rewind to the start and wait.
static func host_end() -> void:
	if CinemaSync.film == "" or not CinemaSync.playing:
		return
	CinemaSync.set_clock(0.0, false)
	print("[cinema] host: film ended, rewound")
	Game.ext_sync("cinema")


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	return {"f": CinemaSync.film, "p": CinemaSync.playing, "t": snappedf(CinemaSync.now_pos(), 0.01)}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	var fv: Variant = d.get("f", "")
	var n: String = fv if fv is String else ""
	if not CinemaSync.name_ok(n):
		n = ""
	var tv: Variant = d.get("t", 0.0)
	var t := float(tv) if (tv is float or tv is int) else 0.0
	if not is_finite(t):
		t = 0.0
	var pv: Variant = d.get("p", false)
	var run: bool = pv if pv is bool else false
	if Net.is_host():
		# the host only gets a state from its own save file: keep the film, paused, if it is still here
		if n != "" and CinemaSync.resolve(n) == "":
			n = ""
		run = false
	if n != CinemaSync.film:
		CinemaSync.length = 0.0
	CinemaSync.film = n
	CinemaSync.set_clock(t if n != "" else 0.0, run and n != "")


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = CinemaSync.selftest()
	# the state survives a round trip and refuses junk
	var keep := state()
	var keep_len := CinemaSync.length
	apply_state({"f": "../../evil.ogv", "p": true, "t": 5.0})
	if CinemaSync.film != "":
		fails.append("apply_state took a bad film name")
	apply_state({"f": 12, "p": "yes", "t": "x"})
	if CinemaSync.film != "" or CinemaSync.playing or CinemaSync.pos != 0.0:
		fails.append("apply_state took junk types")
	apply_state({"f": CinemaSync.BUILTIN, "p": false, "t": 3.5})
	var st := state()
	if st.get("f") != CinemaSync.BUILTIN or not is_equal_approx(float(st.get("t", 0.0)), 3.5) or st.get("p") != false:
		fails.append("state round trip lost the film or the second")
	# the host refuses requests from friends and bad names
	if not handle(5, "cinema_load", [CinemaSync.BUILTIN]) or CinemaSync.pos != 3.5:
		fails.append("a friend could run the projector")
	handle(1, "cinema_load", ["../project.godot"])
	if CinemaSync.film != CinemaSync.BUILTIN:
		fails.append("the host loaded a bad name")
	handle(1, "cinema_jump", [1e9])
	if not is_equal_approx(CinemaSync.pos, 3.5):
		fails.append("jump took an out-of-range number")
	if handle(1, "city_whatever", []):
		fails.append("cinema handled a request that is not its own")
	apply_state(keep)
	CinemaSync.length = keep_len
	return fails


## Screenshot helper: `--shot ext_cinema` (or ext_cinema_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_cinema..._name.png, then main.get_tree().quit().
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await CinemaShots.run(mode, main, player)
