class_name TrafficTests
extends RefCounted
## Unit tests for the town traffic: the lane graph, the right-of-way rule, the network message and
## a short drive. Called from tests/test_runner.gd with its check() function.


static func run(host: Node, check: Callable) -> void:
	_graph(check)
	_right_of_way(check)
	_rush_hours(check)
	_drive(host, check)
	_deadlock(host, check)
	_lights(host, check)
	_stepping(host, check)
	# --- mape seat --- the traffic of the new map (lanes from the plan): tests/plan_traffic_tests.gd
	(load("res://tests/plan_traffic_tests.gd") as GDScript).call("run", host, check)


## Think slowly, move smoothly (TrafficCar.host_tick): the same car driven with 120, 30 and 5 brain steps a
## second ends in nearly the same place; a red light still stops a car that steps 5 times a second; a lane
## somebody stands in still makes a tidy queue; the picture glides evenly between brain steps.
static func _stepping(host: Node, check: Callable) -> void:
	var holder := Node3D.new()
	host.add_child(holder)
	TrafficCar.fast = false
	TrafficCar.level_override = 0.0
	TrafficCar.spawn_all(holder)   # level 0: nobody out
	TrafficCar.always_full = true
	var keep_axes: Dictionary = TrafficLights.axis_of
	var tick := 1.0 / 120.0
	# the longest open lane of the main street
	var lane := -1
	for l in TrafficGraph.lanes:
		var g: TrafficGraph.Seg = TrafficGraph.segs[l]
		if g.road == 0 and not TrafficGraph.is_closed(l) and (lane < 0 or g.length > (TrafficGraph.segs[lane] as TrafficGraph.Seg).length):
			lane = l
	var car: TrafficCar = TrafficCar.cars[0]
	# 1) one car, 60 s, three brain rates (lights off for this one: nothing depends on their phase)
	TrafficLights.axis_of = {}
	var ends: Array = []
	var odos: Array = []
	for rate: float in [120.0, 30.0, 5.0]:
		_put_car(car, lane, 10.0, 0.0)
		TrafficCar.rate_override = rate
		var steps0 := TrafficCar.stat_thinks
		for k in 7200:
			TrafficCar.host_tick(tick)
		ends.append(car.where())
		odos.append(car.odo)
		print("[traffic] stepping test: %.0f brain steps a second -> %.0f steps in 60 s, drove %.1f m, ends at (%.1f, %.1f)" % [
			rate, float(TrafficCar.stat_thinks - steps0), car.odo, car.where().x, car.where().z])
	var d30 := (ends[1] as Vector3).distance_to(ends[0])
	var d5 := (ends[2] as Vector3).distance_to(ends[0])
	check.call(float(odos[0]) > 300.0 and d30 < 8.0 and d5 < 15.0 and absf(float(odos[2]) - float(odos[0])) < 0.03 * float(odos[0]),
		"stepping: 60 s of driving at 120 / 30 / 5 brain steps a second ends in nearly the same place (%.0f m driven; %.1f m and %.1f m apart)" % [float(odos[0]), d30, d5])
	TrafficLights.axis_of = keep_axes
	# 2) a red light stops a car that steps only 5 times a second, at the line; on green it goes
	var js := TrafficLights.junctions
	if not js.is_empty():
		var jid: int = js[0]
		var j0: TrafficGraph.Junction = TrafficGraph.nodes[jid]
		var ll := j0.ins[0]
		for a in j0.ins:
			if (TrafficGraph.segs[a] as TrafficGraph.Seg).length > 40.0:
				ll = a
				break
		var times := _light_times(jid, int(TrafficLights.axis_of[ll]))
		var sg: TrafficGraph.Seg = TrafficGraph.segs[ll]
		_put_car(car, ll, maxf(TrafficCar.HALF + 0.5, sg.length - 38.0), 7.0)
		car.nxt = sg.nexts[0]
		TrafficCar.rate_override = 5.0
		TrafficLights.t_override = times.x
		for k in 1200:
			TrafficCar.host_tick(tick)
		var ls := TrafficCar.line_stop(ll)
		var stopped := car.seg == ll and car.v < 0.3 and car.s <= sg.length - ls + 0.05 and car.s > sg.length - ls - 1.5
		check.call(times.x >= 0.0 and stopped, "stepping: at 5 brain steps a second a car still stops at the line on red (%.1f m before it, speed %.1f)" % [sg.length - ls - car.s, car.v])
		TrafficLights.t_override = times.y
		for k in 1200:
			TrafficCar.host_tick(tick)
		check.call(times.y >= 0.0 and car.seg != ll, "stepping: ... and drives on when it turns green")
		TrafficLights.t_override = NAN
	# 3) somebody stands in the lane: five cars queue up behind, nobody too close, nobody inside another
	var lsg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var block := lsg.length * 0.75
	for rate: float in [30.0, 5.0]:
		_put_car(car, lane, block - 30.0, 8.0)
		var queue: Array = [car]
		for k in range(1, 5):
			var c: TrafficCar = TrafficCar.cars[k]
			_put_car(c, lane, block - 30.0 - 14.0 * float(k), 8.0, false)
			queue.append(c)
		TrafficCar.test_obstacles = [[TrafficGraph.pos(lane, block), 0.5, Vector3.ZERO, 0, null]]
		TrafficCar.rate_override = rate
		for k in 3000:   # 25 s
			TrafficCar.host_tick(tick)
		var ok := true
		var gaps := PackedStringArray()
		var front := block - car.s - TrafficCar.HALF
		gaps.append("%.1f" % front)
		if front < 0.3 or front > 6.0:
			ok = false
		for k in range(1, queue.size()):
			var a: TrafficCar = queue[k - 1]
			var b: TrafficCar = queue[k]
			var g := a.s - b.s - TrafficCar.CAR_LEN
			gaps.append("%.1f" % g)
			if b.seg != lane or a.seg != lane or b.v > 0.3 or g < 0.5 or g > 6.0:
				ok = false
		check.call(ok, "stepping: at %.0f brain steps a second five cars queue behind somebody standing in the road (gaps %s m)" % [rate, ", ".join(gaps)])
		TrafficCar.test_obstacles = []
		for k in range(1, 5):
			(TrafficCar.cars[k] as TrafficCar)._despawn()
	# 4) the picture between brain steps: a car cruising with 5 brain steps a second, looked at 144 times a
	#    second - even speed, never standing still, never jumping
	_put_car(car, lane, 10.0, 10.0)
	TrafficCar.rate_override = 5.0
	for k in 600:
		TrafficCar.host_tick(tick)
	var t0 := TrafficCar._sim_t - 1.0
	var prev := car._sample(t0 - car._lag).origin
	var lo := INF
	var hi := 0.0
	var jump := 0.0
	var last_sp := -1.0
	for k in range(1, 145):
		var at := car._sample(t0 + float(k) / 144.0 - car._lag).origin
		var sp := at.distance_to(prev) * 144.0
		prev = at
		lo = minf(lo, sp)
		hi = maxf(hi, sp)
		if last_sp >= 0.0:
			jump = maxf(jump, absf(sp - last_sp))
		last_sp = sp
	check.call(lo > 3.0 and jump < 1.0, "stepping: between brain steps (5 a second) the picture glides evenly at 144 pictures a second (speed %.1f..%.1f m/s, biggest change %.2f m/s)" % [lo, hi, jump])
	TrafficCar.rate_override = 0.0
	TrafficCar.always_full = false
	_tidy(holder)


## Put car `c` alone on `lane` at `at` metres doing `speed` (and forget every queue and junction first).
static func _put_car(c: TrafficCar, lane: int, at: float, speed: float, clear: bool = true) -> void:
	if clear:
		for nd in TrafficGraph.nodes:
			(nd as TrafficGraph.Junction).clear()
		for sg in TrafficGraph.segs:
			(sg as TrafficGraph.Seg).cars.clear()
		for x in TrafficCar.cars:
			var o: TrafficCar = x
			if o.active:
				o._set_active(false)
		TrafficCar._rng.seed = 77
		TrafficCar._jcur = 0
		TrafficCar._jacc = 0.0
	c._res = -1
	c._asked = -1
	c._leaving = -1
	c._hold_t = 0.0
	c._ask_t = 0.0
	c.seg = lane
	c.s = at
	c.v = speed
	c.nxt = -1
	c.wait = 0.0
	c.odo = 0.0
	c._obs_gap = INF
	c._obs_kind = -1
	c._cap_t = 0.0
	c.want = 0.0
	(TrafficGraph.segs[lane] as TrafficGraph.Seg).cars.append(c)
	c._set_active(true)
	c._show(0.0, true)


## A moment (light clock) when this light is surely red for 12 s, and one when it is surely green for 12 s.
static func _light_times(jid: int, ax: int) -> Vector2:
	var red_t := -1.0
	var green_t := -1.0
	var tt := 12.0 * 60.0
	while tt < 12.0 * 60.0 + TrafficLights.CYCLE and (red_t < 0.0 or green_t < 0.0):
		var all_red := true
		var all_green := true
		for k in 60:
			var st := TrafficLights.phase(jid, ax, tt + float(k) * 0.2)
			all_red = all_red and st == TrafficLights.RED
			all_green = all_green and st == TrafficLights.GREEN
		if all_red and red_t < 0.0:
			red_t = tt
		if all_green and green_t < 0.0:
			green_t = tt
		tt += 0.5
	return Vector2(red_t, green_t)


## Traffic lights: the colour is a pure function of the clock, crossing roads are never green together,
## a car stops on red and goes on green.
static func _lights(host: Node, check: Callable) -> void:
	var holder := Node3D.new()
	host.add_child(holder)
	TrafficCar.fast = true
	TrafficCar.level_override = 0.0
	TrafficCar.spawn_all(holder)
	var js := TrafficLights.junctions
	check.call(js.size() >= 4 and js.size() <= TrafficLights.MAX_LIGHTS, "traffic lights: %d junctions have lights" % js.size())
	var arms_ok := true
	for k in js:
		var j: TrafficGraph.Junction = TrafficGraph.nodes[k]
		if j.edges.size() < 3 or j.edges.size() > 4:
			arms_ok = false
		var axes := {}
		for a in j.ins:
			if not TrafficLights.axis_of.has(a):
				arms_ok = false
			axes[TrafficLights.axis_of.get(a, -1)] = true
		if not (axes.has(0) and axes.has(1)):
			arms_ok = false
	check.call(arms_ok, "traffic lights: only crossings with 3 or 4 arms, every arm has a light, two roads take turns")
	var never_both := true
	var adds_up := true
	var greens := [0, 0]
	var steps := 0
	for k in js:
		for base in [12.0 * 60.0, 8.25 * 60.0, 17.5 * 60.0, 3.0 * 60.0 + 1440.0 * 4.0]:
			var t := float(base)
			while t < float(base) + TrafficLights.CYCLE:
				var a := TrafficLights.phase(k, 0, t)
				var b := TrafficLights.phase(k, 1, t)
				if a != TrafficLights.RED and b != TrafficLights.RED:
					never_both = false
				if a != TrafficLights.phase(k, 0, t + TrafficLights.CYCLE) and absf(TrafficCar.rush_at(fposmod(t / 60.0, 24.0))) < 0.01:
					adds_up = false
				if float(base) == 12.0 * 60.0:
					greens[0] += 1 if a == TrafficLights.GREEN else 0
					greens[1] += 1 if b == TrafficLights.GREEN else 0
					steps += 1
				t += 0.25
	check.call(never_both, "traffic lights: two crossing roads never have green or amber at the same time")
	var share0 := float(greens[0]) / maxf(1.0, float(steps))
	check.call(adds_up and absf(share0 - TrafficLights.GREEN_T / TrafficLights.CYCLE) < 0.03 and absf(float(greens[1]) / maxf(1.0, float(steps)) - share0) < 0.03,
		"traffic lights: the cycle adds up (green %.0f%% each way at noon, repeats every %.0f s)" % [share0 * 100.0, TrafficLights.CYCLE])
	var rush_main := 0
	var rush_side := 0
	var t2 := 8.25 * 60.0
	while t2 < 8.25 * 60.0 + TrafficLights.CYCLE:
		rush_main += 1 if TrafficLights.phase(js[0], 0, t2) == TrafficLights.GREEN else 0
		rush_side += 1 if TrafficLights.phase(js[0], 1, t2) == TrafficLights.GREEN else 0
		t2 += 0.25
	check.call(rush_main > rush_side, "traffic lights: in the rush hour the main road gets the longer green")
	check.call(TrafficLights.phase(js[0], 0, 777.7) == TrafficLights.phase(js[0], 0, 777.7), "traffic lights: same clock, same colour (nothing random)")
	# a car comes up to a red light: it stops at the line; on green it drives on
	var jid: int = js[0]
	var j0: TrafficGraph.Junction = TrafficGraph.nodes[jid]
	var lane := -1
	for a in j0.ins:
		if (TrafficGraph.segs[a] as TrafficGraph.Seg).length > 40.0:
			lane = a
			break
	if lane < 0:
		lane = j0.ins[0]
	var ax: int = TrafficLights.axis_of[lane]
	var red_t := -1.0
	var green_t := -1.0
	var tt := 12.0 * 60.0
	while tt < 12.0 * 60.0 + TrafficLights.CYCLE and (red_t < 0.0 or green_t < 0.0):
		var all_red := true
		var all_green := true
		for k in 60:
			var st := TrafficLights.phase(jid, ax, tt + float(k) * 0.2)
			all_red = all_red and st == TrafficLights.RED
			all_green = all_green and st == TrafficLights.GREEN
		if all_red and red_t < 0.0:
			red_t = tt
		if all_green and green_t < 0.0:
			green_t = tt
		tt += 0.5
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var car: TrafficCar = TrafficCar.cars[0]
	car.want = 0.0
	car.seg = lane
	car.s = maxf(TrafficCar.HALF + 0.5, sg.length - 38.0)
	car.v = 7.0
	car.nxt = sg.nexts[0]
	sg.cars.append(car)
	car._set_active(true)
	TrafficLights.t_override = red_t
	for step in 300:   # 10 s of red
		TrafficCar.step_all(1.0 / 30.0)
	var ls := TrafficCar.line_stop(lane)
	var stopped := car.seg == lane and car.v < 0.3 and car.s <= sg.length - ls + 0.05 and car.s > sg.length - ls - 1.5
	check.call(red_t >= 0.0 and stopped, "traffic lights: a car stops at the stop line on red (%.1f m before the line, speed %.1f)" % [sg.length - ls - car.s, car.v])
	# downtown: a car waiting at a junction never stands on a zebra crossing
	var on_zebra := 0
	for l in TrafficGraph.lanes:
		var L := (TrafficGraph.segs[l] as TrafficGraph.Seg).length
		var front := L - TrafficCar.line_stop(l) + TrafficCar.HALF
		for d in [0.0, -0.9, -1.8, -2.7]:
			var p := TrafficGraph.pos(l, front + float(d))
			for z in TrafficCar.zebras:
				if ((z as Array)[0] as Rect2).has_point(Vector2(p.x, p.z)):
					on_zebra += 1
	# the stop lines the roads helper painted in New Evergreen (FINDINGS 02:47): the front bumper stops behind them
	var lines := [Vector2(196.8, 328.4), Vector2(213.2, 323.6), Vector2(202.6, 315.8), Vector2(207.4, 336.2),
		Vector2(241.8, 328.4), Vector2(258.2, 323.6), Vector2(247.6, 315.8), Vector2(252.4, 336.2),
		Vector2(292.6, 289.3), Vector2(285.8, 299.4), Vector2(304.2, 294.6),
		Vector2(331.8, 328.4), Vector2(337.6, 315.8), Vector2(342.4, 336.2)]
	var behind_ok := 0
	var worst := ""
	for P in lines:
		var best := -1
		var bd := INF
		for l in TrafficGraph.lanes:
			var sgl: TrafficGraph.Seg = TrafficGraph.segs[l]
			var dd := sgl.pts[sgl.pts.size() - 1].distance_to(P)
			if dd < bd:
				bd = dd
				best = l
		if best < 0 or bd > 4.0:
			worst += " no lane at %s;" % P
			continue
		var Lb := (TrafficGraph.segs[best] as TrafficGraph.Seg).length
		var dv := TrafficGraph.dir(best, Lb)
		var fp := TrafficGraph.pos(best, Lb - TrafficCar.line_stop(best) + TrafficCar.HALF)
		var behind: float = ((P as Vector2) - Vector2(fp.x, fp.z)).dot(Vector2(dv.x, dv.z))
		if behind >= 0.15 and behind <= 0.8:
			behind_ok += 1
		else:
			worst += " %s: %.2f m;" % [P, behind]
	check.call(behind_ok == lines.size(), "traffic lights: in New Evergreen the front bumper stops 0.15-0.8 m behind each painted stop line (%d of %d)%s" % [behind_ok, lines.size(), worst])
	check.call(not TrafficCar.zebras.is_empty() and on_zebra == 0, "traffic lights: a car waiting at the line stands before the zebra crossing, never on it (%d)" % on_zebra)
	check.call(car._at_red, "traffic lights: waiting at a red light counts as a normal wait (not a jam for the breaker)")
	TrafficLights.t_override = green_t
	for step in 300:   # 10 s of green
		TrafficCar.step_all(1.0 / 30.0)
	check.call(green_t >= 0.0 and car.seg != lane, "traffic lights: on green the car drives on")
	TrafficLights.t_override = NAN
	_tidy(holder)


## The rush-hour timetable on the game clock, and which way the drivers go.
static func _rush_hours(check: Callable) -> void:
	var night := TrafficCar.level_at(3.0)
	var noon := TrafficCar.level_at(12.0)
	check.call(night < 0.15 and TrafficCar.level_at(23.5) < 0.2, "rush hours: calm at night (%.2f of the cars at 03:00)" % night)
	check.call(TrafficCar.level_at(8.25) >= 0.99 and TrafficCar.level_at(17.5) >= 0.99, "rush hours: every car out at 08:15 and 17:30")
	check.call(noon > night * 3.0 and noon < 0.8, "rush hours: the middle of the day is in between (%.2f)" % noon)
	check.call(TrafficCar.rush_at(8.25) >= 0.99 and TrafficCar.rush_at(17.5) <= -0.99, "rush hours: 08:15 is the morning rush (in to town), 17:30 the evening rush (out)")
	check.call(TrafficCar.rush_at(12.0) == 0.0 and TrafficCar.rush_at(3.0) == 0.0 and TrafficCar.rush_at(21.0) == 0.0, "rush hours: no rush at noon, at night or late in the evening")
	var r725 := TrafficCar.rush_at(7.25)
	var r935 := TrafficCar.rush_at(9.35)
	check.call(r725 > 0.05 and r725 < 0.95 and r935 > 0.0 and r935 < 0.5, "rush hours: the rush builds up and dies down smoothly (07:15 %.2f, 09:21 %.2f)" % [r725, r935])
	var smooth := true
	var prev := TrafficCar.level_at(0.0)
	for k in range(1, 24 * 12 + 1):
		var lv := TrafficCar.level_at(float(k) / 12.0)
		if absf(lv - prev) > 0.1:
			smooth = false
		prev = lv
	check.call(smooth, "rush hours: the number of cars never jumps (5-minute steps)")
	# which way the drivers pick: morning toward downtown, evening toward the homes
	TrafficCar._town = TrafficCar.downtown()
	TrafficCar._homes = TrafficCar.homes()
	var share := func(rush: float, to_town: bool) -> float:
		TrafficCar.rush_override = rush
		TrafficCar._update_rush()
		var good := 0
		var all := 0
		for l in TrafficGraph.lanes:
			var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
			if sg.nexts.size() < 2:
				continue
			var here: Vector2 = (TrafficGraph.nodes[sg.node] as TrafficGraph.Junction).pos
			for k in 16:
				var c := TrafficCar._pick_next(l)
				var ol: TrafficGraph.Seg = TrafficGraph.segs[(TrafficGraph.segs[c] as TrafficGraph.Seg).nexts[0]]
				var there: Vector2 = (TrafficGraph.nodes[ol.node] as TrafficGraph.Junction).pos
				var nearer := there.distance_to(TrafficCar._town) < here.distance_to(TrafficCar._town) if to_town \
					else TrafficCar._home_dist(there) < TrafficCar._home_dist(here)
				good += 1 if nearer else 0
				all += 1
		return float(good) / maxf(1.0, float(all))
	var calm_in: float = share.call(0.0, true)
	var morning_in: float = share.call(1.0, true)
	var calm_home: float = share.call(0.0, false)
	var evening_home: float = share.call(-1.0, false)
	TrafficCar.rush_override = NAN
	TrafficCar._update_rush()
	check.call(morning_in > calm_in + 0.1, "rush hours: in the morning more drivers head in toward downtown (%.0f%% of turns, %.0f%% at noon)" % [morning_in * 100.0, calm_in * 100.0])
	check.call(evening_home > calm_home + 0.1, "rush hours: in the evening more drivers head home (%.0f%% of turns, %.0f%% at noon)" % [evening_home * 100.0, calm_home * 100.0])


## A real gridlock: four streets round a block, every one full, every driver wanting to turn into the
## next one. Without the breaker nobody ever moves; with it the knot comes undone by itself.
static func _deadlock(host: Node, check: Callable) -> void:
	var holder := Node3D.new()
	host.add_child(holder)
	TrafficCar.fast = true
	TrafficCar.level_override = 0.0
	TrafficCar.spawn_all(holder)   # level 0: nobody out
	var segs := TrafficGraph.segs
	var ring := _find_block(segs)
	check.call(ring.size() == 8, "deadlock: found a block of four streets to jam")
	if ring.size() != 8:
		_tidy(holder)
		return
	# fill the four streets bumper to bumper, everybody wanting the next street round the block
	var placed: Array = []
	var k := 0
	for q in 4:
		var l: int = ring[q]
		var conn: int = ring[4 + q]
		var sg: TrafficGraph.Seg = segs[l]
		# from the back of the street forward (the last car leaves no room behind it), front car first in the list
		var spots: Array = []
		var ps := TrafficCar.HALF + 0.6
		while ps < sg.length - TrafficCar.LINE_STOP:
			spots.push_front(ps)
			ps += TrafficCar.CAR_LEN + TrafficCar.GAP
		for sp in spots:
			if k >= TrafficCar.cars.size():
				break
			var c: TrafficCar = TrafficCar.cars[k]
			k += 1
			c.want = 0.0
			c.seg = l
			c.s = float(sp)
			c.v = 0.0
			c.wait = 0.0
			c.nxt = conn
			sg.cars.append(c)
			c._set_active(true)
			placed.append(c)
	check.call(placed.size() >= 8, "deadlock: %d cars jammed round the block" % placed.size())
	var start: Array = []
	for c in placed:
		start.append((c as TrafficCar).where())
	var moved := func() -> int:
		var m := 0
		for i in placed.size():
			var tc: TrafficCar = placed[i]
			if not tc.active or tc.where().distance_to(start[i]) > 3.0:
				m += 1
		return m
	# 1) no breaker: after the queues have closed up (40 s), nobody moves for the next 15 s
	#    (this is the gridlock the breaker is for)
	TrafficCar.breaker = false
	for step in 1200:
		TrafficCar.step_all(1.0 / 30.0)
	start.clear()
	for c in placed:
		start.append((c as TrafficCar).where())
	for step in 450:
		TrafficCar.step_all(1.0 / 30.0)
	check.call(moved.call() == 0, "deadlock: without the breaker the block stays jammed (%d of %d moved in 15 s)" % [moved.call(), placed.size()])
	# 2) breaker on: within 90 s every car has moved on or left, nobody drove into anybody
	TrafficCar.breaker = true
	start.clear()
	for c in placed:
		start.append((c as TrafficCar).where())
	TrafficCar.stat_reroutes = 0
	TrafficCar.stat_unjams = 0
	var overlaps := 0
	for step in 2700:
		TrafficCar.step_all(1.0 / 30.0)
		if step % 10 == 0:
			overlaps += TrafficHub.count_overlaps()
	var m2: int = moved.call()
	check.call(m2 == placed.size(), "deadlock: with the breaker the jam clears by itself (%d of %d moved on, %d took another way, %d taken off)" % [
		m2, placed.size(), TrafficCar.stat_reroutes, TrafficCar.stat_unjams])
	check.call(TrafficCar.stat_reroutes > 0, "deadlock: drivers at a full junction take another way")
	check.call(overlaps == 0, "deadlock: nobody drives into anybody while the jam clears (%d)" % overlaps)
	# 3) the last resort takes ONE car at a time, the longest waiting, and only after GRIDLOCK_T
	var five: Array = []
	for c in TrafficCar.cars:
		if (c as TrafficCar).active and five.size() < 5:
			five.append(c)
	if five.size() == 5:
		# only these five have waited long (any other car may be standing at a red light right now)
		for c in TrafficCar.cars:
			(c as TrafficCar).wait = 0.0
		for i in 5:
			(five[i] as TrafficCar).wait = TrafficCar.GRIDLOCK_T + 5.0 + float(i)
			(five[i] as TrafficCar)._at_red = false
		(five[0] as TrafficCar).wait = TrafficCar.GRIDLOCK_T - 10.0
		TrafficCar.stat_unjams = 0
		TrafficCar._unjam_at = -1.0e9
		TrafficCar._unjam()
		TrafficCar._unjam()
		var one := TrafficCar.stat_unjams == 1 and not (five[4] as TrafficCar).active and (five[3] as TrafficCar).active
		TrafficCar._sim_t += TrafficCar.UNJAM_GAP + 0.1
		TrafficCar._unjam()
		var two := TrafficCar.stat_unjams == 2 and not (five[3] as TrafficCar).active and (five[0] as TrafficCar).active
		check.call(one and two, "deadlock: the breaker takes one car at a time, the one that waited longest, never one that waited less than %d s" % int(TrafficCar.GRIDLOCK_T))
	_tidy(holder)


## Four lanes round a block: [l1, l2, l3, l4, c1, c2, c3, c4] (c_i takes l_i into l_(i+1)).
static func _find_block(segs: Array) -> Array:
	var out_of := func(conn: int) -> int: return int((segs[conn] as TrafficGraph.Seg).nexts[0])
	var ok_lane := func(l: int) -> bool:
		var sg: TrafficGraph.Seg = segs[l]
		return sg.length > 12.0 and sg.length < 160.0 and (TrafficGraph.nodes[sg.node] as TrafficGraph.Junction).edges.size() >= 2
	var fallback: Array = []
	for l1 in TrafficGraph.lanes:
		if not ok_lane.call(l1):
			continue
		for c1 in (segs[l1] as TrafficGraph.Seg).nexts:
			var l2: int = out_of.call(c1)
			if (segs[c1] as TrafficGraph.Seg).turn == 2 or l2 == l1 or not ok_lane.call(l2):
				continue
			for c2 in (segs[l2] as TrafficGraph.Seg).nexts:
				var l3: int = out_of.call(c2)
				if (segs[c2] as TrafficGraph.Seg).turn == 2 or l3 == l1 or l3 == l2 or not ok_lane.call(l3):
					continue
				for c3 in (segs[l3] as TrafficGraph.Seg).nexts:
					var l4: int = out_of.call(c3)
					if (segs[c3] as TrafficGraph.Seg).turn == 2 or l4 == l1 or l4 == l2 or l4 == l3 or not ok_lane.call(l4):
						continue
					for c4 in (segs[l4] as TrafficGraph.Seg).nexts:
						if out_of.call(c4) == l1 and (segs[c4] as TrafficGraph.Seg).turn != 2:
							var real := 0  # corners where a driver could take another way
							for l in [l1, l2, l3, l4]:
								if (TrafficGraph.nodes[(segs[l] as TrafficGraph.Seg).node] as TrafficGraph.Junction).edges.size() > 2:
									real += 1
							if real == 4:
								return [l1, l2, l3, l4, c1, c2, c3, c4]
							if real >= 3 and fallback.is_empty():
								fallback = [l1, l2, l3, l4, c1, c2, c3, c4]
	return fallback


static func _tidy(holder: Node) -> void:
	for nd in TrafficGraph.nodes:
		(nd as TrafficGraph.Junction).clear()
	for sg in TrafficGraph.segs:
		(sg as TrafficGraph.Seg).cars.clear()
	TrafficCar.cars = []
	TrafficCar.fast = false
	TrafficCar.breaker = true
	TrafficCar.level_override = -1.0
	holder.queue_free()


static func _graph(check: Callable) -> void:
	TrafficGraph.build()
	var segs := TrafficGraph.segs
	var nodes := TrafficGraph.nodes
	check.call(nodes.size() >= 20 and TrafficGraph.lanes >= 40 and TrafficGraph.lanes % 2 == 0, "traffic graph: junctions and lanes exist (two lanes per road piece)")
	var ok_next := true
	var ok_join := true
	var ok_uturn := true
	var ok_right := true
	var ok_twin := true
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = segs[l]
		var tw: TrafficGraph.Seg = segs[TrafficGraph.twin(l)]
		if sg.nexts.is_empty() or sg.length < 3.0:
			ok_next = false
		if tw.from_node != sg.node or tw.node != sg.from_node:
			ok_twin = false
		# right-hand traffic: the lane coming the other way is on our left
		var mid := sg.length * 0.5
		var p := TrafficGraph.pos(l, mid)
		var d := TrafficGraph.dir(l, mid)
		var q := TrafficGraph.pos(tw.id, tw.length * 0.5)
		var right := Vector3(-d.z, 0.0, d.x)
		if (q - p).dot(right) > -1.0:
			ok_right = false
		for c in sg.nexts:
			var cn: TrafficGraph.Seg = segs[c]
			var ol: TrafficGraph.Seg = segs[cn.nexts[0]]
			if cn.kind != 1 or cn.node != sg.node or ol.from_node != sg.node:
				ok_join = false
			if cn.pts[0].distance_to(sg.pts[sg.pts.size() - 1]) > 0.05 or cn.pts[cn.pts.size() - 1].distance_to(ol.pts[0]) > 0.05:
				ok_join = false
			var dead_end: bool = (nodes[sg.node] as TrafficGraph.Junction).edges.size() == 1
			if (ol.id == tw.id) != dead_end:
				ok_uturn = false
	check.call(ok_next, "traffic graph: every lane leads somewhere")
	check.call(ok_twin, "traffic graph: lanes come in pairs, one each way")
	check.call(ok_right, "traffic graph: cars drive on the right")
	check.call(ok_join, "traffic graph: junction curves start and end exactly on their lanes")
	check.call(ok_uturn, "traffic graph: turning round only happens at dead ends")
	var sym := true
	for s in segs:
		var sg: TrafficGraph.Seg = s
		for c in sg.conflicts:
			if not TrafficGraph.conflict(c, sg.id):
				sym = false
	check.call(sym, "traffic graph: 'these two curves cross' is the same both ways round")
	var mb: Script = load("res://scripts/map_builder.gd")
	check.call(TrafficGraph.map_has("loop_point") and not TrafficGraph.map_has("no_such_thing") and mb.call("loop_point", 0.0) is Vector2,
		"traffic graph: can ask the map for a function by name (how new roads from other features are picked up)")
	check.call(TrafficGraph.side_roads().size() >= MapBuilder.SIDE_ROADS.size(), "traffic graph: the road list has at least the fixed side roads")
	# a road with something solid on it: closed, nobody is sent into it, nobody gets trapped next to it
	var j5: TrafficGraph.Junction = nodes[TrafficGraph.busiest_junction()]
	var shut: int = j5.ins[0]
	var n_closed := TrafficGraph.close_lanes([shut])
	var ok_closed := TrafficGraph.is_closed(shut) and n_closed >= 1 and n_closed < TrafficGraph.lanes / 4
	var ok_pick := true
	for l in TrafficGraph.lanes:
		if TrafficGraph.is_closed(l):
			continue
		for k in 12:
			var c := TrafficCar._pick_next(l)
			if c < 0 or TrafficGraph.is_closed(int((segs[c] as TrafficGraph.Seg).nexts[0])):
				ok_pick = false
	check.call(ok_closed, "traffic graph: a blocked lane is closed and takes only a few lanes with it (%d)" % n_closed)
	check.call(ok_pick, "traffic graph: no car is ever sent into a closed lane")
	check.call(TrafficGraph.close_lanes([]) == 0 and not TrafficGraph.is_closed(shut), "traffic graph: closed lanes can be opened again")


static func _right_of_way(check: Callable) -> void:
	var segs := TrafficGraph.segs
	var j: TrafficGraph.Junction = TrafficGraph.nodes[TrafficGraph.busiest_junction()]
	check.call(j.ins.size() == 4, "right of way: the busiest junction is a four-way crossing")
	# straight-on curves: opposite directions do not cross, the side road does
	var straights: Array = []
	for c in j.conns:
		if (segs[c] as TrafficGraph.Seg).turn == 0:
			straights.append(c)
	var a := -1
	var opposite := -1
	var crossing := -1
	if straights.size() == 4:
		a = straights[0]
		for k in range(1, 4):
			if TrafficGraph.conflict(a, straights[k]):
				crossing = straights[k]
			else:
				opposite = straights[k]
	check.call(a >= 0 and opposite >= 0 and crossing >= 0, "right of way: straight across conflicts with the crossing road, not with oncoming")
	if a < 0 or opposite < 0 or crossing < 0:
		return
	j.clear()
	j.request("A", a)
	j.request("C", opposite)
	j.request("B", crossing)
	var got := j.grant_pass()
	check.call(got == ["A", "C"], "right of way: first car goes, oncoming car goes too, crossing car waits")
	check.call(j.grant_pass().is_empty() and not j.holds("B"), "right of way: the crossing car keeps waiting while the junction is in use")
	j.release("A")
	check.call(j.grant_pass().is_empty(), "right of way: still waiting while the oncoming car is in the junction")
	j.release("C")
	check.call(j.grant_pass() == ["B"] and j.holds("B"), "right of way: the junction is free -> the waiting car goes")
	# first come first served: D (same curve as the first car) may not jump the queue past a waiting crossing car
	j.clear()
	j.request("A", a)
	j.grant_pass()
	j.request("B", crossing)
	j.request("D", a)
	check.call(j.grant_pass().is_empty(), "right of way: a later car does not jump ahead of the one waiting to cross")
	j.release("A")
	check.call(j.grant_pass() == ["B"], "right of way: first come, first served")
	# no room beyond the junction: that car waits, the others are not held up
	j.clear()
	j.request("A", a)
	j.request("C", opposite)
	var full := func(who: Variant, _conn: int) -> bool: return who != "A"
	check.call(j.grant_pass(full) == ["C"], "right of way: a car with no room beyond the junction waits without blocking others")
	j.cancel("A")
	j.release("C")
	check.call(j.hold_who.is_empty() and j.wait_who.is_empty(), "right of way: leaving the queue / the junction clears it")
	j.clear()
	# network message checks (nothing to apply: no cars exist here)
	var keep := TrafficCar.cars
	TrafficCar.cars = []
	TrafficHub.last_seq = -1
	check.call(not TrafficHub.unpack(PackedByteArray([1, 2])), "traffic message: too short is refused")
	check.call(not TrafficHub.unpack(PackedByteArray([1, 0, 1, 0, 0, 0, 0])), "traffic message: wrong size is refused")
	check.call(not TrafficHub.unpack(PackedByteArray([1, 0, 2, 0, 0, 0, 0, 0, 0, 0])), "traffic message: wrong car count is refused")
	check.call(not TrafficHub.unpack(PackedByteArray([1, 0, 1, 0, 0, 0, 0, 0, 0, 0])), "traffic message: unknown car is refused")
	check.call(TrafficHub.unpack(PackedByteArray([5, 0, 0])), "traffic message: an empty update is fine")
	check.call(not TrafficHub.unpack(PackedByteArray([5, 0, 0])) and not TrafficHub.unpack(PackedByteArray([4, 0, 0])), "traffic message: repeated or older updates are dropped")
	TrafficHub.last_seq = -1
	TrafficCar.cars = keep


## Five minutes of rush hour: nobody inside anybody else, nobody stuck, everybody got somewhere.
static func _drive(host: Node, check: Callable) -> void:
	var holder := Node3D.new()
	host.add_child(holder)
	TrafficCar.fast = true
	TrafficCar.level_override = 1.0
	TrafficCar.spawn_all(holder)
	TrafficCar.stat_respawns = 0
	var n := TrafficCar.cars.size()
	check.call(n >= 40 and TrafficCar.active_count() >= n - 3, "traffic drive: rush hour puts (nearly) every car on the road")
	var start: Array = []
	for c in TrafficCar.cars:
		start.append((c as TrafficCar).where())
	var overlaps := 0
	var max_wait := 0.0
	var max_free := 0.0   # longest wait that is not a red light
	var curves_used: Dictionary = {}
	for step in 9000:
		TrafficCar.step_all(1.0 / 30.0)
		if step % 10 == 0:
			overlaps += TrafficHub.count_overlaps()
			for c in TrafficCar.cars:
				var tc: TrafficCar = c
				max_wait = maxf(max_wait, tc.wait)
				if tc.active and not tc._at_red:
					max_free = maxf(max_free, tc.wait)
				if tc.active and (TrafficGraph.segs[tc.seg] as TrafficGraph.Seg).kind == 1:
					curves_used[(TrafficGraph.segs[tc.seg] as TrafficGraph.Seg).turn] = true
	var moved := 0
	for i in n:
		if ((TrafficCar.cars[i] as TrafficCar).where() - (start[i] as Vector3)).length() > 20.0:
			moved += 1
	check.call(overlaps == 0, "traffic drive: no two cars inside each other in 5 minutes of rush hour (%d)" % overlaps)
	check.call(TrafficCar.stat_respawns == 0 and max_free < 60.0 and max_wait < 2.0 * TrafficLights.CYCLE + 15.0,
		"traffic drive: nobody stuck (longest wait %.0f s, %.0f s not counting red lights)" % [max_wait, max_free])
	check.call(moved >= n * 8 / 10, "traffic drive: cars get somewhere (%d of %d)" % [moved, n])
	check.call(curves_used.has(0) and curves_used.has(1) and curves_used.has(-1) and curves_used.has(2), "traffic drive: cars go straight, left, right and turn round at dead ends")
	# what the host sends is what a client ends up with
	var c0: TrafficCar = TrafficCar.cars[0]
	for c in TrafficCar.cars:
		if (c as TrafficCar).active:
			c0 = c
			break
	var seg := c0.seg
	var s := c0.s
	TrafficHub.last_seq = -1
	var buf := TrafficHub.pack(Vector3.INF, 7, 0)
	check.call(buf.size() == 3 + 7 * TrafficCar.active_count(), "traffic message: 7 bytes per car")
	c0.s = 0.0
	check.call(TrafficHub.unpack(buf) and c0.seg == seg and absf(c0.s - s) < 0.03, "traffic message: a car arrives where the host has it")
	TrafficHub.last_seq = -1
	# tidy up
	for nd in TrafficGraph.nodes:
		(nd as TrafficGraph.Junction).clear()
	for sg in TrafficGraph.segs:
		(sg as TrafficGraph.Seg).cars.clear()
	TrafficCar.cars = []
	TrafficCar.fast = false
	TrafficCar.level_override = -1.0
	holder.queue_free()
