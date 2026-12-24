extends RefCounted
## A real police chase, driven by a script (no keyboard needed), photographed and logged:
##   `-- --host --port P --new --nosave --shot heistchase[_night][_slow|_fast|_foot][_r<route>]`
## The wanted player drives a real ranch car along the town roads (or runs along them with
## `_foot`) while the Sheriff's cars chase. Every second it logs where each police car is, how
## fast it goes, whether it is stuck, and the busted / lost meters; every few seconds it saves a
## screenshot (wide chase view, police close-up). It ends with "[chase] RESULT ..." and then
## watches the police leave. Also prints the worst frame time while the chase starts (first path
## plans) so a stutter there shows up as a number.

const MAX_TIME := 80.0


static func run(main: Node, p: Node3D, save_shot: Callable) -> void:
	var tree := main.get_tree()
	var heist: Heist = tree.get_first_node_in_group("heist")
	var mode := Settings.cl_shot
	var night := mode.contains("night")
	Game.minutes = (22.5 if night else 12.0) * 60.0
	var foot := mode.contains("foot")
	var ram := mode.contains("ram")   # drive straight into a police car in the way instead of round it
	PoliceCar.debug = mode.contains("dbg")
	Heist.road_log = mode.contains("dbg")
	var cruise := 9.0 if mode.contains("slow") else (30.0 if mode.contains("fast") else 17.0)
	if foot:
		cruise = 5.5
	var route := 0
	var ri := mode.find("_r")
	if ri >= 0:
		route = clampi(int(mode.substr(ri + 2, 2)), 0, TrafficCar.routes.size() - 1)
	var total: float = TrafficCar.routes[route].total
	var me := Net.my_id()
	var result := {"title": ""}
	Events.big_message.connect(func(title: String, _sub: String) -> void:
		if title == "BUSTED!" or title == "LOST THEM!":
			result.title = title)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 900
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	# --- get into a car
	var car: Vehicle = null
	if not foot:
		for n in tree.get_nodes_in_group("vehicles"):
			if car == null or String(n.vtype) == "bramble":
				car = n
		if car == null:
			print("[chase] RESULT no car to drive")
			tree.quit()
			return
		p.global_position = car.global_position + Vector3(3, 0.5, 0)
		await tree.create_timer(0.3).timeout
		Game.request("enter_vehicle", [String(car.name)])
		var w := 0.0
		while p.get("seat_vehicle") == null and w < 3.0:
			await tree.physics_frame
			w += 1.0 / 60.0
		if p.get("seat_vehicle") == null:
			print("[chase] RESULT could not get into the car")
			tree.quit()
			return
	var s := total * 0.1
	var start := TrafficCar.pos_on(route, s)
	var dir0 := (TrafficCar.pos_on(route, s + 3.0) - start).normalized()
	if car:
		car.global_transform = Transform3D(Basis.looking_at(Vector3(dir0.x, 0, dir0.z), Vector3.UP), start + Vector3(0, 0.9, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.sleeping = false
	else:
		p.global_position = start + Vector3(0, 0.4, 0)
	await tree.create_timer(1.0).timeout
	print("[chase] mode=%s route=%d (%.0f m) car=%s cruise=%.0f night=%s" % [mode, route, total, String(car.vtype) if car else "on foot", cruise, str(night)])
	Game.add_wanted(me, 2, "a police chase test")
	heist.fast_dispatch(me)
	var t := 0.0
	var last_log := -1
	var last_shot := -1
	var shot_n := 0
	var worst_start := 0.0
	var worst_all := 0.0
	var frames := 0
	var sum_dt := 0.0
	var prev_us := Time.get_ticks_usec()
	var dodge_t := 0.0
	var max_stuck := 0.0
	var max_rev := 0
	var max_resp := 0
	var min_d := INF
	var stall_t := 0.0
	var ended_at := -1.0
	var tipped := false
	var stuck_shots := 0
	var space := p.get_world_3d().direct_space_state
	# --- watches my car every physics step (also while this test waits for a screenshot):
	# the first time something throws it, say what was touching it
	var watch := {"done": false, "touch": "", "n": 0}
	if car:
		car.contact_monitor = true
		car.max_contacts_reported = maxi(car.max_contacts_reported, 8)
		tree.physics_frame.connect(func() -> void:
			if watch.done or not is_instance_valid(car):
				return
			watch.n += 1
			var names := ""
			for b in car.get_colliding_bodies():
				names += " " + str((b as Node).get_path()).replace("/root/Main/World/", "")
			if names != "":
				watch.touch = "step %d:%s" % [watch.n, names]
			if car.linear_velocity.y > 3.0 or car.angular_velocity.length() > 3.5:
				watch.done = true
				print("[chase] MY CAR WAS THROWN at step %d: pos %s vel %s spin %s | last touching (%s) | player state=%s seat=%s at %s | wanted=%s" % [watch.n, str(car.global_position.snapped(Vector3.ONE * 0.1)), str(car.linear_velocity.snapped(Vector3.ONE * 0.1)), str(car.angular_velocity.snapped(Vector3.ONE * 0.1)), watch.touch, str(p.get("state")), str(p.get("seat_vehicle") != null), str(p.global_position.snapped(Vector3.ONE * 0.1)), str(Game.wanted_stars(me) > 0)])
				for c in heist.police.values():
					var pc := c as PoliceCar
					print("[chase]   police %d at %s speed %.1f leaving=%s hold=%.1f leave_t=%.1f rev=%.1f" % [pc.id, str(pc.global_position.snapped(Vector3.ONE * 0.1)), pc.speed, str(pc.leaving), pc.hold_t, pc.leave_t, pc._reverse_t]))
	while t < MAX_TIME:
		await tree.physics_frame
		var now := Time.get_ticks_usec()
		var dt_real := float(now - prev_us) / 1000.0
		prev_us = now
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		frames += 1
		sum_dt += dt_real
		worst_all = maxf(worst_all, dt_real)
		if t < 6.0:
			worst_start = maxf(worst_start, dt_real)
		var mypos: Vector3 = car.global_position if car else p.global_position
		# --- my car must stay on its wheels: say who was next to it the moment it tips or lifts
		if car and not tipped and (car.global_transform.basis.y.y < 0.75 or mypos.y - MapBuilder.height(mypos.x, mypos.z) > 1.7):
			tipped = true
			var who := ""
			var seen_ids := {}
			for grp: String in ["police", "npc_cars", "traffic"]:
				for n in tree.get_nodes_in_group(grp):
					var n3 := n as Node3D
					if n3 == null or seen_ids.has(n3.get_instance_id()):
						continue
					seen_ids[n3.get_instance_id()] = true
					var dd := n3.global_position.distance_to(mypos)
					if dd < 10.0:
						who += " %s(%s) %.1f m at %s;" % [n3.name, grp, dd, str(n3.global_position.snapped(Vector3.ONE * 0.1))]
			print("[chase] MY CAR TIPPED at t=%.2f pos %s up=%.2f vel %s wanted=%s throttle=%s | near:%s" % [t, str(mypos.snapped(Vector3.ONE * 0.1)), car.global_transform.basis.y.y, str(car.linear_velocity.snapped(Vector3.ONE * 0.1)), str(Game.wanted_stars(me) > 0), str(car.test_input.get("t", 0.0)), who])
		# --- where am I on the route (never jumps backwards)
		for k in 8:
			if TrafficCar.pos_on(route, s + 1.0).distance_to(mypos) < TrafficCar.pos_on(route, s).distance_to(mypos):
				s += 1.0
		var chasing := Game.wanted_stars(me) > 0
		if car:
			var v := car.linear_velocity.length()
			var look := clampf(5.0 + v * 0.55, 7.0, 22.0)
			var aim := TrafficCar.pos_on(route, s + look)
			var far := TrafficCar.pos_on(route, s + look + 14.0)
			dodge_t -= dt
			var fwd := -car.global_transform.basis.z
			if dodge_t <= 0.0:
				var q := PhysicsRayQueryParameters3D.create(mypos + Vector3(0, 0.8, 0), mypos + Vector3(0, 0.8, 0) + fwd * 14.0, 4, [car.get_rid()])
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and (ram == false or not (hit.collider as Node).is_in_group("police")):
					dodge_t = 2.5
			if dodge_t > 0.0:   # pull out to pass a slow car
				var side := (far - aim).normalized().cross(Vector3.UP)
				aim -= side * 3.2
			var loc := car.global_transform.affine_inverse() * aim
			var ang := atan2(-loc.x, -loc.z)
			var bend := absf((aim - mypos).signed_angle_to(far - aim, Vector3.UP))
			var want := cruise * clampf(1.0 - bend * 0.8, 0.4, 1.0) if chasing else 0.0
			car.test_input = {"t": 1.0 if v < want else 0.0, "b": 1.0 if v > want + 3.0 else 0.0, "s": clampf(ang * 2.2, -1.0, 1.0), "hb": false}
			if v < 1.0 and chasing:
				stall_t += dt
			else:
				stall_t = 0.0
		elif chasing:
			var np := TrafficCar.pos_on(route, s + cruise * dt)
			var side2 := (TrafficCar.pos_on(route, s + 2.0) - np).normalized().cross(Vector3.UP)
			s += cruise * dt
			np += side2 * 4.0
			if p is CharacterBody3D:
				(p as CharacterBody3D).velocity = (np - p.global_position) / dt * Vector3(1, 0, 1)
			p.global_position = Vector3(np.x, MapBuilder.height(np.x, np.z) + 0.1, np.z)
		# --- camera: ahead of the player looking back at the chase, or a police close-up
		var near: PoliceCar = null
		var nd := INF
		for c in heist.police.values():
			var pc := c as PoliceCar
			var d := pc.global_position.distance_to(mypos)
			if d < nd:
				nd = d
				near = pc
			if not pc.leaving:
				max_stuck = maxf(max_stuck, pc.stuck_total)
				max_rev = maxi(max_rev, pc.reversals)
				max_resp = maxi(max_resp, pc.respawns)
		if chasing and near:
			min_d = minf(min_d, nd)
		# --- a police car that has not got anywhere for 2 s: photograph it from above (twice a run at most)
		if stuck_shots < 2 and DisplayServer.get_name() != "headless":
			for c in heist.police.values():
				var sc := c as PoliceCar
				if sc.stuck_total >= 2.0 and stuck_shots < 2:
					stuck_shots += 1
					var keep := cam.global_transform
					cam.global_position = sc.global_position + Vector3(0.1, 34.0, 0.1)
					cam.look_at(sc.global_position, Vector3(0, 0, -1))
					await tree.process_frame
					await tree.process_frame
					save_shot.call("stuck%d_from_above" % stuck_shots)
					var sf2 := Vector3(-sin(sc.yaw), 0.0, -cos(sc.yaw))
					cam.global_position = sc.global_position - sf2 * 9.0 + Vector3(0, 4.5, 0)
					cam.look_at(sc.global_position + sf2 * 6.0 + Vector3(0, 0.5, 0), Vector3.UP)
					await tree.process_frame
					await tree.process_frame
					save_shot.call("stuck%d_from_behind" % stuck_shots)
					var np2 := sc._path[sc._path_i] if sc._path_i < sc._path.size() else Vector3.INF
					print("[chase] police %d stuck %.1f s at %s yaw %.2f, next path point %s, leaving=%s (photos stuck%d_*)" % [sc.id, sc.stuck_total, str(sc.global_position.snapped(Vector3.ONE * 0.1)), sc.yaw, str(np2.snapped(Vector3.ONE * 0.1)), str(sc.leaving), stuck_shots])
					cam.global_transform = keep
					prev_us = Time.get_ticks_usec()
					break
		var hd: Vector3 = (-car.global_transform.basis.z) if car else (TrafficCar.pos_on(route, s + 2.0) - TrafficCar.pos_on(route, s)).normalized()
		hd.y = 0.0
		hd = hd.normalized() if hd.length() > 0.01 else Vector3.FORWARD
		var close_up := near != null and nd < 45.0 and (int(t / 3.0) % 3 == 2)
		if close_up:
			var pf := Vector3(-sin(near.yaw), 0.0, -cos(near.yaw))
			cam.global_position = near.global_position + pf * 6.5 + pf.cross(Vector3.UP) * 3.6 + Vector3(0, 2.0, 0)
			cam.look_at(near.global_position + Vector3(0, 0.8, 0), Vector3.UP)
		else:
			var want_pos := mypos + hd * 10.0 + hd.cross(Vector3.UP) * 3.5 + Vector3(0, 5.0, 0)
			cam.global_position = cam.global_position.lerp(want_pos, 0.12) if cam.global_position.distance_to(want_pos) < 40.0 else want_pos
			var look_at := mypos + Vector3(0, 1.0, 0)
			if near and nd < 50.0:
				look_at = look_at.lerp(near.global_position + Vector3(0, 1.0, 0), 0.35)
			cam.look_at(look_at, Vector3.UP)
		# --- log + screenshots
		if int(t) != last_log:
			last_log = int(t)
			var ch: Dictionary = heist._chase.get(me, {})
			var line := "[chase] t=%d me v=%.0f %s up=%.2f |" % [int(t), (car.linear_velocity.length() if car else cruise), str(Vector3i(mypos)), (car.global_transform.basis.y.y if car else 1.0)]
			for c in heist.police.values():
				var pc := c as PoliceCar
				# how far the car's origin floats above (or sinks into) whatever is under it
				var gq := PhysicsRayQueryParameters3D.create(pc.global_position + Vector3(0, 3.0, 0), pc.global_position - Vector3(0, 6.0, 0), 1)
				var gh := space.intersect_ray(gq)
				var above: float = pc.global_position.y - float(gh.position.y) if not gh.is_empty() else 99.0
				line += " car%d d=%.0f v=%.0f %s %s up=%.2f stuck=%.1f rev=%d resp=%d%s |" % [pc.id, pc.global_position.distance_to(mypos), pc.speed, "direct" if pc._direct else "path%d/%d" % [pc._path_i, pc._path.size()], str(Vector3i(pc.global_position)), above, pc.stuck_total, pc.reversals, pc.respawns, " LEAVING" if pc.leaving else ""]
			line += " stars=%d bust=%.2f lost=%.1f seen=%s" % [Game.wanted_stars(me), float(ch.get("bust", 0.0)), float(ch.get("lost", 0.0)), str(ch.get("seen", false))]
			print(line)
		if int(t / 3.0) != last_shot and DisplayServer.get_name() != "headless":
			last_shot = int(t / 3.0)
			if near and nd < 60.0 and shot_n < 16:
				shot_n += 1
				await tree.process_frame
				await tree.process_frame
				save_shot.call("%02d_%s" % [int(t), "police" if close_up else "chase"])
				prev_us = Time.get_ticks_usec()
		if not chasing and ended_at < 0.0:
			ended_at = t
			print("[chase] RESULT %s after %.0f s: closest police %.0f m, worst stuck %.1f s, reversals %d, respawns %d" % [result.title if result.title != "" else "ended", t, min_d, max_stuck, max_rev, max_resp])
			print("[chase] player at %s, car at %s, car tipped over: %s" % [str(Vector3i(p.global_position)), str(Vector3i(mypos)), "YES" if tipped else "no"])
			if DisplayServer.get_name() != "headless":
				await tree.create_timer(1.2).timeout
				save_shot.call("end")
				if near and is_instance_valid(near):
					# flat side view: do the wheels sit on the road?
					var sf := Vector3(-sin(near.yaw), 0.0, -cos(near.yaw))
					cam.global_position = near.global_position + sf.cross(Vector3.UP) * 7.5 + Vector3(0, 1.0, 0)
					cam.look_at(near.global_position + Vector3(0, 0.8, 0), Vector3.UP)
					await tree.process_frame
					await tree.process_frame
					save_shot.call("end_side")
				prev_us = Time.get_ticks_usec()
		if ended_at >= 0.0 and (heist.police.is_empty() or t - ended_at > 30.0):
			print("[chase] police gone %.0f s after the chase ended (left: %d)" % [t - ended_at, heist.police.size()])
			break
		if stall_t > 12.0:
			print("[chase] my car is stuck (test driver problem) at %s" % str(Vector3i(mypos)))
			stall_t = 0.0
	if ended_at < 0.0:
		print("[chase] RESULT still wanted after %.0f s: closest police %.0f m, worst stuck %.1f s, reversals %d, respawns %d" % [t, min_d, max_stuck, max_rev, max_resp])
	print("[chase] frames: worst %.1f ms while the chase started, worst %.1f ms overall, average %.1f ms; grid probes %d" % [worst_start, worst_all, sum_dt / maxf(1.0, float(frames)), PoliceCar.PoliceNav.probes])
	tree.quit()
