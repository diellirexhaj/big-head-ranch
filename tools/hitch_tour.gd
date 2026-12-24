extends RefCounted
## `--shot checknp_hitch`: the hitch hunt. In every place (env BHR_HITCH_PLACES="ranch,downtown,oldtown,castle",
## default all four) the local player stands and looks around, walks about, then drives the ranch pickup along
## the town roads (env BHR_HITCH_SECS="40,50,90" = seconds for each), with PerfProbe's hitch log on.
## Prints per phase (`[hitch]` lines): frame-length statistics, the split of an average picture and of the slow
## ones, the costliest script groups (each timed on its own, see PerfProbe.watch) and the slowest pictures with
## what was in them. Teleports and the probe's own scans are left out of the numbers.

const PLACES := [
	["ranch", Vector2(-198.0, -6.0)],
	["downtown", Vector2(312.0, 278.0)],
	["oldtown", Vector2(176.0, 42.0)],
	["castle", Vector2(347.0, -357.0)],
]

static var _main: Node
static var _p: Player
static var _probe: PerfProbe
static var _rng := RandomNumberGenerator.new()


static func _wait(t: float) -> void:
	await _main.get_tree().create_timer(t).timeout


static func _frame() -> void:
	await _main.get_tree().process_frame


## One picture of the play screen at the end of each phase (shots/opt/hitch_<place>_<phase>.png).
static func _pic(n: String) -> void:
	_probe.mute(0.5)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/opt"))
	var tag := OS.get_environment("BHR_HITCH_TAG")
	_main.get_viewport().get_texture().get_image().save_png("res://shots/opt/hitch_%s%s.png" % [(tag + "_") if tag != "" else "", n])


static func _floor_y(x: float, z: float) -> float:
	var at := Vector3(x, MapBuilder.height(x, z) + 30.0, z)
	var q := PhysicsRayQueryParameters3D.create(at, at - Vector3(0, 70.0, 0))
	q.exclude = [_p.get_rid()]
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	return MapBuilder.height(x, z) if hit.is_empty() else (hit.position as Vector3).y


static func run(main: Node, player: Node3D) -> void:
	_main = main
	_p = player as Player
	_rng.seed = 7
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_probe = PerfProbe.new()
	_main.add_child(_probe)
	_probe.track_changes(true)
	_probe.log_hitches = true
	_bus_listen()
	var secs := [40.0, 50.0, 90.0]
	var env_s := OS.get_environment("BHR_HITCH_SECS").split(",", false)
	for i in mini(env_s.size(), 3):
		secs[i] = env_s[i].to_float()
	var only := OS.get_environment("BHR_HITCH_PLACES").split(",", false)
	var exper := OS.get_environment("BHR_HITCH_EXP")
	if exper != "":
		await _experiment(exper)
		_probe.queue_free()
		return
	var all_over := 0
	var all_n := 0
	for pl: Array in PLACES:
		if not only.is_empty() and not only.has(String(pl[0])):
			continue
		var place := String(pl[0])
		var at: Vector2 = pl[1]
		await _leave_car()
		_probe.mute(6.0)
		_p.global_position = Vector3(at.x, _floor_y(at.x, at.y) + 0.2, at.y)
		_p.velocity = Vector3.ZERO
		await _wait(5.0)
		_probe.mute(1.0)
		var t_scan := Time.get_ticks_usec()
		print("[hitch] %s holds %s" % [place, _anim_census()])
		print("[hitch] %s timers and tweens: %s" % [place, _timer_census()])
		_rewatch()
		print("[hitch] %s scan took %.0f ms" % [place, float(Time.get_ticks_usec() - t_scan) / 1000.0])
		await _wait(1.0)
		var place_over := 0
		var place_worst := 0.0
		var place_n := 0
		for phase: String in ["stand", "walk", "drive"]:
			var dur: float = secs[["stand", "walk", "drive"].find(phase)]
			if dur <= 0.0:
				continue
			_probe.tag = "%s/%s" % [place, phase]
			if phase == "drive":
				if not await _get_in_car(at):
					print("[hitch] %s: could not get into the pickup, no drive" % place)
					continue
				_rewatch()   # the car and its driver joined the timed groups
				await _wait(0.5)
			_probe.reset()
			_bus_reset()
			NavHud.cost_draw_us = 0
			NavHud.cost_draw_n = 0
			NavHud.cost_route_us = 0
			NavHud.cost_route_n = 0
			match phase:
				"stand":
					await _stand(dur)
				"walk":
					await _walk(dur, at)
				"drive":
					await _drive(dur)
			var st := _probe.frame_stats()
			place_over += int(st.over)
			place_n += int(st.n)
			place_worst = maxf(place_worst, float(st.worst))
			_report(String(_probe.tag), st)
			_bus_report(String(_probe.tag), float(st.secs))
			await _pic("%s_%s" % [place, phase])
			Input.action_release("move_forward")
			Input.action_release("sprint")
		print("[hitch] %s TOTAL: %d pictures, %d over %.0f ms, worst %.1f ms" % [place, place_n, place_over, _probe.hitch_ms, place_worst])
		all_over += place_over
		all_n += place_n
	await _leave_car()
	print("[hitch] ALL PLACES: %d pictures, %d over %.0f ms" % [all_n, all_over, _probe.hitch_ms])
	_probe.unwatch()
	_probe.queue_free()


## Which nodes take part in pictures and ticks, timed group by group (see PerfProbe.watch).
static func _rewatch() -> void:
	_probe.mute(0.5)
	var root := _main.get_tree().root
	_probe.watch(PerfProbe.groups(root, false), PerfProbe.groups(root, true))


## How much animation machinery is switched on right now (a tree walk; only between phases).
static func _anim_census() -> String:
	var anim_full := 0
	var anim_manual := 0
	var anim_off := 0
	var skel_on := 0
	var skel_off := 0
	var att_on := 0
	var att_off := 0
	var mods := 0
	var nodes := 0
	var proc := 0
	var phys := 0
	var stack: Array[Node] = [_main.get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		nodes += 1
		for c: Node in n.get_children():
			stack.append(c)
		if n.can_process():
			if n.is_processing() or n.is_processing_internal():
				proc += 1
			if n.is_physics_processing() or n.is_physics_processing_internal():
				phys += 1
		if n is AnimationMixer:
			var a := n as AnimationMixer
			if not a.active or not a.can_process():
				anim_off += 1
			elif a.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
				anim_manual += 1
			else:
				anim_full += 1
		elif n is Skeleton3D:
			if n.can_process():
				skel_on += 1
			else:
				skel_off += 1
		elif n is BoneAttachment3D:
			if n.can_process():
				att_on += 1
			else:
				att_off += 1
		elif n is SkeletonModifier3D and (n as SkeletonModifier3D).active and n.can_process():
			mods += 1
	return "%d nodes (%d run every picture, %d every tick) | animation players: %d every picture, %d stepped/manual, %d off | skeletons %d on, %d asleep | bone attachments %d on, %d asleep | active skeleton modifiers %d" % [
		nodes, proc, phys, anim_full, anim_manual, anim_off, skel_on, skel_off, att_on, att_off, mods]


static func _report(tag: String, st: Dictionary) -> void:
	var r := _probe.read()
	print("[hitch] %s: %.0f s, %d pictures, average %.1f ms (%.0f fps), slowest 1%% %.1f ms, slowest 0.1%% %.1f ms, worst %.1f ms, %d over %.0f ms, %d over 50 ms" % [
		tag, float(st.secs), int(st.n), float(st.avg), 1000.0 / maxf(float(st.avg), 0.1), float(st.p99), float(st.p999), float(st.worst), int(st.over), _probe.hitch_ms, int(st.over50)])
	print("[hitch] %s split per picture: %.2f ticks, node physics %.2f, physics engine %.2f, frame nodes %.2f, after-work %.2f, render %.2f, rest %.2f ms (renderer cpu %.1f gpu %.1f)" % [
		tag, float(r.ticks_per_frame), float(r.node_phys), float(r.engine_phys), float(r.node_proc), float(r.after), float(r.render), float(r.rest), float(r.render_cpu), float(r.render_gpu)])
	var ws := _probe.work_stats()
	print("[hitch] %s per-picture side alone (frame nodes + after-work): average %.2f ms, slowest 1%% %.2f ms, worst %.1f ms, %d pictures over 5 ms, %d over 10 ms" % [
		tag, float(ws.avg), float(ws.p99), float(ws.worst), int(ws.over5), int(ws.over10)])
	print("[hitch] %s minimap: %d redraws (%.2f ms each, %.2f ms per picture), %d routes (%.2f ms each)" % [
		tag, NavHud.cost_draw_n, float(NavHud.cost_draw_us) / 1000.0 / maxf(NavHud.cost_draw_n, 1), float(NavHud.cost_draw_us) / 1000.0 / maxf(float(st.n), 1.0),
		NavHud.cost_route_n, float(NavHud.cost_route_us) / 1000.0 / maxf(NavHud.cost_route_n, 1)])
	var hs: Array = _probe.hitches
	if not hs.is_empty():
		var sum := {"ms": 0.0, "ticks": 0.0, "phys": 0.0, "engine": 0.0, "proc": 0.0, "after": 0.0, "render": 0.0, "rest": 0.0}
		for h: Dictionary in hs:
			for k: String in sum:
				sum[k] = float(sum[k]) + float(h[k])
		var n := float(hs.size())
		print("[hitch] %s slow pictures on average: %.1f ms = %.2f ticks, node physics %.1f, engine %.1f, frame nodes %.1f, after-work %.1f, render %.1f, rest %.1f" % [
			tag, sum.ms / n, sum.ticks / n, sum.phys / n, sum.engine / n, sum.proc / n, sum.after / n, sum.render / n, sum.rest / n])
	var rows := _probe.band_table()
	for i in mini(14, rows.size()):
		var row: Array = rows[i]
		if float(row[0]) + float(row[1]) < 0.03:
			break
		print("[hitch] %s cost %6.2f ms frame + %6.2f ms ticks per picture  x%-4d %s" % [tag, float(row[0]), float(row[1]), int(row[3]), String(row[2])])
	var worst := hs.duplicate()
	worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.ms) > float(b.ms))
	for h: Dictionary in worst.slice(0, 20):
		print("[hitch]   " + PerfProbe.hitch_line(h))
	if worst.size() > 20:
		print("[hitch]   ... and %d more over %.0f ms" % [worst.size() - 20, _probe.hitch_ms])


static func _stand(dur: float) -> void:
	# look around slowly like a player turning the camera
	var t := 0.0
	while t < dur:
		await _frame()
		var d := _main.get_process_delta_time()
		t += d
		_p._yaw = wrapf(_p._yaw + d * 0.6, -PI, PI)


static func _walk(dur: float, home: Vector2) -> void:
	Input.action_press("move_forward")
	var t := 0.0
	var turn_t := 0.0
	var wall_t := 0.0
	while t < dur:
		await _frame()
		var d := _main.get_process_delta_time()
		t += d
		turn_t -= d
		wall_t -= d
		var pos := Vector2(_p.global_position.x, _p.global_position.z)
		if pos.distance_to(home) > 55.0 and turn_t < 4.0:
			var to := home - pos
			_p._yaw = atan2(-to.x, -to.y) + _rng.randf_range(-0.6, 0.6)
			turn_t = 6.0
		elif _p.is_on_wall() and wall_t <= 0.0:
			_p._yaw += _rng.randf_range(1.6, 3.0)
			wall_t = 0.8
		elif turn_t <= 0.0:
			_p._yaw += _rng.randf_range(-1.2, 1.2)
			turn_t = _rng.randf_range(4.0, 8.0)
		if fmod(t, 10.0) < 5.0:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")
	Input.action_release("move_forward")
	Input.action_release("sprint")


static func _pickup() -> Vehicle:
	for n: Node in _main.get_tree().get_nodes_in_group("vehicles"):
		if String(n.name) == "V100" and n is Vehicle:
			return n as Vehicle
	for n: Node in _main.get_tree().get_nodes_in_group("vehicles"):
		if n is Vehicle:
			return n as Vehicle
	return null


## The lane nearest to `at` that is long enough to start on.
static func _start_lane(at: Vector2) -> int:
	var best := -1
	var bd := 1e9
	for i in TrafficGraph.lanes:
		var s: TrafficGraph.Seg = TrafficGraph.segs[i]
		if s.kind != 0 or s.length < 30.0 or TrafficGraph.is_closed(i):
			continue
		var d := s.pts[0].distance_to(at)
		if d < bd:
			bd = d
			best = i
	return best


static var _path := PackedVector2Array()
static var _path_seg := -1
static var _path_i := 0


## Add the next road piece (a random way through the junction, then the lane after it) to the path.
static func _extend_path() -> void:
	var s: TrafficGraph.Seg = TrafficGraph.segs[_path_seg]
	var outs: Array = []
	for c in s.nexts:
		if TrafficGraph.conn_open(c) and (TrafficGraph.segs[c] as TrafficGraph.Seg).turn != 2:
			outs.append(c)
	if outs.is_empty():
		for c in s.nexts:
			outs.append(c)
	if outs.is_empty():
		_path_seg = TrafficGraph.twin(_path_seg)
	else:
		var conn: int = outs[_rng.randi() % outs.size()]
		var cs: TrafficGraph.Seg = TrafficGraph.segs[conn]
		for q in cs.pts:
			_path.append(q)
		_path_seg = cs.nexts[0]
	for q in (TrafficGraph.segs[_path_seg] as TrafficGraph.Seg).pts:
		_path.append(q)


static func _place_car(car: Vehicle, a: Vector2, b: Vector2) -> void:
	var dir := (b - a).normalized()
	var yaw := atan2(-dir.x, -dir.y)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(a.x, _floor_y(a.x, a.y) + 1.2, a.y))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO


static func _get_in_car(at: Vector2) -> bool:
	var car := _pickup()
	var lane := _start_lane(at)
	if car == null or lane < 0:
		return false
	_probe.mute(3.0)
	_path = PackedVector2Array()
	_path_seg = lane
	_path_i = 0
	for q in (TrafficGraph.segs[lane] as TrafficGraph.Seg).pts:
		_path.append(q)
	_place_car(car, _path[0], _path[1])
	for attempt in 3:   # on a busy PC the car may not have arrived yet: stand next to it again and retry
		await _wait(0.5)
		var side := car.global_position + car.global_transform.basis.x * 2.4
		_p.global_position = Vector3(side.x, _floor_y(side.x, side.z) + 0.2, side.z)
		_p.velocity = Vector3.ZERO
		await _wait(0.5)
		Game.request("enter_vehicle", [String(car.name)])
		await _wait(1.5)
		if _p.seat_vehicle == car:
			return true
	return false


static func _leave_car() -> void:
	if _p.seat_vehicle == null:
		return
	var car := _p.seat_vehicle as Vehicle
	car.test_input = {"b": 1.0}
	await _wait(1.0)
	car.test_input = {}
	Game.request("exit_vehicle", [String(car.name)])
	await _wait(1.0)


## Follow the lanes: aim at a point 9 m ahead, hold about 45 km/h (slower in junctions), and if stuck for
## 4 seconds put the car back on the road further on (counted).
static func _drive(dur: float) -> void:
	var car := _p.seat_vehicle as Vehicle
	if car == null:
		return
	var t := 0.0
	var stuck := 0.0
	var resets := 0
	var dist := 0.0
	var last := car.global_position
	var vmax := 0.0
	while t < dur and is_instance_valid(car):
		await _main.get_tree().physics_frame
		var d := _main.get_physics_process_delta_time()
		t += d
		var pos := Vector2(car.global_position.x, car.global_position.z)
		# nearest path point a little ahead of where we were
		var best := _path_i
		var bd := 1e9
		for i in range(_path_i, mini(_path_i + 30, _path.size())):
			var dd := _path[i].distance_to(pos)
			if dd < bd:
				bd = dd
				best = i
		_path_i = best
		var remain := 0.0
		for i in range(_path_i, _path.size() - 1):
			remain += _path[i].distance_to(_path[i + 1])
			if remain > 60.0:
				break
		if remain < 60.0:
			_extend_path()
		if _path_i > 400:   # keep the path short
			_path = _path.slice(_path_i - 2)
			_path_i = 2
		var target := _path[mini(_path_i + 1, _path.size() - 1)]
		for i in range(_path_i, _path.size()):
			target = _path[i]
			if _path[i].distance_to(pos) >= 9.0:
				break
		var local := car.global_transform.affine_inverse() * Vector3(target.x, car.global_position.y, target.y)
		var ang := atan2(-local.x, -local.z)
		var spd := car.linear_velocity.length()
		vmax = maxf(vmax, spd)
		var want := 12.5 if absf(ang) < 0.25 else 7.0
		var thr := clampf((want - spd) * 0.5, 0.0, 1.0)
		var brk := 1.0 if spd > want + 3.0 else 0.0
		car.test_input = {"t": thr, "b": brk, "s": clampf(ang * 2.2, -1.0, 1.0)}
		dist += car.global_position.distance_to(last)
		last = car.global_position
		stuck = stuck + d if spd < 1.0 else 0.0
		if stuck > 4.0:
			stuck = 0.0
			resets += 1
			_probe.mute(1.0)
			var j := mini(_path_i + 6, _path.size() - 2)
			_place_car(car, _path[j], _path[j + 1])
			_path_i = j
	car.test_input = {"b": 1.0}
	print("[hitch] %s drove %.0f m, top %.0f km/h, put back on the road %d times" % [_probe.tag, dist, vmax * 3.6, resets])


## Experiments (env BHR_HITCH_EXP), standing at the ranch, A/B in turns inside one run:
##   sort  - one extra node switches its processing on/off every picture (the engine then re-sorts its
##           list of processing nodes): what does that cost per picture?
static func _experiment(exper: String) -> void:
	_probe.mute(6.0)
	_p.global_position = Vector3(-198.0, _floor_y(-198.0, -6.0) + 0.2, -6.0)
	await _wait(5.0)
	print("[hitch] exp holds %s" % _anim_census())
	if exper == "sort":
		var dummy := Node.new()
		_main.add_child(dummy)
		var sum := {"a": [0.0, 0.0, 0.0, 0], "b": [0.0, 0.0, 0.0, 0]}
		for turn in 6:
			var on := turn % 2 == 1
			_probe.reset()
			var t := 0.0
			while t < 4.0:
				await _frame()
				t += _main.get_process_delta_time()
				if on:
					dummy.set_process(not dummy.is_processing())
					dummy.set_physics_process(not dummy.is_physics_processing())
			var r := _probe.read()
			var k := "b" if on else "a"
			sum[k][0] += float(r.engine_phys) + float(r.rest)
			sum[k][1] += float(r.node_proc)
			sum[k][2] += 1000.0 / maxf(float(r.fps), 1.0)
			sum[k][3] += 1
			print("[hitch] exp sort %s: picture %.1f ms, engine+rest %.2f ms, frame nodes %.2f ms, after %.2f ms" % [
				"TOGGLING" if on else "quiet   ", 1000.0 / maxf(float(r.fps), 1.0), float(r.engine_phys) + float(r.rest), float(r.node_proc), float(r.after)])
		for k: String in ["a", "b"]:
			var n := float(sum[k][3])
			print("[hitch] exp sort %s average: picture %.2f ms, engine+rest %.2f ms, frame nodes %.2f ms" % [k, sum[k][2] / n, sum[k][0] / n, sum[k][1] / n])
		dummy.queue_free()
	elif exper == "wake":
		await _exp_wake()
	elif exper.begins_with("skel"):
		await _exp_skel(exper)
	elif exper == "attach":
		await _exp_attach()
	elif exper == "save":
		await _exp_save()
	elif exper == "arrive":
		await _exp_arrive()


## How much does waking one sleeping person cost? Puts the winter sitters (or townsfolk) near the camera to
## sleep one by one, then wakes each and times: the process-mode switch, the first animate() call, and the
## after-work + drawing of the next picture.
static func _exp_wake() -> void:
	var folk: Array = []
	for n: Node in _main.get_tree().get_nodes_in_group("interactable"):
		var sp := (n.get_script() as Script).resource_path if n.get_script() != null else ""
		if sp.ends_with("winter_sitter.gd") or sp.ends_with("townsfolk.gd"):
			folk.append(n)
	var first: Node3D = null
	for n: Node in folk:
		if (n.get_script() as Script).resource_path.ends_with("winter_sitter.gd"):
			first = n as Node3D
			break
	if first == null:
		print("[hitch] exp wake: no sitters")
		return
	_probe.mute(5.0)
	var at := first.global_position + Vector3(6, 0, 6)
	_p.global_position = Vector3(at.x, _floor_y(at.x, at.z) + 0.2, at.z)
	await _wait(4.0)
	var near: Array = []
	for n: Node in folk:
		if (n as Node3D).global_position.distance_to(_p.global_position) < 45.0:
			near.append(n)
	print("[hitch] exp wake: %d people within 45 m" % near.size())
	for n: Node in near:
		var rig: CharacterRig = n.get("rig")
		if rig == null or rig.human == null:
			continue
		var hb := rig.human
		n.set_process(false)
		hb.process_mode = Node.PROCESS_MODE_DISABLED
		for k in 20:
			await _frame()
		_probe.reset()
		var t0 := Time.get_ticks_usec()
		hb.process_mode = Node.PROCESS_MODE_INHERIT
		var t1 := Time.get_ticks_usec()
		rig.animate(0.016, Vector3.ZERO, true, "sit" if String((n.get_script() as Script).resource_path).ends_with("winter_sitter.gd") else "walk")
		var t2 := Time.get_ticks_usec()
		n.set_process(true)
		await _frame()
		await _frame()
		var r := _probe.read()
		print("[hitch] exp wake %s: mode switch %.2f ms, first animate %.2f ms | next 2 pictures: frame nodes %.2f, after-work %.2f, render %.2f ms each" % [
			n.name, float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, float(r.node_proc), float(r.after), float(r.render)])
		for k in 20:
			await _frame()
		_probe.reset()
		for k in 20:
			await _frame()
		var q := _probe.read()
		print("[hitch] exp wake %s: settled: frame nodes %.2f, after-work %.2f, render %.2f ms" % [n.name, float(q.node_proc), float(q.after), float(q.render)])


## Skeletons of people that animate in steps: what does the skeleton's own every-picture update cost?
## A = HumanBody.step_skeletons off (every awake skeleton re-poses every picture, as before), B = on (stepped
## bodies update their skeleton only when the animation moves on). Old Town plaza, A/B in turns.
static func _exp_skel(exper: String) -> void:
	_probe.mute(6.0)
	_p.global_position = Vector3(176.0, _floor_y(176.0, 42.0) + 0.2, 42.0)
	await _wait(5.0)
	print("[hitch] exp holds %s" % _anim_census())
	var sum := {"a": [0.0, 0.0, 0.0, 0], "b": [0.0, 0.0, 0.0, 0]}
	for turn in 8:
		var on := turn % 2 == 1
		(HumanBody as GDScript).set("step_skeletons", on)   # (looked up by name: older bodies lack it)
		var switched := 0
		for hb: Node in _main.get_tree().root.find_children("*", "HumanBody", true, false):
			var h := hb as HumanBody
			if h.anim != null and h.can_process():
				h.call("set_stepped", h.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL)
				if h.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
					switched += 1
		await _wait(0.3)
		_probe.reset()
		await _wait(4.0)
		var r := _probe.read()
		var k := "b" if on else "a"
		sum[k][0] += float(r.after)
		sum[k][1] += float(r.node_proc)
		sum[k][2] += 1000.0 / maxf(float(r.fps), 1.0)
		sum[k][3] += 1
		print("[hitch] exp %s %s (%d stepped bodies): picture %.1f ms, after-work %.2f ms, frame nodes %.2f ms, render %.2f ms" % [
			exper, "stepped skeletons" if on else "every picture    ", switched, 1000.0 / maxf(float(r.fps), 1.0), float(r.after), float(r.node_proc), float(r.render)])
	for k: String in ["a", "b"]:
		var n := float(sum[k][3])
		print("[hitch] exp %s %s average: picture %.2f ms, after-work %.2f ms, frame nodes %.2f ms" % [exper, k, sum[k][2] / n, sum[k][0] / n, sum[k][1] / n])
	(HumanBody as GDScript).set("step_skeletons", true)


## What hangs on the bones: per awake skeleton, how many bone attachments, on how many different bones, and
## how many of them carry nothing visible. Then A/B: those attachments taken out of the tree for a moment
## (after-work with and without them). Old Town plaza.
static func _exp_attach() -> void:
	_probe.mute(6.0)
	_p.global_position = Vector3(176.0, _floor_y(176.0, 42.0) + 0.2, 42.0)
	await _wait(5.0)
	var skels: Array = []
	var total := 0
	var empty := 0
	var bones_used := 0
	var shown := 0
	for sk: Node in _main.get_tree().root.find_children("*", "Skeleton3D", true, false):
		if not sk.can_process():
			continue
		skels.append(sk)
		var seen := {}
		var names: PackedStringArray = []
		for c: Node in sk.get_children():
			if c is BoneAttachment3D:
				total += 1
				seen[(c as BoneAttachment3D).bone_name] = true
				var vis := false
				for g: Node in c.find_children("*", "GeometryInstance3D", true, false):
					if (g as GeometryInstance3D).is_visible_in_tree():
						vis = true
						break
				if not vis:
					empty += 1
				if shown < 2:
					names.append("%s%s" % [c.name, "" if vis else "(empty)"])
		bones_used += seen.size()
		if shown < 2:
			shown += 1
			print("[hitch] exp attach %s: %s" % [sk.get_parent().get_parent().name, ", ".join(names)])
	print("[hitch] exp attach: %d awake skeletons, %d bone attachments on %d different bones, %d carry nothing visible" % [skels.size(), total, bones_used, empty])
	var sum := {"a": [0.0, 0], "b": [0.0, 0]}
	for turn in 8:
		var on := turn % 2 == 1
		var taken: Array = []
		if on:
			for sk: Node in skels:
				if not is_instance_valid(sk):
					continue
				for c: Node in sk.get_children():
					if c is BoneAttachment3D:
						taken.append([sk, c, c.get_index()])
			for t: Array in taken:
				(t[0] as Node).remove_child(t[1])
		await _wait(0.3)
		_probe.reset()
		await _wait(3.0)
		var r := _probe.read()
		for i in range(taken.size() - 1, -1, -1):
			var t: Array = taken[i]
			if is_instance_valid(t[0]) and is_instance_valid(t[1]):
				(t[0] as Node).add_child(t[1])
				(t[0] as Node).move_child(t[1], mini(int(t[2]), (t[0] as Node).get_child_count() - 1))
		var k := "b" if on else "a"
		sum[k][0] += float(r.after)
		sum[k][1] += 1
		print("[hitch] exp attach %s: after-work %.2f ms, frame nodes %.2f, render %.2f" % ["WITHOUT attachments" if on else "as is              ", float(r.after), float(r.node_proc), float(r.render)])
	print("[hitch] exp attach averages: after-work as is %.2f ms, without attachments %.2f ms" % [sum.a[0] / sum.a[1], sum.b[0] / sum.b[1]])


## Events bus and Game signals: how often each one fires (signals fired every picture to many listeners).
static var _bus: Dictionary = {}


static func _bus_listen() -> void:
	for src: Object in [Events, Game]:
		for sig: Dictionary in src.get_signal_list():
			var nm := String(sig.name)
			var key := "%s.%s" % ["Events" if src == Events else "Game", nm]
			var argc: int = (sig.args as Array).size()
			if argc > 5:
				continue
			_bus[key] = [0, src.get_signal_connection_list(nm).size()]
			var cb := func() -> void:
				(_bus[key] as Array)[0] += 1
			src.connect(nm, cb if argc == 0 else cb.unbind(argc))


static func _bus_reset() -> void:
	for k: String in _bus:
		(_bus[k] as Array)[0] = 0


static func _bus_report(tag: String, secs: float) -> void:
	var rows: Array = []
	for k: String in _bus:
		var n: int = (_bus[k] as Array)[0]
		if n > 0:
			rows.append([float(n) / maxf(secs, 0.1), k, (_bus[k] as Array)[1]])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	var parts: PackedStringArray = []
	for r: Array in rows.slice(0, 8):
		parts.append("%s %.1f/s (%d listeners)" % [r[1], r[0], r[2]])
	print("[hitch] %s signals: %s" % [tag, ", ".join(parts)])


## Running tweens, timers waiting (scene-tree timers cannot be listed, Timer nodes can).
static func _timer_census() -> String:
	var tw := _main.get_tree().get_processed_tweens()
	var timers := 0
	var running := 0
	for t: Node in _main.get_tree().root.find_children("*", "Timer", true, false):
		timers += 1
		if not (t as Timer).is_stopped():
			running += 1
	return "%d tweens running, %d Timer nodes (%d running)" % [tw.size(), timers, running]


## The 10-minute autosave on the host: how long do its parts take? Only with `--save-dir NAME` (a throwaway
## folder, never the real saves) and without --nosave.
static func _exp_save() -> void:
	if not Game.save_dir.begins_with("user://saves_"):
		print("[hitch] exp save: needs --save-dir NAME (never the real saves)")
		return
	var was: bool = Settings.cl_nosave
	Settings.cl_nosave = false   # only for the throwaway folder checked above
	for rep in 5:
		var t0 := Time.get_ticks_usec()
		var d := Game.full_state()
		var t1 := Time.get_ticks_usec()
		var txt := JSON.stringify(d)
		var t2 := Time.get_ticks_usec()
		var ok := Game.save_game()
		var t3 := Time.get_ticks_usec()
		print("[hitch] exp save: state %.1f ms, to text %.1f ms (%d KB), whole save_game() %.1f ms (ok=%s)" % [
			float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, txt.length() / 1024, float(t3 - t2) / 1000.0, str(ok)])
		await _wait(1.0)
	Settings.cl_nosave = was


## What one arrival at a task costs (it showed as a 26-32 ms picture in every tour): the chime, then a gold
## puff, each timed, and the next pictures' split. Then the same again (second time = already set up).
static func _exp_arrive() -> void:
	var pos := _p.global_position + Vector3(0, 1.2, -3)
	for rep in 2:
		_probe.reset()
		await _frame()
		var t0 := Time.get_ticks_usec()
		SoundDirector.ui("mission_tick")
		var t1 := Time.get_ticks_usec()
		Burst.spawn(_main, pos, Color("#d9962b"), 26, 4.5, 0.16, 0.9, -5.0, 2.0)
		var t2 := Time.get_ticks_usec()
		await _frame()
		await _frame()
		var r := _probe.read()
		print("[hitch] exp arrive %d: chime %.2f ms, gold puff %.2f ms | next 2 pictures: frame nodes %.2f, after %.2f, render %.2f ms each, pipelines so far %d" % [
			rep + 1, float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, float(r.node_proc), float(r.after), float(r.render), PerfProbe._pipelines()])
		await _wait(2.0)
