extends RefCounted
## Picture tours and measurements for the traffic of the new map (start the game with `-- --newmap --shot mape_...`):
##   mape_pics    top-down picture sequences and ground views: the proof corner, a roundabout, a light junction,
##                Main Street; and the lanes drawn over the plan              -> shots/full/mape_*.png
##   mape_soak    ten minutes of rush hour round four stand-in players, fast-forward, nothing drawn: cars inside
##                each other, cars standing longer than a red light allows, cars taken off the road
##   mape_bench   what the traffic costs per physics tick and per picture with a full rush hour round the camera
## Hooked in scenes/main.gd next to the other tours. Until the road builder's roads stand, a flat preview of the
## plan's roads is drawn under the cars (only in these tours), so the pictures can be read.

const PlanLanes := preload("res://scripts/mapplan/plan_lanes.gd")
const PlanTraffic := preload("res://scripts/mapplan/plan_traffic.gd")
const DT := 1.0 / 30.0


static func run(main: Node, _p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	var shot := String(main.get_node("/root/Settings").get("cl_shot"))
	if not MapPlan.on():
		print("[mape] start with -- --newmap: the traffic of the new map only exists there")
		tree.quit()
		return
	await tree.create_timer(4.0).timeout
	# until the places are moved to their lots (packages F1, F2, G), some of today's buildings and fences stand on the
	# new roads and the host shuts those lanes; the tours open them again so they show the plan's traffic
	var shut := 0
	for l in TrafficGraph.lanes:
		if TrafficGraph.is_closed(l):
			shut += 1
	TrafficGraph.close_lanes([])
	print("[mape] %d lanes were shut by things of today's map standing on the new roads; opened again for the tour" % shut)
	for tl in tree.root.find_children("TrafficLights", "", true, false):
		var n3 := tl as Node3D
		var meshes := n3.find_children("*", "GeometryInstance3D", true, false)
		var box := AABB()
		for m in meshes:
			if m is MeshInstance3D and (m as MeshInstance3D).mesh != null:
				box = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).mesh.get_aabb()
				break
		print("[mape] lights node %s at %s visible %s (in tree %s), %d drawn parts, first part box %s" % [n3.get_path(), str(n3.global_position), str(n3.visible), str(n3.is_visible_in_tree()), meshes.size(), str(box)])
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	print("[mape] lane graph: %s" % str(PlanLanes.stats))
	if shot.begins_with("mape_soak"):
		await _soak(tree)
	elif shot.begins_with("mape_bench"):
		await _bench(main, world)
	else:
		await _pics(main, world)
	TrafficCar.test_players = PackedVector3Array()
	TrafficCar.hour_override = -1.0
	tree.quit()


# ============================================================================================ pictures
static func _pics(main: Node, world: Node3D) -> void:
	var tree := main.get_tree()
	main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	var prev := _preview(world, true, false)   # (master builds stand-in ground and roads on --newmap: only the lanes are drawn over them)
	var cam := Camera3D.new()
	cam.far = 1500.0
	world.add_child(cam)
	cam.current = true
	# every place comes from the plan (the map planner moves things): the proof corner, its turning circle and light,
	# a light on Main Street, a street with kerb bays
	var pc := MapPlan.proof_corner()
	var corner := pc.get_center()
	var csize := maxf(pc.size.x, pc.size.y) * 0.9
	var circ := Vector2.INF
	var court_from := Vector2.INF
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.kind == PlanLanes.KIND_CIRCLE and (circ == Vector2.INF or pc.has_point(j.pos)):
			circ = j.pos
			var lin: TrafficGraph.Seg = TrafficGraph.segs[j.ins[0]]
			court_from = lin.pts[0]
	var sig := _signal_near(corner)
	var main_mid := Vector2.ZERO
	var main_n := 0
	for e: Dictionary in MapPlan.edges():
		if String(e["name"]) == "Main Street":
			var mp: Array = (e["pts"] as Array)[(e["pts"] as Array).size() / 2]
			main_mid += Vector2(float(mp[0]), float(mp[1]))
			main_n += 1
	main_mid = main_mid / float(maxi(1, main_n)) if main_n > 0 else corner
	var main_sig := _signal_near(main_mid)
	var bay := main_mid
	var bay_dir := Vector2(1, 0)
	if PlanTraffic.dyn_lane.size() > 0:
		var bl := PlanTraffic.dyn_lane[PlanTraffic.dyn_lane.size() / 2]
		var bp := TrafficGraph.pos(bl, PlanTraffic.dyn_s[PlanTraffic.dyn_lane.size() / 2])
		var bd := TrafficGraph.dir(bl, PlanTraffic.dyn_s[PlanTraffic.dyn_lane.size() / 2])
		bay = Vector2(bp.x, bp.z)
		bay_dir = Vector2(bd.x, bd.z)
	print("[mape] tour places: proof corner %s, turning circle %s, light %s, Main Street %s (light %s), kerb bays %s" % [str(corner), str(circ), str(sig), str(main_mid), str(main_sig), str(bay)])
	# 1) the lanes over the plan: the whole region, the proof corner, one roundabout
	var b := MapPlan.bounds()
	await _top(tree, cam, b.get_center(), b.size.y * 1.02, "lanes_region")
	await _top(tree, cam, corner, csize, "lanes_corner")
	var ring: Dictionary = TrafficGraph.rbs[0]
	await _top(tree, cam, ring["pos"], 70.0, "lanes_roundabout")
	if prev[1] != null:
		(prev[1] as Node).queue_free()   # the lane lines
	# 2) cars: the proof corner (Holly Street, Sugarplum Street, Mistletoe Court and its turning circle)
	TrafficCar.hour_override = 8.25
	await _scene(tree, cam, corner, csize, "corner", 6, 2.0)
	if circ != Vector2.INF:
		_send_to_circle(circ)
		await _scene(tree, cam, circ.lerp(court_from, 0.3), 70.0, "circle", 7, 2.0, false)
		await _ground(tree, cam, Vector3(court_from.x, 0, court_from.y), Vector3(circ.x, 0, circ.y), 7.0, "corner_court")
	# 3) a roundabout of the ring
	var rp: Vector2 = ring["pos"]
	await _scene(tree, cam, rp, 90.0, "roundabout", 8, 1.5)
	await _ground(tree, cam, Vector3(rp.x + 34.0, 0, rp.y + 9.0), Vector3(rp.x, 0, rp.y), 6.0, "roundabout_ground")
	# 4) a light junction by the proof corner, then one on Main Street
	await _scene(tree, cam, sig, 90.0, "signal", 8, 2.5)
	await _ground(tree, cam, Vector3(sig.x - 3.0, 0, sig.y + 40.0), Vector3(sig.x, 0, sig.y), 4.0, "signal_ground")
	await _ground(tree, cam, Vector3(main_sig.x - 28.0, 0, main_sig.y + 9.0), Vector3(main_sig.x, 0, main_sig.y), 3.0, "lights_ground")
	await _scene(tree, cam, main_sig, 240.0, "mainstreet", 4, 3.0)
	# 5) parked cars in their bays, and cars coming and going
	await _scene(tree, cam, bay, 90.0, "parked", 2, 2.0)
	var side := Vector2(-bay_dir.y, bay_dir.x)
	await _ground(tree, cam, Vector3(bay.x - bay_dir.x * 40.0 - side.x * 6.0, 0, bay.y - bay_dir.y * 40.0 - side.y * 6.0), Vector3(bay.x, 0, bay.y), 3.0, "parked_ground")
	print("[mape] pictures done")


## The light junction of the plan nearest to `p`.
static func _signal_near(p: Vector2) -> Vector2:
	var best := p
	var bd := INF
	for n: Dictionary in MapPlan.signals():
		var q := Vector2(float(n["x"]), float(n["z"]))
		if q.distance_to(p) < bd:
			bd = q.distance_to(p)
			best = q
	return best


## The camera straight down on `c`, `size` metres from top to bottom, north up.
static func _top(tree: SceneTree, cam: Camera3D, c: Vector2, size: float, name: String) -> void:
	_clear_air(tree, true)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	var y := MapPlan.height(c.x, c.y)
	cam.global_position = Vector3(c.x, y + (420.0 if size > 400.0 else 130.0), c.y)
	cam.look_at(Vector3(c.x, y, c.y), Vector3(0, 0, -1))
	await _frames(tree, 6)
	if name != "":
		await _save(tree, name)


static func _ground(tree: SceneTree, cam: Camera3D, from: Vector3, to: Vector3, up: float, name: String) -> void:
	_clear_air(tree, false)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 60.0
	cam.global_position = Vector3(from.x, MapPlan.surface_height(from.x, from.z) + up, from.z)
	cam.look_at(Vector3(to.x, MapPlan.surface_height(to.x, to.z) + 1.0, to.z), Vector3.UP)
	await _frames(tree, 20)
	await _save(tree, name)


## Traffic round `c` at the hour that is set: a minute of fast-forward so the roads are in use, then `n` pictures
## `gap` seconds apart from straight above.
static func _scene(tree: SceneTree, cam: Camera3D, c: Vector2, size: float, name: String, n: int, gap: float, warm: bool = true) -> void:
	await _top(tree, cam, c, size, "")
	if warm:
		TrafficCar.test_players = PackedVector3Array([Vector3(c.x, MapPlan.height(c.x, c.y), c.y)])
		TrafficCar._manage(true)
		TrafficCar.fast = true
		for k in 2400:
			TrafficCar.step_all(DT)
			if k % 300 == 0:
				await tree.process_frame
		TrafficCar.fast = false
		for x in TrafficCar.cars:
			var tc: TrafficCar = x
			if tc.active:
				tc._show(0.0, true)
	var near := 0
	for x in TrafficCar.cars:
		var tc2: TrafficCar = x
		if tc2.active and Vector2(tc2.where().x, tc2.where().z).distance_to(c) < size:
			near += 1
	print("[mape] %s: %d cars out, %d in the picture, the roads want %.0f" % [name, TrafficCar.active_count(), near, PlanTraffic.wanted])
	await tree.create_timer(1.0).timeout
	for k in n:
		await _save(tree, "%s_%d" % [name, k + 1])
		await tree.create_timer(gap).timeout


## Put a car on the street that ends in the turning circle at `at`, 30 m before the circle (for the pictures).
static func _send_to_circle(at: Vector2) -> void:
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.kind != PlanLanes.KIND_CIRCLE or j.pos.distance_to(at) > 3.0:
			continue
		var lane: int = j.ins[0]
		var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
		for x in TrafficCar.cars:
			var c: TrafficCar = x
			if c.active:
				continue
			c.seg = lane
			c.s = maxf(4.0, sg.length - 30.0)
			c.v = 6.0
			c.wait = 0.0
			c.want = 0.0
			c._goal = -1
			c._park_lane = lane
			c._park_want = false
			c.nxt = sg.nexts[0]
			var idx := sg.cars.size()
			for k in sg.cars.size():
				if (sg.cars[k] as TrafficCar).s < c.s and idx > k:
					idx = k
			sg.cars.insert(idx, c)
			c._set_active(true)
			c._show(0.0, true)
			return


## Straight-down pictures: no fog, falling snow or paper effect in the way (ground pictures keep the game's look).
static var _air: Array = []


static func _clear_air(tree: SceneTree, clear: bool) -> void:
	if _air.is_empty():
		for n in tree.root.find_children("*", "", true, false):
			var scr: Script = n.get_script()
			if scr != null and (scr.resource_path.ends_with("post_fx.gd") or scr.resource_path.ends_with("snowfall.gd")):
				_air.append(n)
			elif n is WorldEnvironment and (n as WorldEnvironment).environment != null:
				_air.append(n)
	for n in _air:
		if not is_instance_valid(n):
			continue
		if n is WorldEnvironment:
			(n as WorldEnvironment).environment.fog_enabled = not clear
			(n as WorldEnvironment).environment.volumetric_fog_enabled = false
		else:
			(n as Node3D).visible = not clear


static func _frames(tree: SceneTree, n: int) -> void:
	for k in n:
		await tree.process_frame


static func _save(tree: SceneTree, name: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("res://shots/full/mape_%s.png" % name)
	print("[mape] saved shots/full/mape_%s.png draw_calls=%d" % [name, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


## A flat picture of the plan's roads under the cars (tours only) and the lanes as thin lines: [roads, lanes].
static func _preview(world: Node3D, with_lanes: bool, with_roads: bool = true) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asphalt := Color("#474c55")
	var dirt := Color("#8b7a63")
	var walk := Color("#b4b8c1")
	var paint := Color("#f2f4f7")
	var green := Color("#dfe7ee")
	for e: Dictionary in MapPlan.edges():
		var c := MapPlan.road_class(String(e["cls"]))
		var hw := float(c.get("w", 8.0)) * 0.5
		var wk := float(c.get("walk", 0.0))
		var col := dirt if String(c.get("surface", "asphalt")) != "asphalt" else asphalt
		var pts := MapPlan.edge_points(int(e["id"]))
		for i in pts.size() - 1:
			if wk > 0.0:
				_strip(st, pts[i], pts[i + 1], hw + wk, 0.02, walk)
			_strip(st, pts[i], pts[i + 1], hw, 0.04, col)
	var rr := float(MapPlan.data().get("roundabout_r", 15.0))
	for n: Dictionary in MapPlan.nodes():
		var at := Vector3(float(n["x"]), float(n["y"]), float(n["z"]))
		if String(n["type"]) == "roundabout":
			_disc(st, at, rr, 0.05, asphalt)
			_disc(st, at, PlanLanes.RR - 3.0, 0.3, green)
		else:
			var widest := 0.0
			for eid in n["arms"]:
				widest = maxf(widest, float(MapPlan.road_class(String(MapPlan.edge(int(eid))["cls"])).get("w", 8.0)) * 0.5)
			_disc(st, at, widest, 0.045, asphalt)
	for ci: Dictionary in MapPlan.circles():
		_disc(st, Vector3(float(ci["x"]), float(ci["y"]), float(ci["z"])), float(ci["r"]), 0.05, asphalt)
	for i in PlanTraffic.z_c.size():
		var zc := PlanTraffic.z_c[i]
		var u := PlanTraffic.z_u[i]
		var along := Vector2(-u.y, u.x)
		var y := MapPlan.surface_height(zc.x, zc.y) + 0.07
		var k := -PlanTraffic.z_hl[i] + 0.4
		while k < PlanTraffic.z_hl[i] - 0.2:
			var a := zc + u * k - along * PlanTraffic.z_hw[i]
			var b := zc + u * k + along * PlanTraffic.z_hw[i]
			_strip(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), 0.25, 0.0, paint)
			k += 1.0
	var b := MapPlan.bounds()
	var floor_y := 1.0e9
	for n2: Dictionary in MapPlan.nodes():
		floor_y = minf(floor_y, float(n2["y"]))
	floor_y -= 1.5
	_strip(st, Vector3(b.position.x, floor_y, b.get_center().y), Vector3(b.end.x, floor_y, b.get_center().y), b.size.y * 0.5, 0.0, Color("#e9edf1"))
	var roads: MeshInstance3D = null
	if with_roads:
		roads = Props.vc_commit(st, world, 0.0, 0.0, false)
		roads.name = "MapePreviewRoads"
	var lanes: MeshInstance3D = null
	if with_lanes:
		var sl := SurfaceTool.new()
		sl.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sg: TrafficGraph.Seg in TrafficGraph.segs:
			var col2 := Color("#ffd23f") if sg.kind == 0 else Color("#19c3ff")
			if sg.rb >= 0:
				col2 = Color("#ff4b3e")
			if sg.stop:
				col2 = Color("#ff9f1c")
			for i in sg.pts.size() - 1:
				_strip(sl, Vector3(sg.pts[i].x, sg.ys[i], sg.pts[i].y), Vector3(sg.pts[i + 1].x, sg.ys[i + 1], sg.pts[i + 1].y), 0.18 if sg.kind == 1 else 0.3, 0.12, col2)
		lanes = Props.vc_commit(sl, world, 0.0, 0.0, false)
		lanes.name = "MapePreviewLanes"
	return [roads, lanes]


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, half: float, lift: float, col: Color) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if d.length() < 0.01:
		return
	var side := Vector3(-d.z, 0.0, d.x).normalized() * half
	var up := Vector3(0, lift, 0)
	var v := [a - side + up, a + side + up, b + side + up, b - side + up]
	st.set_normal(Vector3.UP)
	st.set_color(col)
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.add_vertex(v[i])


static func _disc(st: SurfaceTool, c: Vector3, r: float, lift: float, col: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(col)
	var n := 28
	for k in n:
		var a0 := float(k) / float(n) * TAU
		var a1 := float(k + 1) / float(n) * TAU
		st.add_vertex(c + Vector3(0, lift, 0))
		st.add_vertex(c + Vector3(cos(a0) * r, lift, sin(a0) * r))
		st.add_vertex(c + Vector3(cos(a1) * r, lift, sin(a1) * r))


# ============================================================================================ soak
## Ten minutes of rush hour, fast-forward: a player downtown, one at a ring roundabout, one in Maple Hill by the
## proof corner, and one who drives round the ring at 22 m/s (cars appear ahead of him and leave behind him).
static func _soak(tree: SceneTree) -> void:
	var town := PlanTraffic.town()
	var ring: Dictionary = TrafficGraph.rbs[0]
	var rp: Vector2 = ring["pos"]
	var route: Dictionary = TrafficCar.routes[0]
	var total: float = route["total"]
	var along := 0.0
	TrafficCar.fast = true
	TrafficCar.hour_override = 17.4
	TrafficCar.level_override = -1.0
	TrafficCar.stat_respawns = 0
	TrafficCar.stat_unjams = 0
	TrafficCar.stat_reroutes = 0
	TrafficCar.stat_left = 0
	TrafficCar.stat_parks = 0
	TrafficCar.stat_pullouts = 0
	var overlaps := 0
	var max_free := 0.0
	var max_red := 0.0
	var cars_sum := 0
	var samples := 0
	var moved := 0.0
	var worst_where := Vector3.ZERO
	var long_waits := 0      # cars that stood more than 45 s without a red light (counted once each)
	var flagged: Dictionary = {}
	var t0 := Time.get_ticks_msec()
	var steps := 18000
	var stand := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])   # how long standing cars had stood, in 10 s steps
	for step in steps:
		if step % 30 == 0:
			along = fposmod(along + 22.0, total)
			var rv := TrafficCar.pos_on(0, along)
			TrafficCar.test_players = PackedVector3Array([Vector3(town.x, 0, town.y), Vector3(rp.x, 0, rp.y), Vector3(MapPlan.proof_corner().get_center().x, 0, MapPlan.proof_corner().get_center().y), rv])
		if step == steps / 2:
			TrafficCar.hour_override = 8.3   # second half: the morning rush (the other way)
		TrafficCar.step_all(DT)
		if step % 10 == 0:
			overlaps += TrafficHub.count_overlaps()
			samples += 1
			for x in TrafficCar.cars:
				var c: TrafficCar = x
				if not c.active:
					continue
				cars_sum += 1
				moved += c.v
				if c._at_red:
					max_red = maxf(max_red, c.wait)
				elif c.wait > max_free:
					max_free = c.wait
					worst_where = c.where()
				if c.wait > 45.0 and not c._at_red and not flagged.has(c.id):
					flagged[c.id] = true
					long_waits += 1
					var sg: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
					var j: TrafficGraph.Junction = TrafficGraph.nodes[sg.node]
					print("[mape] soak: car %d has stood %.0f s at (%.0f, %.0f) on %s %d before junction kind %d (plan node %d), asked %s | %d in the queue, %.1f m to the line, res %d, next %d, light %d, thing in the road %.1f m, park %d, %d waiting there" % [
						c.id, c.wait, c.where().x, c.where().z, "lane" if sg.kind == 0 else "curve", c.seg, j.kind, j.plan, str(c._asked >= 0),
						sg.cars.find(c), sg.length - c.s - TrafficCar.line_stop(c.seg), c._res, c.nxt, TrafficLights.state_at(c.seg, TrafficCar._light_t), c._obs_gap, c._park, j.wait_who.size()])
				elif c.wait < 1.0 and flagged.has(c.id):
					flagged.erase(c.id)
		if step % 300 == 299:
			for x in TrafficCar.cars:
				var c2: TrafficCar = x
				if c2.active and c2.wait > 1.0:
					stand[clampi(int(c2.wait / 10.0), 0, 6)] += 1
		if step % 600 == 0:
			await tree.process_frame
	var secs := float(steps) * DT
	print("[traffic] plan soak: %.0f s of rush hour round 4 players (one driving the ring), avg %.0f cars out, avg speed %.1f m/s | overlaps=%d stuck=%d taken_off=%d stood_over_45s_without_red=%d | longest wait %.0f s (not at a light), %.0f s at a red light (a cycle is %.0f s) | %d took another way, %d left because nobody was near | %d pulled into a kerb bay, %d pulled out | %.1f s to compute" % [
		secs, float(cars_sum) / float(maxi(1, samples)), moved / float(maxi(1, cars_sum)), overlaps, TrafficCar.stat_respawns, TrafficCar.stat_unjams, long_waits,
		max_free, max_red, TrafficLights.CYCLE, TrafficCar.stat_reroutes, TrafficCar.stat_left, TrafficCar.stat_parks, TrafficCar.stat_pullouts, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("[traffic] plan soak: standing cars by how long they had stood (every 10 s looked): under 10 s %d, 10-20 s %d, 20-30 s %d, 30-40 s %d, 40-50 s %d, 50-60 s %d, over 60 s %d; longest free wait was at (%.0f, %.0f)" % [
		stand[0], stand[1], stand[2], stand[3], stand[4], stand[5], stand[6], worst_where.x, worst_where.z])
	TrafficCar.fast = false


# ============================================================================================ cost
## The real game loop (cars think at their own pace by distance) with a full evening rush round the camera,
## downtown: milliseconds per physics tick and per picture, car steps a second.
static func _bench(main: Node, world: Node3D) -> void:
	var tree := main.get_tree()
	var cam := Camera3D.new()
	cam.far = 1200.0
	world.add_child(cam)
	cam.current = true
	var gate: Array = MapPlan.ranch().get("gate", [0, 0])
	for row: Array in [["downtown", PlanTraffic.town()], ["a roundabout of the ring", (TrafficGraph.rbs[0] as Dictionary)["pos"]], ["a country road (the ranch gate)", Vector2(float(gate[0]) + 60.0, float(gate[1]))]]:
		var c: Vector2 = row[1]
		var y := MapPlan.surface_height(c.x, c.y)
		cam.global_position = Vector3(c.x + 30.0, y + 9.0, c.y + 26.0)
		cam.look_at(Vector3(c.x, y + 1.0, c.y), Vector3.UP)
		TrafficCar.hour_override = 17.5
		TrafficCar.test_players = PackedVector3Array([Vector3(c.x, y, c.y)])
		TrafficCar._manage(true)
		TrafficCar.fast = true
		for k in 1800:
			TrafficCar.step_all(DT)
			if k % 300 == 0:
				await tree.process_frame
		TrafficCar.fast = false
		for x in TrafficCar.cars:
			var tc: TrafficCar = x
			if tc.active:
				tc._show(0.0, true)
		await tree.create_timer(3.0).timeout
		TrafficHub.bench_reset()
		TrafficCar.bench_reset()
		var t0 := Time.get_ticks_msec()
		await tree.create_timer(20.0).timeout
		var secs := float(Time.get_ticks_msec() - t0) / 1000.0
		print("[traffic] plan bench, %s: %d cars out (the roads want %.0f) | %.3f ms per physics tick (worst %.2f), %.3f ms per picture | %s" % [
			String(row[0]), TrafficCar.active_count(), PlanTraffic.wanted,
			float(TrafficHub.bench_tick_us) / 1000.0 / maxf(1.0, float(TrafficHub.bench_ticks)), float(TrafficHub.bench_worst_tick_us) / 1000.0,
			float(TrafficHub.bench_pic_us) / 1000.0 / maxf(1.0, float(TrafficHub.bench_pics)), TrafficCar.bench_text(secs)])
		# where the time goes (measured separately: the stopwatches cost a little themselves)
		TrafficCar.part_us.fill(0)
		TrafficCar.part_n.fill(0)
		TrafficCar.dbg_us.fill(0)
		TrafficCar.profile_parts = true
		await tree.create_timer(8.0).timeout
		TrafficCar.profile_parts = false
		var pu := TrafficCar.part_us
		var pn := TrafficCar.part_n
		var tk := float(maxi(1, pn[0]))
		print("[traffic] plan bench parts, %s: per tick (us) players+scan+walkers %.1f (light %.1f, players %.1f, scan %.1f, walkers %.1f), junctions %.1f, car steps %.1f, bodies %.1f, who is out %.1f | per car step (us) pace %.1f, look %.1f, drive %.1f, show %.1f, after %.1f (%d steps)" % [
			String(row[0]), pu[0] / tk, TrafficCar.dbg_us[0] / tk, TrafficCar.dbg_us[1] / tk, TrafficCar.dbg_us[2] / tk, TrafficCar.dbg_us[3] / tk,
			pu[1] / float(maxi(1, pn[1])), pu[2] / float(maxi(1, pn[2])), pu[3] / float(maxi(1, pn[3])), pu[4] / float(maxi(1, pn[4])),
			pu[5] / float(maxi(1, pn[5])), pu[6] / float(maxi(1, pn[5])), pu[7] / float(maxi(1, pn[5])), pu[8] / float(maxi(1, pn[5])), pu[9] / float(maxi(1, pn[5])), pn[5]])
	cam.queue_free()
