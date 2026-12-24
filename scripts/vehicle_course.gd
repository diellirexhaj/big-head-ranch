extends Node
## Real-map speed course (`--shot vcourse` or `--shot vcourse_<type>`): every listed vehicle drives flat out
## on real roads of the map (long straight, gravel, creek bridge, downtown avenue + kerbs, castle road,
## into a stopped town car) with a simple line-following driver. One [course] line per run:
## top speed, lowest "up" (1 = upright), fastest upward speed (a launch shows here), highest the body
## got above the road, time with no wheel on the ground, braking distance from top speed.
## `--shot vnetdrive` (host) drives a real synced car up and down the main road flat out;
## `--shot vnetwatch` (joined friend) measures how evenly that car moves on the friend's screen.

const TYPES := ["comet", "bramble", "puddle", "dragcar", "gizmo", "woolly"]

var main: Node
var world: Node3D
var cam: Camera3D
var _save: Callable


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _traffic_off(keep: Node = null) -> void:
	for tn in get_tree().get_nodes_in_group("traffic"):
		if tn == keep:
			continue
		tn.process_mode = Node.PROCESS_MODE_DISABLED
		if tn is Node3D:
			(tn as Node3D).visible = false
		if tn is CollisionObject3D:
			(tn as CollisionObject3D).collision_layer = 0


static func _yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## How high the body's centre is above whatever is under it (road, bridge, kerb).
func _clearance(v: Vehicle) -> float:
	var st := v.get_world_3d().direct_space_state
	var com := v.global_transform * v.center_of_mass
	var q := PhysicsRayQueryParameters3D.create(com, com + Vector3.DOWN * 30.0, 1 | 4)
	q.exclude = [v.get_rid()]
	var hit := st.intersect_ray(q)
	return 30.0 if hit.is_empty() else com.y - (hit.position as Vector3).y


func _follow_cam(v: Vehicle) -> void:
	if cam == null:
		return
	var fwd := -v.global_transform.basis.z.slide(Vector3.UP).normalized()
	var want := v.global_position - fwd * 9.0 + Vector3(0, 3.2, 0)
	cam.global_position = cam.global_position.lerp(want, 0.25)
	cam.look_at(v.global_position + fwd * 6.0 + Vector3(0, 0.8, 0), Vector3.UP)


## Drives `v` along the polyline `pts` (x, z). cap = speed limit in m/s (0 = flat out).
## Brakes hard once `brake_at` metres are covered (or the line ends) and measures the stop.
func _drive(v: Vehicle, pts: PackedVector2Array, cap: float, secs: float, tag: String, steer_mode: String = "", brake_left: float = 0.0) -> Dictionary:
	var r := {"top": 0.0, "min_up": 1.0, "max_vy": 0.0, "max_clear": 0.0, "air": 0.0, "stop": -1.0, "spin": 0.0, "dist": 0.0, "pic": false}
	var n := pts.size()
	var i := 0
	var t := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var rest := -1.0
	var braking := false
	var brake_from := Vector3.ZERO
	var brake_v := 0.0
	var start := v.global_position
	var lc_t := -1.0
	while t < secs:
		await get_tree().physics_frame
		t += dt
		var pos := Vector2(v.global_position.x, v.global_position.z)
		var best := i
		for j in range(i, mini(i + 20, n)):
			if pos.distance_squared_to(pts[j]) < pos.distance_squared_to(pts[best]):
				best = j
		i = best
		var speed := v.linear_velocity.length()
		var look := mini(i + 2 + int(speed * 0.25), n - 1)
		var target := pts[look]
		var fwd := -v.global_transform.basis.z
		var ang := Vector2(fwd.x, fwd.z).angle_to((target - pos).normalized())
		var s := clampf(-ang * 2.2, -1.0, 1.0)
		if not braking and (i >= n - 3 or (brake_left > 0.0 and pos.distance_to(pts[n - 1]) < brake_left)):
			braking = true
			brake_from = v.global_position
			brake_v = speed
		var thr := 1.0
		if cap > 0.0 and speed > cap:
			thr = 0.0
		var b := 0.0
		if cap > 0.0 and speed > cap + 3.0:
			b = 0.6
		if braking:
			thr = 0.0
			b = 1.0
			if speed < 0.5:
				r.stop = brake_from.distance_to(v.global_position)
				break
		# lane change at speed: a keyboard tap left then right (steer_mode "key") or half stick ("pad")
		if steer_mode != "" and not braking and speed * 3.6 > 140.0 and lc_t < 0.0:
			lc_t = 0.0
		if lc_t >= 0.0 and lc_t < 1.6:
			var amt := 1.0 if steer_mode == "key" else 0.5
			s = amt if lc_t < 0.45 else (-amt if lc_t < 0.9 else s)
			lc_t += dt
			var lv := v.global_transform.basis.inverse() * v.linear_velocity
			r.spin = maxf(float(r.spin), rad_to_deg(absf(atan2(lv.x, maxf(-lv.z, 0.1)))))
		v.test_input = {"t": thr, "b": b, "s": s, "hb": false}
		var g := 0
		for w: Dictionary in v.wheels:
			if bool(w.get("grounded", false)):
				g += 1
		var clr := _clearance(v)
		if rest < 0.0 and t > 0.8 and g == v.wheels.size():
			rest = clr
		if g == 0:
			r.air = float(r.air) + dt
		r.top = maxf(float(r.top), speed)
		r.min_up = minf(float(r.min_up), v.global_transform.basis.y.dot(Vector3.UP))
		r.max_vy = maxf(float(r.max_vy), v.linear_velocity.y)
		if rest >= 0.0:
			r.max_clear = maxf(float(r.max_clear), clr - rest)
		_follow_cam(v)
		if not bool(r.pic) and speed * 3.6 > 120.0 and tag != "":
			r.pic = true
			await RenderingServer.frame_post_draw
			_save.call(tag)
	r.dist = start.distance_to(v.global_position)
	var p2 := Vector2(v.global_position.x, v.global_position.z)
	r.off = p2.distance_to(pts[i])
	r.brake_v = brake_v
	v.test_input = {}
	return r


func _line(a: Vector2, b: Vector2, step: float = 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var len := a.distance_to(b)
	var k := 0.0
	while k < len:
		out.append(a.lerp(b, k / len))
		k += step
	out.append(b)
	return out


func _spawn(type: String, at: Vector2, dir: Vector2, k: int) -> Vehicle:
	var c := Vehicle.new()
	world.add_child(c)
	var y := MapBuilder.height(at.x, at.y)
	# start on top of whatever is there (bridge deck, slab, road)
	var st := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, y + 20.0, at.y), Vector3(at.x, y - 5.0, at.y), 1)
	var hit := st.intersect_ray(q)
	if not hit.is_empty():
		y = (hit.position as Vector3).y
	c.setup("COURSE_%d" % k, type, Color("#c0392b"), Transform3D(Basis(Vector3.UP, _yaw(dir)), Vector3(at.x, y + 0.8, at.y)), 1.0)
	return c


func run(world_root: Node3D, save: Callable, only: String) -> void:
	world = world_root
	_save = save
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	world_root.add_child(cam)
	if main and main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	cam.current = true
	# a stopped town car to drive into: the first one on the main road, parked where it is
	var npc: Node3D = null
	for tn in get_tree().get_nodes_in_group("traffic"):
		var tp := (tn as Node3D).global_position
		if npc == null and absf(tp.z) < 8.0 and tp.x > -100.0 and tp.x < 60.0:
			npc = tn
	_traffic_off(npc)
	if npc:
		npc.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(0.5)
	var courses: Array = []  # [name, points, cap m/s, seconds, steer mode]
	courses.append(["straight", _line(Vector2(-165, 2.6), Vector2(325, 2.6)), 0.0, 40.0, "", 130.0])
	courses.append(["lanechange_key", _line(Vector2(-165, 2.6), Vector2(325, 2.6)), 0.0, 40.0, "key", 130.0])
	courses.append(["lanechange_pad", _line(Vector2(-165, 2.6), Vector2(325, 2.6)), 0.0, 40.0, "pad", 130.0])
	courses.append(["gravel", _line(Vector2(-150, 0), Vector2(-150, -278)), 0.0, 30.0, "", 100.0])
	courses.append(["creek_bridge", _line(Vector2(73, 106), Vector2(73, 246)), 0.0, 25.0, "", 50.0])
	courses.append(["downtown_ave", _line(Vector2(172, 328), Vector2(356, 328)), 0.0, 25.0, "", 80.0])
	courses.append(["downtown_kerb", _line(Vector2(172, 328), Vector2(300, 316)), 0.0, 25.0, "", 0.0])
	var castle := PoiCastle.road()
	var cr := PackedVector2Array()
	for j in range(2, castle.size()):
		cr.append(castle[j])
	courses.append(["castle_road_17", cr, 17.0, 60.0, "", 0.0])
	if npc:
		var nf := -npc.global_transform.basis.z
		var nd := Vector2(nf.x, nf.z).normalized()
		var np := Vector2(npc.global_position.x, npc.global_position.z)
		courses.append(["npc_car_crash", _line(np - nd * 160.0, np + nd * 30.0), 0.0, 25.0, "", 0.0])
	var k := 0
	for type: String in TYPES:
		if only != "" and type != only:
			continue
		for mode: String in ["hands_off", "counter_key"]:
			await _snow_handbrake(type, mode, k)
			k += 1
		for cs: Array in courses:
			var pts: PackedVector2Array = cs[1]
			var d := (pts[1] - pts[0]).normalized()
			var v := _spawn(type, pts[0], d, k)
			k += 1
			await _wait(1.2)
			var r := await _drive(v, pts, float(cs[2]), float(cs[3]), "%s_%s" % [cs[0], type] if type in ["comet", "dragcar"] else "", String(cs[4]), float(cs[5]))
			var up_end := v.global_transform.basis.y.dot(Vector3.UP)
			var bad := float(r.min_up) < 0.5 or float(r.max_vy) > 4.0 or float(r.max_clear) > 1.2 or up_end < 0.8
			if String(cs[4]) != "" and float(r.spin) > 45.0:
				bad = true
			print("[course] %-15s %-8s top %5.1f km/h  min_up %.2f  end_up %.2f  max_up_speed %.1f m/s  body_rose %.2f m  airborne %.2f s  brake %5.1f m from %3.0f km/h  slide %4.1f deg  dist %.0f m  ended at %s (%.0f m off the line) %.0f km/h  %s" % [cs[0], type, float(r.top) * 3.6, r.min_up, up_end, r.max_vy, r.max_clear, r.air, r.stop, float(r.brake_v) * 3.6, r.spin, r.dist, str(v.global_position.round()), r.off, v.linear_velocity.length() * 3.6, "BAD" if bad else "ok"])
			v.queue_free()
			await _wait(0.2)
	print("[course] done")


# ---------------------------------------------------------------------------- handbrake on snow
var _pad: StaticBody3D


## A flat snowfield in the sky: 55 km/h, handbrake + full lock for 0.6 s, then let go. "hands_off" lets
## the car's own counter-steer help catch it, "counter_key" steers against the slide like a keyboard player.
func _snow_handbrake(type: String, mode: String, k: int) -> void:
	var o := Vector3(0, 600, -1500)
	if _pad == null:
		_pad = StaticBody3D.new()
		_pad.collision_layer = 1
		_pad.set_meta("surface", "snow")
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(400, 2, 400)
		cs.shape = bx
		_pad.add_child(cs)
		world.add_child(_pad)
		_pad.global_position = o + Vector3(0, -1, 0)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(400, 2, 400)
		mi.mesh = bm
		_pad.add_child(mi)
		mi.material_override = Toon.mat(Color(0.95, 0.96, 1.0), 0.0)
	var c := Vehicle.new()
	world.add_child(c)
	c.setup("SNOW_%d" % k, type, Color("#c0392b"), Transform3D(Basis(), o + Vector3(0, 0.8, 150)), 1.0)
	await _wait(1.0)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var t := 0.0
	while t < 12.0 and c.linear_velocity.length() < 55.0 / 3.6:
		c.test_input = {"t": 1.0}
		await get_tree().physics_frame
		t += dt
		_follow_cam(c)
	var v0 := c.linear_velocity.length()
	var peak := 0.0
	var caught := -1.0
	var yaw0 := c.global_rotation.y
	var turned := 0.0
	var last_yaw := yaw0
	t = 0.0
	var pic := false
	while t < 4.6:
		await get_tree().physics_frame
		t += dt
		var lv := c.global_transform.basis.inverse() * c.linear_velocity
		var beta := rad_to_deg(atan2(lv.x, maxf(-lv.z, 0.1)))
		peak = maxf(peak, absf(beta))
		var y := c.global_rotation.y
		turned += absf(wrapf(y - last_yaw, -PI, PI))
		last_yaw = y
		if t < 0.6:
			c.test_input = {"t": 0.3, "s": 1.0, "hb": true}
		else:
			var st := 0.0
			if mode == "counter_key" and absf(beta) > 8.0:
				st = signf(beta)   # steer into the slide (a keyboard tap)
			c.test_input = {"t": 0.5, "s": st, "hb": false}
			if caught < 0.0 and absf(beta) < 12.0:
				caught = t - 0.6
		_follow_cam(c)
		if not pic and t > 0.5 and type in ["comet", "dragcar"]:
			pic = true
			await RenderingServer.frame_post_draw
			_save.call("snow_%s_%s" % [mode, type])
	var ok := caught >= 0.0 and caught < 2.5 and c.linear_velocity.length() > 15.0 / 3.6 and c.global_transform.basis.y.dot(Vector3.UP) > 0.8
	print("[course] snow_hb_%-10s %-8s from %3.0f km/h: slide peak %4.1f deg, back under 12 deg after %s, turned %3.0f deg in all, %3.0f km/h at the end, up %.2f  %s" % [mode, type, v0 * 3.6, peak, ("%.2f s" % caught) if caught >= 0.0 else "never", rad_to_deg(turned), c.linear_velocity.length() * 3.6, c.global_transform.basis.y.dot(Vector3.UP), "ok" if ok else "BAD"])
	c.queue_free()
	await _wait(0.2)


# ---------------------------------------------------------------------------- two PCs
## Host: gets into the parked sedan and drives it flat out along the main road, back and forth.
func run_net_drive(world_root: Node3D, p: Player) -> void:
	_traffic_off()
	var v: Vehicle = null
	for n in (world_root.get("vehicles_root") as Node).get_children():
		if n is Vehicle and (n as Vehicle).vtype == "comet":
			v = n
	if v == null:
		print("[netdrive] no sedan")
		return
	# wait for the friend
	var t := 0.0
	while t < 90.0 and multiplayer.get_peers().is_empty():
		await _wait(0.5)
		t += 0.5
	await _wait(30.0)   # the friend's PC builds the map after joining (slow on a busy PC)
	v.global_transform = Transform3D(Basis(Vector3.UP, _yaw(Vector2(1, 0))), Vector3(-160, MapBuilder.height(-160, 2.6) + 0.9, 2.6))
	v.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	p.global_position = v.global_position + Vector3(0, 0.5, 3.0)
	await _wait(0.3)
	Game.request("enter_vehicle", [String(v.name)])
	await _wait(1.0)
	print("[netdrive] seated=%s" % str(p.seat_vehicle == v))
	for lap in 3:
		var a := Vector2(-160, 2.6) if lap % 2 == 0 else Vector2(320, 2.6)
		var b := Vector2(320, 2.6) if lap % 2 == 0 else Vector2(-160, 2.6)
		var r := await _drive(v, _line(a, b), 0.0, 40.0, "", "", 130.0)
		print("[netdrive] lap %d top %.0f km/h" % [lap, float(r.top) * 3.6])
		if lap < 2:
			# turn round on the spot
			v.linear_velocity = Vector3.ZERO
			v.angular_velocity = Vector3.ZERO
			var bp := Vector3(b.x, v.global_position.y + 0.3, b.y)
			v.global_transform = Transform3D(Basis(Vector3.UP, _yaw(a - b)), bp)
			await _wait(1.0)
	print("[netdrive] done")
	await _wait(3.0)


## Friend: watches the car the host drives. Every drawn frame: how far it moved on screen compared with
## how far it should have moved at its speed. Even motion = every frame close to 1.0.
func run_net_watch(world_root: Node3D, rider: Player = null) -> void:
	var v: Vehicle = null
	var t := 0.0
	while t < 120.0 and v == null:
		await _wait(0.5)
		t += 0.5
		for n in (world_root.get("vehicles_root") as Node).get_children():
			if n is Vehicle and Game.driver_of(String(n.name)) == 1:
				v = n
	if v == null:
		print("[netwatch] host never drove")
		return
	if rider == null:
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 900.0
		world_root.add_child(cam)
		cam.current = true
	else:
		# `--shot vnetride`: get in as a passenger and measure how still the rider sits in the moving car
		var tries := 0
		while tries < 60 and rider.seat_vehicle != v:
			rider.global_position = v.global_position + Vector3(0, 0.6, 3.0)
			Game.request("enter_vehicle", [String(v.name)])
			await _wait(0.25)
			tries += 1
		print("[netwatch] riding=%s seat=%d" % [str(rider.seat_vehicle == v), rider.seat_index])
	print("[netwatch] watching %s" % v.name)
	var ride_last := Vector3.ZERO
	var ride_max := 0.0
	var ride_sum := 0.0
	var ride_n := 0
	var cam_last := Vector3.ZERO
	var cam_max := 0.0
	var cam_sum := 0.0
	var last := v.global_position
	var ratios: Array = []
	var jumps := 0
	var worst := 0.0
	var big := 0.0
	var tt := 0.0
	var fr := 0
	while tt < 75.0 and Game.driver_of(String(v.name)) == 1:
		# measured just before the frame is drawn, after every node has moved for this frame
		if DisplayServer.get_name() == "headless":
			await get_tree().process_frame   # no picture is drawn without a window
		else:
			await RenderingServer.frame_pre_draw
		var dt := get_process_delta_time()
		tt += dt
		fr += 1
		var moved := v.global_position.distance_to(last)
		last = v.global_position
		var sp := v.net_velocity().length()
		_follow_cam(v)
		if rider and rider.seat_vehicle == v:
			# where the rider's body and the camera are, seen from the car: both should stand still
			var inv := v.global_transform.affine_inverse()
			var rl: Vector3 = inv * rider.global_position
			var vc := get_viewport().get_camera_3d()
			var cl: Vector3 = inv * (vc.global_position if vc else rider.global_position)
			if sp > 20.0 and fr > 2:
				ride_n += 1
				ride_max = maxf(ride_max, rl.distance_to(ride_last))
				ride_sum += rl.distance_to(ride_last)
				cam_max = maxf(cam_max, cl.distance_to(cam_last))
				cam_sum += cl.distance_to(cam_last)
			ride_last = rl
			cam_last = cl
		if sp > 25.0 and dt > 0.0 and fr > 2:
			var want := sp * dt
			var ratio := moved / want
			ratios.append(ratio)
			worst = maxf(worst, absf(ratio - 1.0))
			big = maxf(big, moved - want)
			if absf(ratio - 1.0) > 0.25:
				jumps += 1
	v.netcar_summary()
	if rider and ride_n > 0:
		print("[netride] frames=%d above 72 km/h | rider's body against the car: typical move per frame %.2f cm, worst %.2f cm | camera against the car: typical %.2f cm, worst %.2f cm" % [ride_n, ride_sum / ride_n * 100.0, ride_max * 100.0, cam_sum / ride_n * 100.0, cam_max * 100.0])
	if ratios.is_empty():
		print("[netwatch] car never went faster than 90 km/h")
		return
	var mean := 0.0
	for x: float in ratios:
		mean += x
	mean /= float(ratios.size())
	var vs := 0.0
	for x: float in ratios:
		vs += (x - mean) * (x - mean)
	var sd := sqrt(vs / float(ratios.size()))
	var offs: Array = ratios.map(func(x: float) -> float: return absf(x - 1.0))
	offs.sort()
	print("[netwatch] typical frame %.1f %% off, 9 in 10 frames within %.1f %%" % [float(offs[offs.size() / 2]) * 100.0, float(offs[offs.size() * 9 / 10]) * 100.0])
	print("[netwatch] frames %d above 90 km/h: step wobble %.1f %% (sd of moved/expected), uneven frames (>25%% off) %d = %.1f %%, worst %.0f %% off, biggest extra jump %.2f m" % [ratios.size(), sd * 100.0, jumps, 100.0 * float(jumps) / float(ratios.size()), worst * 100.0, big])
