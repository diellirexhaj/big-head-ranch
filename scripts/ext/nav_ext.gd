class_name NavExt
extends RefCounted
## Feature seat "nav": pick a task, arrow to the goal, route line on the minimap, guided tutorial.
## This file belongs to the nav seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

## The local guidance HUD (minimap, route, task picker). One per world; null on a PC without a world.
static var hud: NavHud = null
## The arrow in the world (--- story seat --- it asks for one pulse when a step has not moved for a while).
static var arrow: NavWorld = null
const MapPinsS := preload("res://scripts/ext/playui/map_pins.gd")   # --- ui1 seat ---
const MapTourS := preload("res://scripts/ext/playui/map_tour.gd")   # --- ui1 seat ---
const MapCheckS := preload("res://scripts/ext/playui/map_check.gd")   # --- ui1 seat ---


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return []


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	return []


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	hud = NavHud.new()
	root.add_child(hud)
	var w := NavWorld.new()
	w.hud = hud
	root.add_child(w)
	arrow = w
	if not StoryExt.ON:   # --- story seat --- the story's own guide keeps the arrow on the open step (story_hud.gd)
		var tut := NavTutorial.new()
		tut.hud = hud
		root.add_child(tut)


## Guide the local player to a spot (x, z). Other seats may call this, e.g. NavExt.track("Castle gate", Vector2(300, -300)).
static func track(title: String, pos: Vector2, id: String = "pin") -> void:
	if ON and is_instance_valid(hud):
		hud.track(id, title, pos)


static func stop_guiding() -> void:
	if ON and is_instance_valid(hud):
		hud.stop()


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = []
	fails.append_array(MapCheckS.fails())   # --- ui1 seat --- the map screen on both maps, routes, pins
	NavGraph.ensure()
	if NavGraph.node_count() < 60:
		fails.append("road graph is too small: %d nodes" % NavGraph.node_count())
	var gate := Vector2(MapBuilder.RANCH_GATE.x, MapBuilder.RANCH_GATE.z)
	var lost := NavGraph.unreachable_from(gate)
	if lost > 0:
		fails.append("%d road crossings cannot be reached from the ranch gate" % lost)
	var spots: Array = []
	for pl: Array in MapScreen.POIS + MapDense.pois + Ext.places():
		spots.append([String(pl[0]), pl[1]])
	for t: Dictionary in NavTasks.list(null):
		spots.append([String(t.title), t.pos])
	for sp: Array in spots:
		var to: Vector2 = sp[1]
		for from: Vector2 in [gate, Vector2(176, 42), Vector2(-246, -32)]:
			var r := NavGraph.route(from, to)
			var straight := from.distance_to(to)
			var l := NavGraph.length(r)
			if r.size() < 2 or r[0] != from or r[r.size() - 1] != to:
				fails.append("no route to %s" % sp[0])
			elif l > straight * 2.6 + 160.0:
				fails.append("route to %s is a detour: %d m for %d m" % [sp[0], int(l), int(straight)])
			elif l < straight - 0.5:
				fails.append("route to %s is shorter than a straight line" % sp[0])
	# a long drive must really use the roads, and the line must shorten as you go
	var far := NavGraph.route(Vector2(-246, -32), Vector2(303, 70))
	if far.size() < 6:
		fails.append("ranch -> garage route does not follow the roads (%d points)" % far.size())
	else:
		var mid := far[far.size() / 2]
		if NavGraph.length(NavGraph.ahead(far, mid)) >= NavGraph.length(far) - 1.0:
			fails.append("the route does not shorten as you go")
		if NavGraph.off_route(far, mid) > 0.5:
			fails.append("off_route is wrong on the route itself")
		for q in far.slice(1, far.size() - 1):
			if NavGraph.snap(q)[0].distance_to(q) > 0.5:
				fails.append("route leaves the road at %s" % str(q))
				break
	# the arrow and the turn marks
	var line := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 80)])
	if NavWorld.aim_point(line, Vector2(20, 0), 30.0).distance_to(Vector2(50, 0)) > 0.5:
		fails.append("the arrow does not look 30 m ahead on a straight road")
	if NavWorld.aim_point(line, Vector2(90, 0), 30.0).distance_to(Vector2(100, 20)) > 0.5:
		fails.append("the arrow does not look round the corner")
	var tl := NavWorld.turns(line)
	if tl.size() != 1 or (tl[0][0] as Vector2) != Vector2(100, 0) or (tl[0][1] as Vector2).distance_to(Vector2(0, 1)) > 0.01:
		fails.append("a right-angle corner is not marked as one turn")
	var ring := PackedVector2Array()
	for i in 30:
		ring.append(MapBuilder.loop_point(float(i) / 96.0 * TAU))
	if NavWorld.turns(ring).size() != 0:
		fails.append("the bend of the ring road is marked as a turn")
	for row: Array in Settings.TUTORIAL:
		var sid := String(row[0])
		if not NavTutorial.SHORT.has(sid):
			fails.append("getting-started step '%s' has no guide entry" % sid)
		elif String(NavTutorial.SHORT[sid]) != "":
			var sp := NavTutorial.spot(sid)
			if sp == Vector2.INF or NavGraph.route(Vector2(MapBuilder.HOUSE_POS.x, MapBuilder.HOUSE_POS.z), sp).size() < 2:
				fails.append("getting-started step '%s' has no place to guide to" % sid)
	if NavHud.dist_text(243.0) != "240 m" or NavHud.dist_text(1250.0) != "1.3 km" and NavHud.dist_text(1250.0) != "1.2 km":
		fails.append("distance text is wrong")
	return fails


## Host only. A player asked for something: Game.request("nav_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("nav").
## Return true when the action was yours.
static func handle(peer: int, action: String, args: Array) -> bool:
	if action == "nav_pin":   # --- ui1 seat --- map pins (scripts/ext/playui/map_pins.gd)
		return MapPinsS.handle(peer, args)
	return false


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	return MapPinsS.state()   # --- ui1 seat --- everyone's map pins (small: 5 per player)


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	MapPinsS.apply_state(d)   # --- ui1 seat ---


## Screenshot helper: `--shot ext_nav` (or ext_nav_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_nav..._name.png, then main.get_tree().quit().
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await main.get_tree().process_frame
	if mode.begins_with("nav_map"):   # --- ui1 seat --- the map screen tour (scripts/ext/playui/map_tour.gd)
		await MapTourS.run(mode, main, player)
		return
	if mode == "nav_test":
		var fails := selftest()
		if fails.is_empty():
			print("[nav] SELFTEST PASS (%d crossings, %d road pieces)" % [NavGraph.node_count(), NavGraph.edges().size()])
		else:
			for f: String in fails:
				print("[nav] SELFTEST FAIL: ", f)
		main.get_tree().quit()
		return
	var tree: SceneTree = main.get_tree()
	main.ui.visible = true
	Game.minutes = 11.0 * 60.0
	Settings.tutorial_step = Settings.TUTORIAL.size()   # pictures only (nothing is saved in picture mode)
	# 1: walking in town, guided back to the ranch stand
	_put(player, Vector2(150, 3), PI * 0.5)
	hud.track("stand", "Sell at the Ranch Stand", Vector2(MapBuilder.STAND_POS.x, MapBuilder.STAND_POS.z))
	await tree.create_timer(2.0).timeout
	main._save_shot("town_route")
	# 2: at the ranch, guided to the general store
	_put(player, Vector2(-222, -12), -PI * 0.5)
	var t := NavTasks.find(main.world, "shop_general")
	hud.track("shop_general", String(t.title), t.pos)
	await tree.create_timer(2.0).timeout
	main._save_shot("ranch_route")
	# 2b: a new player, step "feed the animals" of Getting started: the same arrow and line lead to the troughs
	hud.stop()
	Settings.tutorial_step = 3
	_put(player, Vector2(-226, -14), 0.0)
	_look(player, RanchSpots.FEED_HINT)
	await tree.create_timer(2.0).timeout
	main._save_shot("tutorial_step")
	# 3: the task picker (still a new player: "Skip the tutorial" is offered and must end the guiding)
	hud.open_picker()
	await tree.create_timer(1.0).timeout
	main._save_shot("picker")
	for bn: Node in hud.find_children("*", "Button", true, false):
		if (bn as Button).text == "Skip the tutorial":
			(bn as Button).pressed.emit()
	await tree.create_timer(0.6).timeout
	if Settings.tutorial_step < Settings.TUTORIAL.size() or hud.tracking():
		print("[nav] PICTURE CHECK FAIL: Skip the tutorial did not end the guided start")
	else:
		print("[nav] PICTURE CHECK OK: Skip the tutorial ends the guided start")
	Settings.tutorial_step = Settings.TUTORIAL.size()
	hud.close_picker()
	# 4: close to the goal: beam, ring and the distance
	var barn := NavTasks.find(main.world, "barn")
	var goal: Vector2 = barn.pos
	hud.track("barn", String(barn.title), goal)
	_put(player, goal + Vector2(22, -12), 0.0)
	_look(player, goal)
	await tree.create_timer(2.0).timeout
	main._save_shot("goal_beam")
	# 5: driving to the Christmas Market: arrow above the bonnet, chevrons after the next turn
	var market := NavTasks.find(main.world, "market_x")
	var to: Vector2 = market.pos if not market.is_empty() else Vector2(176, 62)
	var r := NavGraph.route(Vector2(40, 0), to)
	var at := Vector2(40, 0)
	var dir := Vector2(1, 0)
	for k in range(1, r.size() - 1):
		var a := r[k] - r[k - 1]
		var b := r[k + 1] - r[k]
		if a.length() > 20.0 and b.length() > 6.0 and absf(rad_to_deg(a.angle_to(b))) > 32.0:
			dir = a.normalized()
			at = r[k] - dir * 17.0
			break
	var car: Vehicle = null
	for v in main.world.vehicles_root.get_children():
		if v is Vehicle and (v as Vehicle).vtype != "sled" and car == null:
			car = v
	if car:
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.global_transform = Transform3D(Basis(Vector3.UP, -dir.angle() - PI * 0.5), Vector3(at.x, MapBuilder.height(at.x, at.y) + 1.0, at.y))
		_put(player, at + Vector2(-dir.y, dir.x) * 2.5, 0.0)
		await tree.create_timer(0.4).timeout
		Game.request("enter_vehicle", [String(car.name)])
		hud.track("market_x", "Christmas Market", to)
		await tree.create_timer(0.8).timeout
		_look(player, at + dir * 30.0)
		await tree.create_timer(2.2).timeout
		main._save_shot("drive_arrow")
		Game.request("exit_vehicle", [String(car.name)])
	hud.stop()
	await tree.create_timer(0.8).timeout
	main._save_shot("idle")
	tree.quit()


## Turn the player's camera towards a spot on the map.
static func _look(player: Node3D, at: Vector2) -> void:
	var d := at - Vector2(player.global_position.x, player.global_position.z)
	if "_yaw" in player and d.length() > 0.1:
		player.set("_yaw", atan2(-d.x, -d.y))


static func _put(player: Node3D, at: Vector2, yaw: float) -> void:
	player.global_position = Vector3(at.x, MapBuilder.height(at.x, at.y) + 0.6, at.y)
	if "_yaw" in player:
		player.set("_yaw", yaw)
		player.set("_facing", yaw)
