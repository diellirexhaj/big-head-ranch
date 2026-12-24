extends RefCounted
## The proof corner's picture tour (`-- --host --new --nosave --newmap --shot mapcorner`): six fixed cameras on the
## Mistletoe Court corner of Maple Hill and the numbers that go with them (docs/full/MAP_PLAN.md, section 4).
## The road builder (C) and the lot builder (D) both run THIS tour, so their proofs can be compared.
## Pictures: shots/full/map_corner_<view>.png. Lines: `[mapcorner] ...`. Test tool only.

const COURT_X := 70.0                                # Mistletoe Court runs north from Sugarplum Street at this x of the corner
const VIEWS := [
	# all x, z are measured from the north-west corner of MapPlan.proof_corner()
	# [name, orthographic size (0 = perspective), camera x, height above the ground there, camera z, look-at x, height above the ground there, look-at z]
	["top", 200.0, 115.0, 260.0, 90.0, 115.0, 0.0, 90.0],
	["junction", 0.0, 216.0, 2.4, 142.0, 130.0, 1.2, 135.0],
	["climb", 0.0, 73.0, 2.0, 149.0, 70.0, 1.5, 45.0],
	["circle", 0.0, 78.0, 9.0, 77.0, 70.0, 0.5, 45.0],
	["side", 0.0, 96.0, 1.5, 85.0, 40.0, 2.5, 83.0],
	["fence", 0.0, 54.0, 1.9, 123.0, 50.0, 2.0, 59.0],
]


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	if not MapPlan.on():
		print("[mapcorner] the new map is off: start the game with `-- --newmap` (after `--shot mapcorner`)")
		tree.quit()
		return
	await tree.create_timer(4.0).timeout
	main.get_node("/root/Game").set("minutes", 13.0 * 60.0)
	var rect := MapPlan.proof_corner()
	var o := rect.position
	if p:
		p.global_position = Vector3(o.x + 208.0, MapPlan.surface_height(o.x + 208.0, o.y + 135.0) + 0.4, o.y + 135.0)
	# --- numbers first
	var bad := MapPlan.selftest()
	print("[mapcorner] plan self-test: %s" % ("PASS" if bad.is_empty() else "FAIL " + "; ".join(PackedStringArray(bad))))
	var audit := load("res://tools/map_audit.gd") as GDScript
	var road_bad: Array = audit.call("plan_selftest")
	print("[mapcorner] audit, roads of the whole plan: %d findings" % road_bad.size())
	await tree.physics_frame
	await tree.physics_frame
	var scene: Dictionary = audit.call("scene_findings", world, audit.call("plan_roads"), func(x: float, z: float) -> float: return MapPlan.height(x, z), {"bounds": rect})
	print("[mapcorner] audit, things in the corner: %d on road, %d floating, %d sunk" % [(scene["on_road"] as Array).size(), (scene["floating"] as Array).size(), (scene["sunk"] as Array).size()])
	for key: String in ["on_road", "floating", "sunk"]:
		var rows: Array = scene[key]
		for i in mini(rows.size(), 8):
			var row: Dictionary = rows[i]
			print("[mapcorner]   %s: %s at %s (%s)" % [key, String(row.get("what", "")), str(row.get("pos", "")), String(row.get("owner", ""))])
	_houses(world, rect)
	_road_heights(world, o)
	# --- pictures
	var cam := Camera3D.new()
	cam.far = 1500.0
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	cam.current = true
	for v: Array in VIEWS:
		var from := Vector3(o.x + float(v[2]), MapPlan.surface_height(o.x + float(v[2]), o.y + float(v[4])) + float(v[3]), o.y + float(v[4]))
		var to := Vector3(o.x + float(v[5]), MapPlan.surface_height(o.x + float(v[5]), o.y + float(v[7])) + float(v[6]), o.y + float(v[7]))
		if float(v[1]) > 0.0:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = float(v[1])
			cam.global_position = from
			cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 62.0
			cam.global_position = from
			cam.look_at(to, Vector3.UP)
		await tree.create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		print("[mapcorner] view=%s draw_calls=%d objects=%d triangles=%d" % [String(v[0]), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
		main.get_viewport().get_texture().get_image().save_png("res://shots/full/map_corner_%s.png" % String(v[0]))
	print("[mapcorner] DONE")
	tree.quit()


## What stands under a point: the height of the first solid thing a ray from above meets (NAN: nothing there).
static func _hit_y(world: Node3D, x: float, z: float, from_y: float) -> float:
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, from_y - 60.0, z), 1)
	var hit := space.intersect_ray(q)
	return float((hit["position"] as Vector3).y) if not hit.is_empty() else NAN


## Every house lot in the corner: is the solid ground at the four corners of its building box at floor height?
static func _houses(world: Node3D, rect: Rect2) -> void:
	var n := 0
	var missing := 0
	var worst := 0.0
	for l: Dictionary in MapPlan.lots("", "house"):
		var b: Dictionary = l["bld"]
		if not rect.has_point(Vector2(float(b["x"]), float(b["z"]))):
			continue
		n += 1
		var floor_y := float(l["y"]) + MapPlan.PAD_LIFT
		var fx := float(l["face"][0])
		var fz := float(l["face"][1])
		for sx: float in [-0.5, 0.5]:
			for sz: float in [-0.5, 0.5]:
				var cx := float(b["x"]) + fz * sx * float(b["w"]) + fx * sz * float(b["d"])
				var cz := float(b["z"]) - fx * sx * float(b["w"]) + fz * sz * float(b["d"])
				var y := _hit_y(world, cx, cz, floor_y + 30.0)
				if is_nan(y):
					missing += 1
				else:
					worst = maxf(worst, absf(MapPlan.height(cx, cz) - floor_y))
	print("[mapcorner] house lots in the corner: %d; plan ground under the box corners is within %.3f m of the floor; %d corners have nothing solid under them" % [n, worst, missing])


## Ten points of Mistletoe Court: the solid road surface against the road's height in the plan.
static func _road_heights(world: Node3D, o: Vector2) -> void:
	var worst := 0.0
	var missing := 0
	for i in 10:
		var x := o.x + COURT_X
		var z := o.y + 131.0 - float(i) * 9.0
		var want := MapPlan.surface_height(x, z)
		var y := _hit_y(world, x, z, want + 20.0)
		if is_nan(y):
			missing += 1
		else:
			worst = maxf(worst, absf(y - want))
	print("[mapcorner] Mistletoe Court: the road surface is within %.3f m of the plan at %d of 10 points (%d have nothing solid)" % [worst, 10 - missing, missing])
