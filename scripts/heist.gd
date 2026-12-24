class_name Heist
extends Node
## Cargo-truck heists and the Sheriff's police chases.
## - Trucks (CargoTruck) drive the town roads with the stores' stock. Stop one and press E at its
##   back to grab a crate (Game.request "rob_truck"). If the driver sees you, you're wanted.
## - Wanted stars (Game.wanted, host-authoritative) send police cars (PoliceCar) after you, one per
##   star, a few seconds after the crime. Get far away and stay away to lose them; get boxed in
##   (or caught on foot) and you're BUSTED: fine + loot confiscated (Game.end_wanted).
## The host simulates everything and sends compact updates: trucks as distance-along-route,
## police as positions. Clients only draw.

const DISPATCH_DELAY := 7.0    # seconds before the first police car turns up
const MAX_POLICE := 6
const LOSE_DIST := 75.0        # police further than this = they've lost sight of you
const SPAWN_MIN := 60.0
const SPAWN_MAX := 115.0
const HIDE_DIST := 30.0        # further than this AND out of every police car's sight = hidden

var trucks: Array[CargoTruck] = []
var police: Dictionary = {}    # id -> PoliceCar
var _chase: Dictionary = {}    # peer -> {dispatch, bust, lost, spawn}
var _next_id := 1
var _sync_t := 0.0
var _psync_t := 0.0
var _seq := 0
var _last_seq_t := -1
var _last_seq_p := -1
var _empty_sends := 0
var _police_age := 0.0
var _loot: Dictionary = {}     # peer -> ["goods:item:qty", ...] crates they took off trucks
static var test_no_end := false   # police AI soak test: no busts, no escapes


func _ready() -> void:
	add_to_group("heist")
	for i in Defs.CARGO_TRUCKS.size():
		var t := CargoTruck.new()
		t.index = i
		t.shops = Defs.CARGO_TRUCKS[i]
		t.name = "CargoTruck%d" % i
		add_child(t)
		t.setup(best_route(t.shops), fposmod(0.13 + float(i) * 0.41, 1.0))
		trucks.append(t)
	# have the cruiser and its siren loaded before the first chase (no stutter when it turns up)
	if _warm.is_empty():
		for path in [PoliceCar.MODEL_PATH, PoliceCar.SIREN]:
			if ResourceLoader.exists(path):
				_warm.append(load(path))
	Game.stock_changed.connect(_refresh_cargo)
	_refresh_cargo()
	Net.peer_registered.connect(_on_peer_registered)


## Late joiners: who's wanted right now (stars over name tags, the HUD) - the police cars and
## trucks themselves arrive with the next position updates.
func _on_peer_registered(id: int) -> void:
	if id != 1 and Net.is_online() and multiplayer.is_server() and not Game.wanted.is_empty():
		Game._sync_wanted.rpc_id(id, Game.wanted, Game.wanted_lost)


func _is_host() -> bool:
	return not Net.is_online() or multiplayer.is_server()


const PoliceNav := preload("res://scripts/police_nav.gd")
const ROAD_STEP := 7.0            # metres between the points of the police road map
static var roads: AStar3D = null
const ROAD_CHECK := 14            # points of a route that are tested for obstacles ahead (~90 m)
const ROAD_NUDGE: Array[float] = [2.0, -2.0, 3.5, -3.5, 5.0, -5.0, 6.5, -6.5]
static var _road_ok: Dictionary = {}     # Vector2i(two point ids) -> a police car fits along this link
static var _road_pt_ok: Dictionary = {}  # point id -> looked at (and moved off the obstacle if needed)
static var road_fixes := 0               # points moved / links cut so far
static var road_log := false
static var _warm: Array = []      # the cruiser and its siren, kept in memory from the start
var _uptime := 0.0


## Road graph for the police: a point every few metres along every traffic route, linked along
## the route (both ways) and to the points of other lanes and roads within a few metres, so every
## junction and every crossing is a place to turn off (a long straight road has its route points
## only at its ends).
static func build_roads(space: PhysicsDirectSpaceState3D = null) -> void:
	var t0 := Time.get_ticks_usec()
	roads = AStar3D.new()
	_road_ok.clear()
	_road_pt_ok.clear()
	road_fixes = 0
	var grid: Dictionary = {}
	var id := 0
	for rt in road_tracks():
		var pts: PackedVector2Array = rt.pts
		var ys: PackedFloat32Array = rt.ys
		var n := pts.size()
		var first := id
		# routes are closed tracks: the last point leads back to the first
		for i in (n if n > 2 else n - 1):
			var j := (i + 1) % n
			var cuts := maxi(1, ceili(pts[i].distance_to(pts[j]) / ROAD_STEP))
			for c in cuts:
				var f := float(c) / float(cuts)
				var p := pts[i].lerp(pts[j], f)
				roads.add_point(id, Vector3(p.x, lerpf(ys[i], ys[j], f), p.y))
				var key := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(id)
				if id > first:
					roads.connect_points(id - 1, id)
				id += 1
		if n > 2:
			roads.connect_points(id - 1, first)
		elif n > 0:
			roads.add_point(id, Vector3(pts[n - 1].x, ys[n - 1], pts[n - 1].y))
			if id > first:
				roads.connect_points(id - 1, id)
			id += 1
	for key in grid:
		for a in grid[key]:
			var pa := roads.get_point_position(a)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var k2: Vector2i = key + Vector2i(dx, dz)
					if not grid.has(k2):
						continue
					for b in grid[k2]:
						if b <= a or roads.are_points_connected(a, b):
							continue
						var pb := roads.get_point_position(b)
						var dd := pa.distance_to(pb)
						if dd < 9.0 or (dd < 16.0 and space != null and _open(space, pa, pb)):
							roads.connect_points(a, b)
	# every road has to lead to every other one: join any island the links above left on its
	# own to the nearest point of the rest
	var seen: Dictionary = {}
	var groups: Array = []
	for pid in roads.get_point_ids():
		if seen.has(pid):
			continue
		var g: Array = [pid]
		seen[pid] = true
		var qi := 0
		while qi < g.size():
			for nb in roads.get_point_connections(g[qi]):
				if not seen.has(nb):
					seen[nb] = true
					g.append(nb)
			qi += 1
		groups.append(g)
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	for gi in range(1, groups.size()):
		var best_a := -1
		var best_b := -1
		var best_d := INF
		for a in groups[gi]:
			var pa := roads.get_point_position(a)
			for b in groups[0]:
				var dd := pa.distance_squared_to(roads.get_point_position(b))
				if dd < best_d:
					best_d = dd
					best_a = a
					best_b = b
		if best_a >= 0:
			roads.connect_points(best_a, best_b)
		(groups[0] as Array).append_array(groups[gi])
	print("[heist] road graph: %d points, %d islands joined up, %.1f ms" % [roads.get_point_count(), groups.size() - 1, float(Time.get_ticks_usec() - t0) / 1000.0])


static func _open(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty() or (hit.normal as Vector3).y > 0.6


## A route along the roads from one place to another (empty if there are no roads).
## The road points come from the traffic lanes, and traffic does not collide with the town: a
## lane can run through a building corner, a market stall or a lamp post. So with `space` given,
## the next stretch of the route is tested for a police-car-sized gap the first time a path wants
## to use it: a blocked point is moved sideways onto free ground (or switched off), a blocked link
## is cut for good, and the route is worked out again around it.
static func road_path(from: Vector3, to: Vector3, space: PhysicsDirectSpaceState3D = null) -> PackedVector3Array:
	if roads == null:
		build_roads()
	if roads.get_point_count() == 0:
		return PackedVector3Array()
	if space != null:
		for attempt in 12:
			var ids := roads.get_id_path(roads.get_closest_point(from), roads.get_closest_point(to))
			if ids.size() < 2 or _road_check(space, ids):
				break
	return roads.get_point_path(roads.get_closest_point(from), roads.get_closest_point(to))


## Metres along a path, starting at `from`.
static func path_len(path: PackedVector3Array, from: Vector3) -> float:
	var n := 0.0
	var prev := from
	for q in path:
		n += Vector2(q.x - prev.x, q.z - prev.z).length()
		prev = q
	return n


## The way by road is so much longer than the straight line that it is not worth taking.
static func is_detour(road_len: float, straight: float) -> bool:
	return road_len > straight * 2.0 + 40.0


## Looks at the first ROAD_CHECK points of a route. True = nothing had to be changed.
static func _road_check(space: PhysicsDirectSpaceState3D, ids: PackedInt64Array) -> bool:
	for i in mini(ids.size(), ROAD_CHECK):
		var id := ids[i]
		var p := roads.get_point_position(id)
		if not _road_pt_ok.has(id):
			_road_pt_ok[id] = true
			if PoliceNav.blocked_at(space, p):
				var q := roads.get_point_position(ids[i + 1] if i + 1 < ids.size() else ids[i - 1])
				var side := Vector3(p.z - q.z, 0.0, q.x - p.x).normalized()
				var moved := false
				for off: float in ROAD_NUDGE:
					var c := p + side * off
					c.y = MapBuilder.height(c.x, c.z)
					if not PoliceNav.blocked_at(space, c):
						roads.set_point_position(id, c)
						moved = true
						if road_log:
							print("[heist] road point %s is inside something: police use %s instead" % [str(p.snapped(Vector3.ONE * 0.1)), str(c.snapped(Vector3.ONE * 0.1))])
						break
				if not moved:
					roads.set_point_disabled(id, true)
					if road_log:
						print("[heist] road point %s is inside something: police leave it out" % str(p.snapped(Vector3.ONE * 0.1)))
				for nb in roads.get_point_connections(id):
					_road_ok.erase(Vector2i(mini(id, nb), maxi(id, nb)))
				road_fixes += 1
				return false
		if i > 0:
			var key := Vector2i(mini(ids[i - 1], id), maxi(ids[i - 1], id))
			if not _road_ok.has(key):
				var a := roads.get_point_position(ids[i - 1])
				if PoliceNav.blocked_line(space, a, p):
					roads.disconnect_points(ids[i - 1], id)
					road_fixes += 1
					if road_log:
						print("[heist] road link %s - %s is blocked: police go around" % [str(a.snapped(Vector3.ONE * 0.1)), str(p.snapped(Vector3.ONE * 0.1))])
					return false
				_road_ok[key] = true
	return true


## --- mape seat --- The roads the police road map and the police start and leave points are made from: the truck
## routes on today's map, every road of the plan (lane out, lane back, the roundabout circles) on the new map.
static func road_tracks() -> Array:
	if MapPlan.on():
		return (load("res://scripts/mapplan/plan_traffic.gd") as GDScript).call("road_tracks")
	return TrafficCar.routes


## The traffic route that passes closest to a store's door.
static func best_route(shops: Array) -> int:
	var sp: Array = MapBuilder.SHOP_SPOTS.get(String(shops[0]), [0, 0, 1])
	var door := Vector2(float(sp[0]), float(sp[1]))
	if MapPlan.on() and MapPlan.door(String(shops[0])) != Vector3.ZERO:   # --- mape seat --- the shop's door on the new map
		door = Vector2(MapPlan.door(String(shops[0])).x, MapPlan.door(String(shops[0])).z)
	var best := 0
	var best_d := INF
	for r in TrafficCar.routes.size():
		var pts: PackedVector2Array = TrafficCar.routes[r].pts
		for p in pts:
			var d := p.distance_to(door)
			if d < best_d:
				best_d = d
				best = r
	return best


func _refresh_cargo() -> void:
	for t in trucks:
		var left := 0
		var full := 0
		for shop in t.shops:
			for it in (Game.stock.get(shop, {}) as Dictionary):
				left += int(Game.stock[shop][it])
				full += Defs.stock_size(it)
		t.set_load(0.0 if full == 0 else float(left) / float(full))


## Host: may a player at `pos` rob truck ti right now? (stopped, standing at its back doors)
func can_rob(ti: int, pos: Vector3) -> bool:
	if ti < 0 or ti >= trucks.size():
		return false
	var t := trucks[ti]
	return t.speed_now <= 1.2 and t.rear_pos().distance_to(pos) < 3.6


## How fast the "busted" meter fills (per second; 1.0 = busted): boxed in / stopped with a cop car
## right there (2 s), caught on foot (under a second), or on foot near a cop car: the deputy jumps
## out and runs you down (2.5 s). Zero = it drains again.
static func bust_rate(in_car: bool, nearest: float, target_speed: float) -> float:
	if in_car:
		if nearest < 6.5 and target_speed < 3.5:
			return 0.5
		# crawling along with a cruiser on your bumper: pulled over after 4 s
		return 0.25 if nearest < 8.5 and target_speed < 12.0 else 0.0
	if nearest < 4.5:
		return 1.25
	if nearest < 11.0:
		return 0.4
	return 0.0


## Host: after a robbery attempt: the driver leans on the horn if he saw you. The crate is marked
## as loot, so the Sheriff can take it back even after it's been loaded into a car.
func robbed(ti: int, res: String, peer: int = 0) -> void:
	if peer != 0 and res != "empty" and Game.carry.has(peer):
		if not _loot.has(peer):
			_loot[peer] = []
		(_loot[peer] as Array).append(String(Game.carry[peer]))
	if res == "seen":
		_truck_event(ti, 1)
		if Net.is_online():
			_truck_event.rpc(ti, 1)


@rpc("authority", "call_remote", "reliable")
func _truck_event(ti: int, kind: int) -> void:
	if ti >= 0 and ti < trucks.size() and kind == 1:
		trucks[ti].honk(true)


# ======================================================================== per frame
func _physics_process(delta: float) -> void:
	if not Game.active:
		return
	if not _is_host():
		for t in trucks:
			t.client_step(delta)
		for c in police.values():
			(c as PoliceCar).client_step(delta)
		# the host stops sending police updates a second after the last car is gone; if those
		# packets got lost, don't leave ghost cars standing around
		_police_age += delta
		if _police_age > 3.0 and not police.is_empty():
			for id in police.keys():
				(police[id] as Node).queue_free()
			police.clear()
		return
	for t in trucks:
		t.host_step(delta)
	_run_sheriff(delta)
	if not Net.is_online():
		return
	_sync_t += delta
	if _sync_t >= 0.2:
		_sync_t = 0.0
		var d := PackedFloat32Array()
		for t in trucks:
			d.append(t.s)
			d.append(t.speed_now)
			d.append(float(t.flags))
		_seq += 1
		for id in Net.targets():
			_trucks_sync.rpc_id(id, _seq, d)
	_psync_t += delta
	if _psync_t >= 0.1:
		_psync_t = 0.0
		if police.is_empty():
			if _empty_sends <= 0:
				return
			_empty_sends -= 1
		else:
			_empty_sends = 10
		var ids := PackedInt32Array()
		var pd := PackedFloat32Array()
		for id in police:
			var c: PoliceCar = police[id]
			ids.append(id)
			var p := c.global_position
			pd.append_array([p.x, p.y, p.z, c.yaw, c.pitch(), 1.0 if c.leaving and c.leave_t >= c.hold_t else 0.0])
		_seq += 1
		for pid in Net.targets():
			_police_sync.rpc_id(pid, _seq, ids, pd)


@rpc("authority", "call_remote", "unreliable")
func _trucks_sync(seq: int, d: PackedFloat32Array) -> void:
	if seq <= _last_seq_t or d.size() != trucks.size() * 3:
		return
	_last_seq_t = seq
	for i in trucks.size():
		trucks[i].apply_net(d[i * 3], clampf(d[i * 3 + 1], -5.0, 20.0), int(d[i * 3 + 2]))


@rpc("authority", "call_remote", "unreliable")
func _police_sync(seq: int, ids: PackedInt32Array, d: PackedFloat32Array) -> void:
	if seq <= _last_seq_p or ids.size() > MAX_POLICE or d.size() != ids.size() * 6:
		return
	_last_seq_p = seq
	_police_age = 0.0
	var seen := {}
	for k in ids.size():
		var id := ids[k]
		seen[id] = true
		var pos := Vector3(d[k * 6], d[k * 6 + 1], d[k * 6 + 2])
		if not pos.is_finite():
			continue
		var car: PoliceCar = police.get(id)
		if car == null:
			car = _make_car(id, false)
		car.apply_net(pos, d[k * 6 + 3], d[k * 6 + 4], int(d[k * 6 + 5]))
	for id in police.keys():
		if not seen.has(id):
			(police[id] as Node).queue_free()
			police.erase(id)


# ======================================================================== the Sheriff (host)
func _make_car(id: int, host: bool) -> PoliceCar:
	var c := PoliceCar.new()
	c.id = id
	c.name = "Police%d" % id
	add_child(c)
	c.build(host)
	police[id] = c
	return c


## Where a wanted player is and how fast they're going: [pos, vel, in_vehicle] or [].
func _target_info(peer: int) -> Array:
	var pn := Game._player_node(peer)
	if pn == null:
		return []
	var veh: Variant = pn.get("seat_vehicle")
	if veh != null and is_instance_valid(veh):
		return [(veh as Node3D).global_position, (veh as Vehicle).net_velocity(), true, (veh as CollisionObject3D).get_rid()]
	var v: Vector3 = pn.velocity if bool(pn.get("is_local")) else pn.get("_net_vel")
	return [pn.global_position, v, false, RID()]


func _cars_for(peer: int) -> Array:
	var out: Array = []
	for c in police.values():
		if (c as PoliceCar).target_peer == peer and not (c as PoliceCar).leaving:
			out.append(c)
	return out


func _run_sheriff(delta: float) -> void:
	var w := get_parent() as Node3D
	if w == null:
		return
	var space := w.get_world_3d().direct_space_state
	# the road map is worked out a moment after the world loads, not when the first chase starts
	_uptime += delta
	if roads == null and (_uptime > 2.0 or not Game.wanted.is_empty()):
		build_roads(space)
	for peer in Game.wanted.keys():
		var c: Dictionary = _chase.get(peer, {})
		if c.is_empty():
			c = {"dispatch": DISPATCH_DELAY, "bust": 0.0, "lost": 0.0, "spawn": 0.0}
			_chase[peer] = c
		c.age = float(c.get("age", 0.0)) + delta
		var info := _target_info(peer)
		if info.is_empty():
			continue
		var tpos: Vector3 = info[0]
		var tvel: Vector3 = info[1]
		var in_car: bool = info[2]
		var stars := Game.wanted_stars(peer)
		var cars := _cars_for(peer)
		c.dispatch = float(c.dispatch) - delta
		c.spawn = float(c.spawn) - delta
		if float(c.dispatch) <= 0.0 and cars.size() < stars and police.size() < MAX_POLICE and float(c.spawn) <= 0.0:
			cars.append(_spawn_police(peer, tpos))
			c.spawn = 2.5
		var nearest := INF
		c.sight_t = float(c.get("sight_t", 0.0)) - delta
		var look := float(c.sight_t) <= 0.0
		if look:
			c.sight_t = 0.25
			c.seen = false
		for car in cars:
			var pc := car as PoliceCar
			pc.target_rid = info[3]
			pc.host_drive(delta, tpos, tvel, space)
			var dd := Vector2(pc.global_position.x - tpos.x, pc.global_position.z - tpos.z).length()
			nearest = minf(nearest, dd)
			if look and dd < LOSE_DIST and (dd < 12.0 or _line_clear(space, pc.global_position, tpos)):
				c.seen = true
			# last resort for a hopelessly stuck car: a fresh one comes round a corner out of sight
			if (pc.stuck_total > 5.0 and dd > 25.0 and not _player_sees(space, pc.global_position)) or pc.stuck_total > 14.0:
				_respawn(pc, tpos, space)
		# busted? boxed in / stopped with a cop car right there (2 s), caught on foot (under a
		# second), or on foot near a stopped cop car: the deputy jumps out and runs you down (2.5 s)
		var rate := bust_rate(in_car, nearest, tvel.length())
		if rate > 0.0:
			c.bust = float(c.bust) + delta * rate
		else:
			c.bust = maxf(0.0, float(c.bust) - delta * 0.5)
		if test_no_end:
			c.bust = 0.0
			c.lost = 0.0
		if float(c.bust) >= 1.0:
			_chase.erase(peer)
			var took_loaded := _confiscate_loaded(peer)
			_loot.erase(peer)
			for car in cars:
				# the cruisers that made the stop sit there, lights going, for a moment
				if (car as PoliceCar).global_position.distance_to(tpos) < 30.0:
					(car as PoliceCar).hold_t = 3.0
			Game.end_wanted(peer, true, took_loaded)
			continue
		# lost them? (only once the police have actually turned up): far away, or round a corner
		# where no police car can see you
		if not cars.is_empty():
			if (nearest < LOSE_DIST * 0.8 and bool(c.get("seen", false))) or float(c.age) > 25.0:
				c.met = true
			var hidden := is_hidden(nearest, bool(c.get("seen", false)))
			if bool(c.get("met", false)) and hidden:
				c.lost = float(c.lost) + delta
			else:
				c.lost = maxf(0.0, float(c.lost) - delta * 3.0)
		Game.set_wanted_lost(peer, float(c.lost) > 1.5)
		if float(c.lost) >= 6.0 + 4.0 * float(stars):
			_chase.erase(peer)
			_loot.erase(peer)
			Game.end_wanted(peer, false)
	for peer in _chase.keys():
		if not Game.wanted.has(peer):
			_chase.erase(peer)
	# chases that ended: the police drive off and vanish once nobody's looking
	for id in police.keys():
		var pc: PoliceCar = police[id]
		if not pc.leaving and not Game.wanted.has(pc.target_peer):
			pc.leaving = true
			pc.target_rid = RID()
			pc.leave_goal = Vector3.INF
		if not pc.leaving:
			continue
		pc.leave_t += delta
		if pc.leave_t < pc.hold_t:
			pc.speed = 0.0
			pc.vel = Vector3.ZERO
			continue
		var here := pc.global_position
		# a road spot well away; if it can't get out that way it tries another
		var first := pc.leave_goal == Vector3.INF
		if first or pc.stuck_total > 3.5 or Vector2(here.x - pc.leave_goal.x, here.z - pc.leave_goal.z).length() < 12.0:
			pc.leave_goal = leave_point(here)
			pc.reset_drive()
			if first and pc.hold_t > 0.0:
				pc.back_off(space, 1.3)  # pulls back from the car it stopped, then drives away
		pc.host_drive(delta, pc.leave_goal, Vector3.ZERO, space)
		# gone once nobody can see it any more (round a corner or far down the road); it only
		# ever vanishes in front of someone if it truly can't get away
		if pc.leave_t > 45.0 or (pc.leave_t > pc.hold_t + 2.0 and not _player_sees(space, here)):
			if PoliceCar.debug:
				var who := ""
				for n in get_tree().get_nodes_in_group("players"):
					who += " %s" % str((n as Node3D).global_position)
				print("[police %d] drove off: %.1f s after the chase, stuck %.1f s, at %s; players at%s" % [pc.id, pc.leave_t, pc.stuck_total, str(Vector3i(here)), who])
			pc.queue_free()
			police.erase(id)


## "They've lost you": every police car is far away, or none of them can see you and none is close.
static func is_hidden(nearest: float, seen: bool) -> bool:
	return nearest > LOSE_DIST or (nearest > HIDE_DIST and not seen)


## A road spot for a police car that's done to drive off to: 90-220 m from it and as far from
## every player as possible.
func leave_point(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := -1.0
	var tracks := road_tracks()   # --- mape seat --- (every road on the new map)
	for k in 14:
		var rt: Dictionary = tracks[randi() % tracks.size()]
		var pts: PackedVector2Array = rt.pts
		if pts.is_empty():
			continue
		var p2 := pts[randi() % pts.size()]
		var d := Vector2(from.x, from.z).distance_to(p2)
		if d < 90.0 or d > 220.0:
			continue
		var away := INF
		for n in get_tree().get_nodes_in_group("players"):
			var q := (n as Node3D).global_position
			away = minf(away, Vector2(q.x, q.z).distance_to(p2))
		if away > best_d:
			best_d = away
			best = Vector3(p2.x, MapBuilder.height(p2.x, p2.y), p2.y)
	if best == Vector3.INF:
		var a := randf() * TAU
		best = from + Vector3(cos(a), 0.0, sin(a)) * 120.0
	return best


## Nothing solid between two points (at car-roof height)?
static func _line_clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 1.4, 0), b + Vector3(0, 1.4, 0), 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty() or (hit.normal as Vector3).y > 0.6


## Could any player see a car at p? (close by, or a clear line within 110 m)
func _player_sees(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("players"):
		var q := (n as Node3D).global_position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < 20.0 or (d < 110.0 and _line_clear(space, q + Vector3(0, 0.3, 0), p)):
			return true
	return false


func _respawn(pc: PoliceCar, tpos: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var sp := spawn_point(tpos, space)
	pc.place_at(sp, PoliceCar.yaw_to(sp, tpos))
	pc.reset_drive()
	pc.respawns += 1


func _spawn_police(peer: int, tpos: Vector3) -> PoliceCar:
	var c := _make_car(_next_id, true)
	_next_id += 1
	c.target_peer = peer
	var w := get_parent() as Node3D
	var space := w.get_world_3d().direct_space_state if w else null
	var sp := spawn_point(tpos, space)
	# it turns up pointing along its road (not straight at the player through the houses), so its
	# first metres are a clean drive-off instead of a swing into the tree next to the lane
	var face := tpos
	var way := road_path(sp, tpos, space)
	for k in mini(way.size(), 3):
		if Vector2(way[k].x - sp.x, way[k].z - sp.z).length() > 3.0:
			face = way[k]
			break
	c.place_at(sp, PoliceCar.yaw_to(sp, face))
	return c


## A spot on some road 60-115 m from the target, not right next to any player, out of their sight
## if possible, with room for a car (nothing parked or built there).
func spawn_point(tpos: Vector3, space: PhysicsDirectSpaceState3D = null) -> Vector3:
	var cands: Array = []
	for rt in road_tracks():
		var pts: PackedVector2Array = rt.pts
		for i in range(0, pts.size(), 3):
			var p3 := Vector3(pts[i].x, 0.0, pts[i].y)
			var d := Vector2(p3.x - tpos.x, p3.z - tpos.z).length()
			if d >= SPAWN_MIN and d <= SPAWN_MAX and not _near_player(p3, 45.0):
				cands.append(p3)
	var p: Vector3 = Vector3.INF
	# prefer a spot the roads actually connect to the target, without a long way round
	var fallback := Vector3.INF
	var far_fallback := Vector3.INF
	for k in 18:
		if cands.is_empty():
			break
		var c: Vector3 = cands[randi() % cands.size()]
		c.y = MapBuilder.height(c.x, c.z) + 0.05
		if space != null and not _spot_free(space, c):
			continue
		var way := road_path(c, tpos)
		if way.size() <= 1:
			continue
		if is_detour(path_len(way, c), Vector2(c.x - tpos.x, c.z - tpos.z).length()):
			if far_fallback == Vector3.INF:
				far_fallback = c
			continue
		if fallback == Vector3.INF:
			fallback = c
		if space == null or not _player_sees(space, c):
			p = c
			break
	if p == Vector3.INF:
		p = fallback
	if p == Vector3.INF:
		p = far_fallback
	if p == Vector3.INF:
		var a := randf() * TAU
		p = tpos + Vector3(cos(a), 0.0, sin(a)) * 80.0
	p.y = MapBuilder.height(p.x, p.z) + 0.05
	return p


## Tests: send the police right away.
func fast_dispatch(peer: int) -> void:
	_chase[peer] = {"dispatch": 0.0, "bust": 0.0, "lost": 0.0, "spawn": 0.0}


## Tests / session end: every police car gone at once.
func clear_police() -> void:
	for id in police.keys():
		(police[id] as Node).queue_free()
	police.clear()
	_chase.clear()


## Busted: stolen crates loaded into the car you're in (or one parked right by you) go back to the
## Sheriff too, not just the one in your hands. Returns true if anything was taken.
func _confiscate_loaded(peer: int) -> bool:
	var loot: Array = _loot.get(peer, [])
	var pn := Game._player_node(peer)
	if loot.is_empty() or pn == null:
		return false
	var took := false
	for vname in Game.goods.keys():
		var v := Game._vehicle_node(String(vname))
		var seat: Variant = pn.get("seat_vehicle")
		var mine: bool = seat != null and is_instance_valid(seat) and String((seat as Node).name) == String(vname)
		if not mine and (v == null or v.global_position.distance_to(pn.global_position) > 15.0):
			continue
		var arr: Array = Game.goods[vname]
		for l in loot:
			var i := arr.find(l)
			if i >= 0:
				arr.remove_at(i)
				took = true
		if took:
			Game._broadcast_goods(String(vname))
	return took


## Room for a police car here (no wall, tree, parked or moving car)?
static func _spot_free(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.0, 1.2, 5.6)
	q.shape = bs
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.1, 0))
	q.collision_mask = 1 | 4
	return space.intersect_shape(q, 1).is_empty()


func _near_player(p: Vector3, dist: float) -> bool:
	for n in get_tree().get_nodes_in_group("players"):
		var q := (n as Node3D).global_position
		if Vector2(q.x - p.x, q.z - p.z).length() < dist:
			return true
	return false
