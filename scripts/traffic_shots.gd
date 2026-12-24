class_name TrafficShots
extends RefCounted
## Picture tours for the town traffic (rush hours, night, wheels on the new roads). Started with
## `--shot trafficrush_<what>` (main.gd hands it over): morning, evening, night, wheels, zebra.
## Pictures land in shots/ as trafficrush_<what>_<name>.png; the numbers go to the log.


static func run(main: Node, p: Node3D) -> void:
	var what := Settings.cl_shot.trim_prefix("trafficrush").trim_prefix("_")
	var ticks := OS.get_environment("BHR_TICKS")   # e.g. 60: run this tour at another physics tick rate
	if ticks.is_valid_int() and int(ticks) >= 10:
		Engine.physics_ticks_per_second = int(ticks)
		print("[traffic] physics ticks set to %d a second for this tour" % int(ticks))
	if what == "bench":
		await _bench(main, p)
		main.get_tree().quit()
		return
	if what == "smooth":
		await _smooth(main, p)
		main.get_tree().quit()
		return
	var cam := Camera3D.new()
	cam.fov = 55
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var town := TrafficCar.downtown()
	match what:
		"morning":
			await _rush(main, p, cam, 8.25, "jam_morning_downtown", Vector3(town.x + 30.0, 0, CityPlan.AVE_Z),
				[[Vector3(-22, 14, 16), Vector3(-2, 0, -1)], [Vector3(-26, 3.2, 3.5), Vector3(0, 0.8, -1.2)]])
		"evening":
			var b := _bridge()
			await _rush(main, p, cam, 17.5, "jam_evening_bridge", Vector3(b.x, 0, b.y),
				[[Vector3(16, 11, -14), Vector3(0, 0, 4)], [Vector3(5.5, 2.6, -24), Vector3(-0.5, 0.6, 0)]])
		"night":
			await _rush(main, p, cam, 23.5, "night_calm", Vector3(town.x + 30.0, 0, CityPlan.AVE_Z),
				[[Vector3(-22, 14, 16), Vector3(-2, 0, -1)]])
		"wheels":
			await _wheels(main, p, cam)
		"zebra":
			await _zebra(main, p, cam)
		"lights":
			await _lights(main, p, cam, 12.0, "lights_day")
		"lightsnight":
			await _lights(main, p, cam, 22.5, "lights_night")
		"lightsboth":
			await _lights(main, p, cam, 12.0, "lights_day")
			await _lights(main, p, cam, 22.5, "lights_night")
		"r2":
			await _r2(main, p, cam)
		"all":
			# everything in one start (the world loads once). The morning picture is taken with the
			# closed road pieces opened: today a tower on East Avenue and a house on the bridge road cut
			# New Evergreen off, so no car from outside can get in (see FINDINGS).
			var keep := TrafficGraph.closed.duplicate()
			var keep_c := TrafficGraph.closed_conns.duplicate()
			TrafficGraph.close_lanes([])
			await _rush(main, p, cam, 8.25, "jam_morning_downtown_roads_opened", Vector3(town.x + 30.0, 0, CityPlan.AVE_Z),
				[[Vector3(-22, 14, 16), Vector3(-2, 0, -1)], [Vector3(-26, 3.2, 3.5), Vector3(0, 0.8, -1.2)]])
			TrafficGraph.closed = keep
			TrafficGraph.closed_conns = keep_c
			TrafficCar.clear_closed()
			var b2 := _bridge()
			await _rush(main, p, cam, 17.5, "jam_evening_bridge", Vector3(b2.x, 0, b2.y),
				[[Vector3(16, 11, -14), Vector3(0, 0, 4)], [Vector3(5.5, 2.6, -24), Vector3(-0.5, 0.6, 0)]])
			await _lights(main, p, cam, 12.0, "lights_day")
			await _wheels(main, p, cam)
			await _zebra(main, p, cam)
			await _rush(main, p, cam, 23.5, "night_calm", Vector3(town.x + 30.0, 0, CityPlan.AVE_Z),
				[[Vector3(-22, 14, 16), Vector3(-2, 0, -1)]])
			await _lights(main, p, cam, 22.5, "lights_night")
		_:
			print("[traffic] unknown tour '%s' (morning, evening, night, wheels, zebra)" % what)
	main.get_tree().quit()


## `--shot trafficrush_bench`: what the traffic costs, in the player's own view, at full rush hour.
## Per place (env BHR_TRAFFIC_PLACES, default "downtown,oldtown,ranch"): cars out / near, milliseconds per
## physics tick and per picture spent on traffic (averaged over 6 s, twice), the frame split from PerfProbe,
## and the time of each part of a car's step.
static func _bench(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var probe := PerfProbe.new()
	main.add_child(probe)
	TrafficCar.level_override = 1.0
	var places: Array = [
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
	]
	var only := OS.get_environment("BHR_TRAFFIC_PLACES").split(",", false)
	for pl: Array in places:
		if not only.is_empty() and not only.has(String(pl[0])):
			continue
		var at: Vector2 = pl[1]
		var top := Vector3(at.x, MapBuilder.height(at.x, at.y) + 30.0, at.y)
		var q := PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 60, 0))
		q.exclude = [(p as CollisionObject3D).get_rid()]
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		p.global_position = ((hit["position"] as Vector3) if not hit.is_empty() else top - Vector3(0, 29, 0)) + Vector3(0, 0.2, 0)
		await _hold(tree, 5.0)
		for round in 2:
			TrafficHub.bench_reset()
			TrafficCar.bench_reset()
			probe.reset()
			await _hold(tree, 6.0)
			var b := probe.read()
			var near := 0
			for x in TrafficCar.cars:
				var tc: TrafficCar = x
				if tc.active and tc.where().distance_to(p.global_position) < TrafficCar.NEAR_DIST:
					near += 1
			var secs := maxf(0.001, float(TrafficHub.bench_ticks) / maxf(1.0, b.ticks_per_s))
			print("[tbench] %s run %d: %d cars out, %d within %.0f m | traffic %.3f ms per tick (worst tick %.2f ms), %.3f ms per picture | %s | %.1f fps, %.2f ticks per picture (%.0f a second), per tick: all nodes %.2f ms, physics engine %.2f ms | per picture: node frame work %.2f ms, drawing %.2f ms" % [
				pl[0], round + 1, TrafficCar.active_count(), near, TrafficCar.NEAR_DIST,
				float(TrafficHub.bench_tick_us) / 1000.0 / maxf(1.0, float(TrafficHub.bench_ticks)), float(TrafficHub.bench_worst_tick_us) / 1000.0,
				float(TrafficHub.bench_pic_us) / 1000.0 / maxf(1.0, float(TrafficHub.bench_pics)), TrafficCar.bench_text(secs),
				b.fps, b.ticks_per_frame, b.ticks_per_s, b.node_phys_tick, b.engine_phys_tick, b.node_proc, b.draw])
		# where a car's step goes (timers around each part: a little slower than the real thing)
		TrafficCar.profile_parts = true
		for k in TrafficCar.part_us.size():
			TrafficCar.part_us[k] = 0
			TrafficCar.part_n[k] = 0
		for k in TrafficCar.dbg_us.size():
			TrafficCar.dbg_us[k] = 0
		TrafficHub.bench_reset()
		await _hold(tree, 4.0)
		TrafficCar.profile_parts = false
		var ticks := maxf(1.0, float(TrafficHub.bench_ticks))
		var names := ["obstacle scan", "junctions", "car steps", "bodies near players", "who is out", "(step: pace", "look", "drive", "show", "after)"]
		var parts := PackedStringArray()
		for k in names.size():
			parts.append("%s %.3f ms per tick (%.1f calls per tick, %.1f us each)" % [names[k], float(TrafficCar.part_us[k]) / 1000.0 / ticks,
				float(TrafficCar.part_n[k]) / ticks, float(TrafficCar.part_us[k]) / maxf(1.0, float(TrafficCar.part_n[k]))])
		print("[tbench] %s parts: %s" % [pl[0], ", ".join(parts)])
		var vis_nodes := 0
		var c0: TrafficCar = TrafficCar.cars[0]
		var st: Array[Node] = [c0._vis]
		while not st.is_empty():
			var nd: Node = st.pop_back()
			vis_nodes += 1
			st.append_array(nd.get_children())
		var t_scan := Time.get_ticks_usec()
		for k in 20:
			TrafficCar._scan_obstacles()
		t_scan = Time.get_ticks_usec() - t_scan
		print("[tbench] %s counts: %d obstacles (%d players, %d vehicles, %d trucks/police), %d grid cells with walkers, %d nodes in one car's picture, one obstacle scan %.0f us" % [pl[0],
			TrafficCar.obstacles.size() + TrafficCar._slow_obs.size(), tree.get_nodes_in_group("players").size(), tree.get_nodes_in_group("vehicles").size(), tree.get_nodes_in_group("npc_cars").size(),
			TrafficCar._wgrid.size(), vis_nodes, float(t_scan) / 20.0])
		var dn := float(TrafficCar.dbg_us[4])
		print("[tbench] %s fixed per tick (us): light clock %.1f, players %.1f, obstacle scan %.1f, walkers %.1f | %.2f junction rounds per tick, %.1f us each" % [pl[0],
			float(TrafficCar.dbg_us[0]) / ticks, float(TrafficCar.dbg_us[1]) / ticks, float(TrafficCar.dbg_us[2]) / ticks, float(TrafficCar.dbg_us[3]) / ticks,
			dn / ticks, float(TrafficCar.dbg_us[5]) / maxf(1.0, dn)])
	TrafficCar.level_override = -1.0
	probe.queue_free()


## `--shot trafficrush_smooth` (host or client): stand on the pavement at the busiest crossing, then follow
## three moving cars on screen, one after another, picture by picture for 3 seconds each: how far the
## drawn car moved in each picture (as a speed), the biggest change from one picture to the next, and
## pictures where it stood still while driving. Brain steps happen a few times a second; the picture must
## not show them. Six pictures of the crossing go to shots/trafficrush_smooth_NN.png.
static func _smooth(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	if Net.is_host():
		TrafficCar.level_override = 1.0
	var j: TrafficGraph.Junction = TrafficGraph.nodes[TrafficGraph.busiest_junction()]
	var c := _ground(Vector3(j.pos.x, 0, j.pos.y))
	p.global_position = c + Vector3(-16.0, 1.0, 12.5)   # on the pavement
	var cam := Camera3D.new()
	cam.fov = 50
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = c + Vector3(-21.0, 4.6, 5.6)
	cam.look_at(c + Vector3(4, 0.4, -0.5), Vector3.UP)
	if Net.is_host():
		await _hold(tree, 8.0)
	else:
		await tree.create_timer(8.0).timeout
	for k in 6:
		await tree.create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("%02d" % k)
	var done: Array = []
	for round in 3:
		var car: TrafficCar = null
		var waited := 0.0
		while car == null and waited < 20.0:   # (wait for a car to come by)
			for x in TrafficCar.cars:
				var tc: TrafficCar = x
				if tc.active and not done.has(tc) and tc.v > 3.0 and tc._vis.global_position.distance_to(cam.global_position) < 50.0:
					car = tc
					break
			if car == null:
				await tree.create_timer(0.25).timeout
				waited += 0.25
		if car == null:
			print("[tsmooth] no moving car came by within 20 s")
			continue
		done.append(car)
		await tree.process_frame
		var last := car._vis.global_position
		var last_t := TrafficCar.draw_t
		var speeds := PackedFloat32Array()
		var hitch := PackedByteArray()   # 1 = this picture came after a hitch (over 40 ms): not counted
		var steps := 0
		var t_last := car._t_last
		var t := 0.0
		while t < 3.0:
			await tree.process_frame
			t += main.get_process_delta_time()
			# speed in the traffic's own clock (what the glide uses), so frame-time wobble does not count
			var dt := TrafficCar.draw_t - last_t
			if dt <= 0.0:
				continue
			var now := car._vis.global_position
			speeds.append(now.distance_to(last) / dt)
			hitch.append(1 if main.get_process_delta_time() > 0.04 else 0)
			last = now
			last_t = TrafficCar.draw_t
			if car._t_last != t_last:
				steps += 1
				t_last = car._t_last
		var avg := 0.0
		for sp in speeds:
			avg += sp
		avg /= maxf(1.0, float(speeds.size()))
		var jump := 0.0
		var stops := 0
		var hitches := 0
		for k in range(1, speeds.size()):
			if hitch[k] != 0 or hitch[k - 1] != 0:
				hitches += 1
				continue
			jump = maxf(jump, absf(speeds[k] - speeds[k - 1]))
			if speeds[k] < 0.05 and avg > 1.0 and speeds[k - 1] > 0.5:
				stops += 1
		var first := PackedStringArray()
		for k in mini(24, speeds.size()):
			first.append("%.1f" % speeds[k])
		print("[tsmooth] %s %s: %d pictures in 3 s (%.0f fps), %d brain steps seen, picture speed average %.2f m/s, biggest change between two pictures %.2f m/s, %d stand-stills while driving (%d pictures next to a hitch over 40 ms left out) | first pictures (m/s): %s" % [
			"host" if Net.is_host() else "client", car.name, speeds.size(), float(speeds.size()) / 3.0, steps, avg, jump, stops, hitches, " ".join(first)])
	if not Net.is_host():
		print("[tsmooth] client catch-up so far: average %.2f m, worst %.1f m (%d host messages)" % [
			TrafficHub.err_sum / maxf(1.0, float(TrafficHub.err_n)), TrafficHub.err_max, TrafficHub.err_n])
	TrafficCar.level_override = -1.0


## Wait `secs`, keeping the clock at 08:15 (full morning rush).
static func _hold(tree: SceneTree, secs: float) -> void:
	var t := 0.0
	while t < secs:
		Game.minutes = 8.25 * 60.0
		await tree.create_timer(0.5).timeout
		t += 0.5


## The bridge the evening traffic crosses: the river bridge on Riverside Road.
static func _bridge() -> Vector2:
	if RiversExt.ON:
		for c in RiversExt.crossings():
			return (c as Dictionary)["pos"]
	return Vector2(75, 162)


static func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, MapBuilder.height(at.x, at.z), at.z)


## Let the clock run to `hour`, drive the traffic forward a few minutes (nothing drawn) so the rush has
## built up, then take the pictures and print what the junctions look like.
static func _rush(main: Node, p: Node3D, cam: Camera3D, hour: float, name: String, at: Vector3, views: Array) -> void:
	Game.minutes = hour * 60.0
	var c := _ground(at)
	p.global_position = c + Vector3(-60, 1.0, -60)  # out of the way (cars stop for people)
	await main.get_tree().create_timer(2.0).timeout
	TrafficCar._manage(true)
	var tree := main.get_tree()
	TrafficCar.fast = true
	var lt := TrafficLights.now()
	for chunk in 9:  # 3 minutes of traffic (the lights keep changing)
		for k in 600:
			Game.minutes = hour * 60.0
			lt += 1.0 / 30.0
			TrafficLights.t_override = lt
			TrafficCar.step_all(1.0 / 30.0)
		await tree.process_frame
	TrafficLights.t_override = NAN
	TrafficCar.fast = false
	TrafficCar._manage(false)
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if tc.active:
			tc._show(0.0, true)
	await tree.create_timer(2.5).timeout
	_report(name, Vector2(c.x, c.z))
	var shut := 0
	var city_lanes := 0
	for l in TrafficGraph.lanes:
		var q := TrafficGraph.pos(l, (TrafficGraph.segs[l] as TrafficGraph.Seg).length * 0.5)
		if CityExt.ON and CityPlan.ZONE.has_point(Vector2(q.x, q.z)):
			city_lanes += 1
			shut += 1 if TrafficGraph.is_closed(l) else 0
	print("[traffic] downtown lanes %d, closed %d" % [city_lanes, shut])
	for vi in views.size():
		var v: Array = views[vi]
		cam.global_position = c + (v[0] as Vector3)
		cam.look_at(c + (v[1] as Vector3), Vector3.UP)
		for k in 3:
			await tree.create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			main._save_shot("%s_%d%d" % [name, vi, k])
	_report(name, Vector2(c.x, c.z))


static func _report(name: String, at: Vector2) -> void:
	var near := 0
	var standing := 0
	var max_wait := 0.0
	var braking := 0
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if not tc.active:
			continue
		var q := tc.where()
		if Vector2(q.x, q.z).distance_to(at) < 70.0:
			near += 1
			if tc.v < 0.3:
				standing += 1
			if tc.braking:
				braking += 1
		max_wait = maxf(max_wait, tc.wait)
	print("[traffic] %s: %02d:%02d level %.2f rush %+.2f | %d cars out, %d within 70 m (%d standing, %d brake lights), longest wait %.0f s, rerouted %d, taken off a jam %d" % [
		name, int(TrafficCar.hour()), int(fmod(Game.minutes, 60.0)), TrafficCar.level(), TrafficCar._rush_now,
		TrafficCar.active_count(), near, standing, braking, max_wait, TrafficCar.stat_reroutes, TrafficCar.stat_unjams])


## Which roads are new tonight: downtown, the two home neighbourhoods, the bridge.
static func _area(q: Vector3) -> String:
	var v := Vector2(q.x, q.z)
	if CityExt.ON and CityPlan.ZONE.grow(4.0).has_point(v):
		return "downtown"
	if v.distance_to(_bridge()) < 18.0:
		return "bridge"
	if HomesExt.ON:
		for r in HomesExt.flat_rects():
			if (r as Rect2).grow(2.0).has_point(v):
				return "homes"
	return ""


## Wheel height: every car on the new roads is measured against the road under it (a ray straight
## down), then one close-up per area at wheel height.
static func _wheels(main: Node, p: Node3D, cam: Camera3D) -> void:
	Game.minutes = 12.0 * 60.0
	TrafficCar.level_override = 1.0
	await main.get_tree().create_timer(2.0).timeout
	TrafficCar._manage(true)
	var tree := main.get_tree()
	TrafficCar.fast = true
	for chunk in 4:
		for k in 600:
			TrafficCar.step_all(1.0 / 30.0)
		await tree.process_frame
	TrafficCar.fast = false
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if tc.active:
			tc._show(0.0, true)
	await tree.physics_frame
	await tree.physics_frame
	var space := (main.world as Node3D).get_world_3d().direct_space_state
	var stats: Dictionary = {}
	var pick: Dictionary = {}
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if not tc.active:
			continue
		var area := _area(tc.global_position)
		if area == "":
			continue
		var g := tc.global_position
		var rq := PhysicsRayQueryParameters3D.create(g + Vector3(0, 2.5, 0), g + Vector3(0, -3.0, 0), 1)
		var hit := space.intersect_ray(rq)
		if hit.is_empty():
			continue
		var gap := (g.y + tc._low) - float((hit["position"] as Vector3).y)
		var st: Array = stats.get(area, [0, 0.0, -INF, INF])
		st[0] = int(st[0]) + 1
		st[1] = float(st[1]) + gap
		st[2] = maxf(float(st[2]), gap)
		st[3] = minf(float(st[3]), gap)
		stats[area] = st
		if not pick.has(area) or ((TrafficGraph.segs[tc.seg] as TrafficGraph.Seg).kind == 0 and tc.v > 1.0):
			pick[area] = tc
	for area in stats.keys():
		var st: Array = stats[area]
		print("[traffic] wheels %s: %d cars, tyre bottom vs road surface: average %+.1f cm, lowest %+.1f cm, highest %+.1f cm" % [
			area, int(st[0]), float(st[1]) / float(st[0]) * 100.0, float(st[3]) * 100.0, float(st[2]) * 100.0])
	TrafficHub.paused = true
	for area in pick.keys():
		var tc: TrafficCar = pick[area]
		var g := tc.global_position
		var fw := -tc.global_transform.basis.z
		var side := Vector3(-fw.z, 0, fw.x)
		p.global_position = g + side * 30.0 + Vector3(0, 1.0, 0)
		cam.global_position = g + side * 5.0 + fw * 1.0 + Vector3(0, 0.35, 0)
		cam.look_at(g + Vector3(0, 0.3, 0), Vector3.UP)
		await tree.create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("wheels_%s" % area)
	TrafficHub.paused = false
	TrafficCar.level_override = -1.0


## A player waits at a zebra crossing on Garland Avenue: the cars stop in front of the stripes.
static func _zebra(main: Node, p: Node3D, cam: Camera3D) -> void:
	Game.minutes = 12.0 * 60.0
	TrafficCar.level_override = 1.0
	await main.get_tree().create_timer(2.0).timeout
	TrafficCar._manage(true)
	var tree := main.get_tree()
	if TrafficCar.zebras.is_empty():
		print("[traffic] zebra: no zebra crossings (city is off)")
		return
	# the zebra on the avenue just west of the x=250 cross street
	var best: Rect2 = (TrafficCar.zebras[0] as Array)[0]
	for z in TrafficCar.zebras:
		var r: Rect2 = (z as Array)[0]
		if r.size.y > r.size.x and absf(r.get_center().x - 244.0) < absf(best.get_center().x - 244.0):
			best = r
	var zc := best.get_center()
	var at := _ground(Vector3(zc.x, 0, zc.y))
	p.global_position = Vector3(zc.x, at.y + 1.0, best.position.y - 1.0)  # on the kerb, about to cross
	cam.global_position = at + Vector3(-18, 6.5, -12)
	cam.look_at(at + Vector3(-2, 0, 0), Vector3.UP)
	for k in 10:
		await tree.create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("zebra_%02d" % k)
		var closest := INF
		for x in TrafficCar.cars:
			var tc: TrafficCar = x
			if tc.active:
				var q := tc.where()
				if absf(q.z - zc.y) < 6.5 and absf(q.x - zc.x) < 14.0:
					closest = minf(closest, absf(q.x - zc.x) - TrafficCar.HALF - 1.5)
		print("[traffic] zebra %d: nearest bumper %.1f m from the stripes, %d cars waiting near" % [k, closest, _waiting_near(zc)])
	TrafficCar.level_override = -1.0


static func _waiting_near(zc: Vector2) -> int:
	var n := 0
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if tc.active and tc.v < 0.3:
			var q := tc.where()
			if Vector2(q.x, q.z).distance_to(zc) < 25.0:
				n += 1
	return n


## Traffic lights: a crossing with lights by day / night, before (lights hidden) and after, and the
## queue at a red light seen from behind the last car.
static func _lights(main: Node, p: Node3D, cam: Camera3D, hour: float, name: String) -> void:
	if TrafficLights.junctions.is_empty():
		print("[traffic] lights: no junction has lights")
		return
	print("[traffic] lights:
" + TrafficLights.describe())
	var tree := main.get_tree()
	var jid: int = TrafficLights.junctions[0]
	for k in TrafficLights.junctions:
		var q: Vector2 = (TrafficGraph.nodes[k] as TrafficGraph.Junction).pos
		if CityExt.ON and CityPlan.ZONE.has_point(q) and absf(q.x - 250.0) < 2.0 and absf(q.y - CityPlan.AVE_Z) < 2.0:
			jid = k
	var j: TrafficGraph.Junction = TrafficGraph.nodes[jid]
	var c := _ground(Vector3(j.pos.x, 0, j.pos.y))
	await _rush(main, p, cam, hour, name + "_warm", Vector3(j.pos.x, 0, j.pos.y), [])
	var tl := main.world.find_child("TrafficLights", true, false) as Node3D
	# from the middle of the road, 28 m before the crossing, looking along it
	var arm: int = j.ins[0]
	var asg: TrafficGraph.Seg = TrafficGraph.segs[arm]
	var back := TrafficGraph.pos(arm, maxf(0.0, asg.length - 22.0))
	var ctr := Vector3(back.x, back.y, back.z) - Vector3(-TrafficGraph.dir(arm, asg.length).z, 0, TrafficGraph.dir(arm, asg.length).x) * 2.4
	cam.global_position = ctr + Vector3(0, 4.0, 0)
	cam.look_at(c + Vector3(0, 3.0, 0), Vector3.UP)
	if tl:
		tl.visible = false
		await tree.create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		main._save_shot(name + "_before")
		tl.visible = true
	for k in 4:
		await tree.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("%s_%d" % [name, k])
		print("[traffic] %s %d: J%d main %s, crossing %s" % [name, k, jid, TrafficLights.phase(jid, 0, TrafficLights.now()), TrafficLights.phase(jid, 1, TrafficLights.now())])
	# a crossing in the open (no houses on the corners), seen from the corner: one road red, the other green
	var open_j: int = TrafficLights.junctions[0]
	for k in TrafficLights.junctions:
		if (TrafficGraph.nodes[k] as TrafficGraph.Junction).pos.distance_to(Vector2(-130, 0)) < (TrafficGraph.nodes[open_j] as TrafficGraph.Junction).pos.distance_to(Vector2(-130, 0)):
			open_j = k
	var oj: TrafficGraph.Junction = TrafficGraph.nodes[open_j]
	var da := Vector2.ZERO
	var db := Vector2.ZERO
	for a in oj.ins:
		var sgx: TrafficGraph.Seg = TrafficGraph.segs[a]
		var dd := (sgx.pts[sgx.pts.size() - 1] - sgx.pts[sgx.pts.size() - 2]).normalized()
		if int(TrafficLights.axis_of.get(a, 0)) == 0 and da == Vector2.ZERO:
			da = dd
		elif int(TrafficLights.axis_of.get(a, 0)) == 1 and db == Vector2.ZERO:
			db = dd
	var oc := _ground(Vector3(oj.pos.x, 0, oj.pos.y))
	var eye := oc + Vector3(-da.x - db.x, 0, -da.y - db.y) * 15.0 + Vector3(0, 3.2, 0)
	p.global_position = oc + Vector3(40, 1, 40)
	for k in 6:
		cam.global_position = eye
		cam.look_at(oc + Vector3(0, 3.6, 0), Vector3.UP)
		await tree.create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		var t3 := TrafficLights.now()
		main._save_shot("%s_corner_%d" % [name, k])
		print("[traffic] %s corner %d: J%d main %s, crossing %s" % [name, k, open_j, TrafficLights.phase(open_j, 0, t3), TrafficLights.phase(open_j, 1, t3)])
	# the queue at a red light: behind the last car of the longest queue at a red arm
	var best := -1
	var best_n := 0
	for k in TrafficLights.junctions:
		for a in (TrafficGraph.nodes[k] as TrafficGraph.Junction).ins:
			var sg: TrafficGraph.Seg = TrafficGraph.segs[a]
			if TrafficLights.state(a) == TrafficLights.RED and sg.cars.size() > best_n:
				best_n = sg.cars.size()
				best = a
	if best >= 0:
		var sg2: TrafficGraph.Seg = TrafficGraph.segs[best]
		var last: TrafficCar = sg2.cars[mini(sg2.cars.size() - 1, 3)]
		var d := TrafficGraph.dir(last.seg, last.s)
		var at := last.where()
		cam.global_position = at - d * 9.0 + Vector3(-d.z, 0, d.x) * 3.5 + Vector3(0, 3.0, 0)
		cam.look_at(TrafficGraph.pos(best, sg2.length) + Vector3(0, 2.0, 0), Vector3.UP)
		for k in 2:
			await tree.create_timer(0.7).timeout
			await RenderingServer.frame_post_draw
			main._save_shot("queue_at_red_%d" % k)
		print("[traffic] queue at red: lane %d, %d cars, light %d" % [best, sg2.cars.size(), TrafficLights.state(best)])


## Round 2: town cars reach New Evergreen over the Grand Bridge (morning rush, normal map, nothing opened),
## and a car stops for a player standing on a zebra crossing.
static func _r2(main: Node, p: Node3D, cam: Camera3D) -> void:
	var tree := main.get_tree()
	var gb := Vector2(295, 279)
	if RiversExt.ON:
		for c in RiversExt.crossings():
			if String((c as Dictionary)["name"]) == "Grand Bridge":
				gb = (c as Dictionary)["pos"]
	var shut := 0
	for l in TrafficGraph.lanes:
		var q := TrafficGraph.pos(l, (TrafficGraph.segs[l] as TrafficGraph.Seg).length * 0.5)
		if TrafficGraph.is_closed(l) and (CityPlan.ZONE.grow(4.0).has_point(Vector2(q.x, q.z)) or absf(q.x - 295.0) < 6.0):
			shut += 1
	print("[traffic] r2: closed lanes in New Evergreen or on East Avenue / the bridge road: %d" % shut)
	await _rush(main, p, cam, 8.25, "r2_morning", Vector3(gb.x, 0, gb.y), [])
	var in_city := 0
	var on_bridge := 0
	for x in TrafficCar.cars:
		var tc: TrafficCar = x
		if not tc.active:
			continue
		var q := tc.where()
		if CityPlan.ZONE.has_point(Vector2(q.x, q.z)):
			in_city += 1
		if Vector2(q.x, q.z).distance_to(gb) < 22.0:
			on_bridge += 1
	print("[traffic] r2: %d town cars in New Evergreen, %d on the Grand Bridge (08:15, normal map)" % [in_city, on_bridge])
	var c := _ground(Vector3(gb.x, 0, gb.y))
	cam.global_position = c + Vector3(-9.0, 4.5, -30.0)
	cam.look_at(c + Vector3(0, 1.5, 6.0), Vector3.UP)
	for k in 3:
		await tree.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("grand_bridge_%d" % k)
	# downtown: along Garland Avenue toward the crossing at x 250
	var gz := CityPlan.AVE_Z
	cam.global_position = _ground(Vector3(226, 0, gz)) + Vector3(0, 5.0, -1.0)
	cam.look_at(_ground(Vector3(252, 0, gz)) + Vector3(0, 2.0, 0), Vector3.UP)
	for k in 3:
		await tree.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("downtown_%d" % k)
	# a player stands ON the zebra in front of the crossing at the gate street (no light there):
	# the eastbound car stops in front of the stripes
	var zx := CityPlan.GATE_X - CityPlan.GATE_W * 0.5 - 2.4
	var lane_z := gz + 2.4
	var zp := _ground(Vector3(zx, 0, lane_z))
	p.global_position = zp + Vector3(0, 1.0, 0)
	cam.global_position = _ground(Vector3(zp.x - 13.0, 0, gz - 4.0)) + Vector3(0, 3.6, 0)   # over the other lane
	cam.look_at(zp + Vector3(-3.5, 0.6, 0.0), Vector3.UP)
	for k in 12:
		await tree.create_timer(1.0).timeout
		p.global_position = Vector3(zp.x, p.global_position.y, zp.z)
		await RenderingServer.frame_post_draw
		var nearest := INF
		var who := ""
		for x in TrafficCar.cars:
			var tc: TrafficCar = x
			if not tc.active:
				continue
			var q := tc.where()
			if absf(q.z - lane_z) < 1.2 and q.x < zx and zx - q.x < 30.0 and zx - q.x < nearest:
				nearest = zx - q.x
				who = "%s v=%.1f" % [tc.name, tc.v]
		main._save_shot("zebra_%02d" % k)
		print("[traffic] r2 zebra %d: player on the stripes at x %.1f, nearest eastbound car front %.1f m before the stripes (%s)" % [
			k, zx, nearest - TrafficCar.HALF - 1.5, who])
