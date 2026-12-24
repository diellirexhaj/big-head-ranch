extends RefCounted
## Traffic on the new map "Evergreen Valley" (docs/full/MAP_PLAN.md 2.8): everything the town traffic needs to know
## about the plan that is not the lane graph itself (that is scripts/mapplan/plan_lanes.gd).
## - Where the traffic is: cars live only round the players. Every lane has a wanted number of cars per kilometre
##   by its road class, its district and the hour (busy mains and ring in the rush hours, quiet homes at midday,
##   a car now and then on a country road). The wanted number of cars is the sum of that within SPAWN_MAX of the
##   players; new cars start between SPAWN_MIN and SPAWN_MAX from every player (past where a car is drawn), a car
##   further than KEEP from everybody leaves. Cost and car count follow the players, not the size of the map.
## - Zebra crossings from the plan (cars stop for a player on one, and wait behind the stripes at a junction).
## - Parked cars stand in the plan's parking bays and nowhere else: build(root).
## - The closed truck routes (TrafficCar.routes) run along real lanes and junction curves, round the roundabouts.
## Same data on every PC; nothing here goes over the network.
## No class_name (a part of the new map, loaded by path): const PlanTraffic := preload("res://scripts/mapplan/plan_traffic.gd")

const PlanLanes := preload("res://scripts/mapplan/plan_lanes.gd")

const SPAWN_MIN := 260.0     # new cars start at least this far from every player (a car is drawn up to about 260 m)
const SPAWN_MAX := 420.0
const KEEP := 485.0          # a car further than this from every player leaves the road
const FILL_MIN := 120.0      # an empty town a player has just arrived in fills from this distance
const CELL := 100.0
const SAMPLE := 10.0         # a spawn spot every 10 m of lane
const NB := 36               # buckets: road class (6) x district kind (6)
const CLS := {"highway": 0, "main": 1, "road": 2, "street": 3, "lane": 4}
# cars per km of lane when that kind of road is busiest (a main road with lights every 100 m flows up to about 20; the
# ten-minute soak jammed Main Street at 34)
const BASE := [12.0, 14.0, 4.0, 6.0, 1.5, 0.0]
const RUSH_BOOST := [0.45, 0.35, 0.2, 0.0, 0.0, 0.0]  # extra in a full rush hour (the ring and the mains fill up)
const DKIND := {"city": 0, "town": 1, "homes": 2, "industry": 3}   # 4 = country and the rest, 5 = the ring
const PARK_MODELS := ["car_sedan", "car_hatchback", "car_stationwagon"]
const PARK_CELL := 160.0
const PARK_SHARE_KERB := 0.4     # share of the kerb bays with a car in them
const PARK_SHARE_LOT := 0.55

static var _ready_for := -1          # TrafficGraph.segs.size() the tables were made for
static var _cells: Dictionary = {}   # cell key -> row
static var _c_pos := PackedVector2Array()
static var _c_lane: Array = []       # row -> PackedInt32Array (lane of each spot)
static var _c_s: Array = []          # row -> PackedFloat32Array (metres along it)
static var _c_b: Array = []          # row -> PackedByteArray (bucket of each spot)
static var _c_hist: Array = []       # row -> PackedFloat32Array(NB): metres of lane per bucket
static var _c_w := PackedFloat32Array()     # row -> wanted cars in the cell (at _w_stamp)
static var _c_stamp := PackedInt32Array()
static var _w := PackedFloat32Array()       # bucket -> wanted cars per metre of lane right now
static var _stamp := 0
static var wanted := 0.0             # wanted cars round the players right now (before the cap)
static var _town := Vector2.ZERO
static var _homes: Array = []
static var _plaza := Vector2(1.0e9, 0.0)
# zebra crossings: centre, unit vector across the road, half length (across the road), half width (along it)
static var z_c := PackedVector2Array()
static var z_u := PackedVector2Array()
static var z_hl := PackedFloat32Array()
static var z_hw := PackedFloat32Array()
static var _z_grid: Dictionary = {}  # cell key (32 m) -> PackedInt32Array of zebras
static var _parked: Node3D
static var parked_count := 0
static var parked_draws := 0
# cars that come and go: the kerb bays left empty by the fixed pattern, by the lane that runs past them. A traffic
# car pulls into one, stands a while and pulls out again (TrafficCar._park); new cars may also start in one.
const PARK_RAMP := 11.0      # metres of lane over which a car moves sideways into or out of its bay
const PARK_DYN_MAX := 10     # cars on their way into a bay, standing in one or pulling out, at once
const PARK_CHANCE := 0.16    # a car coming on to a lane with free bays parks in the first one with this chance
const PARK_START := 0.14     # share of new cars that start out standing in a bay
static var dyn_lane := PackedInt32Array()    # bay -> the lane that runs past it
static var dyn_s := PackedFloat32Array()     # bay -> metres along that lane where the car stands
static var dyn_off := PackedFloat32Array()   # bay -> metres right of the lane's middle
static var dyn_prev := PackedInt32Array()    # bay -> the free bay just behind it on the kerb (-1: none)
static var dyn_next := PackedInt32Array()    # bay -> the free bay just ahead of it (-1: none)
static var dyn_busy := PackedByteArray()     # host: 0 free, 1 a car is on its way in, 2 one stands in it, 3 one pulls out
static var dyn_count := 0                    # host: cars parking, parked or pulling out
static var _lane_dyn: Dictionary = {}        # lane -> PackedInt32Array of its bays, nearest the start first


static func _key(ix: int, iz: int) -> int:
	return (ix + 512) * 1024 + iz + 512


# ============================================================================================ tables
## Made once per lane graph (TrafficCar.spawn_all calls it after TrafficGraph.build()).
static func prepare() -> void:
	if _ready_for == TrafficGraph.segs.size() and not _cells.is_empty():
		return
	_ready_for = TrafficGraph.segs.size()
	_cells.clear()
	_c_pos = PackedVector2Array()
	_c_lane.clear()
	_c_s.clear()
	_c_b.clear()
	_c_hist.clear()
	var kinds: Dictionary = {}
	for ds: Dictionary in MapPlan.districts():
		kinds[String(ds["id"])] = int(DKIND.get(String(ds["kind"]), 4))
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		if sg.rb >= 0 or sg.length < 30.0 or sg.road < 0:
			continue
		var e := MapPlan.edge(sg.road)
		var cls := int(CLS.get(String(e.get("cls", "street")), 3))
		var dk := 5 if cls == 0 else int(kinds.get(String(e.get("district", "")), 4))
		var b := cls * 6 + dk
		var s := 9.0
		while s < sg.length - 14.0:
			var p := TrafficGraph.pos(l, s)
			var key := _key(floori(p.x / CELL), floori(p.z / CELL))
			var row := int(_cells.get(key, -1))
			if row < 0:
				row = _c_lane.size()
				_cells[key] = row
				_c_pos.append(Vector2((floorf(p.x / CELL) + 0.5) * CELL, (floorf(p.z / CELL) + 0.5) * CELL))
				# (filled as plain arrays, which are references; made packed at the end)
				_c_lane.append([])
				_c_s.append([])
				_c_b.append([])
				var h: Array = []
				h.resize(NB)
				h.fill(0.0)
				_c_hist.append(h)
			(_c_lane[row] as Array).append(l)
			(_c_s[row] as Array).append(s)
			(_c_b[row] as Array).append(b)
			(_c_hist[row] as Array)[b] = float((_c_hist[row] as Array)[b]) + SAMPLE
			s += SAMPLE
	for row in _c_lane.size():
		_c_lane[row] = PackedInt32Array(_c_lane[row])
		_c_s[row] = PackedFloat32Array(_c_s[row])
		_c_b[row] = PackedByteArray(_c_b[row])
		_c_hist[row] = PackedFloat32Array(_c_hist[row])
	_c_w = PackedFloat32Array()
	_c_w.resize(_c_lane.size())
	_c_w.fill(0.0)
	_c_stamp = PackedInt32Array()
	_c_stamp.resize(_c_lane.size())
	_c_stamp.fill(-1)
	_w = PackedFloat32Array()
	_w.resize(NB)
	_w.fill(0.0)
	# downtown and the neighbourhoods (where the rush hours go)
	_homes.clear()
	_town = Vector2(620.0, 0.0)
	for ds: Dictionary in MapPlan.districts():
		var c := Vector2.ZERO
		var poly: Array = ds["poly"]
		for q: Array in poly:
			c += Vector2(float(q[0]), float(q[1]))
		c /= maxf(1.0, float(poly.size()))
		if String(ds["kind"]) == "city":
			_town = c
		elif String(ds["kind"]) == "homes":
			_homes.append(c)
	var pl := MapPlan.place("xmasmarket")
	_plaza = Vector2(float(pl["x"]), float(pl["z"])) if not pl.is_empty() else Vector2(1.0e9, 0.0)
	_build_zebras()
	_build_bays()
	set_hour(12.0, 0.0)


static func town() -> Vector2:
	return _town


static func homes() -> Array:
	return _homes


## Slower round the Old Town plaza (the Christmas market); everywhere else the road's own limit.
static func zone_cap(q: Vector2) -> float:
	return 6.5 if q.distance_squared_to(_plaza) < 45.0 * 45.0 else 99.0


## How busy each kind of district is at in-game hour h (0..1). 0 city, 1 town, 2 homes, 3 industry, 4 country, 5 ring.
static func busy(dk: int, h: float) -> float:
	h = fposmod(h, 24.0)
	var day := smoothstep(5.5, 7.5, h) * (1.0 - smoothstep(19.5, 22.5, h))
	var am := smoothstep(6.3, 7.5, h) * (1.0 - smoothstep(9.0, 9.8, h))
	var pm := smoothstep(15.8, 16.6, h) * (1.0 - smoothstep(18.5, 19.4, h))
	var eve := smoothstep(18.5, 19.5, h) * (1.0 - smoothstep(22.5, 23.8, h))
	match dk:
		0: return minf(1.0, 0.2 + 0.55 * day + 0.25 * maxf(am, pm) + 0.25 * eve)
		1: return 0.15 + 0.65 * day + 0.2 * maxf(am, pm)
		2: return 0.12 + 0.28 * day + 0.6 * maxf(am, pm)
		3: return 0.1 + 0.45 * smoothstep(6.0, 7.5, h) * (1.0 - smoothstep(16.5, 18.5, h)) + 0.45 * maxf(am, pm)
		4: return 0.25 + 0.4 * day
	return 0.12 + 0.88 * TrafficCar.level_at(h)


## The wanted cars per metre of every kind of lane at this hour (`rush` -1..1). Once a second.
static func set_hour(h: float, rush: float) -> void:
	_stamp += 1
	for cls in 6:
		for dk in 6:
			_w[cls * 6 + dk] = float(BASE[cls]) / 1000.0 * busy(dk, h) * (1.0 + float(RUSH_BOOST[cls]) * absf(rush))


static func _cell_w(row: int) -> float:
	if _c_stamp[row] != _stamp:
		_c_stamp[row] = _stamp
		var hist: PackedFloat32Array = _c_hist[row]
		var sum := 0.0
		for b in NB:
			if hist[b] > 0.0:
				sum += hist[b] * _w[b]
		_c_w[row] = sum
	return _c_w[row]


## How many cars are wanted round these players right now (every cell of lanes counted once).
static func wanted_now(ply: PackedVector3Array) -> float:
	var seen: Dictionary = {}
	var sum := 0.0
	var r := SPAWN_MAX
	for p in ply:
		for ix in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			for iz in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
				var key := _key(ix, iz)
				var row := int(_cells.get(key, -1))
				if row < 0 or seen.has(row):
					continue
				if _c_pos[row].distance_squared_to(Vector2(p.x, p.z)) > r * r:
					continue
				seen[row] = true
				sum += _cell_w(row)
	wanted = sum
	return sum


## A place for a new car near `at`: [lane, metres along it] drawn by how busy each lane should be, or [] when no
## road is near. (The caller checks the distance to the players and the room on the lane.)
static func pick_spot(at: Vector3, rng: RandomNumberGenerator, rmin: float, rmax: float) -> Array:
	var rows := PackedInt32Array()
	var total := 0.0
	var q := Vector2(at.x, at.z)
	var lo := maxf(0.0, rmin - 75.0)
	var hi := rmax + 40.0
	for ix in range(floori((at.x - hi) / CELL), floori((at.x + hi) / CELL) + 1):
		for iz in range(floori((at.z - hi) / CELL), floori((at.z + hi) / CELL) + 1):
			var row := int(_cells.get(_key(ix, iz), -1))
			if row < 0:
				continue
			var d2 := _c_pos[row].distance_squared_to(q)
			if d2 > hi * hi or d2 < lo * lo:
				continue
			var w := _cell_w(row)
			if w > 0.0:
				rows.append(row)
				total += w
	if rows.is_empty() or total <= 0.0:
		return []
	var r := rng.randf() * total
	var row2: int = rows[rows.size() - 1]
	for k in rows:
		r -= _c_w[k]
		if r <= 0.0:
			row2 = k
			break
	var bs: PackedByteArray = _c_b[row2]
	var r2 := rng.randf() * _c_w[row2] / SAMPLE
	var pick := bs.size() - 1
	for i in bs.size():
		r2 -= _w[bs[i]]
		if r2 <= 0.0:
			pick = i
			break
	return [(_c_lane[row2] as PackedInt32Array)[pick], (_c_s[row2] as PackedFloat32Array)[pick] + rng.randf_range(-4.0, 4.0)]


# ============================================================================================ zebra crossings
static func _build_zebras() -> void:
	z_c = PackedVector2Array()
	z_u = PackedVector2Array()
	z_hl = PackedFloat32Array()
	z_hw = PackedFloat32Array()
	_z_grid.clear()
	for cr: Dictionary in MapPlan.crossings():
		var c := Vector2(float(cr["x"]), float(cr["z"]))
		# the stripes lie across the arm the crossing belongs to; the arm runs from its junction through the crossing
		var nd := MapPlan.node(int(cr.get("node", -1)))
		var along := Vector2(1, 0)
		if not nd.is_empty() and Vector2(float(nd["x"]), float(nd["z"])).distance_to(c) > 1.0:
			along = (c - Vector2(float(nd["x"]), float(nd["z"]))).normalized()
		else:
			var nr := MapPlan.nearest_road(c.x, c.y)
			if not nr.is_empty():
				var d3: Vector3 = nr["dir"]
				along = Vector2(d3.x, d3.z).normalized()
		var i := z_c.size()
		z_c.append(c)
		z_u.append(Vector2(-along.y, along.x))
		z_hl.append(float(cr.get("len", 8.0)) * 0.5)
		z_hw.append(float(cr.get("w", 3.0)) * 0.5)
		for ix in range(floori((c.x - 12.0) / 32.0), floori((c.x + 12.0) / 32.0) + 1):
			for iz in range(floori((c.y - 12.0) / 32.0), floori((c.y + 12.0) / 32.0) + 1):
				var key := _key(ix, iz)
				var zl: PackedInt32Array = _z_grid.get(key, PackedInt32Array())
				zl.append(i)
				_z_grid[key] = zl


## The zebra whose stripes (widened by `grow`) a point is on, or -1.
static func zebra_at(x: float, z: float, grow: float = 0.0) -> int:
	var cell: Variant = _z_grid.get(_key(floori(x / 32.0), floori(z / 32.0)))
	if cell == null:
		return -1
	for i: int in (cell as PackedInt32Array):
		if on_zebra(i, x, z, grow, grow):
			return i
	return -1


## Is the point on zebra i, widened by `gl` across the road (its two kerbs) and `gw` along it?
static func on_zebra(i: int, x: float, z: float, gl: float, gw: float) -> bool:
	var dx := x - z_c[i].x
	var dz := z - z_c[i].y
	var u := z_u[i]
	return absf(dx * u.x + dz * u.y) <= z_hl[i] + gl and absf(-dx * u.y + dz * u.x) <= z_hw[i] + gw


## The zebra a walker at this point is on or waiting at (stripes + 2.2 m at both kerbs), or -1.
static func zebra_waiting(x: float, z: float) -> int:
	var cell: Variant = _z_grid.get(_key(floori(x / 32.0), floori(z / 32.0)))
	if cell == null:
		return -1
	for i: int in (cell as PackedInt32Array):
		if on_zebra(i, x, z, 2.2, 0.7):
			return i
	return -1


# ============================================================================================ truck routes
## The closed routes of the freight trucks, the heist and the police road map (TrafficCar.routes), each one a
## drive along real lanes and junction curves through a list of points on the roads, back to where it began.
static func routes() -> Array:
	var out: Array = []
	var ring: Array = []
	var main: Array = []
	var city: Dictionary = {}
	for e: Dictionary in MapPlan.edges():
		var pts: Array = e["pts"]
		var mid: Array = pts[pts.size() / 2]
		var m := Vector2(float(mid[0]), float(mid[1]))
		var nm := String(e["name"])
		if nm == "Evergreen Ring":
			ring.append(m)
		elif nm == "Main Street":
			main.append(m)
		elif ["Holly Street", "Foundry Road", "Juniper Avenue", "Mill Road"].has(nm):
			if not city.has(nm):
				city[nm] = []
			(city[nm] as Array).append(m)
	# the ring both ways round (its pieces are listed in order round the city)
	var c := Vector2.ZERO
	for p: Vector2 in ring:
		c += p / float(maxi(1, ring.size()))
	ring.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - c).angle() < (b - c).angle())
	_add_route(out, ring, 13.0, 70.0)
	var back := ring.duplicate()
	back.reverse()
	_add_route(out, back, 13.0, 70.0)
	# Main Street out and back
	main.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var there := main.duplicate()
	var again := main.duplicate()
	again.reverse()
	there.append_array(again)
	_add_route(out, there, 9.0, 60.0)
	# the square of main roads inside the ring: Holly Street, Foundry Road, Juniper Avenue, Mill Road
	var sq: Array = []
	for nm: String in ["Mill Road", "Juniper Avenue", "Foundry Road", "Holly Street"]:
		sq.append_array(city.get(nm, []))
	if sq.size() >= 4:
		var cc := Vector2.ZERO
		for p: Vector2 in sq:
			cc += p / float(sq.size())
		var keep: Array = []
		for p: Vector2 in sq:
			if p.distance_to(cc) > 150.0:
				keep.append(p)
		keep.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - cc).angle() < (b - cc).angle())
		_add_route(out, keep, 9.0, 60.0)
	if out.is_empty():
		# never leave the trucks without a road: the longest lane and its twin as a there-and-back
		var l := 0
		for k in TrafficGraph.oneway_from:
			if (TrafficGraph.segs[k] as TrafficGraph.Seg).length > (TrafficGraph.segs[l] as TrafficGraph.Seg).length:
				l = k
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		_add_route(out, [sg.pts[0], sg.pts[sg.pts.size() - 1]], 9.0, 60.0)
	return out


## Every road of the map as closed tracks, in the layout of TrafficCar.routes ({pts, ys, cum, total}): each road
## piece's lane out and the lane back, and the circle of every roundabout. The police road map is made from these
## (scripts/heist.gd), so the Sheriff can drive every road and goes round a roundabout the right way.
static var _tracks: Array = []
static var _tracks_for := -1


static func road_tracks() -> Array:
	if _tracks_for == TrafficGraph.segs.size() and not _tracks.is_empty():
		return _tracks
	_tracks_for = TrafficGraph.segs.size()
	_tracks = []
	for k in range(0, TrafficGraph.oneway_from, 2):
		var pts := PackedVector2Array()
		var ys := PackedFloat32Array()
		for l: int in [k, k + 1]:
			# (a point about every 13.5 m: the police road map puts its own points every 7 m in between; both ends of each lane are kept)
			var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
			var last := -1
			for i in sg.pts.size():
				if last < 0 or i == sg.pts.size() - 1 or sg.cum[i] - sg.cum[last] >= 13.5:
					pts.append(sg.pts[i])
					ys.append(sg.ys[i])
					last = i
		_tracks.append(_track(pts, ys))
	for ring: Dictionary in TrafficGraph.rbs:
		var c: Vector2 = ring["pos"]
		var pts2 := PackedVector2Array()
		var ys2 := PackedFloat32Array()
		for i in 24:
			var ang := -float(i) / 24.0 * TAU      # (the way the traffic runs)
			var p := c + Vector2(cos(ang), sin(ang)) * PlanLanes.RR
			pts2.append(p)
			ys2.append(MapPlan.height(p.x, p.y))
		_tracks.append(_track(pts2, ys2))
	return _tracks


static func _track(pts: PackedVector2Array, ys: PackedFloat32Array) -> Dictionary:
	var cum := PackedFloat32Array()
	var total := 0.0
	for i in pts.size():
		cum.append(total)
		total += pts[i].distance_to(pts[(i + 1) % pts.size()])
	return {"pts": pts, "cum": cum, "ys": ys, "total": total, "speed": 9.0, "spacing": 60.0}


static func _add_route(out: Array, via: Array, speed: float, spacing: float) -> void:
	var chain := drive_through(via)
	if chain.is_empty():
		return
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	for sid: int in chain:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[sid]
		for i in sg.pts.size():
			if pts.is_empty() or pts[pts.size() - 1].distance_to(sg.pts[i]) > 0.3:
				pts.append(sg.pts[i])
				ys.append(sg.ys[i])
	if pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) < 0.3:
		pts.resize(pts.size() - 1)
		ys.resize(ys.size() - 1)
	var cum := PackedFloat32Array()
	var total := 0.0
	for i in pts.size():
		cum.append(total)
		total += pts[i].distance_to(pts[(i + 1) % pts.size()])
	out.append({"pts": pts, "cum": cum, "ys": ys, "total": total, "speed": speed, "spacing": spacing})


## The nearest lanes to a point on the map: both directions of the nearest road piece.
static func lanes_near(p: Vector2) -> PackedInt32Array:
	var nr := MapPlan.nearest_road(p.x, p.y)
	var out := PackedInt32Array()
	if nr.is_empty():
		return out
	for f: bool in [true, false]:
		var l := PlanLanes.lane_of(int(nr["edge"]), f)
		if l >= 0:
			out.append(l)
	return out


## A closed drive through the points in order: the lanes and junction curves to take, in order (empty if the
## points cannot be joined up). Fastest way from each point to the next, never turning round in the road.
static func drive_through(via: Array) -> PackedInt32Array:
	var best := PackedInt32Array()
	if via.size() < 2:
		return best
	for start: int in lanes_near(via[0]):
		var chain := PackedInt32Array([start])
		var cur := start
		var ok := true
		for k in range(1, via.size() + 1):
			var goals := lanes_near(via[k % via.size()]) if k < via.size() else PackedInt32Array([start])
			var leg := lane_path(cur, goals)
			if leg.is_empty():
				ok = false
				break
			for i in range(1, leg.size()):
				chain.append(leg[i])
			cur = leg[leg.size() - 1]
		if ok and chain.size() > 2:
			chain.resize(chain.size() - 1)   # (the start lane closes the loop: listed once)
			if best.is_empty() or chain.size() < best.size():
				best = chain
	return best


## Fastest way over the lane graph from lane `from` to any of `goals`: [from, curve, lane, curve, ... goal]
## (just [from] when it is a goal already; empty when there is no way).
static func lane_path(from: int, goals: PackedInt32Array) -> PackedInt32Array:
	if goals.has(from):
		return PackedInt32Array([from])
	var segs := TrafficGraph.segs
	var cost: Dictionary = {from: 0.0}
	var prev: Dictionary = {}       # lane -> [lane before, curve taken]
	var open: Array = [from]
	var done: Dictionary = {}
	var hit := -1
	while not open.is_empty():
		var bi := 0
		for i in range(1, open.size()):
			if float(cost[open[i]]) < float(cost[open[bi]]):
				bi = i
		var u: int = open[bi]
		open.remove_at(bi)
		if done.has(u):
			continue
		done[u] = true
		if u != from and goals.has(u):
			hit = u
			break
		var su: TrafficGraph.Seg = segs[u]
		for c in su.nexts:
			var cn: TrafficGraph.Seg = segs[c]
			var jk := (TrafficGraph.nodes[cn.node] as TrafficGraph.Junction).kind
			if cn.turn == 2 and jk != PlanLanes.KIND_CIRCLE and jk != PlanLanes.KIND_END:
				continue
			var v2: int = cn.nexts[0]
			var sv: TrafficGraph.Seg = segs[v2]
			var nc := float(cost[u]) + cn.length / maxf(cn.limit, 1.0) + sv.length / maxf(sv.limit, 1.0) + (4.0 if cn.turn != 0 else 0.0)
			if not cost.has(v2) or nc < float(cost[v2]):
				cost[v2] = nc
				prev[v2] = [u, c]
				open.append(v2)
	if hit < 0:
		return PackedInt32Array()
	var rev := PackedInt32Array([hit])
	var cur := hit
	while cur != from:
		var pr: Array = prev[cur]
		rev.append(int(pr[1]))
		rev.append(int(pr[0]))
		cur = int(pr[0])
	rev.reverse()
	return rev


# ============================================================================================ cars that come and go
## The kerb bays the fixed pattern leaves empty, each tied to the lane beside it (a bay too near a junction for a
## car to swing in and out is left out).
static func _build_bays() -> void:
	dyn_lane = PackedInt32Array()
	dyn_s = PackedFloat32Array()
	dyn_off = PackedFloat32Array()
	dyn_prev = PackedInt32Array()
	dyn_next = PackedInt32Array()
	_lane_dyn.clear()
	# every kerb bay (with a parked car or not) on the lane beside it: [s, off, taken]
	var by_lane: Dictionary = {}
	var bays: Array = MapPlan.parking_bays()
	for i in bays.size():
		var b: Dictionary = bays[i]
		if String(b.get("kind", "")) != "kerb":
			continue
		var p := Vector2(float(b["x"]), float(b["z"]))
		var nr := MapPlan.nearest_road(p.x, p.y)
		if nr.is_empty():
			continue
		var q: Vector3 = nr["point"]
		var dr: Vector3 = nr["dir"]
		var l := PlanLanes.lane_of(int(nr["edge"]), (p.x - q.x) * (-dr.z) + (p.y - q.z) * dr.x > 0.0)
		if l < 0:
			continue
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		var best := INF
		var bs := 0.0
		var bo := 0.0
		for k in sg.pts.size() - 1:
			var a := sg.pts[k]
			var c := sg.pts[k + 1]
			var cp := Geometry2D.get_closest_point_to_segment(p, a, c)
			var dd := cp.distance_to(p)
			if dd < best and (c - a).length() > 0.01:
				best = dd
				bs = sg.cum[k] + a.distance_to(cp)
				var u := (c - a).normalized()
				bo = (p - cp).dot(Vector2(-u.y, u.x))
		if best > 4.0 or bo < 1.5:
			continue
		if not by_lane.has(l):
			by_lane[l] = []
		(by_lane[l] as Array).append([bs, bo, bay_taken(i, "kerb")])
	# a car swings in over the bay behind its own and out over the bay ahead: both must be free of parked cars
	var lanes: Array = by_lane.keys()
	lanes.sort()
	for l: int in lanes:
		var row: Array = by_lane[l]
		row.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		var L := (TrafficGraph.segs[l] as TrafficGraph.Seg).length
		var list := PackedInt32Array()
		var last := -1          # the dynamic bay just behind, if it is the next bay
		for k in row.size():
			var bs := float(row[k][0])
			var ok := not bool(row[k][2]) and bs >= PARK_RAMP + 6.0 and bs <= L - PARK_RAMP - 16.0
			if ok and k > 0 and bs - float(row[k - 1][0]) < 9.0 and bool(row[k - 1][2]):
				ok = false
			if ok and k < row.size() - 1 and float(row[k + 1][0]) - bs < 9.0 and bool(row[k + 1][2]):
				ok = false
			if not ok:
				last = -1
				continue
			var n := dyn_lane.size()
			dyn_lane.append(l)
			dyn_s.append(bs)
			dyn_off.append(float(row[k][1]))
			dyn_prev.append(last if last >= 0 and bs - dyn_s[last] < 9.0 else -1)
			dyn_next.append(-1)
			if dyn_prev[n] >= 0:
				dyn_next[dyn_prev[n]] = n
			list.append(n)
			last = n
		if not list.is_empty():
			_lane_dyn[l] = list
	dyn_busy = PackedByteArray()
	dyn_busy.resize(dyn_lane.size())
	dyn_busy.fill(0)
	dyn_count = 0


## Host: may a car pull out of bay b now (the bay ahead, which it swings across, has nobody in it)?
static func can_leave(b: int) -> bool:
	return dyn_next[b] < 0 or dyn_busy[dyn_next[b]] == 0


## Does this lane run past bays a car could pull into?
static func lane_has_bays(lane: int) -> bool:
	return _lane_dyn.has(lane)


## Host: the first free bay on `lane` at least `need` metres past `s`, among the next four bays (else -1; the
## network message says which of the next four it is).
static func bay_ahead(lane: int, s: float, need: float) -> int:
	var list: Variant = _lane_dyn.get(lane)
	if list == null:
		return -1
	var k := 0
	for b: int in (list as PackedInt32Array):
		if dyn_s[b] < s - 0.3:   # (the same rule as bay_index)
			continue
		if k >= 4:
			return -1
		k += 1
		# (a car swings in over the bay behind its own: nobody may be in that one; a car still on its way into the bay
		# ahead would swing in over this one)
		if dyn_s[b] - s >= need and dyn_busy[b] == 0 and (dyn_prev[b] < 0 or dyn_busy[dyn_prev[b]] == 0) and (dyn_next[b] < 0 or dyn_busy[dyn_next[b]] != 1):
			return b
	return -1


## Host: a free bay on `lane` near `s` for a car that starts out parked (-1: none).
static func bay_near(lane: int, s: float, r: float) -> int:
	var list: Variant = _lane_dyn.get(lane)
	if list == null:
		return -1
	for b: int in (list as PackedInt32Array):
		if absf(dyn_s[b] - s) <= r and dyn_busy[b] == 0 and (dyn_prev[b] < 0 or dyn_busy[dyn_prev[b]] == 0) and (dyn_next[b] < 0 or dyn_busy[dyn_next[b]] == 0):
			return b
	return -1


## Host, for the network message: which bay a car in parking state `st` (1 on its way in, 2 standing, 3 pulling
## out) at (lane, s) uses, as a number 0..3: on the way in, how many bays lie between it and its bay; pulling out,
## how many bays it has passed since its own.
static func bay_index(lane: int, s: float, st: int, bay: int) -> int:
	var list: Variant = _lane_dyn.get(lane)
	if list == null or bay < 0 or st == 2:
		return 0
	var k := 0
	for b: int in (list as PackedInt32Array):
		if st == 1 and dyn_s[b] >= s - 0.3 and dyn_s[b] < dyn_s[bay]:
			k += 1
		elif st == 3 and dyn_s[b] > dyn_s[bay] and dyn_s[b] <= s + 0.3:
			k += 1
	return mini(k, 3)


## Friends' PCs: the bay of a car in parking state `st` at (lane, s) with the number bay_index() gave.
static func bay_from(lane: int, s: float, st: int, k: int) -> int:
	var list: Variant = _lane_dyn.get(lane)
	if list == null:
		return -1
	var arr: PackedInt32Array = list
	if st == 2:
		for b: int in arr:
			if absf(dyn_s[b] - s) < 1.0:
				return b
		return -1
	if st == 1:
		for i in arr.size():
			if dyn_s[arr[i]] >= s - 0.3:
				return arr[i + k] if i + k < arr.size() else -1
		return -1
	var last := -1
	for i in arr.size():
		if dyn_s[arr[i]] <= s + 0.3:
			last = i
	return arr[last - k] if last - k >= 0 else -1


## Every bay free (a new start of the traffic).
static func reset_bays() -> void:
	dyn_busy.fill(0)
	dyn_count = 0


static func take_bay(b: int) -> void:
	if b >= 0 and dyn_busy[b] == 0:
		dyn_busy[b] = 1
		dyn_count += 1


## Host: a car has arrived in bay b (2) or begins to pull out of it (3).
static func set_bay(b: int, st: int) -> void:
	if b >= 0 and b < dyn_busy.size() and dyn_busy[b] != 0:
		dyn_busy[b] = st


static func free_bay(b: int) -> void:
	if b >= 0 and b < dyn_busy.size() and dyn_busy[b] != 0:
		dyn_busy[b] = 0
		dyn_count -= 1


# ============================================================================================ what stands in the world
## The traffic's own things on the new map: parked cars in the plan's bays and the stop lines at the lights.
## The world builder calls this once (TrafficCar.spawn_all calls it too; the second call does nothing).
static func build(root: Node3D) -> void:
	if not MapPlan.on():
		return
	var part := MapPlan.part_root(root, "PlanTraffic")
	if part.get_child_count() > 0:
		return
	var t0 := Time.get_ticks_msec()
	TrafficGraph.build()
	prepare()
	TrafficCar._find_stop_lines()
	_parked = part
	_build_parked()
	RoadLook.build_signal_marks(part)
	print("[traffic] parked cars from the plan: %d cars in %d bays, %d draws at most, built in %d ms" % [
		parked_count, MapPlan.parking_bays().size(), parked_draws, Time.get_ticks_msec() - t0])


## Where the first car stops at every junction with a rule (light, stop sign, give way, roundabout mouth): one row
## per lane that comes up to it: {lane, kind (PlanLanes.KIND_*), stop (bool: stop sign), light (bool), minor (bool:
## gives way), pos (Vector3: the middle of the lane at the car's front bumper), dir (Vector3: the way it drives),
## left / right (metres from pos to the road's centre line and to its kerb)}. For whoever paints stop and
## give-way lines: the cars stop behind the zebra where an arm has one, not 7 m from the junction's middle.
static func stop_points() -> Array:
	var out: Array = []
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
		if j.ins.size() < 2 or sg.rb >= 0:
			continue
		var light := j.kind == PlanLanes.KIND_SIGNAL
		if not (light or sg.stop or sg.minor):
			continue
		var s := sg.length - TrafficCar.line_stop(l) + TrafficCar.HALF
		out.append({"lane": l, "kind": j.kind, "stop": sg.stop, "light": light, "minor": sg.minor, "pos": TrafficGraph.pos(l, s),
			"dir": TrafficGraph.dir(l, s), "left": sg.off, "right": sg.width * 0.5 - sg.off})
	return out


## Is bay number i (its place in MapPlan.parking_bays()) taken by a parked car when the world is built?
## A fixed pattern (the same on every PC): about four in ten kerb bays, a little more in car parks.
static func bay_taken(i: int, kind: String) -> bool:
	var h := (i * 2654435761 + 40503) & 0xFFFF
	if kind == "kerb":
		# along a kerb (the plan lists its bays in a row) three in every six stay free, so a car can come and park
		if i % 6 >= 3:
			return false
		return float(h) / 65536.0 < PARK_SHARE_KERB * 2.0
	return float(h) / 65536.0 < PARK_SHARE_LOT


static func bay_model(i: int) -> int:
	return ((i * 40503 + 7) >> 3) % PARK_MODELS.size()


static func _build_parked() -> void:
	parked_count = 0
	parked_draws = 0
	var meshes: Array = []
	var lows: Array = []
	for m: String in PARK_MODELS:
		var n := Props.load_static(TrafficCar.KK % m, 1.0, 0.0)
		var mi: MeshInstance3D = n.get_node_or_null("Model") as MeshInstance3D if n != null else null
		meshes.append(mi.mesh if mi != null else null)
		lows.append(mi.mesh.get_aabb().position.y * 4.0 if mi != null and mi.mesh != null else 0.0)
		if n != null:
			n.free()
	var groups: Dictionary = {}    # "cell|model|district" -> Array of Transform3D
	var boxes: Dictionary = {}     # "cell|district" -> Array of Transform3D
	var bays: Array = MapPlan.parking_bays()
	for i in bays.size():
		var b: Dictionary = bays[i]
		if not bay_taken(i, String(b.get("kind", "kerb"))):
			continue
		var x := float(b["x"])
		var z := float(b["z"])
		var mdl := bay_model(i)
		if meshes[mdl] == null:
			continue
		var yaw := deg_to_rad(float(b["yaw"]))
		var y := MapPlan.surface_height(x, z)
		var cell := Vector2i(floori(x / PARK_CELL), floori(z / PARK_CELL))
		var dist := String(b.get("district", ""))
		var key := "%d|%d|%d|%s" % [cell.x, cell.y, mdl, dist]
		if not groups.has(key):
			groups[key] = []
		# (the model faces +Z; a bay's -Z is the way the traffic runs beside it)
		(groups[key] as Array).append(Transform3D(Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * 4.0), Vector3(x, y + PlanLanes.LIFT - float(lows[mdl]), z)))
		var bkey := "%d|%d|%s" % [cell.x, cell.y, dist]
		if not boxes.has(bkey):
			boxes[bkey] = []
		(boxes[bkey] as Array).append(Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y + 0.85, z)))
		parked_count += 1
	for key: String in groups:
		var parts := key.split("|")
		var centre := Vector3((float(parts[0]) + 0.5) * PARK_CELL, 0.0, (float(parts[1]) + 0.5) * PARK_CELL)
		var list: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[int(parts[2])]
		mm.instance_count = list.size()
		var sum_y := 0.0
		for xf: Transform3D in list:
			sum_y += xf.origin.y / float(list.size())
		centre.y = sum_y
		for k in list.size():
			var xf2: Transform3D = list[k]
			xf2.origin -= centre
			mm.set_instance_transform(k, xf2)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Parked_%s_%s_%s" % [parts[0], parts[1], parts[2]]
		mmi.multimesh = mm
		mmi.position = centre
		MapPlan.district_root(_parked, parts[3]).add_child(mmi)
		Props.set_vis_range(mmi, 230.0)
		parked_draws += (meshes[int(parts[2])] as Mesh).get_surface_count()
	# solid, like every car: one still body per cell of the map
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 1.5, 3.7)
	for bkey2: String in boxes:
		var bp := bkey2.split("|")
		var body := StaticBody3D.new()
		body.name = "ParkedSolid_%s_%s" % [bp[0], bp[1]]
		body.collision_layer = 1
		body.collision_mask = 0
		MapPlan.district_root(_parked, bp[2]).add_child(body)
		for xf3: Transform3D in boxes[bkey2]:
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = xf3
			body.add_child(cs)


## Rule checks (empty = pass): no parking bay lies in a traffic lane, every parked car stands in a bay.
static func selftest() -> Array:
	var bad: Array = []
	var bays: Array = MapPlan.parking_bays()
	if bays.size() < 500:
		bad.append("plan traffic: only %d parking bays in the plan" % bays.size())
	# a car in a bay (1.9 m wide, 3.8 m long) must keep clear of every lane by half a car's width and a hand
	var close := 0
	var worst := 99.0
	var grid: Dictionary = {}
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		for i in sg.pts.size():
			var key := _key(floori(sg.pts[i].x / 16.0), floori(sg.pts[i].y / 16.0))
			var gl: PackedInt32Array = grid.get(key, PackedInt32Array())
			if not gl.has(l):
				gl.append(l)
				grid[key] = gl
	for i in bays.size():
		var b: Dictionary = bays[i]
		var p := Vector2(float(b["x"]), float(b["z"]))
		var d := 99.0
		for ix in range(floori((p.x - 6.0) / 16.0), floori((p.x + 6.0) / 16.0) + 1):
			for iz in range(floori((p.y - 6.0) / 16.0), floori((p.y + 6.0) / 16.0) + 1):
				var cell: Variant = grid.get(_key(ix, iz))
				if cell == null:
					continue
				for l2: int in (cell as PackedInt32Array):
					var sg2: TrafficGraph.Seg = TrafficGraph.segs[l2]
					for k in sg2.pts.size() - 1:
						d = minf(d, Geometry2D.get_closest_point_to_segment(p, sg2.pts[k], sg2.pts[k + 1]).distance_to(p))
		worst = minf(worst, d)
		if d < 0.95 + 0.95 + 0.25:
			close += 1
	if close > 0:
		bad.append("plan traffic: %d parking bays are in the way of a traffic lane (nearest %.2f m from a lane's middle)" % [close, worst])
	return bad
