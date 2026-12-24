class_name CityCheck
extends RefCounted
## New Evergreen (city seat), test only: is there solid ground under every driving lane, and is every lane
## free of things a car would hit? Used by `--shot ext_city_test`.

static func lanes() -> Array:
	# rows [from, to] along the middle of each driving lane (x, z)
	var out: Array = []
	for s: float in [-1.8, 1.8]:
		out.append([Vector2(172, CityPlan.AVE_Z + s), Vector2(358, CityPlan.AVE_Z + s)])
		for x: float in CityPlan.CROSS_X:
			out.append([Vector2(x + s, 302), Vector2(x + s, 356)])
		out.append([Vector2(CityPlan.GATE_X + s, 302), Vector2(CityPlan.GATE_X + s, 322)])
	return out


static func drive_test(player: Node3D) -> Array[String]:
	var fails: Array[String] = []
	if player == null:
		return fails
	var tree := player.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	var space := player.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.0, 1.8)
	var lo := 1e9
	var hi := -1e9
	var holes := 0
	var blocked := 0
	var first := ""
	for row: Array in lanes():
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var n := int(a.distance_to(b) / 2.0)
		for i in n + 1:
			var p := a.lerp(b, float(i) / float(n))
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 40.0, p.y), Vector3(p.x, -20.0, p.y), 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				holes += 1
				continue
			var y: float = (hit["position"] as Vector3).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = box
			sq.collision_mask = 1
			sq.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.9, p.y))
			if not space.intersect_shape(sq, 1).is_empty():
				blocked += 1
				if first == "":
					first = "%.0f,%.0f" % [p.x, p.y]
	if holes > 0:
		fails.append("no ground under %d lane points" % holes)
	if hi - lo > 0.6:
		fails.append("street surface is not level: %.2f to %.2f" % [lo, hi])
	if blocked > 0:
		fails.append("%d lane points are blocked for cars, first at %s" % [blocked, first])
	print("[city] lanes checked, ground height %.2f to %.2f, holes %d, blocked %d" % [lo, hi, holes, blocked])
	return fails
