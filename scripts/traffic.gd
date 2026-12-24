class_name TrafficCar
extends AnimatableBody3D
## Townsfolk traffic that drives by rules, on the lane graph in traffic_graph.gd.
## - Every road has a lane each way. At a junction a driver picks straight / left / right and
##   follows a curve through it at turning speed; it only turns round at a real dead end.
## - Right of way: a car asks its junction for the curve it wants and only crosses the stop line
##   once it has been given it. Curves that cross are never given out at the same time; side roads
##   stop and give way to the through road; first come, first served otherwise.
## - Manners: smooth speeding up and braking, a safe gap to the car in front, slower in town and by
##   the plaza, brake lights, indicators, headlights at night.
## - Awareness: stops for players, vehicles, townsfolk, animals, trucks and police in its path.
## - Multiplayer: the host drives the cars; TrafficHub sends each player a small batch of
##   (car, lane, distance, speed) a few times a second and their game glides the cars along the lane.
## How many cars are out follows the in-game clock (quiet nights, rush hours); cars only appear or
## vanish where no player can see them.
## - Think slowly, move smoothly: a car's "brain" (look ahead, right of way, speed) takes a step a few
##   times a second - 20 near a player, 10 a little further, 4 far away - using the real time since its
##   last step, and the cars take turns so every physics tick does a small, even share. What is drawn
##   (the car's "Look" node) glides every picture between its last steps, a steady fraction of a second
##   behind the brain, so nothing stutters or jumps whatever the picture rate or physics tick rate.
##   The physics body is only switched on near a player; there it is moved in every physics tick.
## `routes` / `pos_on` are the older closed "racetrack" lanes: freight trucks, the heist and the
## police road map still use them, so they are kept exactly as they were.

const PlanTraffic := preload("res://scripts/mapplan/plan_traffic.gd")   # --- mape seat --- traffic on the new map
const LANE := 2.4
const MODELS := ["car_sedan", "car_hatchback", "car_stationwagon", "car_taxi", "car_sedan", "car_hatchback", "car_stationwagon", "car_police"]
const KK := "res://assets/models/cartoon/kaykit-city-builder-bits/%s.glb"
## In-game hour -> share of cars on the road: quiet nights, full roads in the two rush hours.
const LEVELS := [[0.0, 0.06], [5.0, 0.06], [6.5, 0.4], [7.5, 1.0], [9.0, 1.0], [10.0, 0.5], [12.0, 0.55],
	[13.5, 0.6], [15.5, 0.65], [16.5, 1.0], [18.5, 1.0], [19.5, 0.5], [21.0, 0.25], [23.0, 0.1], [24.0, 0.06]]
## Rush hours: [starts, full from, full until, over at, way]. way +1 = from the homes in toward downtown
## (people going to work), -1 = from downtown back out to the homes (going home).
const RUSH := [[7.0, 7.5, 9.0, 9.5, 1], [16.0, 16.5, 18.5, 19.0, -1]]
const RUSH_PULL := 1.8        # how strongly drivers pick the way toward (or away from) downtown at full rush
const MAX_CARS := 180         # performance budget: never more town cars than this (u8 car ids on the wire too)
## Deadlock breaker. A car that waits at a junction because the road it wants is full picks another way
## after REROUTE_T seconds. If cars still stand still for GRIDLOCK_T seconds, the one that waited
## longest (out of sight of every player) leaves the road - one car every few seconds, never a crowd.
const REROUTE_T := 9.0
const GRIDLOCK_T := 45.0
const LAST_RESORT_T := 150.0  # even next to a player (a car that has not moved for 2.5 minutes is a bug)
const SEE_DIST := 40.0
const UNJAM_GAP := 3.0        # seconds between two cars taken off the road by the breaker
const BRIDGE_SPEED := 6.5     # bridges are narrow: everybody slows down (this is where queues form)
const POP_DIST := 95.0     # cars only switch on/off this far from every player
const NEAR_DIST := 160.0   # cars this close to a player are driven every frame and watch the road
const CAR_LEN := 3.6
const HALF := 1.8          # centre to bumper
const GAP := 2.2           # bumper-to-bumper gap when standing in a queue
const ACCEL := 2.2
const BRAKE := 2.6         # comfortable braking (m/s2)
const HARD := 9.0          # emergency braking
const HEADWAY := 0.6       # seconds of extra gap per m/s
const LINE_STOP := 2.3     # a waiting car's centre stops this far before the end of its lane
const TOWN_SPEED := 8.5
const PLAZA_SPEED := 6.5
const METRES_PER_CAR := 66.0
const GIVE_WAY_SIDE := 12.0   # seconds a side-road car lets the main road go first before it takes its turn
const GIVE_WAY_LEFT := 8.0    # same for a car turning left across oncoming traffic
# how often things are worked out (seconds; all by the clock, never by counting physics ticks)
const THINK_NEAR := 0.067     # a car's brain step within NEAR_THINK m of a player (15 a second)
const THINK_MID := 0.2        # ... within NEAR_DIST (5 a second)
const THINK_FAR := 0.4        # ... within FAR_THINK (2.5 a second)
const THINK_AWAY := 0.5       # ... anywhere else (2 a second); a car standing in a queue away from players
                              #     also steps half as often (up to this): it starts off a moment later
const NEAR_THINK := 60.0
const FAR_THINK := 320.0
const SOLID_DIST := 40.0      # cars this close to a player are solid (physics body on, moved every tick)
const VIS_FULL := 120.0       # cars this close to the camera glide every picture ...
const VIS_HALF := 280.0       # ... every other picture up to here; further away (not drawn) only at their steps
const LAG_RATE := 0.15        # how fast the picture's delay follows a change of step rate (s per s)
const HIST := 12              # brain steps kept for the glide (covers the longest delay at the fastest steps)
const SCAN_EVERY := 0.1       # players, vehicles and trucks in the road: looked up 10 times a second
const WALK_EVERY := 0.5       # walkers and animals: sorted into a coarse grid twice a second
const CELL := 64.0            # obstacle / walker grid cell (m)
const GRID_N := 128           # the occupancy table covers GRID_N x GRID_N cells around the middle of the map
const WHEEL_HZ := 240.0       # the step schedule: slots of 1/240 s ...
const WHEEL := 256            # ... in a ring of this many (a bit over a second ahead)
const GRANT_EVERY := 0.1      # junctions near a player hand out right of way 10 times a second ...
const GRANT_FAR := 0.5        # ... the others twice a second (a few junctions per tick, in turn)
const MANAGE_EVERY := 1.0     # every car is checked for leaving / joining once a second (a few per tick)

static var routes: Array = []     # [{pts: PackedVector3Array (y unused), cum: PackedFloat32Array, total, speed}]
static var cars: Array = []
static var level_override := -1.0   # tests: force the traffic level (0..1)
static var fast := false            # soak test: drive every car at full rate, no drawing
static var obstacles: Array = []    # [pos: Vector3, radius, vel: Vector3, kind (0 player, 1 vehicle, 2 npc car, 3 walker), node]
static var stat_respawns := 0
static var stat_reroutes := 0     # deadlock breaker, step 1: took another way at a full junction exit
static var stat_unjams := 0       # deadlock breaker, step 2: cars taken off a frozen jam
static var breaker := true        # tests: false = no deadlock breaker (to show the gridlock it prevents)
static var rush_override := NAN   # tests: force the rush (-1..1)
static var _rush_now := 0.0       # +1 full morning rush (in to downtown) .. -1 full evening rush (out)
static var _town := Vector2.ZERO  # downtown: where the morning rush goes and the evening rush leaves
static var _unjam_at := -1.0e9
static var _sim_t := 0.0
static var _honk_t := -1.0e9
static var zebras: Array = []     # [stripes Rect2, waiting area Rect2] of every zebra crossing
static var _zebra_on: Array = []  # stripes (grown a little) of the zebra crossings somebody is on or waiting at
static var _bridges: Array = []   # Vector2 of every bridge
static var _stop_back := PackedFloat32Array()   # per lane: where a waiting car's centre stops (metres before the lane end)
static var _homes: Array = []     # Vector2: middle of every neighbourhood (where the evening rush goes)
static var _rng := RandomNumberGenerator.new()
static var _tree: SceneTree
static var rate_override := 0.0       # tests: every car takes this many brain steps a second (0 = by distance)
static var test_obstacles: Array = [] # tests: obstacles that are always there (same layout as `obstacles`)
static var always_full := false       # tests: keep every car's glide history (as if a player were near)
static var _tick_len := 1.0 / 60.0    # length of the last physics tick (s)
static var _ply := PackedVector3Array()   # where the players are (refreshed every tick)
static var _cam := Vector3.ZERO           # where the camera is (refreshed every picture)
static var _cam_ok := false
static var _pic := 0
static var _scan_t := 0.0
static var _ply_t := 0.0
static var _mg_t := 0.0
static var _mg_i := 0
static var _mg_lv := 0.0
static var _mg_night := false
static var _light_t := 0.0            # the light clock for this round of junction grants
static var _npc_obs: Array = []       # the trucks and police cars in `obstacles` (junctions wait for them)
static var _npc_p := PackedVector2Array()   # ... where they are (flat)
static var _zebra_box := Rect2()      # all zebra waiting areas together (a quick first test)
static var _walk_t := 0.05            # (half a scan apart from the obstacle scan)
static var _light_tt := 0.0
static var _wgrid: Dictionary = {}    # grid cell -> [[node, radius], ...] (read live when a car looks)
static var _veh_size: Dictionary = {} # vehicle -> Vector2(length, half width) (they never change)
static var _horn_stream: AudioStream
static var _wheel: Array = []             # slot % WHEEL -> Array of cars whose next step falls in that slot
static var _wheel_at := 0                 # the next slot (counted from the start) to work through
static var _occ := PackedByteArray()      # per grid cell: 1 = moving obstacles, 2 = walkers, 4 = parked vehicles (0 = skip)
static var _occ_obs := PackedInt32Array() # cells marked 1 last scan (to clear them)
static var _occ_walk := PackedInt32Array()
static var _occ_slow := PackedInt32Array()
static var _slow_obs: Array = []          # parked vehicles (same layout as `obstacles`): refreshed once a second,
static var _sgrid: Dictionary = {}        # or at once when one of them starts to move
static var _slow_has: Dictionary = {}
static var _slow_age := 99.0
static var _solids: Array[TrafficCar] = []    # cars with their physics body on
static var _gliding: Array[TrafficCar] = []   # cars the picture still has to glide
static var _jnear := PackedInt32Array()   # junctions within NEAR_DIST of a player (refreshed twice a second)
static var _jnear_t := 0.0
static var _jcur := 0                     # far junctions take turns: the next one
static var _jacc := 0.0
static var _jncur := 0                    # near junctions take turns too
static var _jnacc := 0.0
static var _ogrid: Dictionary = {}        # grid cell -> the `obstacles` in it
static var _folk: Node
static var _animals: Node
static var _brake_mesh: Mesh
static var _blink_mesh: Mesh
static var _brake_mat: Material
static var _blink_mat: Material
static var _head_mesh: Mesh
static var _head_mat: Material
static var _lamp_meshes: Dictionary = {}   # car model -> [headlights, brake lights, left indicators, right indicators]
static var _boxes: Dictionary = {}   # car model -> body box (see _measure)
static var _lows: Dictionary = {}    # car model -> lowest point of its tyres below the model's own origin
static var ground_fix := true        # false = the old placement (for the before/after pictures only)
# --- mape seat --- the new map (MapPlan.on()): the traffic lives round the players (scripts/mapplan/plan_traffic.gd)
static var test_players := PackedVector3Array()   # tests and the soak: stand-in players (the cars live round them)
static var hour_override := -1.0     # tests: force the in-game hour (0..24)
static var stat_left := 0            # cars that left the road because every player was far away
const RING_PATIENCE := 9.0           # --- mape seat --- seconds a car on a roundabout's arm waits before the circle lets it in
static var stat_parks := 0           # cars that pulled into a kerb bay
static var stat_pullouts := 0        # cars that pulled out of one
static var _fill := false            # a town a player has just arrived in is nearly empty: new cars may start nearer
# --- end mape seat ---

var id := 0
var want := 0.5        # this car is out when the traffic level >= want
var active := false
var vel := Vector3.ZERO
var seg := 0           # lane or junction curve we are on (TrafficGraph.segs)
var s := 0.0           # metres along it (car centre)
var v := 0.0           # speed (m/s)
var nxt := -1          # the junction curve we will take at the end of this lane
var temper := 1.0      # this driver's pace (x speed limit)
var braking := false
var blink := 0         # indicator: -1 left, 1 right
var wait := 0.0        # seconds standing still
var honks := 0         # counts up each time the horn is used (clients beep when it changes)
var _res := -1         # junction we have been given
var _leaving := -1     # junction we still occupy the exit of
var _asked := -1       # junction we are queued at
var _ask_t := 0.0
var _hold_t := 0.0
var _cap := 99.0       # speed cap of the area (town / plaza)
var _obs_gap := INF    # free metres to the nearest thing in our path
var _obs_v := 0.0
var _obs_kind := -1
var _brake_t := 0.0
var _fwd := Vector3.FORWARD
var odo := 0.0         # metres driven (tests)
# stepping and gliding
var _t_last := 0.0     # traffic clock at this car's last brain step
var _t_next := 0.0     # its next step is due then
var _h := THINK_FAR    # seconds between its steps right now
var _lag := THINK_FAR + 0.02   # how far behind its newest step the picture runs (always a bit more than _h)
var _ply_d2 := INF     # squared distance to the nearest player at the last step
var _cap_t := 0.0
var _ht := PackedFloat64Array()    # glide history: when ...
var _hx: Array[Transform3D] = []   # ... and where (newest at _hi)
var _hi := 0
var _hn := 0
var _moved_t := -1.0e9 # time of the newest step that moved the car
var _still := false    # the picture already shows the newest place: nothing to glide until the car moves
var _body_still := false
var _solid := false    # physics body on (a player is near)
var _vis_k := 2        # 0 = glide every picture, 1 = every other picture, 2 = only placed at its steps
var _in_glide := false # in _gliding
var _stale := false    # far from everybody: only the body's position follows the brain (no glide history)
var _lamp_bits := -1   # which lamps are lit (only touched when that changes)
var _lights_on := false
var _slot := -1        # the schedule slot this car waits in (-1 = none)
var _far_looks := 0
var _vis: Node3D       # what is drawn (model, lamps, horn); the body itself only holds the collision box
var _model: Node3D
var kind := ""         # which car model
var _low := 0.0        # lowest point of the tyres compared with this node's origin (negative = below)
var _shape: CollisionShape3D
var _lights: Node3D
var _brakes: Node3D
var _blink_l: Node3D
var _blink_r: Node3D
var _horn: AudioStreamPlayer3D
var _honked := false
var _reroute_at := 0.0
var _at_red := false    # waiting for a red light (or behind a car that is): a normal wait, not a jam
var _impatient := 99.0  # seconds of standing in a queue before this driver hits the horn (99 = never)
# client side (cars are driven by the host; we glide along the lane between its messages)
var _net_age := 99.0
var _net_err := Vector3.ZERO   # (rare) a correction that is not along our lane, slid away slowly
var _net_honks := -1
var _host_v := 0.0     # the speed the host last told us
var _err_s := 0.0      # metres along the lane the host has the car ahead of us (+) or behind (-)
var _err_slow := false # a big correction in view: bleed it in more slowly
var _corr_v := 0.0     # the extra speed we drive with right now to take up _err_s (changes gently)
var _goal := -1        # --- mape seat --- roundabout: the lane we mean to leave it by
var _park := 0         # --- mape seat --- 0 driving, 1 on the way into a kerb bay, 2 standing in it, 3 pulling out
var _bay := -1         # the bay (PlanTraffic.dyn_*)
var _park_t := 0.0     # seconds still to stand in the bay
var _park_lane := -1   # the lane on which this car last decided whether to park
var _park_want := false   # it means to park on this lane, in the first free bay it can still pull into


# ======================================================================== setup
static func spawn_all(parent: Node3D) -> void:
	# --- mape seat --- new map: the lanes first (the truck routes run along them), then the tables of where traffic is
	if MapPlan.on():
		TrafficGraph.build()
		PlanTraffic.prepare()
		PlanTraffic.reset_bays()
	# --- end mape seat ---
	_build_routes()
	if not MapPlan.on():
		TrafficGraph.build()
	cars.clear()
	obstacles.clear()
	_tree = parent.get_tree()
	_folk = parent.get_parent().get_node_or_null("Townsfolk")
	_animals = null
	_rng.seed = 4242
	_sim_t = 0.0
	_unjam_at = -1.0e9
	_scan_t = 0.0
	_mg_t = 0.0
	_mg_i = 0
	_npc_obs.clear()
	_zebra_on.clear()
	_walk_t = 0.05
	_light_tt = 0.0
	_wgrid = {}
	_veh_size.clear()
	_cam_ok = false
	_wheel.clear()
	for k in WHEEL:
		_wheel.append([])
	_wheel_at = 0
	_occ = PackedByteArray()
	_occ.resize(GRID_N * GRID_N)
	_occ.fill(0)
	_occ_obs = PackedInt32Array()
	_occ_walk = PackedInt32Array()
	_occ_slow = PackedInt32Array()
	_solids.clear()
	_gliding.clear()
	_jnear = PackedInt32Array()
	_jnear_t = 0.0
	_jcur = 0
	_jacc = 0.0
	_jncur = 0
	_jnacc = 0.0
	_ogrid = {}
	_slow_obs.clear()
	_sgrid = {}
	_slow_has.clear()
	_slow_age = 99.0
	_refresh_players()
	if _horn_stream == null and ResourceLoader.exists("res://assets/audio/sfx/car_horn.wav"):
		_horn_stream = load("res://assets/audio/sfx/car_horn.wav")
	_town = downtown()
	_homes = homes()
	_build_zebras()
	TrafficLights.pick()
	_bridges.clear()
	if RiversExt.ON and not MapPlan.on():
		for c in RiversExt.crossings():
			_bridges.append((c as Dictionary)["pos"])
	_update_rush()
	var paved := 0.0
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		paved += sg.length * (1.0 if sg.prio > 0 else 0.25)
	var n := clampi(int(round(paved / METRES_PER_CAR)), 4, MAX_CARS)
	var wants: Array = []
	for k in n:
		wants.append(0.04 + 0.95 * (float(k) + 0.5) / float(n))
	for k in range(n - 1, 0, -1):
		var j := _rng.randi() % (k + 1)
		var tmp: float = wants[k]
		wants[k] = wants[j]
		wants[j] = tmp
	for k in n:
		var c := TrafficCar.new()
		c.id = k
		c.want = wants[k]
		c.temper = _rng.randf_range(0.88, 1.06)
		c.name = "Traffic%d" % k
		parent.add_child(c)
		c._build(MODELS[(k * 5 + k / 8) % MODELS.size()])
		cars.append(c)
	_find_stop_lines()
	TrafficLights.spawn(parent)
	var hub := TrafficHub.new()
	hub.name = "TrafficNet"
	parent.add_child(hub)
	if Net.is_host():
		_manage(true)
	print("[traffic] %d cars on the lane graph (%d out now)" % [cars.size(), active_count()])


static func active_count() -> int:
	var n := 0
	for c in cars:
		if (c as TrafficCar).active:
			n += 1
	return n


static func _build_routes() -> void:
	routes.clear()
	if MapPlan.on():   # --- mape seat --- new map: closed drives along the real lanes
		routes = PlanTraffic.routes()
		return
	# the loop road: two closed lanes, one each way
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 128:
		var t := float(i) / 128.0 * TAU
		var p := MapBuilder.loop_point(t)
		var p2 := MapBuilder.loop_point(t + 0.01)
		var f := (p2 - p).normalized()
		var right := Vector2(-f.y, f.x)
		outer.append(p + right * LANE)
		inner.append(p - right * LANE)
	var rev := PackedVector2Array()
	for i in range(inner.size() - 1, -1, -1):
		rev.append(inner[i])
	_add_route(outer, 12.0, 55.0)
	_add_route(rev, 11.0, 70.0)
	# main street (ranch gate -> town -> east end)
	_add_road([Vector2(MapBuilder.MAIN_FROM + 6.0, 0), Vector2(MapBuilder.MAIN_TO - 4.0, 0)], 13.0, 60.0)
	# side roads: paved ones get cars, long dirt roads get the odd truck
	for sr in TrafficGraph.side_roads():
		var pts: Array = sr[0]
		var surf: String = sr[2]
		var length := 0.0
		for i in pts.size() - 1:
			length += (pts[i] as Vector2).distance_to(pts[i + 1])
		if surf == "asphalt" and length >= 40.0:
			var fast_road := length > 250.0
			_add_road(pts, 12.5 if fast_road else 9.0, 60.0 if fast_road else 85.0)
		elif surf == "dirt" and length >= 200.0:
			_add_road(pts, 8.0, 260.0, "car_stationwagon")


## Open road -> closed track: right lane out, U-turn, other lane back, U-turn.
static func _add_road(pts: Array, spd: float, spacing: float, model: String = "") -> void:
	var fwd_lane := PackedVector2Array()
	var back_lane := PackedVector2Array()
	for i in pts.size():
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var f := (b - a).normalized()
		var right := Vector2(-f.y, f.x)
		fwd_lane.append((pts[i] as Vector2) + right * LANE)
		back_lane.append((pts[i] as Vector2) - right * LANE)
	var track := PackedVector2Array(fwd_lane)
	var end_dir := ((pts[pts.size() - 1] as Vector2) - (pts[pts.size() - 2] as Vector2)).normalized()
	_uturn(track, pts[pts.size() - 1], end_dir)
	for i in range(back_lane.size() - 1, -1, -1):
		track.append(back_lane[i])
	var start_dir := ((pts[0] as Vector2) - (pts[1] as Vector2)).normalized()
	_uturn(track, pts[0], start_dir)
	_add_route(track, spd, spacing, model)


## Half circle around `c`, bulging toward `dir`, from the right lane to the left lane.
static func _uturn(track: PackedVector2Array, c: Vector2, dir: Vector2) -> void:
	var right := Vector2(-dir.y, dir.x)
	for k in range(1, 8):
		var a := float(k) / 8.0 * PI
		track.append(c + right * cos(a) * LANE + dir * sin(a) * LANE * 1.6)


static func _add_route(track: PackedVector2Array, spd: float, spacing: float, model: String = "") -> void:
	var cum := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var total := 0.0
	for i in track.size():
		cum.append(total)
		ys.append(MapBuilder.height(track[i].x, track[i].y))  # cached: height() is not cheap
		total += track[i].distance_to(track[(i + 1) % track.size()])
	var rt := {"pts": track, "cum": cum, "ys": ys, "total": total, "speed": spd, "spacing": spacing}
	if model != "":
		rt["model"] = model
	routes.append(rt)


## Point on route r at distance s (shared with the cargo trucks).
static func pos_on(r: int, s: float) -> Vector3:
	var rt: Dictionary = routes[r]
	var total: float = rt.total
	s = fposmod(s, total)
	var cum: PackedFloat32Array = rt.cum
	var pts: PackedVector2Array = rt.pts
	var ys: PackedFloat32Array = rt.ys
	var i := clampi(cum.bsearch(s, true) - 1, 0, pts.size() - 1)
	var j := (i + 1) % pts.size()
	var seg := pts[i].distance_to(pts[j])
	var f := (s - cum[i]) / seg if seg > 0.001 else 0.0
	var p := pts[i].lerp(pts[j], f)
	return Vector3(p.x, lerpf(ys[i], ys[j], f), p.y)


func _build(model: String) -> void:
	collision_layer = 4
	collision_mask = 0
	# moved by our own code (only near players, see _place_body); we glide the picture ourselves
	sync_to_physics = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ht.resize(HIST)
	_hx.resize(HIST)
	_vis = Node3D.new()
	_vis.name = "Look"
	_vis.top_level = true
	_vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_vis)
	_model = Props.load_model(KK % model, 4.0, 0.0)
	if _model == null:
		_model = Props.kenney("car-kit", "sedan", Vehicle.MODEL_SCALE, 0.0)
	if _model:
		_model.rotation.y = PI
		_vis.add_child(_model)
		if MapPlan.on():   # --- mape seat --- new cars start further off than any PC draws a car
			Props.set_vis_range(_model, 235.0, false)
		else:
			Props.set_vis_range(_model, 260.0)
		# wheels are tiny: stop drawing them early (4 draw calls per car saved at range)
		for mi in Toon._all_meshes(_model):
			if String(mi.name).contains("wheel"):
				(mi as GeometryInstance3D).visibility_range_end = 110.0
				(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.9, 1.5, 3.6)
	_shape.shape = bs
	_shape.position = Vector3(0, 0.85, 0)
	add_child(_shape)
	# headlights, switched on at night
	var box := _measure(model)
	kind = model
	_low = float(_lows.get(model, 0.0))
	var hw := box.size.x * 0.5
	var lamp_y := box.position.y + 0.42  # between bumper and bonnet, whatever the model
	var front := box.position.z
	var rear := box.end.z
	# headlights (switched on at night), brake lights (rear, red) and indicators (the four corners, orange):
	# each pair of lamps is one mesh, made once per car model and shared, only shown when lit. (Few nodes
	# per car: the car's picture is moved every frame.)
	if _brake_mesh == null:
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		sm.radial_segments = 8
		sm.rings = 4
		_head_mesh = sm
		_head_mat = Toon.mat(Color("#fff3c4"), 0.0, 3.0)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.16, 0.08)
		_brake_mesh = bm
		var im := BoxMesh.new()
		im.size = Vector3(0.12, 0.1, 0.12)
		_blink_mesh = im
		_brake_mat = Toon.mat(Color("#ff2a1a"), 0.0, 3.5)
		_blink_mat = Toon.mat(Color("#ffab1a"), 0.0, 4.0)
	var lm: Array = _lamp_meshes.get(model, [])
	if lm.is_empty():
		lm = [_pair(_head_mesh, Vector3(-hw * 0.62, lamp_y, front + 0.08), Vector3(hw * 0.62, lamp_y, front + 0.08)),
			_pair(_brake_mesh, Vector3(-hw * 0.68, lamp_y + 0.03, rear), Vector3(hw * 0.68, lamp_y + 0.03, rear)),
			_pair(_blink_mesh, Vector3(-hw + 0.06, lamp_y, front + 0.07), Vector3(-hw + 0.06, lamp_y, rear - 0.07)),
			_pair(_blink_mesh, Vector3(hw - 0.06, lamp_y, front + 0.07), Vector3(hw - 0.06, lamp_y, rear - 0.07))]
		_lamp_meshes[model] = lm
	var heads := _lamp(lm[0], _head_mat, Vector3.ZERO)
	heads.visibility_range_end = 200.0
	_lights = heads
	_brakes = _lamp(lm[1], _brake_mat, Vector3.ZERO)
	_blink_l = _lamp(lm[2], _blink_mat, Vector3.ZERO)
	_blink_r = _lamp(lm[3], _blink_mat, Vector3.ZERO)
	for n: Node3D in [_lights, _brakes, _blink_l, _blink_r]:
		n.visible = false
		_vis.add_child(n)
	add_to_group("traffic")
	_set_active(false)


## The body of this car model (without wheels) as a box in the car's own space, so lamps sit on the
## bodywork whatever the model.
func _measure(model: String) -> AABB:
	if _boxes.has(model):
		return _boxes[model]
	var box := AABB(Vector3(-0.8, 0.2, -1.7), Vector3(1.6, 1.2, 3.4))
	var first := true
	var low := INF
	if _model:
		for x in Toon._all_meshes(_model):
			var mi: MeshInstance3D = x
			if mi.mesh == null:
				continue
			var xf := Transform3D.IDENTITY
			var n: Node3D = mi
			while n != null and n != self:
				xf = n.transform * xf
				n = n.get_parent() as Node3D
			var b: AABB = xf * mi.mesh.get_aabb()
			low = minf(low, b.position.y)  # tyres included: this is what has to stand on the road
			if String(mi.name).contains("wheel"):
				continue
			box = b if first else box.merge(b)
			first = false
	_boxes[model] = box
	_lows[model] = low if low != INF else 0.0
	return box


## Two copies of a lamp mesh, at `a` and `b`, as one mesh.
static func _pair(mesh: Mesh, a: Vector3, b: Vector3) -> Mesh:
	var st := SurfaceTool.new()
	st.append_from(mesh, 0, Transform3D(Basis(), a))
	st.append_from(mesh, 0, Transform3D(Basis(), b))
	return st.commit()


func _lamp(mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 140.0
	return mi


# ======================================================================== time of day
static func level() -> float:
	if level_override >= 0.0:
		return level_override
	return level_at(hour())


static func hour() -> float:
	if hour_override >= 0.0:
		return hour_override
	return fmod(Game.minutes / 60.0, 24.0) if Game.active else 12.0


## Share of cars on the road at in-game hour h (0..24).
static func level_at(h: float) -> float:
	h = fposmod(h, 24.0)
	for i in LEVELS.size() - 1:
		var a: Array = LEVELS[i]
		var b: Array = LEVELS[i + 1]
		if h >= float(a[0]) and h <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (h - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])))
	return 0.1


## Rush at in-game hour h: 0 = none, up to +1 = morning (toward downtown), down to -1 = evening (out).
static func rush_at(h: float) -> float:
	h = fposmod(h, 24.0)
	for r in RUSH:
		var a: Array = r
		if h > float(a[0]) and h < float(a[3]):
			var k := 1.0
			if h < float(a[1]):
				k = smoothstep(float(a[0]), float(a[1]), h)
			elif h > float(a[2]):
				k = 1.0 - smoothstep(float(a[2]), float(a[3]), h)
			return k * float(a[4])
	return 0.0


static func _update_rush() -> void:
	_rush_now = rush_override if not is_nan(rush_override) else rush_at(hour())


## Where people live: the old suburbs plus the new neighbourhoods of the homes seat.
static func homes() -> Array:
	if MapPlan.on():   # --- mape seat ---
		return PlanTraffic.homes()
	var out: Array = [Vector2(20, -210), Vector2(40, 220), Vector2(0, 52)]
	if HomesExt.ON:
		for r in HomesExt.flat_rects():
			out.append((r as Rect2).get_center())
	return out


static func _home_dist(q: Vector2) -> float:
	var d := INF
	for h in _homes:
		d = minf(d, q.distance_to(h))
	return d


## Downtown: New Evergreen when the city is built, the old town plaza otherwise.
static func downtown() -> Vector2:
	if MapPlan.on():   # --- mape seat ---
		return PlanTraffic.town()
	if CityExt.ON:
		return CityPlan.ZONE.get_center()
	return Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)


## The zebra crossings of New Evergreen (same places city_build.gd paints them).
static func _build_zebras() -> void:
	zebras.clear()
	_zebra_box = Rect2()
	if not CityExt.ON or MapPlan.on():   # (new map: the plan's crossings, see PlanTraffic)
		return
	var hw := CityPlan.AVE_W * 0.5
	var hc := CityPlan.CROSS_W * 0.5
	var hr := CityPlan.RIVER_W * 0.5
	var hg := CityPlan.GATE_W * 0.5
	for x: float in CityPlan.CROSS_X:
		_zebra(Vector2(x - hc - 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
		_zebra(Vector2(x + hc + 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
		_zebra(Vector2(x, CityPlan.AVE_Z - hw - 2.4), false, CityPlan.CROSS_W)
		_zebra(Vector2(x, CityPlan.AVE_Z + hw + 2.4), false, CityPlan.CROSS_W)
		_zebra(Vector2(x, CityPlan.RIVER_Z + hr + 2.4), false, CityPlan.CROSS_W)
		if x < 300.0:
			_zebra(Vector2(x + hc + 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	_zebra(Vector2(CityPlan.GATE_X - hg - 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
	_zebra(Vector2(CityPlan.GATE_X + hg + 2.4, CityPlan.AVE_Z), true, CityPlan.AVE_W)
	_zebra(Vector2(CityPlan.GATE_X, CityPlan.AVE_Z - hw - 2.4), false, CityPlan.GATE_W)
	_zebra(Vector2(CityPlan.GATE_X, CityPlan.RIVER_Z - hr - 2.4), false, CityPlan.GATE_W)
	_zebra(Vector2(CityPlan.GATE_X - hg - 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	_zebra(Vector2(CityPlan.GATE_X + hg + 2.4, CityPlan.RIVER_Z), true, CityPlan.RIVER_W)
	_zebra_box = ((zebras[0] as Array)[1] as Rect2)
	for z in zebras:
		_zebra_box = _zebra_box.merge((z as Array)[1] as Rect2)


## Where a car waiting at the end of each lane stops: LINE_STOP, or further back when a zebra crossing lies
## just before the junction - a waiting car never stands on the stripes or in the junction box.
static var _stops_for := -1   # --- mape seat --- new map: the lane graph the stop lines were found for (it never changes)


static func _find_stop_lines() -> void:
	if MapPlan.on() and TrafficGraph.plan_graph and _stops_for == TrafficGraph.segs.size() and _stop_back.size() == TrafficGraph.lanes:
		return
	_stops_for = TrafficGraph.segs.size() if MapPlan.on() else -1
	_stop_back = PackedFloat32Array()
	_stop_back.resize(TrafficGraph.lanes)
	var plan := MapPlan.on()   # --- mape seat --- new map: the plan's crossings lie up to 13 m before the junction
	for l in TrafficGraph.lanes:
		var L := (TrafficGraph.segs[l] as TrafficGraph.Seg).length
		var far := -1.0
		var d := 0.0
		while d <= (14.0 if plan else 7.0) and d < L - 4.0:
			var p := TrafficGraph.pos(l, L - d)
			if plan:
				if PlanTraffic.zebra_at(p.x, p.z, 0.3) >= 0:
					far = d
			for z in zebras:
				if ((z as Array)[0] as Rect2).grow(0.3).has_point(Vector2(p.x, p.z)):
					far = d
			d += 0.25
		_stop_back[l] = LINE_STOP if far < 0.0 else maxf(LINE_STOP, far + 0.5 + HALF)
		if plan:
			_stop_back[l] = _stop_clear(l, _stop_back[l])


## --- mape seat --- New map: a car waiting at the end of `lane` must stand clear of every car driving the junction's
## other curves (on a roundabout the curve from the arm on to the circle passes close in front of the piece of circle
## before it; at a narrow T a car finishing its turn swings past the waiting car's nose). Moves the stop back half a
## metre at a time until a car following any other curve, looked at every 0.6 m, never overlaps the waiting car.
static func _stop_clear(lane: int, back: float) -> float:
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
	if j.ins.size() < 2:
		return back
	var end := sg.pts[sg.pts.size() - 1]
	var poses: Array = []    # [centre, heading] of a car on the other curves, every 0.6 m
	for cn in j.conns:
		var cs: TrafficGraph.Seg = TrafficGraph.segs[cn]
		if cs.pts[0].distance_to(end) <= 0.1:
			continue
		# along the curve to its very end, and on into the first metres of the lane after it (the car's tail is still
		# swinging round there)
		var d := 0.0
		var ln: int = cs.nexts[0]
		while d <= cs.length + 4.0:
			var on := cn if d <= cs.length else ln
			var dd := d if d <= cs.length else d - cs.length
			var p := TrafficGraph.pos(on, dd)
			var a := TrafficGraph.pos(on, dd + 1.6) - TrafficGraph.pos(on, dd - 1.6)
			poses.append([Vector2(p.x, p.z), Vector2(a.x, a.z).normalized()])
			d = minf(d + 0.6, cs.length) if d < cs.length and d + 0.6 > cs.length else d + 0.6
	while back < sg.length - 4.0:
		var s := sg.length - back
		var p := TrafficGraph.pos(lane, s)
		var dd := TrafficGraph.dir(lane, s)
		var c := Vector2(p.x, p.z)
		var f := Vector2(dd.x, dd.z)
		var hit := false
		for q: Array in poses:
			var qc: Vector2 = q[0]
			if qc.distance_squared_to(c) < 30.0 and _box_hit(c, f, qc, q[1]):
				hit = true
				break
		if not hit:
			return back
		back += 0.5
	return back


## Two cars (centre, unit heading) touch: half length 1.75 m, half width 0.88 m (a little more than TrafficHub.count_overlaps).
static func _box_hit(pa: Vector2, fa: Vector2, pb: Vector2, fb: Vector2) -> bool:
	var d := pb - pa
	var ra_ := Vector2(-fa.y, fa.x)
	var rb_ := Vector2(-fb.y, fb.x)
	for axis: Vector2 in [fa, ra_, fb, rb_]:
		var ra := 1.75 * absf(fa.dot(axis)) + 0.88 * absf(ra_.dot(axis))
		var rb := 1.75 * absf(fb.dot(axis)) + 0.88 * absf(rb_.dot(axis))
		if absf(d.dot(axis)) > ra + rb:
			return false
	return true


static func line_stop(lane: int) -> float:
	return _stop_back[lane] if lane >= 0 and lane < _stop_back.size() and _stop_back[lane] > 0.0 else LINE_STOP


## along_x = the road being crossed runs east-west (people walk north-south over it).
static func _zebra(at: Vector2, along_x: bool, road_w: float) -> void:
	var stripes: Rect2
	var waiting: Rect2
	if along_x:
		stripes = Rect2(at.x - 1.5, at.y - road_w * 0.5, 3.0, road_w)
		waiting = Rect2(at.x - 2.2, at.y - road_w * 0.5 - 2.2, 4.4, road_w + 4.4)
	else:
		stripes = Rect2(at.x - road_w * 0.5, at.y - 1.5, road_w, 3.0)
		waiting = Rect2(at.x - road_w * 0.5 - 2.2, at.y - 2.2, road_w + 4.4, 4.4)
	zebras.append([stripes, waiting])


func _set_active(on: bool) -> void:
	active = on
	visible = on
	if not on:
		_slot = -1
		_set_solid(false)
		vel = Vector3.ZERO
		v = 0.0
		braking = false
		blink = 0
		if _brakes:
			_brakes.visible = false
			_blink_l.visible = false
			_blink_r.visible = false
			_lamp_bits = 0


## Physics body on (near a player: solid, moved every tick) or off (nobody can touch it).
func _set_solid(on: bool) -> void:
	if on != _solid:
		if on:
			_solids.append(self)
		else:
			_solids.erase(self)
	_solid = on
	_body_still = false
	if _shape:
		_shape.disabled = not on


## Book this car's next step (a slot of 1/240 s; the slot's tick may take it up to that much early).
func _set_next(t: float) -> void:
	_t_next = t
	if not active or _wheel.is_empty():
		_slot = -1
		return
	var sl := clampi(floori(t * WHEEL_HZ), _wheel_at + 1, _wheel_at + WHEEL - 1)
	_slot = sl
	(_wheel[sl % WHEEL] as Array).append(self)


## Work through the schedule up to `due`: every car booked in a slot that has come takes its step.
## `glide` = clients (glide steps instead of brain steps).
static func _run_wheel(now: float, delta: float, glide: bool) -> void:
	if _wheel.is_empty():
		return
	var last := floori((now + delta * 0.5) * WHEEL_HZ)
	if last - _wheel_at >= WHEEL:
		# the clock jumped (a fast-forward): book every car again from now
		for k in WHEEL:
			_wheel[k] = []
		_wheel_at = last
		for x in cars:
			var c: TrafficCar = x
			if c.active:
				c._set_next(now + c._h * fposmod(float(c.id) * 0.618, 1.0))
		return
	while _wheel_at <= last:
		var k := _wheel_at % WHEEL
		var bucket: Array = _wheel[k]
		if not bucket.is_empty():
			_wheel[k] = []
			for x in bucket:
				var c: TrafficCar = x
				if c._slot == _wheel_at and c.active:
					if glide:
						c._glide_step(now, delta)
					else:
						c._think(now, delta)
		_wheel_at += 1


## The picture has something to glide for this car (it moved and the camera is near enough).
func _want_glide() -> void:
	if not _in_glide and not _still and _vis_k < 2 and active:
		_in_glide = true
		_gliding.append(self)


static func _near_any_player(at: Vector3, dist: float) -> bool:
	var d2 := dist * dist
	for p in _ply:
		if p.distance_squared_to(at) < d2:
			return true
	return false


## Squared distance to the nearest player (INF when nobody is about).
static func _player_d2(at: Vector3) -> float:
	var best := INF
	for p in _ply:
		best = minf(best, p.distance_squared_to(at))
	return best


## Where the players are: read once per tick for every car.
static func _refresh_players() -> void:
	_ply.resize(0)
	if not test_players.is_empty():   # --- mape seat --- tests and the soak
		_ply.append_array(test_players)
		return
	if _tree == null:
		return
	for n in _tree.get_nodes_in_group("players"):
		_ply.append((n as Node3D).global_position)


func net_velocity() -> Vector3:
	return vel


# ======================================================================== the simulation (host)
static var stat_thinks := 0      # bench: car brain steps
static var stat_vis := 0         # bench: car pictures moved on screen
static var stat_bodies := 0      # bench: physics bodies moved
static var profile_parts := false
static var part_us := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])   # scan, junctions, car steps, bodies, who is out | pace, look, drive, show, after
static var part_n := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])


static func bench_reset() -> void:
	stat_thinks = 0
	stat_vis = 0
	stat_bodies = 0


static func bench_text(secs: float) -> String:
	var solid := 0
	var every := 0
	for x in cars:
		var c: TrafficCar = x
		if c.active:
			solid += 1 if c._solid else 0
			every += 1 if c._vis_k == 0 else 0
	return "%.0f car steps a second, %.0f car pictures moved a second, %.0f bodies moved a second, %d solid, %d glide every picture" % [
		float(stat_thinks) / secs, float(stat_vis) / secs, float(stat_bodies) / secs, solid, every]


## One step of `dt` seconds for every car at once: the tests, the soak test and the picture tours'
## fast-forward (TrafficCar.fast). The game itself uses host_tick (every car at its own pace).
static func step_all(dt: float) -> void:
	_sim_t += dt
	_tick_len = dt
	_light_t = TrafficLights.now()
	if not fast:
		_refresh_players()
		_scan_obstacles()
	elif MapPlan.on():   # --- mape seat --- new map: the cars live round the players, also in a fast-forward
		_refresh_players()
		_npc_p.resize(0)   # (trucks and police do not move in a fast-forward: an old sighting must not block a junction)
	_grant_all()
	for x in cars:
		var c: TrafficCar = x
		if c.active:
			c._step(dt, not fast)
			if not fast:
				c._show(dt)
	_mg_t += dt
	if _mg_t >= MANAGE_EVERY:
		_mg_t = fmod(_mg_t, MANAGE_EVERY)
		_manage(false)


## One physics tick on the host (and offline), `delta` seconds of real time. Every car whose brain step
## is due takes it (with the real time since its last one); cars near a player have their physics body
## moved; a few cars are checked for leaving / joining the road.
static func host_tick(delta: float) -> void:
	_sim_t += delta
	_tick_len = delta
	var now := _sim_t
	var pp := profile_parts
	var t0 := Time.get_ticks_usec() if pp else 0
	_light_tt -= delta
	if _light_tt <= 0.0:
		_light_tt = 0.1   # (the lights' own drawing changes 7 times a second)
		_light_t = TrafficLights.now()
	var ta := Time.get_ticks_usec() if pp else 0
	_ply_t -= delta
	if _ply_t <= 0.0:
		_ply_t = 0.05
		_refresh_players()
	var tb := Time.get_ticks_usec() if pp else 0
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = maxf(_scan_t + SCAN_EVERY, 0.0)
		_scan_obstacles()
	var tc := Time.get_ticks_usec() if pp else 0
	_walk_t -= delta
	if _walk_t <= 0.0:
		_walk_t = maxf(_walk_t + WALK_EVERY, 0.0)
		_scan_walkers()
	if pp:
		var td := Time.get_ticks_usec()
		dbg_us[0] += ta - t0
		dbg_us[1] += tb - ta
		dbg_us[2] += tc - tb
		dbg_us[3] += td - tc
		var t1 := Time.get_ticks_usec()
		part_us[0] += t1 - t0
		part_n[0] += 1
		t0 = t1
	_grant_tick(now, delta)
	if pp:
		var t1 := Time.get_ticks_usec()
		part_us[1] += t1 - t0
		part_n[1] += 1
		t0 = t1
	_run_wheel(now, delta, false)
	if pp:
		var t1 := Time.get_ticks_usec()
		part_us[2] += t1 - t0
		part_n[2] += 1
		t0 = t1
	for c in _solids:
		if not c._body_still:
			c._place_body(now)
	if pp:
		var t1 := Time.get_ticks_usec()
		part_us[3] += t1 - t0
		part_n[3] += 1
		t0 = t1
	_manage_tick(delta)
	if pp:
		part_us[4] += Time.get_ticks_usec() - t0
		part_n[4] += 1


## Host: one brain step of this car (look ahead, right of way, speed), then its new place goes into the
## glide history.
func _think(now: float, tick: float) -> void:
	var dt := clampf(now - _t_last, 0.0, 0.5)
	var pp := profile_parts
	var a := Time.get_ticks_usec() if pp else 0
	_pace(dt, tick)
	var b := Time.get_ticks_usec() if pp else 0
	_t_last = now
	stat_thinks += 1
	if _ply_d2 < FAR_THINK * FAR_THINK:
		_look(true)
	else:
		_far_looks += 1
		if (_far_looks & 1) == 0:
			_look(false)   # nobody can see it: parked vehicles and trucks only, every other step (1 a second)
	var c := Time.get_ticks_usec() if pp else 0
	_drive(dt)
	_cap_t -= dt
	if _cap_t <= 0.0:
		_cap_t = 0.13
		_cap = _zone_cap(TrafficGraph.pos(seg, s))
	var d := Time.get_ticks_usec() if pp else 0
	_place(dt)
	var e := Time.get_ticks_usec() if pp else 0
	_after_step()
	_set_next(now + _h)
	if pp:
		var f := Time.get_ticks_usec()
		part_us[5] += b - a
		part_us[6] += c - b
		part_us[7] += d - c
		part_us[8] += e - d
		part_us[9] += f - e
		for k in range(5, 10):
			part_n[k] += 1


## The brain itself: `look` = look out for things in the road first (not in the fast-forward).
func _step(dt: float, look: bool) -> void:
	_t_last = _sim_t
	stat_thinks += 1
	if look:
		_look()
	_drive(dt)
	_cap_t -= dt
	if _cap_t <= 0.0:
		_cap_t = 0.13
		_cap = _zone_cap(TrafficGraph.pos(seg, s))


## After a brain (or glide) step: where the car is now. Seen by the camera or near a player: the full
## pose goes into the glide history. Nobody near and out of sight: only the body's position follows
## (cheap; other things read where traffic is) until it comes near again, then it snaps into place.
func _place(dt: float) -> void:
	if _vis_k < 2 or _ply_d2 < SOLID_DIST * SOLID_DIST or always_full:
		if _stale:
			_stale = false
			_show(0.0, true)
		else:
			_show(dt, false, _net_err != Vector3.ZERO)
		return
	_stale = true
	_still = true
	var p := where()
	vel = _fwd * v
	global_position = p + Vector3(0.0, (TrafficGraph.segs[seg] as TrafficGraph.Seg).lift - _low, 0.0)
	stat_bodies += 1


## How often this car steps from now on (by its distance to the nearest player), and how far behind
## its newest step the picture runs. The delay changes slowly (the car looks a few per cent faster or
## slower for a moment) and is always a little longer than the step, so the picture never catches up
## with the brain and stands still.
func _pace(dt: float, tick: float) -> void:
	var here := global_position
	_ply_d2 = _player_d2(here)
	var cd2 := _cam.distance_squared_to(here) if _cam_ok else INF
	_vis_k = 0 if cd2 < VIS_FULL * VIS_FULL else (1 if cd2 < VIS_HALF * VIS_HALF else 2)
	var want := _want_step()
	_lag = move_toward(_lag, want + tick, LAG_RATE * dt)
	_h = clampf(minf(want, _lag - tick), 0.001, want)


## Seconds between two brain steps this car would like (by its distance to the nearest player).
func _want_step() -> float:
	if rate_override > 0.0:
		return 1.0 / rate_override
	if _ply_d2 < NEAR_THINK * NEAR_THINK:
		return THINK_NEAR
	var h := THINK_AWAY
	if _ply_d2 < NEAR_DIST * NEAR_DIST:
		h = THINK_MID
	elif _ply_d2 < FAR_THINK * FAR_THINK:
		h = THINK_FAR
	if v < 0.05 and h < THINK_AWAY:
		h = minf(h * 2.0, THINK_AWAY)   # standing still: nothing much to decide
	return h


## After a step: body on or off, and the out-of-sight shortcut.
func _after_step() -> void:
	var solid := _ply_d2 < SOLID_DIST * SOLID_DIST
	if solid != _solid:
		_set_solid(solid)
	if _stale:
		return
	var newest := _hx[_hi]
	if not _solid and _moved_t >= _t_last:
		global_transform = newest   # nobody can touch it: the body just follows the brain (others read where it is)
		stat_bodies += 1
	if _vis_k == 2 and not _still:
		_vis.global_transform = newest   # out of sight: no gliding, just put it where the brain is
		_still = true
		stat_vis += 1
	_want_glide()


## Where the car was at time `t`, from the glide history.
func _sample(t: float) -> Transform3D:
	var k := _hi
	if _hn <= 1 or t >= _ht[k]:
		return _hx[k]
	for n in range(1, _hn):
		var j := k - 1 if k > 0 else HIST - 1
		var tj := _ht[j]
		if tj <= t:
			var span := _ht[k] - tj
			return _hx[j].interpolate_with(_hx[k], (t - tj) / span if span > 0.0001 else 1.0)
		k = j
	return _hx[k]


## Near a player: the physics body follows the picture, every tick.
func _place_body(now: float) -> void:
	var tt := now - _lag
	global_transform = _sample(tt)
	stat_bodies += 1
	if tt >= _moved_t:
		_body_still = true


## Every picture: the cars glide between their brain steps. `t` = the traffic clock right now (between
## two physics ticks).
static var draw_t := 0.0   # the traffic clock of the last picture (tests read it)


static func draw_all(t: float) -> void:
	_pic += 1
	draw_t = t
	var cam := _tree.root.get_camera_3d() if _tree != null else null
	_cam_ok = cam != null
	if _cam_ok:
		_cam = cam.global_position
	var keep: Array[TrafficCar] = []
	for c in _gliding:
		if not c.active or c._still or c._vis_k == 2:
			c._in_glide = false
			continue
		keep.append(c)
		if c._vis_k == 1 and ((_pic + c.id) & 1) == 1:
			continue
		var tt := t - c._lag
		c._vis.global_transform = c._sample(tt)
		stat_vis += 1
		if tt >= c._moved_t:
			c._still = true
	_gliding = keep


## Put the newest place into the glide history. `force` = no gliding: the car is there right now
## (it just appeared, or a picture tour moved it).
func _push(xf: Transform3D, force: bool) -> void:
	var t := _sim_t
	if force:
		for k in HIST:
			_ht[k] = t
			_hx[k] = xf
		_hi = 0
		_hn = 1
		_moved_t = t
		_t_last = t
		_ply_d2 = _player_d2(xf.origin)
		var want := _want_step()
		_h = want
		_lag = want + _tick_len
		_set_next(t + want * fposmod(float(id) * 0.618, 1.0))   # spread: the cars take turns
		_vis.global_transform = xf
		global_transform = xf
		_still = true
		_stale = false
		_set_solid(active and _ply_d2 < SOLID_DIST * SOLID_DIST)
		_body_still = true
		var cd2 := _cam.distance_squared_to(xf.origin) if _cam_ok else INF
		_vis_k = 0 if cd2 < VIS_FULL * VIS_FULL else (1 if cd2 < VIS_HALF * VIS_HALF else 2)
		return
	var moved := xf != _hx[_hi]
	_hi = (_hi + 1) % HIST
	_ht[_hi] = t
	_hx[_hi] = xf
	_hn = mini(_hn + 1, HIST)
	if moved:
		_moved_t = t
		_still = false
		_body_still = false
		_want_glide()


## Hand out right of way at every junction somebody waits at (tests and fast-forward: all at once).
static func _grant_all() -> void:
	for n in TrafficGraph.nodes:
		_grant(n)


## The game: the junctions take turns, a few per tick - every junction GRANT_FAR seconds apart, and
## those near a player also every GRANT_EVERY seconds - so the work is spread evenly over the ticks.
static func _grant_tick(now: float, delta: float) -> void:
	var nn := TrafficGraph.nodes.size()
	if nn == 0:
		return
	if now >= _jnear_t:
		_jnear_t = now + 0.5
		_jnear.resize(0)
		var near2 := NEAR_DIST * NEAR_DIST
		for k in nn:
			var jp: Vector2 = (TrafficGraph.nodes[k] as TrafficGraph.Junction).pos
			for p in _ply:
				if Vector2(p.x, p.z).distance_squared_to(jp) < near2:
					_jnear.append(k)
					break
	_jacc = minf(_jacc + float(nn) * delta / GRANT_FAR, float(nn))
	while _jacc >= 1.0:
		_jacc -= 1.0
		_jcur = (_jcur + 1) % nn
		_grant(TrafficGraph.nodes[_jcur])
	var m := _jnear.size()
	if m > 0:
		_jnacc = minf(_jnacc + float(m) * delta / GRANT_EVERY, float(m))
		while _jnacc >= 1.0:
			_jnacc -= 1.0
			_jncur = (_jncur + 1) % m
			_grant(TrafficGraph.nodes[_jnear[_jncur]])


static var dbg_us := PackedInt64Array([0, 0, 0, 0, 0, 0])   # light clock, players, scan, walkers, grants (n), grant us


static func _grant(j: TrafficGraph.Junction) -> void:
	if j.wait_who.is_empty():
		return
	var t := Time.get_ticks_usec() if profile_parts else 0
	# the same rule as TrafficGraph.Junction.grant_pass (in arrival order; a car without room keeps its
	# place but holds nobody up; a car whose curve crosses one in use, or one a car before it waits
	# for, waits), written out here to save a call per waiting car
	var blocked := PackedInt32Array()
	var i := 0
	while i < j.wait_who.size():
		var c: TrafficCar = j.wait_who[i]
		var conn := j.wait_conn[i]
		if not _room(c, conn):
			i += 1
			continue
		var ok := true
		for h in j.hold_conn:
			if TrafficGraph.conflict(h, conn):
				ok = false
				break
		if ok:
			for b in blocked:
				if TrafficGraph.conflict(b, conn):
					ok = false
					break
		if ok:
			j.hold_who.append(c)
			j.hold_conn.append(conn)
			j.wait_who.remove_at(i)
			j.wait_conn.remove_at(i)
			c._res = j.id
			c._asked = -1
			c._hold_t = 0.0
		else:
			blocked.append(conn)
			i += 1
	if profile_parts:
		dbg_us[4] += 1
		dbg_us[5] += Time.get_ticks_usec() - t


## "May this car have the junction now?" - asked by Junction.grant_pass for each waiting car.
## --- mape seat --- No car on the piece of circle that runs up to this part of a roundabout, nor on the curves that
## lead on to it (about 15-20 m of circle: a car joining from the arm is clear before one coming round gets here).
static func _ring_clear(j: TrafficGraph.Junction) -> bool:
	for a in j.ins:
		var la: TrafficGraph.Seg = TrafficGraph.segs[a]
		if la.rb < 0:
			continue
		for x in la.cars:
			if (x as TrafficCar).v > 0.5:
				return false   # (one standing at its line waits clear of the curves from the arm: no danger)
		for cn in (TrafficGraph.nodes[la.from_node] as TrafficGraph.Junction).conns:
			var cs: TrafficGraph.Seg = TrafficGraph.segs[cn]
			if cs.nexts[0] == a and not cs.cars.is_empty():
				return false
	return true


## --- mape seat --- Has the first car on an arm of this part of a roundabout asked for a while and still not gone?
static func _arm_waiting(jid: int) -> bool:
	var jj: TrafficGraph.Junction = TrafficGraph.nodes[jid]
	for a in jj.ins:
		var la: TrafficGraph.Seg = TrafficGraph.segs[a]
		if la.rb >= 0 or la.cars.is_empty():
			continue
		var f: TrafficCar = la.cars[0]
		if f._asked == jid and f._res != jid and f._ask_t > RING_PATIENCE:
			return true
	return false


static func _room(who: Variant, conn: int) -> bool:
	var c: TrafficCar = who
	var cn: TrafficGraph.Seg = TrafficGraph.segs[conn]
	var j: TrafficGraph.Junction = TrafficGraph.nodes[cn.node]
	if j.edges.size() <= 2:
		# a bend or a dead end: nothing crosses, but do not roll into a bend with no room after it
		return j.edges.size() == 1 or _has_room(conn, j)
	# traffic light: never on red; on amber only a car that could not stop in time any more
	var lt := TrafficLights.state_at(c.seg, _light_t)
	if lt == TrafficLights.RED:
		return false
	if lt == TrafficLights.AMBER:
		var rem := (TrafficGraph.segs[c.seg] as TrafficGraph.Seg).length - c.s
		if c.v < 2.0 or rem - line_stop(c.seg) > c.v * c.v / (2.0 * BRAKE):
			return false
	# --- mape seat --- a stop sign: stand still at the line for a moment first
	if (TrafficGraph.segs[c.seg] as TrafficGraph.Seg).stop and c._ask_t < 0.7:
		return false
	# --- mape seat --- a roundabout: from an arm only when nobody is coming round the circle to this point
	if j.kind == PlanTraffic.PlanLanes.KIND_RING:
		if (TrafficGraph.segs[c.seg] as TrafficGraph.Seg).rb < 0:
			if not _ring_clear(j):
				return false
		else:
			# a car coming round lets in one that has waited long at the next arm
			var nl: TrafficGraph.Seg = TrafficGraph.segs[cn.nexts[0]]
			if nl.rb >= 0 and _arm_waiting(nl.node):
				return false
	# space beyond the junction (never stop in the middle of it)
	var ol: TrafficGraph.Seg = TrafficGraph.segs[cn.nexts[0]]
	var free := ol.length
	if not ol.cars.is_empty():
		var last: TrafficCar = ol.cars[ol.cars.size() - 1]
		free = last.s - HALF + (last.v * 1.5 if last.v > 3.0 else 0.0)
	if free < float(j.pending_into(conn) + 1) * (CAR_LEN + GAP):
		return false
	# a freight truck or police car is in the junction: let it finish
	for q in _npc_p:
		if q.distance_squared_to(j.pos) < 110.0:
			return false
	# Who gives way: a side road to the main road, and a left turn to whatever comes the other way.
	# Not for ever: after a while the waiting car takes its turn in the queue like everybody else.
	var la: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
	var rank := 0 if (la.minor and lt < 0) else (1 if cn.turn == -1 else 2)  # at a light nobody is a side road
	if rank < 2 and c._ask_t < (GIVE_WAY_SIDE if rank == 0 else GIVE_WAY_LEFT):
		for a in j.ins:
			if a == c.seg or (lt >= 0 and TrafficLights.state_at(a, _light_t) != TrafficLights.GREEN):
				continue
			var lb: TrafficGraph.Seg = TrafficGraph.segs[a]
			if lb.cars.is_empty():
				continue
			var f: TrafficCar = lb.cars[0]
			if f.nxt < 0 or not TrafficGraph.conflict(f.nxt, conn):
				continue
			var f_rank := 0 if (lb.minor and lt < 0) else (1 if (TrafficGraph.segs[f.nxt] as TrafficGraph.Seg).turn == -1 else 2)
			if f_rank <= rank:
				continue
			var d := lb.length - f.s
			if (f.v > 1.0 and d < 45.0 and d < f.v * 4.5) or (f._asked == j.id and d < 14.0):
				return false
	return true


## Which way at the end of this lane? Mostly straight on; rarely into a dirt road or a dead end.
static func _pick_next(lane: int) -> int:
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var opts := sg.nexts
	if opts.size() <= 1:
		return opts[0] if opts.size() == 1 else -1
	var ws := PackedFloat32Array()
	var total := 0.0
	for o in opts:
		var cn: TrafficGraph.Seg = TrafficGraph.segs[o]
		var ol: TrafficGraph.Seg = TrafficGraph.segs[cn.nexts[0]]
		var w := 3.0
		if cn.turn == 1:
			w = 1.5
		elif cn.turn == -1:
			w = 1.2
		elif cn.turn == 2:
			w = 0.02
		if ol.prio == 0 and sg.prio > 0:
			w *= 0.15
		if (TrafficGraph.nodes[ol.node] as TrafficGraph.Junction).edges.size() == 1:
			w *= 0.35
		if ol.length < 14.0:
			w *= 0.6
		if _rush_now != 0.0:
			# rush hour: most drivers head in toward downtown (morning) or back out (evening)
			var here: Vector2 = (TrafficGraph.nodes[sg.node] as TrafficGraph.Junction).pos
			var there: Vector2 = (TrafficGraph.nodes[ol.node] as TrafficGraph.Junction).pos
			var closer := 0.0
			if _rush_now > 0.0:
				closer = here.distance_to(_town) - there.distance_to(_town)
			else:
				closer = _home_dist(here) - _home_dist(there)
			w *= exp(RUSH_PULL * absf(_rush_now) * clampf(closer / maxf(ol.length, 10.0), -1.0, 1.0))
		if not TrafficGraph.conn_open(o):
			w = 0.0  # something solid stands on that road or on that corner
		elif MapPlan.on() and not ol.cars.is_empty():
			# --- mape seat --- a road that is filling up with standing cars: most drivers pick another way (keeps
			# a small loop of streets from filling until nobody can move)
			var tail: TrafficCar = ol.cars[ol.cars.size() - 1]
			if tail.v < 1.0 and tail.s < 4.0 * (CAR_LEN + GAP):
				w *= 0.08
		ws.append(w)
		total += w
	var r := _rng.randf() * total
	var pick: int = opts[0]
	for k in opts.size():
		if ws[k] <= 0.0:
			continue
		pick = opts[k]
		r -= ws[k]
		if r <= 0.0:
			break
	return pick


## --- mape seat --- Which way at the end of this lane? On the new map a driver coming to a roundabout decides
## where to leave it (mostly straight across, seldom back the way it came) and follows the circle to that arm.
func _choose(lane: int) -> int:
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	if sg.rb_in < 0 and sg.rb < 0:
		_goal = -1
		return _pick_next(lane)
	if sg.rb_in >= 0:
		_goal = _pick_exit(sg.rb_in, lane)
	elif _goal < 0:
		_goal = _pick_exit(sg.rb, -1)
	var stay := -1
	for o in sg.nexts:
		var out: int = (TrafficGraph.segs[o] as TrafficGraph.Seg).nexts[0]
		if out == _goal and TrafficGraph.conn_open(o):
			return o
		if (TrafficGraph.segs[out] as TrafficGraph.Seg).rb >= 0:
			stay = o
	return stay if stay >= 0 else _pick_next(lane)


## The lane a driver leaves roundabout `rb` by, coming in on `lane_in` (-1: already on the circle).
static func _pick_exit(rb: int, lane_in: int) -> int:
	var ring: Dictionary = TrafficGraph.rbs[rb]
	var outs: PackedInt32Array = ring["outs"]
	var c: Vector2 = ring["pos"]
	var din := Vector2.ZERO
	if lane_in >= 0:
		var li: TrafficGraph.Seg = TrafficGraph.segs[lane_in]
		din = (c - li.pts[li.pts.size() - 1]).normalized()
	var ws := PackedFloat32Array()
	var total := 0.0
	for o in outs:
		var ol: TrafficGraph.Seg = TrafficGraph.segs[o]
		var w := 1.0 + float(ol.prio)
		if TrafficGraph.is_closed(o):
			w = 0.0
		elif lane_in >= 0 and o == TrafficGraph.twin(lane_in):
			w = 0.04
		else:
			if lane_in >= 0:
				w *= 1.0 + 1.2 * maxf(0.0, din.dot((ol.pts[0] - c).normalized()))
			if _rush_now != 0.0:
				var there: Vector2 = (TrafficGraph.nodes[ol.node] as TrafficGraph.Junction).pos
				var closer := 0.0
				if _rush_now > 0.0:
					closer = c.distance_to(_town) - there.distance_to(_town)
				else:
					closer = _home_dist(c) - _home_dist(there)
				w *= exp(RUSH_PULL * absf(_rush_now) * clampf(closer / maxf(ol.length, 10.0), -1.0, 1.0))
		ws.append(w)
		total += w
	var r := _rng.randf() * total
	var pick: int = outs[0]
	for k in outs.size():
		if ws[k] <= 0.0:
			continue
		pick = outs[k]
		r -= ws[k]
		if r <= 0.0:
			break
	return pick


## Host: lanes were just closed - cars standing on them (or already committed to turning into them)
## leave and come back somewhere else; the rest choose another way.
static func clear_closed() -> void:
	for x in cars:
		var c: TrafficCar = x
		if not c.active:
			continue
		var sg: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
		var bad := TrafficGraph.is_closed(c.seg if sg.kind == 0 else int(sg.nexts[0]))
		if not bad and sg.kind == 1 and TrafficGraph.closed_conns.has(c.seg):
			bad = true
		if not bad and sg.kind == 0 and c.nxt >= 0 and not TrafficGraph.conn_open(c.nxt):
			if c._res < 0 and c._asked < 0:
				c.nxt = _pick_next(c.seg)
			else:
				bad = true
		if bad:
			c._despawn()
	_manage(true)


func where() -> Vector3:
	return TrafficGraph.pos(seg, s) if _bay < 0 else where_at(s)


func _drive(dt: float) -> void:
	if _park == 2 and _parked_step(dt):   # --- mape seat --- standing in a bay
		return
	var sg: TrafficGraph.Seg = TrafficGraph.segs[seg]
	var L := sg.length
	var lim := minf(sg.limit * temper, _cap)
	if not sg.caps.is_empty():   # --- mape seat --- bends in the road (new map)
		lim = minf(lim, sg.caps[clampi(sg.cum.bsearch(s, true) - 1, 0, sg.caps.size() - 1)] * temper)
	# --- mape seat --- kerb bays: decide on coming on to a lane, look for the first free bay we can still pull into
	if sg.kind == 0 and _park_lane != seg and _park == 0:
		_park_lane = seg
		_park_want = MapPlan.on() and PlanTraffic.lane_has_bays(seg) and _rng.randf() < PlanTraffic.PARK_CHANCE
	if _park_want and _park == 0:
		lim = minf(lim, 7.0)
		if seg != _park_lane:
			_park_want = false
		elif PlanTraffic.dyn_count < PlanTraffic.PARK_DYN_MAX:
			var b := PlanTraffic.bay_ahead(seg, s, maxf(PlanTraffic.PARK_RAMP + 1.5, v * v / (2.0 * BRAKE) + 3.0))
			if b >= 0:
				PlanTraffic.take_bay(b)
				_bay = b
				_park = 1
				_park_want = false
	if _park == 1:
		lim = minf(lim, 2.0 + 0.3 * maxf(0.0, PlanTraffic.dyn_s[_bay] - s - 3.0))
	elif _park == 3:
		lim = minf(lim, 5.0)
	# --- end mape seat ---
	var gap := 9999.0    # metres we may still roll before we must be standing still
	var lead_v := 0.0    # speed of whatever that gap is measured to
	var hard := 9999.0   # never move further than this in one step
	var i := sg.cars.find(self)
	_at_red = false
	if i > 0:
		if sg.kind == 0 and (_res >= 0 or _asked >= 0):
			_give_back()  # a car joined the road in front of us: it goes first
		var ld: TrafficCar = sg.cars[i - 1]
		_at_red = ld._at_red
		gap = ld.s - s - CAR_LEN - GAP
		lead_v = ld.v
		hard = gap + GAP - 0.4
	elif sg.kind == 0 and _park == 1:
		_give_back()   # --- mape seat --- pulling into a bay: the junction ahead is not ours to take
	elif sg.kind == 0:
		var rem := L - s
		if nxt < 0:
			nxt = _choose(seg)
		var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
		if _res != sg.node:
			# no right of way yet: aim to stop at the line, and ask when we get close
			_at_red = TrafficLights.state_at(seg, _light_t) > TrafficLights.GREEN
			if not _at_red and nxt >= 0 and MapPlan.on():
				# --- mape seat --- the road we want is full of cars queueing at a red light further on: we wait for
				# that light too (the deadlock breaker leaves such a queue alone)
				var ol2: TrafficGraph.Seg = TrafficGraph.segs[(TrafficGraph.segs[nxt] as TrafficGraph.Seg).nexts[0]]
				if not ol2.cars.is_empty() and not _has_room(nxt, j) and ((ol2.cars[ol2.cars.size() - 1] as TrafficCar)._at_red \
						or (TrafficGraph.nodes[ol2.node] as TrafficGraph.Junction).kind == PlanTraffic.PlanLanes.KIND_SIGNAL):
					_at_red = true   # (a full road that ends at a light: we are in that light's queue, whatever its colour now)
			gap = rem - line_stop(seg)
			hard = gap + 0.1
			if _asked == j.id:
				_ask_t += dt
				# deadlock breaker, step 1: the road we want is full and nothing moves - take another way
				if breaker and v < 0.3 and _ask_t > _reroute_at and j.edges.size() > 2:
					_reroute_at = _ask_t + REROUTE_T
					if not _has_room(nxt, j):
						var alt := _other_way(seg, nxt, j)
						if alt >= 0:
							j.change(self, alt)
							nxt = alt
							_goal = -1
							stat_reroutes += 1
			elif (v < 0.4 and gap < 1.5) if sg.stop else gap < (7.0 if (sg.minor and sg.rb_in < 0) else v * v / (2.0 * BRAKE) + 8.0 + v * 0.8):
				# (a stop sign: only once we stand at the line; a roundabout: early, to roll in when it is free)
				j.request(self, nxt)
				_asked = j.id
				_ask_t = 0.0
				_reroute_at = REROUTE_T
		else:
			var cn: TrafficGraph.Seg = TrafficGraph.segs[nxt]
			# the light went amber / red while we were still coming: stop at the line if we comfortably can
			if TrafficLights.state_at(seg, _light_t) > TrafficLights.GREEN and rem - line_stop(seg) > v * v / (2.0 * BRAKE) + 0.5:
				j.release(self)
				_res = -1
			lim = minf(lim, sqrt(cn.limit * cn.limit + 2.0 * BRAKE * maxf(0.0, rem)))
			var t := _tail_from(nxt)
			gap = rem + t.x - CAR_LEN - GAP
			lead_v = t.y
			hard = gap + GAP - 0.4
			# given the junction but standing in front of it (something is in the way): hand it back
			if v < 0.2 and rem > line_stop(seg) - 0.4:
				_hold_t += dt
				if _hold_t > 2.5:
					j.release(self)
					_res = -1
					_hold_t = 0.0
			else:
				_hold_t = 0.0
	else:
		var ol: TrafficGraph.Seg = TrafficGraph.segs[sg.nexts[0]]
		if not ol.cars.is_empty():
			var t2: TrafficCar = ol.cars[ol.cars.size() - 1]
			gap = (L - s) + t2.s - CAR_LEN - GAP
			lead_v = t2.v
			hard = gap + GAP - 0.4
	if _park == 1:   # --- mape seat --- stop with the car's middle at the bay's
		var pg := PlanTraffic.dyn_s[_bay] - s
		if pg < gap:
			gap = pg
			lead_v = 0.0
		hard = minf(hard, pg + 0.05)
	# things in the road that are not traffic (players, vehicles, walkers, trucks)
	if _obs_gap < gap:
		gap = _obs_gap
		lead_v = _obs_v
	hard = minf(hard, _obs_gap + 0.5)
	# the speed from which we can still stop in the room we have
	var ge := gap - HEADWAY * minf(v, lead_v)
	var vs := sqrt(0.8 * lead_v * lead_v + 2.0 * BRAKE * ge) if ge > 0.0 else maxf(0.0, lead_v * 0.85 + ge)
	var vt := minf(lim, vs)
	var v0 := v
	if vt > v:
		v = minf(vt, v + ACCEL * dt)
	else:
		v = maxf(vt, v - HARD * dt)
	var ds := v * dt
	if ds > hard:
		ds = maxf(0.0, hard)
		v = ds / dt
	if v0 - v > 0.9 * dt or (v < 0.3 and vt < 0.3):
		_brake_t = 0.3 + dt   # on for at least this step, whatever its length
	_brake_t -= dt
	braking = _brake_t > 0.0
	if v < 0.3:
		if wait == 0.0:
			# one driver in four loses patience in a long queue (each at their own moment)
			_impatient = _rng.randf_range(7.0, 30.0) if _rng.randf() < 0.25 else 99.0
		wait += dt
		if wait > 3.0 and not _honked and _obs_kind >= 0 and _obs_kind <= 1 and _obs_gap < 3.0:
			honks += 1
			_honk()
		elif wait > _impatient and not _honked and not _at_red and (i > 0 or _asked >= 0) and _sim_t - _honk_t > 4.0:
			_honk_t = _sim_t  # never two horns at once
			honks += 1
			_honk()
	else:
		wait = 0.0
		_honked = false
	_obs_gap -= ds
	s += ds
	odo += ds
	# --- mape seat --- into the bay / out of it and back on the lane
	if _park == 1 and v < 0.4 and PlanTraffic.dyn_s[_bay] - s < 0.35:
		s = PlanTraffic.dyn_s[_bay]
		v = 0.0
		wait = 0.0
		sg.cars.erase(self)
		_park = 2
		PlanTraffic.set_bay(_bay, 2)
		_park_t = _rng.randf_range(20.0, 140.0)
		blink = 0
		stat_parks += 1
		return
	if _park == 3 and s > PlanTraffic.dyn_s[_bay] + PlanTraffic.PARK_RAMP:
		PlanTraffic.free_bay(_bay)
		_bay = -1
		_park = 0
	# on to the next piece of road
	while s >= L:
		if sg.kind == 0:
			if _res != sg.node or nxt < 0:
				s = L - 0.01
				break
			sg.cars.erase(self)
			seg = nxt
			nxt = -1
		else:
			sg.cars.erase(self)
			seg = sg.nexts[0]
			_leaving = _res
			_res = -1
			nxt = _choose(seg)
		s -= L
		sg = TrafficGraph.segs[seg]
		L = sg.length
		sg.cars.append(self)
	if _leaving >= 0 and sg.kind == 0 and s > HALF + 0.6:
		(TrafficGraph.nodes[_leaving] as TrafficGraph.Junction).release(self)
		_leaving = -1
	if _park != 0:   # --- mape seat --- into a bay on the right, out of it to the left
		blink = 1 if _park == 1 and PlanTraffic.dyn_s[_bay] - s < 35.0 else (-1 if _park == 3 else 0)
		return
	# indicators: before and during a turn at a real junction (only where a player could see them)
	if _ply_d2 >= FAR_THINK * FAR_THINK:
		blink = 0
		return
	var turn_seg := -1
	if sg.kind == 1:
		turn_seg = seg
	elif nxt >= 0 and L - s < 32.0:
		turn_seg = nxt
	blink = 0
	if turn_seg >= 0:
		var ts: TrafficGraph.Seg = TrafficGraph.segs[turn_seg]
		if (TrafficGraph.nodes[ts.node] as TrafficGraph.Junction).edges.size() > 2:
			blink = ts.turn if absi(ts.turn) == 1 else 0
		elif ts.turn == 2:
			blink = -1


## --- mape seat --- Standing in a kerb bay (off the lane: the traffic passes): wait, then pull out once nobody is
## coming close behind. True = still standing.
func _parked_step(dt: float) -> bool:
	v = 0.0
	wait = 0.0
	braking = false
	blink = 0
	_park_t -= dt
	if _park_t > 0.0:
		return true
	if not PlanTraffic.can_leave(_bay):
		_park_t = 1.0   # a car stands in the bay ahead, which we would swing across
		return true
	var sg: TrafficGraph.Seg = TrafficGraph.segs[seg]
	var idx := sg.cars.size()
	for k in sg.cars.size():
		var o: TrafficCar = sg.cars[k]
		if o.s > s - 30.0 and o.s < s + CAR_LEN + GAP + 3.0:
			_park_t = 1.0   # somebody is coming or standing just ahead: look again in a second
			return true
		if o.s < s and idx > k:
			idx = k
	if s < 32.0:
		# near the start of the lane: nobody on a curve about to come on to it either
		for cn in (TrafficGraph.nodes[sg.from_node] as TrafficGraph.Junction).conns:
			var cs: TrafficGraph.Seg = TrafficGraph.segs[cn]
			if cs.nexts[0] == seg and not cs.cars.is_empty():
				_park_t = 1.0
				return true
	if _obs_gap < 9.0:
		_park_t = 1.0
		return true
	sg.cars.insert(idx, self)
	_park = 3
	PlanTraffic.set_bay(_bay, 3)
	stat_pullouts += 1
	return false


## Metres right of the lane's middle at `x` metres along it (into a bay, standing in it, out of it).
func _side_at(x: float) -> float:
	if _bay < 0:
		return 0.0
	var bs := PlanTraffic.dyn_s[_bay]
	if _park == 3:
		return PlanTraffic.dyn_off[_bay] * (1.0 - smoothstep(bs, bs + PlanTraffic.PARK_RAMP, x))
	return PlanTraffic.dyn_off[_bay] * smoothstep(bs - PlanTraffic.PARK_RAMP, bs, x)


## Where the middle of the car is at `x` metres along its piece of road (beside the lane when in a bay).
func where_at(x: float) -> Vector3:
	var p := TrafficGraph.pos(seg, x)
	if _bay < 0:
		return p
	var side := _side_at(x)
	if side == 0.0:
		return p
	var d := TrafficGraph.dir(seg, x)
	return p + Vector3(-d.z, 0.0, d.x) * side


## Distance from the start of junction curve `conn` to the last car on it (or on the lane after it), and that car's speed.
static func _tail_from(conn: int) -> Vector2:
	var cn: TrafficGraph.Seg = TrafficGraph.segs[conn]
	if not cn.cars.is_empty():
		var t: TrafficCar = cn.cars[cn.cars.size() - 1]
		return Vector2(t.s, t.v)
	var ol: TrafficGraph.Seg = TrafficGraph.segs[cn.nexts[0]]
	if not ol.cars.is_empty():
		var t2: TrafficCar = ol.cars[ol.cars.size() - 1]
		return Vector2(cn.length + t2.s, t2.v)
	return Vector2(9999.0, 0.0)


## Slower in town, slowest round the plaza.
static func _zone_cap(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	if MapPlan.on():   # --- mape seat ---
		return PlanTraffic.zone_cap(q)
	if q.distance_squared_to(Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)) < 45.0 * 45.0:
		return PLAZA_SPEED
	for b in _bridges:
		if q.distance_squared_to(b) < 18.0 * 18.0:
			return BRIDGE_SPEED
	if MapBuilder.TOWN.grow(10.0).has_point(q):
		return TOWN_SPEED
	if CityExt.ON and CityPlan.ZONE.grow(6.0).has_point(q):
		return TOWN_SPEED
	return 99.0


## Where the simulation says the car is goes into the glide history (the picture follows it a moment
## later, see draw_all). `force` = put it there right now, no gliding (a new car, a picture tour);
## `sliding` = a client is still sliding a correction away (keep going even when standing).
func _show(dt: float, force: bool = false, sliding: bool = false) -> void:
	if v <= 0.0 and not force and not sliding and _net_err == Vector3.ZERO:
		vel = Vector3.ZERO
		_push(_hx[_hi], false)   # standing: the same place again
		_lamps()
		return
	var p := TrafficGraph.pos(seg, s)
	var ahead := TrafficGraph.pos(seg, s + 1.6) - TrafficGraph.pos(seg, s - 1.6)
	if _bay >= 0:   # --- mape seat --- swinging into a kerb bay, standing in it, pulling out
		p = where_at(s)
		ahead = where_at(s + 1.6) - where_at(s - 1.6)
	var rise := ahead.y
	ahead.y = 0.0
	var run := ahead.length()
	if run > 0.01:
		ahead /= run
		# the nose turns in over about a metre of driving (a floor for crawling cars, by the clock)
		_fwd = ahead if (force or sliding) else _fwd.lerp(ahead, 1.0 - exp(-maxf(v * dt, 1.2 * dt) / 0.9)).normalized()
	vel = _fwd * v
	var xf: Transform3D
	if not ground_fix:
		xf = Transform3D(Basis.looking_at(_fwd, Vector3.UP), p + _net_err + Vector3(0, 0.06, 0))
	else:
		# the tyres stand on the road: the road surface is laid a little above the terrain, and the lowest
		# point of the model is not at its origin. On a slope the nose follows the road.
		var slope := rise / run if run > 0.01 else 0.0
		var nose := Vector3(_fwd.x, slope, _fwd.z).normalized()
		var lift: float = (TrafficGraph.segs[seg] as TrafficGraph.Seg).lift - _low
		xf = Transform3D(Basis.looking_at(nose, Vector3.UP), p + _net_err + Vector3(0, lift, 0))
	_push(xf, force)
	_lamps()


func _lamps() -> void:
	var on := fposmod(_sim_t + float(id) * 0.13, 0.7) < 0.35   # indicators: 0.35 s on, 0.35 s off
	var bits := (1 if braking else 0) | (2 if blink < 0 and on else 0) | (4 if blink > 0 and on else 0)
	if bits == _lamp_bits:
		return
	_lamp_bits = bits
	_brakes.visible = braking
	_blink_l.visible = (bits & 2) != 0
	_blink_r.visible = (bits & 4) != 0


# ======================================================================== who is out
## All cars at once: switch them on/off with the time of day (only where nobody can see), headlights.
## The game itself spreads this over the ticks (_manage_tick); this is for the start and the tests.
static func _manage(initial: bool) -> void:
	_manage_begin(initial)
	for x in cars:
		(x as TrafficCar)._manage_one(initial)


## Twice a second: the level of the hour, the rush, the deadlock breaker, day or night.
static func _manage_begin(initial: bool) -> void:
	_mg_lv = level()
	_update_rush()
	if MapPlan.on():
		# --- mape seat --- new map: as many cars as the roads round the players want at this hour
		_refresh_players()
		PlanTraffic.set_hour(hour(), _rush_now)
		var n := float(maxi(1, cars.size()))
		var want_n := minf(PlanTraffic.wanted_now(_ply), n)
		if level_override >= 0.0:
			want_n *= level_override
		_mg_lv = 0.041 + 0.95 * want_n / n
		_fill = want_n >= 12.0 and float(active_count()) < 0.5 * want_n
	if breaker and not initial:
		_unjam()
	_mg_night = Game.active and Game.is_night()


## Each tick a few cars, so that every car is looked at twice a second (no tick does them all).
static func _manage_tick(delta: float) -> void:
	_mg_t += delta
	if _mg_t >= MANAGE_EVERY:
		_mg_t = fmod(_mg_t, MANAGE_EVERY)
		_manage_begin(false)
	var n := cars.size()
	if n == 0:
		return
	for k in mini(n, int(ceil(float(n) * delta / MANAGE_EVERY))):
		_mg_i = (_mg_i + 1) % n
		(cars[_mg_i] as TrafficCar)._manage_one(false)


func _manage_one(initial: bool) -> void:
	if active:
		if _lights_on != _mg_night:
			_lights_on = _mg_night
			_lights.visible = _mg_night
		if MapPlan.on() and _player_d2(where()) > PlanTraffic.KEEP * PlanTraffic.KEEP:
			# --- mape seat --- new map: nobody is anywhere near: off the road
			stat_left += 1
			_despawn()
			return
		# not wanted at this hour - or stuck for ages: leave the road (and come back somewhere else)
		if _mg_lv < want - 0.03 or (wait > 75.0 and not _at_red):
			var sg: TrafficGraph.Seg = TrafficGraph.segs[seg]
			var quiet := sg.kind == 0 and _res < 0 and _leaving < 0
			if (quiet or (wait > 75.0 and not _at_red)) and (fast or not _near_any_player(where(), POP_DIST)):
				if wait > 75.0 and not _at_red:
					stat_respawns += 1
				_despawn()
	elif _mg_lv >= want:
		_try_spawn(initial)


## Deadlock breaker, step 2: a jam where nothing has moved for GRIDLOCK_T seconds loses the car that
## waited longest (where no player can see it go), one car every UNJAM_GAP seconds. That frees one car
## length, the queue behind it moves up and the knot comes undone.
static func _unjam() -> void:
	if _sim_t - _unjam_at < UNJAM_GAP:
		return
	var worst: TrafficCar = null
	for x in cars:
		var c: TrafficCar = x
		if not c.active or c.wait < GRIDLOCK_T or c._at_red or (worst != null and c.wait <= worst.wait):
			continue
		if c.wait < LAST_RESORT_T and not fast and _near_any_player(c.where(), SEE_DIST):
			continue
		worst = c
	if worst != null:
		_unjam_at = _sim_t
		stat_unjams += 1
		worst._despawn()


## Is there room for one more car on the road that junction curve `conn` leads into?
static func _has_room(conn: int, j: TrafficGraph.Junction) -> bool:
	var cn: TrafficGraph.Seg = TrafficGraph.segs[conn]
	var ol: TrafficGraph.Seg = TrafficGraph.segs[cn.nexts[0]]
	var free := ol.length
	if not ol.cars.is_empty():
		var last: TrafficCar = ol.cars[ol.cars.size() - 1]
		free = last.s - HALF + (last.v * 1.5 if last.v > 3.0 else 0.0)
	return free >= float(j.pending_into(conn) + 1) * (CAR_LEN + GAP)


## Another way out of this junction that has room (straight on or right first; turning round last).
static func _other_way(lane: int, now: int, j: TrafficGraph.Junction) -> int:
	var best := -1
	var best_score := -1.0
	for o in (TrafficGraph.segs[lane] as TrafficGraph.Seg).nexts:
		if o == now or not TrafficGraph.conn_open(o) or not _has_room(o, j):
			continue
		var t := (TrafficGraph.segs[o] as TrafficGraph.Seg).turn
		var sc := 3.0 if t == 0 else (2.5 if t == 1 else (2.0 if t == -1 else 0.5))
		if sc > best_score:
			best_score = sc
			best = o
	return best


func _give_back() -> void:
	if _res >= 0:
		(TrafficGraph.nodes[_res] as TrafficGraph.Junction).release(self)
	if _asked >= 0:
		(TrafficGraph.nodes[_asked] as TrafficGraph.Junction).cancel(self)
	_res = -1
	_asked = -1


func _despawn() -> void:
	(TrafficGraph.segs[seg] as TrafficGraph.Seg).cars.erase(self)
	if _res >= 0:
		(TrafficGraph.nodes[_res] as TrafficGraph.Junction).release(self)
	if _leaving >= 0:
		(TrafficGraph.nodes[_leaving] as TrafficGraph.Junction).release(self)
	if _asked >= 0:
		(TrafficGraph.nodes[_asked] as TrafficGraph.Junction).cancel(self)
	_res = -1
	_leaving = -1
	_asked = -1
	nxt = -1
	wait = 0.0
	_obs_gap = INF
	_obs_kind = -1
	if _park != 0:   # --- mape seat --- its bay is free again
		PlanTraffic.free_bay(_bay)
	_park = 0
	_bay = -1
	_park_want = false
	_set_active(false)


func _try_spawn(initial: bool) -> void:
	if MapPlan.on():   # --- mape seat ---
		_try_spawn_plan(initial)
		return
	for attempt in (8 if initial else 2):
		var at := TrafficGraph.lane_at(_rng.randf() * TrafficGraph.lane_len)
		var l: int = at[0]
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		if TrafficGraph.is_closed(l):
			continue
		if sg.length < 30.0 or (sg.prio == 0 and _rng.randf() > 0.2):
			continue
		var ps := clampf(float(at[1]), 8.0, sg.length - 14.0)
		var ok := true
		var idx := sg.cars.size()
		for k in sg.cars.size():
			var o: TrafficCar = sg.cars[k]
			if absf(o.s - ps) < 14.0:
				ok = false
				break
			if o.s < ps and idx > k:
				idx = k
		if not ok:
			continue
		var p := TrafficGraph.pos(l, ps)
		if not initial and not fast and _near_any_player(p, POP_DIST):
			continue
		if _rush_now != 0.0:
			# rush hour: new cars start out in the homes (morning) or in downtown (evening)
			var q2 := Vector2(p.x, p.z)
			var fit := clampf(q2.distance_to(_town) / 350.0, 0.0, 1.0)
			if _rush_now < 0.0:
				fit = clampf(_home_dist(q2) / 250.0, 0.0, 1.0)
			if _rng.randf() > lerpf(1.0, 0.15 + 0.85 * fit, absf(_rush_now)):
				continue
		seg = l
		s = ps
		v = 0.0
		wait = 0.0
		nxt = _pick_next(l)
		sg.cars.insert(idx, self)
		_cap = _zone_cap(p)
		_net_err = Vector3.ZERO
		_set_active(true)
		_show(0.0, true)
		return


## --- mape seat --- New map: a new car starts on a lane near a player, drawn by how busy each road should be at
## this hour, past where cars are drawn (or nearer, in a town a player has just arrived in).
func _try_spawn_plan(initial: bool) -> void:
	if _ply.is_empty():
		return
	var near := PlanTraffic.FILL_MIN if (initial or _fill) else PlanTraffic.SPAWN_MIN
	var far := PlanTraffic.SPAWN_MAX
	for attempt in (6 if initial else 2):
		var at := PlanTraffic.pick_spot(_ply[_rng.randi() % _ply.size()], _rng, near, far)
		if at.is_empty():
			continue
		var l: int = at[0]
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		if TrafficGraph.is_closed(l) or sg.length < 30.0:
			continue
		var ps := clampf(float(at[1]), 8.0, sg.length - 14.0)
		var p := TrafficGraph.pos(l, ps)
		var d2 := _player_d2(p)
		if d2 < near * near or d2 > far * far:
			continue
		# some cars start out standing in a kerb bay (and pull out later)
		if PlanTraffic.dyn_count < PlanTraffic.PARK_DYN_MAX and _rng.randf() < PlanTraffic.PARK_START:
			var b := PlanTraffic.bay_near(l, ps, 40.0)
			if b >= 0:
				PlanTraffic.take_bay(b)
				PlanTraffic.set_bay(b, 2)
				seg = l
				s = PlanTraffic.dyn_s[b]
				v = 0.0
				wait = 0.0
				_goal = -1
				nxt = -1
				_bay = b
				_park = 2
				_park_t = _rng.randf_range(4.0, 120.0)
				_park_lane = l
				_park_want = false
				_cap = _zone_cap(p)
				_net_err = Vector3.ZERO
				_set_active(true)
				_show(0.0, true)
				return
		_park_lane = -1
		var ok := true
		var idx := sg.cars.size()
		for k in sg.cars.size():
			var o: TrafficCar = sg.cars[k]
			if absf(o.s - ps) < 14.0:
				ok = false
				break
			if o.s < ps and idx > k:
				idx = k
		if not ok:
			continue
		if _rush_now != 0.0:
			# rush hour: new cars start out in the homes (morning) or in downtown (evening)
			var q2 := Vector2(p.x, p.z)
			var fit := clampf(q2.distance_to(_town) / 500.0, 0.0, 1.0)
			if _rush_now < 0.0:
				fit = clampf(_home_dist(q2) / 400.0, 0.0, 1.0)
			if _rng.randf() > lerpf(1.0, 0.3 + 0.7 * fit, absf(_rush_now)):
				continue
		seg = l
		s = ps
		v = 0.0
		wait = 0.0
		_goal = -1
		nxt = _choose(l)
		sg.cars.insert(idx, self)
		_cap = _zone_cap(p)
		_net_err = Vector3.ZERO
		_set_active(true)
		_show(0.0, true)
		return


# ======================================================================== awareness
## Players, vehicles, freight trucks and police in the road (they move fast): looked up ten times a
## second. Walkers and animals (many, slow) are sorted into a coarse grid by _scan_walkers instead, and
## a car reads where they are right now when it looks ahead.
static func _scan_obstacles() -> void:
	obstacles.clear()
	_ogrid = {}
	_npc_obs.clear()
	_npc_p.resize(0)
	_zebra_on.clear()
	for k in _occ_obs:
		_occ[k] &= 6
	_occ_obs.resize(0)
	_slow_age += SCAN_EVERY
	if _tree == null:
		return
	for n in _tree.get_nodes_in_group("players"):
		if n.get("seat_vehicle") != null:
			continue  # sitting in a vehicle: the vehicle is the obstacle
		var cb := n as CharacterBody3D
		var pv: Variant = cb.velocity if cb != null else n.get("velocity")
		var pp := (n as Node3D).global_position
		_add_obs([pp, 0.5, pv if pv is Vector3 else Vector3.ZERO, 0, n], false)
		# a player on foot on a zebra crossing, or waiting at its kerb: cars stop and let them cross
		if MapPlan.on():   # --- mape seat --- the plan's crossings (kept as their number)
			var zi := PlanTraffic.zebra_waiting(pp.x, pp.z)
			if zi >= 0 and not _zebra_on.has(zi):
				_zebra_on.append(zi)
			continue
		if not _zebra_box.has_point(Vector2(pp.x, pp.z)):
			continue
		for z in zebras:
			if ((z as Array)[1] as Rect2).has_point(Vector2(pp.x, pp.z)):
				var stripes: Rect2 = ((z as Array)[0] as Rect2).grow(0.3)
				if not _zebra_on.has(stripes):
					_zebra_on.append(stripes)
	# vehicles: moving ones here; parked ones in the slow set (rebuilt once a second, or at once when a
	# parked one starts to move or a new one has parked)
	var vehicles := _tree.get_nodes_in_group("vehicles")
	var slow_dirty := _slow_age >= 1.0
	for n in vehicles:
		var lv := _veh_vel(n)
		if lv.length_squared() < 0.25:
			if not _slow_has.has(n):
				slow_dirty = true
			continue
		if _slow_has.has(n):
			slow_dirty = true
		var size := _veh_dims(n)
		_add_long(n as Node3D, size.x, size.y, lv, 1, false)
	if slow_dirty:
		_rebuild_slow(vehicles)
	for n in _tree.get_nodes_in_group("npc_cars"):
		if not (n as Node3D).visible:
			continue
		var nv: Variant = n.get("vel")
		var nl: Variant = n.get("_len")
		_add_long(n as Node3D, float(nl) if nl is float else 4.2, 1.1, nv if nv is Vector3 else Vector3.ZERO, 2, false)
	for o in test_obstacles:
		_add_obs(o, false)


static func _veh_vel(n: Node) -> Vector3:
	var rb := n as RigidBody3D
	var lv: Variant = rb.linear_velocity if rb != null else n.get("linear_velocity")
	return lv if lv is Vector3 else Vector3.ZERO


static func _veh_dims(n: Node) -> Vector2:
	var size: Variant = _veh_size.get(n)
	if size == null:
		var hw: Variant = n.get("_half_w")
		var ln: Variant = n.get("_length")
		size = Vector2(float(ln) if ln is float else 4.0, float(hw) if hw is float else 1.0)
		_veh_size[n] = size
	return size


## The parked vehicles, again.
static func _rebuild_slow(vehicles: Array) -> void:
	_slow_age = 0.0
	_slow_obs.clear()
	_sgrid = {}
	_slow_has.clear()
	for k in _occ_slow:
		_occ[k] &= 3
	_occ_slow.resize(0)
	for n in vehicles:
		if _veh_vel(n).length_squared() >= 0.25:
			continue
		_slow_has[n] = true
		var size := _veh_dims(n)
		_add_long(n as Node3D, size.x, size.y, Vector3.ZERO, 1, true)


## Cell of the occupancy table at grid cell (ix, iz); -1 = off the table (then always look in the grids).
static func _occ_i(ix: int, iz: int) -> int:
	var a := ix + GRID_N / 2
	var b := iz + GRID_N / 2
	if a < 0 or b < 0 or a >= GRID_N or b >= GRID_N:
		return -1
	return a * GRID_N + b


## Into the moving set (`obstacles`) or the parked set, and into that set's grid.
static func _add_obs(o: Array, slow: bool) -> void:
	var p: Vector3 = o[0]
	var ix := floori(p.x / CELL)
	var iz := floori(p.z / CELL)
	var bit := 4 if slow else 1
	var oi := _occ_i(ix, iz)
	if oi >= 0 and (_occ[oi] & bit) == 0:
		_occ[oi] |= bit
		if slow:
			_occ_slow.append(oi)
		else:
			_occ_obs.append(oi)
	var key := (ix + 2048) * 4096 + iz + 2048
	var g := _sgrid if slow else _ogrid
	var cell: Variant = g.get(key)
	if cell == null:
		g[key] = [o]
	else:
		(cell as Array).append(o)
	if slow:
		_slow_obs.append(o)
	else:
		obstacles.append(o)


## A long thing (vehicle, truck) as a row of circles.
static func _add_long(n: Node3D, length: float, half_w: float, velocity: Vector3, kind: int, slow: bool) -> void:
	if n == null:
		return
	var r := maxf(half_w, 0.8) + 0.15
	var xf := n.global_transform
	var fw := -xf.basis.z
	var half := maxf(0.0, length * 0.5 - r)
	var count := maxi(1, int(ceil(length / 2.4)))
	for k in count:
		var f := 0.0 if count == 1 else lerpf(-half, half, float(k) / float(count - 1))
		var o := [xf.origin + fw * f, r, velocity, kind, n]
		_add_obs(o, slow)
		if kind == 2:
			_npc_obs.append(o)
			_npc_p.append(Vector2((o[0] as Vector3).x, (o[0] as Vector3).z))


static func _wkey(ix: int, iz: int) -> int:
	return (ix + 2048) * 4096 + (iz + 2048)


## Townsfolk and animals into the walker grid (twice a second). Only which cell each one is in is
## kept - a car reads the walker's real position when it looks, so nothing is out of date.
static func _scan_walkers() -> void:
	_wgrid = {}
	for k in _occ_walk:
		_occ[k] &= 5
	_occ_walk.resize(0)
	if _folk == null or not is_instance_valid(_folk):
		return
	if _animals == null:
		_animals = _folk.get_parent().get_node_or_null("Animals")
	_grid_walkers(_folk.get_children(), 0.45)
	if _animals != null and is_instance_valid(_animals):
		_grid_walkers(_animals.get_children(), 0.6)


static func _grid_walkers(list: Array, radius: float) -> void:
	for x in list:
		var w := x as Node3D
		if w == null:
			continue
		var p := w.global_position
		var ix := floori(p.x / CELL)
		var iz := floori(p.z / CELL)
		var oi := _occ_i(ix, iz)
		if oi >= 0 and (_occ[oi] & 2) == 0:
			_occ[oi] |= 2
			_occ_walk.append(oi)
		var key := _wkey(ix, iz)
		var cell: Variant = _wgrid.get(key)
		if cell == null:
			_wgrid[key] = [[w, radius]]
		else:
			(cell as Array).append([w, radius])


## The obstacles of one grid cell (or null) that are within sqrt(r2) of `me`, into `near`.
static func _near_in(cell: Variant, me: Vector3, r2: float, near: Array) -> void:
	if cell == null:
		return
	for o in (cell as Array):
		var d: Vector3 = (o[0] as Vector3) - me
		if d.x * d.x + d.z * d.z < r2 and absf(d.y) < 4.0:
			near.append(o)


## Is anything standing or moving in the road ahead of us? Sets how far we may still roll.
## `walkers` = also townsfolk and animals (not needed where no player can see the car).
func _look(walkers: bool = true) -> void:
	_obs_gap = INF
	_obs_kind = -1
	_obs_v = 0.0
	var me := global_position if _stale else _hx[_hi].origin   # (where the last step put us)
	var look := v * v / (2.0 * BRAKE) + 10.0
	var r2 := (look + 8.0) * (look + 8.0)
	var near: Array = []
	var r := look + 8.0 + 2.0   # (+2 m: a walker may have left its cell since it was sorted)
	var x1 := floori((me.x + r) / CELL)
	var z0 := floori((me.z - r) / CELL)
	var z1 := floori((me.z + r) / CELL)
	var ix := floori((me.x - r) / CELL)
	while ix <= x1:
		var iz := z0
		while iz <= z1:
			var a := ix + (GRID_N >> 1)
			var b := iz + (GRID_N >> 1)
			var here := 7
			if a >= 0 and b >= 0 and a < GRID_N and b < GRID_N and not _occ.is_empty():
				here = _occ[a * GRID_N + b]
			var key := (ix + 2048) * 4096 + iz + 2048
			iz += 1
			if here == 0:
				continue
			if (here & 1) != 0:
				_near_in(_ogrid.get(key), me, r2, near)
			if (here & 4) != 0:
				_near_in(_sgrid.get(key), me, r2, near)
			var cell: Variant = _wgrid.get(key) if walkers and (here & 2) != 0 else null
			if cell != null:
				for e in (cell as Array):
					var wn: Variant = (e as Array)[0]
					if not is_instance_valid(wn):
						continue
					var w := wn as Node3D
					if not w.visible:
						continue
					var wp := w.global_position
					var dw := wp - me
					if dw.x * dw.x + dw.z * dw.z < r2 and absf(dw.y) < 4.0:
						var wv: Variant = w.get("_vel")
						near.append([wp, (e as Array)[1], wv if wv is Vector3 else Vector3.ZERO, 3, w])
		ix += 1
	var zs: Array = []
	for zr in _zebra_on:
		var zc: Vector2 = PlanTraffic.z_c[zr] if zr is int else (zr as Rect2).get_center()
		if zc.distance_squared_to(Vector2(me.x, me.z)) < r2 + 100.0:
			zs.append(zr)
	if near.is_empty() and zs.is_empty():
		return
	var cur := seg
	var off := s
	var nx := nxt
	var d := HALF - 0.4
	while d < look + HALF:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[cur]
		while off + d > sg.length:
			var nextseg := nx if sg.kind == 0 else sg.nexts[0]
			if nextseg < 0:
				return
			off -= sg.length
			cur = nextseg
			nx = -1
			sg = TrafficGraph.segs[cur]
		var pt := TrafficGraph.pos(cur, off + d)
		for zr in zs:
			if (PlanTraffic.on_zebra(zr, pt.x, pt.z, 0.3, 0.3) if zr is int else (zr as Rect2).has_point(Vector2(pt.x, pt.z))):
				# zebra crossing with somebody on it or waiting: stop in front of the stripes - unless we
				# are already on them or too close to stop without slamming the brakes
				var gz := d - HALF - 1.0
				if gz > -0.2 and gz > v * v / (2.0 * HARD) - 0.5 and gz < _obs_gap:
					_obs_gap = maxf(0.0, gz)
					_obs_kind = 4
					_obs_v = 0.0
		for o in near:
			var op: Vector3 = o[0]
			var rr: float = float(o[1]) + 1.15
			var dx := op.x - pt.x
			var dz := op.z - pt.z
			if dx * dx + dz * dz < rr * rr:
				var g := d - HALF - float(o[1]) - 1.2
				if g < _obs_gap:
					_obs_gap = g
					_obs_kind = int(o[3])
					_obs_v = maxf(0.0, (o[2] as Vector3).dot(_fwd))
		if _obs_gap < INF:
			return
		d += 2.0


## Beep! (someone is standing in the road)
func _honk() -> void:
	_honked = true
	if DisplayServer.get_name() == "headless" or Settings.cl_bot or _horn_stream == null:
		return
	if _horn == null:
		_horn = AudioStreamPlayer3D.new()
		_horn.stream = _horn_stream
		_horn.bus = "SFX"
		_horn.unit_size = 8.0
		_horn.max_distance = 60.0
		_horn.volume_db = -7.0
		_horn.pitch_scale = randf_range(0.95, 1.25)
		_vis.add_child(_horn)
	_horn.play()


# ======================================================================== multiplayer (client side)
## The host says where this car is (see TrafficHub). We keep showing it where we had it and slide
## the difference away, so nothing jumps.
func net_set(nseg: int, ns: float, nv: float, flags: int) -> void:
	var had := active
	var sg: TrafficGraph.Seg = TrafficGraph.segs[nseg]
	braking = (flags & 1) != 0
	var ni := (flags >> 1) & 3
	var pk := (flags >> 6) & 3   # --- mape seat --- kerb bays
	if pk != 0 or _park != 0:
		_net_park(pk, nseg, ns, ni)
		if pk != 0:
			ni = 0
	var hnxt := sg.nexts[ni - 1] if sg.kind == 0 and ni > 0 and ni <= sg.nexts.size() else -1
	blink = ((flags >> 3) & 3) - 1
	var h := (flags >> 5) & 1
	if _net_honks >= 0 and h != _net_honks:
		_honk()
	_net_honks = h
	_net_age = 0.0
	_host_v = nv
	if not had:
		seg = nseg
		s = clampf(ns, 0.0, sg.length)
		v = nv
		nxt = hnxt
		_err_s = 0.0
		_corr_v = 0.0
		_net_err = Vector3.ZERO
		_set_active(true)
		_show(0.0, true)
		return
	# the host's numbers are for right now; our last glide step was a moment ago: count back to it
	var back := clampf(_sim_t - _t_last, 0.0, 0.5)
	var hs := clampf(ns - nv * back, 0.0, sg.length)
	# how far along the road the host has the car compared with us (same piece of road, or the next one)
	var err := INF
	var mine: TrafficGraph.Seg = TrafficGraph.segs[seg]
	var my_next := nxt if mine.kind == 0 else int(mine.nexts[0])
	var host_next := hnxt if sg.kind == 0 else int(sg.nexts[0])
	if nseg == seg:
		err = hs - s
		nxt = hnxt
	elif my_next == nseg:
		err = (mine.length - s) + hs
	elif host_next == seg:
		err = -((sg.length - hs) + s)
	var near_cam := _cam_ok and _vis.global_position.distance_squared_to(_cam) < 60.0 * 60.0
	if err != INF:
		TrafficHub.err_sum += absf(err)
		TrafficHub.err_n += 1
		TrafficHub.err_max = maxf(TrafficHub.err_max, absf(err))
		if absf(err) > 8.0 and not near_cam:
			_snap_to(nseg, hs, nv, hnxt)   # out of sight: a jump is better than a long slide
			return
		_err_s = err
		_err_slow = absf(err) > 8.0
		return
	# a different piece of road altogether (the host's car turned another way): out of sight jump there,
	# in view take the new place and slide the difference away slowly
	TrafficHub.err_n += 1
	if not near_cam:
		_snap_to(nseg, hs, nv, hnxt)
		return
	var old := TrafficGraph.pos(seg, s) + _net_err
	seg = nseg
	s = hs
	nxt = hnxt
	_err_s = 0.0
	_net_err = old - TrafficGraph.pos(seg, s)
	TrafficHub.err_sum += _net_err.length()
	TrafficHub.err_max = maxf(TrafficHub.err_max, _net_err.length())


## --- mape seat --- Friends' PCs: which kerb bay the host's car is pulling into, standing in or leaving.
func _net_park(pk: int, nseg: int, ns: float, k: int) -> void:
	if pk == 0 or not MapPlan.on():
		_park = 0
		_bay = -1
		return
	if pk == 3 and _park >= 2 and _bay >= 0 and PlanTraffic.dyn_lane[_bay] == nseg:
		_park = 3   # keeps the bay it stood in
		return
	var b := PlanTraffic.bay_from(nseg, ns, pk, k)
	_park = pk if b >= 0 else 0
	_bay = b


func _snap_to(nseg: int, ns: float, nv: float, hnxt: int) -> void:
	seg = nseg
	s = ns
	v = nv
	nxt = hnxt
	_err_s = 0.0
	_corr_v = 0.0
	_net_err = Vector3.ZERO
	_show(0.0, true)


## What net_set() needs, packed into one byte.
func net_flags() -> int:
	var ni := 0
	if _park != 0:   # --- mape seat --- in or at a kerb bay: bits 1-2 say which bay, bits 6-7 how far
		ni = PlanTraffic.bay_index(seg, s, _park, _bay)
	elif nxt >= 0:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[seg]
		if sg.kind == 0:
			ni = sg.nexts.find(nxt) + 1
	return (1 if braking else 0) | (ni << 1) | ((blink + 1) << 3) | ((honks & 1) << 5) | (_park << 6)


## Clients, one physics tick: between the host's messages every car keeps rolling along its lane, in
## glide steps at the same pace as the host's brain steps (often near the player, rarely far away);
## the picture glides between them (draw_all) and cars near the player have their body moved.
static func client_tick(delta: float) -> void:
	_sim_t += delta
	_tick_len = delta
	var now := _sim_t
	_ply_t -= delta
	if _ply_t <= 0.0:
		_ply_t = 0.05
		_refresh_players()
	var lights := false
	_mg_t += delta
	if _mg_t >= MANAGE_EVERY:
		_mg_t = fmod(_mg_t, MANAGE_EVERY)
		lights = true
		_mg_night = Game.active and Game.is_night()
	if lights:
		for x in cars:
			var c: TrafficCar = x
			if c.active and c._lights_on != _mg_night:
				c._lights_on = _mg_night
				c._lights.visible = _mg_night
	_run_wheel(now, delta, true)
	for c in _solids:
		if not c._body_still:
			c._place_body(now)


func _glide_step(now: float, tick: float) -> void:
	var dt := clampf(now - _t_last, 0.0, 0.5)
	_t_last = now
	stat_thinks += 1
	_net_age += dt
	if _net_age > 3.0:
		_set_active(false)  # the host stopped talking about it: it left the road
		return
	_pace(dt, tick)
	_glide(dt)
	_place(dt)
	_after_step()
	_set_next(now + _h)


## A client car keeps rolling along its lane at its own speed (which follows the host's speed gently);
## the host's corrections only come in as `_err_s`, bled in by time and never faster than 1.5 m/s or a
## quarter of the car's speed. A standing car is only nudged when it is more than 0.5 m off (queues do
## not shuffle), and a car is never pulled backwards: it slows down instead.
func _glide(dt: float) -> void:
	if braking:
		_host_v = maxf(0.0, _host_v - BRAKE * dt)
	if _net_age > 1.5:
		_host_v = maxf(0.0, _host_v - 4.0 * dt)
	v = move_toward(v, _host_v, (6.0 if _host_v < v else 3.0) * dt)
	var want := 0.0
	if dt > 0.0 and absf(_err_s) > 0.02 and not (v < 0.3 and absf(_err_s) < 0.5):
		want = _err_s * (1.0 - exp(-dt / (1.0 if _err_slow else 0.35))) / dt
		var cap := maxf(1.5, v * 0.25)
		want = clampf(want, -minf(cap, v), cap)   # behind the host: slow down, at most to a stop
	_corr_v = move_toward(_corr_v, want, 4.0 * dt)
	var ds := maxf(0.0, (v + _corr_v) * dt)
	_err_s -= ds - v * dt
	var sg: TrafficGraph.Seg = TrafficGraph.segs[seg]
	s += ds
	while s >= sg.length:
		var nx := nxt if sg.kind == 0 else sg.nexts[0]
		if nx < 0:
			s = sg.length - 0.01
			v = 0.0
			break
		s -= sg.length
		seg = nx
		nxt = -1
		sg = TrafficGraph.segs[seg]
	if _net_err != Vector3.ZERO:
		_net_err *= exp(-dt / 1.0)
		if _net_err.length_squared() < 0.0004:
			_net_err = Vector3.ZERO
