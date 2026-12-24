extends RefCounted
## Unit checks for the freight heist and the Sheriff: path finding, corner and arrival speeds,
## how long a bust takes and when the police have lost you. Called from tests/test_runner.gd.

const PoliceNav := preload("res://scripts/police_nav.gd")


static func run(check: Callable) -> void:
	_test_grid_paths(check)
	_test_road_paths(check)
	_test_speeds(check)
	_test_bust_timing(check)
	_test_escape_rule(check)


## A wall from (3,-4) to (3,4) with one gap at (3,2).
static func _wall() -> Dictionary:
	var walls: Dictionary = {}
	for y in range(-4, 5):
		if y != 2:
			walls[Vector2i(3, y)] = true
	return walls


static func _test_grid_paths(check: Callable) -> void:
	var open := func(_c: Vector2i) -> bool: return false
	var straight := PoliceNav.astar(Vector2i(0, 0), Vector2i(5, 0), open)
	check.call(straight.size() == 6 and straight[0] == Vector2i(0, 0) and straight[5] == Vector2i(5, 0), "police path: straight line over open ground")
	var diag := PoliceNav.astar(Vector2i(0, 0), Vector2i(4, 4), open)
	check.call(diag.size() == 5, "police path: goes diagonally over open ground")

	var walls := _wall()
	var blocked := func(c: Vector2i) -> bool: return walls.has(c)
	var path := PoliceNav.astar(Vector2i(0, 0), Vector2i(6, 0), blocked)
	var through_gap := false
	var in_wall := false
	for c in path:
		through_gap = through_gap or c == Vector2i(3, 2)
		in_wall = in_wall or walls.has(c)
	check.call(path[path.size() - 1] == Vector2i(6, 0), "police path: reaches the far side of a wall")
	check.call(through_gap and not in_wall, "police path: uses the gap, never a wall cell")
	var jumps := false
	for i in range(1, path.size()):
		var d := path[i] - path[i - 1]
		jumps = jumps or absi(d.x) > 1 or absi(d.y) > 1
		# a diagonal step may not squeeze between two corners
		if d.x != 0 and d.y != 0:
			in_wall = in_wall or walls.has(path[i - 1] + Vector2i(d.x, 0)) or walls.has(path[i - 1] + Vector2i(0, d.y))
	check.call(not jumps and not in_wall, "police path: one cell at a time, no corner cutting")

	# one blocked cell beside the start: the diagonal past its corner is not allowed
	var one := {Vector2i(1, 0): true}
	var round_it := PoliceNav.astar(Vector2i(0, 0), Vector2i(1, 1), func(c: Vector2i) -> bool: return one.has(c))
	check.call(round_it.size() == 3 and round_it[1] == Vector2i(0, 1), "police path: goes round a corner, not through it")

	# the goal is walled in: we get the way to the closest free cell, and it ends quickly
	var box: Dictionary = {}
	for x in range(8, 13):
		for y in range(-2, 3):
			if absi(x - 10) == 2 or absi(y) == 2:
				box[Vector2i(x, y)] = true
	var shut := PoliceNav.astar(Vector2i(0, 0), Vector2i(10, 0), func(c: Vector2i) -> bool: return box.has(c), 400)
	var last: Vector2i = shut[shut.size() - 1]
	check.call(last != Vector2i(10, 0) and not box.has(last) and absi(last.x - 10) <= 3, "police path: walled-in goal gives the closest spot outside")
	# the car itself may stand on a blocked cell (squeezed against a wall)
	var from_wall := PoliceNav.astar(Vector2i(3, 0), Vector2i(6, 0), blocked)
	check.call(from_wall[from_wall.size() - 1] == Vector2i(6, 0), "police path: can start from a blocked cell")

	check.call(PoliceNav.line_free(Vector2i(0, 0), Vector2i(2, 0), blocked), "line of cells: free before the wall")
	check.call(not PoliceNav.line_free(Vector2i(0, 0), Vector2i(6, 0), blocked), "line of cells: the wall blocks it")
	check.call(PoliceNav.line_free(Vector2i(0, 2), Vector2i(6, 2), blocked), "line of cells: free through the gap")
	var cut := PoliceNav.smooth(straight, open)
	check.call(cut.size() == 2 and cut[0] == Vector2i(0, 0) and cut[1] == Vector2i(5, 0), "path smoothing: a straight run becomes one leg")
	var bent := PoliceNav.smooth(path, blocked)
	var legs_ok := bent.size() >= 3 and bent.size() < path.size()
	for i in range(1, bent.size()):
		legs_ok = legs_ok and PoliceNav.line_free(bent[i - 1], bent[i], blocked)
	check.call(legs_ok, "path smoothing: fewer points, and no leg crosses the wall")
	check.call(PoliceNav.cell_of(PoliceNav.cell_center(Vector2i(-7, 12))) == Vector2i(-7, 12), "grid cell <-> world position")


## A hand-made road map: an L of three points plus a far-away dead end.
static func _test_road_paths(check: Callable) -> void:
	var old := Heist.roads
	var r := AStar3D.new()
	r.add_point(0, Vector3(0, 0, 0))
	r.add_point(1, Vector3(50, 0, 0))
	r.add_point(2, Vector3(50, 0, 50))
	r.add_point(3, Vector3(0, 0, 50))
	r.connect_points(0, 1)
	r.connect_points(1, 2)
	r.connect_points(2, 3)
	Heist.roads = r
	var way := Heist.road_path(Vector3(2, 0, 3), Vector3(3, 0, 46))
	check.call(way.size() == 4 and way[1] == Vector3(50, 0, 0), "road path: follows the roads, not the straight line")
	r.connect_points(0, 3)
	way = Heist.road_path(Vector3(2, 0, 3), Vector3(3, 0, 46))
	check.call(way.size() == 2, "road path: takes the short road when there is one")
	r.set_point_disabled(3, true)
	way = Heist.road_path(Vector3(2, 0, 3), Vector3(20, 0, 50))
	check.call(way.size() == 3 and way[2] == Vector3(50, 0, 50), "road path: a switched-off point is left out")
	Heist.roads = old
	check.call(is_equal_approx(Heist.path_len(PackedVector3Array([Vector3(3, 0, 0), Vector3(3, 5, 4)]), Vector3.ZERO), 7.0), "road path: length is measured along the ground")
	check.call(Heist.is_detour(400.0, 80.0) and not Heist.is_detour(150.0, 80.0), "road path: a way four times too long counts as a detour")


static func _test_speeds(check: Callable) -> void:
	var top := PoliceCar.MAX_SPEED
	# far away: flat out. Right behind a parked car / a standing player: stopped, not on top of them
	check.call(is_equal_approx(PoliceCar.arrive_speed(100.0, 0.0, true), top), "police speed: flat out when far away")
	check.call(PoliceCar.arrive_speed(5.8, 0.0, true) == 0.0, "police speed: stops behind a standing car")
	check.call(PoliceCar.arrive_speed(4.4, 0.0, false) == 0.0, "police speed: stops in front of someone on foot")
	check.call(PoliceCar.arrive_speed(2.0, -6.0, true) == 0.0, "police speed: never rams a car coming at it")
	check.call(is_equal_approx(PoliceCar.arrive_speed(5.8, 9.0, true), 9.0), "police speed: matches the speed of the car in front")
	var mid := PoliceCar.arrive_speed(12.0, 0.0, true)
	check.call(mid > 2.0 and mid < top, "police speed: slows down on the last metres")
	check.call(PoliceCar.arrive_speed(500.0, 40.0, true) <= top, "police speed: never over the top speed")

	# a right-angle bend 40 m ahead
	var path := PackedVector3Array([Vector3(0, 0, -10), Vector3(0, 0, -40), Vector3(30, 0, -40)])
	check.call(is_equal_approx(PoliceCar.path_speed(path, 0, Vector3.ZERO, top), top), "corner speed: full speed 40 m before a bend")
	var near := PoliceCar.path_speed(path, 1, Vector3(0, 0, -30), top)
	check.call(near > PoliceCar.CORNER_SPEED and near < top, "corner speed: braking 10 m before the bend")
	check.call(is_equal_approx(PoliceCar.path_speed(path, 1, Vector3(0, 0, -38), top), PoliceCar.CORNER_SPEED), "corner speed: slow through the bend")
	var line := PackedVector3Array([Vector3(0, 0, -10), Vector3(0, 0, -40), Vector3(0, 0, -90)])
	check.call(is_equal_approx(PoliceCar.path_speed(line, 0, Vector3.ZERO, top), top), "corner speed: full speed on a straight road")
	check.call(is_equal_approx(PoliceCar.path_speed(PackedVector3Array(), 0, Vector3.ZERO, top), top), "corner speed: an empty path does not break it")
	check.call(is_zero_approx(PoliceCar.yaw_to(Vector3.ZERO, Vector3(0, 0, -5))), "police heading: -Z is straight ahead")
	check.call(is_equal_approx(PoliceCar.yaw_to(Vector3.ZERO, Vector3(5, 0, 0)), -PI * 0.5), "police heading: +X is a quarter turn right")


## Seconds until "BUSTED!" with the meter filling at bust_rate() the whole time.
static func _bust_secs(in_car: bool, nearest: float, speed: float) -> float:
	var rate := Heist.bust_rate(in_car, nearest, speed)
	return INF if rate <= 0.0 else 1.0 / rate


static func _test_bust_timing(check: Callable) -> void:
	check.call(is_equal_approx(_bust_secs(true, 5.0, 0.0), 2.0), "bust: boxed in and stopped = 2 s")
	check.call(is_equal_approx(_bust_secs(true, 8.0, 10.0), 4.0), "bust: crawling with a cruiser on the bumper = 4 s")
	check.call(_bust_secs(true, 5.0, 15.0) == INF, "bust: never while really driving")
	check.call(_bust_secs(true, 20.0, 0.0) == INF, "bust: never with the police 20 m away")
	check.call(_bust_secs(false, 3.0, 0.0) < 1.0, "bust: caught on foot in under a second")
	check.call(is_equal_approx(_bust_secs(false, 10.0, 5.0), 2.5), "bust: on foot near a cruiser = 2.5 s")
	check.call(_bust_secs(false, 20.0, 0.0) == INF, "bust: on foot 20 m away is safe")
	# closer is never slower to bust than further away
	var ok := true
	for in_car: bool in [true, false]:
		var prev := INF
		for d: float in [40.0, 12.0, 9.0, 7.0, 5.0, 2.0]:
			var s := _bust_secs(in_car, d, 0.0)
			ok = ok and s <= prev
			prev = s
	check.call(ok, "bust: the closer the police, the quicker")


static func _test_escape_rule(check: Callable) -> void:
	check.call(Heist.is_hidden(Heist.LOSE_DIST + 5.0, true), "escape: far enough away counts even in plain sight")
	check.call(Heist.is_hidden(Heist.HIDE_DIST + 10.0, false), "escape: out of sight and not close counts")
	check.call(not Heist.is_hidden(Heist.HIDE_DIST + 10.0, true), "escape: in sight at 40 m does not count")
	check.call(not Heist.is_hidden(Heist.HIDE_DIST - 10.0, false), "escape: hiding right next to a cruiser does not count")
