class_name WinterExt
extends RefCounted
## Feature seat "winter": big ice rink with obstacles, skating, frozen lake, cosy cabins and seats.
## This file belongs to the winter seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const Build := preload("res://scripts/ext/winter/winter_build.gd")

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const COCOA_STAND := Vector3(-205.0, 0.5, 157.0)

## Best obstacle-course times, fastest first: rows [player name, milliseconds]. Host decides, everyone sees.
static var best: Array = []
## Host only: peer -> the host's own clock when that player went through the START gate.
static var _runs: Dictionary = {}
## Host only: peer -> when that player last landed a fish at the lake (same 3.5 s rule as the pond).
static var _fish_cd: Dictionary = {}


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	if MapPlan.on():
		return []   # --- rh2 seat --- the new map levels the rink's pad and shapes the lake itself
	return [Geo.VILLAGE, Geo.LAKE_FLAT] if Geo.LAKE_ON else [Geo.VILLAGE]


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	if MapPlan.on():
		return []   # --- rh2 seat --- on the new map Lakeshore Drive passes the rink's pad and the lake shore
	return [
		[[Vector2(-150.0, 166.0), Vector2(-196.0, 166.0)], 7.0, "asphalt"],
		[[Vector2(-183.0, 170.0), Vector2(-183.0, 192.0)], 18.0, "asphalt"],
		# Glimmerfrost Lake: a dirt road on from the west end of Butterscotch Drive
		[[Vector2(-150.0, 307.5), Vector2(-196.0, 318.0)], 7.0, "dirt"],
		[[Vector2(-196.0, 318.0), Geo.LAKE_ROAD_END], 7.0, "dirt"],
	]


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var rk := Geo.rw(Vector3(-252.0, 0.0, 166.0))   # --- rh2 seat --- on its pad (or on the lake ice) on the new map
	var cc := Geo.vxf() * (Vector3(0.0, Geo.L, 0.0) if Geo.split() else Vector3(-252.0, 0.0, 196.0))
	var rows: Array = [
		["The Big Freeze Rink", Vector2(rk.x, rk.z), "fun"],
		["Cocoa Cabins", Vector2(cc.x, cc.z), "xmas"],
	]
	Geo.sync()
	if Geo.PLAN_LAKE:   # --- rh2 seat --- the fishing huts and river holes on the map
		rows.append_array((load("res://scripts/ext/rh2/rh2_fishing.gd") as GDScript).call("places"))
	if Geo.LAKE_ON and not Geo.PLAN_LAKE:   # the plan names its own lake on the new map
		rows.append(["Glimmerfrost Lake", Geo.LAKE_C, "poi"])
	return rows


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(x: float, z: float) -> float:
	if MapPlan.on():
		return 0.0   # --- rh2 seat --- the plan shapes the ground on the new map
	return Geo.height_offset(x, z)


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	Build.build(root)


## Host only. A player asked for something: Game.request("winter_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("winter").
## Return true when the action was yours.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"winter_cocoa":
			_cocoa(peer)
			return true
		"winter_go":
			if _near_rink(peer):
				_runs[peer] = Time.get_ticks_msec()
			return true
		"winter_time":
			_time(peer, args)
			return true
		"fish_catch":
			# the normal fishing minigame landed a fish: ours only when the player stands at a lake hole
			return _lake_fish(peer)
	return false


static func at_lake_hole(pos: Vector3, reach: float = 4.5) -> bool:
	Geo.sync()
	for h: Vector2 in Geo.lake_holes():
		if Vector2(pos.x - h.x, pos.z - h.y).length() < reach:
			return true
	return false


static func _lake_fish(peer: int) -> bool:
	var n := Game._player_node(peer)
	if n == null or not Geo.LAKE_ON or Geo.PLAN_LAKE or not at_lake_hole(n.global_position):   # --- rh2 seat --- no huts or holes on the plan's lake
		return false
	var now := Time.get_ticks_msec()
	if now - int(_fish_cd.get(peer, -999999)) < 3500:
		return true
	_fish_cd[peer] = now
	var fish := Defs.roll_fish(Game.is_night(), randf())
	Game.inventory[fish] = int(Game.inventory.get(fish, 0)) + 1
	if peer == Net.my_id():
		Game.fish_caught.emit(fish)
	else:
		Game._fish_caught.rpc_id(peer, fish)
	Game._add_xp(1 if fish.begins_with("junk") else 3)
	var fsell := int(Defs.ITEMS[fish].sell)
	if fish in ["fish_golden", "fish_rainbow", "fish_pike"]:
		Game._announce("%s caught %s on Glimmerfrost Lake! (worth %s)" % [Net.player_name(peer), Defs.a_name(fish), Defs.money(fsell)])
	elif fish.begins_with("junk"):
		Game._toast_to(peer, "You reeled in... %s. Ha!" % Defs.a_name(fish))
	else:
		Game._toast_to(peer, "You caught %s! (sells for %s, it's in the ranch storage)" % [Defs.a_name(fish), Defs.money(fsell)])
	Game._mark("econ")
	return true


static func _near_rink(peer: int) -> bool:
	var n := Game._player_node(peer)
	if n == null:
		return false
	var p := Geo.rt(n.global_position)   # --- rh2 seat --- in the village's own numbers
	return absf(p.x - Geo.RINK_C.x) < Geo.HX + 3.0 and absf(p.z - Geo.RINK_C.y) < Geo.HZ + 3.0


static func _cocoa(peer: int) -> void:
	var n := Game._player_node(peer)
	if n == null or Geo.vt(n.global_position).distance_to(Geo.cocoa_local()) > 7.0:   # --- rh2 seat --- the village's own numbers
		return
	if str(Game.carry.get(peer, "")) != "":
		Game._toast_to(peer, "Your hands are full.")
		return
	if Game.wallet < Geo.COCOA_PRICE:
		Game._toast_to(peer, "A hot chocolate costs %s - the ranch wallet is too thin." % Geo.price_text(Geo.COCOA_PRICE))
		return
	Game.wallet -= Geo.COCOA_PRICE
	Game._mark("econ")
	Game._set_carry(peer, "food:cocoa:3")
	Game._toast_to(peer, "One steaming hot chocolate! Find a seat by the fire.")


static func _time(peer: int, args: Array) -> void:
	var ms := Game._int_arg(args, 0, Geo.TIME_MIN_MS, Geo.TIME_MAX_MS)
	var t0 := int(_runs.get(peer, 0))
	_runs.erase(peer)
	if not Geo.plausible_time(ms) or t0 == 0 or not _near_rink(peer):
		return
	# the host timed the run too: the two clocks must agree
	if absi(Time.get_ticks_msec() - t0 - ms) > 3000:
		return
	var who := "Skater"
	if Net.players.has(peer):
		who = str((Net.players[peer] as Dictionary).get("name", "Skater")).substr(0, 32)
	var old := -1
	for i in best.size():
		if str(best[i][0]) == who:
			old = i
	if old >= 0 and int(best[old][1]) <= ms:
		Game._toast_to(peer, "%s - your best stays %s." % [Geo.time_text(ms), Geo.time_text(int(best[old][1]))])
		return
	if old >= 0:
		best.remove_at(old)
	best.append([who, ms])
	_sort()
	Game.ext_sync("winter")
	if str(best[0][0]) == who:
		Game._announce("%s holds the rink record: %s!" % [who, Geo.time_text(ms)])
	else:
		Game._toast_to(peer, "New personal best: %s" % Geo.time_text(ms))


static func _sort() -> void:
	best.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]))
	if best.size() > 8:
		best.resize(8)


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	return {"best": best.duplicate(true)}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	var out: Array = []
	var rows: Variant = d.get("best", [])
	if rows is Array:
		for r: Variant in rows:
			if out.size() >= 8:
				break
			if not (r is Array) or (r as Array).size() != 2:
				continue
			var nm: Variant = r[0]
			var t: Variant = r[1]
			if not (nm is String) or not (t is int or t is float):
				continue
			var ms := int(t)
			if Geo.plausible_time(ms) and (nm as String).length() >= 1:
				out.append([(nm as String).substr(0, 32), ms])
	best = out
	_sort()
	_runs.clear()


## Checks that need no player. `--shot ext_winter_test` prints the result.
static func selftest() -> Array:
	var bad: Array = []
	var ol := Geo.outline(8, 0.0)
	if ol.size() < 16:
		bad.append("rink outline has too few points")
	for q: Vector2 in ol:
		if absf(Geo.rink_sd(Geo.RINK_C.x + q.x, Geo.RINK_C.y + q.y)) > 0.05:
			bad.append("rink outline point is not on the rink edge: %s" % q)
			break
	# every obstacle stands on the ice
	var pts: Array = []
	pts.append_array(Geo.SLALOM)
	pts.append_array(Geo.BARRELS)
	pts.append(Geo.FLAKE)
	pts.append(Geo.TURN_POST)
	for r: Array in Geo.RAMPS:
		pts.append(r[0])
	for q: Vector2 in pts:
		if not Geo.on_rink(Geo.RINK_C.x + q.x, Geo.RINK_C.y + q.y):
			bad.append("obstacle not on the ice: %s" % q)
	# gates count only in the right direction
	if not Geo.crossed(0, Vector2(29.0, -17.0), Vector2(27.0, -17.0)):
		bad.append("START gate does not see a skater going west")
	if Geo.crossed(0, Vector2(27.0, -17.0), Vector2(29.0, -17.0)):
		bad.append("START gate counts the wrong direction")
	if Geo.crossed(0, Vector2(29.0, -8.0), Vector2(27.0, -8.0)):
		bad.append("START gate reaches into the FINISH lane")
	if not Geo.crossed(4, Vector2(27.0, -8.0), Vector2(29.0, -8.0)):
		bad.append("FINISH gate does not see a skater going east")
	if not Geo.crossed(2, Vector2(-36.0, -14.0), Vector2(-36.0, -11.0)):
		bad.append("snowman turn gate does not count")
	if MapPlan.rehoused("rink"):
		bad.append_array(_newmap_test())   # --- rh2 seat --- today's ground checks only on today's map
		return bad
	# ground: flat village, a real basin for the lake, dry shores
	for q: Vector2 in [Vector2(-306.0, 148.0), Vector2(-205.0, 175.0), Vector2(-225.0, 138.5), Vector2(-279.0, 193.5)]:
		var h := MapBuilder.height(q.x, q.y)
		if absf(h - Geo.L) > 0.06:
			bad.append("village ground is not flat at %s: %.2f" % [q, h])
	if MapBuilder.height(Geo.RINK_C.x + 20.0, Geo.RINK_C.y) > Geo.ICE_Y - 0.1:
		bad.append("ground pokes through the rink ice")
	if Geo.LAKE_ON:
		bad.append_array(lake_selftest())
	# times
	if Geo.plausible_time(Geo.TIME_MIN_MS - 1) or not Geo.plausible_time(Geo.TIME_MIN_MS) or Geo.plausible_time(Geo.TIME_MAX_MS + 1):
		bad.append("time limits are wrong")
	if Geo.time_text(83450) != "1:23.45":
		bad.append("time text is wrong: %s" % Geo.time_text(83450))
	# a bad save or a cheating host message must not get onto the board
	var keep := best.duplicate(true)
	apply_state({"best": [["Ann", 15000.0], ["Bob", 5], "x", [3, 20000], ["Cy", 12000], ["Di", 99999999], ["", 20000]]})
	if best.size() != 2 or str(best[0][0]) != "Cy" or int(best[1][1]) != 15000:
		bad.append("apply_state let bad rows through: %s" % str(best))
	apply_state({"best": "nonsense"})
	if not best.is_empty():
		bad.append("apply_state did not reset on nonsense")
	apply_state({})
	if not best.is_empty():
		bad.append("apply_state({}) did not reset")
	best = keep
	if handle(1, "winter_nothing", []):
		bad.append("handle claims an action that is not ours")
	return bad


## --- rh2 seat --- the new map: the village on its pad (door line on Lakeshore Drive), its floor on the pad, the
## cocoa stand and rink found through the frame, the lake on the plan's lake with the huts out on the ice.
static func _newmap_test() -> Array:
	var bad: Array = []
	var door := MapPlan.door("rink")
	if Geo.split():
		var rc := Geo.rw(Vector3(Geo.RINK_C.x, Geo.L, Geo.RINK_C.y))
		if MapPlan.water_at(rc.x, rc.z) != "lake":
			bad.append("rink: the rink's centre %s is not on the plan's lake" % str(rc))
	else:
		var front := Geo.rw(Vector3(-246.0, Geo.L, 197.0))
		if Vector2(front.x - door.x, front.z - door.z).length() > 0.6 or front.y < door.y or front.y > door.y + 0.35:   # the terrace stands 0.3 m over the pad
			bad.append("rink: the village front %s is not on the pad's door %s" % [str(front), str(door)])
	var c := Geo.rw(Vector3(Geo.RINK_C.x + 20.0, Geo.ICE_Y, Geo.RINK_C.y + 8.0))
	if not Geo.on_ice_w(c) or Geo.on_ice_w(door + Vector3(0, 0, 30)):
		bad.append("rink: on_ice_w does not find the rink on its pad")
	Geo.sync()
	if not Geo.PLAN_LAKE or MapPlan.water_at(Geo.LAKE_C.x, Geo.LAKE_C.y) != "lake":
		bad.append("lake: not moved onto the plan's lake")
	var lk := Geo.lake_point(1.57, -20.0)
	if not Geo.on_ice_w(Vector3(lk.x, Geo.LAKE_ICE_Y, lk.y)):
		bad.append("lake: the plan's lake does not count as ice")
	return bad


## Glimmerfrost Lake rules: a real outline, a flat basin, and nothing else (road, house, farm, other seat) on it.
static func lake_selftest() -> Array:
	var bad: Array = []
	var ol := Geo.lake_outline(96, 0.0)
	if ol.size() < 64:
		bad.append("lake outline has too few points")
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q: Vector2 in ol:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
		if absf(Geo.lake_sd(q.x, q.y)) > 0.8:
			bad.append("lake outline point is not on the shore: %s (%.2f)" % [q, Geo.lake_sd(q.x, q.y)])
			break
	if hi.x - lo.x < 120.0 or hi.y - lo.y < 35.0:
		bad.append("lake is too small: %s" % (hi - lo))
	if lo.x < -370.0 or hi.y > 395.0 or lo.y < 326.0:
		bad.append("lake runs into the mountain rim or Sled Hill: %s .. %s" % [lo, hi])
	if not Geo.LAKE_FLAT.encloses(Rect2(lo, hi - lo).grow(20.0)):
		bad.append("lake flat zone does not cover the shore band")
	# irregular: the shoreline wobbles
	var e_min := INF
	var e_max := 0.0
	for q: Vector2 in ol:
		var dd := Vector2((q.x - Geo.LAKE_C.x) / Geo.LAKE_R.x, (q.y - Geo.LAKE_C.y) / Geo.LAKE_R.y).length()
		e_min = minf(e_min, dd)
		e_max = maxf(e_max, dd)
	if e_max - e_min < 0.15:
		bad.append("lake shoreline is a plain ellipse")
	# the ground: bed under the ice, shore just above it, the ice lies flat (one height)
	for k in 12:
		var a := TAU * k / 12.0
		var inner := Geo.lake_point(a, -8.0)
		var shore := Geo.lake_point(a, 9.0)
		var hb := MapBuilder.height(inner.x, inner.y)
		var hs := MapBuilder.height(shore.x, shore.y)
		if hb > Geo.LAKE_ICE_Y - 0.25:
			bad.append("lake bed pokes up through the ice at %s: %.2f" % [inner, hb])
		if hs < Geo.LAKE_ICE_Y + 0.15 or hs > Geo.LAKE_SHORE_Y + 0.6:
			bad.append("lake shore is not a low flat bank at %s: %.2f" % [shore, hs])
		if not Geo.on_ice(inner.x, inner.y) or Geo.on_ice(shore.x, shore.y):
			bad.append("on_ice is wrong at %s / %s" % [inner, shore])
	if not Geo.on_ice(Geo.LAKE_C.x, Geo.LAKE_C.y) or Geo.on_ice(-252.0, 0.0) or not Geo.on_ice(Geo.RINK_C.x + 20.0, Geo.RINK_C.y + 8.0):
		bad.append("on_ice mixes up the rink and the lake")
	# nothing else on the lake: roads, base-map zones, farms, gift houses, other seats' flat ground
	var shore_pts := Geo.lake_outline(160, 2.0)
	for sr: Array in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			var a2: Vector2 = pts[i]
			var b2: Vector2 = pts[i + 1]
			var steps := int(a2.distance_to(b2) / 2.0) + 1
			for st in steps + 1:
				var q2 := a2.lerp(b2, float(st) / float(steps))
				if Geo.lake_sd(q2.x, q2.y) < float(sr[1]) * 0.5 + 2.0:
					bad.append("a road runs onto the lake at %s" % q2)
					break
	var rects: Array = MapBuilder.EXTRA_FLAT.duplicate()
	rects.append_array([MapBuilder.RANCH, MapBuilder.TOWN])
	for seat_rect: Variant in Ext.flat_rects():
		if seat_rect != Geo.VILLAGE and seat_rect != Geo.LAKE_FLAT:
			rects.append(seat_rect)
	for r: Rect2 in rects:
		for q3: Vector2 in shore_pts:
			if r.has_point(q3):
				bad.append("another place's ground %s reaches onto the lake at %s" % [r, q3])
				break
		if Geo.lake_sd(r.get_center().x, r.get_center().y) < 0.0:
			bad.append("another place %s lies inside the lake" % r)
	for fs: Vector3 in MapDressing.FARMSTEADS:
		if Geo.lake_sd(fs.x, fs.z) < MapBuilder.FARM_FLAT_R + 5.0:
			bad.append("a farm stands on the lake shore: %s" % fs)
	for gh: Vector3 in MapBuilder.GIFT_HOUSES:
		if Geo.lake_sd(gh.x, gh.z) < 12.0:
			bad.append("a gift house stands on the lake: %s" % gh)
	for q4: Vector2 in Geo.lake_outline(48, 0.0):
		if Poi.flat_dist(q4) < 3.0:
			bad.append("a point of interest stands on the lake shore at %s" % q4)
			break
	# huts and holes out on the ice, jetty and warming hut where they belong, road end on dry ground
	for h: Vector2 in Geo.lake_holes():
		if not Geo.on_lake(h.x, h.y) or Geo.lake_sd(h.x, h.y) > -6.0:
			bad.append("fishing hole is not out on the ice: %s" % h)
	if not at_lake_hole(Vector3(Geo.lake_holes()[0].x, 0.2, Geo.lake_holes()[0].y)) or at_lake_hole(Vector3(Geo.LAKE_C.x + 40.0, 0.2, Geo.LAKE_C.y)):
		bad.append("lake fishing-hole reach check is wrong")
	var wh := Geo.lake_point(float(Geo.LAKE_WARM[0]), float(Geo.LAKE_WARM[1]))
	if Geo.lake_sd(wh.x, wh.y) < 5.0:
		bad.append("warming hut stands too close to the ice")
	if Geo.lake_sd(Geo.LAKE_ROAD_END.x, Geo.LAKE_ROAD_END.y) < 8.0:
		bad.append("road end is too close to the ice")
	# the same numbers on every PC: height is a pure function
	if MapBuilder.height(-300.0, 350.0) != MapBuilder.height(-300.0, 350.0):
		bad.append("lake height is not stable")
	return bad


## Screenshot helper: `--shot ext_winter` (or ext_winter_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_winter..._name.png, then main.get_tree().quit().
##   ext_winter        picture tour (rink by day and night, cocoa close-up, obstacle course, lake)
##   ext_winter_test   run selftest() and print the result
##   ext_winter_glide  put skates on the player, skate the outer lane, print what happened
static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "winter_test":
		var bad := selftest()
		if bad.is_empty():
			print("[winter] SELFTEST PASS")
		for b: Variant in bad:
			print("[winter] SELFTEST FAIL: ", b)
		tree.quit()
		return
	if mode == "winter_scan":
		await tree.create_timer(1.0).timeout
		load("res://scripts/ext/winter/winter_scan.gd").scan(main.world)
		tree.quit()
		return
	if mode == "winter_glide":
		await _glide_test(main, player)
		tree.quit()
		return
	if mode == "winter_panels":
		var ctrl0: Node = main.world.get_node_or_null("WinterVillage/WinterCtrl")
		for k in ["cocoa", "skates"]:
			var b: Node = load("res://scripts/ext/winter/winter_board.gd").open(main.world, k, ctrl0)
			await tree.create_timer(1.2).timeout
			main._save_shot("panel_" + k)
			b.queue_free()
			await tree.process_frame
		tree.quit()
		return
	if mode == "winter_lakeskate":
		await _lake_skate_test(main, player)
		tree.quit()
		return
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var c := Vector3(Geo.RINK_C.x, Geo.L, Geo.RINK_C.y)
	var lake := Vector3(Geo.LAKE_C.x, Geo.LAKE_ICE_Y, Geo.LAKE_C.y)
	var night := 21.0 * 60.0
	var day := 11.0 * 60.0
	# [name, camera position, look-at point, minutes of the day, fov]
	var views: Array = [
		["1_rink_day", c + Vector3(62.0, 34.0, 44.0), c + Vector3(-6.0, 0.0, -2.0), day, 60.0],
		["2_rink_night", c + Vector3(52.0, 15.0, 36.0), c + Vector3(-8.0, 1.0, -3.0), night, 60.0],
		["3_course_day", c + Vector3(38.0, 9.0, -12.5), c + Vector3(0.0, 0.5, -12.5), day, 62.0],
		["4_course_night", c + Vector3(-42.0, 8.0, -3.0), c + Vector3(-8.0, 0.5, -13.0), night, 62.0],
		["5_cabin_cocoa", c + Vector3(-1.2, 1.9, 22.6), c + Vector3(0.0, 1.25, 27.3), night, 50.0],
		["6_cabins_night", c + Vector3(-12.0, 4.5, 14.0), c + Vector3(8.0, 1.5, 28.0), night, 60.0],
		["7_fire_pit", c + Vector3(-47.5, 2.6, -12.0), c + Vector3(-54.0, 1.0, -18.0), night, 58.0],
		["8_hut_and_stand", c + Vector3(34.0, 3.2, 0.0), c + Vector3(47.0, 1.6, 0.0), day, 70.0],
	]
	var dusk := 17.8 * 60.0
	var lake_views: Array = []
	if Geo.LAKE_ON and not Geo.PLAN_LAKE:   # --- rh2 seat --- no lake of its own on the new map
		var hut0 := Geo.lake_point(float(Geo.LAKE_HUTS[0][0]), float(Geo.LAKE_HUTS[0][1]))
		var hole0: Vector2 = Geo.lake_holes()[0]
		var wi := Geo.lake_point(float(Geo.LAKE_WARM[0]) + 0.1, -13.0)
		var wh := Geo.lake_point(float(Geo.LAKE_WARM[0]), float(Geo.LAKE_WARM[1]))
		var hv := Vector3(hut0.x, Geo.LAKE_ICE_Y, hut0.y)
		var ho := Vector3(hole0.x, Geo.LAKE_ICE_Y, hole0.y)
		var side := (ho - hv).normalized().cross(Vector3.UP)
		lake_views = [
			["lake_air_day", lake + Vector3(75.0, 46.0, -62.0), lake + Vector3(-12.0, 0.0, 4.0), day, 62.0],
			["lake_shore_dusk", Vector3(wi.x, Geo.LAKE_ICE_Y + 2.3, wi.y), Vector3(wh.x, Geo.LAKE_SHORE_Y + 1.3, wh.y), dusk, 66.0],
			["lake_fishing_hut", ho + (ho - hv).normalized() * 4.5 + side * 2.5 + Vector3(0, 2.1, 0), hv + Vector3(0, 1.0, 0), dusk, 62.0],
		]
	if Geo.LAKE_ON and not Geo.PLAN_LAKE:
		var wn := Geo.lake_point(float(Geo.LAKE_SIGN[0]) - 0.25, 18.0)
		lake_views.append(["lake_night", Vector3(wn.x, MapBuilder.height(wn.x, wn.y) + 3.2, wn.y), lake + Vector3(-20.0, 0.5, -6.0), night, 66.0])
	var cabin_views: Array = [
		["cabin_cocoa_after", c + Vector3(-1.9, 1.75, 25.95), c + Vector3(0.2, 0.95, 27.8), night, 66.0],
		["cabin_outside_after", c + Vector3(-7.0, 2.6, 16.5), c + Vector3(0.0, 1.5, 27.0), night, 60.0],
	]
	if mode == "winter_lake":
		views = lake_views + cabin_views
	else:
		views.append_array(lake_views)
		views.append_array(cabin_views)
	for v: Array in views:
		if str(v[0]).begins_with("cabin"):
			for n in main.world.get_node("WinterVillage").get_children():
				if n.has_method("_chat"):
					n.set("_say_t", 0.01)
		Game.minutes = float(v[3])
		cam.fov = float(v[4])
		var lk := String(v[0]).begins_with("lake")   # --- rh2 seat --- rink and cabin views in the village's frame
		cam.global_position = v[1] if lk else Geo.rw(v[1])
		cam.look_at(v[2] if lk else Geo.rw(v[2]))
		await tree.create_timer(1.6).timeout
		main._save_shot(str(v[0]))
	tree.quit()


## Host + friend check: every PC puts its own player on the lake ice with skates and glides west.
static func _lake_skate_test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var ctrl: Node = main.world.get_node_or_null("WinterVillage/WinterCtrl")
	var p := player as Player
	if ctrl == null or p == null or not Geo.LAKE_ON:
		print("[winter] LAKE SKATE FAIL: no controller, player or lake")
		return
	var me := Net.my_id()
	if me == 1:
		# wait (up to 150 s) for a friend to join, so both skate at the same time
		for i in 300:
			var on_lake := 0
			for n in tree.get_nodes_in_group("players"):
				if n != player and Geo.on_lake((n as Node3D).global_position.x, (n as Node3D).global_position.z):
					on_lake += 1
			if on_lake > 0:
				break
			await tree.create_timer(0.5).timeout
		await tree.create_timer(0.5).timeout
	var lane := 6.0 if me == 1 else -4.0
	p.global_position = Vector3(Geo.LAKE_C.x + 40.0, Geo.LAKE_ICE_Y + 0.3, Geo.LAKE_C.y + lane)
	p.velocity = Vector3.ZERO
	p._yaw = PI * 0.5
	ctrl.skates = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await tree.create_timer(1.0).timeout
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var top := 0.0
	var on_ice_all := true
	for i in 8:
		await tree.create_timer(0.5).timeout
		var sp := Vector2(p.velocity.x, p.velocity.z).length()
		top = maxf(top, sp)
		var gp := p.global_position
		on_ice_all = on_ice_all and Geo.on_ice_w(gp) and absf(gp.y - Geo.LAKE_ICE_Y) < 0.5   # --- rh2 seat ---
		print("[winter] lake skate id=%d t=%.1f x=%.1f z=%.1f y=%.2f speed=%.1f" % [me, (i + 1) * 0.5, gp.x, gp.z, gp.y, sp])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var others := 0
	for n in tree.get_nodes_in_group("players"):
		if n != p and Geo.on_lake((n as Node3D).global_position.x, (n as Node3D).global_position.z):
			others += 1
	await tree.create_timer(0.8).timeout
	if me != 1 and others > 0:
		# the friend's own screen: a camera behind the friend looking over at the host on the lake
		var fc := Camera3D.new()
		fc.far = 900.0
		main.world.add_child(fc)
		main._attach_fx(fc)
		fc.current = true
		var host_pos := p.global_position
		for n in tree.get_nodes_in_group("players"):
			if n != p:
				host_pos = (n as Node3D).global_position
		var mid := (p.global_position + host_pos) * 0.5
		fc.global_position = mid + Vector3(10.0, 4.5, -16.0)
		fc.look_at(mid + Vector3(0, 0.9, 0))
		await tree.create_timer(1.2).timeout
		main._save_shot("lake_two_players")
	if me != 1:
		await tree.create_timer(6.0).timeout       # stay a moment so the host can take its picture
	if me == 1:
		var cam := Camera3D.new()
		cam.far = 900.0
		main.world.add_child(cam)
		main._attach_fx(cam)
		cam.current = true
		Game.minutes = 12.0 * 60.0
		var gp2 := p.global_position
		var cnt := 1
		for n in tree.get_nodes_in_group("players"):
			if n != p:
				gp2 += (n as Node3D).global_position
				cnt += 1
		gp2 /= float(cnt)
		cam.global_position = gp2 + Vector3(12.0, 6.0, 15.0)
		cam.look_at(gp2 + Vector3(0.0, 0.8, 0.0))
		await tree.create_timer(1.2).timeout
		main._save_shot("lake_two_skaters")
	var ok := top > 7.0 and on_ice_all
	print("[winter] LAKE SKATE %s id=%d top=%.1f on_ice=%s friends_on_lake=%d" % ["PASS" if ok else "FAIL", me, top, on_ice_all, others])


## Real skating, no hands: holds "forward + sprint" for the player and prints speed, position and gates.
static func _glide_test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var ctrl: Node = main.world.get_node_or_null("WinterVillage/WinterCtrl")
	var p := player as Player
	if ctrl == null or p == null:
		print("[winter] GLIDE FAIL: no controller or player")
		return
	p.global_position = Geo.rw(Vector3(Geo.RINK_C.x + 34.0, Geo.ICE_Y + 0.05, Geo.RINK_C.y + Geo.LANE_OUT))   # --- rh2 seat ---
	p.velocity = Vector3.ZERO
	p._yaw = PI * 0.5
	ctrl.skates = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # the player only reads keys while the mouse is captured
	await tree.create_timer(0.5).timeout
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var top := 0.0
	for i in 8:
		await tree.create_timer(0.5).timeout
		var sp := Vector2(p.velocity.x, p.velocity.z).length()
		top = maxf(top, sp)
		print("[winter] glide t=%.1f x=%.1f z=%.1f y=%.2f speed=%.1f gate=%d" % [(i + 1) * 0.5, Geo.rt(p.global_position).x - Geo.RINK_C.x, Geo.rt(p.global_position).z - Geo.RINK_C.y, p.global_position.y, sp, ctrl._gate])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var x0 := p.global_position.x
	var v0 := Vector2(p.velocity.x, p.velocity.z).length()
	await tree.create_timer(1.0).timeout
	var coast := absf(p.global_position.x - x0)
	var v1 := Vector2(p.velocity.x, p.velocity.z).length()
	print("[winter] coast 1 s with no keys: %.1f m, speed %.1f -> %.1f" % [coast, v0, v1])
	# boots: the same second of pushing must be much slower
	ctrl.skates = false
	p.global_position = Geo.rw(Vector3(Geo.RINK_C.x + 10.0, Geo.ICE_Y + 0.05, Geo.RINK_C.y + 12.0))
	p.velocity = Vector3.ZERO
	await tree.create_timer(0.4).timeout
	Input.action_press("move_forward")
	await tree.create_timer(1.5).timeout
	var boots := Vector2(p.velocity.x, p.velocity.z).length()
	Input.action_release("move_forward")
	print("[winter] boots after 1.5 s: speed %.1f" % boots)
	# host rules: a time the host's own stopwatch agrees with gets onto the board, a cheated one does not
	var keep := best.duplicate(true)
	var me := Net.my_id()
	p.global_position = Geo.rw(Vector3(Geo.RINK_C.x + 30.0, Geo.ICE_Y + 0.05, Geo.RINK_C.y - 8.0))
	await tree.physics_frame
	best = []
	_runs[me] = Time.get_ticks_msec() - 15000
	handle(me, "winter_time", [15000])
	var board_ok := best.size() == 1 and int(best[0][1]) == 15000
	var label_ok: bool = ctrl.board_label != null and str(ctrl.board_label.text).contains("0:15.00")
	_runs[me] = Time.get_ticks_msec() - 15000
	handle(me, "winter_time", [9500])
	handle(me, "winter_time", [15000])
	board_ok = board_ok and best.size() == 1 and int(best[0][1]) == 15000
	best = keep
	ctrl.refresh_board()
	# hot chocolate: costs money, lands in the hand
	p.global_position = Geo.vxf() * (Geo.cocoa_local() + Vector3(-3.5, 0.1, 0.0))
	await tree.physics_frame
	var w0 := Game.wallet
	Game._set_carry(me, "")
	handle(me, "winter_cocoa", [])
	var cocoa_ok := Game.wallet == w0 - Geo.COCOA_PRICE and str(Game.carry.get(me, "")).begins_with("food:cocoa")
	print("[winter] host rules: board %s, board text %s, cocoa %s" % [board_ok, label_ok, cocoa_ok])
	var ok := top > 7.5 and coast > 4.0 and v1 > v0 * 0.6 and boots < 3.0 and boots > 0.5 and board_ok and label_ok and cocoa_ok
	print("[winter] GLIDE PASS" if ok else "[winter] GLIDE FAIL")
