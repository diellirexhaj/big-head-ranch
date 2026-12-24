class_name CaveExt
extends RefCounted
## Feature seat "cave": The Hollow Note - a jazz bar inside a dark cave in the northern mountains, at the end
## of Holly Street behind Hearthstone Terrace (moved there in round 2: the south-west is Glimmerfrost Lake now).
## Files: scripts/ext/cave/ (cave_build.gd = outside + constants, cave_room.gd = the cavern + its manager,
## cave_folk.gd = the trio, the bartender and the guests). No new network messages: drinks go through
## Game.request("cave_drink", [index]) and the normal carry / eat path; seats are the city seats (local).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const B := preload("res://scripts/ext/cave/cave_build.gd")

## Mugs poured since the game started (host-decided, saved, shown on the chalkboard).
static var served := 0


## Ground kept flat and free of forest: the whole zone (pad + the cave hill; the hill comes from height_offset).
static func flat_rects() -> Array:
	return [] if MapPlan.rehoused("cavebar") else [B.ZONE]   # --- map seat --- the new map cuts its pad itself


## A dirt road on from the north end of Holly Street up to the cave, then a short lane for parking.
static func roads() -> Array:
	if MapPlan.rehoused("cavebar"):
		return []   # --- map seat --- on the new map Castle Road passes the pad
	return [
		[[Vector2(0.0, -334.5), Vector2(0.0, B.LANE_Z)], 7.0, "dirt"],
		[[Vector2(-20.0, B.LANE_Z), Vector2(20.0, B.LANE_Z)], 7.0, "dirt"],
	]


static func places() -> Array:
	var at := B.world(Vector3(0.0, B.L, -6.0))   # --- map seat --- (0, -398) today, on its pad on the new map
	return [[B.NAME, Vector2(at.x, at.z), "fun"]]


## Levels the pad in front of the cave and raises a rocky hill behind it.
static func height_offset(x: float, z: float) -> float:
	if MapPlan.rehoused("cavebar"):
		return 0.0   # --- map seat --- the plan shapes the ground on the new map
	if x < B.ZONE.position.x or x > B.ZONE.end.x or z < B.ZONE.position.y or z > B.ZONE.end.y:
		return 0.0
	var px := maxf(maxf(B.PAD.position.x - x, x - B.PAD.end.x), 0.0)
	var pz := maxf(maxf(B.PAD.position.y - z, z - B.PAD.end.y), 0.0)
	var pd := sqrt(px * px + pz * pz)
	var w := 1.0 - smoothstep(0.0, B.PAD_BLEND, pd)
	var dx := x - B.HILL_C.x
	var dz := z - B.HILL_C.y
	var hill := B.HILL_H * exp(-(dx * dx + dz * dz) / (2.0 * B.HILL_S * B.HILL_S))
	# fade the hill out at the edge of the zone so it meets the land around it
	hill *= 1.0 - smoothstep(8.0, 13.0, sqrt(dx * dx + dz * dz))
	if w <= 0.0:
		return hill
	return lerpf(hill, B.L - B.base_shape(x, z), w)


static func build(root: Node3D) -> void:
	B.build_outside(root)
	CaveRoom.create(root)


## Host only: a warm drink at the bar. args = [drink index].
static func handle(peer: int, action: String, args: Array) -> bool:
	if action != "cave_drink":
		return false
	var i := Game._int_arg(args, 0, 0, B.DRINKS.size() - 1)
	if i < 0:
		return true
	var n := Game._player_node(peer)
	if n == null or n.global_position.distance_to(B.C + B.BAR_FRONT) > 6.0:
		return true
	if str(Game.carry.get(peer, "")) != "":
		Game._toast_to(peer, "Your hands are full.")
		return true
	var price := int(B.DRINKS[i][1])
	if Game.wallet < price:
		Game._toast_to(peer, "%s costs %s - the ranch wallet is too thin." % [B.DRINKS[i][0], Defs.money(price)])
		return true
	Game.wallet -= price
	Game._mark("econ")
	var item := str(B.DRINKS[i][2])
	Game._set_carry(peer, "food:%s:3" % (item if Defs.ITEMS.has(item) else "cocoa"))
	served = mini(served + 1, 999999)
	Game.ext_sync("cave")
	Game._toast_to(peer, "One %s, nice and warm. Find a candle-lit table!" % str(B.DRINKS[i][0]).to_lower())
	return true


static func state() -> Dictionary:
	return {"served": served}


static func apply_state(d: Dictionary) -> void:
	var v: Variant = d.get("served", 0)
	served = clampi(int(v), 0, 999999) if (v is int or v is float) else 0


## Rule checks (array of failure texts, empty = pass): the zone is free, prices are small, requests are checked.
static func selftest() -> Array:
	var bad: Array = []
	var zone: Rect2 = B.ZONE
	# --- map seat --- the layout checks below are about today's map; on the new map the plan places the cave
	# (scripts/mapplan/rehouse_check.gd checks its mouth on the pad's door line)
	if MapPlan.rehoused("cavebar"):
		var cl := MapPlan.lot(String(MapPlan.place("cavebar")["lot"]))
		var md := MapPlan.anchor("cavebar") * Vector3(0.0, 0.0, float(cl["bld"]["d"]) * 0.5 - 14.0)   # 14 m behind the door line: the end of the forecourt
		if B.world(B.MOUTH).distance_to(md) > 0.6:
			bad.append("the cave mouth %s is not at the end of its 14 m forecourt %s" % [str(B.world(B.MOUTH)), str(md)])
	else:
		# other places on the plug-in board (whether switched on or not)
		var others: Array = []
		others.append_array(CityExt.flat_rects())
		others.append_array(HomesExt.flat_rects())
		others.append_array(WinterExt.flat_rects())
		others.append_array(RacingExt.flat_rects())
		others.append_array(ArcadeExt.flat_rects())
		others.append_array(CombatExt.flat_rects())
		others.append_array(TuningExt.flat_rects())
		others.append_array(NavExt.flat_rects())
		others.append_array(CinemaExt.flat_rects())
		others.append_array(FarmExt.flat_rects())
		others.append_array(CasinoExt.flat_rects())
		for r: Variant in others:
			if r is Rect2 and (r as Rect2).intersects(zone):
				bad.append("zone overlaps another seat's ground %s" % str(r))
		for i in MapBuilder.EXTRA_FLAT.size():
			if (MapBuilder.EXTRA_FLAT[i] as Rect2).intersects(zone):
				bad.append("zone overlaps base-map place %d %s" % [i, str(MapBuilder.EXTRA_FLAT[i])])
		for f: Vector3 in MapDressing.FARMSTEADS:
			if zone.grow(MapBuilder.FARM_FLAT_R).has_point(Vector2(f.x, f.z)):
				bad.append("zone overlaps the farmstead at %s" % str(f))
		for r: Variant in Poi.keep_clear():
			if r is Rect2 and (r as Rect2).intersects(zone):
				bad.append("zone overlaps a point of interest %s" % str(r))
		# kept free with 20 m to spare: Bear Woods, the castle, the winter village, Glimmerfrost Lake, Sled Hill,
		# both home towns
		for no: Rect2 in [Rect2(-360, -120, 80, 240), Rect2(250, -440, 190, 165), Rect2(-335, 132, 175, 74), Rect2(-394, 312, 194, 88),
				Rect2(-322, 212, 110, 112), Rect2(-158, 288, 318, 74), Rect2(-26, -362, 191, 82)]:
			if no.grow(20.0).intersects(zone):
				bad.append("zone is closer than 20 m to a kept-free area %s" % str(no))
		# roads: none of the map's roads (other than ours) may cross the zone
		var mine: Array = roads()
		for sr: Array in MapBuilder.SIDE_ROADS + _other_roads():
			var pts: Array = sr[0]
			var hw := float(sr[1]) * 0.5
			for k in pts.size() - 1:
				var a: Vector2 = pts[k]
				var b: Vector2 = pts[k + 1]
				for s in 41:
					if zone.grow(hw + 20.0).has_point(a.lerp(b, float(s) / 40.0)):
						bad.append("a road comes within 20 m of the zone: %s -> %s" % [str(a), str(b)])
						break
		# our road starts where Holly Street ends
		if (mine[0][0][0] as Vector2).distance_to(Vector2(0.0, -334.5)) > 0.5:
			bad.append("cave road does not start at the end of Holly Street")
		# the outside (mouth, tunnel, path) and the lane stand inside the zone
		for lp: Vector3 in [B.MOUTH, Vector3(0, B.L, B.TUN_END + 1.0), Vector3(-6, B.L, 0), Vector3(6, B.L, B.TUN_END)]:
			var wp := B.world(lp)
			if not B.PAD.has_point(Vector2(wp.x, wp.z)):
				bad.append("part of the cave mouth stands off the level pad: %s" % str(wp))
		if not B.PAD.has_point(Vector2(0.0, B.LANE_Z - 3.5)) or not zone.has_point(Vector2(0.0, B.LANE_Z + 3.5)):
			bad.append("parking lane is not on the pad")
		# the ground: flat pad, hill behind it, nothing at all outside the box
		for q: Vector2 in [Vector2(0.0, -404.0), Vector2(0.0, -418.0), Vector2(20.0, -392.0)]:
			if absf(height_offset(q.x, q.y) + B.base_shape(q.x, q.y) - B.L) > 0.01:
				bad.append("the pad is not level at %s" % str(q))
		if height_offset(0.0, -432.0) + B.base_shape(0.0, -432.0) < B.L + 15.0:
			bad.append("no rocky slope behind the cave")
		# zero everywhere outside the zone (walk the border just outside it)
		for k in 101:
			var t := float(k) / 100.0
			for q: Vector2 in [Vector2(lerpf(zone.position.x, zone.end.x, t), zone.position.y - 0.01), Vector2(lerpf(zone.position.x, zone.end.x, t), zone.end.y + 0.01),
					Vector2(zone.position.x - 0.01, lerpf(zone.position.y, zone.end.y, t)), Vector2(zone.end.x + 0.01, lerpf(zone.position.y, zone.end.y, t))]:
				if height_offset(q.x, q.y) != 0.0:
					bad.append("height_offset leaks out of the zone at %s" % str(q))
					break
		# and it fades to nothing at the zone border from the inside, so there is no step
		for q: Vector2 in [Vector2(0.0, zone.end.y - 0.5), Vector2(0.0, zone.position.y + 0.5), Vector2(zone.position.x + 0.5, -404.0), Vector2(zone.end.x - 0.5, -404.0)]:
			if absf(height_offset(q.x, q.y)) > 0.05:
				bad.append("height_offset has a step at the zone border near %s" % str(q))
	# drinks: small money, integer cents, each a real food item
	for d: Array in B.DRINKS:
		if d.size() < 3 or not Defs.ITEMS.has(str(d[2])) or str(Defs.ITEMS[str(d[2])].get("kind", "")) != "food":
			bad.append("drink is not a food item: %s" % str(d))
		if not (d[1] is int) or int(d[1]) < 100 or int(d[1]) > 1000:
			bad.append("drink price out of range: %s" % str(d))
	# the cavern is far from the map and from the walk-in shops
	if B.cavern_has(Vector3(0, 0, 0)) or B.cavern_has(StoreInteriors.ORIGIN):
		bad.append("cavern box overlaps the map or the shops")
	if B.seat_spots().size() != B.TABLES.size() * 3:
		bad.append("seat count")
	return bad


static func _other_roads() -> Array:
	var out: Array = []
	for r: Array in [CityExt.roads(), HomesExt.roads(), WinterExt.roads(), RacingExt.roads(), ArcadeExt.roads(), CombatExt.roads(), TuningExt.roads(), NavExt.roads(), CinemaExt.roads(), FarmExt.roads(), CasinoExt.roads()]:
		out.append_array(r)
	return out


## Host-side request checks with the real host player: wrong types, out of range, too far away, no money.
static func _rules_test(player: Node3D) -> Array:
	var bad: Array = []
	var me := Net.my_id()
	var w0 := Game.wallet
	Game.carry.erase(me)
	player.global_position = Vector3(0, 5, 0)   # far from the bar
	handle(me, "cave_drink", [0])
	if Game.wallet != w0:
		bad.append("sold a drink to someone far away")
	player.global_position = B.C + B.BAR_FRONT + Vector3(0, 0.3, 0)
	for args: Array in [[], ["0"], [-1], [3], [1.5e9], [null], [[1]], [{}]]:
		handle(me, "cave_drink", args)
		if Game.wallet != w0:
			bad.append("odd arguments sold a drink: %s" % str(args))
			Game.wallet = w0
	Game.wallet = 100
	handle(me, "cave_drink", [1])
	if Game.wallet != 100 or str(Game.carry.get(me, "")) != "":
		bad.append("sold a drink without enough money")
	Game.wallet = w0
	var s0 := served
	handle(me, "cave_drink", [2])
	if Game.wallet != w0 - int(B.DRINKS[2][1]) or str(Game.carry.get(me, "")) != "food:%s:3" % str(B.DRINKS[2][2]) or served != s0 + 1:
		bad.append("a good order did not work")
	var w1 := Game.wallet
	handle(me, "cave_drink", [0])
	if Game.wallet != w1:
		bad.append("sold a second drink to full hands")
	Game._set_carry(me, "")
	Game.wallet = w0
	return bad


## Pictures and tests:
##   ext_cave        picture tour (mouth at dusk, tunnel, cavern wide, stage, sitting)
##   ext_cave_test   selftest() + the host request rules, printed
##   ext_cave_host   host side of the two-player test: go in, sit, take sitting_friends, wait
##   ext_cave_friend friend side: go in, buy a drink at the bar, sit at the same table, report
static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "cave_test":
		var bad := selftest()
		bad.append_array(_rules_test(player))
		if bad.is_empty():
			print("[cave] SELFTEST PASS")
		for b: Variant in bad:
			print("[cave] SELFTEST FAIL: ", b)
		# the neighbour this place had to move away from: its rules must hold with the cave on the map
		var wb: Array = WinterExt.selftest()
		if wb.is_empty():
			print("[cave] WINTER SELFTEST PASS")
		for w: Variant in wb:
			print("[cave] WINTER SELFTEST FAIL: ", w)
		tree.quit()
		return
	if mode == "cave_host" or mode == "cave_friend":
		await _pair_test(mode == "cave_host", main, player)
		tree.quit()
		return
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var c := B.C
	var dusk := 18.0 * 60.0 + 35.0
	# [name, camera position, look-at point, minutes of the day, fov]
	var views: Array = [
		["cave_mouth_dusk_r2", B.world(Vector3(9.0, B.L + 3.2, -19.0)), B.world(Vector3(0.0, B.L + 2.6, 4.0)), dusk, 58.0],
		["cave_mouth_night_r2", B.world(Vector3(-7.0, B.L + 2.4, -16.0)), B.world(Vector3(0.0, B.L + 2.8, 2.0)), 21.5 * 60.0, 58.0],
		["cave_air_day_r2", B.world(Vector3(70.0, B.L + 46.0, -60.0)), B.world(Vector3(0.0, B.L, 8.0)), 11.0 * 60.0, 60.0],
		["cave_and_lake_air_r2", Vector3(-150.0, 520.0, 60.0), Vector3(-150.0, 0.0, -20.0), 11.0 * 60.0, 90.0],
		["tunnel_r2", B.world(Vector3(0.6, B.L + 1.7, 1.2)), B.world(Vector3(0.0, B.L + 1.3, B.TUN_END)), dusk, 64.0],
		["cavern_wide", c + Vector3(6.0, 4.2, 12.4), c + Vector3(-1.5, 1.2, -6.0), 21.0 * 60.0, 70.0],
		["seat_view", c + Vector3(-3.0, 1.25, 1.35), c + B.STAGE + Vector3(0.0, 1.4, 0.0), 21.0 * 60.0, 62.0],
		["stage_trio", c + Vector3(0.6, 2.1, -5.4), c + B.STAGE + Vector3(0.0, 1.3, -0.6), 21.0 * 60.0, 62.0],
		["bar", c + Vector3(-4.5, 2.0, 4.0), c + Vector3(-12.5, 1.3, -0.5), 21.0 * 60.0, 60.0],
		["booths", c + Vector3(4.0, 2.2, 6.0), c + Vector3(12.5, 0.8, 5.8), 21.0 * 60.0, 64.0],
		["pool", c + Vector3(3.0, 2.4, -1.0), c + Vector3(11.0, 0.5, -8.5), 21.0 * 60.0, 60.0],
	]
	player.global_position = c + B.IN_SPOT + Vector3(0, 0, -2.0)
	var env: WorldEnvironment = main.world.get("env") as WorldEnvironment
	for v: Array in views:
		if env:
			env.environment.fog_enabled = not str(v[0]).begins_with("cave_and_lake")
		Game.minutes = float(v[3])
		cam.fov = float(v[4])
		cam.global_position = v[1]
		cam.look_at(v[2])
		await tree.create_timer(1.6).timeout
		main._save_shot(str(v[0]))
	# the bartender's chalkboard menu over the bar view
	CaveMenu.open(tree)
	await tree.create_timer(1.0).timeout
	main._save_shot("panel_cave")
	tree.quit()


## Two players on two PCs: both go down into the cave and sit at the same table; the friend buys a drink.
static func _pair_test(host: bool, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var p := player as CharacterBody3D
	if host:
		# wait for the friend to join (their game takes a while to start)
		var tw := Time.get_ticks_msec()
		while tree.get_nodes_in_group("players").size() < 2 and Time.get_ticks_msec() - tw < 360000:
			await tree.create_timer(0.5).timeout
		print("[cave] host: players here = %d" % tree.get_nodes_in_group("players").size())
	await tree.create_timer(1.0 if host else 4.0).timeout
	# in through the real door
	p.global_position = B.world(B.DOOR_OUT + Vector3(0, -0.5, -1.0))
	await tree.create_timer(0.5).timeout
	B.go_in(p)
	await tree.create_timer(1.0).timeout
	print("[cave] %s in the cavern: %s" % ["host" if host else "friend", B.cavern_has(p.global_position)])
	if not host:
		# order at the bar like a player does (through the request the bar's E-spot sends)
		p.global_position = B.C + B.BAR_FRONT + Vector3(0.4, 0.3, 2.4)
		await tree.create_timer(0.6).timeout
		var w0 := Game.wallet
		Game.request("cave_drink", [1])
		var t0 := Time.get_ticks_msec()
		while not str(p.get("carrying")).begins_with("food:") and Time.get_ticks_msec() - t0 < 5000:
			await tree.process_frame
		await tree.create_timer(0.5).timeout
		print("[cave] friend drink: carrying=%s wallet %d -> %d served=%d" % [str(p.get("carrying")), w0, Game.wallet, served])
		print("[cave] FRIEND DRINK %s" % ("OK" if str(p.get("carrying")).begins_with("food:") and Game.wallet == w0 - int(B.DRINKS[1][1]) else "FAIL"))
	# sit at table 1 (the free one by the rug): host on chair 3, friend on chair 4
	var spot: Array = B.seat_spots()[3 if host else 4]
	var seat_pos: Vector3 = B.C + (spot[0] as Vector3)
	var seat := CitySeat.nearest(tree, seat_pos)
	p.global_position = seat_pos + Vector3(0.0, 0.2, 0.0) + (Vector3(seat_pos.x, 0, seat_pos.z) - Vector3(B.C.x + float(B.TABLES[1][0]), 0, B.C.z + float(B.TABLES[1][1]))).normalized() * 0.6
	await tree.create_timer(0.3).timeout
	if seat:
		seat.interact(p)
	await tree.create_timer(1.0).timeout
	var sitting := str(p.get("state")) == "sit" and seat != null and p.global_position.distance_to(seat.global_position) < 0.1
	print("[cave] %s SITS %s" % ["HOST" if host else "FRIEND", "OK" if sitting else "FAIL"])
	if host:
		# wait for the friend to sit down next to us, then take the picture
		var t1 := Time.get_ticks_msec()
		var friend_sits := false
		while Time.get_ticks_msec() - t1 < 30000 and not friend_sits:
			for o in tree.get_nodes_in_group("players"):
				if o != p and str(o.get("state")) == "sit" and (o as Node3D).global_position.distance_to(B.C + (B.seat_spots()[4][0] as Vector3)) < 0.6:
					friend_sits = true
			await tree.create_timer(0.25).timeout
		print("[cave] host sees the friend sitting: %s" % friend_sits)
		Game.minutes = 21.0 * 60.0
		var cam := Camera3D.new()
		cam.fov = 58.0
		main.world.add_child(cam)
		main._attach_fx(cam)
		cam.current = true
		cam.global_position = B.C + Vector3(2.6, 2.0, 1.6)
		cam.look_at(B.C + Vector3(-0.4, 0.8, -3.4))
		await tree.create_timer(1.5).timeout
		main._save_shot("sitting_friends")
		await tree.create_timer(2.0).timeout
	else:
		await tree.create_timer(8.0).timeout
