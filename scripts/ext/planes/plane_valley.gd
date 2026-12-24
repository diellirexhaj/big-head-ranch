class_name PlaneValley
extends RefCounted
## The new map's played-through flight, on two PCs (host flies, friend rides along):
##   host:   --newmap --host ... --shot ext_planes_nwhost     pictures of the airfield shell while the friend comes,
##           then a Skylark off runway 27, once round the valley (raceway, farms, the ranch, Whitetail, the lake,
##           Old Town, downtown, the Works) and down again on runway 09; numbers in [valley] lines.
##   friend: --newmap --join ... --shot ext_planes_nwfriend  boards as passenger, pictures from the rear seat.
## Pictures: shots/full/planes_nw_*.png.

const TYPE := "skylark"
## [x, z, metres above the field, throttle]
const ROUTE := [[1300.0, 600.0, 50.0, 1.0], [800.0, 420.0, 100.0, 0.8], [300.0, 100.0, 110.0, 0.72], [-300.0, 0.0, 110.0, 0.72],
	[-100.0, -400.0, 120.0, 0.72], [280.0, -700.0, 110.0, 0.72], [830.0, -330.0, 110.0, 0.72], [1380.0, -250.0, 110.0, 0.72],
	[1450.0, 150.0, 90.0, 0.68], [1000.0, 380.0, 70.0, 0.62], [640.0, 560.0, 50.0, 0.55], [760.0, 630.0, 36.0, 0.45]]
const SHOT_AT := {1: "3_climb_out", 2: "4_over_raceway", 3: "5_over_the_ranch", 5: "6_over_the_lake", 7: "7_over_downtown", 10: "8_turning_final"}


static func _say(t: String) -> void:
	print("[valley] ", t)


## Walks up beside the plane and gets in like a player: the host checks the distance with the position it has
## heard of, so wait for that to arrive, and ask again if the first ask was too early.
static func board(tree: SceneTree, p: Player, pl: Aircraft, side: float) -> bool:
	for i in 6:
		PlaneDuo._beside(p, pl, side)
		await tree.create_timer(1.2).timeout
		Game.request("enter_vehicle", [String(pl.name)])
		if await PlaneDuo._wait_until(tree, func() -> bool: return p.seat_vehicle == pl, 2.5):
			return true
	_say("FAIL: could not get into the plane")
	return false


static func _start() -> Transform3D:
	var rw := Northwind.runway()
	var b: Vector3 = rw[1]
	return Transform3D(Basis(Vector3.UP, PI * 0.5), b + Vector3(-22.0, 0.45, 0))   # the east end of runway 27 (the rim forest is gone from it)


static func _find_plane(tree: SceneTree) -> Aircraft:
	var at := _start().origin
	for n in tree.get_nodes_in_group("planes"):
		if n is Aircraft and (n as Aircraft).vtype == TYPE and (n as Node3D).global_position.distance_to(at) < 40.0:
			return n as Aircraft
	return null


static func run(mode: String, main: Node, p: Player) -> void:
	var tree := main.get_tree()
	Game.minutes = 11.0 * 60.0
	if not Northwind.on():
		_say("FAIL: no Northwind on this map (start with --newmap)")
		return
	if mode in ["planes_nwhost2", "planes_nwfriend2", "planes_nwhost4"]:
		await _leg_lesson(main, p, mode != "planes_nwfriend2", mode == "planes_nwhost2")
		return
	if mode == "planes_nwhost3":
		await _leg_late_host(main, p)
		return
	if mode == "planes_nwlate":
		await _leg_late(main, p)
		return
	var host := mode != "planes_nwfriend"
	var solo := mode == "planes_nwsolo"
	if host and not solo:
		await _shell_pictures(main)
	if not solo and not await PlaneDuo._wait_until(tree, func() -> bool: return tree.get_nodes_in_group("players").size() >= 2, 420.0):
		_say("FAIL: the other player never came")
		return
	await tree.create_timer(2.0).timeout
	var s := _start()
	var pl: Aircraft
	if host:
		pl = await PlaneTour.spawn(main, TYPE, s.origin, PI * 0.5)
	else:
		await PlaneDuo._wait_until(tree, func() -> bool: return _find_plane(tree) != null, 90.0)
		pl = _find_plane(tree)
	if pl == null:
		_say("FAIL: no plane at the runway on this PC")
		return
	var other := PlaneDuo._other(tree, p)
	if host:
		await board(tree, p, pl, -2.2)
	else:
		await PlaneDuo._wait_until(tree, func() -> bool: return Game.driver_of(String(pl.name)) != 0, 40.0)
		await tree.create_timer(0.5).timeout
		await board(tree, p, pl, 2.2)
	var ok := await PlaneDuo._wait_until(tree, func() -> bool: return p.seat_vehicle == pl and (solo or (other != null and other.seat_vehicle == pl)), 60.0)
	_say("%s: both on board=%s, my seat %d, plane owner here=%s" % [mode, str(ok), p.seat_index, str(pl.is_multiplayer_authority())])
	if host:
		await tree.create_timer(2.0).timeout
		PlaneTour._chase(p, pl)
		await PlaneDuo._save(main, "planes_nw_2_on_the_runway")
		await fly(main, p, pl)
	else:
		await _ride(main, p, pl)
	await PlaneDuo._wait_until(tree, func() -> bool: return pl.can_leave() and pl.net_velocity().length() < 0.5, 90.0)
	await tree.create_timer(1.5).timeout
	_say("%s: plane stands at (%.0f, %.1f, %.0f) on strip '%s', I still sit in it=%s" % [mode, pl.global_position.x, pl.global_position.y, pl.global_position.z,
		Northwind.strip_at(pl.global_position), str(p.seat_vehicle == pl)])
	_say("HOST DONE" if host else "FRIEND DONE")
	await tree.create_timer(4.0).timeout


## The airfield shell from outside cameras (host, while the friend's copy starts).
static func _shell_pictures(main: Node) -> void:
	var tree := main.get_tree()
	var cam := PlaneTour._cam(main)
	await tree.create_timer(2.0).timeout
	var y := Northwind.field_y()
	var t := MapPlan.anchor("terminal")
	var h3 := Northwind.hangar_xf(3)
	var shots := [
		["planes_nw_1a_airfield_overview", Vector3(1180.0, y + 150.0, 400.0), Vector3(1660.0, y, 610.0), 55.0],
		["planes_nw_1b_office_street", t * Vector3(-6.0, 4.0, 34.0), t * Vector3(0, 4.0, 0), 50.0],
		["planes_nw_1c_office_inside", t * Vector3(9.0, 2.2, -3.0), t * Vector3(-15.0, 1.6, 2.0), 62.0],
		["planes_nw_1d_office_apron_side", t * Vector3(10.0, 3.5, -40.0), t * Vector3(0, 4.0, 0), 50.0],
		["planes_nw_1e_hangars", Vector3(1425.0, y + 9.0, 552.0), Vector3(1422.0, 2.0, 494.0), 55.0],
		["planes_nw_1f_hangar3_swallow", h3 * Vector3(7.0, 3.2, -7.0), h3 * Vector3(0, 1.4, 10.0), 58.0],
		["planes_nw_1g_apron_fleet", Vector3(1625.0, y + 7.0, 610.0), Vector3(1610.0, y + 1.0, 566.0), 55.0],
		["planes_nw_1h_runway_from_09", Vector3(1220.0, y + 9.0, 630.0), Vector3(1700.0, y, 630.0), 45.0],
		["planes_nw_1i_far_meadow_strip", Vector3(-290.0, 30.0, 105.0), Vector3(-450.0, 1.0, 153.0), 55.0],
		["planes_nw_1j_lake_strip", Vector3(282.0, 45.0, -640.0), Vector3(282.0, 0.0, -775.0), 60.0],
	]
	for sh: Array in shots:
		cam.global_position = sh[1]
		cam.look_at(sh[2], Vector3.UP)
		cam.fov = float(sh[3])
		cam.current = true
		await tree.create_timer(1.2).timeout
		await PlaneDuo._save(main, String(sh[0]))
	cam.current = false
	cam.queue_free()


## The height to fly at: the route's height over the field, but always 45 m over the ground 400 m ahead.
static func _alt_for(pl: Aircraft, h: float) -> float:
	var f := -pl.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var top := -999.0
	for k in 8:
		var q := pl.global_position + f * (float(k) * 60.0)
		top = maxf(top, MapPlan.height(q.x, q.z))
	return maxf(Northwind.field_y() + h, top + 45.0)


## Take-off from runway 27, the valley round, the landing on runway 09. The pilot's PC runs it.
static var _cam_out: Camera3D = null


static func fly(main: Node, p: Player, pl: Aircraft) -> void:
	var tree := main.get_tree()
	var dt := 1.0 / Engine.physics_ticks_per_second
	var y0 := pl.global_position.y
	var x0 := pl.global_position.x
	var log := {"max_bank": 0.0, "max_h": 0.0, "max_v": 0.0}
	pl.test_input = {"thr": 1.0}
	var t := 0.0
	while t < 40.0 and pl.agl < 8.0:
		await tree.physics_frame
		t += dt
		if pl.hint.begins_with("Hold SPACE") or pl.air_speed > float(pl.fp.vs) * 1.15:
			pl.test_input = {"thr": 1.0, "pitch": 1.0}
	_say("take-off from runway 27: off the ground after %.0f m and %.1f s at %.0f km/h" % [x0 - pl.global_position.x, t, pl.air_speed * 3.6])
	if pl.agl < 3.0:
		_say("FAIL: it never left the ground (fuel %.2f, stuck %s, sleeping %s, lever %.2f, driver %d)" % [pl.fuel, str(pl.stuck), str(pl.sleeping), pl.lever, Game.driver_of(String(pl.name))])
		return
	var t_climb := t
	var h_climb := pl.global_position.y
	var i := 0
	var t_route := t
	while i < ROUTE.size() and t < 600.0 and not pl.stuck:
		var wp: Array = ROUTE[i]
		var at := Vector2(float(wp[0]), float(wp[1]))
		var k := PlaneDuo.keys_to(pl, at, _alt_for(pl, float(wp[2])), float(wp[3]))
		pl.test_input = k
		await tree.physics_frame
		t += dt
		log.max_bank = maxf(float(log.max_bank), absf(rad_to_deg(pl.bank)))
		log.max_h = maxf(float(log.max_h), pl.agl)
		log.max_v = maxf(float(log.max_v), pl.air_speed)
		if i == 1 and t_climb > 0.0 and pl.global_position.y - h_climb > 40.0:
			_say("climb: %.1f m/s on average from lift-off to 40 m up" % ((pl.global_position.y - h_climb) / (t - t_climb)))
			t_climb = -1.0
		if Vector2(pl.global_position.x, pl.global_position.z).distance_to(at) < 70.0:
			_say("waypoint %d (%.0f, %.0f) at %.0f s: %.0f m above the ground, %.0f km/h, bank %.0f deg" % [i, at.x, at.y, t - t_route, pl.agl, pl.air_speed * 3.6, rad_to_deg(pl.bank)])
			if SHOT_AT.has(i):
				await PlaneDuo._save(main, "planes_nw_" + String(SHOT_AT[i]))
				if i == 2:
					# F1 in the air: the full key card, and F1 again folds it back into the strip
					var ctl := (main.world as Node3D).get_node_or_null("PlaneCtl") as PlaneCtl
					if ctl and ctl.hud:
						ctl.hud.toggle_full()
						await PlaneDuo._save(main, "planes_nw_4b_f1_full_card")
						ctl.hud.toggle_full()
				if i == 3 or i == 7:
					# and once from outside, above and behind: the plane with the land under it
					if _cam_out == null:
						_cam_out = PlaneTour._cam(main)
					PlaneTour._eye(_cam_out, pl, 18.0, 30.0, 22.0, 55.0, -20.0)
					await PlaneDuo._save(main, "planes_nw_" + String(SHOT_AT[i]) + "_outside")
					p.camera.current = true
			i += 1
	# final: line up with runway 09, follow a 4-degree path to a point 120 m past the threshold, round out by itself
	var rw := Northwind.runway()
	var thr: Vector3 = rw[0]
	var aim := Vector2(thr.x + 200.0, thr.z)   # 14 m over the threshold: the ground before it is not levelled
	var before := pl.landings
	var t_final := t
	var shot_final := false
	while pl.landings == before and not pl.stuck and t < 720.0:
		var to_aim := aim.x - pl.global_position.x
		var path_h := Northwind.field_y() + maxf(to_aim, 0.0) * 0.07
		# steer for a point 400 m ahead on the centre line: that closes any side offset gently
		var k2 := PlaneDuo.keys_to(pl, Vector2(maxf(pl.global_position.x, aim.x - 900.0) + 400.0, aim.y), 0.0, 0.35 if pl.agl > 15.0 else 0.0)
		k2["roll"] = clampf(float(k2.roll), -0.45, 0.45)
		var vs_want := -(pl.global_position.y - path_h) * 0.25 - pl.air_speed * 0.07
		k2["pitch"] = clampf((vs_want - pl.climb) * 0.3, -0.6, 0.3) if pl.agl > 6.0 else 0.0
		pl.test_input = k2
		if not shot_final and pl.agl < 25.0:
			shot_final = true
			await PlaneDuo._save(main, "planes_nw_9_short_final")
		await tree.physics_frame
		t += dt
	var touch := pl.global_position
	await tree.create_timer(0.15).timeout
	await PlaneDuo._save(main, "planes_nw_10_touchdown")
	pl.test_input = {"thr": 0.0, "b": 1.0}
	var t2 := 0.0
	while pl.linear_velocity.length() > 0.4 and t2 < 30.0 and not pl.stuck:
		await tree.physics_frame
		t2 += dt
	var l := pl.last_landing
	_say("landing on runway 09 after a %.0f s final: %s - sink %.1f m/s, %.0f km/h, nose %.1f deg, bank %.1f deg; touched down %.0f m past the threshold, %.0f m off the centre line; rolled %.0f m in %.1f s" % [
		t - t_final, PlaneRules.grade_name(int(l.get("grade", 2))).to_upper() if pl.landings > before else "NONE", float(l.get("sink", 0.0)), float(l.get("speed", 0.0)) * 3.6,
		float(l.get("pitch", 0.0)), float(l.get("bank", 0.0)), touch.x - thr.x, touch.z - thr.z, pl.global_position.distance_to(touch), t2])
	_say("whole flight %.0f s: highest %.0f m above the ground, fastest %.0f km/h, steepest bank %.0f deg, tipped=%s, strip '%s'" % [
		t + t2, float(log.max_h), float(log.max_v) * 3.6, float(log.max_bank), str(pl.stuck), Northwind.strip_at(pl.global_position)])
	await PlaneDuo._save(main, "planes_nw_11_stopped")
	if pl.stuck:
		pl._flip_back()
	pl.test_input = {"thr": 0.0}


## The friend in the rear seat: his chase camera and his own eyes, from the take-off to the landing.
static func _ride(main: Node, p: Player, pl: Aircraft) -> void:
	var tree := main.get_tree()
	p.camera.current = true
	await PlaneDuo._wait_until(tree, func() -> bool: return pl.is_flying(), 90.0)
	await tree.create_timer(2.0).timeout
	await PlaneDuo._save(main, "planes_nw_friend_1_takeoff")
	p.first_person = true
	p.rig.set_first_person(true)
	await tree.create_timer(2.0).timeout
	await PlaneDuo._save(main, "planes_nw_friend_2_rear_seat")
	await PlaneDuo._wait_until(tree, func() -> bool: return pl.global_position.x < -150.0, 300.0)
	await PlaneDuo._save(main, "planes_nw_friend_3_ranch_from_the_seat")
	p.first_person = false
	p.rig.set_first_person(false)
	await PlaneDuo._wait_until(tree, func() -> bool: return pl.global_position.z < -600.0, 200.0)
	await tree.create_timer(1.0).timeout
	await PlaneDuo._save(main, "planes_nw_friend_4_lake_chase")
	var prev := pl.global_position
	var jumps := 0
	var worst := 0.0
	var n := 0
	while pl.is_flying() and n < 60 * 400:
		await tree.process_frame
		n += 1
		var step := pl.global_position.distance_to(prev)
		var want := pl.net_velocity().length() * tree.root.get_process_delta_time()
		if step > want * 2.5 + 0.6:
			jumps += 1
			worst = maxf(worst, step - want)
		prev = pl.global_position
	await tree.create_timer(0.2).timeout
	await PlaneDuo._save(main, "planes_nw_friend_5_touchdown")
	_say("friend rode along: %d pictures drawn in the air after the lake, jumps of the plane on his screen: %d (worst %.2f m)" % [n, jumps, worst])
	pl.netcar_summary()


## Leg 2: the friend flies Juno's lesson (five rings, then a landing on runway 09); the host watches from the apron.
static func _leg_lesson(main: Node, p: Player, host: bool, tour: bool = false) -> void:
	var tree := main.get_tree()
	if not await PlaneDuo._wait_until(tree, func() -> bool: return tree.get_nodes_in_group("players").size() >= 2, 420.0):
		_say("FAIL: the other player never came")
		return
	await tree.create_timer(2.0).timeout
	var s := _start()
	var pl: Aircraft
	if host:
		if tour:
			# first the picture tour of every aircraft at Northwind (the friend waits by the office meanwhile)
			_say("host: picture tour of every aircraft first")
			await PlaneTour.run("planes", main, p)
			main.ui.visible = true
		pl = await PlaneTour.spawn(main, TYPE, s.origin, PI * 0.5)
	else:
		p.global_position = MapPlan.anchor("terminal") * Vector3(4.0, 0.4, -12.0)   # waits by the office, clear of the tour
		await PlaneDuo._wait_until(tree, func() -> bool: return _find_plane(tree) != null, 900.0)
		pl = _find_plane(tree)
	if pl == null:
		_say("FAIL: no plane at the runway on this PC")
		return
	var watch_from := Northwind.stand(8).origin + Vector3(0, 1.6, 30.0)
	if host:
		p.global_position = Northwind.stand(8).origin + Vector3(0, 0.5, 0)
		await PlaneDuo._wait_until(tree, func() -> bool: return pl.is_flying(), 150.0)
		_say("host: the friend's plane flies; owner here=%s (must be false)" % str(pl.is_multiplayer_authority()))
		var cam := PlaneTour._cam(main)
		await PlaneDuo._watch(main, cam, pl, watch_from, "planes_nw_host_watches", ["1_climb_out", "2_ring", "3_turning", "4_final", "5_landed"], 14.0, 240.0)
		await tree.create_timer(4.0).timeout
		_say("host: lesson flown in the world state=%s, the course best %s" % [str(PlanesExt.lesson), str(PlanesExt.best)])
		_say("HOST DONE")
		await tree.create_timer(30.0).timeout   # the friend still tries P on the ground
		return
	await board(tree, p, pl, -2.2)
	var ok := await PlaneDuo._wait_until(tree, func() -> bool: return p.seat_vehicle == pl and p.seat_index == 0 and pl.is_multiplayer_authority(), 20.0)
	_say("friend is the pilot=%s, plane owner here=%s" % [str(ok), str(pl.is_multiplayer_authority())])
	await tree.create_timer(2.0).timeout
	PlaneTour._chase(p, pl)
	await fly_lesson(main, p, pl)
	await PlaneDuo._wait_until(tree, func() -> bool: return not is_instance_valid(pl) or (pl.can_leave() and pl.net_velocity().length() < 0.5), 60.0)
	await tree.create_timer(3.0).timeout
	_say("friend: lesson flown in the world state=%s" % str(PlanesExt.lesson))
	# P on the ground: the pilot moves to the next free seat, and P again takes the controls back
	if is_instance_valid(pl):
		for want: int in [1, 0]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			var ev := InputEventKey.new()
			ev.keycode = KEY_P
			ev.physical_keycode = KEY_P
			ev.pressed = true
			Input.parse_input_event(ev)
			await tree.process_frame
			var up := ev.duplicate() as InputEventKey
			up.pressed = false
			Input.parse_input_event(up)
			var moved := await PlaneDuo._wait_until(tree, func() -> bool: return p.seat_index == want, 5.0)
			_say("friend pressed P on the ground: now in seat %d (wanted %d) %s" % [p.seat_index, want, "OK" if moved else "FAIL"])
			await tree.create_timer(1.0).timeout
	_say("FRIEND DONE")
	await tree.create_timer(3.0).timeout


## The lesson by the keys: off runway 27, the five rings in order, then the same final as the valley flight.
static func fly_lesson(main: Node, _p: Player, pl: Aircraft) -> void:
	var tree := main.get_tree()
	var dt := 1.0 / Engine.physics_ticks_per_second
	var course := PlaneCourse.inst
	var rings := Northwind.lesson_rings()
	pl.test_input = {"thr": 1.0}
	var t := 0.0
	while t < 40.0 and pl.agl < 8.0:
		await tree.physics_frame
		t += dt
		if pl.hint.begins_with("Hold SPACE") or pl.air_speed > float(pl.fp.vs) * 1.15:
			pl.test_input = {"thr": 1.0, "pitch": 1.0}
	var i := 0
	var passed := 0
	while i < rings.size() and t < 400.0 and not pl.stuck:
		var r: Vector3 = rings[i]
		pl.test_input = PlaneDuo.keys_to(pl, Vector2(r.x, r.z), r.y - 1.3, 0.75)
		await tree.physics_frame
		t += dt
		var flat := Vector2(pl.global_position.x, pl.global_position.z).distance_to(Vector2(r.x, r.z))
		var course_moved := course != null and (course.next == (i + 1) % rings.size() or course.land_wait > 0.0) and course.next != i
		# past the ring's plane (hit or missed): on to the next one, so a miss never turns into circling round it
		var through := course != null and i < course.facing.size() and (pl.global_position - r).dot(course.facing[i]) > 0.0 and flat < 60.0
		if course_moved or through:   # only once the ring is passed (moving on 8 m short made the plane steer past it)
			if course_moved:
				passed += 1
			_say("lesson ring %d at %.0f s: %.1f m from its middle, counted by the course=%s" % [i + 1, t, (pl.global_position + Vector3(0, 1.3, 0)).distance_to(r), str(course_moved)])
			if i == 1:
				await PlaneDuo._save(main, "planes_nw_friend_flies_ring2")
			i += 1
	_say("lesson: %d of %d rings counted, now landing (course says land_wait %.0f s)" % [passed, rings.size(), course.land_wait if course else -1.0])
	await _final(main, pl, t)


## Final approach to runway 09 and the roll-out, for the lesson.
static func _final(main: Node, pl: Aircraft, t0: float) -> void:
	var tree := main.get_tree()
	var dt := 1.0 / Engine.physics_ticks_per_second
	var rw := Northwind.runway()
	var thr: Vector3 = rw[0]
	var aim := Vector2(thr.x + 200.0, thr.z)   # 14 m over the threshold: the ground before it is not levelled
	var before := pl.landings
	var t := t0
	while pl.landings == before and not pl.stuck and t < t0 + 200.0:
		var to_aim := aim.x - pl.global_position.x
		var path_h := Northwind.field_y() + maxf(to_aim, 0.0) * 0.07
		var k2 := PlaneDuo.keys_to(pl, Vector2(maxf(pl.global_position.x, aim.x - 900.0) + 400.0, aim.y), 0.0, 0.35 if pl.agl > 15.0 else 0.0)
		k2["roll"] = clampf(float(k2.roll), -0.45, 0.45)
		var vs_want := -(pl.global_position.y - path_h) * 0.25 - pl.air_speed * 0.07
		k2["pitch"] = clampf((vs_want - pl.climb) * 0.3, -0.6, 0.3) if pl.agl > 6.0 else 0.0
		pl.test_input = k2
		await tree.physics_frame
		t += dt
	var touch := pl.global_position
	pl.test_input = {"thr": 0.0, "b": 1.0}
	var t2 := 0.0
	while pl.linear_velocity.length() > 0.4 and t2 < 30.0 and not pl.stuck:
		await tree.physics_frame
		t2 += dt
	var l := pl.last_landing
	_say("landing on runway 09: %s - sink %.1f m/s, %.0f km/h, touched down %.0f m past the threshold, %.0f m off the centre line, rolled %.0f m; strip '%s'" % [
		PlaneRules.grade_name(int(l.get("grade", 2))).to_upper() if pl.landings > before else "NONE", float(l.get("sink", 0.0)), float(l.get("speed", 0.0)) * 3.6,
		touch.x - thr.x, touch.z - thr.z, pl.global_position.distance_to(touch), Northwind.strip_at(pl.global_position)])
	if pl.stuck:
		pl._flip_back()
	pl.test_input = {"thr": 0.0}


## Leg 3, host: flies the valley alone; a late joiner comes while the plane is in the air.
static func _leg_late_host(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	await tree.create_timer(2.0).timeout
	var s := _start()
	var pl := await PlaneTour.spawn(main, TYPE, s.origin, PI * 0.5)
	await board(tree, p, pl, -2.2)
	await tree.create_timer(2.0).timeout   # the plane wakes up under its pilot first
	_say("LATE LEG START (start the late joiner now)")
	await fly(main, p, pl)
	_say("HOST DONE")
	await tree.create_timer(3.0).timeout
	# and the new map's audit of this same world (what floats or sinks at Northwind): [mapaudit] lines
	var au := load("res://tools/map_audit.gd") as GDScript
	if au != null:
		await au.call("run", main, p)


## Leg 3, the late joiner: what he sees of a plane already in the air.
static func _leg_late(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	await tree.create_timer(5.0).timeout
	var pl: Aircraft = null
	for n in tree.get_nodes_in_group("planes"):
		if n is Aircraft and Game.driver_of(String(n.name)) != 0:
			pl = n as Aircraft
	if pl == null:
		_say("LATE FAIL: no flown plane here")
		return
	var ground := MapPlan.height(pl.global_position.x, pl.global_position.z)
	_say("LATE joiner sees the plane: flying=%s, %.0f m above the ground, %.0f km/h, at (%.0f, %.0f), pilot peer %d" % [str(pl.is_flying()), pl.global_position.y - ground,
		pl.net_velocity().length() * 3.6, pl.global_position.x, pl.global_position.z, Game.driver_of(String(pl.name))])
	p.global_position = Vector3(pl.global_position.x, MapPlan.height(pl.global_position.x, pl.global_position.z) + 1.0, pl.global_position.z)
	var cam := PlaneTour._cam(main)
	var from := pl.global_position + Vector3(60.0, 25.0, 60.0)
	await PlaneDuo._watch(main, cam, pl, from, "planes_nw_late_joiner", ["1_in_the_air", "2_in_the_air", "3_end"], 5.0, 16.0)
	_say("LATE DONE flying=%s" % str(pl.is_flying()))
