extends RefCounted
## Unit tests for the traffic on the new map "Evergreen Valley" (lanes from the plan, roundabouts, stop signs,
## turning circles, lights at the plan's signal junctions, parking bays, traffic only round the players).
## Called from tests/traffic_tests.gd: (load("res://tests/plan_traffic_tests.gd") as GDScript).call("run", host, check)
## The new map is switched on for these tests only and switched off again at the end.

const PlanLanes := preload("res://scripts/mapplan/plan_lanes.gd")
const PlanTraffic := preload("res://scripts/mapplan/plan_traffic.gd")
const DT := 1.0 / 30.0


static func run(host: Node, check: Callable) -> void:
	if MapPlan.data().is_empty():
		check.call(false, "plan traffic: data/map_plan.json is missing")
		return
	var was_on := MapPlan.on()
	MapPlan.force(true)
	_graph(check)
	_roundabout(host, check)
	_signs_and_circle(host, check)
	_lights(host, check)
	_parking(check)
	_kerb_parking(host, check)
	_police(check)
	_where(host, check)
	_rush_drive(host, check)
	TrafficCar.test_players = PackedVector3Array()
	TrafficCar.hour_override = -1.0
	MapPlan.force(was_on)
	TrafficGraph.build()


static func _holder(host: Node, level: float, players: Array) -> Node3D:
	var holder := Node3D.new()
	host.add_child(holder)
	TrafficCar.fast = true
	TrafficCar.level_override = level
	TrafficCar.test_players = PackedVector3Array(players)
	TrafficCar.spawn_all(holder)
	TrafficCar.stat_respawns = 0
	TrafficCar.stat_unjams = 0
	TrafficCar.stat_reroutes = 0
	return holder


static func _tidy(holder: Node) -> void:
	for nd in TrafficGraph.nodes:
		(nd as TrafficGraph.Junction).clear()
	for sg in TrafficGraph.segs:
		(sg as TrafficGraph.Seg).cars.clear()
	TrafficCar.cars = []
	TrafficCar.fast = false
	TrafficCar.breaker = true
	TrafficCar.level_override = -1.0
	TrafficCar.test_players = PackedVector3Array()
	TrafficLights.t_override = NAN
	holder.queue_free()


## Put car `c` on `lane` at `at` metres doing `speed`.
static func _put(c: TrafficCar, lane: int, at: float, speed: float) -> void:
	if c.active:
		c._despawn()
	c._res = -1
	c._asked = -1
	c._leaving = -1
	c._hold_t = 0.0
	c._ask_t = 0.0
	c._goal = -1
	c._park_lane = lane     # (no kerb parking unless a test asks for it)
	c._park_want = false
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
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var idx := sg.cars.size()
	for k in sg.cars.size():
		if (sg.cars[k] as TrafficCar).s < at and idx > k:
			idx = k
	sg.cars.insert(idx, c)
	c._set_active(true)


## No other car comes out (the test's own cars only).
static func _quiet() -> void:
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if c.active:
			c._despawn()
		c.want = 9.0


static var _touch_prints: Dictionary = {}   # tag -> lines printed


## Like TrafficHub.count_overlaps, and says where the first few touching cars are (for finding the cause).
static func _touches(tag: String) -> int:
	var n := TrafficHub.count_overlaps()
	if n == 0 or int(_touch_prints.get(tag, 0)) >= 6:
		return n
	var act: Array = []
	for x in TrafficCar.cars:
		if (x as TrafficCar).active:
			act.append(x)
	for i in act.size():
		for k in range(i + 1, act.size()):
			var a: TrafficCar = act[i]
			var b: TrafficCar = act[k]
			var pa := a.where()
			var pb := b.where()
			if Vector2(pa.x - pb.x, pa.z - pb.z).length() > 4.4 or int(_touch_prints.get(tag, 0)) >= 6:
				continue
			var fa := a.where_at(a.s + 1.6) - a.where_at(a.s - 1.6)
			var fb := b.where_at(b.s + 1.6) - b.where_at(b.s - 1.6)
			if not TrafficHub._boxes_overlap(Vector2(pa.x, pa.z), Vector2(fa.x, fa.z).normalized(), Vector2(pb.x, pb.z), Vector2(fb.x, fb.z).normalized()):
				continue
			_touch_prints[tag] = int(_touch_prints.get(tag, 0)) + 1
			print("[mape] touch %s: %s | %s | %.1f m apart" % [tag, _car_txt(a), _car_txt(b), Vector2(pa.x - pb.x, pa.z - pb.z).length()])
	return n


static func _car_txt(c: TrafficCar) -> String:
	var sg: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
	var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
	var bay := ("bay %d at %.1f" % [c._bay, PlanTraffic.dyn_s[c._bay]]) if c._bay >= 0 else ""
	return "car %d %s %d (len %.1f, road %d, off %.2f) s %.1f v %.1f node %d kind %d rb %d park %d %s res %d leaving %d at (%.0f, %.0f)" % [c.id, "lane" if sg.kind == 0 else "curve", c.seg, sg.length, sg.road, sg.off, c.s, c.v, sg.node, j.kind, sg.rb, c._park, bay, c._res, c._leaving, c.where().x, c.where().z]


static func _graph(check: Callable) -> void:
	TrafficGraph.build()
	var st: Dictionary = PlanLanes.stats
	print("[traffic] plan test: lane graph from the plan: %d junctions, %d lanes, %.0f m of lane, %d junction curves, %d roundabouts (%d ring lanes)" % [
		int(st["junctions"]), int(st["lanes"]), float(st["metres"]), int(st["curves"]), int(st["roundabouts"]), int(st["ring_lanes"])])
	var bad := PlanLanes.selftest()
	check.call(bad.is_empty(), "plan lanes: every lane has a way in and a way out, curves meet their lanes, cars keep right, circles run one way%s" % ("" if bad.is_empty() else " - " + "; ".join(PackedStringArray(bad))))
	# every road piece of the plan that carries traffic has its two lanes
	var missing := 0
	var road_m := 0.0
	for e: Dictionary in MapPlan.lane_edges():
		road_m += float(MapPlan.edge(int(e["id"]))["len"])
		if PlanLanes.lane_of(int(e["id"]), true) < 0:
			missing += 1
	check.call(missing == 0 and TrafficGraph.lane_len > road_m * 1.6, "plan lanes: every road piece of the plan has a lane each way (%.1f km of road, %.1f km of lane)" % [road_m / 1000.0, TrafficGraph.lane_len / 1000.0])
	# junction types come out as the plan has them
	var kinds: Dictionary = {}
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		kinds[j.kind] = int(kinds.get(j.kind, 0)) + 1
	var want_sig := MapPlan.signals().size()
	var want_rb := MapPlan.roundabouts().size()
	check.call(int(kinds.get(PlanLanes.KIND_SIGNAL, 0)) == want_sig and TrafficGraph.rbs.size() == want_rb and int(kinds.get(PlanLanes.KIND_CIRCLE, 0)) >= 6,
		"plan lanes: %d light junctions, %d roundabouts, %d turning circles, %d all-way stops, as in the plan" % [
			int(kinds.get(PlanLanes.KIND_SIGNAL, 0)), TrafficGraph.rbs.size(), int(kinds.get(PlanLanes.KIND_CIRCLE, 0)), int(kinds.get(PlanLanes.KIND_ALLWAY, 0))])
	# stop signs and give-way: every stop / give-way junction has somebody who gives way, and a through road that does not
	var rule_ok := true
	var stops := 0
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.ins.size() < 3:
			continue
		var minor := 0
		var stop := 0
		for a in j.ins:
			minor += 1 if (TrafficGraph.segs[a] as TrafficGraph.Seg).minor else 0
			stop += 1 if (TrafficGraph.segs[a] as TrafficGraph.Seg).stop else 0
		stops += stop
		if j.kind == PlanLanes.KIND_STOP and (stop == 0 or stop == j.ins.size() or stop != minor):
			rule_ok = false
		if j.kind == PlanLanes.KIND_GIVE and (minor == 0 or minor == j.ins.size() or stop != 0):
			rule_ok = false
		if j.kind == PlanLanes.KIND_ALLWAY and stop != j.ins.size():
			rule_ok = false
	check.call(rule_ok and stops > 30, "plan lanes: at a stop junction the side road stops, at a T the stem gives way, at an all-way stop everybody stops (%d stop lines)" % stops)
	# from every lane every other lane can be reached (no car is ever trapped in a corner of the map)
	var seen: Dictionary = {0: true}
	var open: Array = [0]
	while not open.is_empty():
		var u: int = open.pop_back()
		for c in (TrafficGraph.segs[u] as TrafficGraph.Seg).nexts:
			var v: int = (TrafficGraph.segs[c] as TrafficGraph.Seg).nexts[0]
			if not seen.has(v):
				seen[v] = true
				open.append(v)
	check.call(seen.size() == TrafficGraph.lanes, "plan lanes: from one lane a car can reach every lane of the region (%d of %d)" % [seen.size(), TrafficGraph.lanes])
	check.call(TrafficGraph.segs.size() < 60000, "plan lanes: lane and curve numbers fit the network message (%d)" % TrafficGraph.segs.size())


## Roundabouts: one-way circle, the car on the circle goes first, an empty circle is entered without stopping.
static func _roundabout(host: Node, check: Callable) -> void:
	var ring: Dictionary = TrafficGraph.rbs[0]
	var c2: Vector2 = ring["pos"]
	var holder := _holder(host, 0.0, [Vector3(c2.x, 0.0, c2.y)])
	var segs := TrafficGraph.segs
	var arms: Array = ring["arms"]
	# every arm reaches every arm round the circle, and the lanes of the circle have no lane coming the other way
	var reach_ok := true
	var oneway_ok := true
	for l in (ring["lanes"] as PackedInt32Array):
		if TrafficGraph.twin(l) != -1:
			oneway_ok = false
	for a: Dictionary in arms:
		var got: Dictionary = {}
		var open: Array = [int(a["lin"])]
		var seen: Dictionary = {}
		while not open.is_empty():
			var u: int = open.pop_back()
			if seen.has(u):
				continue
			seen[u] = true
			for cn in (segs[u] as TrafficGraph.Seg).nexts:
				var v: int = (segs[cn] as TrafficGraph.Seg).nexts[0]
				if (segs[v] as TrafficGraph.Seg).rb >= 0:
					open.append(v)
				else:
					got[v] = true
		for b: Dictionary in arms:
			if not got.has(int(b["lout"])):
				reach_ok = false
	check.call(reach_ok and oneway_ok, "roundabout: one-way circle; from every arm every arm can be reached round it (%d arms, %d ring lanes)" % [arms.size(), (ring["lanes"] as PackedInt32Array).size()])
	# 1) a car on the circle and a car arriving on an arm at the same moment: the arm waits, the circle never brakes
	var arm: Dictionary = arms[0]
	var lin := int(arm["lin"])
	var across := int(arm["across"])
	var a_car: TrafficCar = TrafficCar.cars[0]
	var b_car: TrafficCar = TrafficCar.cars[1]
	var far_arm: Dictionary = arms[(2) % arms.size()]
	_put(a_car, across, 0.6, 6.0)
	a_car._goal = int(far_arm["lout"])
	var lin_len := (segs[lin] as TrafficGraph.Seg).length
	_put(b_car, lin, lin_len - 9.5, 4.0)
	var a_min := 99.0
	var b_wait := false
	var b_in_before_a := false
	var overlaps := 0
	var a_passed := false
	var b_entered_at := -1.0
	var zone: int = (segs[across] as TrafficGraph.Seg).node
	for step in 450:
		TrafficCar.step_all(DT)
		overlaps += TrafficHub.count_overlaps()
		var a_seg: TrafficGraph.Seg = segs[a_car.seg]
		if not a_passed:
			a_min = minf(a_min, a_car.v)
			if a_car.seg != across and not (a_seg.kind == 1 and a_seg.node == zone):
				a_passed = true
			elif b_car.seg != lin:
				b_in_before_a = true
			if b_car.seg == lin and b_car.v < 2.0:
				b_wait = true
		elif b_car.seg != lin and b_entered_at < 0.0:
			b_entered_at = float(step) * DT
	check.call(a_passed and not b_in_before_a and b_wait and a_min > 4.0, "roundabout: the car on the circle goes first and never brakes (its slowest %.1f m/s); the car on the arm waits for it" % a_min)
	check.call(b_entered_at >= 0.0 and b_entered_at < 9.0 and overlaps == 0, "roundabout: ... and drives on to the circle once it is free (%.1f s after the start), nobody touches (%d)" % [b_entered_at, overlaps])
	# 2) an empty circle: the car from the arm rolls in without stopping and leaves by the arm it chose
	a_car._despawn()
	b_car._despawn()
	_put(b_car, lin, lin_len - 40.0, 8.0)
	var slowest := 99.0
	var on_ring := false
	var left_by := -1
	for step in 900:
		TrafficCar.step_all(DT)
		var sg: TrafficGraph.Seg = segs[b_car.seg]
		slowest = minf(slowest, b_car.v)
		if sg.rb >= 0:
			on_ring = true
		elif on_ring and sg.kind == 0 and left_by < 0:
			left_by = b_car.seg
			break
	var outs: PackedInt32Array = ring["outs"]
	check.call(on_ring and outs.has(left_by) and slowest > 2.0, "roundabout: an empty circle is entered without stopping (slowest %.1f m/s) and left by one of its arms" % slowest)
	# 3) cars from every arm at once, for two minutes: they flow, nobody waits long, nobody touches
	for x in TrafficCar.cars:
		if (x as TrafficCar).active:
			(x as TrafficCar)._despawn()
	var k := 0
	for a: Dictionary in arms:
		var L := (segs[int(a["lin"])] as TrafficGraph.Seg).length
		var sp := L - 8.0
		while sp > 10.0 and sp > L - 120.0 and k < TrafficCar.cars.size():
			_put(TrafficCar.cars[k], int(a["lin"]), sp, 0.0)
			k += 1
			sp -= 11.0
	var placed := k
	var through := 0
	var longest := 0.0
	overlaps = 0
	var was_ring: Dictionary = {}
	for step in 5400:
		TrafficCar.step_all(DT)
		if step % 5 == 0:
			overlaps += _touches("roundabout")
		for i in placed:
			var tc: TrafficCar = TrafficCar.cars[i]
			if not tc.active:
				continue
			longest = maxf(longest, tc.wait)
			var sg2: TrafficGraph.Seg = segs[tc.seg]
			if sg2.rb >= 0:
				was_ring[i] = true
			elif was_ring.has(i) and sg2.kind == 0:
				was_ring.erase(i)
				through += 1
	check.call(through >= placed * 6 / 10 and longest < 40.0 and overlaps == 0 and TrafficCar.stat_unjams == 0,
		"roundabout: %d cars arriving from all arms at once get round it in three minutes (at least 6 in 10; %d through, longest wait %.0f s, %d touching, %d taken off)" % [
			placed, through, longest, overlaps, TrafficCar.stat_unjams])
	_tidy(holder)


## Stop sign, all-way stop, give way, turning circle.
static func _signs_and_circle(host: Node, check: Callable) -> void:
	var holder := _holder(host, 0.0, [Vector3(-130, 0, -150)])
	_quiet()
	var segs := TrafficGraph.segs
	var car: TrafficCar = TrafficCar.cars[0]
	var other: TrafficCar = TrafficCar.cars[1]
	# a stop sign with nobody about: the car stands still at the line, then goes
	var stop_lane := -1
	var give_lane := -1
	var main_lane := -1
	var main_conn := -1
	var give_conn := -1
	for l in TrafficGraph.oneway_from:
		var sg: TrafficGraph.Seg = segs[l]
		var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
		if sg.length < 60.0:
			continue
		if stop_lane < 0 and sg.stop and j.kind == PlanLanes.KIND_STOP:
			stop_lane = l
		if give_lane < 0 and sg.minor and j.kind == PlanLanes.KIND_GIVE and not sg.stop:
			# a through lane whose straight-on curve crosses or joins one of the stem's turns
			for a in j.ins:
				var sa: TrafficGraph.Seg = segs[a]
				if sa.minor or sa.length < 60.0 or give_lane >= 0:
					continue
				for cs in sa.nexts:
					if (segs[cs] as TrafficGraph.Seg).turn != 0:
						continue
					for cx in sg.nexts:
						if TrafficGraph.conflict(cs, cx) and give_lane < 0:
							give_lane = l
							main_lane = a
							main_conn = cs
							give_conn = cx
	var ok_stop := false
	if stop_lane >= 0:
		var L := (segs[stop_lane] as TrafficGraph.Seg).length
		TrafficCar.test_players = PackedVector3Array([TrafficGraph.pos(stop_lane, L)])   # (cars live round the players)
		_put(car, stop_lane, L - 45.0, 8.0)
		var stood := false
		var stood_at := 0.0
		var went := -1.0
		for step in 600:
			TrafficCar.step_all(DT)
			if car.seg == stop_lane and car.v < 0.3 and not stood:
				stood = true
				stood_at = L - car.s
			if stood and car.seg != stop_lane and went < 0.0:
				went = float(step) * DT
		ok_stop = stood and went > 0.0 and stood_at < 14.0
		check.call(ok_stop, "stop sign: with nobody about the car still stands at the line (%.1f m before the lane's end), then drives on (after %.1f s)" % [stood_at, went])
	else:
		check.call(false, "stop sign: no stop lane found in the plan")
	# give way at a T: the car on the through road passes first, without braking
	if give_lane >= 0:
		car._despawn()
		var Lg := (segs[give_lane] as TrafficGraph.Seg).length
		var Lm := (segs[main_lane] as TrafficGraph.Seg).length
		TrafficCar.test_players = PackedVector3Array([TrafficGraph.pos(main_lane, Lm)])
		_put(other, main_lane, Lm - 34.0, 9.0)
		other.nxt = main_conn
		_put(car, give_lane, Lg - 22.0, 6.0)
		car.nxt = give_conn
		var main_min := 99.0
		var main_gone := false
		var side_first := false
		for step in 300:
			TrafficCar.step_all(DT)
			if not main_gone:
				main_min = minf(main_min, other.v)
				if other.seg != main_lane and (segs[other.seg] as TrafficGraph.Seg).kind == 0:
					main_gone = true
				elif car.seg != give_lane:
					side_first = true
		check.call(main_gone and not side_first and main_min > 5.0, "give way: at a T the car on the through road passes first without braking (slowest %.1f m/s), the stem waits" % main_min)
	else:
		check.call(false, "give way: no T junction found in the plan")
	# turning circle: in, one sweep round, out on the other lane - inside the kerb circle, no reversing
	car._despawn()
	other._despawn()
	var circ := -1
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.kind == PlanLanes.KIND_CIRCLE and j.pos.distance_to(Vector2(-130, -190)) < 2.0:
			circ = j.id
	if circ < 0:
		for n in TrafficGraph.nodes:
			if (n as TrafficGraph.Junction).kind == PlanLanes.KIND_CIRCLE:
				circ = (n as TrafficGraph.Junction).id
				break
	var jc: TrafficGraph.Junction = TrafficGraph.nodes[circ]
	TrafficCar.test_players = PackedVector3Array([Vector3(jc.pos.x, 0.0, jc.pos.y)])
	var cin: int = jc.ins[0]
	var sweep: TrafficGraph.Seg = segs[jc.conns[0]]
	var out_r := 0.0
	var off_road := 0
	var u := PlanLanes._end_dir(segs[cin])
	for p in sweep.pts:
		var r := p.distance_to(jc.pos)
		if r <= 11.0 - 0.95:
			out_r = maxf(out_r, r)      # inside the bulb, a car's half width clear of its kerb
		elif absf((p - jc.pos).dot(Vector2(-u.y, u.x))) > 4.0 - 0.9:
			off_road += 1               # in the street's neck: must stay between its kerbs
	_put(car, cin, (segs[cin] as TrafficGraph.Seg).length - 20.0, 5.0)
	var back := false
	var stopped := 0
	for step in 900:
		TrafficCar.step_all(DT)
		if (segs[car.seg] as TrafficGraph.Seg).kind == 1 and car.v < 0.5:
			stopped += 1
		if car.seg == TrafficGraph.twin(cin):
			back = true
			break
	check.call(back and stopped == 0 and off_road == 0 and out_r > 6.0 and sweep.length > 40.0,
		"turning circle: the car turns round in one sweep (%.0f m long, never stopping, inside the 11 m kerb circle: %d points off the road) and comes back down the street" % [sweep.length, off_road])
	_tidy(holder)


## Lights stand at the plan's signal junctions; the cars stop behind the zebra and go on green.
static func _lights(host: Node, check: Callable) -> void:
	var holder := _holder(host, 0.0, [Vector3(0, 0, -230)])
	var segs := TrafficGraph.segs
	var js := TrafficLights.junctions
	var want := MapPlan.signals().size()
	var at_plan := 0
	var arms_ok := true
	for k in js:
		var j: TrafficGraph.Junction = TrafficGraph.nodes[k]
		if j.kind == PlanLanes.KIND_SIGNAL:
			at_plan += 1
		var axes := {}
		for a in j.ins:
			if not TrafficLights.axis_of.has(a):
				arms_ok = false
			axes[TrafficLights.axis_of.get(a, -1)] = true
		if not (axes.has(0) and axes.has(1)):
			arms_ok = false
	check.call(js.size() == want and at_plan == want and arms_ok, "plan lights: a light at every signal junction of the plan and nowhere else (%d), every arm has one, two roads take turns" % js.size())
	var never_both := true
	var long_main := 0
	for k in js:
		var t := 720.0
		var g0 := 0
		var g1 := 0
		while t < 720.0 + TrafficLights.CYCLE:
			var a := TrafficLights.phase(k, 0, t)
			var b := TrafficLights.phase(k, 1, t)
			if a != TrafficLights.RED and b != TrafficLights.RED:
				never_both = false
			g0 += 1 if a == TrafficLights.GREEN else 0
			g1 += 1 if b == TrafficLights.GREEN else 0
			t += 0.25
		if g0 > g1:
			long_main += 1
	check.call(never_both and long_main >= 5, "plan lights: crossing roads are never green together; where a street crosses a main road the main road has the longer green (%d junctions)" % long_main)
	# a car comes up to red: it stops with its bumper behind the zebra; on green it goes
	var lane := -1
	var jid := -1
	for k in js:
		for a in (TrafficGraph.nodes[k] as TrafficGraph.Junction).ins:
			if (segs[a] as TrafficGraph.Seg).length > 60.0 and TrafficCar.line_stop(a) > TrafficCar.LINE_STOP + 1.0:
				lane = a
				jid = k
				break
		if lane >= 0:
			break
	if lane < 0:
		check.call(false, "plan lights: no light with a zebra before it found")
		_tidy(holder)
		return
	var ax: int = TrafficLights.axis_of[lane]
	var red_t := -1.0
	var green_t := -1.0
	var tt := 720.0
	while tt < 720.0 + TrafficLights.CYCLE and (red_t < 0.0 or green_t < 0.0):
		var all_red := true
		var all_green := true
		for k in 50:
			var st := TrafficLights.phase(jid, ax, tt + float(k) * 0.2)
			all_red = all_red and st == TrafficLights.RED
			all_green = all_green and st == TrafficLights.GREEN
		if all_red and red_t < 0.0:
			red_t = tt
		if all_green and green_t < 0.0:
			green_t = tt
		tt += 0.5
	var sg: TrafficGraph.Seg = segs[lane]
	var car: TrafficCar = TrafficCar.cars[0]
	TrafficCar.test_players = PackedVector3Array([TrafficGraph.pos(lane, sg.length)])
	_put(car, lane, sg.length - 45.0, 8.0)
	for cn in sg.nexts:
		if (segs[cn] as TrafficGraph.Seg).turn == 0:
			car.nxt = cn
	TrafficLights.t_override = red_t
	for step in 300:
		TrafficCar.step_all(DT)
	var bumper := TrafficGraph.pos(lane, car.s + TrafficCar.HALF)
	var before_zebra := PlanTraffic.zebra_at(bumper.x, bumper.z, 0.2) < 0
	var zebra_ahead := false
	var d := 0.5
	while d < 8.0:
		var q := TrafficGraph.pos(lane, car.s + TrafficCar.HALF + d)
		if PlanTraffic.zebra_at(q.x, q.z, 0.0) >= 0:
			zebra_ahead = true
		d += 0.5
	check.call(red_t >= 0.0 and car.seg == lane and car.v < 0.3 and before_zebra and zebra_ahead and car._at_red,
		"plan lights: on red the car stops with its bumper behind the zebra (%.1f m before the lane's end)" % (sg.length - car.s))
	TrafficLights.t_override = green_t
	for step in 300:
		TrafficCar.step_all(DT)
	check.call(green_t >= 0.0 and car.seg != lane, "plan lights: on green it drives on")
	TrafficLights.t_override = NAN
	# nowhere on the map does a waiting car stand on a zebra
	var on_zebra := 0
	for l in TrafficGraph.lanes:
		var L := (segs[l] as TrafficGraph.Seg).length
		var front := L - TrafficCar.line_stop(l) + TrafficCar.HALF
		for back: float in [0.0, -0.9, -1.8, -2.7, -3.6]:
			var p := TrafficGraph.pos(l, front + back)
			if PlanTraffic.zebra_at(p.x, p.z, 0.0) >= 0:
				on_zebra += 1
	check.call(PlanTraffic.z_c.size() == MapPlan.crossings().size() and on_zebra == 0, "plan lights: a car waiting at any junction stands before the zebra, never on it (%d crossings, %d on one)" % [PlanTraffic.z_c.size(), on_zebra])
	_tidy(holder)


## Parked cars: only in the plan's bays; no bay in a lane; the pattern is the same every time.
static func _parking(check: Callable) -> void:
	var bad := PlanTraffic.selftest()
	check.call(bad.is_empty(), "parking: no parking bay is in the way of a traffic lane%s" % ("" if bad.is_empty() else " - " + "; ".join(PackedStringArray(bad))))
	var bays: Array = MapPlan.parking_bays()
	var taken := 0
	var same := true
	for i in bays.size():
		var t := PlanTraffic.bay_taken(i, String((bays[i] as Dictionary).get("kind", "kerb")))
		taken += 1 if t else 0
		if t != PlanTraffic.bay_taken(i, String((bays[i] as Dictionary).get("kind", "kerb"))):
			same = false
	var share := float(taken) / maxf(1.0, float(bays.size()))
	check.call(same and share > 0.3 and share < 0.65, "parking: %d of %d bays have a parked car (%.0f%%), the same ones on every PC" % [taken, bays.size(), share * 100.0])
	# a street with kerb bays: the lane beside the bays keeps a car's width and a hand clear of the parked cars
	var tight := 0
	var checked := 0
	for i in bays.size():
		var b: Dictionary = bays[i]
		if String(b.get("kind", "")) != "kerb":
			continue
		var nr := MapPlan.nearest_road(float(b["x"]), float(b["z"]))
		if nr.is_empty():
			continue
		for f: bool in [true, false]:
			var l := PlanLanes.lane_of(int(nr["edge"]), f)
			if l < 0:
				continue
			var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
			var best := 99.0
			for k in sg.pts.size() - 1:
				best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2(float(b["x"]), float(b["z"])), sg.pts[k], sg.pts[k + 1]).distance_to(Vector2(float(b["x"]), float(b["z"]))))
			checked += 1
			if best < 2.2:
				tight += 1
	check.call(checked > 500 and tight == 0, "parking: driving past a parked car leaves at least 30 cm between the cars (%d lane-and-bay pairs, %d too tight)" % [checked, tight])


## Cars that come and go: one pulls into a free kerb bay, the traffic passes it, it pulls out again; a friend's PC
## can tell from the network message which bay it is using.
static func _kerb_parking(host: Node, check: Callable) -> void:
	var lane := -1
	for l in TrafficGraph.lanes:
		var n := 0
		for b in PlanTraffic.dyn_lane.size():
			if PlanTraffic.dyn_lane[b] == l:
				n += 1
		if n >= 3 and (TrafficGraph.segs[l] as TrafficGraph.Seg).length > 80.0:
			lane = l
			break
	check.call(PlanTraffic.dyn_lane.size() > 120 and lane >= 0, "kerb parking: %d free kerb bays a car can pull into" % PlanTraffic.dyn_lane.size())
	if lane < 0:
		return
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var p0 := TrafficGraph.pos(lane, sg.length * 0.5)
	var holder := _holder(host, 0.0, [p0])
	var a_car: TrafficCar = TrafficCar.cars[0]
	var b_car: TrafficCar = TrafficCar.cars[1]
	for x in TrafficCar.cars:
		if (x as TrafficCar).active:
			(x as TrafficCar)._despawn()
	_put(a_car, lane, 1.0, 7.0)
	a_car._park_want = true
	var overlaps := 0
	var t_in := -1.0
	for step in 900:
		TrafficCar.step_all(DT)
		overlaps += TrafficHub.count_overlaps()
		if a_car._park == 2:
			t_in = float(step) * DT
			break
	var bay := a_car._bay
	var side := 0.0
	if bay >= 0:
		side = a_car.where().distance_to(TrafficGraph.pos(lane, a_car.s))
	check.call(t_in > 0.0 and bay >= 0 and absf(a_car.s - PlanTraffic.dyn_s[bay]) < 0.05 and absf(side - PlanTraffic.dyn_off[bay]) < 0.05 and not sg.cars.has(a_car),
		"kerb parking: a car pulls into a free bay and stands in it, off the lane (%.1f s, %.2f m from the lane's middle)" % [t_in, side])
	# a car coming along the lane drives past it
	a_car._park_t = 30.0
	_put(b_car, lane, 1.0, 8.0)
	var passed := false
	for step in 900:
		TrafficCar.step_all(DT)
		overlaps += TrafficHub.count_overlaps()
		if b_car.seg != lane or b_car.s > a_car.s + 6.0:
			passed = true
			break
	check.call(passed and overlaps == 0, "kerb parking: the traffic drives past the parked car (%d touching)" % overlaps)
	# the message to a friend's PC names the bay while the car pulls in, stands and pulls out
	var net_ok := true
	for b in PlanTraffic.dyn_lane.size():
		if PlanTraffic.dyn_lane[b] != lane:
			continue
		var bs := PlanTraffic.dyn_s[b]
		for d: float in [12.0, 7.0, 3.0, 0.4]:
			if PlanTraffic.bay_from(lane, bs - d, 1, PlanTraffic.bay_index(lane, bs - d, 1, b)) != b and PlanTraffic.bay_index(lane, bs - d, 1, b) < 3:
				net_ok = false
		if PlanTraffic.bay_from(lane, bs, 2, 0) != b:
			net_ok = false
		for d2: float in [0.5, 4.0, 9.0]:
			if PlanTraffic.bay_from(lane, bs + d2, 3, PlanTraffic.bay_index(lane, bs + d2, 3, b)) != b:
				net_ok = false
	check.call(net_ok, "kerb parking: a friend's PC tells from the message which bay a car is pulling into, standing in or leaving")
	# time is up: it pulls out when the lane behind is clear and drives on
	a_car._park_t = 0.0
	var t_out := -1.0
	for step in 900:
		TrafficCar.step_all(DT)
		overlaps += TrafficHub.count_overlaps()
		if a_car._park == 0:
			t_out = float(step) * DT
			break
	check.call(t_out > 0.0 and a_car._bay == -1 and PlanTraffic.dyn_count == 0 and overlaps == 0 and a_car.where().distance_to(TrafficGraph.pos(a_car.seg, a_car.s)) < 0.01,
		"kerb parking: it pulls out again and drives on in its lane (%.1f s), the bay is free (%d touching)" % [t_out, overlaps])
	_tidy(holder)


## The Sheriff's road map (Heist.roads) is made from the new map's roads: from the ranch gate to downtown and from a
## roundabout of the ring to the far side of the region, along the roads.
static func _police(check: Callable) -> void:
	Heist.roads = null
	Heist.build_roads()
	var gate: Array = MapPlan.ranch().get("gate", [-850, 250])
	var town := PlanTraffic.town()
	var rp: Vector2 = (TrafficGraph.rbs[0] as Dictionary)["pos"]
	var far: Vector2 = (TrafficGraph.rbs[TrafficGraph.rbs.size() - 1] as Dictionary)["pos"]
	var ok := true
	var txt: Array = []
	for pair: Array in [[Vector3(float(gate[0]) + 40.0, 0, float(gate[1])), Vector3(town.x, 0, town.y)], [Vector3(rp.x, 0, rp.y), Vector3(far.x, 0, far.y)]]:
		var a: Vector3 = pair[0]
		var b: Vector3 = pair[1]
		var path := Heist.road_path(a, b)
		var off := 0
		for q in path:
			if MapPlan.road_dist(q.x, q.z) > 7.0:
				off += 1
		var plen := Heist.path_len(path, a)
		var straight := Vector2(a.x - b.x, a.z - b.z).length()
		if path.size() < 10 or off > 0 or plen > straight * 2.6:
			ok = false
		txt.append("%.0f m along the roads for %.0f m straight, %d points off a road" % [plen, straight, off])
	check.call(ok, "police: the Sheriff drives the new roads (ranch gate to downtown %s; across the region %s)" % [txt[0], txt[1]])
	Heist.roads = null


## Traffic lives round the players and follows the hour.
static func _where(host: Node, check: Callable) -> void:
	var town := PlanTraffic.town()
	var here := Vector3(town.x, 0.0, town.y)
	var holder := _holder(host, -1.0, [here])
	TrafficCar.level_override = -1.0
	TrafficCar.hour_override = 8.25
	for step in 1800:
		TrafficCar.step_all(DT)
	var n_rush := TrafficCar.active_count()
	var far := 0
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if c.active and c.where().distance_to(here) > PlanTraffic.KEEP + 30.0:
			far += 1
	var want_rush := PlanTraffic.wanted
	check.call(n_rush >= 60 and far == 0, "where: downtown at 08:15 has %d cars round the player (the roads want %.0f), none further than %d m away" % [n_rush, want_rush, int(PlanTraffic.KEEP)])
	# the dead of night: a few cars only
	TrafficCar.hour_override = 3.0
	for step in 900:
		TrafficCar.step_all(DT)
	var n_night := TrafficCar.active_count()
	check.call(n_night < n_rush * 0.45, "where: at 03:00 the same streets have %d cars (the roads want %.0f)" % [n_night, PlanTraffic.wanted])
	# the player goes out to the country: the town empties, the country road has a car now and then
	var gate: Array = MapPlan.ranch().get("gate", [-850, 250])
	var out_there := Vector3(float(gate[0]) + 60.0, 0.0, float(gate[1]))
	TrafficCar.test_players = PackedVector3Array([out_there])
	TrafficCar.hour_override = 12.0
	for step in 1800:
		TrafficCar.step_all(DT)
	var in_town := 0
	var near_me := 0
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if not c.active:
			continue
		if c.where().distance_to(here) < 600.0:
			in_town += 1
		if c.where().distance_to(out_there) < PlanTraffic.KEEP + 30.0:
			near_me += 1
	check.call(in_town == 0 and near_me == TrafficCar.active_count() and near_me <= 20, "where: with the player out at the ranch gate no car is left downtown; %d cars on the country roads round the player" % near_me)
	# nobody anywhere: no cars
	TrafficCar.test_players = PackedVector3Array()
	TrafficCar._ply.resize(0)
	for step in 150:
		TrafficCar.step_all(DT)
	check.call(TrafficCar.active_count() == 0, "where: no player near, no traffic (%d cars)" % TrafficCar.active_count())
	# the hours: the ring and the mains are busiest in the rush, homes are quiet at midday
	var b_rush := PlanTraffic.busy(2, 8.25)
	var b_noon := PlanTraffic.busy(2, 12.5)
	var b_night := PlanTraffic.busy(0, 3.0)
	check.call(b_rush > b_noon * 1.6 and b_night < 0.3 and PlanTraffic.busy(5, 17.5) > 0.95, "where: neighbourhoods are busiest in the two rush hours (%.2f against %.2f at midday), downtown sleeps at night (%.2f), the ring is full at 17:30" % [b_rush, b_noon, b_night])
	# the truck routes run along the lanes, round the roundabouts
	var routes_ok := TrafficCar.routes.size() >= 3
	var through_island := 0
	for rt: Dictionary in TrafficCar.routes:
		if float(rt["total"]) < 400.0:
			routes_ok = false
		for p: Vector2 in (rt["pts"] as PackedVector2Array):
			for ring: Dictionary in TrafficGraph.rbs:
				if p.distance_to(ring["pos"]) < PlanLanes.RR - 1.0:
					through_island += 1
	check.call(routes_ok and through_island == 0, "where: %d closed truck routes along real lanes (the ring both ways, Main Street, the town square); none cuts through a roundabout's middle" % TrafficCar.routes.size())
	_tidy(holder)


## Five minutes of rush hour round two players (downtown and at a ring roundabout): nobody inside anybody,
## nobody stuck, nobody rescued.
static func _rush_drive(host: Node, check: Callable) -> void:
	var town := PlanTraffic.town()
	var ring: Dictionary = TrafficGraph.rbs[0]
	var rp: Vector2 = ring["pos"]
	var holder := _holder(host, -1.0, [Vector3(town.x, 0.0, town.y), Vector3(rp.x, 0.0, rp.y)])
	TrafficCar.level_override = -1.0
	TrafficCar.hour_override = 17.5
	var overlaps := 0
	var max_wait := 0.0
	var max_free := 0.0
	var cars_sum := 0
	var samples := 0
	var used: Dictionary = {}
	for step in 9000:
		TrafficCar.step_all(DT)
		if step % 10 == 0:
			overlaps += _touches("rush")
			samples += 1
			for x in TrafficCar.cars:
				var tc: TrafficCar = x
				if not tc.active:
					continue
				cars_sum += 1
				max_wait = maxf(max_wait, tc.wait)
				if not tc._at_red:
					max_free = maxf(max_free, tc.wait)
				var sg: TrafficGraph.Seg = TrafficGraph.segs[tc.seg]
				if sg.kind == 1:
					used[(TrafficGraph.nodes[sg.node] as TrafficGraph.Junction).kind] = true
	check.call(overlaps == 0, "plan drive: no two cars inside each other in 5 minutes of evening rush (%d)" % overlaps)
	check.call(TrafficCar.stat_respawns == 0 and TrafficCar.stat_unjams == 0 and max_free < 60.0 and max_wait < 2.0 * TrafficLights.CYCLE + 15.0,
		"plan drive: nobody stuck, nobody taken off the road (longest wait %.0f s, %.0f s not counting red lights; %d took another way)" % [max_wait, max_free, TrafficCar.stat_reroutes])
	check.call(used.has(PlanLanes.KIND_SIGNAL) and used.has(PlanLanes.KIND_RING) and used.has(PlanLanes.KIND_STOP),
		"plan drive: cars cross lights, roundabouts and stop junctions (%.0f cars out on average)" % (float(cars_sum) / maxf(1.0, float(samples))))
	var c0: TrafficCar = null
	for x in TrafficCar.cars:
		if (x as TrafficCar).active and (x as TrafficCar).s > 12.0:
			c0 = x
			break
	if c0 != null:
		var seg := c0.seg
		var s := c0.s
		TrafficHub.last_seq = -1
		var buf := TrafficHub.pack(Vector3.INF, 9, 0)
		c0.s = 0.0
		check.call(TrafficHub.unpack(buf) and c0.seg == seg and absf(c0.s - s) < 0.03, "plan drive: the network message carries a car on the new lanes to where the host has it")
		TrafficHub.last_seq = -1
	_tidy(holder)
