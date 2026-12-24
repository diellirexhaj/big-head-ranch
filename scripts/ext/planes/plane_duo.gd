class_name PlaneDuo
extends RefCounted
## Two-PC runs of the planes seat (and a late joiner), played through by scripts on both PCs:
##   bash tools/planes_run.sh duo 1   host1 + friend1: leg 1, the host flies a circuit from the frozen lake and
##                                    lands, the friend rides along (pictures from the rear seat); leg 2, the
##                                    friend stands on the shore and watches the host fly
##   bash tools/planes_run.sh duo 2   host2 + friend2: leg 3, the friend flies, the host watches
##   bash tools/planes_run.sh duo 3   host3 + late:    leg 4, the host circles over the town until a late joiner
##                                    has seen the plane in the air, then lands
## Lines start with [duo]; the car code's own [netcar] lines say how evenly the plane moves on the other PC.

const OUT := "res://shots/full/"
const TYPE := "skylark"
const LAKE := PlaneTour.LAKE
## the circuit: [x, z, metres above the ice, throttle]
const CIRCUIT := [[-150.0, 356.0, 40.0, 1.0], [0.0, 322.0, 65.0, 0.7], [135.0, 280.0, 70.0, 0.62], [205.0, 335.0, 70.0, 0.62], [140.0, 392.0, 60.0, 0.62],
	[20.0, 372.0, 45.0, 0.55], [-70.0, 356.0, 32.0, 0.5], [-150.0, 356.0, 22.0, 0.4]]


static func _say(text: String) -> void:
	print("[duo] ", text)


static func _plane(tree: SceneTree) -> Aircraft:
	for n in tree.get_nodes_in_group("planes"):
		if n is Aircraft and (n as Aircraft).vtype == TYPE and String(n.name).begins_with("V"):
			return n as Aircraft
	return null


static func _other(tree: SceneTree, me: Player) -> Player:
	for n in tree.get_nodes_in_group("players"):
		if n is Player and n != me:
			return n as Player
	return null


## The pilot's keys that steer to a point at a height (a tiny autopilot for the scripted flights).
static func keys_to(pl: Aircraft, wp: Vector2, alt: float, thr: float) -> Dictionary:
	var to := Vector3(wp.x - pl.global_position.x, 0.0, wp.y - pl.global_position.z)
	var err := angle_difference(PlaneCheck.heading(pl), atan2(-to.x, -to.z))   # + = the point lies to the left
	var pitch := clampf((alt - pl.global_position.y) * 0.08 - pl.climb * 0.12, -1.0, 1.0)
	return {"thr": thr, "roll": clampf(-err * 1.6, -1.0, 1.0), "pitch": pitch if absf(pitch) > 0.1 else 0.0}


## Take-off from the lake to the east, the circuit, the landing back on the lake. The plane's owner calls it.
static func fly_circuit(tree: SceneTree, pl: Aircraft, who: String, laps_hold: float = 0.0) -> Dictionary:
	var ice := pl.global_position.y
	var log := {"max_bank": 0.0, "max_h": 0.0, "max_v": 0.0, "t": 0.0}
	pl.test_input = {"thr": 1.0}
	var t := 0.0
	while t < 40.0 and pl.agl < 10.0:
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if pl.hint.begins_with("Hold SPACE") or pl.air_speed > float(pl.fp.vs) * 1.15:
			pl.test_input = {"thr": 1.0, "pitch": 1.0}
	_say("%s: off the ice after %.1f s, %.0f km/h" % [who, t, pl.air_speed * 3.6])
	var i := 0
	var hold := laps_hold
	while i < CIRCUIT.size() and t < 240.0 and not pl.stuck:
		var wp: Array = CIRCUIT[i]
		var at := Vector2(float(wp[0]), float(wp[1]))
		pl.test_input = keys_to(pl, at, ice + float(wp[2]), float(wp[3]))
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		log.max_bank = maxf(float(log.max_bank), absf(rad_to_deg(pl.bank)))
		log.max_h = maxf(float(log.max_h), pl.agl)
		log.max_v = maxf(float(log.max_v), pl.air_speed)
		if Vector2(pl.global_position.x, pl.global_position.z).distance_to(at) < 60.0:
			if i == 3 and hold > 0.0:
				# leg 4: circle over the town until a late joiner has been here for 25 s (or the time is up)
				hold -= 1.0 / Engine.physics_ticks_per_second
				if tree.get_nodes_in_group("players").size() >= 2:
					late_seen += 1.0 / Engine.physics_ticks_per_second
					if late_seen > 25.0:
						hold = 0.0
				pl.test_input = {"thr": 0.65, "roll": -0.8, "pitch": keys_to(pl, at, ice + float(wp[2]), 0.65).pitch}
				continue
			i += 1
	# final: engine off, a steady 3.5 m/s down to 7 m, then hands off (the plane rounds out by itself)
	var before := pl.landings
	while pl.landings == before and not pl.stuck and t < 300.0:
		var k := keys_to(pl, Vector2(-420.0, LAKE.y), 0.0, 0.0)
		k["roll"] = clampf(float(k.roll), -0.35, 0.35)
		k["pitch"] = clampf((-3.5 - pl.climb) * 0.3, -0.6, 0.2) if pl.agl > 7.0 else 0.0
		pl.test_input = k
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	pl.test_input = {"thr": 0.0, "b": 1.0}
	var t2 := 0.0
	while pl.linear_velocity.length() > 0.4 and t2 < 25.0 and not pl.stuck:
		await tree.physics_frame
		t2 += 1.0 / Engine.physics_ticks_per_second
	log.t = t + t2
	log["landing"] = PlaneRules.grade_name(int(pl.last_landing.get("grade", 2))) if pl.landings > before else "none"
	log["stuck"] = pl.stuck
	log["x"] = pl.global_position.x
	_say("%s: circuit done in %.0f s - landing %s (sink %.1f m/s), stopped at x %.0f, tipped=%s, biggest bank %.0f deg, highest %.0f m, fastest %.0f km/h" % [
		who, float(log.t), String(log.landing), float(pl.last_landing.get("sink", 0.0)), pl.global_position.x, str(pl.stuck), float(log.max_bank), float(log.max_h), float(log.max_v) * 3.6])
	if pl.stuck:
		pl._flip_back()
	pl.test_input = {"thr": 0.0}
	return log


static func _save(main: Node, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	main.get_viewport().get_texture().get_image().save_png("%s%s.png" % [OUT, name])
	_say("picture shots/full/%s.png" % name)


static func _beside(p: Player, pl: Aircraft, side: float) -> void:
	p.global_position = pl.global_position + pl.global_transform.basis.x * side + Vector3(0, 0.3, 0)


static func _wait_until(tree: SceneTree, cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > int(secs * 1000.0):
			return false
		await tree.create_timer(0.1).timeout
	return true


## Watches the plane from where the player stands with an outside camera and takes `names.size()` pictures:
## the first when it flies, then one every `gap` seconds; the last when it is down again.
static func _watch(main: Node, cam: Camera3D, pl: Aircraft, from: Vector3, tag: String, names: Array, gap: float, secs: float) -> void:
	var tree := main.get_tree()
	cam.current = true
	var t0 := Time.get_ticks_msec()
	var next := 0
	var last_shot := -99.0
	var was_flying := false
	var down_t := 0.0
	var jumps := 0
	var prev := pl.global_position
	var worst := 0.0
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		await tree.process_frame
		var at := pl.global_position + Vector3(0, 1.2, 0)
		cam.global_position = from
		cam.look_at(at, Vector3.UP)
		cam.fov = clampf(rad_to_deg(2.0 * atan(9.0 / maxf(from.distance_to(at), 10.0))), 8.0, 55.0)
		var step := pl.global_position.distance_to(prev)
		var want := pl.net_velocity().length() * tree.root.get_process_delta_time()
		if step > want * 2.5 + 0.6:
			jumps += 1
			worst = maxf(worst, step - want)
		prev = pl.global_position
		var now := (Time.get_ticks_msec() - t0) / 1000.0
		var fly := pl.is_flying()
		if next < names.size() - 1 and fly and now - last_shot > gap and pl.height_now() > 4.0:
			last_shot = now
			await _save(main, "%s_%s" % [tag, names[next]])
			next += 1
		if fly:
			was_flying = true
			down_t = 0.0
		elif was_flying:
			down_t += tree.root.get_process_delta_time()
			if down_t > 1.0:   # really down (not a hop on the take-off run)
				await _save(main, "%s_%s" % [tag, names[names.size() - 1]])
				break
	_say("%s watched: %d pictures, jumps of the plane on this screen: %d (worst %.2f m)" % [tag, next + 1, jumps, worst])
	pl.netcar_summary()


static func run(mode: String, main: Node, p: Player) -> void:
	var tree := main.get_tree()
	Game.minutes = 11.5 * 60.0
	if mode == "planes_late":
		await _late(main, p)
		return
	var host := mode.begins_with("planes_host")
	var part := 2 if mode.ends_with("2") else 1
	var legs := 2 if mode.ends_with("4") else 1   # host4 / friend4 = leg 1 and leg 2 in one (long) run
	if mode == "planes_host3":
		await _solo_for_late(main, p)
		return
	if not await _wait_until(tree, func() -> bool: return tree.get_nodes_in_group("players").size() >= 2, 480.0):
		_say("FAIL: the other player never came")
		return
	await tree.create_timer(2.0).timeout
	var world := main.world as Node3D
	var ice := PlaneTour._ground(world, LAKE.x, LAKE.y)
	var start := Vector3(LAKE.x - 64.0, ice + 0.45, LAKE.y)
	var shore := Vector3(LAKE.x - 20.0, 0.0, LAKE.y - 24.0)
	shore.y = PlaneTour._ground(world, shore.x, shore.z) + 1.0
	var cam := PlaneTour._cam(main)
	var pl: Aircraft
	var other := _other(tree, p)
	if host:
		pl = await PlaneTour.spawn(main, TYPE, start, -PI * 0.5)
	else:
		await _wait_until(tree, func() -> bool: return _plane(tree) != null, 60.0)
		pl = _plane(tree)
	if pl == null:
		_say("FAIL: no plane on this PC")
		return
	var ok := false
	if part == 1:
		# ---- leg 1: the host flies, the friend rides along
		if host:
			_beside(p, pl, -2.2)
			await tree.create_timer(1.0).timeout
			Game.request("enter_vehicle", [String(pl.name)])
		else:
			_beside(p, pl, 2.2)
			await _wait_until(tree, func() -> bool: return Game.driver_of(String(pl.name)) != 0, 30.0)
			await tree.create_timer(0.5).timeout
			_beside(p, pl, 2.2)
			Game.request("enter_vehicle", [String(pl.name)])
		ok = await _wait_until(tree, func() -> bool: return p.seat_vehicle == pl and other.seat_vehicle == pl, 30.0)
		_say("%s leg 1: both on board=%s, I sit on seat %d, pilot is peer %d, plane owner here=%s" % [mode, str(ok), p.seat_index, Game.driver_of(String(pl.name)), str(pl.is_multiplayer_authority())])
		if host:
			await tree.create_timer(2.0).timeout
			await fly_circuit(tree, pl, "host leg 1 (friend on board)")
		else:
			await _ride_pictures(main, p, pl)
		await _wait_until(tree, func() -> bool: return pl.can_leave() and pl.net_velocity().length() < 0.5, 60.0)
		if legs == 1:
			await tree.create_timer(1.0).timeout
			_say("%s after leg 1: plane stands at (%.1f, %.1f, %.1f), resting=%s, I still sit in it=%s" % [mode, pl.global_position.x, pl.global_position.y, pl.global_position.z, str(pl.is_idle()), str(p.seat_vehicle == pl)])
			_say("HOST DONE" if host else "FRIEND DONE")
			await tree.create_timer(3.0).timeout
			return
		# ---- leg 2: the friend gets out and watches from the shore, the host flies again
		if not host:
			await tree.create_timer(0.5).timeout
			Game.request("exit_vehicle", [String(pl.name)])
			await _wait_until(tree, func() -> bool: return p.seat_vehicle == null, 10.0)
			p.global_position = shore
			_say("friend stands on the shore, out of the plane: %s" % str(p.seat_vehicle == null))
			await _wait_until(tree, func() -> bool: return pl.is_flying(), 60.0)
			await _watch(main, cam, pl, shore + Vector3(0, 0.2, 0), "planes_net_friend_watches", ["1_climb_out", "2_far", "3_turning", "4_final", "5_landed"], 16.0, 150.0)
			_say("FRIEND DONE")
			await tree.create_timer(60.0).timeout
		else:
			await _wait_until(tree, func() -> bool: return other.seat_vehicle == null, 30.0)
			await tree.create_timer(3.0).timeout
			await PlaneCheck.put(tree, pl, start, -PI * 0.5, pl.ground_pitch(), 0.0)
			await tree.create_timer(2.0).timeout
			await fly_circuit(tree, pl, "host leg 2 (friend watches)")
			await tree.create_timer(2.0).timeout
			Game.request("exit_vehicle", [String(pl.name)])
			await _wait_until(tree, func() -> bool: return p.seat_vehicle == null, 10.0)
			await tree.create_timer(5.0).timeout
			_say("host is out; plane owner here=%s resting=%s" % [str(pl.is_multiplayer_authority()), str(pl.resting)])
			_say("HOST DONE")
			await tree.create_timer(4.0).timeout
		return
	# ---- part 2, leg 3: the friend flies, the host watches from the shore
	if not host:
		_beside(p, pl, 2.2)
		await tree.create_timer(1.0).timeout
		Game.request("enter_vehicle", [String(pl.name)])
		ok = await _wait_until(tree, func() -> bool: return p.seat_vehicle == pl and p.seat_index == 0 and pl.is_multiplayer_authority(), 15.0)
		_say("friend leg 3: friend is the pilot=%s, plane owner here=%s" % [str(ok), str(pl.is_multiplayer_authority())])
		await tree.create_timer(2.0).timeout
		await fly_circuit(tree, pl, "friend leg 3 (host watches)")
		await tree.create_timer(1.0).timeout
		Game.request("exit_vehicle", [String(pl.name)])
		await _wait_until(tree, func() -> bool: return p.seat_vehicle == null, 10.0)
		p.global_position = shore
		_say("FRIEND DONE")
		await tree.create_timer(200.0).timeout
	else:
		p.global_position = shore + Vector3(4, 0, 0)
		await _wait_until(tree, func() -> bool: return pl.is_flying(), 90.0)
		_say("host leg 3: the friend's plane flies; owner here=%s (must be false)" % str(pl.is_multiplayer_authority()))
		await _watch(main, cam, pl, shore + Vector3(4, 0.2, 0), "planes_net_host_watches", ["1_climb_out", "2_far", "3_turning", "4_final", "5_landed"], 16.0, 150.0)
		_say("HOST DONE")
		await tree.create_timer(4.0).timeout


## Part 3 (leg 4): the host flies alone and circles over the town until a late joiner has been in the game for
## 25 seconds, then flies home and lands.
static func _solo_for_late(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var world := main.world as Node3D
	var ice := PlaneTour._ground(world, LAKE.x, LAKE.y)
	var start := Vector3(LAKE.x - 64.0, ice + 0.45, LAKE.y)
	var pl := await PlaneTour.spawn(main, TYPE, start, -PI * 0.5)
	_beside(p, pl, -2.2)
	await tree.create_timer(1.0).timeout
	Game.request("enter_vehicle", [String(pl.name)])
	await _wait_until(tree, func() -> bool: return p.seat_vehicle == pl, 10.0)
	_say("LEG4 START (start the late joiner now)")
	await tree.create_timer(1.0).timeout
	late_seen = 0.0
	await fly_circuit(tree, pl, "host leg 4 (late joiner)", 250.0)
	_say("HOST DONE")
	await tree.create_timer(3.0).timeout


static var late_seen := 0.0


## The friend in the rear seat: pictures from his chase camera and from his own eyes while the host flies.
static func _ride_pictures(main: Node, p: Player, pl: Aircraft) -> void:
	var tree := main.get_tree()
	p.camera.current = true
	var tag := "planes_net_friend_rides"
	await _wait_until(tree, func() -> bool: return pl.is_flying(), 60.0)
	await tree.create_timer(1.5).timeout
	await _save(main, tag + "_1_takeoff_chase")
	p.first_person = true
	p.rig.set_first_person(true)
	await tree.create_timer(2.5).timeout
	await _save(main, tag + "_2_rear_seat")
	await _wait_until(tree, func() -> bool: return absf(atan2(-pl.global_transform.basis.x.y, pl.global_transform.basis.y.y)) > 0.6, 60.0)
	await tree.create_timer(0.8).timeout
	await _save(main, tag + "_3_rear_seat_banking")
	p.first_person = false
	p.rig.set_first_person(false)
	await tree.create_timer(1.2).timeout
	await _save(main, tag + "_4_banking_chase")
	# how evenly the plane and the camera move for the rider (he is carried by a copy of the plane)
	var prev := pl.global_position
	var jumps := 0
	var worst := 0.0
	var n := 0
	while pl.is_flying() and n < 60 * 240:
		await tree.process_frame
		n += 1
		var step := pl.global_position.distance_to(prev)
		var want := pl.net_velocity().length() * tree.root.get_process_delta_time()
		if step > want * 2.5 + 0.6:
			jumps += 1
			worst = maxf(worst, step - want)
		prev = pl.global_position
	await tree.create_timer(0.12).timeout
	await _save(main, tag + "_5_touchdown_chase")
	_say("friend rode along: %d pictures drawn in the air, jumps of the plane on his screen: %d (worst %.2f m)" % [n, jumps, worst])
	pl.netcar_summary()


static func _late(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	await tree.create_timer(5.0).timeout
	var pl := _plane(tree)
	if pl == null:
		_say("LATE FAIL: no plane here")
		return
	var cam := PlaneTour._cam(main)
	var world := main.world as Node3D
	var ground := PlaneTour._ground(world, pl.global_position.x, pl.global_position.z)
	_say("LATE joiner sees the plane: flying=%s, %.0f m above the ground, %.0f km/h, at (%.0f, %.0f), pilot peer %d, resting=%s" % [str(pl.is_flying()), pl.global_position.y - ground,
		pl.net_velocity().length() * 3.6, pl.global_position.x, pl.global_position.z, Game.driver_of(String(pl.name)), str(pl.is_idle())])
	p.global_position = Vector3(PlaneTour.TOWN.x, PlaneTour._ground(world, PlaneTour.TOWN.x, PlaneTour.TOWN.y) + 1.0, PlaneTour.TOWN.y)
	await _watch(main, cam, pl, p.global_position + Vector3(0, 12.0, 0), "planes_net_late_joiner", ["1_in_the_air", "2_in_the_air", "3_end"], 5.0, 16.0)
	_say("LATE DONE flying=%s" % str(pl.is_flying()))
