class_name RacingExt
extends RefCounted
## Feature seat "racing": race events against friends: drag strip, drift, rally, circuit.
## This file belongs to the racing seat. The real work is in scripts/ext/racing/:
##   race_rules.gd  the rules as plain functions (winner, prizes, which times the host believes)
##   race_net.gd    the race itself: one node "RaceNet" under the World node, host decides, own small HUD
##   drag_strip.gd  Snowblast Dragway (the place: strip, start lights, records board)
##   race_test.gd   test drivers and pictures (`--shot ext_racing...`)
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const RaceTest := preload("res://scripts/ext/racing/race_test.gd")

## Records board of the drag strip: rows [name, milliseconds, top km/h], best first. Saved and sent to joiners.
static var drag_board: Array = []


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return DragStrip.flat_rects()


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
static func roads() -> Array:
	return DragStrip.roads()


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var at := MapPlan.from_today("dragstrip", Vector3(DragStrip.STRIP_X - 3.0, 0.0, DragStrip.START_Z))   # --- rh2 seat ---
	return [[DragStrip.NAME, Vector2(at.x, at.z), "fun"]]


## Metres added to the ground height at (x, z). Called very often - keep it cheap.
static func height_offset(x: float, z: float) -> float:
	if x < 362.0:
		return 0.0
	return DragStrip.height_offset(x, z)


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if not MapPlan.rehoused("dragstrip"):   # --- rh2 seat --- on the new map rh2_places.gd builds it in its frame
		DragStrip.build(root)
	var race := RaceNet.new()
	race.name = "RaceNet"
	root.add_child(race)
	var y := MapBuilder.height(DragStrip.BOARD.x, DragStrip.BOARD.z) if not MapPlan.rehoused("dragstrip") else 0.0
	var prompt := func(_p: Node) -> String:
		if RaceNet.inst and RaceNet.inst.phase != RaceNet.IDLE:
			return "A race is on - park in a start box to join the next one"
		var best := "no times yet" if drag_board.is_empty() else "best %s by %s" % [RaceRules.time_text(int(drag_board[0][1])), String(drag_board[0][0])]
		return "E: Open a drag race (%s)" % best
	var use := func(_p: Node) -> void:
		Game.request("racing_start", [0])
	Interactable.make(root, MapPlan.from_today("dragstrip", Vector3(DragStrip.BOARD.x + 1.2, y + 1.0, DragStrip.BOARD.z)), 3.2, prompt, use, "DragStartBoard")   # --- rh2 seat ---


## Host only. A player asked for something: Game.request("racing_<verb>", [args]) arrives here.
static func handle(peer: int, action: String, args: Array) -> bool:
	if action != "racing_start":
		return false
	if Game._int_arg(args, 0, 0, 0) != 0:
		return true   # only venue 0 (the drag strip) exists
	var who := Game._player_node(peer)
	var wq := DragStrip.tt(who.global_position) if who != null else Vector3.ZERO   # --- rh2 seat --- the strip's own numbers
	if who == null or Vector2(wq.x - DragStrip.BOARD.x, wq.z - DragStrip.BOARD.z).length() > 25.0:
		Game._toast_to(peer, "Come to the start board at %s first." % DragStrip.NAME)
		return true
	if RaceNet.inst == null or not RaceNet.inst.host_open_lobby():
		Game._toast_to(peer, "A race is already on.")
		return true
	Game._announce("%s opened a drag race at %s - park in a start box to join!" % [Net.player_name(peer), DragStrip.NAME])
	return true


## Host state as plain JSON-safe values. Saved with the game and sent to friends who join late.
static func state() -> Dictionary:
	return {"v": 1, "drag": drag_board}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	drag_board = RaceRules.clean_board(d.get("drag", []))
	DragStrip.refresh_board()


## Rule checks without a running race. `--shot ext_racing_test` prints the result.
static func selftest() -> Array:
	var bad: Array = RaceRules.selftest()
	for lane in 2:
		if DragStrip.box_at(DragStrip.box_centre(lane)) != lane:
			bad.append("start box %d: its own centre must count as inside" % lane)
	if DragStrip.box_at(Vector3(float(DragStrip.LANE_X[0]), 0.0, DragStrip.START_Z - 3.0)) != -1:
		bad.append("start box: a car past the start line is not parked in the box")
	if DragStrip.box_at(Vector3(DragStrip.SERVICE_X, 0.0, DragStrip.START_Z + 5.0)) != -1:
		bad.append("start box: the return road is not a start box")
	if DragStrip.box_centre(0).z <= DragStrip.JUMP_Z:
		bad.append("start box: a parked car must stand behind the jump-start line")
	if height_offset(0.0, 0.0) != 0.0 or height_offset(340.0, -200.0) != 0.0 or height_offset(-380.0, 100.0) != 0.0:
		bad.append("terrain: nothing may change outside the racing zone")
	var lo := INF
	var hi := -INF
	var nm := MapPlan.rehoused("dragstrip")   # --- rh2 seat --- the plan's dragway: its level flat from the sand trap to the staging lanes
	var z := DragStrip.SAND_Z if nm else DragStrip.Z_NORTH
	while z <= DragStrip.Z_SOUTH:
		for x: float in ([float(DragStrip.LANE_X[0]), float(DragStrip.LANE_X[1])] if nm else [DragStrip.SERVICE_X, float(DragStrip.LANE_X[0]), float(DragStrip.LANE_X[1]), DragStrip.STRIP_X + 7.0]):
			var wq := MapPlan.from_today("dragstrip", Vector3(x, 0.0, z))
			var h := MapBuilder.height(wq.x, wq.z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		z += 6.0
	if hi - lo > 0.05:
		bad.append("terrain: the strip is not level (%.2f m between lowest and highest spot)" % (hi - lo))
	var keep := drag_board
	apply_state({"drag": [["Ann", 9100.0, 150.0], ["bad"], ["Ben", 8700.0, 161.0]]})
	var st := state()
	if drag_board.size() != 2 or String(drag_board[0][0]) != "Ben" or JSON.stringify(st).length() > 2000:
		bad.append("state: the records board must survive a save and stay small")
	apply_state({})
	if not drag_board.is_empty():
		bad.append("state: a new game starts with an empty records board")
	drag_board = keep
	DragStrip.refresh_board()
	return bad


## Screenshot helper: `--shot ext_racing` (or ext_racing_anything) lands here. main is scenes/main.gd.
##   ext_racing_test             rule checks, prints "[racing] SELFTEST PASS" (works headless)
##   ext_racing_auto[_duo][_jump]  a script drives a real drag race (host: left lane, joiner: right lane)
##   ext_racing / ext_racing_night  pictures of the venue
static func shot(mode: String, main: Node, player: Node3D) -> void:
	if mode.begins_with("racing_test"):
		var bad := selftest()
		if bad.is_empty():
			print("[racing] SELFTEST PASS")
		else:
			for line: String in bad:
				print("[racing] SELFTEST FAIL: ", line)
		main.get_tree().quit()
		return
	if mode.begins_with("racing_auto"):
		await RaceTest.auto(mode, main, player)
		return
	await RaceTest.pictures(mode, main, player)
