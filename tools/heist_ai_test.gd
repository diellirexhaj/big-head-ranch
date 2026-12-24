extends RefCounted
## Police AI soak test (`-- --host --new --nosave --shot heistai`, works headless with --fixed-fps 60).
## Puts the wanted player at many places round town (on roads, behind buildings, in parks, next to
## trees), lets three police cars chase for a while and reports, per car, whether it reached the
## player, how often it had to back up, and whether it had to be respawned. Bust/escape are switched
## off so every chase runs the full time. Prints "[heistai] DONE stuck=N" at the end.
## A car counts as arrived when it got within 12 m, or when it ended up parked in the queue behind
## the other cruisers (within 22 m and standing). `--shot heistai_s6` runs only spot 6, with a
## line every 5 s; add `_dbg` for the police cars' own debug lines.

const CHASE_TIME := 30.0
const REACH := 12.0
const QUEUE := 22.0


static func run(main: Node, p: Node3D, count: int = 18) -> void:
	var tree := main.get_tree()
	var heist: Heist = tree.get_first_node_in_group("heist")
	Game.minutes = 12.0 * 60.0
	Heist.test_no_end = true
	Heist.road_log = true
	var mode := Settings.cl_shot
	PoliceCar.debug = mode.contains("dbg")
	var only := -1
	for part in mode.split("_"):
		if part.begins_with("s") and part.substr(1).is_valid_int():
			only = int(part.substr(1))
	var me := Net.my_id()
	var spots := _spots(p.get_world_3d().direct_space_state, count)
	var stuck_cars := 0
	var queued_cars := 0
	var lost: Array[String] = []
	var total_cars := 0
	var reach_times: Array = []
	for si in spots.size():
		if only >= 0 and si != only:
			continue
		var spot: Vector3 = spots[si]
		p.global_position = spot + Vector3(0, 0.4, 0)
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
		await tree.physics_frame
		Game.add_wanted(me, 3, "a police AI test")
		heist.fast_dispatch(me)
		var t := 0.0
		var reached: Dictionary = {}
		var min_d: Dictionary = {}
		var said := 0
		while t < CHASE_TIME:
			await tree.physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
			if only >= 0 and int(t / 5.0) > said:
				said = int(t / 5.0)
				for c in heist.police.values():
					print("[heistai] t=%.0f %s" % [t, _where(c as PoliceCar, spot)])
			# keep the player put (no input in a test)
			p.global_position = Vector3(spot.x, p.global_position.y, spot.z)
			for c in heist.police.values():
				var pc := c as PoliceCar
				var d := Vector2(pc.global_position.x - spot.x, pc.global_position.z - spot.z).length()
				min_d[pc.id] = minf(float(min_d.get(pc.id, INF)), d)
				if d < REACH and not reached.has(pc.id):
					reached[pc.id] = t
		var line := "[heistai] spot %d %s:" % [si, str(Vector3i(spot))]
		for c in heist.police.values():
			var pc := c as PoliceCar
			total_cars += 1
			var ok := reached.has(pc.id)
			var end_d := Vector2(pc.global_position.x - spot.x, pc.global_position.z - spot.z).length()
			var queued := not ok and end_d < QUEUE and absf(pc.speed) < 1.0
			if ok:
				reach_times.append(float(reached[pc.id]))
			elif queued:
				queued_cars += 1
			else:
				stuck_cars += 1
				lost.append("[heistai]   spot %d %s" % [si, _where(pc, spot)])
			line += " [car%d %s min=%.0f rev=%d respawn=%d unstuck=%d]" % [pc.id, ("reached %.0fs" % float(reached[pc.id])) if ok else ("queued behind the others" if queued else "NOT REACHED"), float(min_d.get(pc.id, INF)), pc.reversals, pc.respawns, pc.unstucks]
			if not ok:
				line += " last=%s" % str(Vector3i(pc.global_position))
		print(line)
		for l in lost:
			print(l)
		lost.clear()
		Game.end_wanted(me, false)
		heist.clear_police()
		await tree.physics_frame
	reach_times.sort()
	var med: float = reach_times[reach_times.size() / 2] if not reach_times.is_empty() else -1.0
	print("[heistai] DONE stuck=%d of %d cars, queued=%d, median time to reach %.1fs, road fixes=%d" % [stuck_cars, total_cars, queued_cars, med, Heist.road_fixes])
	Heist.test_no_end = false
	Heist.road_log = false
	tree.quit()


## Where a police car is and what it is following right now.
static func _where(pc: PoliceCar, spot: Vector3) -> String:
	var pos := pc.global_position
	var s := "car%d at %s, %.0f m away, speed %.1f, stuck %.1f s, %s" % [pc.id, str(Vector3i(pos)), Vector2(pos.x - spot.x, pos.z - spot.z).length(), pc.speed, pc.stuck_total, "straight at the target" if pc._direct else "path %d/%d" % [pc._path_i, pc._path.size()]]
	if not pc._direct and pc._path_i < pc._path.size():
		s += " next %s end %s" % [str(Vector3i(pc._path[pc._path_i])), str(Vector3i(pc._path[pc._path.size() - 1]))]
	return s


## Test spots: road points pushed sideways into the blocks (behind buildings, parks, yards), on the ground
## and not inside anything solid.
static func _spots(space: PhysicsDirectSpaceState3D, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var out: Array = []
	var tries := 0
	while out.size() < count and tries < 4000:
		tries += 1
		var rt: Dictionary = TrafficCar.routes[rng.randi() % TrafficCar.routes.size()]
		var pts: PackedVector2Array = rt.pts
		var i := rng.randi() % pts.size()
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var side := (b - a).normalized().orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var off: float = [0.0, 9.0, 16.0, 24.0][out.size() % 4]
		var q := a + side * off
		if absf(q.x) > MapBuilder.HALF - 30.0 or absf(q.y) > MapBuilder.HALF - 30.0:
			continue
		var pos := Vector3(q.x, MapBuilder.height(q.x, q.y), q.y)
		var sq := PhysicsShapeQueryParameters3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 1.2
		sq.shape = sh
		sq.transform = Transform3D(Basis(), pos + Vector3(0, 1.4, 0))
		sq.collision_mask = 1
		if not space.intersect_shape(sq, 1).is_empty():
			continue
		var far := true
		for o in out:
			if (o as Vector3).distance_to(pos) < 40.0:
				far = false
		if far:
			out.append(pos)
	return out
