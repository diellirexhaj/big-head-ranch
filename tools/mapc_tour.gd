extends RefCounted
## Package C (roads of the new map) proof tour: `-- --newmap --shot mapc` (all), `mapc_pics` (pictures only),
## `mapc_drive` (drive log only). The roads themselves are built by the game (plan_world.gd); this tour hides
## what the feature seats still build at their old places, lays a plain test ground from MapPlan.height() under
## the proof corner (docs/full/MAP_PLAN.md section 4) and Holly Street up to the ring roundabout when the ground
## builder's ground is not there yet, takes the pictures, drives a pickup and prints the numbers.
## Test tool only: nothing here runs in the game. Pictures: shots/full/mapc_*.png. Numbers: lines with [mapc].

const Roads := preload("res://scripts/mapplan/plan_roads.gd")
const Junctions := preload("res://scripts/mapplan/plan_junctions.gd")
const Signs := preload("res://scripts/mapplan/plan_signs.gd")
const UP := 0.0
const CORNER := Rect2(-200, -235, 230, 180)
const AREAS: Array = [Rect2(-245, -280, 320, 270), Rect2(-215, -505, 260, 235)]
const JOLT_LIMIT := 3.0   # m/s^2: the body of the car may not be thrown up or down harder than this on a road

static var _main: Node
static var _tree: SceneTree
static var _world: Node3D
static var _box: Node3D
static var _cam: Camera3D
static var _space: PhysicsDirectSpaceState3D


static func run(main: Node, p: Node3D) -> void:
	_main = main
	_tree = main.get_tree()
	_world = main.get("world") as Node3D
	var mode := String(main.get_node("/root/Settings").get("cl_shot"))
	if not MapPlan.on():
		print("[mapc] start the game with `-- --newmap --shot mapc`: this tour needs the new map")
		_tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	main.get_node("/root/Game").set("minutes", 13.0 * 60.0)
	for f: String in MapPlan.selftest():
		print("[mapc] PLAN SELFTEST: ", f)
	for f: String in Roads.selftest():
		print("[mapc] ROADS SELFTEST: ", f)
	# --- only the new map: hide (and make untouchable) what still stands at its old place
	var hidden: Array = []
	for ch in _world.get_children():
		var nm := String(ch.name)
		# (PlanYard is master's stand-in ground on an 8 m grid while the ground builder's part is not here: hidden,
		# this tour lays its own finer test ground pressed under the roads)
		if not (ch is Node3D) or ch is Light3D or (nm.begins_with("Plan") and nm != "PlanYard") or ["Players", "Vehicles"].has(nm) or nm.to_lower().contains("snow"):
			continue
		(ch as Node3D).visible = false
		_untouchable(ch)
		hidden.append(nm)
	print("[mapc] hidden for this tour (old places): %d nodes: %s" % [hidden.size(), ", ".join(hidden.slice(0, 40))])
	_box = _world
	print("[mapc] roads as the game built them: %s | %s | %s" % [str(Roads.last_stats), str(Junctions.last_stats), str(Signs.last_stats)])
	for i in 3:
		await _tree.physics_frame
	_space = _world.get_world_3d().direct_space_state
	if _world.get_node_or_null("PlanGround") == null:
		_ground(TR(AREAS[0]), 2.0)
		_ground(TR(AREAS[1]), 3.0)
	else:
		print("[mapc] the ground builder's ground is there: no test ground")
	for i in 3:
		await _tree.physics_frame
	var p0 := T(Vector3(-236.0, 0.0, -30.0))
	p.global_position = Vector3(p0.x, UP + _floor(p0.x, p0.z) + 1.0, p0.z)
	p.visible = false
	_cam = Camera3D.new()
	_cam.far = 2500.0
	_world.add_child(_cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", _cam)
	_cam.current = true
	_numbers()
	if mode == "mapc_ride" or mode == "mapc_region":
		await (load("res://tools/%s.gd" % mode) as GDScript).call("run")
		print("[mapc] DONE")
		await _tree.create_timer(0.3).timeout
		_tree.quit()
		return
	if mode != "mapc_drive" and DisplayServer.get_name() != "headless":
		await _pictures()
	if mode != "mapc_pics":
		await _drive()
	if mode == "mapc" or mode == "mapc_drive":
		await (load("res://tools/mapc_ride.gd") as GDScript).call("run")
	if mode == "mapc":
		await (load("res://tools/mapc_region.gd") as GDScript).call("run")
	_whole_region()
	print("[mapc] DONE")
	await _tree.create_timer(0.3).timeout
	_tree.quit()


# ------------------------------------------------------------------ helpers
## A point of the town frame (the frame the plan is written in; this tour's numbers) in the game's coordinates.
static func T(v: Vector3) -> Vector3:
	var o := MapPlan.origin()
	return Vector3(v.x + o.x, v.y, v.z + o.y)


static func TR(r: Rect2) -> Rect2:
	return Rect2(r.position + MapPlan.origin(), r.size)


static func _untouchable(n: Node) -> void:
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0
	for c in n.get_children():
		_untouchable(c)


## Height (plan metres) of whatever is solid at a point of the sandbox.
static func _floor(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, UP + 150.0, z), Vector3(x, UP - 60.0, z), 1)
	var hit := _space.intersect_ray(q)
	if hit.is_empty():
		return MapPlan.height(x, z)
	return (hit["position"] as Vector3).y - UP


## Plain snow ground from the plan's heights, for the tour only (package B builds the real one). Where the plan's
## ground would stand above a road surface it is pressed under it, and that is counted: those are the places
## where the plan's heights and a drivable road disagree.
static func _ground(rect: Rect2, step: float) -> void:
	var nx := int(rect.size.x / step) + 1
	var nz := int(rect.size.y / step) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pokes := 0
	var worst := 0.0
	var worst_at := Vector2.ZERO
	for iz in nz:
		for ix in nx:
			var x := rect.position.x + float(ix) * step
			var z := rect.position.y + float(iz) * step
			var h := MapPlan.height(x, z)
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, UP + h + 8.0, z), Vector3(x, UP + h - 8.0, z), 1)
			var hit := _space.intersect_ray(q)
			if not hit.is_empty():
				var ry := (hit["position"] as Vector3).y - UP
				var body: Object = hit["collider"]
				if h > ry - 0.02:
					if body != null and String(body.get_meta("surface", "")) != "snow":
						pokes += 1
						if h - ry > worst:
							worst = h - ry
							worst_at = Vector2(x, z)
					h = ry - 0.12
			st.set_uv(Vector2(x, z) * 0.05)
			st.add_vertex(Vector3(x, h, z))
	for iz in nz - 1:
		for ix in nx - 1:
			var i := iz * nx + ix
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + nx)
			st.add_index(i + 1)
			st.add_index(i + nx + 1)
			st.add_index(i + nx)
	st.generate_normals()
	var mesh := st.commit()
	var holder := Node3D.new()
	holder.name = "TestGround"
	_world.add_child(holder)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Toon.mat(Color("#e6ecf4"), 1.0)
	holder.add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	holder.add_child(sb)
	print("[mapc] test ground %s step %.0f m: the plan's ground stands above a road surface at %d of %d points (worst %.2f m at %.0f, %.0f)" % [str(rect), step, pokes, nx * nz, worst, worst_at.x, worst_at.y])


static func _numbers() -> void:
	var a: GDScript = load("res://tools/map_audit.gd")
	# the plan's roads as the audit tool itself lists them (whole streets), and as they are built (pieces that end
	# at a roundabout's ring, the ring a road of its own)
	var lists := {"the audit's own list (whole streets)": a.call("plan_roads"), "the built pieces (roads end at a roundabout's ring)": Roads.audit_roads()}
	var hf := func(x: float, z: float) -> float: return MapPlan.height(x, z) + UP
	for label: String in lists:
		var roads: Array = lists[label]
		var rf: Dictionary = a.call("road_findings", roads, [])
		print("[mapc] audit, roads of the plan, %s (%d): dead ends %d | islands %d | bad junctions %d" % [label, roads.size(), (rf["dead_ends"] as Array).size(), (rf["islands"] as Array).size(), (rf["bad_junctions"] as Array).size()])
		for key: String in ["dead_ends", "islands", "bad_junctions"]:
			var shown := 0
			for f: Dictionary in rf[key]:
				if shown < 8:
					print("[mapc]   %s @ (%d, %d): %s - %s" % [key, int((f["pos"] as Vector2).x), int((f["pos"] as Vector2).y), f["road"], f["what"]])
				shown += 1
		for where: String in ["corner", "region"]:
			var opts := {"limit": 5000.0, "skip_top": ["TestGround", "Players", "Vehicles", "PlanRoads", "PlanJunctions"]}
			if where == "corner":
				opts["bounds"] = MapPlan.proof_corner()
			var t0 := Time.get_ticks_msec()
			var sf: Dictionary = a.call("scene_findings", _box, roads, hf, opts)
			print("[mapc] audit, what is built, %s, %s: on road %d | floating %d | sunk %d  (%d things judged, %d ms)" % [where, label, (sf["on_road"] as Array).size(), (sf["floating"] as Array).size(), (sf["sunk"] as Array).size(),
				int(((a.get("last_stats") if a.get("last_stats") is Dictionary else {}) as Dictionary).get("judged", 0)), Time.get_ticks_msec() - t0])
			for key: String in ["on_road", "floating", "sunk"]:
				var shown := 0
				for f: Dictionary in sf[key]:
					if shown < 10:
						print("[mapc]   %s @ %s [%s] %s" % [key, str((f["pos"] as Vector3).snapped(Vector3.ONE * 0.1)), f["owner"], f["what"]])
					shown += 1
	_deck_check()
	# road mesh against the plan's heights along Mistletoe Court
	var e128 := _edge_named("Mistletoe Court")
	if e128 >= 0:
		var worst := 0.0
		var n := 0
		for q: Array in MapPlan.edge(e128)["pts"]:
			var lay_a := Junctions.arm(int(MapPlan.edge(e128)["a"]), e128)
			var lay_b := Junctions.arm(int(MapPlan.edge(e128)["b"]), e128)
			var s := MapPlan.nearest_road(float(q[0]), float(q[1]))
			var along := float(s.get("s", 0.0))
			if int(s.get("edge", -1)) != e128 or along < float(lay_a.get("s_mouth", 0.0)) + 0.3 or along > float(MapPlan.edge(e128)["len"]) - float(lay_b.get("s_mouth", 0.0)) - 0.3:
				continue
			var got := _floor(float(q[0]), float(q[1])) - Roads.LIFT
			worst = maxf(worst, absf(got - float(q[2])))
			n += 1
		print("[mapc] Mistletoe Court: road surface against the plan's heights at %d plan points: worst difference %.3f m (limit 0.03)" % [n, worst])
	var tris := int(Roads.last_stats.get("tris", 0)) + int(Junctions.last_stats.get("tris", 0))
	var meshes := int(Roads.last_stats.get("meshes", 0)) + int(Junctions.last_stats.get("meshes", 0))
	print("[mapc] cost of the roads of the WHOLE region: %d road meshes (= draws when all are in view), %d triangles, %d street-name posts" % [meshes, tris, int(Signs.last_stats.get("posts", 0))])
	for nid: int in [N_SIGNAL(), N_STOP(), N_TEE(), N_CIRCLE(), N_RING()]:
		var lay := Junctions.layout(nid)
		var parts: Array = []
		for arm_d: Dictionary in lay["arms"]:
			parts.append("%s %s mouth %.1f m%s%s%s" % [arm_d["name"], arm_d["cls"], float(arm_d["setback"]), (" zebra %.1f" % float(arm_d["zebra"])) if float(arm_d["zebra"]) > 0.0 else "",
				[" ", " stop", " give way"][int(arm_d["stop"])], (" dy %+.3f" % float(arm_d["dy"])) if float(arm_d["dy"]) != 0.0 else ""])
		print("[mapc] junction %d (%s) at %s: %s" % [nid, lay["type"], str(lay["c"]), " | ".join(parts)])


## The audit of package C over the whole region: every 6 m along every road piece of the plan, on its centre line
## and 85 % of the way to either edge, the built deck must be there and lie LIFT above MapPlan.road_height (10 cm).
## Roundabout islands are left out (no deck there by design).
static func _deck_check() -> void:
	var n := 0
	var off := 0
	var missing := 0
	var worst := 0.0
	var shown := 0
	var islands: Array = []
	for nd: Dictionary in MapPlan.nodes():
		if String(nd["type"]) == "roundabout":
			islands.append(Vector2(float(nd["x"]), float(nd["z"])))
	for e: Dictionary in MapPlan.edges():
		var pts: Array = e["pts"]
		var hw := float(MapPlan.road_class(String(e["cls"])).get("w", 8.0)) * 0.5
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var d := (b - a) / seg
			var nr := Vector2(-d.y, d.x)
			var k := 0.0
			while k < seg:
				for f: float in [-0.85, 0.0, 0.85]:
					var q := a + d * k + nr * hw * f
					var skip := false
					for c: Vector2 in islands:
						if q.distance_to(c) < Roads.RB_IN + 0.6:
							skip = true
					if skip:
						continue
					var want := MapPlan.road_height(q.x, q.y) + Roads.LIFT
					var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, want + 2.5, q.y), Vector3(q.x, want - 2.5, q.y), 1)
					var hit := _space.intersect_ray(ray)
					# (look through what stands on the road - parked cars, other packages' things - to the deck itself)
					var skip_rids: Array[RID] = []
					while not hit.is_empty() and not _is_road_body(hit["collider"]) and skip_rids.size() < 4:
						skip_rids.append(hit["rid"])
						ray.exclude = skip_rids
						hit = _space.intersect_ray(ray)
					n += 1
					var what := ""
					if hit.is_empty():
						missing += 1
						what = "missing"
					else:
						var dy := (hit["position"] as Vector3).y - want
						if absf(dy) > 0.1:
							off += 1
							what = "off %+.2f m" % dy
						worst = maxf(worst, absf(dy))
					if what != "" and shown < 12:
						shown += 1
						print("[mapc]   deck %s at (%.1f, %.1f) on %s" % [what, q.x, q.y, String(e["name"])])
				k += 6.0
	print("[mapc] AUDIT C deck: %d samples on every road piece, %d missing, %d more than 10 cm off MapPlan.road_height + LIFT (worst %.2f m)" % [n, missing, off, worst])


static func _is_road_body(o: Object) -> bool:
	var n := o as Node
	while n != null:
		var nm := String(n.name)
		if nm == "PlanRoads" or nm == "PlanJunctions":
			return true
		n = n.get_parent()
	return false


## The junction nearest to a point (the tour names its junctions by where they are, not by number).
static func N_SIGNAL() -> int:
	return _nid(0.0, -230.0)


static func N_STOP() -> int:
	return _nid(0.0, -100.0)


static func N_TEE() -> int:
	return _nid(-130.0, -100.0)


static func N_CIRCLE() -> int:
	return _nid(-130.0, -190.0)


static func N_RING() -> int:
	return _nid(-120.0, -430.0)


static func _nid(x: float, z: float) -> int:
	x += MapPlan.origin().x
	z += MapPlan.origin().y
	var best := -1
	var bd := INF
	for n: Dictionary in MapPlan.nodes():
		var d := Vector2(float(n["x"]) - x, float(n["z"]) - z).length()
		if d < bd:
			bd = d
			best = int(n["id"])
	return best


## Save what the camera sees (nothing without a window).
static func _save(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_main.get_viewport().get_texture().get_image().save_png("res://shots/full/mapc_%s.png" % tag)


static func _edge_named(road_name: String) -> int:
	for e: Dictionary in MapPlan.edges():
		if String(e["name"]) == road_name:
			return int(e["id"])
	return -1


# ------------------------------------------------------------------ pictures
static func _shot(tag: String, from: Vector3, to: Vector3, fov: float = 62.0, ortho: float = 0.0) -> void:
	# from / to: x, metres above whatever is solid there, z
	var a := Vector3(from.x, UP + _floor(from.x, from.z) + from.y, from.z)
	var b := Vector3(to.x, UP + _floor(to.x, to.z) + to.y, to.z)
	if ortho > 0.0:
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = ortho
		_cam.global_position = a
		_cam.look_at(b, Vector3(0, 0, -1))
	else:
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = fov
		_cam.global_position = a
		_cam.look_at(b, Vector3.UP)
	await _tree.create_timer(1.3).timeout
	await _save(tag)
	print("[mapc] picture mapc_%s  draws %d" % [tag, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


static func _pictures() -> void:
	# 1 straight down on the proof corner (north up), same frame as the plan picture
	await _shot("corner_top", T(Vector3(-85.0, 220.0, -145.0)), T(Vector3(-85.0, 0.0, -145.0)), 60.0, 190.0)
	# 2 from the ground at Holly Street looking west into Sugarplum Street
	await _shot("corner_junction", T(Vector3(10.5, 1.6, -95.5)), T(Vector3(-30.0, 0.6, -100.5)))
	await _shot("corner_junction_high", T(Vector3(16.0, 9.0, -84.0)), T(Vector3(-4.0, 0.0, -101.0)))
	# the signal junction Holly Street x Mill Road, from the sidewalk and from above
	await _shot("signal_walk", T(Vector3(-8.2, 1.65, -216.5)), T(Vector3(4.0, 0.2, -233.0)))
	await _shot("signal_top", T(Vector3(0.0, 60.0, -230.0)), T(Vector3(0.0, 0.0, -230.0)), 60.0, 56.0)
	# driver's eye on the main road (right-hand lane of Holly Street, heading south to the stop junction)
	await _shot("driver_main", T(Vector3(-3.0, 1.25, -206.0)), T(Vector3(-3.0, 0.9, -150.0)), 70.0)
	await _shot("driver_street", T(Vector3(-30.0, 1.25, -102.0)), T(Vector3(-110.0, 0.9, -102.0)), 70.0)
	# from the sidewalk of Sugarplum Street
	await _shot("sidewalk", T(Vector3(-58.0, 1.65, -105.1)), T(Vector3(-120.0, 0.6, -101.0)))
	# 3 from Sugarplum Street looking up Mistletoe Court
	await _shot("corner_climb", T(Vector3(-131.5, 1.5, -92.0)), T(Vector3(-130.0, 1.5, -160.0)))
	await _shot("climb_side", T(Vector3(-112.0, 2.0, -150.0)), T(Vector3(-131.0, 0.5, -146.0)))
	# 4 the turning circle
	await _shot("corner_circle", T(Vector3(-116.0, 5.5, -168.0)), T(Vector3(-131.0, 0.0, -189.0)))
	await _shot("circle_top", T(Vector3(-130.0, 60.0, -180.0)), T(Vector3(-130.0, 0.0, -180.0)), 60.0, 50.0)
	await _shot("circle_low", T(Vector3(-130.0, 1.3, -160.0)), T(Vector3(-130.0, 0.6, -190.0)), 70.0)
	# the roundabout Holly Street x Evergreen Ring
	await _shot("roundabout_top", T(Vector3(-120.0, 90.0, -430.0)), T(Vector3(-120.0, 0.0, -430.0)), 60.0, 96.0)
	await _shot("roundabout_air", T(Vector3(-78.0, 26.0, -384.0)), T(Vector3(-121.0, 0.0, -431.0)))
	var e26 := -1
	for ev: Variant in MapPlan.node(N_RING())["arms"]:
		if String(MapPlan.edge(int(ev))["cls"]) == "main":
			e26 = int(ev)
	if e26 >= 0:
		var arm_d := Junctions.arm(N_RING(), e26)
		var u: Vector2 = arm_d["u"]
		var nn: Vector2 = arm_d["n"]
		var c2: Vector2 = Junctions.layout(N_RING())["c"]
		var eye := c2 + u * 52.0 - nn * 3.0
		var look := c2 + u * 10.0 - nn * 3.0
		await _shot("roundabout_driver", Vector3(eye.x, 1.25, eye.y), Vector3(look.x, 0.9, look.y), 70.0)
	# a wide view over the hill
	await _shot("corner_air", T(Vector3(40.0, 55.0, -30.0)), T(Vector3(-90.0, 0.0, -150.0)))


# ------------------------------------------------------------------ drive
## Lane points along a road piece away from node `from_node`, mouth to mouth, `off` metres right of the centre.
static func _trav(eid: int, from_node: int, speed: float, pts: PackedVector2Array, spd: PackedFloat32Array, tags: Array) -> void:
	var e := MapPlan.edge(eid)
	var r := Roads.rec(eid)
	var fwd := int(e["a"]) == from_node
	var to_node := int(e["b"]) if fwd else int(e["a"])
	var d0 := float(Junctions.arm(from_node, eid).get("s_mouth", 0.0)) + 1.0
	var d1 := float(r["len"]) - float(Junctions.arm(to_node, eid).get("s_mouth", 0.0)) - 1.0
	var off := float(r["hw"]) * 0.5
	if String(e["cls"]) == "highway":
		off = float(r["hw"]) * 0.25
	elif float(r["walk"]) > 0.0:
		# a town street has cars parked at its kerbs (1.7 m into the road): drive beside them
		# (an 8 m street with cars at both kerbs leaves 3.6 m: down the middle; a 12 m main road keeps its lane)
		off = clampf(float(r["hw"]) - 3.9, 0.0, float(r["hw"]) * 0.5)
	var d := d0
	while d < d1:
		var s := d if fwd else float(r["len"]) - d
		var pd := Roads.xz_at(r, s)
		var dir: Vector2 = pd[1] if fwd else -(pd[1] as Vector2)
		pts.append((pd[0] as Vector2) + Vector2(-dir.y, dir.x) * off)
		spd.append(speed)
		tags.append(String(e["name"]))
		d += 3.0


## What each wheel of the car stands on right now: the body under it and the height there (finding bumps).
static func _under_wheels(car: Node3D) -> String:
	var out: Array = []
	for w: Dictionary in car.get("wheels"):
		var pivot: Node3D = w.get("node")
		if pivot == null:
			continue
		var at := pivot.global_position
		var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.0, 0), at - Vector3(0, 2.0, 0), 1)
		q.exclude = [car.get_rid()]
		var hit := _space.intersect_ray(q)
		if hit.is_empty():
			out.append("nothing")
			continue
		var body: Node = hit["collider"]
		var hp: Vector3 = hit["position"]
		out.append("%s/%s y %.3f (road height %.3f)" % [String(body.get_parent().name) if body.get_parent() else "", String(body.name), hp.y, MapPlan.road_height(hp.x, hp.z) + Roads.LIFT])
	return " | ".join(out)


## Will: give the path with every gap between two road pieces (a junction) filled by a smooth curve along the
## lanes (a quadratic curve from the end of one piece to the start of the next, its middle where their lines
## meet), at the speed a driver takes that curve (about 3 m/s2 sideways): [pts, spd, tags].
static func joined(pts: PackedVector2Array, spd: PackedFloat32Array, tags: Array) -> Array:
	var op := PackedVector2Array()
	var os := PackedFloat32Array()
	var ot: Array = []
	for i in pts.size():
		op.append(pts[i])
		os.append(spd[i])
		ot.append(tags[i])
		if i + 2 >= pts.size() or i < 1 or pts[i].distance_to(pts[i + 1]) < 4.0:
			continue
		var a := pts[i]
		var b := pts[i + 1]
		var da := (a - pts[i - 1]).normalized()
		var db := (pts[i + 2] - b).normalized()
		var m := Junctions._meet(a, da, b, -db)
		var ctrl := (a + b) * 0.5
		if m.x > 0.5 and m.y > 0.5 and m.x < a.distance_to(b) * 2.0:
			ctrl = a + da * m.x
		var turn := absf(da.angle_to(db))
		var chord := a.distance_to(b)
		var radius := chord / maxf(2.0 * sin(turn * 0.5), 0.05)
		var v := minf(minf(spd[i], spd[i + 1]), maxf(4.0, sqrt(3.0 * radius)))
		var n := maxi(2, int(ceil(chord / 1.5)))
		for j in range(1, n):
			var f := float(j) / float(n)
			op.append(a * (1.0 - f) * (1.0 - f) + ctrl * 2.0 * f * (1.0 - f) + b * f * f)
			os.append(v)
			ot.append("junction")
	return [op, os, ot]


## Round a circle anticlockwise (keep right), from the arm at angle `from` to the arm at angle `to`.
static func _round(c: Vector2, radius: float, from: float, to: float, speed: float, tag: String, pts: PackedVector2Array, spd: PackedFloat32Array, tags: Array) -> void:
	var sweep := fposmod(from - to, TAU)
	if sweep < 0.3:
		sweep += TAU
	var steps := maxi(3, int(sweep / deg_to_rad(20.0)))
	for j in range(1, steps):
		var ang := from - sweep * float(j) / float(steps)
		pts.append(c + Vector2(cos(ang), sin(ang)) * radius)
		spd.append(speed)
		tags.append(tag)


## The road pieces from one junction to another (fewest metres).
static func _chain(from_node: int, to_node: int) -> Array:
	var best: Dictionary = {from_node: 0.0}
	var prev: Dictionary = {}
	var open: Array = [from_node]
	while not open.is_empty():
		var u: int = open.pop_front()
		for ev: Variant in MapPlan.node(u)["arms"]:
			var e := MapPlan.edge(int(ev))
			var v := int(e["b"]) if int(e["a"]) == u else int(e["a"])
			var nd := float(best[u]) + float(e["len"])
			if not best.has(v) or nd < float(best[v]):
				best[v] = nd
				prev[v] = [u, int(e["id"])]
				open.append(v)
	var out: Array = []
	var cur := to_node
	while prev.has(cur) and cur != from_node:
		out.push_front([int(prev[cur][1]), int(prev[cur][0])])
		cur = int(prev[cur][0])
	return out


static func _drive() -> void:
	var pts := PackedVector2Array()
	var spd := PackedFloat32Array()
	var tags: Array = []
	var e_holly := -1
	var e_sugar := -1
	var e_mist := _edge_named("Mistletoe Court")
	for ev: Variant in MapPlan.node(N_STOP())["arms"]:
		var e := MapPlan.edge(int(ev))
		if (int(e["a"]) == N_SIGNAL() or int(e["b"]) == N_SIGNAL()):
			e_holly = int(e["id"])
		if (int(e["a"]) == N_TEE() or int(e["b"]) == N_TEE()):
			e_sugar = int(e["id"])
	# Holly Street south from the signal junction, right into Sugarplum Street, right up Mistletoe Court
	_trav(e_holly, N_SIGNAL(), 13.0, pts, spd, tags)
	_trav(e_sugar, N_STOP(), 9.5, pts, spd, tags)
	_trav(e_mist, N_TEE(), 9.0, pts, spd, tags)
	var circle_from := pts.size()
	var lay_c := Junctions.layout(N_CIRCLE())
	var cu: Vector2 = (lay_c["arms"] as Array)[0]["u"]
	_round(lay_c["c"], 6.6, cu.angle() - 0.45, cu.angle() + 0.45, 4.5, "turning circle", pts, spd, tags)
	var circle_to := pts.size()
	# back down, left into Sugarplum Street, left into Holly Street, straight over the signal junction to the ring
	_trav(e_mist, N_CIRCLE(), 9.0, pts, spd, tags)
	_trav(e_sugar, N_TEE(), 9.5, pts, spd, tags)
	_trav(e_holly, N_STOP(), 13.0, pts, spd, tags)
	var chain := _chain(N_SIGNAL(), N_RING())
	for step: Array in chain:
		_trav(int(step[0]), int(step[1]), 14.0, pts, spd, tags)
	# once round the roundabout and a little way out along the ring
	var lay_r := Junctions.layout(N_RING())
	var last_edge := int((chain[chain.size() - 1] as Array)[0]) if not chain.is_empty() else -1
	var in_arm := Junctions.arm(N_RING(), last_edge)
	var out_arm: Dictionary = {}
	for arm_d: Dictionary in lay_r["arms"]:
		if String(arm_d["cls"]) == "highway":
			out_arm = arm_d
	if not in_arm.is_empty() and not out_arm.is_empty():
		var a_in := float(in_arm["ang"])
		_round(lay_r["c"], Roads.RB_MID, a_in - 0.25, a_in + 0.25, 8.0, "roundabout", pts, spd, tags)
		_round(lay_r["c"], Roads.RB_MID, a_in + 0.25 - TAU, float(out_arm["ang"]) + 0.3, 8.0, "roundabout", pts, spd, tags)
		_trav(int(out_arm["edge"]), N_RING(), 22.0, pts, spd, tags)
	# a driver slows down before a corner: 5.5 m/s from 12 m before every sharp turn of the path to 6 m after it
	for j in range(1, pts.size() - 1):
		if (pts[j] - pts[j - 1]).normalized().dot((pts[j + 1] - pts[j]).normalized()) < 0.9:
			var k := j
			var acc := 0.0
			while k > 0 and acc < 12.0:
				spd[k] = minf(spd[k], 5.5)
				acc += pts[k].distance_to(pts[k - 1])
				k -= 1
			k = j
			acc = 0.0
			while k < pts.size() - 1 and acc < 6.0:
				spd[k] = minf(spd[k], 5.5)
				acc += pts[k].distance_to(pts[k + 1])
				k += 1
	var jn := joined(pts, spd, tags)
	pts = jn[0]
	spd = jn[1]
	tags = jn[2]
	circle_from = tags.find("turning circle")
	circle_to = tags.rfind("turning circle") + 1
	print("[mapc] drive path: %d points" % pts.size())
	# the car
	var car := Vehicle.new()
	(_world.get("vehicles_root") as Node3D).add_child(car)
	var d0 := (pts[1] - pts[0]).normalized()
	var start := Vector3(pts[0].x, UP + _floor(pts[0].x, pts[0].y) + 0.7, pts[0].y)
	car.setup("MapCTest", "bramble", Color("#b8443c"), Transform3D(Basis.looking_at(Vector3(d0.x, 0, d0.y), Vector3.UP), start), 1.0)
	await _tree.create_timer(1.5).timeout
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 62.0
	var i := 0
	var prev_vy := 0.0
	var dist := 0.0
	var last := car.global_position
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var worst_tag := ""
	var seg_worst := 0.0
	var seg_from := 0.0
	var top := 0.0
	var over := 0
	var frames := 0
	var t := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var settle := 60
	var circle_pic := 0
	var stuck := 0.0
	var per_tag: Dictionary = {}
	while i < pts.size() - 1 and t < 260.0:
		await _tree.physics_frame
		t += dt
		frames += 1
		var pos := car.global_position
		var p2 := Vector2(pos.x, pos.z)
		while i < pts.size() - 1 and (pts[i].distance_to(p2) < 4.5 or (pts[i + 1] - pts[i]).dot(p2 - pts[i]) > 0.0):
			i += 1
		var v := car.linear_velocity.length()
		var look := 4.0 + v * 0.4
		var j := i
		while j < pts.size() - 1 and pts[j].distance_to(p2) < look:
			j += 1
		var target := pts[j]
		var local := car.global_transform.affine_inverse() * Vector3(target.x, pos.y, target.y)
		var ang := atan2(-local.x, -local.z)
		var want := spd[i]
		# slow down for what comes: the slowest stretch within the braking distance, and any sharp turn of the path
		var k := i
		var ahead := 0.0
		while k < pts.size() - 1 and ahead < 10.0 + v * v / 6.0:
			ahead += pts[k].distance_to(pts[k + 1])
			want = minf(want, sqrt(spd[k + 1] * spd[k + 1] + 2.0 * 3.0 * ahead))
			k += 1
		if absf(ang) > 0.3:
			want = minf(want, 6.0)
		# (a person brakes gently and early: a full stamp on the brake pitches the body and reads as a jolt of the road)
		var brake := clampf((v - want - 0.5) * 0.25, 0.0, 0.8)
		car.test_input = {"t": clampf((want - v) * 0.6, 0.0, 1.0), "b": brake, "s": clampf(ang * 2.2, -1.0, 1.0)}
		dist += pos.distance_to(last)
		last = pos
		top = maxf(top, v)
		var ay := (car.linear_velocity.y - prev_vy) / dt
		prev_vy = car.linear_velocity.y
		if settle > 0:
			settle -= 1
			continue
		var tag := String(tags[i])
		per_tag[tag] = maxf(float(per_tag.get(tag, 0.0)), absf(ay))
		if absf(ay) > JOLT_LIMIT:
			over += 1
		if absf(ay) > worst:
			worst = absf(ay)
			worst_at = pos
			worst_tag = "%s, %.0f km/h, brake %.2f" % [tag, v * 3.6, brake]
			if worst > JOLT_LIMIT:
				print("[mapc]   jolt %.2f m/s2 at %s: %s" % [worst, str(pos.snapped(Vector3.ONE * 0.1)), _under_wheels(car)])
		seg_worst = maxf(seg_worst, absf(ay))
		if dist - seg_from >= 40.0:
			print("[mapc] drive %4d m  %-18s %4.0f km/h  height %.2f  worst jolt in this stretch %.2f m/s2" % [int(dist), tag, v * 3.6, pos.y - UP, seg_worst])
			seg_from = dist
			seg_worst = 0.0
		stuck = stuck + dt if v < 0.6 else 0.0
		if stuck > 6.0:
			# something stands in the way (a parked car): say so, put the car 25 m further on and drive on
			print("[mapc] drive: the car is STUCK at %s (%s): moved on" % [str((pos - Vector3(0, UP, 0)).snapped(Vector3.ONE * 0.1)), tag])
			var to := mini(i + 8, pts.size() - 2)
			var dn := (pts[to + 1] - pts[to]).normalized()
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			car.global_transform = Transform3D(Basis.looking_at(Vector3(dn.x, 0, dn.y), Vector3.UP), Vector3(pts[to].x, UP + MapPlan.road_height(pts[to].x, pts[to].y) + 0.8, pts[to].y))
			i = to
			stuck = 0.0
			settle = 60
		# pictures of the turn in the circle
		if circle_pic == 0 and i >= circle_from + 2:
			circle_pic = 1
			var ce := T(Vector3(-112.0, 0.0, -172.0))
			var cl := T(Vector3(-130.0, 0.0, -189.0))
			_cam.global_position = Vector3(ce.x, UP + _floor(ce.x, ce.z) + 7.0, ce.z)
			_cam.look_at(Vector3(cl.x, UP + _floor(cl.x, cl.z), cl.z), Vector3.UP)
		if circle_pic == 1 and i >= (circle_from + circle_to) >> 1:
			circle_pic = 2
			await _save("circle_turn_1")
		if circle_pic == 2 and i >= circle_to + 3:
			circle_pic = 3
			await _save("circle_turn_2")
		if circle_pic == 3:
			# afterwards the camera rides behind the car
			var back := -car.global_transform.basis.z
			_cam.global_position = pos - back * 9.0 + Vector3(0, 4.2, 0)
			_cam.look_at(pos + back * 6.0 + Vector3(0, 1.0, 0), Vector3.UP)
			if tag == "roundabout" and not per_tag.has("_pic_rb"):
				per_tag["_pic_rb"] = 0.0
				await _save("drive_roundabout")
	car.test_input = {"b": 1.0}
	per_tag.erase("_pic_rb")
	var rows: Array = []
	for tag: String in per_tag:
		rows.append("%s %.2f" % [tag, float(per_tag[tag])])
	print("[mapc] drive DONE: %d m in %.0f s, top %.0f km/h, reached point %d of %d | worst jolt %.2f m/s2 at %s (%s) | frames over the limit of %.1f m/s2: %d of %d" % [
		int(dist), t, top * 3.6, i, pts.size() - 1, worst, str((worst_at - Vector3(0, UP, 0)).snapped(Vector3.ONE * 0.1)), worst_tag, JOLT_LIMIT, over, frames])
	print("[mapc] drive worst jolt per road (m/s2): %s" % ", ".join(rows))


# ------------------------------------------------------------------ the whole region (what the layout had to squeeze)
static func _whole_region() -> void:
	var short := 0
	var dys: Array = []
	var stubs: Array = []
	for e: Dictionary in MapPlan.edges():
		if Junctions.is_stub(int(e["id"])):
			stubs.append("%s %.1f m" % [e["name"], float(e["len"])])
	for n: Dictionary in MapPlan.nodes():
		var lay := Junctions.layout(int(n["id"]))
		for arm_d: Dictionary in lay["arms"]:
			if float(arm_d["setback"]) >= float(arm_d["off"]) + float(arm_d["len"]) * 0.449:
				short += 1
			if absf(float(arm_d["dy"])) > 0.03:
				dys.append("%s@%d %+.2f" % [arm_d["name"], int(n["id"]), float(arm_d["dy"])])
	print("[mapc] whole region: %d road ends are squeezed by a short road piece | stubs taken into their junction: %s | roundabout mouths lifted or lowered more than 3 cm: %s" % [short, str(stubs), str(dys)])
