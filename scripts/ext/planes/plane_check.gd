class_name PlaneCheck
extends RefCounted
## Flight check tool (like tools/phys_check.gd for the cars): flies every aircraft through the same set of
## moves on a flat test strip high above the valley and prints the measured numbers, so the feel can be tuned
## by numbers and kept. Run: `-- --host --new --nosave --shot ext_planes_check [--ticks 60]`.
## Lines start with [planecheck]; `sums` are the paper values from PlaneRules for the same aircraft.

const STRIP_Y := 150.0
const STRIP_LEN := 2600.0
const STRIP_W := 80.0
const HZ := 120.0

static var _strip: StaticBody3D
static var fails := 0
static var _base_ticks := 0
static var _base_steps := 8


static func strip(world: Node3D, y: float = STRIP_Y, surface: String = "asphalt") -> StaticBody3D:
	if _strip and is_instance_valid(_strip):
		_strip.set_meta("surface", surface)
		return _strip
	_strip = StaticBody3D.new()
	_strip.name = "PlaneCheckStrip"
	_strip.collision_layer = 1
	_strip.collision_mask = 0
	_strip.set_meta("surface", surface)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(STRIP_W, 1.0, STRIP_LEN)
	cs.shape = sh
	_strip.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sh.size
	mi.mesh = bm
	mi.material_override = Toon.mat(Color(0.34, 0.35, 0.38), 0.0)
	_strip.add_child(mi)
	world.add_child(_strip)
	_strip.global_position = Vector3(0, y - 0.5, 0)
	return _strip


static func spawn(world: Node3D, type: String, tag: String = "CHK") -> Aircraft:
	var pl := PlanesExt.make_vehicle(type) as Aircraft
	world.add_child(pl)
	pl.setup("%s_%s" % [tag, type], type, Color.WHITE, Transform3D(Basis.IDENTITY, Vector3(0, STRIP_Y + 0.5, STRIP_LEN * 0.5 - 60.0)), 1.0)
	return pl


## Game seconds per physics tick. The check runs FAST times quicker than the clock by doing FAST times more
## ticks of the usual length (Engine.time_scale alone would make every tick FAST times longer).
static func step() -> float:
	return Engine.time_scale / float(Engine.physics_ticks_per_second)


static func fast(n: int) -> void:
	if _base_ticks <= 0:
		_base_ticks = Engine.physics_ticks_per_second
		_base_steps = Engine.max_physics_steps_per_frame
	Engine.physics_ticks_per_second = _base_ticks * n
	Engine.max_physics_steps_per_frame = maxi(_base_steps, 8 * n)
	Engine.time_scale = float(n)


static func wait(tree: SceneTree, secs: float) -> void:
	for _i in int(secs / step()):
		await tree.physics_frame


## Puts the aircraft somewhere with a speed along its nose. pitch in radians (nose up +).
static func place(pl: Aircraft, pos: Vector3, yaw: float, pitch: float, speed: float) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	pl.hand_moved()
	pl.sleeping = false
	pl.global_transform = Transform3D(b, pos)
	pl.force_update_transform()
	PhysicsServer3D.body_set_state(pl.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(b, pos))
	pl.linear_velocity = -b.z * speed
	pl.angular_velocity = Vector3.ZERO
	pl._hold_at = Vector3.INF
	pl.stuck = false
	pl.upside_t = 0.0
	pl._crash_t = 0.0
	pl.airborne = speed > 1.0
	pl._air_t = 1.0 if speed > 1.0 else 0.0
	pl._prev_v = pl.linear_velocity
	pl.lever = 0.0
	pl.throttle = 0.0
	pl.sleeping = false


## place() from anywhere (a timer, a picture frame): done inside a physics tick and checked one tick later.
static func put(tree: SceneTree, pl: Aircraft, pos: Vector3, yaw: float, pitch: float, speed: float) -> void:
	for attempt in 3:
		await tree.physics_frame
		place(pl, pos, yaw, pitch, speed)
		await tree.physics_frame
		await tree.physics_frame
		if pl.global_position.distance_to(pos) < 3.0 + speed * 0.1:
			return
		print("[planes] put: the aircraft did not move there (try %d): is %s, wanted %s, sleeping=%s resting=%s" % [attempt, str(pl.global_position), str(pos), str(pl.sleeping), str(pl.resting)])


static func heading(pl: Aircraft) -> float:
	var f := -pl.global_transform.basis.z
	return atan2(-f.x, -f.z)


static func _say(type: String, text: String) -> void:
	print("[planecheck] %s %s" % [type, text])


static func _expect(type: String, ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("[planecheck] %s FAIL: %s" % [type, what])


static func run(main: Node, _p: Player, only: String = "") -> void:
	var tree := main.get_tree()
	var world := main.world as Node3D
	PlanesExt.edge_off = true
	# the valley sleeps during the check (traffic, animals, the player ...): only the aircraft and the strip work,
	# so the check stays quick on a busy PC and nothing else can touch the numbers
	for c in world.get_children():
		c.process_mode = Node.PROCESS_MODE_DISABLED
	strip(world)
	fails = 0
	print("[planecheck] physics ticks per second = %d (tick %.2f ms)" % [Engine.physics_ticks_per_second, 1000.0 / Engine.physics_ticks_per_second])
	fast(5)
	await tree.physics_frame
	await tree.physics_frame
	print("[planecheck] running 5 times faster than the clock: %d ticks a second, each still %.2f ms of flying" % [Engine.physics_ticks_per_second, world.get_physics_process_delta_time() * 1000.0])
	for type: String in PlanesExt.types():
		if only != "" and type != only:
			continue
		await _one(tree, world, type)
	fast(1)
	PlanesExt.edge_off = false
	print("[planecheck] DONE fails=%d" % fails)


static func _one(tree: SceneTree, world: Node3D, type: String) -> void:
	var pl := spawn(world, type)
	var fp: Dictionary = pl.fp
	var vs := float(fp.vs)
	var start := Vector3(0, STRIP_Y + 0.5, STRIP_LEN * 0.5 - 60.0)
	var tc := PlaneRules.top_speed(pl.mass, fp)
	var bc := PlaneRules.best_climb(pl.mass, fp)
	var bg := PlaneRules.best_glide(pl.mass, fp)
	_say(type, "sums: stall %.1f m/s (%.0f km/h), top %.1f m/s (%.0f km/h), best climb %.1f m/s at %.0f m/s, best glide %.1f:1 at %.0f m/s, stall angle %.1f deg" % [
		vs, vs * 3.6, tc, tc * 3.6, float(bc[0]), float(bc[1]), float(bg[0]), float(bg[1]), rad_to_deg(PlaneRules.stall_angle(fp))])
	# ---- 1. standing on its wheels
	place(pl, start, 0.0, pl.ground_pitch(), 0.0)
	pl.test_input = {"thr": 0.0}
	await wait(tree, 3.0)
	var sit_pitch := rad_to_deg(pl.pitch)
	_say(type, "stands: pitch %.1f deg (model says %.1f), moved %.2f m in 3 s, wheels on ground %d/3" % [sit_pitch, rad_to_deg(pl.ground_pitch()),
		Vector2(pl.global_position.x - start.x, pl.global_position.z - start.z).length(), pl.wheels.filter(func(w: Dictionary) -> bool: return bool(w.grounded)).size()])
	var moved := Vector2(pl.global_position.x - start.x, pl.global_position.z - start.z).length()
	_expect(type, moved < 0.3 and absf(sit_pitch - rad_to_deg(pl.ground_pitch())) < 3.0, "does not stand still on its wheels")
	# ---- 2. take-off run, hands off
	pl.test_input = {"thr": 1.0}
	var t := 0.0
	var z0 := pl.global_position.z
	var tail_up_at := -1.0
	while not pl.airborne and t < 40.0:
		await tree.physics_frame
		t += step()
		if tail_up_at < 0.0 and pl.is_tail() and pl.pitch < 0.1:
			tail_up_at = pl.air_speed
	var run0 := z0 - pl.global_position.z
	_say(type, "take-off hands off: run %.0f m in %.1f s, lifts off at %.1f m/s (%.0f km/h), side drift %.1f m%s" % [run0, t, pl.air_speed, pl.air_speed * 3.6,
		absf(pl.global_position.x), (", tail up at %.1f m/s" % tail_up_at) if tail_up_at > 0.0 else ""])
	_expect(type, pl.airborne and absf(pl.global_position.x) < 6.0, "hands-off take-off failed or wandered")
	# after lift-off, hands off: it must climb to a safe height by itself, level off there and not sink back
	await wait(tree, 12.0)
	_say(type, "after lift-off hands off 12 s: height %.1f m, climb %.1f m/s, speed %.1f m/s" % [pl.agl, pl.climb, pl.air_speed])
	_expect(type, pl.agl > 8.0 and pl.agl < 20.0 and absf(pl.climb) < 1.0, "left alone at full throttle it must climb to a safe height and level off")
	# ---- 3. take-off with SPACE at the hint, to 15 m height
	place(pl, start, 0.0, pl.ground_pitch(), 0.0)
	pl.test_input = {"thr": 1.0}
	await wait(tree, 0.5)
	t = 0.0
	z0 = pl.global_position.z
	var run1 := -1.0
	var run15 := -1.0
	var pulled := false
	while t < 40.0 and run15 < 0.0:
		await tree.physics_frame
		t += step()
		if not pulled and (pl.hint.begins_with("Hold SPACE") or pl.air_speed > vs * 1.1):
			pulled = true
			pl.test_input = {"thr": 1.0, "pitch": 1.0}
		if run1 < 0.0 and pl.airborne:
			run1 = z0 - pl.global_position.z
		if pl.agl >= 15.0:
			run15 = z0 - pl.global_position.z
	_say(type, "take-off with SPACE: run %.0f m, over a 15 m tree after %.0f m (%.1f s)" % [run1, run15, t])
	# ---- 4. climb, SPACE held
	await wait(tree, 5.0)
	var h0 := pl.global_position.y
	var vsum := 0.0
	var psum := 0.0
	var amax := 0.0
	var n := 0
	for _i in int(8.0 / step()):
		await tree.physics_frame
		vsum += pl.air_speed
		psum += pl.pitch
		amax = maxf(amax, pl.alpha)
		n += 1
	var climb_rate := (pl.global_position.y - h0) / 8.0
	_say(type, "climb SPACE held: %.1f m/s up (%.0f ft/min) at %.1f m/s, nose %.0f deg up, biggest wing angle %.1f deg (stall %.1f), warn %.2f" % [
		climb_rate, climb_rate * 196.85, vsum / n, rad_to_deg(psum / n), rad_to_deg(amax), rad_to_deg(PlaneRules.stall_angle(fp)), pl.stall_warn])
	_expect(type, climb_rate > 1.5 and amax < PlaneRules.stall_angle(fp), "climb with SPACE held stalls or does not climb")
	# ---- 5. level, full throttle: top speed; then cruise lever
	place(pl, Vector3(0, STRIP_Y + 120.0, STRIP_LEN * 0.5 - 100.0), 0.0, 0.0, tc * 0.95)   # near it: a slippery plane takes long to creep up the last bit
	pl.test_input = {"thr": 1.0}
	await wait(tree, 22.0)
	h0 = pl.global_position.y
	await wait(tree, 4.0)
	var top := pl.air_speed
	_say(type, "level hands off, full throttle: %.1f m/s (%.0f km/h), height change %.2f m/s, nose %.1f deg, bank %.1f deg" % [top, top * 3.6, (pl.global_position.y - h0) / 4.0, rad_to_deg(pl.pitch), rad_to_deg(pl.bank)])
	_expect(type, absf(top - tc) < 2.5 and absf(pl.global_position.y - h0) < 2.0, "top speed is off the sums or it does not hold its height")
	pl.test_input = {"thr": 0.65}
	await wait(tree, 16.0)
	h0 = pl.global_position.y
	await wait(tree, 4.0)
	_say(type, "cruise at 65 %% throttle: %.1f m/s (%.0f km/h), height change %.2f m/s" % [pl.air_speed, pl.air_speed * 3.6, (pl.global_position.y - h0) / 4.0])
	# ---- 6. turn: one full circle each way at cruise
	place(pl, Vector3(0, STRIP_Y + 120.0, 0.0), 0.0, 0.0, top * 0.85)
	pl.test_input = {"thr": 0.8}
	await wait(tree, 4.0)
	for dir: float in [1.0, -1.0]:
		pl.test_input = {"thr": 0.8, "roll": dir}
		var turned := 0.0
		var last_h := heading(pl)
		t = 0.0
		var t_bank := -1.0
		var slip_max := 0.0
		var bank_sum := 0.0
		var sp_sum := 0.0
		n = 0
		h0 = pl.global_position.y
		var hmin := h0
		var hmax := h0
		while absf(turned) < TAU and t < 60.0:
			await tree.physics_frame
			t += step()
			var hd := heading(pl)
			turned += angle_difference(last_h, hd)
			last_h = hd
			if t_bank < 0.0 and absf(pl.bank) > deg_to_rad(float(fp.bank)) * 0.9:
				t_bank = t
			if t > 3.0:
				var lv := pl.global_transform.basis.inverse() * pl.linear_velocity
				slip_max = maxf(slip_max, absf(rad_to_deg(atan2(lv.x, -lv.z))))
				bank_sum += absf(pl.bank)
				sp_sum += pl.air_speed
				n += 1
				hmin = minf(hmin, pl.global_position.y)
				hmax = maxf(hmax, pl.global_position.y)
		var rate := TAU / maxf(t, 0.01)
		var sp := sp_sum / maxf(n, 1)
		_say(type, "turn %s: full circle in %.1f s, radius %.0f m at %.1f m/s, bank %.0f deg reached after %.1f s, slip at most %.1f deg, height kept within %.1f m, turned %s" % [
			"right (D)" if dir > 0.0 else "left (A)", t, sp / rate, sp, rad_to_deg(bank_sum / maxf(n, 1)), t_bank, slip_max, hmax - hmin,
			"right" if turned < 0.0 else "left"])
		_expect(type, absf(turned) >= TAU and (turned < 0.0) == (dir > 0.0) and hmax - hmin < 12.0 and slip_max < 6.0, "turn is wrong way, loses height or skids")
		pl.test_input = {"thr": 0.8}
		t = 0.0
		while absf(pl.bank) > deg_to_rad(4.0) and t < 15.0:
			await tree.physics_frame
			t += step()
		_say(type, "let go: wings level after %.1f s" % t)
		await wait(tree, 3.0)
	# ---- 7. engine off, hands off: the glide it settles into
	# from about the gliding speed: a slippery plane needs a long time to slow down from cruise, which is no glide
	place(pl, Vector3(0, STRIP_Y + 200.0, STRIP_LEN * 0.5 - 100.0), 0.0, 0.0, vs * Aircraft.GLIDE_KEEP * 1.1)
	pl.test_input = {"thr": 0.0}
	await wait(tree, 14.0)
	h0 = pl.global_position.y
	z0 = pl.global_position.z
	await wait(tree, 6.0)
	var sink := (h0 - pl.global_position.y) / 6.0
	var glide := (z0 - pl.global_position.z) / maxf(h0 - pl.global_position.y, 0.01)
	_say(type, "engine off, hands off: settles at %.1f m/s (%.0f km/h), sinks %.1f m/s, glides %.1f m per metre, nose %.1f deg, wing angle %.1f deg, warn %.2f" % [
		pl.air_speed, pl.air_speed * 3.6, sink, glide, rad_to_deg(pl.pitch), rad_to_deg(pl.alpha), pl.stall_warn])
	_expect(type, sink < 4.0 and sink > 0.3, "the hands-off glide sinks too fast (or not at all)")
	# ---- 8. engine off, SPACE held: can it be stalled?
	pl.test_input = {"thr": 0.0, "pitch": 1.0}
	var vmin := 999.0
	amax = 0.0
	var pmin := 9.0
	for _i in int(12.0 / step()):
		await tree.physics_frame
		vmin = minf(vmin, pl.air_speed)
		amax = maxf(amax, pl.alpha)
		pmin = minf(pmin, pl.pitch)
	_say(type, "engine off, SPACE held 12 s: slowest %.1f m/s (%.0f km/h, stall %.1f), biggest wing angle %.1f deg (stall %.1f), lowest nose %.0f deg, sinks %.1f m/s at the end" % [
		vmin, vmin * 3.6, vs, rad_to_deg(amax), rad_to_deg(PlaneRules.stall_angle(fp)), rad_to_deg(pmin), -pl.climb])
	_expect(type, amax < PlaneRules.stall_angle(fp) + 0.01 and pmin > -0.5, "pulling with the engine off stalls it or drops the nose hard")
	# ---- 9. dive, SHIFT held: fastest it gets, then let go
	place(pl, Vector3(0, STRIP_Y + 230.0, STRIP_LEN * 0.5 - 100.0), 0.0, 0.0, top)
	pl.test_input = {"thr": 1.0, "pitch": -1.0}
	var vmax := 0.0
	for _i in int(6.0 / step()):
		await tree.physics_frame
		vmax = maxf(vmax, pl.air_speed)
	var nose := rad_to_deg(pl.pitch)
	pl.test_input = {"thr": 1.0}
	h0 = pl.global_position.y
	t = 0.0
	while pl.climb < -0.5 and t < 20.0:
		await tree.physics_frame
		t += step()
	_say(type, "dive SHIFT held 6 s: fastest %.1f m/s (%.0f km/h), nose %.0f deg down; let go: level again after %.1f s and %.0f m lower" % [vmax, vmax * 3.6, -nose, t, h0 - pl.global_position.y])
	# ---- 10. landing, hands off, engine off, from 14 m
	await _landing(tree, pl, type, "hands off, engine off", 14.0, 0.0, vs * 1.35, {"thr": 0.0}, PlaneRules.GOOD)
	var stop_from := pl.global_position.z
	var v_td := pl.air_speed
	pl.test_input = {"thr": 0.0, "b": 1.0}
	t = 0.0
	while pl.linear_velocity.length() > 0.3 and t < 40.0:
		await tree.physics_frame
		t += step()
	_say(type, "landing roll with brakes: %.0f m in %.1f s from %.1f m/s, ends at pitch %.1f deg, side drift %.1f m" % [stop_from - pl.global_position.z, t, v_td, rad_to_deg(pl.pitch), absf(pl.global_position.x)])
	# ---- 11. a bumpy and a bad arrival
	await _landing(tree, pl, type, "dropped in from 3 m at 5 m/s sink, hands off", 3.0, 0.06, vs * 1.3, {"thr": 0.0}, -1, -5.0)
	await wait(tree, 4.0)
	await _landing(tree, pl, type, "one wing low (D held a little) from 3 m", 3.0, 0.03, vs * 1.3, {"thr": 0.0, "roll": 14.0 / float(fp.bank)}, -2)
	await wait(tree, 4.0)
	await _landing(tree, pl, type, "S held from 14 m (flaps out), engine off", 14.0, 0.0, vs * 1.35, {"thr": 0.0, "b": 1.0}, -1)
	await wait(tree, 4.0)
	await _landing(tree, pl, type, "dived in, SHIFT held", 30.0, -0.3, vs * 1.9, {"thr": 0.6, "pitch": -1.0}, PlaneRules.BAD)
	await wait(tree, 6.0)
	_say(type, "after the bad arrival: stuck=%s, speed %.1f m/s, nose %.0f deg, bank %.0f deg, height over the strip %.1f m, prompt '%s'" % [
		str(pl.stuck), pl.linear_velocity.length(), rad_to_deg(pl.pitch), rad_to_deg(pl.bank), pl.global_position.y - STRIP_Y, pl.driver_prompt()])
	_expect(type, pl.stuck and pl.linear_velocity.length() < 1.0, "a dive into the ground must end tipped and standing")
	pl._flip_back()
	pl.test_input = {"thr": 0.0}
	await wait(tree, 3.0)
	_say(type, "put back (R): stuck=%s, nose %.1f deg, bank %.1f deg, speed %.2f m/s" % [str(pl.stuck), rad_to_deg(pl.pitch), rad_to_deg(pl.bank), pl.linear_velocity.length()])
	_expect(type, not pl.stuck and absf(pl.pitch - pl.ground_pitch()) < 0.08 and absf(pl.bank) < 0.06, "R does not put it back on its wheels")
	# ---- 12. taxi: circle on the ground
	place(pl, Vector3(0, STRIP_Y + 0.5, 0.0), 0.0, pl.ground_pitch(), 0.0)
	pl.test_input = {"thr": 0.25, "roll": 1.0}
	await wait(tree, 5.0)
	var turned2 := 0.0
	var last2 := heading(pl)
	t = 0.0
	var sp2 := 0.0
	n = 0
	var bmax := 0.0
	while absf(turned2) < TAU and t < 60.0:
		await tree.physics_frame
		t += step()
		var hd2 := heading(pl)
		turned2 += angle_difference(last2, hd2)
		last2 = hd2
		sp2 += pl.linear_velocity.length()
		bmax = maxf(bmax, absf(pl.bank))
		n += 1
	sp2 /= maxf(n, 1)
	_say(type, "taxi circle at 25 %% throttle: %.1f s, radius %.1f m at %.1f m/s (%.0f km/h), leans at most %.1f deg, in the air: %s" % [t, sp2 * t / TAU, sp2, sp2 * 3.6, rad_to_deg(bmax), str(pl.airborne)])
	_expect(type, absf(turned2) >= TAU and not pl.airborne and bmax < 0.15, "taxi circle failed")
	pl.test_input = {"thr": 0.0, "b": 1.0}
	await wait(tree, 4.0)
	# ---- 13. parked: does it rest?
	pl.test_input = {}
	await wait(tree, 4.0)
	_say(type, "parked 4 s: resting=%s (cars resting on this PC: %d)" % [str(pl.resting), Vehicle.rest_count])
	_expect(type, pl.resting, "a parked plane must rest like a parked car")
	pl.queue_free()
	await wait(tree, 0.2)


static func _landing(tree: SceneTree, pl: Aircraft, type: String, what: String, height: float, pitch: float, speed: float, input: Dictionary, want: int, drop: float = 0.0) -> void:
	var before := pl.landings
	place(pl, Vector3(0, STRIP_Y + height, STRIP_LEN * 0.5 - 200.0), 0.0, pitch, speed)
	if drop != 0.0:
		pl.linear_velocity.y = drop
		pl._prev_v = pl.linear_velocity
	pl.test_input = input
	var t := 0.0
	var z0 := pl.global_position.z
	while pl.landings == before and not pl.stuck and pl._crash_t <= 0.0 and t < 60.0:
		await tree.physics_frame
		t += step()
	var l: Dictionary = pl.last_landing
	if pl.landings == before:
		_say(type, "landing %s: no touchdown counted (crash=%s) after %.1f s" % [what, str(pl.stuck or pl._crash_t > 0.0), t])
		_expect(type, want == PlaneRules.BAD or want < 0, "landing '%s' was not counted" % what)
		if want < 0:
			await wait(tree, 2.0)
			pl._flip_back()
		return
	_say(type, "landing %s: %s - sink %.1f m/s, %.1f m/s (%.0f km/h), nose %.1f deg, bank %.1f deg, slip %.1f m/s, %.0f m and %.1f s from %.0f m up" % [
		what, PlaneRules.grade_name(int(l.grade)).to_upper(), float(l.sink), float(l.speed), float(l.speed) * 3.6, float(l.pitch), float(l.bank), float(l.slip),
		z0 - pl.global_position.z, t, height])
	if want >= 0:
		_expect(type, int(l.grade) == want, "landing '%s' should be %s" % [what, PlaneRules.grade_name(want)])
	elif want == -2:
		_expect(type, int(l.grade) != PlaneRules.GOOD, "landing '%s' must not count as good" % what)
	if want < 0 and (pl.stuck or pl._crash_t > 0.0):
		await wait(tree, 2.0)
		pl._flip_back()
