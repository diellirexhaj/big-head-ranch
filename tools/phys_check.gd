class_name PhysCheck
extends Node
## Test tool of the physics speed job. Reached with `--shot vtyre_pp<mode>` (VehicleLab.run_tyres hands over):
##   ppcost   what one physics tick costs at the ranch, downtown, in Old Town and at the castle, script by script
##            (several on/off rounds inside one run, the slowest tenth of the ticks left out), and how many cars rest.
##            BHR_PROF_PLACES="ranch,castle" picks places; add --norest for the "before" numbers of the car rest.
##   ppengine what the engine's own step is busy with (areas, bodies moved by hand), with the scatter of the rounds.
##   ppmicro  the small per-tick scripts and the standing player, called directly many times in a row.
##   pptick   every car type and the player at the tick rate given with --ticks N (compare runs with each other).
##   ppcap    the catch-up cap: how the game clock keeps up when pictures are slow, and after one long picture.
##   ppnethost / ppnetfriend   two windows: the host's parked cars seen by a friend who joins late.
##   pprest   parked cars resting, every car type on the test track high above the map: time until rest, held
##            position, wake by pedal / push / box / snowball / pusher / being put elsewhere / ground gone / moving
##            ground / on its roof / on another car / on a slope. One PASS or FAIL line per check, one picture per car.
## Prints `[pp] ...` lines; pictures go to shots/.


class Edge extends Node:
	var pc: PhysCheck
	var last := false

	func _physics_process(_d: float) -> void:
		pc._edge(true, last)

	func _process(_d: float) -> void:
		pc._edge(false, last)


var lab: VehicleLab
var world: Node3D
var save: Callable
var player: Player
var rec := false
var s_nodes: PackedFloat32Array = []    # node work of one tick (ms)
var s_engine: PackedFloat32Array = []   # engine work after one tick (ms)
var s_frame: PackedFloat32Array = []    # node work of one picture (ms)
var _t_first := 0
var _t_last := 0
var _f_first := 0
var _open := false
var _pass := 0
var _fail := 0
# per-tick watch of the test cars (pprest)
var _w_on := false
var _w: Array = []          # per car: {ref: Vector3, dev, v, woke, rest_tick}
var _w_tick := 0
var _movers: Array = []     # [body, speed per second (Vector3), seconds left]


static func run(lab_: VehicleLab, world_root: Node3D, save_: Callable, mode: String) -> void:
	var pc := PhysCheck.new()
	pc.lab = lab_
	pc.world = world_root
	pc.save = save_
	lab_.add_child(pc)
	await pc._go(mode)


func _ready() -> void:
	set_process(false)   # (only the catch-up test works per picture)
	for is_last: bool in [false, true]:
		var e := Edge.new()
		e.pc = self
		e.last = is_last
		e.process_priority = 1000000 if is_last else -1000000
		e.process_physics_priority = e.process_priority
		add_child(e)


func _go(mode: String) -> void:
	player = get_tree().get_first_node_in_group("local_player") as Player
	print("[pp] START %s tick rate %d, catch-up cap %d, rest %s" % [mode, Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, "off" if Vehicle.rest_off else "on"])
	if mode.begins_with("cost"):
		await _cost()
	elif mode.begins_with("rest"):
		await _rest()
	elif mode.begins_with("micro"):
		await _micro()
	elif mode.begins_with("tick"):
		await _tick()
	elif mode.begins_with("cap"):
		await _cap()
	elif mode.begins_with("engine"):
		await _engine()
	elif mode.begins_with("nethost"):
		await _net_host()
	elif mode.begins_with("netfriend"):
		await _net_friend()
	print("[pp] DONE %s pass=%d fail=%d" % [mode, _pass, _fail])


func _edge(phys: bool, is_last: bool) -> void:
	var now := Time.get_ticks_usec()
	if not is_last:
		if _open:
			_open = false
			if rec:
				s_engine.append(float(now - _t_last) / 1000.0)
		if phys:
			_t_first = now
		else:
			_f_first = now
	elif phys:
		if rec:
			s_nodes.append(float(now - _t_first) / 1000.0)
		_t_last = now
		_open = true
	elif rec:
		s_frame.append(float(now - _f_first) / 1000.0)


func _say(ok: bool, what: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
	print("[pp] %s %s" % ["PASS" if ok else "FAIL", what])


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Mean without the slowest tenth (other programs on this PC stealing the processor show up there).
static func tmean(a: PackedFloat32Array, cut: float = 0.1) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	var n := maxi(1, int(float(b.size()) * (1.0 - cut)))
	var s := 0.0
	for i in n:
		s += b[i]
	return s / float(n)


static func mean(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += x
	return s / float(a.size())


## Records until n ticks (or n pictures) are in.
func _sample(n: int, frames: bool = false) -> void:
	s_nodes.clear()
	s_engine.clear()
	s_frame.clear()
	rec = true
	var guard := Time.get_ticks_msec() + 60000
	while (s_frame.size() if frames else s_nodes.size()) < n and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	rec = false


# =============================================================================================== micro
## What is one tick of a player who stands still made of? Each piece many times in a row, at four places.
func _micro() -> void:
	var places: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	var n := 300
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for pl: Array in places:
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(2.5)
		await get_tree().physics_frame
		var out: PackedStringArray = []
		for round_i in 3:
			await get_tree().physics_frame
			var keep_clock: float = player._tx_clock
			var keep_send: float = player._send_t
			var t0 := Time.get_ticks_usec()
			for i in n:
				player._local_physics(dt)
			var whole := float(Time.get_ticks_usec() - t0) / float(n)
			player._tx_clock = keep_clock
			player._send_t = keep_send
			t0 = Time.get_ticks_usec()
			for i in n:
				player.move_and_slide()
			var slide := float(Time.get_ticks_usec() - t0) / float(n)
			var par := PhysicsTestMotionParameters3D.new()
			par.from = player.global_transform
			par.motion = Vector3.ZERO
			par.margin = player.safe_margin
			par.recovery_as_collision = true
			par.max_collisions = 6
			var res := PhysicsTestMotionResult3D.new()
			t0 = Time.get_ticks_usec()
			for i in n:
				PhysicsServer3D.body_test_motion(player.get_rid(), par, res)
			var test := float(Time.get_ticks_usec() - t0) / float(n)
			t0 = Time.get_ticks_usec()
			for i in n:
				player.rotation.y = player.rotation.y
			var turn := float(Time.get_ticks_usec() - t0) / float(n)
			t0 = Time.get_ticks_usec()
			for i in n:
				player.global_position = player.global_position
			var put := float(Time.get_ticks_usec() - t0) / float(n)
			t0 = Time.get_ticks_usec()
			for i in n:
				player._send_state(0.0)
			var send := float(Time.get_ticks_usec() - t0) / float(n)
			t0 = Time.get_ticks_usec()
			for i in n:
				Input.get_vector("move_left", "move_right", "move_forward", "move_back")
				Input.is_action_just_pressed("jump")
				Input.is_action_pressed("sprint")
				Input.get_vector("look_left", "look_right", "look_up", "look_down")
				Input.is_action_pressed("throw")
			var inp := float(Time.get_ticks_usec() - t0) / float(n)
			out.append("whole tick %.0f, of it: move_and_slide %.0f (one test of the surroundings %.0f), turning the body %.1f, placing the body %.1f, network send check %.1f, reading the keys %.1f" % [whole, slide, test, turn, put, send, inp])
		var kids := 0
		var stack: Array[Node] = [player]
		while not stack.is_empty():
			var k: Node = stack.pop_back()
			kids += 1
			for c: Node in k.get_children():
				stack.append(c)
		print("[pp] micro %s (millionths of a second per call; player has %d nodes, on floor %s, mask %d): %s" % [pl[0], kids, player.is_on_floor(), player.collision_mask, " || ".join(out)])
		# every other script that works per tick: its tick called 100 times in a row (best of 3 rounds)
		var gr := PerfProbe.groups(get_tree().root, true)
		var rows: Array = []
		var sum := 0.0
		for key: String in gr:
			if key.begins_with("inner:") or key.ends_with("phys_check.gd") or key.ends_with("player.gd") or key.ends_with("vehicle.gd") or key.contains("traffic"):
				continue
			var nodes: Array = gr[key]
			var best := INF
			for r in 3:
				var t1 := Time.get_ticks_usec()
				for i in 100:
					for nd: Variant in nodes:
						(nd as Node).call("_physics_process", dt)
				best = minf(best, float(Time.get_ticks_usec() - t1) / 100.0)
				await get_tree().physics_frame
			rows.append([best, key, nodes.size()])
			sum += best
		rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
		var txt: PackedStringArray = []
		for row: Array in rows:
			txt.append("%s x%d %.1f" % [String(row[1]).get_file(), row[2], row[0]])
		print("[pp] micro %s other scripts per tick, called directly (millionths of a second, sum %.0f): %s" % [pl[0], sum, ", ".join(txt)])
		var bear := world.get_node_or_null("CombatBear")
		if bear == null:
			bear = get_tree().root.find_child("CombatBear", true, false)
		if bear:
			# the bear before this job did its thinking and all its moving parts on every tick
			var best_old := INF
			var best_new := INF
			for r in 3:
				var t2 := Time.get_ticks_usec()
				for i in 100:
					bear.call("_host_tick", dt)
					(bear as Node3D).rotation.y = float(bear.get("_yaw"))
					bear.call("_animate", dt)
				best_old = minf(best_old, float(Time.get_ticks_usec() - t2) / 100.0)
				t2 = Time.get_ticks_usec()
				for i in 100:
					bear.call("_physics_process", dt)
				best_new = minf(best_new, float(Time.get_ticks_usec() - t2) / 100.0)
				await get_tree().physics_frame
			print("[pp] micro %s bear tick called directly: the old way (think + turn + all moving parts) %.1f, now while awake %.1f millionths of a second" % [pl[0], best_old, best_new])
		print("[pp] micro %s bear: %s" % [pl[0], "works every tick" if bear and bear.is_physics_processing() else ("idle" if bear else "none")])


# =============================================================================================== cost
func _cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var root: Node = get_tree().root
	var places: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	var only := OS.get_environment("BHR_PROF_PLACES").split(",", false)
	for pl: Array in places:
		if not only.is_empty() and not only.has(String(pl[0])):
			continue
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(6.0)
		var cars := get_tree().get_nodes_in_group("vehicles")
		var awake := 0
		var bodies := 0
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c: Node in n.get_children():
				stack.append(c)
			if n is RigidBody3D:
				bodies += 1
				if not (n as RigidBody3D).sleeping and not (n as RigidBody3D).freeze:
					awake += 1
		var slow: PackedStringArray = []
		for c in cars:
			var v := c as Vehicle
			if not v.resting:
				slow.append("%s %.3f m/s %.3f rad/s" % [v.name, v.linear_velocity.length(), v.angular_velocity.length()])
		print("[pp] cost %s: %d cars, %d resting, %d of %d loose bodies awake | not resting: %s" % [pl[0], cars.size(), Vehicle.rest_count, awake, bodies, ", ".join(slow)])
		var f0 := Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		await _sample(720)
		var secs := float(Time.get_ticks_usec() - t0) / 1e6
		var fr := float(Engine.get_process_frames() - f0)
		print("[pp] cost %s: per tick nodes %.3f ms (plain mean %.3f), engine %.3f ms (plain mean %.3f) | per picture node frame work %.2f ms | %.1f pictures a second, %.2f ticks per picture, %d ticks" % [
			pl[0], tmean(s_nodes), mean(s_nodes), tmean(s_engine), mean(s_engine), tmean(s_frame), fr / secs, float(s_nodes.size()) / maxf(fr, 1.0), s_nodes.size()])
		# script by script: on / off / on / off ... inside this one run
		for physics: bool in [true, false]:
			var gr := PerfProbe.groups(root, physics)
			var rows: Array = []
			for key: String in gr:
				if not physics and not (key.ends_with("vehicle.gd") or key.ends_with("player.gd") or key.ends_with("combat_bear.gd")):
					continue   # per-picture work is another helper's job; only my own scripts are timed here
				if key.begins_with("inner:") or key.ends_with("phys_check.gd"):
					continue   # the measuring nodes themselves
				var nodes: Array = gr[key]
				var a_on: PackedFloat32Array = []
				var a_off: PackedFloat32Array = []
				for r in 4:
					await _skip(physics)
					await _sample(60 if physics else 24, not physics)
					a_on.append_array(s_nodes if physics else s_frame)
					PerfProbe.set_group(nodes, physics, false)
					await _skip(physics)
					await _sample(60 if physics else 24, not physics)
					a_off.append_array(s_nodes if physics else s_frame)
					PerfProbe.set_group(nodes, physics, true)
				rows.append([tmean(a_on) - tmean(a_off), key, nodes.size()])
			rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			for row: Array in rows:
				print("[pp] cost %s %s %7.3f ms per %s  x%-4d %s" % [pl[0], "tick " if physics else "frame", row[0], "tick" if physics else "picture", row[2], row[1]])
		# the engine's own part: what do the loose bodies and the watching areas cost per tick?
		for what: String in ["areas", "loose bodies", "bodies moved by hand"]:
			var undo: Array = []
			var a_on: PackedFloat32Array = []
			var a_off: PackedFloat32Array = []
			for r in 3:
				await _skip(true)
				await _sample(60)
				a_on.append_array(s_engine)
				stack = [root]
				while not stack.is_empty():
					var n: Node = stack.pop_back()
					for c: Node in n.get_children():
						stack.append(c)
					if what == "areas" and n is Area3D and (n as Area3D).monitoring:
						(n as Area3D).monitoring = false
						undo.append(func() -> void: (n as Area3D).monitoring = true)
					elif what == "loose bodies" and n is RigidBody3D and not (n as RigidBody3D).freeze and not (n as RigidBody3D).sleeping:
						(n as RigidBody3D).freeze = true
						undo.append(func() -> void: (n as RigidBody3D).freeze = false)
					elif what == "bodies moved by hand" and n is AnimatableBody3D:
						# taken out of the physics world for a moment (their scripts go on moving them)
						var rid := (n as AnimatableBody3D).get_rid()
						var sp := PhysicsServer3D.body_get_space(rid)
						if sp.is_valid():
							PhysicsServer3D.body_set_space(rid, RID())
							undo.append(func() -> void: PhysicsServer3D.body_set_space(rid, sp))
				await _skip(true)
				await _sample(60)
				a_off.append_array(s_engine)
				for u: Callable in undo:
					u.call()
				if r < 2:
					undo.clear()
			print("[pp] cost %s engine %7.3f ms per tick for %s (%d switched)" % [pl[0], tmean(a_on) - tmean(a_off), what, undo.size()])
		# the physics engine itself: how much of the engine part is its own step, and what is it busy with?
		var e_on: PackedFloat32Array = []
		var e_off: PackedFloat32Array = []
		var act := PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS)
		var pairs := PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS)
		var isl := PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ISLAND_COUNT)
		for r in 3:
			await _skip(true)
			await _sample(60)
			e_on.append_array(s_engine)
			PhysicsServer3D.set_active(false)
			await _skip(true)
			await _sample(60)
			e_off.append_array(s_engine)
			PhysicsServer3D.set_active(true)
		var kinds := {}
		stack = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c: Node in n.get_children():
				stack.append(c)
			if n is CollisionObject3D:
				var k := n.get_class()
				if n is Area3D:
					k += " watching" if (n as Area3D).monitoring else " not watching"
				elif n is RigidBody3D:
					k += " frozen" if (n as RigidBody3D).freeze else (" asleep" if (n as RigidBody3D).sleeping else " awake")
				kinds[k] = int(kinds.get(k, 0)) + 1
		print("[pp] cost %s engine: %.3f ms per tick while the physics engine steps, %.3f ms with it switched off | it says: %d active bodies, %d touching pairs, %d islands | in the world: %s" % [
			pl[0], tmean(e_on), tmean(e_off), act, pairs, isl, str(kinds)])
		await _wait(1.0)


func _skip(physics: bool) -> void:
	if physics:
		await _ticks(6)
	else:
		for i in 3:
			await get_tree().process_frame


func _put_ground(x: float, z: float) -> void:
	var at := Vector3(x, MapBuilder.height(x, z) + 3.0, z)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 30.0, 0), at - Vector3(0, 40.0, 0))
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at.y = (hit.position as Vector3).y
	player.global_position = at + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await _wait(0.4)


# =============================================================================================== rest
const FLOOR_Y := VehicleLab.ORIGIN.y

func _physics_process(delta: float) -> void:
	for m: Array in _movers:
		if float(m[2]) > 0.0:
			m[2] = float(m[2]) - delta
			(m[0] as Node3D).global_position += (m[1] as Vector3) * delta
	if not _w_on:
		return
	_w_tick += 1
	for i in lab.cars.size():
		var c: Vehicle = lab.cars[i]
		var d: Dictionary = _w[i]
		d.dev = maxf(float(d.dev), c.global_position.distance_to(d.ref))
		d.v = maxf(float(d.v), c.linear_velocity.length())
		if not c.resting and int(d.woke) < 0:
			d.woke = _w_tick
		if c.resting and int(d.rest_tick) < 0:
			d.rest_tick = _w_tick


## Starts watching every test car from now: how far it gets from where it is, top speed, first tick awake / resting.
func _watch() -> void:
	_w.clear()
	for c in lab.cars:
		_w.append({"ref": (c as Vehicle).global_position, "dev": 0.0, "v": 0.0, "woke": -1, "rest_tick": -1})
	_w_tick = 0
	_w_on = true


## Waits until all the given cars rest (or the time is up). Returns the seconds it took.
func _until_rest(idx: Array, max_s: float) -> float:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_s:
		var all := true
		for i: int in idx:
			if not (lab.cars[i] as Vehicle).resting:
				all = false
		if all:
			break
		await _ticks(4)
	return float(Time.get_ticks_msec() - t0) / 1000.0


func _all() -> Array:
	return range(lab.cars.size())


func _names(idx: Array, f: Callable) -> String:
	var out: PackedStringArray = []
	for i: int in idx:
		out.append("%s %s" % [(lab.cars[i] as Vehicle).vtype, f.call(i)])
	return ", ".join(out)


func _box_body(body: PhysicsBody3D, size: Vector3, pos: Vector3, col: Color) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.mat(col, 0.0)
	body.add_child(mi)
	body.position = pos   # the lab itself sits at the world origin
	lab.add_child(body)


func _rest() -> void:
	lab.build()
	lab.spawn_cars()
	if lab.main and lab.main.has_method("_attach_fx"):
		lab.main.call("_attach_fx", lab.cam)
	lab.cam.current = true
	lab.cam.fov = 35.0
	var n := lab.cars.size()
	var all := _all()
	# ---- A: how long until a freshly put down car rests, and how high it then stands
	_watch()
	var took := await _until_rest(all, 10.0)
	var ride: Array = []
	for c in lab.cars:
		ride.append((c as Vehicle).global_position.y - FLOOR_Y)
	print("[pp] rest A height above the ground (m): ", _names(all, func(i: int) -> String: return "%.4f" % float(ride[i])))
	print("[pp] rest A seconds until rest: ", _names(all, func(i: int) -> String: return "%.2f" % (float(_w[i].rest_tick) / float(Engine.physics_ticks_per_second)) if int(_w[i].rest_tick) >= 0 else "never (%.3f m/s)" % (lab.cars[i] as Vehicle).linear_velocity.length()))
	if Vehicle.rest_off:
		print("[pp] rest is switched off (--norest): heights only")
		await _pictures("norest")
		return
	_say(_rest_n() == n, "A: all %d cars rest within %.1f s of being put down (%d rest)" % [n, took, _rest_n()])
	# ---- B: resting cars do nothing and stay exactly where they are
	var pose: Array = []
	for c in lab.cars:
		pose.append((c as Vehicle).global_transform)
	_watch()
	await _wait(5.0)
	var moved := 0
	var busy := 0
	for i in n:
		var c: Vehicle = lab.cars[i]
		if c.global_transform != pose[i]:
			moved += 1
		if c.is_physics_processing() or c.is_processing() or not c.sleeping or not c.resting:
			busy += 1
	_say(moved == 0 and busy == 0, "B: 5 s of rest: %d cars moved (must be 0), %d still working per tick or per picture (must be 0)" % [moved, busy])
	await _pictures("rest")
	# ---- C: a pedal wakes it; it must not jump, and must come to rest again in the same place
	_watch()
	lab._input_all({"t": 0.0})
	await _ticks(2)
	var woke_now := 0
	for c in lab.cars:
		if not (c as Vehicle).resting and (c as Vehicle).is_physics_processing():
			woke_now += 1
	await _wait(2.0)
	_say(woke_now == n, "C: a test pedal wakes a resting car at once (%d of %d)" % [woke_now, n])
	var worst := 0.0
	var worst_v := 0.0
	for d: Dictionary in _w:
		worst = maxf(worst, float(d.dev))
		worst_v = maxf(worst_v, float(d.v))
	_say(worst < 0.003, "C: jump on waking: worst %.2f mm, top speed %.4f m/s (limit 3 mm) | %s" % [worst * 1000.0, worst_v, _names(all, func(i: int) -> String: return "%.2fmm" % (float(_w[i].dev) * 1000.0))])
	lab._input_all({})
	took = await _until_rest(all, 8.0)
	var creep := 0.0
	for i in n:
		creep = maxf(creep, (lab.cars[i] as Vehicle).global_position.distance_to((pose[i] as Transform3D).origin))
	_say(_rest_n() == n and creep < 0.003, "C: back at rest after %.1f s, %d of %d; worst creep between the two rests %.2f mm (limit 3 mm)" % [took, _rest_n(), n, creep * 1000.0])
	# ---- D: a push (impulse) wakes it
	_watch()
	for c in lab.cars:
		(c as Vehicle).apply_central_impulse(Vector3((c as Vehicle).mass * 0.6, 0, 0))
	await _wait(0.5)
	var woke := 0
	for d: Dictionary in _w:
		if int(d.woke) >= 0 and int(d.woke) <= 3:
			woke += 1
	_say(woke == n, "D: a push wakes it within 3 ticks (%d of %d) | first tick awake: %s" % [woke, n, _names(all, func(i: int) -> String: return str(_w[i].woke))])
	await _until_rest(all, 10.0)
	# ---- E: a loose box thrown at it wakes it
	var boxes: Array = []
	_watch()
	for i in n:
		var c: Vehicle = lab.cars[i]
		var b := RigidBody3D.new()
		b.mass = 60.0
		b.collision_layer = 1
		b.collision_mask = 1 | 4
		_box_body(b, Vector3(0.6, 0.6, 0.6), c.global_position + Vector3(4.0, 0.5, 0), Color(0.8, 0.5, 0.2))
		b.linear_velocity = Vector3(-9.0, 0, 0)
		boxes.append(b)
	await _wait(1.5)
	woke = 0
	for d: Dictionary in _w:
		if int(d.woke) >= 0:
			woke += 1
	_say(woke == n, "E: a 60 kg box thrown at it wakes it (%d of %d), moved it up to %s" % [woke, n, _names([0, 3, 4], func(i: int) -> String: return "%.0fmm" % (float(_w[i].dev) * 1000.0))])
	for b: Node in boxes:
		b.queue_free()
	await _until_rest(all, 10.0)
	# ---- F: a real snowball
	_watch()
	for i in n:
		var c: Vehicle = lab.cars[i]
		var sb: RigidBody3D = (load("res://scenes/player/snowball.gd") as GDScript).new()
		lab.add_child(sb)
		sb.global_position = c.global_position + Vector3(3.0, 0.9, 0)
		sb.linear_velocity = Vector3(-18.0, 0.6, 0)
	await _wait(1.5)
	woke = 0
	for d: Dictionary in _w:
		if int(d.woke) >= 0:
			woke += 1
	print("[pp] NOTE F: a snowball (0.3 kg, 18 m/s) woke %d of %d resting cars; it moved them at most %.2f mm" % [woke, n, _worst_dev() * 1000.0])
	await _until_rest(all, 10.0)
	# ---- G: something that moves by script (like a traffic car) pushes into it
	var pushers: Array = []
	_watch()
	for i: int in [0, 3, 4]:
		var c: Vehicle = lab.cars[i]
		var ab := AnimatableBody3D.new()
		ab.collision_layer = 1
		ab.collision_mask = 0
		_box_body(ab, Vector3(1.0, 1.0, 2.0), c.global_position + Vector3(3.0, 0.6, 0), Color(0.3, 0.5, 0.8))
		pushers.append(ab)
	await _ticks(3)
	for ab: AnimatableBody3D in pushers:
		_movers.append([ab, Vector3(-1.5, 0, 0), 2.0])
	await _wait(2.3)
	_say(int(_w[0].woke) >= 0 and int(_w[3].woke) >= 0 and int(_w[4].woke) >= 0 and float(_w[0].dev) > 0.3,
			"G: a body moved by script pushes a resting car away: %s" % _names([0, 3, 4], func(i: int) -> String: return "woke %s, pushed %.2f m" % [int(_w[i].woke) >= 0, float(_w[i].dev)]))
	_movers.clear()
	for b: Node in pushers:
		b.queue_free()
	await _until_rest(all, 10.0)
	# ---- H: put somewhere else by hand (tow, garage, reset): awake at once, lands, rests at the same height
	for i in n:
		var c: Vehicle = lab.cars[i]
		c.global_transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(lab._lane_x(i), FLOOR_Y + float(ride[i]) + 0.4, VehicleLab.ORIGIN.z - 15.0))
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
		c.upside_t = 0.0
	await _ticks(1)
	woke = 0
	for c in lab.cars:
		if not (c as Vehicle).resting and not (c as Vehicle).sleeping:
			woke += 1
	_say(woke == n, "H: put somewhere else by hand: awake one tick later (%d of %d)" % [woke, n])
	await _wait(0.5)
	took = 0.5 + await _until_rest(all, 10.0)
	var off := 0.0
	for i in n:
		off = maxf(off, absf((lab.cars[i] as Vehicle).global_position.y - FLOOR_Y - float(ride[i])))
	_say(_rest_n() == n and off < 0.003, "H: landed and at rest again after %.1f s (%d of %d); height differs from the first rest by at most %.2f mm" % [took, _rest_n(), n, off * 1000.0])
	# ---- I: the ground under it goes away
	var deck := StaticBody3D.new()
	deck.collision_layer = 1
	_box_body(deck, Vector3(LANE3, 0.4, 8.0), Vector3(lab._lane_x(1), FLOOR_Y + 1.5, VehicleLab.ORIGIN.z - 40.0), Color(0.5, 0.5, 0.55))
	for i: int in [0, 1, 2]:
		_place(i, Vector3(lab._lane_x(i), FLOOR_Y + 1.7 + float(ride[i]) + 0.1, VehicleLab.ORIGIN.z - 40.0))
	await _wait(0.5)
	await _until_rest([0, 1, 2], 10.0)
	var on_deck := (lab.cars[1] as Vehicle).global_position.y - FLOOR_Y
	var deck_rest := (lab.cars[0] as Vehicle).resting and (lab.cars[1] as Vehicle).resting and (lab.cars[2] as Vehicle).resting
	_watch()
	deck.queue_free()
	await _wait(2.5)
	var fell := 0
	for i: int in [0, 1, 2]:
		if int(_w[i].woke) >= 0 and (lab.cars[i] as Vehicle).global_position.y - FLOOR_Y < float(ride[i]) + 0.05:
			fell += 1
	_say(deck_rest and fell == 3, "I: ground taken away under 3 resting cars (they stood at %.2f m): %d fell to the floor; awake after %s ticks" % [on_deck, fell, _names([0, 1, 2], func(i: int) -> String: return str(_w[i].woke))])
	await _until_rest(all, 10.0)
	# ---- J: ground that moves by script (a lift, a bridge): the car wakes when it starts to move
	var lift := AnimatableBody3D.new()
	lift.collision_layer = 1
	lift.collision_mask = 0
	_box_body(lift, Vector3(LANE3, 0.4, 8.0), Vector3(lab._lane_x(6), FLOOR_Y + 1.5, VehicleLab.ORIGIN.z - 40.0), Color(0.45, 0.55, 0.5))
	for i: int in [5, 6, 7]:
		_place(i, Vector3(lab._lane_x(i), FLOOR_Y + 1.7 + float(ride[i]) + 0.1, VehicleLab.ORIGIN.z - 40.0))
	await _wait(0.5)
	await _until_rest([5, 6, 7], 10.0)
	var lift_rest := (lab.cars[5] as Vehicle).resting and (lab.cars[6] as Vehicle).resting and (lab.cars[7] as Vehicle).resting
	var y_before: Array = [0.0, 0.0, 0.0]
	for k in 3:
		y_before[k] = (lab.cars[5 + k] as Vehicle).global_position.y
	_watch()
	_movers.append([lift, Vector3(0, 0.5, 0), 1.2])
	await _wait(1.5)
	await _until_rest([5, 6, 7], 10.0)
	var rose := 0
	for k in 3:
		if absf((lab.cars[5 + k] as Vehicle).global_position.y - float(y_before[k]) - 0.6) < 0.02:
			rose += 1
	_say(lift_rest and rose == 3, "J: resting cars on a lift that starts to move (0.6 m up): %d of 3 rode up with it and rest again; awake after %s ticks" % [rose, _names([5, 6, 7], func(i: int) -> String: return str(_w[i].woke))])
	_movers.clear()
	lift.queue_free()
	await _wait(2.0)
	await _until_rest(all, 10.0)
	# ---- K: on its roof: rests there, the flip-back offer stays, flip-back works
	for i: int in [2, 4, 8]:
		var c: Vehicle = lab.cars[i]
		c.global_transform = Transform3D(Basis(Vector3.FORWARD, PI), Vector3(lab._lane_x(i), FLOOR_Y + 2.2, VehicleLab.ORIGIN.z - 60.0))
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
	await _wait(1.0)
	took = 1.0 + await _until_rest([2, 4, 8], 12.0)
	var roof_ok := 0
	for i: int in [2, 4, 8]:
		var c: Vehicle = lab.cars[i]
		if c.resting and c.upside_t > 1.5 and c.global_transform.basis.y.dot(Vector3.UP) < 0.0:
			roof_ok += 1
	print("[pp] NOTE K: on the roof: %s" % _names([2, 4, 8], func(i: int) -> String: return "rests=%s offer=%s up=%.2f v=%.3f" % [(lab.cars[i] as Vehicle).resting, (lab.cars[i] as Vehicle).upside_t > 1.5, (lab.cars[i] as Vehicle).global_transform.basis.y.dot(Vector3.UP), (lab.cars[i] as Vehicle).linear_velocity.length()]))
	for i: int in [2, 4, 8]:
		(lab.cars[i] as Vehicle)._flip_back()
	await _wait(0.5)
	await _until_rest([2, 4, 8], 10.0)
	var up_ok := 0
	for i: int in [2, 4, 8]:
		var c: Vehicle = lab.cars[i]
		if c.resting and c.global_transform.basis.y.dot(Vector3.UP) > 0.95:
			up_ok += 1
	_say(up_ok == 3, "K: cars on their roof (%d of 3 rested there with the flip offer on, after %.1f s): after flip-back %d of 3 stand on their wheels and rest" % [roof_ok, took, up_ok])
	# ---- L: a car on top of another car
	_place(9, Vector3(lab._lane_x(10), FLOOR_Y + 2.6, VehicleLab.ORIGIN.z))
	_place(10, Vector3(lab._lane_x(10), FLOOR_Y + float(ride[10]) + 0.1, VehicleLab.ORIGIN.z))
	await _wait(6.0)
	var top: Vehicle = lab.cars[9]
	var low: Vehicle = lab.cars[10]
	print("[pp] NOTE L: car dropped on a car, 6 s later: upper %s rests=%s y=%.2f v=%.3f | lower %s rests=%s v=%.3f" % [top.vtype, top.resting, top.global_position.y - FLOOR_Y, top.linear_velocity.length(), low.vtype, low.resting, low.linear_velocity.length()])
	# the lower one drives away: the upper one must come down
	_watch()
	low.test_input = {"t": 1.0}
	await _wait(3.0)
	low.test_input = {}
	await _wait(2.0)
	_say(top.global_position.y - FLOOR_Y < float(ride[9]) + 0.3, "L: the lower car drives away: the upper one comes down (now %.2f m above the ground, resting=%s)" % [top.global_position.y - FLOOR_Y, top.resting])
	await _until_rest(all, 10.0)
	# ---- M: parked on a slope (10 degrees and 20 degrees)
	for deg: float in [10.0, 20.0]:
		var ramp := StaticBody3D.new()
		ramp.collision_layer = 1
		ramp.set_meta("surface", "asphalt")
		_box_body(ramp, Vector3(LANE3 + LANE3, 0.5, 40.0), Vector3(lab._lane_x(13) + 20.0, FLOOR_Y + 8.0, VehicleLab.ORIGIN.z - 100.0), Color(0.4, 0.42, 0.45))
		ramp.rotation = Vector3(deg_to_rad(deg), 0, 0)
		var on_ramp: Array = [11, 12, 13, 14, 15]
		for i: int in on_ramp:
			var c: Vehicle = lab.cars[i]
			var local := Vector3(lab._lane_x(i) + 20.0 - ramp.global_position.x, 0.25 + float(ride[i]) + 0.15, 0.0)
			c.global_transform = Transform3D(ramp.global_transform.basis, ramp.global_transform * local)
			c.linear_velocity = Vector3.ZERO
			c.angular_velocity = Vector3.ZERO
		await _wait(0.3)
		_watch()
		took = await _until_rest(on_ramp, 12.0)
		var slid := _names(on_ramp, func(i: int) -> String: return "%.0fmm in %.1fs%s" % [float(_w[i].dev) * 1000.0, float(_w[i].rest_tick) / float(Engine.physics_ticks_per_second), "" if (lab.cars[i] as Vehicle).resting else " NOT RESTING v=%.3f" % (lab.cars[i] as Vehicle).linear_velocity.length()])
		var p0: Array = []
		for i: int in on_ramp:
			p0.append((lab.cars[i] as Vehicle).global_position)
		await _wait(4.0)
		var held := 0.0
		for k in on_ramp.size():
			held = maxf(held, (lab.cars[on_ramp[k]] as Vehicle).global_position.distance_to(p0[k]))
		var resting_n := 0
		for i: int in on_ramp:
			if (lab.cars[i] as Vehicle).resting:
				resting_n += 1
		_say(resting_n == on_ramp.size() and held == 0.0, "M: %d degree slope: %d of %d rest; moved until rest: %s; moved in 4 s of rest: %.3f mm" % [int(deg), resting_n, on_ramp.size(), slid, held * 1000.0])
		# wake by pedal and let it rest again: how far does it creep down the hill per wake?
		for i: int in on_ramp:
			(lab.cars[i] as Vehicle).test_input = {"t": 0.0}
		await _wait(1.5)
		for i: int in on_ramp:
			(lab.cars[i] as Vehicle).test_input = {}
		await _until_rest(on_ramp, 10.0)
		var hill_creep := 0.0
		for k in on_ramp.size():
			hill_creep = maxf(hill_creep, (lab.cars[on_ramp[k]] as Vehicle).global_position.distance_to(p0[k]))
		_say(hill_creep < 0.01, "M: %d degree slope: woken and resting again: crept at most %.1f mm (limit 10 mm)" % [int(deg), hill_creep * 1000.0])
		if deg == 10.0:
			lab.cam.global_position = ramp.global_position + Vector3(-34.0, 3.0, 0.0)
			lab.cam.look_at(ramp.global_position + Vector3(0, 1.0, 0))
			await _wait(0.3)
			save.call("pp_slope")
		ramp.queue_free()
		await _wait(1.5)
	_w_on = false


const LANE3 := VehicleLab.LANE * 3.0


func _rest_n() -> int:
	var k := 0
	for c in lab.cars:
		if (c as Vehicle).resting:
			k += 1
	return k


func _worst_dev() -> float:
	var w := 0.0
	for d: Dictionary in _w:
		w = maxf(w, float(d.dev))
	return w


func _place(i: int, pos: Vector3) -> void:
	var c: Vehicle = lab.cars[i]
	c.global_transform = Transform3D(Basis.IDENTITY, pos)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO


## One side-on picture of every test car where it stands.
func _pictures(tag: String) -> void:
	for i in lab.cars.size():
		var c: Vehicle = lab.cars[i]
		lab.cam.global_position = c.global_position + Vector3(7.5, 0.6, 0.0)
		lab.cam.look_at(c.global_position + Vector3(0, 0.5, 0))
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		save.call("pp_%s_%s" % [tag, c.vtype])


# =============================================================================================== tick
## The same driving and walking checks at any tick rate (--ticks 60 --shot vtyre_pptick). Everything is timed
## in game ticks (never in clock time), so runs at 120, 90 and 60 ticks a second can be laid side by side.
class FakeBot extends Node:
	var move_input := Vector2.ZERO
	var want_jump := false
	var want_sprint := false
	var want_yaw := 0.0
	var want_throw := false


var _ride: Array = []   # per car: how high it stands above the lab floor when it rests


func _secs(t: float) -> int:
	return int(round(t * float(Engine.physics_ticks_per_second)))


func _tline(test: String, who: String, txt: String) -> void:
	print("[pp] tick %d %s %s %s" % [Engine.physics_ticks_per_second, test, who, txt])


func _car(i: int) -> Vehicle:
	return lab.cars[i] as Vehicle


func _in(t: float, s: float = 0.0, hb: bool = false, b: float = 0.0, parked: bool = false) -> void:
	var d := {}
	if t != 0.0:
		d["t"] = t
	if s != 0.0:
		d["s"] = s
	if b != 0.0:
		d["b"] = b
	if hb:
		d["hb"] = true
	if d.is_empty() and not parked:
		d["t"] = 0.0   # somebody sits at the wheel and touches nothing (an empty input means parked: brake on)
	lab._input_all(d)


## Puts a lab car on its wheels (no drop) at a place on its lane, rolling at a given speed.
func _set_car(i: int, dz: float, back: bool, speed: float, lift: float = 0.03) -> void:
	var c := _car(i)
	var xf: Transform3D = lab._start_xf(i, dz, back)
	xf.origin.y = VehicleLab.ORIGIN.y + float(_ride[i]) + lift
	c.global_transform = xf
	c.linear_velocity = -xf.basis.z * speed
	c.angular_velocity = Vector3.ZERO
	c.sleeping = false


func _tick() -> void:
	lab.build()
	lab.spawn_cars()
	if lab.main and lab.main.has_method("_attach_fx"):
		lab.main.call("_attach_fx", lab.cam)
	lab.cam.current = true
	lab.cam.fov = 35.0
	await _ticks(_secs(1.0))
	var n: int = lab.cars.size()
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var gy := VehicleLab.ORIGIN.y
	var gz := VehicleLab.ORIGIN.z
	var names: Array = VehicleLab.TYPES
	var a0: Array = []
	var a1: Array = []
	var a2: Array = []
	var a3: Array = []
	var a4: Array = []
	var p0: Array = []
	for arr: Array in [a0, a1, a2, a3, a4, p0, _ride]:
		arr.resize(n)
	# ---- dropped from 1.2 m, nobody at the wheel: ride height and the time until the car rests
	_in(0.0, 0.0, false, 0.0, true)
	for i in n:
		lab._teleport(i, 0.0, false, 0.0)
		a0[i] = -1.0
	for k in _secs(5.0):
		await get_tree().physics_frame
		for i in n:
			if float(a0[i]) < 0.0 and _car(i).resting:
				a0[i] = float(k + 1) * dt
	for i in n:
		_ride[i] = _car(i).global_position.y - gy
		_tline("height", names[i], "y=%.4f rests_after=%.3f" % [_ride[i], a0[i]])
	# ---- launch: 8 s flat out from standing (it starts from rest: the pedal must wake it)
	var vm: Array = []
	for i in n:
		p0[i] = _car(i).global_position
		a0[i] = -1.0
		a1[i] = -1.0
		vm.append([])
	var marks := [_secs(1.0), _secs(2.0), _secs(3.0), _secs(5.0), _secs(8.0)]
	_in(1.0)
	for k in _secs(8.0):
		await get_tree().physics_frame
		var t := float(k + 1) * dt
		for i in n:
			var kmh := _car(i).linear_velocity.length() * 3.6
			if float(a0[i]) < 0.0 and kmh >= 50.0:
				a0[i] = t
			if float(a1[i]) < 0.0 and kmh >= 100.0:
				a1[i] = t
			if marks.has(k + 1):
				(vm[i] as Array).append("%.2f" % kmh)
	for i in n:
		var d: Vector3 = _car(i).global_position - (p0[i] as Vector3)
		_tline("launch", names[i], "t50=%.3f t100=%.3f kmh1=%s kmh2=%s kmh3=%s kmh5=%s kmh8=%s dist=%.2f side=%.3f" % [
			a0[i], a1[i], vm[i][0], vm[i][1], vm[i][2], vm[i][3], vm[i][4], -d.z, d.x])
	# ---- top speed: put down at 95 % of it, 5 s flat out
	_in(0.0)
	await _ticks(_secs(0.2))
	for i in n:
		_set_car(i, 20.0, false, float(Defs.VEHICLES[names[i]].top_speed) * 0.95)
	_in(1.0)
	await _ticks(_secs(5.0))
	for i in n:
		_tline("top", names[i], "kmh=%.2f def_kmh=%.1f" % [_car(i).linear_velocity.length() * 3.6, float(Defs.VEHICLES[names[i]].top_speed) * 3.6])
	# ---- brakes: from 108 km/h (or from top speed if the car is slower) to a stop
	_in(0.0)
	await _ticks(_secs(0.2))
	for i in n:
		var v := minf(30.0, float(Defs.VEHICLES[names[i]].top_speed))
		_set_car(i, 0.0, false, v)
		p0[i] = _car(i).global_position
		a0[i] = -1.0
		a1[i] = 0.0
		a2[i] = v * 3.6
	_in(0.0, 0.0, false, 1.0)
	for k in _secs(7.0):
		await get_tree().physics_frame
		for i in n:
			if float(a0[i]) >= 0.0:
				continue
			var c := _car(i)
			if c.linear_velocity.dot(-c.global_transform.basis.z) <= 0.1:
				a0[i] = float(k + 1) * dt
				a1[i] = c.global_position.distance_to(p0[i])
	for i in n:
		_tline("brake", names[i], "from_kmh=%.1f stop_time=%.3f stop_dist=%.3f" % [a2[i], a0[i], a1[i]])
	# ---- full-lock turn at speed
	_in(0.0)
	await _ticks(_secs(0.3))
	for i in n:
		_set_car(i, -20.0, false, 0.0)
	_in(1.0)
	await _ticks(_secs(4.0))
	for i in n:
		a0[i] = 0.0
		a1[i] = 0.0
		a2[i] = 0.0
		p0[i] = _car(i).global_position
	_in(1.0, 1.0)
	var total := _secs(4.0)
	var last_n := _secs(1.0)
	for k in total:
		await get_tree().physics_frame
		for i in n:
			var c := _car(i)
			a0[i] = float(a0[i]) + c.angular_velocity.y * dt
			a1[i] = maxf(float(a1[i]), c.drift_amount)
			if k >= total - last_n:
				a2[i] = float(a2[i]) + absf(c.angular_velocity.y) / float(last_n)
	for i in n:
		var d: Vector3 = _car(i).global_position - (p0[i] as Vector3)
		_tline("turn", names[i], "speed_kmh=%.2f yaw_rate=%.3f heading_deg=%.1f max_drift=%.3f dx=%.2f dz=%.2f" % [
			_car(i).linear_velocity.length() * 3.6, a2[i], rad_to_deg(absf(float(a0[i]))), a1[i], d.x, d.z])
	# ---- swerve: left, right, straight (how quickly it answers the wheel)
	_in(0.0)
	await _ticks(_secs(0.3))
	for i in n:
		_set_car(i, -20.0, false, 0.0)
	_in(1.0)
	await _ticks(_secs(3.0))
	for i in n:
		a0[i] = 0.0
		a1[i] = 0.0
		a2[i] = 0.0
		p0[i] = _car(i).global_position
	for ph: Array in [[0.4, 1.0], [0.4, -1.0], [1.2, 0.0]]:
		_in(1.0, float(ph[1]))
		for k in _secs(float(ph[0])):
			await get_tree().physics_frame
			for i in n:
				var c := _car(i)
				a0[i] = float(a0[i]) + c.angular_velocity.y * dt
				a2[i] = maxf(float(a2[i]), absf(c.angular_velocity.y))
				a1[i] = maxf(float(a1[i]), c.drift_amount)
	for i in n:
		var d: Vector3 = _car(i).global_position - (p0[i] as Vector3)
		_tline("swerve", names[i], "dx=%.3f dz=%.2f heading_deg=%.2f peak_yaw=%.3f max_drift=%.3f speed_kmh=%.2f" % [
			d.x, d.z, rad_to_deg(float(a0[i])), a2[i], a1[i], _car(i).linear_velocity.length() * 3.6])
	# ---- handbrake turn
	_in(0.0)
	await _ticks(_secs(0.3))
	for i in n:
		_set_car(i, -20.0, false, 0.0)
	_in(1.0)
	await _ticks(_secs(4.0))
	for i in n:
		a0[i] = 0.0
		a1[i] = 0.0
		p0[i] = _car(i).global_position
	for ph: Array in [[1.2, true], [2.0, false]]:
		_in(1.0, 1.0 if bool(ph[1]) else 0.0, bool(ph[1]))
		for k in _secs(float(ph[0])):
			await get_tree().physics_frame
			for i in n:
				var c := _car(i)
				a0[i] = float(a0[i]) + c.angular_velocity.y * dt
				a1[i] = maxf(float(a1[i]), c.drift_amount)
	for i in n:
		var d: Vector3 = _car(i).global_position - (p0[i] as Vector3)
		_tline("handbrake", names[i], "max_drift=%.3f heading_deg=%.1f speed_end_kmh=%.2f dx=%.2f dz=%.2f" % [
			a1[i], rad_to_deg(absf(float(a0[i]))), _car(i).linear_velocity.length() * 3.6, d.x, d.z])
	# ---- burnout: brake and pedal together from standing, then let the brake go
	_in(0.0)
	await _ticks(_secs(0.3))
	for i in n:
		_set_car(i, -20.0, false, 0.0)
	await _ticks(_secs(0.5))
	for i in n:
		p0[i] = _car(i).global_position
		a0[i] = 0.0
	_in(1.0, 0.0, false, 1.0)
	for k in _secs(2.5):
		await get_tree().physics_frame
		for i in n:
			if _car(i).is_burnout:
				a0[i] = float(a0[i]) + dt
	for i in n:
		a1[i] = _car(i).global_position.distance_to(p0[i])
	_in(1.0)
	await _ticks(_secs(1.0))
	for i in n:
		_tline("burnout", names[i], "burning_s=%.3f creep=%.3f launch_kmh=%.2f" % [a0[i], a1[i], _car(i).linear_velocity.length() * 3.6])
	# ---- kerbs: slowly up a 0.18 m step, then fast over the pavement (a small jump off its far end)
	for pass_i in 2:
		var fast := pass_i == 1
		_in(0.0)
		await _ticks(_secs(0.3))
		for i in n:
			_set_car(i, VehicleLab.KERB_Z - (25.0 if fast else 9.0), true, 14.0 if fast else 3.3)
			a0[i] = 0.0
			a1[i] = 1.0
			a2[i] = 0.0
			a3[i] = 0.0
		_in(0.5 if fast else 0.35)
		for k in _secs(3.0 if fast else 6.0):
			await get_tree().physics_frame
			for i in n:
				var c := _car(i)
				a0[i] = maxf(float(a0[i]), c.linear_velocity.y)
				a1[i] = minf(float(a1[i]), c.global_transform.basis.y.dot(Vector3.UP))
				a2[i] = maxf(float(a2[i]), c.angular_velocity.length())
				a3[i] = maxf(float(a3[i]), c.global_position.y - gy)
		for i in n:
			var c := _car(i)
			_tline("kerbfast" if fast else "kerb", names[i], "z=%.2f speed_kmh=%.2f max_vy=%.3f highest=%.3f min_up=%.4f max_spin=%.3f" % [
				c.global_position.z - gz, c.linear_velocity.length() * 3.6, a0[i], a3[i], a1[i], a2[i]])
	# ---- a drop from 2 m while rolling at 36 km/h: how deep it dips, how high it comes back
	_in(0.0)
	await _ticks(_secs(0.3))
	for i in n:
		_set_car(i, -20.0, false, 10.0, 2.0)
		a0[i] = 99.0
		a1[i] = 0.0
		a2[i] = 1.0
	for k in _secs(3.0):
		await get_tree().physics_frame
		for i in n:
			var c := _car(i)
			var y := c.global_position.y - gy
			if y < float(a0[i]):
				a0[i] = y
				a1[i] = y
			a1[i] = maxf(float(a1[i]), y)
			a2[i] = minf(float(a2[i]), c.global_transform.basis.y.dot(Vector3.UP))
	for i in n:
		_tline("drop", names[i], "lowest=%.4f back_up_to=%.4f end=%.4f rest=%.4f min_up=%.4f" % [a0[i], a1[i], _car(i).global_position.y - gy, _ride[i], a2[i]])
	# ---- into a wall at top speed: the 1 m lab wall, then a thin 0.2 m one at 110 % of top speed
	for pass_i in 2:
		var is_thin := pass_i == 1
		var wall_z := 100.0 if is_thin else VehicleLab.WALL_Z
		var half := 0.1 if is_thin else 0.5
		var thin: StaticBody3D = null
		_in(0.0)
		await _ticks(_secs(0.3))
		for i in n:
			_set_car(i, 0.0, false, 0.0)
		if is_thin:
			thin = StaticBody3D.new()
			thin.collision_layer = 1
			_box_body(thin, Vector3(VehicleLab.LANE * float(n) + 80.0, 3.0, 0.2), Vector3(VehicleLab.LANE * float(n - 1) * 0.5, gy + 1.5, gz + wall_z), Color(0.5, 0.6, 0.7))
		await _ticks(_secs(0.3))
		var through := 0
		for i in n:
			var top := float(Defs.VEHICLES[names[i]].top_speed) * (1.1 if is_thin else 1.0)
			_set_car(i, wall_z - 30.0, true, top)
			_car(i).test_input = {"t": 1.0}
			a0[i] = -999.0
			a1[i] = 99.0
			a2[i] = top
			a3[i] = -1.0
			a4[i] = 0.0
		for k in _secs(3.0):
			await get_tree().physics_frame
			for i in n:
				var c := _car(i)
				var z := c.global_position.z - gz
				var y := c.global_position.y - gy
				a0[i] = maxf(float(a0[i]), z)
				a1[i] = minf(float(a1[i]), y)
				a4[i] = maxf(float(a4[i]), y)
				if float(a3[i]) < 0.0 and z > wall_z + half:
					a3[i] = y   # (how high it was when it got behind the wall: above 3 m it flew over, it did not go through)
		for i in n:
			var passed := float(a3[i]) >= 0.0 and float(a3[i]) < 3.0
			if passed or float(a1[i]) < -0.5:
				through += 1
			_tline("thinwall" if is_thin else "wall", names[i], "at_kmh=%.1f metres_per_tick=%.3f deepest_z=%.3f wall_face=%.1f behind_wall_at_height=%.2f lowest=%.3f highest=%.3f end_z=%.2f" % [
				float(a2[i]) * 3.6, float(a2[i]) * dt, a0[i], wall_z - half, a3[i], a1[i], a4[i], _car(i).global_position.z - gz])
		_say(through == 0, "tick %d: %s wall at %s: %d of %d cars went through it or through the floor" % [
			Engine.physics_ticks_per_second, "thin (0.2 m)" if is_thin else "1 m", "110 % of top speed" if is_thin else "top speed", through, n])
		if thin:
			thin.queue_free()
	for i in n:
		_set_car(i, 0.0, false, 0.0)
	_in(0.0, 0.0, false, 0.0, true)
	await _tick_player()


func _hspeed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


func _tick_player() -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var gy := VehicleLab.ORIGIN.y
	var fake := FakeBot.new()
	add_child(fake)
	var was_bot: bool = player.is_bot
	var was_brain: Node = player.bot
	player.is_bot = true
	player.bot = fake
	var base := VehicleLab.ORIGIN + Vector3(-30.0, 0.2, 0.0)
	player.global_position = base
	player.velocity = Vector3.ZERO
	await _ticks(_secs(1.5))
	# walking and running
	for fast: bool in [false, true]:
		player.global_position = base
		player.velocity = Vector3.ZERO
		fake.move_input = Vector2.ZERO
		fake.want_sprint = fast
		await _ticks(_secs(0.7))
		var a := player.global_position
		fake.move_input = Vector2(0, -1)
		var early := 0.0
		for k in _secs(3.0):
			await get_tree().physics_frame
			if k + 1 == _secs(0.25):
				early = _hspeed()
		var d := player.global_position.distance_to(a)
		var v_end := _hspeed()
		a = player.global_position
		fake.move_input = Vector2.ZERO
		await _ticks(_secs(1.0))
		_tline("run" if fast else "walk", "player", "dist_3s=%.3f speed_end=%.3f speed_at_quarter_s=%.3f stops_within=%.3f" % [d, v_end, early, player.global_position.distance_to(a)])
	# jumps: standing, and at a run
	for fast: bool in [false, true]:
		player.global_position = base
		player.velocity = Vector3.ZERO
		fake.want_sprint = fast
		fake.move_input = Vector2(0, -1) if fast else Vector2.ZERO
		await _ticks(_secs(2.0))
		var a := player.global_position
		fake.want_jump = true
		await get_tree().physics_frame
		await get_tree().physics_frame
		fake.want_jump = false
		var apex := 0.0
		var air := 0
		for k in _secs(3.0):
			await get_tree().physics_frame
			apex = maxf(apex, player.global_position.y - a.y)
			if player.is_on_floor() and k > 2:
				break
			air += 1
		var far := Vector2(player.global_position.x - a.x, player.global_position.z - a.z).length()
		fake.move_input = Vector2.ZERO
		_tline("runjump" if fast else "jump", "player", "apex=%.4f air_time=%.3f length=%.3f" % [apex, float(air) * dt, far])
		await _ticks(_secs(0.5))
	# snowballs: a plain one and a charged one, thrown the same way every time
	fake.want_sprint = false
	player.global_position = base
	player.velocity = Vector3.ZERO
	await _ticks(_secs(0.5))
	for charged: bool in [false, true]:
		var from := base + Vector3(0.0, 1.3, -1.0)
		var scene := get_tree().current_scene
		player._spawn_snowball(from, Vector3(0.0, 8.0, -26.0) if charged else Vector3(0.0, 5.0, -18.0), charged)
		var ball := scene.get_child(scene.get_child_count() - 1) as RigidBody3D
		var last := from
		var top := 0.0
		var flew := 0
		for k in _secs(4.5):
			await get_tree().physics_frame
			if ball == null or not is_instance_valid(ball) or ball.is_queued_for_deletion():
				break
			last = ball.global_position
			top = maxf(top, last.y - gy)
			flew += 1
		_tline("snowball_charged" if charged else "snowball", "player", "flew_s=%.3f reach=%.3f highest=%.3f last_height=%.3f" % [float(flew) * dt, from.z - last.z, top, last.y - gy])
		await _ticks(_secs(0.3))
	# knocked down: thrown the same way, how far the body flies and when the player is up again
	player.global_position = base
	player.velocity = Vector3.ZERO
	await _ticks(_secs(0.5))
	player.start_ragdoll_local(Vector3(0.0, 4.0, -8.0), Vector3.ZERO)
	var c0: Vector3 = player.rig.ragdoll_center()
	var at1 := 0.0
	var top_r := 0.0
	var up_after := -1.0
	var far_r := 0.0
	for k in _secs(12.0):
		await get_tree().physics_frame
		if player.state != "ragdoll":
			up_after = float(k + 1) * dt
			break
		var cc: Vector3 = player.rig.ragdoll_center()
		far_r = Vector2(cc.x - c0.x, cc.z - c0.z).length()
		top_r = maxf(top_r, cc.y - gy)
		if k + 1 == _secs(1.0):
			at1 = far_r
	_tline("knockdown", "player", "flew_1s=%.3f flew_end=%.3f highest=%.3f up_after=%.2f" % [at1, far_r, top_r, up_after])
	player.is_bot = was_bot
	player.bot = was_brain
	fake.queue_free()


# =============================================================================================== cap
## What the catch-up cap does (--shot vtyre_ppcap): pictures are made slow on purpose (busy waiting), then
## it is counted how fast the game clock runs against the wall clock, and how long one long picture echoes.
var _burn_ms := 0.0      # extra work in every picture
var _hitch_ms := 0.0     # extra work in the next picture only
var _cap_rec: Array = [] # per picture: [its length in ms, ticks that ran before it]
var _cap_on := false
var _cap_last_us := 0
var _cap_last_tick := 0


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if _cap_on:
		_cap_rec.append([float(now - _cap_last_us) / 1000.0, Engine.get_physics_frames() - _cap_last_tick])
	_cap_last_us = now
	_cap_last_tick = Engine.get_physics_frames()
	var burn := _burn_ms + _hitch_ms
	_hitch_ms = 0.0
	if burn > 0.0:
		var until := Time.get_ticks_usec() + int(burn * 1000.0)
		while Time.get_ticks_usec() < until:
			pass


func _cap() -> void:
	var keep := Engine.max_physics_steps_per_frame
	var rate := float(Engine.physics_ticks_per_second)
	await _put_ground(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)
	await _wait(3.0)
	set_process(true)
	for burn: float in [0.0, 20.0, 40.0, 70.0]:
		for cap: int in [2, 4, 6, 8, 12, 16]:
			Engine.max_physics_steps_per_frame = cap
			_burn_ms = burn
			await _ticks(60)
			var t0 := Time.get_ticks_usec()
			var k0 := Engine.get_physics_frames()
			var f0 := Engine.get_process_frames()
			while Time.get_ticks_usec() - t0 < 2500000:
				await get_tree().process_frame
			var wall := float(Time.get_ticks_usec() - t0) / 1000000.0
			var ticks := float(Engine.get_physics_frames() - k0)
			var pics := float(Engine.get_process_frames() - f0)
			print("[pp] cap steady: %2.0f ms extra work per picture, cap %2d: %5.1f pictures a second, %5.2f ticks per picture, the game clock runs at %5.1f %% of real time" % [
				burn, cap, pics / wall, ticks / maxf(pics, 1.0), 100.0 * ticks / (wall * rate)])
	_burn_ms = 0.0
	for hitch: float in [150.0, 400.0]:
		for cap: int in [4, 8, 16, 32]:
			Engine.max_physics_steps_per_frame = cap
			await _ticks(120)
			_cap_rec.clear()
			_cap_on = true
			await get_tree().process_frame
			await get_tree().process_frame
			_hitch_ms = hitch
			var t0 := Time.get_ticks_usec()
			var k0 := Engine.get_physics_frames()
			for i in 14:
				await get_tree().process_frame
			var wall_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			var game_ms := float(Engine.get_physics_frames() - k0) * 1000.0 / rate
			_cap_on = false
			var txt: PackedStringArray = []
			var worst_after := 0.0
			var seen := false
			for r: Array in _cap_rec:
				txt.append("%.0f/%d" % [r[0], r[1]])
				if seen:
					worst_after = maxf(worst_after, float(r[0]))
				elif float(r[0]) > hitch * 0.8:
					seen = true
			print("[pp] cap hitch: one picture of %3.0f ms, cap %2d: game time lost %4.0f ms, longest picture after it %3.0f ms | pictures (ms/ticks): %s" % [
				hitch, cap, wall_ms - game_ms, worst_after, " ".join(txt)])
	Engine.max_physics_steps_per_frame = keep
	set_process(false)


# =============================================================================================== net
## Two game windows on one PC: the parked cars of the host, seen by a friend who joins late.
##   host:   --host --port N --new --nosave --shot vtyre_ppnethost      (wait for "[pp] net host ready")
##   friend: --join 127.0.0.1:N --nosave --shot vtyre_ppnetfriend      (the port goes into the address)
## Both sides print where every car stands; logs/p2/cmp_net.py lays the two logs side by side.
var _net_ready_ms := -1


func _world_cars() -> Array:
	var out: Array = []
	var vr := world.get("vehicles_root") as Node
	if vr:
		for n in vr.get_children():
			if n is Vehicle:
				out.append(n)
	return out


func _net_print(tag: String) -> void:
	for c: Vehicle in _world_cars():
		var p := c.global_position
		print("[pp] net %s %s %s x=%.3f y=%.3f z=%.3f yaw=%.1f resting=%s still=%s frozen=%s ticking=%s drawing=%s" % [
			tag, c.name, c.vtype, p.x, p.y, p.z, rad_to_deg(c.global_rotation.y), c.resting, c._nc_still, c.freeze, c.is_physics_processing(), c.is_processing()])


func _net_count(cars: Array, what: String) -> int:
	var k := 0
	for c: Vehicle in cars:
		if what == "resting" and c.resting:
			k += 1
		elif what == "still" and c._nc_still:
			k += 1
		elif what == "drawing" and c.is_processing():
			k += 1
		elif what == "ticking" and c.is_physics_processing():
			k += 1
	return k


func _net_on_ready(_id: int) -> void:
	if _net_ready_ms < 0:
		_net_ready_ms = Time.get_ticks_msec()


func _net_host() -> void:
	var cars := _world_cars()
	var n := cars.size()
	var t := 0.0
	while t < 90.0 and _net_count(cars, "resting") < n:
		await _wait(0.5)
		t += 0.5
	if Vehicle.rest_off:
		print("[pp] net host: cars never rest in this run (--norest)")
	else:
		_say(_net_count(cars, "resting") == n, "net host: %d of %d parked cars rest %.1f s after the start, %d still tick" % [_net_count(cars, "resting"), n, t, _net_count(cars, "ticking")])
	_net_print("host_before")
	var from: Array = []
	var far: Array = []
	var was: Array = []
	for c: Vehicle in cars:
		from.append(c.global_position)
		far.append(0.0)
		was.append(c.resting)
	Net.peer_ready.connect(_net_on_ready)
	print("[pp] net host ready")
	t = 0.0
	while t < 400.0 and multiplayer.get_peers().is_empty():
		await _wait(0.25)
		t += 0.25
	if multiplayer.get_peers().is_empty():
		_say(false, "net host: no friend came")
		return
	print("[pp] net host: a friend is here after %.1f s" % t)
	var t0 := Time.get_ticks_msec()
	var s0 := -1
	var counted := false
	var woke := 0
	var prev: Array = from.duplicate()
	var fast := 0.0           # the fastest any car without a driver ever got
	var fast_n := ""
	var jumps := 0            # jumps of the friend's car as this PC shows them (its copy here)
	var jump_bad := 0         # ... that woke a parked car which rested
	var jump_due := -1
	var jump_awake := 0
	var awake := 0
	while not multiplayer.get_peers().is_empty() and Time.get_ticks_msec() - t0 < 300000:
		await get_tree().physics_frame
		var now := Time.get_ticks_msec()
		if _net_ready_ms >= 0 and not counted:
			if s0 < 0 and now - _net_ready_ms >= 1500:
				s0 = Vehicle.sent_n
			elif s0 >= 0 and now - _net_ready_ms >= 11500:
				counted = true
				var k := Vehicle.sent_n - s0
				print("[pp] net host: 10 s with a friend watching and every car parked: %d car positions sent = %.2f per car per second (%d of %d cars resting)" % [
					k, float(k) / 10.0 / float(maxi(n, 1)), _net_count(cars, "resting"), n])
		var awake_now := 0
		for i in n:
			var c := cars[i] as Vehicle
			far[i] = maxf(float(far[i]), c.global_position.distance_to(from[i]))
			if Game.driver_of(String(c.name)) != 0:
				var step := c.global_position.distance_to(prev[i])
				if step > 3.0:
					jumps += 1
					jump_awake = awake
					jump_due = now + 800
					print("[pp] net host: %.1f s  the friend's %s jumped %.1f m within one tick here; %d parked cars were awake" % [float(now - t0) / 1000.0, c.name, step, awake])
			else:
				if not c.resting:
					awake_now += 1
				if c.linear_velocity.length() > fast:
					fast = c.linear_velocity.length()
					fast_n = c.name
			prev[i] = c.global_position
			if c.resting != bool(was[i]):
				was[i] = c.resting
				if not c.resting:
					woke += 1
				print("[pp] net host: %.1f s  %s %s  (driver %d, moved %.2f m so far, speed %.2f m/s)" % [
					float(now - t0) / 1000.0, c.name, "rests again" if c.resting else "woke", Game.driver_of(String(c.name)), far[i], c.net_velocity().length() if c.freeze else c.linear_velocity.length()])
		awake = awake_now
		if jump_due >= 0 and now >= jump_due:
			jump_due = -1
			if jump_awake == 0 and awake > 0:
				jump_bad += 1
				print("[pp] net host: %.1f s  that jump woke %d parked cars" % [float(now - t0) / 1000.0, awake])
	print("[pp] net host: the friend left after %.1f s, %d wake-ups seen" % [float(Time.get_ticks_msec() - t0) / 1000.0, woke])
	_net_print("host_left")
	await _wait(8.0)
	_net_print("host_end")
	for i in n:
		if float(far[i]) > 0.05:
			print("[pp] net host: %s moved up to %.2f m from where it was parked" % [(cars[i] as Vehicle).name, far[i]])
	var moved_n := 0
	for i in n:
		if float(far[i]) > 0.05:
			moved_n += 1
	if not Vehicle.rest_off:
		_say(jumps >= 9 and jump_bad == 0, "net host: the friend's car was put somewhere else %d times and each time was there within one tick here; %d of those jumps woke a resting parked car" % [jumps, jump_bad])
		_say(moved_n <= 2, "net host: %d cars ever moved (the driven one and the one it pushed)" % moved_n)
		_say(fast < 20.0, "net host: the fastest a car without a driver ever got was %.1f m/s (%s)" % [fast, fast_n])
		_say(woke >= 2, "net host: parked cars woke when the friend got in and when the friend's car pushed one (%d wake-ups)" % woke)
		_say(_net_count(cars, "resting") == n, "net host: %d of %d cars rest again after the friend left" % [_net_count(cars, "resting"), n])


func _net_friend() -> void:
	var t := 0.0
	while t < 180.0 and _world_cars().is_empty():
		await _wait(0.5)
		t += 0.5
	await _wait(6.0)
	var cars := _world_cars()
	var n := cars.size()
	_net_print("friend_start")
	_say(_net_count(cars, "still") == n and _net_count(cars, "drawing") == 0 and _net_count(cars, "ticking") == 0,
		"net friend (joined late): %d of %d copies of the parked cars stand still; %d still work per picture, %d per tick" % [
			_net_count(cars, "still"), n, _net_count(cars, "drawing"), _net_count(cars, "ticking")])
	var from: Array = []
	for c: Vehicle in cars:
		from.append(c.global_position)
	await _wait(9.0)   # two "here I stand" messages long
	var worst := 0.0
	for i in n:
		worst = maxf(worst, (cars[i] as Vehicle).global_position.distance_to(from[i]))
	_say(worst < 0.001 and _net_count(cars, "still") == n, "net friend: in 9 s no copy moved (worst %.4f m) and %d of %d are still at rest" % [worst, _net_count(cars, "still"), n])
	# ---- get into one and drive it
	var a: Vehicle = null
	for c: Vehicle in cars:
		if a == null and c.vtype in ["comet", "puddle", "bramble", "zephyr", "snowdrift", "woolly", "hauler", "flatbed", "jamboree"]:
			a = c
	if a == null:
		a = cars[0]
	var b: Vehicle = null
	for c: Vehicle in cars:
		if c != a and (b == null or c.global_position.distance_to(a.global_position) < b.global_position.distance_to(a.global_position)):
			b = c
	player.global_position = a.global_position + Vector3(0, 0.5, 3.0)
	player.velocity = Vector3.ZERO
	await _wait(0.4)
	Game.request("enter_vehicle", [String(a.name)])
	t = 0.0
	while t < 6.0 and player.seat_vehicle != a:
		await _wait(0.1)
		t += 0.1
	_say(player.seat_vehicle == a and player.seat_index == 0, "net friend: sits at the wheel of %s (%s) %.1f s after asking" % [a.name, a.vtype, t])
	await _wait(0.3)
	_say(a.is_multiplayer_authority() and not a.freeze and a.is_physics_processing() and not a._nc_still,
		"net friend: the car is the friend's to drive now (own=%s frozen=%s ticking=%s still=%s)" % [a.is_multiplayer_authority(), a.freeze, a.is_physics_processing(), a._nc_still])
	# ---- short teleports: the car is put 5, 7.5, 15, 15 and 29 m further in one go, with parked cars in between.
	# On the other PC its copy is a solid body: it must be there at once, never dragged across (that shoved cars).
	if b:
		var row := b.global_transform
		var others: Array = []
		var others_at: Array = []
		for c: Vehicle in cars:
			if c != a:
				others.append(c)
				others_at.append(c.global_position)
		var spots_ok := 0
		var said := ""
		var steps: Array = [-2.5, 2.5, -5.0, 10.0, -5.0, 24.0]   # metres along the row, from the nearest parked car
		for k in steps.size():
			var to := row.origin + Vector3(0, 0.4, float(steps[k]))
			a.global_transform = Transform3D(row.basis.orthonormalized(), to)
			a.linear_velocity = Vector3.ZERO
			a.angular_velocity = Vector3.ZERO
			a.test_input = {"t": 0.0, "hb": true}
			await _wait(1.3)
			var off := a.global_position - to
			off.y = 0.0
			if off.length() < 0.3 and a.global_transform.basis.y.y > 0.95:
				spots_ok += 1
			if k > 0:
				said += "%.1f " % absf(float(steps[k]) - float(steps[k - 1]))
		var worst_m := 0.0
		var still_n := 0
		for i in others.size():
			worst_m = maxf(worst_m, (others[i] as Vehicle).global_position.distance_to(others_at[i]))
			if (others[i] as Vehicle)._nc_still:
				still_n += 1
		_say(spots_ok == steps.size() and worst_m < 0.01 and still_n == others.size(), "net friend: %s was put %sm further in one go with parked cars in between: no copy of a parked car moved (worst %.3f m), %d of %d still at rest, %d of %d spots reached" % [
			a.name, said, worst_m, still_n, others.size(), spots_ok, steps.size()])
		# ---- pushing gently against the back of the parked car, then put ahead of it in one go: on the other PC
		# the copy touches that car at the moment it jumps, and must not kick it
		var back := row.basis.z.normalized()
		a.global_transform = Transform3D(row.basis.orthonormalized(), row.origin + back * 5.6 + Vector3(0, 0.4, 0))
		a.linear_velocity = Vector3.ZERO
		a.angular_velocity = Vector3.ZERO
		a.test_input = {"t": 0.0}
		await _wait(1.5)
		a.test_input = {"t": 0.3}
		var b0 := b.global_position
		for k in _secs(4.0):
			await get_tree().physics_frame
			if b.global_position.distance_to(b0) > 0.4:
				break
		var b1 := b.global_position
		var pushed := b1.distance_to(b0)
		var push_speed := a.linear_velocity.length()
		a.global_transform = Transform3D(row.basis.orthonormalized(), b1 - back * 7.5 + Vector3(0, 0.4, 3.5))
		a.linear_velocity = Vector3.ZERO
		a.angular_velocity = Vector3.ZERO
		a.test_input = {"t": 0.0, "hb": true}
		var peak := 0.0
		for k in _secs(8.0):
			await get_tree().physics_frame
			peak = maxf(peak, b.net_velocity().length())
		_say(peak < 8.0 and b.global_position.distance_to(b1) < 10.0, "net friend: %s pushed parked %s %.2f m at %.1f m/s, then was put ahead of it in one go: after that %s rolled on %.2f m, fastest %.1f m/s" % [
			a.name, b.name, pushed, push_speed, b.name, b.global_position.distance_to(b1), peak])
	# ---- drive it into the back of the next parked car. The car is first put 9 m behind that one: the straight
	# way there is free, which matters because the host's copy of the friend's car slides over to the new place
	# as a solid body (a jump of less than 30 m is blended, not snapped) and shoves whatever stands in between.
	if b:
		var b_from := b.global_position
		var bx := b.global_transform
		var start := bx.origin + bx.basis.z.normalized() * 9.0 + Vector3(0, 0.4, 0)
		a.global_transform = Transform3D(bx.basis.orthonormalized(), start)
		a.linear_velocity = Vector3.ZERO
		a.angular_velocity = Vector3.ZERO
		a.test_input = {"t": 0.0}
		await _wait(1.5)
		_say(b._nc_still and b.global_position.distance_to(b_from) < 0.01, "net friend: putting %s behind %s did not disturb it (moved %.3f m, still=%s)" % [a.name, b.name, b.global_position.distance_to(b_from), b._nc_still])
		a.test_input = {"t": 0.8}
		var near := 99.0
		var hit_speed := 0.0
		var top := 0.0
		for k in _secs(2.2):
			await get_tree().physics_frame
			top = maxf(top, a.linear_velocity.length())
			var d := a.global_position.distance_to(b.global_position)
			if d < near:
				near = d
				hit_speed = top
		a.test_input = {"t": 0.0, "hb": true}
		await _wait(4.0)
		_say(a.global_position.distance_to(start) > 3.0, "net friend: drove %s %.1f m (top %.0f km/h)" % [a.name, a.global_position.distance_to(start), top * 3.6])
		# how far the parked car is pushed is only told, not judged: the copy on the host moves once per picture, and
		# whether its last step ends in the parked car or just short of it is a matter of timing
		_say(near < 6.0, "net friend: drove into the back of parked %s (%s): came as near as %.2f m, top speed before that %.1f m/s; the friend's copy of %s was pushed %.2f m" % [
			b.name, b.vtype, near, hit_speed, b.name, b.global_position.distance_to(b_from)])
		# stand apart at the end: two parked cars that touch each other keep each other awake
		a.global_transform = Transform3D(bx.basis.orthonormalized(), b.global_position + bx.basis.z.normalized() * 9.0 + Vector3(0, 0.4, 0))
		a.linear_velocity = Vector3.ZERO
		a.angular_velocity = Vector3.ZERO
		a.test_input = {"t": 0.0, "hb": true}
		await _wait(1.5)
	# ---- get out, wait, and say where everything stands
	a.test_input = {}
	Game.request("exit_vehicle", [String(a.name)])
	t = 0.0
	while t < 6.0 and player.seat_vehicle != null:
		await _wait(0.1)
		t += 0.1
	_say(player.seat_vehicle == null, "net friend: got out after %.1f s" % t)
	await _wait(16.0)
	_net_print("friend_end")
	_say(_net_count(cars, "still") == n and _net_count(cars, "drawing") == 0, "net friend: 16 s after getting out %d of %d copies stand still again (%d still work per picture)" % [
		_net_count(cars, "still"), n, _net_count(cars, "drawing")])



# =============================================================================================== engine
## What the physics engine's own step is busy with (ppengine). Many short on / off rounds inside one run;
## every number comes with the scatter of its rounds, and the line "nothing switched" shows plain noise.
func _engine() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var root: Node = get_tree().root
	var places: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	var only := OS.get_environment("BHR_PROF_PLACES").split(",", false)
	var rounds := 10
	for pl: Array in places:
		if not only.is_empty() and not only.has(String(pl[0])):
			continue
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(8.0)
		var hand: Array = []
		var areas: Array = []
		var cars: Array = []
		var copies := 0
		var still := 0
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c: Node in n.get_children():
				stack.append(c)
			if n is AnimatableBody3D:
				hand.append(n)
			elif n is Area3D and (n as Area3D).monitoring:
				areas.append(n)
			elif n is Vehicle:
				cars.append(n)
				if (n as Vehicle).freeze:
					copies += 1
				if (n as Vehicle)._nc_still:
					still += 1
		# how many of the hand-moved bodies really move from one tick to the next
		var was: Array = []
		for b: AnimatableBody3D in hand:
			was.append(b.global_position)
		await _ticks(1)
		var moved := 0
		var kinds := {}
		for i in hand.size():
			var b := hand[i] as AnimatableBody3D
			var sc := b.get_script() as Script
			var k := sc.resource_path.get_file() if sc else "no script"
			if not kinds.has(k):
				kinds[k] = [0, 0]
			kinds[k][0] += 1
			if b.global_position.distance_to(was[i]) > 0.00001:
				moved += 1
				kinds[k][1] += 1
		var rest0 := Vehicle.rest_count
		print("[pp] engine %s (%s): %d bodies moved by hand, %d of them moved within one tick %s | %d watching areas | %d cars: %d rest, %d are copies of another PC's car (%d of those stand still)" % [
			pl[0], "host" if multiplayer.is_server() else "friend", hand.size(), moved, str(kinds), areas.size(), cars.size(), rest0, copies, still])
		var movers: Array = []   # the scripts that move those bodies
		var gr := PerfProbe.groups(root, true)
		for key: String in gr:
			if key.contains("traffic") or key.ends_with("heist.gd"):
				movers.append_array(gr[key])
		for what: String in ["nothing switched", "watching areas", "parked cars taken out of the world", "bodies moved by hand taken out of the world", "bodies moved by hand left standing", "the whole physics engine"]:
			var d_eng: PackedFloat32Array = []
			var d_nodes: PackedFloat32Array = []
			var base: PackedFloat32Array = []
			var k_sw := 0
			for r in rounds:
				# cars that were woken by the round before get their second to rest again
				var waited := 0
				while Vehicle.rest_count < rest0 and waited < 40:
					await _ticks(12)
					waited += 1
				await _skip(true)
				await _sample(48)
				var e1 := tmean(s_engine)
				var n1 := tmean(s_nodes)
				var undo: Array = []
				if what == "watching areas":
					for a: Area3D in areas:
						a.monitoring = false
						undo.append(func() -> void: a.monitoring = true)
				elif what == "parked cars taken out of the world":
					for c: Vehicle in cars:
						var crid := c.get_rid()
						var csp := PhysicsServer3D.body_get_space(crid)
						if csp.is_valid():
							PhysicsServer3D.body_set_space(crid, RID())
							undo.append(func() -> void: PhysicsServer3D.body_set_space(crid, csp))
				elif what == "bodies moved by hand taken out of the world":
					for b: AnimatableBody3D in hand:
						var rid := b.get_rid()
						var sp := PhysicsServer3D.body_get_space(rid)
						if sp.is_valid():
							PhysicsServer3D.body_set_space(rid, RID())
							undo.append(func() -> void: PhysicsServer3D.body_set_space(rid, sp))
				elif what == "bodies moved by hand left standing":
					PerfProbe.set_group(movers, true, false)
					undo.append(func() -> void: PerfProbe.set_group(movers, true, true))
				elif what == "the whole physics engine":
					PhysicsServer3D.set_active(false)
					undo.append(func() -> void: PhysicsServer3D.set_active(true))
				k_sw = undo.size()
				if what == "bodies moved by hand left standing":
					await _ticks(90)   # a body that is no longer moved may fall asleep after half a second
				await _skip(true)
				await _sample(48)
				d_eng.append(e1 - tmean(s_engine))
				d_nodes.append(n1 - tmean(s_nodes))
				base.append(e1)
				for u: Callable in undo:
					u.call()
			print("[pp] engine %s %-44s engine part %6.3f ms per tick (+- %.3f), node part %6.3f (+- %.3f) | engine part with everything on %.3f | %d switched, %d rounds" % [
				pl[0], what + ":", mean(d_eng), _sterr(d_eng), mean(d_nodes), _sterr(d_nodes), mean(base), k_sw, rounds])
		await _wait(1.0)


## How far the mean of a few rounds can be off by chance (standard error).
func _sterr(a: PackedFloat32Array) -> float:
	if a.size() < 2:
		return 0.0
	var m := mean(a)
	var s := 0.0
	for x in a:
		s += (x - m) * (x - m)
	return sqrt(s / float(a.size() - 1)) / sqrt(float(a.size()))
