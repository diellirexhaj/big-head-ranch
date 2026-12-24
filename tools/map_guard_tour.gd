extends RefCounted
## `-- --newmap --shot mapguard`: the ground guard's proof. Teleports the local player to the middle of ten far
## districts, one after the other, and watches it for 2.5 s each: it must never be lower than the plan's surface
## minus 0.5 m (no falling through ground that is not solid yet). Prints `[mapguard] ...` and `[mapguard] DONE fails=N`.

const Guard := preload("res://scripts/mapplan/ground_guard.gd")


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	await tree.create_timer(4.0).timeout
	var spots: Array = []
	for ds: Dictionary in MapPlan.districts():
		var poly: Array = ds["poly"]
		var c := Vector2.ZERO
		for q: Array in poly:
			c += Vector2(float(q[0]), float(q[1]))
		c /= maxf(float(poly.size()), 1.0)
		var nr := MapPlan.nearest_road(c.x, c.y)
		if nr.is_empty():
			continue
		var at: Vector3 = nr["point"]
		spots.append([String(ds["id"]), Vector2(at.x, at.z)])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector2).length() > (b[1] as Vector2).length())
	var fails := 0
	var n := 0
	for row: Array in spots:
		if n >= 10:
			break
		n += 1
		var q: Vector2 = row[1]
		var s := MapPlan.surface_height(q.x, q.y)
		p.global_position = Vector3(q.x, s + 0.3, q.y)
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
		var held0 := Guard.held_frames
		var lowest := INF
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2500:
			await tree.physics_frame
			var pp := p.global_position
			lowest = minf(lowest, pp.y - MapPlan.surface_height(pp.x, pp.z))
		var ok := lowest >= -0.5
		if not ok:
			fails += 1
		print("[mapguard] %-10s (%d, %d): lowest %.2f m against the surface, held %d frames: %s" % [String(row[0]), int(q.x), int(q.y), lowest, Guard.held_frames - held0, "PASS" if ok else "FAIL"])
	fails += await _runway(tree, p)
	print("[mapguard] DONE fails=%d (%d teleports + the runway's east end)" % [fails, n])
	await tree.create_timer(0.3).timeout
	tree.quit()


## The east end of runway 09/27 lies within the rim's width of the map's edge: nothing may stand on it (the rim's
## wood starts beyond the airfield's ramp) and its ground must be the airfield's level. Rays straight down every 5 m
## over x 1700..2030 on the runway's centre line and both edges, with the player standing beside it (so the solid
## trees and ground tiles round it are built).
static func _runway(tree: SceneTree, p: Node3D) -> int:
	var rw: Dictionary = {}
	for f: Dictionary in MapPlan.features():
		if String(f.get("id", "")) == "runway":
			rw = f
	if rw.is_empty():
		print("[mapguard] runway: not in the plan - skipped")
		return 0
	var pts: Array = rw["pts"]
	var zc := float((pts[1] as Array)[1])
	var half := float(rw.get("w", 30.0)) * 0.5
	var s := MapPlan.surface_height(1990.0, zc - half - 20.0)
	p.global_position = Vector3(1990.0, s + 0.3, zc - half - 20.0)
	await tree.create_timer(3.0).timeout
	var space := p.get_world_3d().direct_space_state
	var hits := 0
	var lowest := INF
	var highest := -INF
	var names: Array[String] = []
	var x := 1700.0
	while x <= 2030.0:
		for dz: float in [-half + 1.0, 0.0, half - 1.0]:
			var z := zc + dz
			var sh := MapPlan.surface_height(x, z)
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, sh + 40.0, z), Vector3(x, sh - 3.0, z))
			q.exclude = [(p as CollisionObject3D).get_rid()]
			var r := space.intersect_ray(q)
			if r.is_empty():
				continue
			var hy := float((r["position"] as Vector3).y)
			lowest = minf(lowest, hy - sh)
			highest = maxf(highest, hy - sh)
			if hy > sh + 0.5:
				hits += 1
				var c := r["collider"] as Node
				var nm := String(c.get_path()) if c != null else "?"
				if names.size() < 6 and not names.has(nm):
					names.append(nm)
		x += 5.0
	var ok := hits == 0 and highest <= 0.5
	print("[mapguard] runway east end (x 1700..2030, z %.0f): ground %.2f..%.2f m against the plan, things standing on it %d %s: %s" % [zc, lowest, highest, hits, str(names), "PASS" if ok else "FAIL"])
	return 0 if ok else 1
