class_name AdminDo
extends RefCounted
## What each admin button does. Host only: every function runs the host's own state changes (the same ones
## Game._handle uses) and the normal sync tells the friends. Each returns the short confirmation line for the
## panel and writes one "[admin] ..." line to the log.

const MAX_CENTS := 99999999999   # $999,999,999.99
const MAPS := preload("res://scripts/map_screen.gd")


static func _ok() -> bool:
	return AdminExt.is_admin()


static func _say(t: String) -> String:
	print("[admin] ", t)
	return t


static func _tree() -> SceneTree:
	return Game.get_tree()


static func _world() -> Node:
	return _tree().get_first_node_in_group("world")


static func me() -> Node3D:
	return _tree().get_first_node_in_group("local_player") as Node3D


# ---------------------------------------------------------------- story  (--- story seat ---)
static func story_skip() -> String:
	if not _ok():
		return "Host only."
	return _say(StoryState.skip_step())


static func story_goto(chapter: int) -> String:
	if not _ok():
		return "Host only."
	return _say(StoryState.go_to(chapter))


# ---------------------------------------------------------------- money
static func money_add(cents: int) -> String:
	if not _ok():
		return "Host only."
	var before := Game.wallet
	Game.wallet = clampi(Game.wallet + cents, 0, MAX_CENTS)
	Game._mark("econ")
	var d := Game.wallet - before
	return _say("%s %s - ranch money now %s" % ["Added" if d >= 0 else "Took away", Defs.money(absi(d)), Defs.money(Game.wallet)])


static func money_set(cents: int) -> String:
	if not _ok():
		return "Host only."
	Game.wallet = clampi(cents, 0, MAX_CENTS)
	Game._mark("econ")
	return _say("Ranch money set to %s" % Defs.money(Game.wallet))


# ---------------------------------------------------------------- items
static func give(item: String, n: int) -> String:
	if not _ok():
		return "Host only."
	if not Defs.ITEMS.has(item) or n <= 0:
		return "Unknown item."
	Game.inventory[item] = clampi(int(Game.inventory.get(item, 0)) + n, 0, 99999)
	Game._mark("econ")
	return _say("Gave %d x %s (now %d)" % [n, String(Defs.ITEMS[item].name), int(Game.inventory[item])])


## Every gun once, and 200 of every ammo kind.
static func give_guns() -> String:
	if not _ok():
		return "Host only."
	var guns := 0
	for k: String in Defs.ITEMS:
		if k.begins_with("g_"):
			Game.inventory[k] = maxi(1, int(Game.inventory.get(k, 0)))
			guns += 1
		elif k.begins_with("am_"):
			Game.inventory[k] = clampi(maxi(200, int(Game.inventory.get(k, 0))), 0, 99999)
	Game._mark("econ")
	return _say("Gave every gun (%d) and full ammo" % guns)


static func give_toys() -> String:
	if not _ok():
		return "Host only."
	var n := 0
	for k: String in Defs.ITEMS:
		if k.begins_with("w_"):
			Game.inventory[k] = maxi(1, int(Game.inventory.get(k, 0)))
			n += 1
	Game._mark("econ")
	return _say("Gave every toy gear (%d)" % n)


# ---------------------------------------------------------------- time
static func _send_clock() -> void:
	if Net.is_online():
		Game._sync_clock.rpc(Game.day, Game.minutes)
	Events.clock_changed.emit(Game.day, Game.minutes)


static func set_hour(h: float) -> String:
	if not _ok():
		return "Host only."
	Game.minutes = clampf(h, 0.0, 23.99) * 60.0
	_send_clock()
	return _say("Clock set to %s" % Game.clock_text())


static func add_day(n: int) -> String:
	if not _ok():
		return "Host only."
	Game.day = clampi(Game.day + n, 1, 9999)
	_send_clock()
	Game.day_started.emit(Game.day)
	return _say("Day is now %d" % Game.day)


## Same as everyone sleeping: the night passes for the ranch too (crops, hens), then "Good morning!" for all.
static func next_morning() -> String:
	if not _ok():
		return "Host only."
	var before := Game.abs_hours()
	if Game.hour() >= 6.5:
		Game.day += 1
	Game.minutes = 6.5 * 60.0
	Game.sleeping.clear()
	if Game.abs_hours() > before:
		Game._host_tick(Game.abs_hours() - before)
	if Net.is_online():
		Game._wake_up.rpc(Game.day, Game.minutes)
	Game._wake_up(Game.day, Game.minutes)
	Game.day_started.emit(Game.day)
	return _say("Skipped to the next morning: %s" % Game.clock_text())


# ---------------------------------------------------------------- players
static func players() -> Array:
	var ids: Array = [Net.my_id()]
	for id in Game.multiplayer.get_peers():
		if not ids.has(id):
			ids.append(id)
	return ids


static func player_node(id: int) -> Node3D:
	var w := _world()
	if w == null or not "players_root" in w:
		return null
	return (w.players_root as Node).get_node_or_null(str(id)) as Node3D


## Put a spot safely on the ground: the map height, then a short ray down onto whatever is there.
static func ground(at: Vector3) -> Vector3:
	var y := MapBuilder.height(at.x, at.z)
	var p := me()
	if p and p.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, y + 3.0, at.z), Vector3(at.x, y - 6.0, at.z))
		q.exclude = [(p as CollisionObject3D).get_rid()]
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			y = (hit.position as Vector3).y
	return Vector3(at.x, y + 0.3, at.z)


## Move MY player (on any PC: the host for "travel", a friend when the host brings them).
static func place_local(pos: Vector3) -> void:
	var p := me()
	if p == null:
		return
	if "seat_vehicle" in p and p.seat_vehicle and is_instance_valid(p.seat_vehicle):
		Game.request("exit_vehicle", [String(p.seat_vehicle.name)])
	p.global_position = pos
	if p is CharacterBody3D:
		(p as CharacterBody3D).velocity = Vector3.ZERO


static func bring(id: int) -> String:
	if not _ok():
		return "Host only."
	var p := me()
	if p == null or id == Net.my_id():
		return "That is you."
	var back := p.global_transform.basis.z
	var spot := ground(p.global_position - back * 2.0 + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8)))
	AdminExt.send_move(id, spot, _tree())
	return _say("Brought %s to you" % Net.player_name(id))


static func go_to(id: int) -> String:
	if not _ok():
		return "Host only."
	var o := player_node(id)
	if o == null or id == Net.my_id():
		return "Can't find that player."
	place_local(ground(o.global_position + Vector3(1.5, 0, 1.5)))
	return _say("Went to %s" % Net.player_name(id))


static func knock(id: int) -> String:
	if not _ok():
		return "Host only."
	if id == Net.my_id():
		Game._local_caught()
	elif Net.is_online():
		Game._caught.rpc_id(id)
	return _say("Knocked %s over" % Net.player_name(id))


static func kick(id: int) -> String:
	if not _ok():
		return "Host only."
	if id == Net.my_id() or id == 1:
		return "You can't kick yourself."
	var n := Net.player_name(id)
	Net._reject(id, "The host removed you from the game.")
	return _say("Kicked %s from the game" % n)


static func set_knockovers(on: bool) -> String:
	if not _ok():
		return "Host only."
	Game.request("combat_pvp", [1 if on else 0])
	return _say("Friendly knock-overs %s" % ("on" if on else "off"))


# ---------------------------------------------------------------- travel
## Every named place on the paper map (the map's own list + every feature seat), plus the ranch spots.
static func places() -> Array:
	var out: Array = [["Ranch (yard)", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)], ["Ranch gate", Vector2(RanchSpots.GATE.x, RanchSpots.GATE.z + 4.0)]]
	var seen := {}
	for row: Array in MAPS.POIS + Ext.places():
		if row.size() < 3 or String(row[2]) == "street" or not row[1] is Vector2:
			continue
		var nm := String(row[0])
		if seen.has(nm):
			continue
		seen[nm] = true
		out.append([nm, row[1]])
	var rest := out.slice(2)
	rest.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]).naturalnocasecmp_to(String(b[0])) < 0)
	return out.slice(0, 2) + rest


static func travel(nm: String, at: Vector2) -> String:
	if not _ok():
		return "Host only."
	place_local(ground(Vector3(at.x, 0.0, at.y)))
	return _say("Went to %s" % nm)


# ---------------------------------------------------------------- cars
static func spawn_car(type: String) -> String:
	if not _ok():
		return "Host only."
	if not Defs.VEHICLES.has(type):
		return "Unknown car."
	var p := me()
	if p == null:
		return "No player."
	if Game.vehicles.size() >= 40:
		return "Too many cars already (40)."
	var right := p.global_transform.basis.x
	var fwd := -p.global_transform.basis.z
	var spot := ground(p.global_position + right * 4.5 + fwd * 1.5)
	spot.y += 0.4
	var yaw := atan2(-fwd.x, -fwd.z)
	var v := Game._add_vehicle(type, "#c0392b", spot, yaw)
	if Net.is_online():
		Game._spawn_vehicle.rpc(v)
	Game.vehicles_changed.emit()
	return _say("Spawned a %s next to you" % String(Defs.VEHICLES[type].name))


## The car I sit in, or the nearest one within 12 m.
static func near_car() -> String:
	var p := me()
	if p == null:
		return ""
	if "seat_vehicle" in p and p.seat_vehicle and is_instance_valid(p.seat_vehicle):
		return String(p.seat_vehicle.name)
	var w := _world()
	var best := ""
	var best_d := 12.0
	for v: Dictionary in Game.vehicles:
		var node: Node3D = w.get_vehicle(String(v.name)) if w and w.has_method("get_vehicle") else null
		var pos: Vector3 = node.global_position if node else Vector3(float(v.x), float(v.y), float(v.z))
		var d := pos.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = String(v.name)
	return best


static func refuel_near() -> String:
	if not _ok():
		return "Host only."
	var vname := near_car()
	if vname == "":
		return "No car near you (12 m)."
	for v: Dictionary in Game.vehicles:
		if String(v.name) == vname:
			v.fuel = 1.0
	Game._set_fuel_all(vname, 1.0)
	return _say("Filled up %s" % vname)


static func refuel_all() -> String:
	if not _ok():
		return "Host only."
	for v: Dictionary in Game.vehicles:
		v.fuel = 1.0
		Game._set_fuel_all(String(v.name), 1.0)
	return _say("Filled up every car (%d)" % Game.vehicles.size())


# ---------------------------------------------------------------- world
static func feed_all() -> String:
	if not _ok():
		return "Host only."
	var until := Game.abs_hours() + 24.0
	for pen: String in Game.pen_ids():
		Game.troughs[pen] = maxf(float(Game.troughs.get(pen, 0.0)), until)
		if FarmHouses.water_until(pen) < until:   # --- farm seat --- every house has a water trough too
			FarmHouses.water[pen] = until
	Game.ext_sync("farm")
	Game._mark("animals")
	return _say("Every trough is full for a day")


static func save_now() -> String:
	if not _ok():
		return "Host only."
	var ok := Game.save_game()
	return _say("Game saved" if ok else "Save skipped (test run or no save allowed)")


static func announce(text: String, banner: bool) -> String:
	if not _ok():
		return "Host only."
	var t := text.strip_edges().substr(0, 140)
	if t == "":
		return "Type a line first."
	if banner:
		if Net.is_online():
			Game._big.rpc("Host", t)
		Events.big_message.emit("Host", t)
	else:
		Game._announce(t)
	return _say("Told everyone: %s" % t)
