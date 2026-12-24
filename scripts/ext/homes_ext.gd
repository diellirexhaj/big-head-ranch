class_name HomesExt
extends RefCounted
## Feature seat "homes": more houses and neighbourhoods: a real American small town.
## This file belongs to the homes seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).
##
## The work itself: scripts/ext/homes/homes_town.gd (streets + lots), house_kit.gd (the houses),
## house_decor.gd (Christmas decoration, one look per house).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return [HomesTown.SOUTH, HomesTown.NORTH]


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	return HomesTown.road_rows()


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var wg := MapPlan.from_today("windmillgreen", Vector3(-132, 0, 345))   # --- rh1 seat --- on its pad on the new map
	return [
		[HomesTown.SOUTH_NAME, Vector2(-12, 326), "town"],
		["Windmill Green", Vector2(wg.x, wg.z), "fun"],
		[HomesTown.NORTH_NAME, Vector2(78, -316), "town"],
	]


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	HomesTown.build(root)


## Host only. A player asked for something: Game.request("homes_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("homes").
## Return true when the action was yours.
static func handle(_peer: int, _action: String, _args: Array) -> bool:
	return false


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	return {}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(_d: Dictionary) -> void:
	pass


## Rule checks without a window: `--shot ext_homes_test` prints "[homes] SELFTEST PASS" or every failure.
static func selftest() -> Array:
	var fails: Array = []
	var lots := HomesTown.lots()
	if lots.size() < 60:
		fails.append("only %d house lots" % lots.size())
	var rects: Array = []
	for lot: Dictionary in lots:
		var fp := HouseKit.footprint(int(lot.n))
		var r := Rect2(float(lot.x) - fp.x * 0.5, float(lot.z) - fp.y * 0.5, fp.x, fp.y)
		rects.append(r)
		var tag := "house %d at (%d, %d)" % [int(lot.n), int(lot.x), int(lot.z)]
		if not (HomesTown.SOUTH.grow(0.5).encloses(r) or HomesTown.NORTH.grow(0.5).encloses(r)):
			fails.append(tag + " leaves the flat ground of its neighbourhood")
		if fp.x + 2.0 > float(lot.w):
			fails.append(tag + " is wider than its lot (%.1f m house, %.1f m lot)" % [fp.x, float(lot.w)])
		if float(lot.w) < 15.0 or float(lot.w) > 23.0:
			fails.append(tag + " has a lot %.1f m wide (want 15-23 m)" % float(lot.w))
		for s in HomesTown.STREETS:
			for corner: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
				if MapBuilder._seg_dist(corner, s[1], s[2]) < float(s[3]) * 0.5 + 3.0:
					fails.append(tag + " stands on or too near " + String(s[0]))
					break
		for k in HomesTown.KEEP_OUT:
			var c: Vector2 = k[0]
			var near := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
			if near.distance_to(c) < float(k[1]):
				fails.append(tag + " touches " + String(k[2]))
	var kit_seen: Dictionary = {}
	for i in lots.size():
		var a: Dictionary = lots[i]
		var ka := HouseKit.signature(int(a.n))
		if kit_seen.has(ka):
			fails.append("houses %d and %d are the same building in the same colours" % [int(kit_seen[ka]), int(a.n)])
		kit_seen[ka] = int(a.n)
		for j in range(i + 1, lots.size()):
			var b: Dictionary = lots[j]
			if (rects[i] as Rect2).grow(1.5).intersects(rects[j] as Rect2):
				fails.append("houses %d and %d stand in each other" % [int(a.n), int(b.n)])
			if Vector2(float(a.x), float(a.z)).distance_to(Vector2(float(b.x), float(b.z))) < 60.0:
				if HouseDecor.signature(int(a.n)) == HouseDecor.signature(int(b.n)):
					fails.append("neighbours %d and %d wear the same decoration" % [int(a.n), int(b.n)])
	for row in roads():
		if not (row is Array and row.size() == 3 and row[0] is Array and (row[0] as Array).size() == 2 and row[2] == "asphalt"):
			fails.append("a street row has the wrong shape")
	if places().size() != 3:
		fails.append("the paper map wants two neighbourhood names and the park")
	return fails


## Screenshot helper: `--shot ext_homes` (or ext_homes_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_homes..._name.png, then main.get_tree().quit().
##   ext_homes        top-down pictures of both neighbourhoods + streets at eye height by day
##   ext_homes_night  the same streets at night
##   ext_homes_top    only the top-down pictures
##   ext_homes_test   the rule checks (works without a window)
static func shot(mode: String, main: Node, _player: Node3D) -> void:
	var tree := main.get_tree()
	if mode.begins_with("homes_test"):
		var fails := selftest()
		if fails.is_empty():
			print("[homes] SELFTEST PASS (%d houses, %d homes)" % [HomesTown.lots().size(), HomesTown.home_count()])
		else:
			for f in fails:
				print("[homes] SELFTEST FAIL: ", f)
			print("[homes] SELFTEST FAILED: %d problems" % fails.size())
		tree.quit()
		return
	var world: Node3D = main.get("world")
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 900
	world.add_child(cam)
	main.call("_attach_fx", cam)
	cam.current = true
	if not mode.begins_with("homes_night"):
		# straight down, north at the top of the picture
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		for t: Array in [["top_south_west", Vector2(-75, 325), 100.0], ["top_south_east", Vector2(80, 325), 100.0],
				["top_north", Vector2(70, -321), 112.0], ["top_south_all", Vector2(0, 325), 190.0]]:
			Game.minutes = 12.0 * 60.0
			cam.size = float(t[2])
			cam.global_position = Vector3((t[1] as Vector2).x, 150.0, (t[1] as Vector2).y)
			cam.rotation = Vector3(-PI * 0.5, 0, 0)
			await tree.create_timer(1.3).timeout
			main.call("_save_shot", String(t[0]))
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	if mode.begins_with("homes_top"):
		tree.quit()
		return
	var hour := 21.5 if mode.begins_with("homes_night") else 11.0
	var views: Array = [
		["butterscotch", Vector3(-30, 1.7, 307.5), Vector3(40, 2.6, 305)],
		["windmill_green", Vector3(-112, 3.2, 331), Vector3(-136, 1.0, 346)],
		["cranberry", Vector3(60, 1.7, 345.5), Vector3(-20, 2.4, 343)],
		["front_yards", Vector3(-12, 2.3, 303.5), Vector3(8, 2.0, 294)],
		["toboggan_row", Vector3(20, 1.7, -298.5), Vector3(100, 2.6, -296)],
		["stocking", Vector3(130, 1.7, -333.5), Vector3(50, 2.4, -336)],
		["south_roofs", Vector3(-60, 16, 290), Vector3(10, 0, 335)],
		["north_roofs", Vector3(-10, 16, -352), Vector3(80, 0, -310)],
		["bridge_way_in", Vector3(75.5, 1.9, 270), Vector3(74, 2.2, 320)],
	]
	for v: Array in views:
		Game.minutes = hour * 60.0
		var at: Vector3 = v[1]
		at.y += MapBuilder.height(at.x, at.z)
		cam.global_position = at
		cam.look_at(v[2], Vector3.UP)
		await tree.create_timer(1.3).timeout
		main.call("_save_shot", String(v[0]) + ("_night" if hour > 20.0 else "_day"))
		# what the homes cost: the same view with and without them
		var with_dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var with_fps := Engine.get_frames_per_second()
		var town := world.get_node_or_null("Homes") as Node3D
		if town != null:
			town.visible = false
			await tree.create_timer(0.7).timeout
			print("[homes] view %s: draw_calls=%d fps=%.0f | without the homes: draw_calls=%d fps=%.0f" % [String(v[0]), with_dc, with_fps,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Engine.get_frames_per_second()])
			town.visible = true
	tree.quit()
