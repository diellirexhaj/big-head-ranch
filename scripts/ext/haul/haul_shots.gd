class_name HaulShots
extends RefCounted
## Haul seat: test modes with pictures (saved to shots/full/haul_*.png).
##   --shot ext_haul          host alone: Grandpa's pickup, rent the market's stock trailer (E), back up and hitch
##                            (E in the driver's seat), ramp down and up (E), two animals in, drive and turn,
##                            back up straight with the guide dots, unhitch (E), hitch again, save / forget / load
##   --shot ext_haul_host     two-PC check, host side: rents, hitches, two animals in, waits for the friend,
##                            drives a loop, stops, gets out, unhitches with E
##   --shot ext_haul_friend   two-PC check, the friend who joins LATE: sees the trailer on the hook, watches it
##                            follow (gap to the ball, smoothness), checks its angle against the driver's once the
##                            car stands, sees the unhitched pose, lowers the ramp with E
## Places come from named spots (Spots / RanchSpots helpers), never from numbers.

static var _fails := 0
static var _tag := "haul"


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	_tag = mode
	if mode == "haul_test":
		var fails := HaulExt.selftest()
		print("[haul] SELFTEST ", "PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails))
		tree.quit()
		return
	var p := player as Player
	if p == null:
		print("[haul] SHOT FAIL: no player")
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_fails = 0
	await _wait(main, 1.5)
	match mode:
		"haul_host":
			await _host(main, p)
			await _barrow(main, p)
			await _dealer(main, p)
		"haul_friend":
			await _friend(main, p)
		"haul_dealer":
			await _dealer(main, p)
		"haul_lot":
			await _lot(main, p)
		"haul_road":
			await _lot(main, p)
			await _road(main, p)
		_:
			var bad := HaulExt.selftest()
			_check(bad.is_empty(), "selftest: %s" % ("all rules hold" if bad.is_empty() else "; ".join(bad)))
			await _tour(main, p)
			await _barrow(main, p)
			await _dealer(main, p)
	print("[haul] DONE fails=", _fails)
	tree.quit()


# ------------------------------------------------------------------ small helpers
static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[haul] PASS ", what)
	else:
		_fails += 1
		print("[haul] FAIL ", what)


static func _wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func _snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _frames(main, 3)
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/haul_%s.png" % n)
	print("[haul] saved haul_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


## A picture with the play screen showing (the prompt line, an open card).
static func _snap_ui(main: Node, n: String) -> void:
	main.ui.visible = true
	await _frames(main, 6)
	await _snap(main, n)
	main.ui.visible = false


static func _cam(main: Node, pos: Vector3, look: Vector3, fov: float = 50.0) -> Camera3D:
	var cam := main.get_node_or_null("HaulShotCam") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "HaulShotCam"
		main.add_child(cam)
		main._attach_fx(cam)
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(look)
	cam.make_current()
	return cam


static func _game_cam(p: Player) -> void:
	if p.camera:
		p.camera.make_current()


static func _key(main: Node, keycode: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(main, 2)


static func _stand(p: Player, at: Vector3, face: Vector3) -> void:
	# a body put somewhere by hand next to a car would shove it away at hundreds of km/h (the physics engine
	# reads the jump as speed): not solid for a few ticks, as the game does when you step out of a car
	var shape := p.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape:
		shape.disabled = true
		_solid_again(p, shape)
	p.global_position = at + Vector3(0, 0.25, 0)
	p.velocity = Vector3.ZERO
	var yaw := atan2(-(face.x - at.x), -(face.z - at.z))
	p._facing = yaw
	p._yaw = yaw
	p.rotation.y = yaw
	p._update_interact_target(false)


## The line the player's own E would act on now (the interactable he really faces).
static func _solid_again(p: Player, shape: CollisionShape3D) -> void:
	for i in 3:
		await p.get_tree().physics_frame
	if is_instance_valid(shape) and p.seat_vehicle == null:
		shape.disabled = false


static func _target_line(p: Player) -> String:
	p._update_interact_target(false)
	return String(p.interact_target.get_prompt(p)) if p.interact_target and is_instance_valid(p.interact_target) else ""


static func _where(p: Player, car: Vehicle, tr: HaulTrailer, what: String) -> void:
	print("[haul] trace: %s - player %s (%s, seat %s), pickup %s (frozen %s, authority %d, resting %s), trailer %s" % [what,
		str(p.global_position.snapped(Vector3(0.1, 0.1, 0.1))), str(p.state), str(p.seat_vehicle.name) if p.seat_vehicle else "-",
		str(car.global_position.snapped(Vector3(0.1, 0.1, 0.1))), str(car.freeze), car.get_multiplayer_authority(), str(car.resting),
		str(tr.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])


## The player back on his feet (a tumble ends by itself after a moment): keys only work then.
static func _steady(main: Node, p: Player) -> void:
	var t := 0.0
	while String(p.state) == "ragdoll" and t < 8.0:
		await _wait(main, 0.25)
		t += 0.25
	if t > 0.0:
		print("[haul] note: the player was tumbling for %.1f s" % t)


## Into the driver's seat with E at the door; if something else nearby took the E, say what and sit in anyway.
static func _enter(main: Node, p: Player, car: Vehicle, trace: bool = false) -> void:
	await _steady(main, p)
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	if trace:
		# every picture for a second: who moves, the player or the pickup?
		print("[haul] trace: placed at %s (pickup at %s)" % [str(p.global_position.snapped(Vector3(0.01, 0.01, 0.01))), str(car.global_position.snapped(Vector3(0.01, 0.01, 0.01)))])
		var tt := 0.0
		var f := 0
		var pp := p.global_position
		var cp := car.global_position
		while tt < 1.0:
			await main.get_tree().process_frame
			tt += main.get_process_delta_time()
			f += 1
			var jp := p.global_position.distance_to(pp)
			var jc := car.global_position.distance_to(cp)
			if f <= 5 or jp > 0.5 or jc > 0.5 or f % 15 == 0:
				print("[haul] trace f%d t=%.3f player %s (%s, seat %s, step %.2f) pickup %s (step %.2f, frozen %s, authority %d, driver %d)" % [f, tt,
					str(p.global_position.snapped(Vector3(0.01, 0.01, 0.01))), str(p.state), str(p.seat_vehicle.name) if p.seat_vehicle else "-", jp,
					str(car.global_position.snapped(Vector3(0.01, 0.01, 0.01))), jc, str(car.freeze), car.get_multiplayer_authority(), Game.driver_of(String(car.name))])
			pp = p.global_position
			cp = car.global_position
	else:
		await _wait(main, 0.3)
	var line := _target_line(p)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	if p.seat_vehicle != car:
		print("[haul] note: E at the pickup's door read '%s' (player state %s, at %.1f m from the car) - sitting in by request" % [line, str(p.state), p.global_position.distance_to(car.global_position)])
		if p.seat_vehicle:
			Game.request("exit_vehicle", [String(p.seat_vehicle.name)])
			await _wait(main, 0.6)
		Game.request("enter_vehicle", [String(car.name)])
		await _wait(main, 1.0)


## Pull off a little, then back up until the ball is near the hook (as a player re-hitches).
static func _back_up_to(main: Node, car: Vehicle, tr: HaulTrailer) -> void:
	_drive(car, 0.45)
	var t0 := 0.0
	var from := car.global_position
	while t0 < 3.0 and car.global_position.distance_to(from) < 2.5:
		await _wait(main, 0.1)
		t0 += 0.1
	_drive(car, 0.0, 1.0)
	await _wait(main, 0.8)
	_drive(car, 0.0, 0.45)
	var t := 0.0
	while t < 6.0:
		await _wait(main, 0.05)
		t += 0.05
		var ball := car.global_transform * HaulDefs.ball(car)
		var cp := tr.coupler_world()
		if Vector2(ball.x - cp.x, ball.z - cp.z).length() < 1.1:
			break
	_drive(car, 0.0, 0.0)
	await _wait(main, 1.0)


static func _world(main: Node) -> Node:
	return main.world as Node


static func _market_trailer() -> String:
	for t: String in HaulExt.lot:
		if String(HaulExt.lot[t]) == HaulExt.MARKET:
			return t
	return ""


static func _trailer(main: Node, tname: String) -> HaulTrailer:
	return _world(main).get_vehicle(tname) as HaulTrailer


## Put the car right in front of the trailer, facing away from it, its ball `gap` metres from the hook.
static func _park_ahead(car: Vehicle, tr: HaulTrailer, gap: float, turn: float = 0.0) -> void:
	var fwd := -tr.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var yaw := atan2(-fwd.x, -fwd.z) + turn
	var b := Basis(Vector3.UP, yaw)
	var ball := HaulDefs.ball(car)
	var cp := tr.coupler_world() + fwd * gap
	var o := cp - b * Vector3(0, 0, ball.z)
	o.y = MapBuilder.height(o.x, o.z) + 0.9
	car.global_transform = Transform3D(b, o)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO


static func _drive(car: Vehicle, t: float, b: float = 0.0, s: float = 0.0) -> void:
	car.test_input = {"t": t, "b": b, "s": s, "hb": false} if (t > 0.0 or b > 0.0 or s != 0.0) else {}


## Drive for `sec` seconds; each frame the hook must sit on the ball. Returns [worst gap, worst angle].
static func _drive_watch(main: Node, car: Vehicle, tr: HaulTrailer, sec: float) -> Array:
	var worst_gap := 0.0
	var worst_phi := 0.0
	var t := 0.0
	while t < sec:
		await main.get_tree().process_frame
		t += main.get_process_delta_time()
		tr._follow()
		var ball := car.global_transform * HaulDefs.ball(car)
		worst_gap = maxf(worst_gap, ball.distance_to(tr.coupler_world()))
		worst_phi = maxf(worst_phi, absf(tr.phi()))
	return [worst_gap, worst_phi]


## The game's chase camera behind the car, a little to one side so the trailer shows.
static func _chase(main: Node, car: Vehicle, side: float = 7.0, back: float = 13.0, up: float = 6.0) -> void:
	var b := car.global_transform.basis
	var pos := car.global_position + b.z * back + b.x * side + Vector3(0, up, 0)
	_cam(main, pos, car.global_position + b.z * 4.0 + Vector3(0, 0.8, 0), 55.0)


## With the farm seat in the game: buy two pigs at the market, lead them on the rope (farm_lead) to the trailer
## and let them walk up the ramp (E at the tailgate = farm_load). [] when the farm seat is not here.
static func _farm_load(main: Node, p: Player, tr: HaulTrailer, car: Vehicle) -> Array:
	if not ResourceLoader.exists("res://scripts/ext/farm/farm_lead.gd"):
		print("[haul] (no farm seat in this build: the two animals are put in by the tour)")
		return []
	var tname := String(tr.name)
	var had := {}
	for a: Dictionary in Game.animals:
		had[int(a.id)] = true
	Game.wallet += 50000
	for i in 2:
		Game.request("buy_animal", ["pig"])
	await _wait(main, 0.6)
	var fresh: Array = []
	for a: Dictionary in Game.animals:
		if not had.has(int(a.id)) and String(a.get("at", "")) == "market":
			fresh.append(a)
	_check(fresh.size() == 2, "farm: two pigs bought wait at the market (%d)" % fresh.size())
	if fresh.size() < 2:
		return []
	var w := _world(main)
	for a: Dictionary in fresh:
		var an: Node3D = w.animal_nodes.get(int(a.id)) if "animal_nodes" in w else null
		var at: Vector3 = an.global_position if an else Vector3(float(a.get("lx", 0.0)), 0, float(a.get("lz", 0.0)))
		_stand(p, at + Vector3(1.2, 0, 0.8), at)
		await _wait(main, 0.4)
		Game.request("farm_lead", [int(a.id)])
		await _wait(main, 0.4)
	var led := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "lead:%d" % Net.my_id():
			led += 1
	_check(led == 2, "farm: both pigs on the lead rope (%d)" % led)
	# walk them over to the trailer, a few steps at a time (they follow on the rope)
	var me := p.global_position
	var away := Vector3(me.x - tr.global_position.x, 0, me.z - tr.global_position.z)
	var gate := tr.global_transform * Vector3(0.6, 0, float(tr._ldef.len) - tr._len + 2.5)
	var steps := int(ceil(Vector2(gate.x - me.x, gate.z - me.z).length() / 3.0))
	for i in steps:
		var q := me.lerp(gate, float(i + 1) / float(steps))
		q.y = MapBuilder.height(q.x, q.z)
		_stand(p, q, gate)
		await _wait(main, 0.45)
	await _wait(main, 1.5)
	var gn: Node3D = null
	var wt := 0.0
	while gn == null and wt < 4.0:
		gn = tr.find_child("FarmTailgate", true, false) as Node3D
		await _wait(main, 0.25)
		wt += 0.25
	gate = gn.global_position + tr.global_transform.basis.z * 0.9 if gn else tr.global_transform * Vector3(0.0, 0, float(tr._ldef.len) - tr._len + 1.0)
	gate.y = MapBuilder.height(gate.x, gate.z)
	_stand(p, gate, tr.global_position)
	await _wait(main, 2.0)
	var line := _target_line(p)
	_check(line.begins_with("E: Load"), "farm: at the trailer's tailgate: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.5)
	var out: Array = []
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "veh:%s" % tname:
			out.append(int(a.id))
	_check(out.size() == 2, "farm: E at the tailgate - the two pigs walked up into the stock trailer")
	print("[haul] farm load: ", away.length())
	return out


static func _put_animals(tname: String, n: int) -> Array:
	var ids: Array = []
	for a: Dictionary in Game.animals:
		if ids.size() >= n:
			break
		if String(a.get("type", "")) in ["pig", "goat", "sheep"]:
			a["at"] = "veh:%s" % tname
			ids.append(int(a.id))
	if ids.size() < n:
		for i in n - ids.size():
			var a := Game._add_animal("pig" if i == 0 else "goat")
			a["at"] = "veh:%s" % tname
			ids.append(int(a.id))
	Game._mark("animals")
	return ids


# ------------------------------------------------------------------ the tour (host alone)
static func _tour(main: Node, p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var w := _world(main)
	var me := Net.my_id()
	var tname := _market_trailer()
	var tr := _trailer(main, tname)
	var car := w.get_vehicle(HaulExt.old) as Vehicle
	_check(tr != null and car != null, "the market's stock trailer (%s) and Grandpa's pickup (%s) are there" % [tname, HaulExt.old])
	if tr == null or car == null:
		return
	_check(HaulExt.slots(HaulExt.old) == HaulDefs.OLD_SLOTS and is_equal_approx(float(car.def.engine), float(Defs.VEHICLES.bramble.engine) * HaulDefs.OLD_ENGINE), "Grandpa's pickup: 6 slots, 80 %% engine (%s)" % str(car.def.engine))
	_check(car.model.get_node_or_null("HaulRust") != null and car.color.is_equal_approx(Color(HaulDefs.OLD_PAINT)), "Grandpa's pickup wears rust and faded paint")
	var comet := _first_of("comet", w)
	if comet:
		_check(is_same(comet.def, Defs.VEHICLES.comet), "a car with no trailer keeps its own numbers untouched")
	_check(not tr.is_processing() and tr.tow == null, "the parked trailer does nothing per picture")
	# 1. Grandpa's pickup and the trailer, from the side
	p.visible = true
	var tp := tr.global_position
	_park_ahead(car, tr, 6.0, 0.25)
	await _wait(main, 0.8)
	_cam(main, tp + tr.global_transform.basis.x * 9.0 + Vector3(0, 3.2, -4.0), tp.lerp(car.global_position, 0.5) + Vector3(0, 0.6, 0), 52.0)
	await _snap(main, "pickup_and_trailer")
	_cam(main, car.global_transform * Vector3(2.2, 1.6, 5.2), car.global_transform * Vector3(0, 0.6, 1.6), 45.0)
	await _snap(main, "pickup_rust_plate")
	# 2. rent it on foot (E)
	var wallet0 := Game.wallet
	_stand(p, tr.global_transform * Vector3(2.4, 0, 0.5), tp)
	await _wait(main, 0.3)
	var line := _target_line(p)
	_check(line.begins_with("E: Rent"), "at the trailer: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 0.5)
	_check(HaulExt.rent.has(tname) and Game.wallet == wallet0 - int(Defs.FULL_TRAILER_RENT), "E rented it for $25 (wallet %s -> %s)" % [Defs.money(wallet0), Defs.money(Game.wallet)])
	# 3. into the pickup (E), back up to the hook, E hitches
	_park_ahead(car, tr, 3.4, 0.18)
	await _wait(main, 0.4)
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	await _wait(main, 0.3)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.seat_vehicle == car and p.seat_index == 0, "E at the pickup: in the driver's seat")
	_drive(car, 0.0, 0.6)
	var t := 0.0
	while t < 4.0:
		await _wait(main, 0.1)
		t += 0.1
		var ball := car.global_transform * HaulDefs.ball(car)
		if Vector2(ball.x - tr.coupler_world().x, ball.z - tr.coupler_world().z).length() < 1.2:
			break
	_drive(car, 0.0, 0.0)
	await _wait(main, 0.8)
	var dp: String = w.vehicle_zone_prompt(p)
	_check(dp.begins_with("E: Hitch"), "backed up to the hook, the driver reads: %s" % dp)
	_chase(main, car, 5.0, 9.0, 4.0)
	await _snap_ui(main, "backed_up")
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(HaulExt.trailer_of(HaulExt.old) == tname and tr.tow == car, "E in the driver's seat hitched the trailer")
	_check(car.def.top_speed < float(Defs.VEHICLES.bramble.top_speed) * 0.86, "top speed 15 % lower with the trailer on")
	var ball2 := car.global_transform * HaulDefs.ball(car)
	_check(ball2.distance_to(tr.coupler_world()) < 0.05, "the hook sits on the ball (%.3f m)" % ball2.distance_to(tr.coupler_world()))
	_cam(main, car.global_transform * Vector3(1.9, 1.1, car.half_length() + 1.3), ball2, 50.0)
	await _snap(main, "hitch_close")
	# 4. out, lower the ramp (E at the back), two animals walk in, ramp up
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.seat_vehicle == null, "E got out")
	_stand(p, tr.global_transform * Vector3(0.9, 0, float(tr._ldef.len) - tr._len + 1.5), tr.global_position)
	await _wait(main, 0.3)
	line = _target_line(p)
	_check(line == "E: Lower the ramp", "at the back: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(HaulExt.ramps.has(tname) and tr.ramp_down, "E lowered the ramp")
	var ids: Array = await _farm_load(main, p, tr, car)
	if ids.is_empty():
		ids = _put_animals(tname, 2)
	await _wait(main, 0.8)
	_cam(main, tr.global_transform * Vector3(3.5, 2.6, 8.5), tr.global_transform * Vector3(0, 0.8, 0.5), 50.0)
	await _snap(main, "ramp_down_animals")
	_check(HaulExt.slots(tname) == 0 and ids.size() == 2, "two animals ride in it (rows %s); it takes no goods while they do" % str(ids))
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(not HaulExt.ramps.has(tname), "E raised the ramp again")
	# 5. drive: straight, a left bend, a right bend - the hook stays on the ball, the angle stays under 60 degrees
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	await _wait(main, 0.3)
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	_drive(car, 0.7, 0.0, 0.0)
	var r1: Array = await _drive_watch(main, car, tr, 2.5)
	_chase(main, car)
	await _snap(main, "drive_straight")
	_drive(car, 0.6, 0.0, 1.0)
	var r2: Array = await _drive_watch(main, car, tr, 2.2)
	_chase(main, car, -9.0, 8.0, 7.0)
	await _snap(main, "drive_turn")
	_drive(car, 0.6, 0.0, -1.0)
	var r3: Array = await _drive_watch(main, car, tr, 2.0)
	var gap := maxf(float(r1[0]), maxf(float(r2[0]), float(r3[0])))
	var worst := maxf(float(r1[1]), maxf(float(r2[1]), float(r3[1])))
	_check(gap < 0.05, "while driving the hook never left the ball (worst %.3f m)" % gap)
	_check(worst <= HaulDefs.TOW_MAX_ANGLE + 0.001 and worst > 0.05, "the trailer swung out in the bends but never past 60 degrees (worst %.1f deg)" % rad_to_deg(worst))
	print("[haul] speed at the end of the bends: %.1f km/h" % (car.linear_velocity.length() * 3.6))
	# 6. stop: the driver's PC tells the host the trailer's angle
	_drive(car, 0.0, 1.0)
	await _wait(main, 1.2)
	_drive(car, 0.0, 0.0)
	await _wait(main, 1.0)
	_check(HaulExt.phis.has(tname) and absf(float(HaulExt.phis[tname]) - tr.phi()) < 0.01, "standing: the host knows the trailer's angle (%.3f vs %.3f)" % [float(HaulExt.phis.get(tname, 9.0)), tr.phi()])
	# 7. back up holding straight: it straightens out, the dots show where the tail goes
	var phi0 := absf(tr.phi())
	_drive(car, 0.0, 0.7)
	await _wait(main, 1.4)
	_chase(main, car, 6.0, 12.0, 7.0)
	await _snap(main, "reverse_guide")
	await _wait(main, 1.2)
	_drive(car, 0.0, 0.0)
	await _wait(main, 0.8)
	_check(absf(tr.phi()) < maxf(phi0 * 0.85, 0.03), "backing up straight straightened it (%.1f -> %.1f deg)" % [rad_to_deg(phi0), rad_to_deg(absf(tr.phi()))])
	# 8. out, unhitch at the hook (E)
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	_stand(p, tr.coupler_world() + tr.global_transform.basis.x * 1.4, tr.coupler_world())
	await _wait(main, 0.3)
	line = _target_line(p)
	_check(line.begins_with("E: Unhitch"), "at the hook: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(HaulExt.trailer_of(HaulExt.old) == "" and tr.tow == null and HaulExt.park.has(tname), "E unhitched it; it stands where it was")
	await _wait(main, 0.5)
	_check(not tr.is_processing(), "unhitched it rests (no process)")
	_cam(main, tr.global_transform * Vector3(-6.0, 3.0, -6.0), tr.global_position + Vector3(0, 0.8, 0), 50.0)
	await _snap(main, "unhitched")
	# 9. hitch again, save, forget, load: still on the hook with its animals
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	await _wait(main, 0.3)
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(HaulExt.trailer_of(HaulExt.old) == tname, "hitched again from the driver's seat")
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	var keep_dir: String = Game.save_dir
	var keep_nosave: bool = Settings.cl_nosave
	Game.save_dir = ProjectSettings.globalize_path("res://").path_join("logs/haul_save_test_%d" % (Time.get_ticks_usec() % 100000))
	Settings.cl_nosave = false
	_check(Game.save_game(), "saved into a private test folder")
	HaulExt.hitch = {}   # forget the hook (the load must bring it back)
	HaulExt.rent = {}
	var loaded: bool = Game.load_game(false)
	await _wait(main, 2.0)
	var tr2 := _trailer(main, tname)
	var car2 := _world(main).get_vehicle(HaulExt.old) as Vehicle
	_check(loaded and HaulExt.trailer_of(HaulExt.old) == tname and tr2 != null and tr2.tow == car2 and HaulExt.rent.has(tname), "after loading: still hitched to Grandpa's pickup, still rented")
	var riding := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "veh:%s" % tname:
			riding += 1
	_check(riding == 2, "after loading: the two animals still ride in it (%d)" % riding)
	if tr2 and car2:
		_chase(main, car2, 6.0, 11.0, 5.0)
		await _snap(main, "after_load")
	for fn: String in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp", "ranch.v1.json"]:
		if FileAccess.file_exists("%s/%s" % [Game.save_dir, fn]):
			DirAccess.remove_absolute("%s/%s" % [Game.save_dir, fn])
	DirAccess.remove_absolute(Game.save_dir)
	Game.save_dir = keep_dir
	Settings.cl_nosave = keep_nosave
	print("[haul] tour me=", me)


static func _first_of(type: String, w: Node) -> Vehicle:
	for v: Dictionary in Game.vehicles:
		if String(v.get("type", "")) == type:
			return w.get_vehicle(String(v.name)) as Vehicle
	return null


# ------------------------------------------------------------------ two PCs
static func _other() -> int:
	for id: int in Net.players:
		if id != Net.my_id():
			return id
	return 0


static func _host(main: Node, p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var w := _world(main)
	var tname := _market_trailer()
	var tr := _trailer(main, tname)
	var car := w.get_vehicle(HaulExt.old) as Vehicle
	if tr == null or car == null:
		_check(false, "host: trailer and pickup there")
		return
	var bad := HaulExt.selftest()
	_check(bad.is_empty(), "selftest: %s" % ("all rules hold" if bad.is_empty() else "; ".join(bad)))
	_check(HaulExt.slots(HaulExt.old) == HaulDefs.OLD_SLOTS and car.model.get_node_or_null("HaulRust") != null, "Grandpa's pickup: rusty, 6 slots, engine %.0f%%" % (100.0 * float(car.def.engine) / float(Defs.VEHICLES.bramble.engine)))
	var comet := _first_of("comet", w)
	if comet:
		_check(is_same(comet.def, Defs.VEHICLES.comet), "a car with no trailer keeps its own numbers untouched")
	# 1. the pickup and the market's trailer
	_park_ahead(car, tr, 4.5, 0.3)
	await _wait(main, 1.0)
	var tp := tr.global_position
	_cam(main, tp + tr.global_transform.basis.x * 9.0 + Vector3(0, 3.2, -3.0), tp.lerp(car.global_position, 0.5) + Vector3(0, 0.6, 0), 52.0)
	await _snap(main, "pickup_and_trailer")
	_cam(main, car.global_transform * Vector3(1.6, 1.3, 4.6), car.global_transform * Vector3(0, 0.6, 1.8), 45.0)
	await _snap(main, "pickup_rust_plate")
	# 2. in (E), back up to the hook, E hitches (the rent goes with it)
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	await _wait(main, 0.3)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.seat_vehicle == car and p.seat_index == 0, "host: E at the pickup - in the driver's seat")
	_drive(car, 0.0, 0.55)
	var t := 0.0
	while t < 6.0:
		await _wait(main, 0.1)
		t += 0.1
		var ball := car.global_transform * HaulDefs.ball(car)
		if Vector2(ball.x - tr.coupler_world().x, ball.z - tr.coupler_world().z).length() < 1.0:
			break
	_drive(car, 0.0, 0.0)
	await _wait(main, 1.0)
	var dp: String = w.vehicle_zone_prompt(p)
	_check(dp.begins_with("E: Hitch"), "host backed up to the hook and reads: %s" % dp)
	_chase(main, car, 5.0, 9.0, 4.0)
	await _snap_ui(main, "backed_up")
	var wallet0 := Game.wallet
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(HaulExt.trailer_of(HaulExt.old) == tname and tr.tow == car and HaulExt.rent.has(tname) and Game.wallet == wallet0 - int(Defs.FULL_TRAILER_RENT), "host: E hitched it and rented it for $25 a day")
	_check(car.def.top_speed < float(Defs.VEHICLES.bramble.top_speed) * 0.86, "top speed 15 % lower with the trailer on")
	var ball2 := car.global_transform * HaulDefs.ball(car)
	_check(ball2.distance_to(tr.coupler_world()) < 0.05, "the hook sits on the ball (%.3f m)" % ball2.distance_to(tr.coupler_world()))
	_cam(main, car.global_transform * Vector3(1.9, 1.1, car.half_length() + 1.3), ball2, 50.0)
	await _snap(main, "hitch_close")
	# 3. out, ramp down (E at the back), two animals in, ramp up
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_stand(p, tr.global_transform * Vector3(0.9, 0, float(tr._ldef.len) - tr._len + 1.5), tr.global_position)
	await _wait(main, 0.3)
	var line := _target_line(p)
	_check(line == "E: Lower the ramp", "host at the back: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(HaulExt.ramps.has(tname) and tr.ramp_down, "host: E lowered the ramp")
	var ids: Array = await _farm_load(main, p, tr, car)
	if ids.is_empty():
		ids = _put_animals(tname, 2)
	await _wait(main, 1.0)
	_cam(main, tr.global_transform * Vector3(3.5, 4.0, float(tr._ldef.len) - tr._len + 6.0), tr.global_transform * Vector3(0, 0.8, 0.5), 50.0)
	await _snap(main, "ramp_down_animals")
	_cam(main, tr.global_transform * Vector3(3.2, 1.5, 0.4), tr.global_transform * Vector3(0, 0.8, 0.0), 55.0)
	await _snap(main, "animals_inside")
	_cam(main, tr.global_transform * Vector3(-3.2, 1.5, 0.4), tr.global_transform * Vector3(0, 0.8, 0.0), 55.0)
	await _snap(main, "animals_inside_other_side")
	_stand(p, tr.global_transform * Vector3(0.9, 0, float(tr._ldef.len) - tr._len + 1.5), tr.global_position)
	await _wait(main, 0.4)
	await _key(main, KEY_E)
	await _wait(main, 1.2)
	_check(not HaulExt.ramps.has(tname), "host: E raised the ramp")
	_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
	await _wait(main, 0.3)
	var in_line := _target_line(p)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.seat_vehicle == car, "host back in the driver's seat (E read: %s)" % in_line)
	if p.seat_vehicle != car:
		Game.request("enter_vehicle", [String(car.name)])
		await _wait(main, 1.0)
	_game_cam(p)
	# drive where there is room: on the open snow beyond the ranch gate (the trailer comes along straight)
	var g := Spots.at("gate")
	var out := Vector3(g.x - Spots.at("well").x, 0, g.z - Spots.at("well").z).normalized()
	var dpos := g + out * 26.0
	var dyaw := atan2(-out.x, -out.z)
	car.global_transform = Transform3D(Basis(Vector3.UP, dyaw), Vector3(dpos.x, MapBuilder.height(dpos.x, dpos.z) + 0.8, dpos.z))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await _wait(main, 2.0)
	print("[haul] HOST READY")
	# wait for the friend (late joiner): his tour walks him over to the pickup when his world is ready
	t = 0.0
	while _other() == 0 and t < 330.0:
		await _wait(main, 0.5)
		t += 0.5
	if _other() == 0:
		_check(false, "host: the friend never came")
		return
	t = 0.0
	while t < 180.0:
		var fp := Game._player_node(_other())
		if fp and fp.global_position.distance_to(car.global_position) < 30.0:
			break
		await _wait(main, 0.5)
		t += 0.5
	print("[haul] HOST sees the friend at the pickup after %.0f s" % t)
	await _wait(main, 4.0)
	# 4. drive: straight, a left bend, a right bend - the hook on the ball, under 60 degrees
	print("[haul] HOST DRIVES")
	_drive(car, 0.7)
	var r1: Array = await _drive_watch(main, car, tr, 3.0)
	_chase(main, car)
	await _snap(main, "drive_straight")
	_game_cam(p)
	_drive(car, 0.6, 0.0, 1.0)
	var r2: Array = await _drive_watch(main, car, tr, 2.5)
	_chase(main, car, -9.0, 8.0, 7.0)
	await _snap(main, "drive_turn")
	_game_cam(p)
	_drive(car, 0.65, 0.0, -0.6)
	var r3: Array = await _drive_watch(main, car, tr, 3.0)
	print("[haul] speed in the last bend: %.1f km/h" % (car.linear_velocity.length() * 3.6))
	var gap := maxf(float(r1[0]), maxf(float(r2[0]), float(r3[0])))
	var worst := maxf(float(r1[1]), maxf(float(r2[1]), float(r3[1])))
	_check(gap < 0.05, "host: while driving the hook never left the ball (worst %.3f m)" % gap)
	_check(worst <= HaulDefs.TOW_MAX_ANGLE + 0.001 and worst > 0.05, "host: the trailer swung out in the bends, never past 60 degrees (worst %.1f deg)" % rad_to_deg(worst))
	_drive(car, 0.0, 1.0)
	await _wait(main, 1.5)
	_drive(car, 0.0, 0.0)
	await _wait(main, 1.2)
	print("[haul] HOST STOPPED phi=%.4f" % tr.phi())
	var wt := 0.0
	while wt < 4.0 and not (HaulExt.phis.has(tname) and absf(float(HaulExt.phis[tname]) - tr.phi()) < 0.01):
		await _wait(main, 0.25)
		wt += 0.25
	_check(HaulExt.phis.has(tname) and absf(float(HaulExt.phis[tname]) - tr.phi()) < 0.01, "host: standing, the trailer's angle is in the state (%.3f vs %.3f)" % [float(HaulExt.phis.get(tname, 9.0)), tr.phi()])
	await _wait(main, 5.0)
	# 5. back up holding straight: it straightens, the dots show where the tail goes
	var phi0 := absf(tr.phi())
	_drive(car, 0.0, 0.7)
	await _wait(main, 1.5)
	_chase(main, car, 6.0, 12.0, 7.0)
	await _snap(main, "reverse_guide")
	_game_cam(p)
	await _wait(main, 1.2)
	_drive(car, 0.0, 0.0)
	await _wait(main, 1.5)
	_check(absf(tr.phi()) < maxf(phi0 * 0.85, 0.03), "host: backing up straight straightened it (%.1f -> %.1f deg)" % [rad_to_deg(phi0), rad_to_deg(absf(tr.phi()))])
	print("[haul] HOST STOPPED AGAIN phi=%.4f" % tr.phi())
	await _wait(main, 5.0)
	# 6. out, unhitch at the hook (E)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_stand(p, tr.coupler_world() + tr.global_transform.basis.x * 1.4, tr.coupler_world())
	await _wait(main, 0.4)
	line = _target_line(p)
	_check(line.begins_with("E: Unhitch"), "host at the hook: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(HaulExt.trailer_of(HaulExt.old) == "" and tr.tow == null, "host: unhitched with E")
	print("[haul] HOST UNHITCHED pose=", str(tr.pose()))
	_where(p, car, tr, "unhitched")
	await _wait(main, 0.6)
	_check(not tr.is_processing() or not is_equal_approx(tr._ramp_deg, tr._ramp_want()), "host: the unhitched trailer rests (no process, unless its ramp is moving)")
	_cam(main, tr.global_transform * Vector3(-6.0, 3.0, -6.5), tr.global_position + Vector3(0, 0.8, 0), 50.0)
	await _snap(main, "unhitched")
	# 7. the friend lowers the ramp with E: the host sees it
	t = 0.0
	while not HaulExt.ramps.has(tname) and t < 40.0:
		await _wait(main, 0.5)
		t += 0.5
	_check(HaulExt.ramps.has(tname), "host: the friend's E lowered the ramp")
	# 8. once the friend has gone: hitch again, save, forget, load - still on the hook, animals still in
	t = 0.0
	var lp := p.global_position
	var lc := car.global_position
	_where(p, car, tr, "waiting for the friend to leave")
	while _other() != 0 and t < 120.0:
		await _wait(main, 0.5)
		t += 0.5
		if p.global_position.distance_to(lp) > 1.0 or car.global_position.distance_to(lc) > 1.0:
			_where(p, car, tr, "moved while waiting (t=%.1f)" % t)
			lp = p.global_position
			lc = car.global_position
	_where(p, car, tr, "the friend has gone")
	await _wait(main, 1.0)
	_where(p, car, tr, "1 s later")
	await _enter(main, p, car, true)
	_check(String(w.vehicle_zone_prompt(p)).find("Hitch") < 0, "host: sitting in right where it was unhitched, E gets out (no hitch offered)")
	await _back_up_to(main, car, tr)
	await _steady(main, p)
	var bb := car.global_transform * HaulDefs.ball(car)
	print("[haul] re-hitch: ball %.2f m from the hook, driver reads '%s'" % [Vector2(bb.x - tr.coupler_world().x, bb.z - tr.coupler_world().z).length(), String(w.vehicle_zone_prompt(p))])
	await _key(main, KEY_E)
	await _wait(main, 1.4)
	_check(HaulExt.trailer_of(HaulExt.old) == tname, "host: pulled off, backed up again, E hitched it again")
	if HaulExt.trailer_of(HaulExt.old) != tname:
		print("[haul] note: hitching by request so that the save check below still runs (player state %s)" % str(p.state))
		Game.request("haul_hitch", [String(car.name), tname])
		await _wait(main, 1.0)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	var keep_dir: String = Game.save_dir
	var keep_nosave: bool = Settings.cl_nosave
	Game.save_dir = ProjectSettings.globalize_path("res://").path_join("logs/haul_save_test_%d" % (Time.get_ticks_usec() % 100000))
	Settings.cl_nosave = false
	_check(Game.save_game(), "host: saved into a private test folder")
	HaulExt.hitch = {}
	HaulExt.rent = {}
	var loaded: bool = Game.load_game(false)
	await _wait(main, 2.5)
	var tr2 := _trailer(main, tname)
	var car2 := _world(main).get_vehicle(HaulExt.old) as Vehicle
	_check(loaded and HaulExt.trailer_of(HaulExt.old) == tname and tr2 != null and tr2.tow == car2 and HaulExt.rent.has(tname), "after loading: still hitched to Grandpa's pickup, still rented")
	var riding := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "veh:%s" % tname:
			riding += 1
	_check(riding == 2, "after loading: the two animals still ride in it (%d)" % riding)
	if tr2 and car2:
		_chase(main, car2, 6.0, 11.0, 5.0)
		await _snap(main, "after_load")
	for fn: String in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp", "ranch.v1.json"]:
		if FileAccess.file_exists("%s/%s" % [Game.save_dir, fn]):
			DirAccess.remove_absolute("%s/%s" % [Game.save_dir, fn])
	DirAccess.remove_absolute(Game.save_dir)
	Game.save_dir = keep_dir
	Settings.cl_nosave = keep_nosave


static func _friend(main: Node, p: Player) -> void:
	var w := _world(main)
	var t := 0.0
	var tname := ""
	while t < 60.0:
		tname = _market_trailer()
		if tname != "" and HaulExt.car_of(tname) != "" and _trailer(main, tname) != null:
			break
		await _wait(main, 0.5)
		t += 0.5
	var tr := _trailer(main, tname)
	var car: Vehicle = w.get_vehicle(HaulExt.car_of(tname)) as Vehicle if tname != "" else null
	_check(tr != null and car != null and tr.tow == car, "friend (joined late): the trailer hangs on %s" % HaulExt.name_of(HaulExt.car_of(tname)))
	if tr == null or car == null:
		return
	var riding := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "veh:%s" % tname:
			riding += 1
	_check(riding == 2, "friend: two animals ride in the trailer (%d)" % riding)
	_check(car.model.get_node_or_null("HaulRust") != null, "friend: Grandpa's pickup is rusty here too")
	p.global_position = car.global_position + Vector3(14, 0.5, 10)
	_cam(main, car.global_position + Vector3(10, 5, 14), car.global_position, 55.0)
	await _snap(main, "friend_sees_hitched")
	# watch it follow while the host drives
	var start := car.global_position
	t = 0.0
	while car.global_position.distance_to(start) < 0.5 and t < 60.0:
		await _wait(main, 0.1)
		t += 0.1
	var gap := 0.0
	var jerk := 0.0
	var cjerk := 0.0
	var prev: Array = []
	var cprev: Array = []
	var shots := 0
	t = 0.0
	while t < 9.0:
		await main.get_tree().process_frame
		var dt := main.get_process_delta_time()
		t += dt
		tr._follow()
		var ball := car.global_transform * HaulDefs.ball(car)
		gap = maxf(gap, ball.distance_to(tr.coupler_world()))
		var tp := tr.global_position
		prev.append(tp)
		if prev.size() > 3:
			prev.pop_front()
		cprev.append(car.global_position)
		if cprev.size() > 3:
			cprev.pop_front()
		if cprev.size() == 3 and dt > 0.0:
			cjerk = maxf(cjerk, ((cprev[2] as Vector3) - 2.0 * (cprev[1] as Vector3) + (cprev[0] as Vector3)).length() / dt)
		if prev.size() == 3 and dt > 0.0:
			# how much the trailer's step changes from one picture to the next, per second
			jerk = maxf(jerk, ((prev[2] as Vector3) - 2.0 * (prev[1] as Vector3) + (prev[0] as Vector3)).length() / dt)
		if (t > 2.0 and shots == 0) or (t > 5.5 and shots == 1):
			shots += 1
			_chase(main, car, 7.0 if shots == 1 else -8.0, 13.0, 9.0)
			await _snap(main, "friend_follow_%d" % shots)
	_check(gap < 0.05, "friend: the hook stayed on the ball on this PC (worst %.3f m)" % gap)
	_check(jerk <= cjerk * 1.5 + 1.0, "friend: the trailer moves as smoothly as the car it hangs on (worst step change trailer %.2f, car %.2f m/s)" % [jerk, cjerk])
	# once the host stood: same angle as on his PC
	t = 0.0
	while t < 12.0 and not (car.is_idle() or car.net_velocity().length() < 0.05):
		await _wait(main, 0.2)
		t += 0.2
	await _wait(main, 2.5)
	var hint := float(HaulExt.phis.get(tname, 99.0))
	_check(absf(tr.phi() - hint) < 0.01, "friend: standing, the trailer's angle matches the driver's (%.4f vs %.4f)" % [tr.phi(), hint])
	# the host unhitches: the trailer stands where the host has it
	t = 0.0
	while HaulExt.car_of(tname) != "" and t < 40.0:
		await _wait(main, 0.3)
		t += 0.3
	await _wait(main, 0.6)
	var pk: Array = HaulExt.park.get(tname, [])
	var off := 99.0 if pk.size() < 6 else tr.global_position.distance_to(Vector3(float(pk[0]), float(pk[1]), float(pk[2])))
	_check(HaulExt.car_of(tname) == "" and tr.tow == null and off < 0.08, "friend: unhitched, it stands where the host has it (%.3f m)" % off)
	# lower the ramp with E from this PC
	_stand(p, tr.global_transform * Vector3(0.9, 0, float(tr._ldef.len) - tr._len + 1.5), tr.global_position)
	await _wait(main, 0.4)
	var line := _target_line(p)
	_check(line == "E: Lower the ramp", "friend at the back: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 1.5)
	_check(HaulExt.ramps.has(tname) and tr.ramp_down, "friend: E lowered the ramp (the host decided)")
	_cam(main, tr.global_transform * Vector3(3.5, 2.6, 8.5), tr.global_transform * Vector3(0, 0.8, 0.5), 50.0)
	await _snap(main, "friend_ramp_down")


# ------------------------------------------------------------------ Sleighway Motors (host alone)
static func _dealer(main: Node, p: Player) -> void:
	Game.minutes = 12.0 * 60.0
	Game.wallet = 5000000
	var w := _world(main)
	if not HaulDealer.lot_on:
		# the test yard has no town: put the lot down beyond the ranch gate (a tour-only stand-in)
		var g := Spots.at("gate")
		var c := Spots.at("well")
		var out := Vector3(g.x - c.x, 0, g.z - c.z).normalized()
		var at := g + out * 48.0
		at.y = MapBuilder.height(at.x, at.z)
		var yaw := atan2(-out.x, -out.z) + PI
		HaulDealer.deep = true
		HaulDealer._spots = {}
		(w as Node3D).add_child(HaulDealer.make(Transform3D(Basis(Vector3.UP, yaw), at)))
		await _wait(main, 0.8)
	var lx := HaulDealer.lot_xf
	print("[haul] lot at ", lx.origin.snapped(Vector3(0.1, 0.1, 0.1)))
	_cam(main, lx * Vector3(-26, 11, 22), lx * Vector3(0, 0, 0), 55.0)
	await _snap(main, "dealer_lot")
	_cam(main, lx * (HaulDealer.spot_of("comet") + Vector3(4.5, 2.2, 6.5)), lx * (HaulDealer.spot_of("comet") + Vector3(1.2, 1.0, 1.0)), 45.0)
	await _snap(main, "dealer_board")
	# E at a car: its card
	var sp := lx * (HaulDealer.spot_of("woolly") + Vector3(1.5, 0, 3.0))
	_stand(p, sp, lx * HaulDealer.spot_of("woolly"))
	await _wait(main, 0.4)
	p._update_interact_target(false)
	var line: String = p.interact_target.get_prompt(p) if p.interact_target else ""
	_check(line.begins_with("E: Look at the Woolly"), "at a car on the lot: %s" % line)
	_game_cam(p)
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	await _snap_ui(main, "dealer_card")
	var gui := main.get_tree().get_first_node_in_group("game_ui")
	if gui and gui.has_method("_close_panel"):
		gui._close_panel()
	# test drive: the car appears, I am in it, the countdown shows
	var before := Game.vehicles.size()
	Game.request("haul_test", ["woolly"])
	await _wait(main, 1.0)
	var test_car := ""
	for vn: String in HaulExt.tests:
		test_car = vn
	_check(test_car != "" and Game.vehicles.size() == before + 1 and p.seat_vehicle != null and String(p.seat_vehicle.name) == test_car, "test drive: a Woolly with a TEST plate, the player in its seat")
	if test_car != "" and ItemsExt.ON:
		ItemsExt._send([ItemsExt._new("wood", 3, Vector3.ZERO, 0.0, "v:%s:0" % test_car, 0)])   # three planks loaded into the test car
	await _wait(main, 0.6)
	_chase(main, p.seat_vehicle as Vehicle, 4.0, 9.0, 4.0)
	await _snap(main, "dealer_test_plate")
	_game_cam(p)
	(p.seat_vehicle as Vehicle).test_input = {"t": 0.6, "b": 0.0, "s": 0.0, "hb": false}
	await _wait(main, 2.5)
	await _snap_ui(main, "dealer_test_countdown")
	var hub := (main.world as Node).get_node_or_null("HaulHub") as HaulHub
	if hub:
		hub.end_my_test()
	else:
		Game.request("haul_test_end", [])
	await _wait(main, 1.8)
	_check(HaulExt.tests.is_empty() and Game.vehicles.size() == before and p.seat_vehicle == null, "test over: the car is gone, the player stands at the lot")
	if ItemsExt.ON:
		var back := HaulDealer.lot_xf * Vector3(3.0, 0.0, 7.5)
		var pid := ItemsExt.nearest(Vector3(back.x, MapBuilder.height(back.x, back.z), back.z), "wood", 4.0)
		_check(pid > 0 and ItemsExt.bed_ids(test_car).is_empty(), "the planks loaded into the test car lie on the lot's ground")
	_check(Vector2(p.global_position.x - lx.origin.x, p.global_position.z - lx.origin.z).length() < 20.0, "the player is back at the lot (%.1f m)" % Vector2(p.global_position.x - lx.origin.x, p.global_position.z - lx.origin.z).length())
	# buy a stock trailer of our own
	var w0 := Game.wallet
	var had := {}
	for v: Dictionary in Game.vehicles:
		had[String(v.name)] = true
	Game.request("haul_buy", ["trailer_stock"])
	await _wait(main, 1.0)
	var bought := ""
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "trailer_stock" and not had.has(String(v.name)):
			bought = String(v.name)
	_check(bought != "" and Game.wallet == w0 - int(Defs.FULL_TRAILERS.trailer_stock.price), "bought a Bramble Stockman for $1,800 (%s)" % bought)
	_cam(main, lx * Vector3(30, 9, -26), lx * Vector3(5, 0, -8), 55.0)
	await _snap(main, "dealer_bought")
	# sell a car back on the We buy pad
	Game.request("haul_buy", ["comet"])
	await _wait(main, 1.0)
	var comet := ""
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "comet":
			comet = String(v.name)
	var car := w.get_vehicle(comet) as Vehicle
	if car:
		var pd := HaulDealer.pad()
		car.global_transform = Transform3D(lx.basis, Vector3(pd.x, MapBuilder.height(pd.x, pd.z) + 0.8, pd.z))
		await _wait(main, 0.6)
		_stand(p, car.global_transform * Vector3(-1.8, 0, -0.4), car.global_position)
		await _key(main, KEY_E)
		await _wait(main, 0.9)
		var dp: String = w.vehicle_zone_prompt(p)
		_check(dp.begins_with("E: Ask Sleighway"), "on the pad the driver reads: %s" % dp)
		await _key(main, KEY_E)
		await _wait(main, 0.6)
		await _snap_ui(main, "dealer_sell_card")
		var w1 := Game.wallet
		var offer := HaulExt.sell_offer(comet)
		if gui and gui.has_method("_close_panel"):
			gui._close_panel()
		Game.request("haul_sell", [comet])
		await _wait(main, 1.0)
		_check(HaulExt._row(comet).is_empty() and Game.wallet == w1 + offer and offer == int(HaulDealer.price_of("comet") * 0.6), "sold the Comet back for 60%% (%s)" % Defs.money(offer))
	# Grandpa's pickup can never be sold
	_check(HaulExt.sell_refusal(HaulExt.old).begins_with("Not Grandpa"), "Grandpa's pickup is never sold")


# ------------------------------------------------------------------ the wheelbarrow by the shed
static func _barrow(main: Node, p: Player) -> void:
	var w := _world(main)
	var bname := ""
	for v: Dictionary in Game.vehicles:
		if String(v.get("type", "")) == HaulDefs.BARROW:
			bname = String(v.name)
	var b: HaulBarrow = w.get_vehicle(bname) as HaulBarrow if bname != "" else null
	_check(b != null and b.global_position.distance_to(Spots.at("shed")) < 20.0 and not HaulExt._near_a_vehicle(b.global_position.x, b.global_position.z, 4.5), "Grandpa's wheelbarrow stands by the shed, clear of the cars")
	if b == null:
		return
	if p.seat_vehicle:
		await _key(main, KEY_E)
		await _wait(main, 0.8)
	_stand(p, b.handles_world() + b.global_transform.basis.z * 0.7, b.global_position)
	await _wait(main, 0.4)
	var line := HaulExt.barrow_prompt(b, p)
	_check(line.begins_with("E: Push"), "at the handles: %s" % line)
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	_check(HaulExt.push.get(bname, 0) == Net.my_id() and b.pusher == p, "E: pushing the wheelbarrow")
	var start := b.global_position
	for i in 30:
		p.global_position += -p.global_transform.basis.z * 0.12
		await main.get_tree().process_frame
	await _wait(main, 0.3)
	_check(b.global_position.distance_to(start) > 2.5, "it went along in front of the player (%.1f m)" % b.global_position.distance_to(start))
	_cam(main, p.global_position + p.global_transform.basis.x * 3.5 + Vector3(0, 1.8, 1.5), b.global_position + Vector3(0, 0.4, 0), 50.0)
	await _snap(main, "barrow_push")
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	_check(not HaulExt.push.has(bname) and b.pusher == null and not b.is_processing(), "E let it go; it rests")
	_check(HaulExt.slots(bname) == 2, "it holds 2 slots")


# ------------------------------------------------------------------ the places on the map (--newmap or today's map)
## `--shot ext_haul_lot`: Sleighway Motors and the market's rental trailer where the map puts them: pictures, and
## nothing of ours stands on a road.
static func _lot(main: Node, p: Player) -> void:
	Game.minutes = 12.0 * 60.0
	await _wait(main, 2.0)
	_check(HaulDealer.lot_on, "Sleighway Motors stands in this world (new map: %s)" % str(MapPlan.on()))
	if HaulDealer.lot_on:
		var lx := HaulDealer.lot_xf
		print("[haul] lot at ", lx.origin.snapped(Vector3(0.1, 0.1, 0.1)), " address ", MapPlan.address_at(lx.origin.x, lx.origin.z) if MapPlan.on() else "(today's map)")
		var on_road: Array = []
		var spots: Array = []
		for t: String in HaulDealer.ROW_BACK + HaulDealer._front_row():
			spots.append([t, lx * HaulDealer.spot_of(t)])
		spots.append(["pad", HaulDealer.pad()])
		var i := 0
		for b: Vector3 in HaulDealer._plan().bays:
			spots.append(["bay%d" % i, lx * b])
			i += 1
		for s: Array in spots:
			var q: Vector3 = s[1]
			if MapPlan.on() and MapPlan.on_road(q.x, q.z, 1.0):
				on_road.append(String(s[0]))
		_check(on_road.is_empty(), "no car, pad or bay of the lot on a road (%s)" % ", ".join(on_road))
		p.global_position = lx * Vector3(0, 1.0, 12.0)
		_cam(main, lx * Vector3(-30, 16, 34), lx * Vector3(0, 0, 0), 55.0)
		await _wait(main, 2.0)
		await _snap(main, "lot_overview")
		_cam(main, lx * Vector3(6, 3.0, 16), lx * Vector3(-8, 0.8, 0), 55.0)
		await _snap(main, "lot_rows")
		if HaulDealer.showroom_at != Vector3.INF:
			var sa := HaulDealer.showroom_at
			_check((main.world as Node).find_child("Showroom", true, false) != null, "the Sleighway showroom stands behind the lot")
			_cam(main, lx * (sa + Vector3(9, 3.5, 24)), lx * (sa + Vector3(-2, 3.0, 4)), 55.0)
			await _snap(main, "showroom")
			_cam(main, lx * (sa + Vector3(-4, 2.0, 12)), lx * (sa + Vector3(-7, 1.0, 0)), 50.0)
			await _snap(main, "showroom_window")
		var pl := lx.affine_inverse() * HaulDealer.pad()
		_cam(main, lx * (pl + Vector3(8, 6, 10)), HaulDealer.pad(), 50.0)
		await _snap(main, "lot_pad")
	var tname := _market_trailer()
	var tr := _trailer(main, tname)
	_check(tr != null, "the market's rental trailer is there (%s)" % tname)
	if tr:
		var o := tr.global_position
		print("[haul] market trailer at ", o.snapped(Vector3(0.1, 0.1, 0.1)))
		if MapPlan.on():
			_check(not MapPlan.on_road(o.x, o.z, 1.0), "the market trailer does not stand on a road")
		p.global_position = o + Vector3(0, 1.0, 14.0)
		_cam(main, tr.global_transform * Vector3(9, 5, 9), o + Vector3(0, 1, 0), 52.0)
		await _wait(main, 2.0)
		await _snap(main, "market_trailer")


# ------------------------------------------------------------------ the new map: ranch -> livestock market -> back
## `--shot ext_haul_road` (with --newmap): Grandpa's pickup with a stock trailer drives the real roads from the
## ranch to the livestock market and back, steered along MapPlan.route. Every picture: the hook on the ball, the
## trailer's angle, its tilt; pictures on the way.
static func _road(main: Node, p: Player) -> void:
	Game.minutes = 12.0 * 60.0
	await _wait(main, 2.0)
	var w := _world(main)
	var car := w.get_vehicle(HaulExt.old) as Vehicle
	if car == null:
		_check(false, "road: Grandpa's pickup is there")
		return
	var home := Spots.at("parking")
	var market := Spots.at("market_ramp")
	var there := MapPlan.route(home, market)
	print("[haul] road: ranch ", home.snapped(Vector3(0.1, 0.1, 0.1)), " -> market ", market.snapped(Vector3(0.1, 0.1, 0.1)), ", %d route points" % there.size())
	_check(there.size() >= 2, "road: the plan has a route from the ranch to the livestock market")
	if there.size() < 2:
		return
	# the pickup on the route's first stretch of real road, a stock trailer of the ranch's own on its hook
	var k := 0
	while k < there.size() - 3 and not MapPlan.on_road(there[k].x, there[k].z, 0.5):
		k += 1
	var road_pts := there.slice(k)
	there = road_pts
	print("[haul] road: starts on the road at point %d, %s" % [k, str(there[0].snapped(Vector3(0.1, 0.1, 0.1)))])
	var a0 := there[0]
	var a1 := there[mini(3, there.size() - 1)]
	var yaw := atan2(-(a1.x - a0.x), -(a1.z - a0.z))
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(a0.x, MapBuilder.height(a0.x, a0.z) + 0.8, a0.z))
	car.linear_velocity = Vector3.ZERO
	await _wait(main, 1.0)
	var behind := car.global_transform * Vector3(0, 0, car.half_length() + 4.5)
	var v := Game._add_vehicle("trailer_stock", "#4f7a4a", Vector3(behind.x, MapBuilder.height(behind.x, behind.z), behind.z), yaw)
	if Net.is_online():
		Game._spawn_vehicle.rpc(v)
	Game.vehicles_changed.emit()
	await _wait(main, 0.5)
	var tname := String(v.name)
	HaulExt.hitch[tname] = String(car.name)
	HaulExt.phis[tname] = 0.0
	HaulExt._changed()
	await _wait(main, 1.0)
	var tr := _trailer(main, tname)
	_check(tr != null and tr.tow == car, "road: a stock trailer on Grandpa's hook")
	if tr == null:
		return
	Game._handle_enter(Net.my_id(), String(car.name))
	await _wait(main, 1.0)
	_game_cam(p)
	await _snap(main, "road_start")
	var r1: Array = await _follow_route(main, car, tr, there, "road_out")
	_check(bool(r1[0]), "road: arrived at the livestock market (%.0f m in %.0f s)" % [float(r1[1]), float(r1[2])])
	await _snap(main, "road_market")
	var r2: Array = [false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	if bool(r1[0]):
		var back := MapPlan.route(car.global_position, there[0])
		r2 = await _follow_route(main, car, tr, back, "road_back")
	_check(bool(r2[0]), "road: back to the ranch's road (%.0f m in %.0f s)" % [float(r2[1]), float(r2[2])])
	await _snap(main, "road_home")
	var gap := maxf(float(r1[3]), float(r2[3]))
	var ang := maxf(float(r1[4]), float(r2[4]))
	var tilt := maxf(float(r1[5]), float(r2[5]))
	_check(gap < 0.05, "road: the hook never left the ball on the roads (worst %.3f m)" % gap)
	_check(ang <= HaulDefs.TOW_MAX_ANGLE + 0.001, "road: never past 60 degrees (worst %.1f)" % rad_to_deg(ang))
	_check(tilt < deg_to_rad(28.0), "road: the trailer never tipped (worst tilt %.1f deg)" % rad_to_deg(tilt))
	print("[haul] road: top speed %.0f km/h" % maxf(float(r1[6]), float(r2[6])))


## Drive along the points (a simple look-ahead steering at town speeds). [arrived, metres, seconds, worst gap,
## worst angle, worst tilt, top speed km/h]
static func _follow_route(main: Node, car: Vehicle, tr: HaulTrailer, pts: PackedVector3Array, tag: String) -> Array:
	var i := 0
	var t := 0.0
	var dist := 0.0
	var last := car.global_position
	var gap := 0.0
	var ang := 0.0
	var tilt := 0.0
	var top := 0.0
	var shots := 0
	var stuck := 0.0
	var tries := 0
	var arrived := false
	var limit := 30.0 + float(pts.size()) * 4.0
	while t < limit:
		await main.get_tree().process_frame
		var dt := main.get_process_delta_time()
		t += dt
		var pos := car.global_position
		dist += pos.distance_to(last)
		last = pos
		# the nearest point ahead, then a point 9 m further along the route
		while i < pts.size() - 1 and Vector2(pts[i].x - pos.x, pts[i].z - pos.z).length() < 7.0:
			i += 1
		var aim := pts[i]
		var end := pts[pts.size() - 1]
		if Vector2(end.x - pos.x, end.z - pos.z).length() < 9.0:
			arrived = true
			break
		var loc := car.global_transform.affine_inverse() * aim
		var turn := atan2(-loc.x, -loc.z)
		var speed := car.linear_velocity.length()
		top = maxf(top, speed * 3.6)
		var want := lerpf(12.0, 5.0, clampf(absf(turn) / 0.7, 0.0, 1.0))
		var thr := clampf((want - speed) * 0.35, 0.0, 0.8)
		var brk := 0.6 if speed > want + 2.5 else 0.0
		car.test_input = {"t": thr, "b": brk, "s": clampf(turn * 2.2, -1.0, 1.0), "hb": false}
		tr._follow()
		var ball := car.global_transform * HaulDefs.ball(car)
		gap = maxf(gap, ball.distance_to(tr.coupler_world()))
		ang = maxf(ang, absf(tr.phi()))
		tilt = maxf(tilt, acos(clampf(tr.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0)))
		stuck = stuck + dt if speed < 0.5 else 0.0
		if stuck > 3.0:
			tries += 1
			print("[haul] %s: stuck at %s (point %d of %d), backing off (%d)" % [tag, str(pos.snapped(Vector3(0.1, 0.1, 0.1))), i, pts.size(), tries])
			if tries > 3:
				break
			car.test_input = {"t": 0.0, "b": 0.7, "s": -clampf(turn * 2.2, -1.0, 1.0), "hb": false}
			await _wait(main, 1.6)
			stuck = 0.0
			last = car.global_position
			continue
		if (shots == 0 and t > 8.0) or (shots == 1 and t > 20.0):
			shots += 1
			_chase(main, car, 6.0 if shots == 1 else -7.0, 12.0, 6.0)
			await _snap(main, "%s_%d" % [tag, shots])
			_game_cam(car.get_tree().get_first_node_in_group("local_player") as Player)
	car.test_input = {"t": 0.0, "b": 1.0, "s": 0.0, "hb": false}
	await _wait(main, 1.5)
	car.test_input = {}
	return [arrived, dist, t, gap, ang, tilt, top]
