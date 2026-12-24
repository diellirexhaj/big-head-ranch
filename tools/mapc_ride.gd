extends RefCounted
## Package C roads: the ride test (`-- --newmap --shot mapc_ride`, started by tools/mapc_tour.gd). A pickup is
## driven by a simple test driver at each road class's speed over: the Evergreen Ring through a roundabout and over
## the ring bridge; Lakeshore Drive over its bridge and up Castle Road to the castle (the mountain lane). It prints
## the vertical jolt (m/s2) per road and at every junction and bridge end, and takes pictures from behind the car.
## Test tool only. Lines: [mapc] ride ...

const Tour := preload("res://tools/mapc_tour.gd")
const Roads := preload("res://scripts/mapplan/plan_roads.gd")
const Junctions := preload("res://scripts/mapplan/plan_junctions.gd")


static func run() -> void:
	var rides: Array = [["ring", _ring_steps()], ["mountain lane", _lane_steps()]]
	for ride: Array in rides:
		var pts := PackedVector2Array()
		var spd := PackedFloat32Array()
		var tags: Array = []
		var steps: Array = ride[1]
		for k in steps.size():
			var eid := int(steps[k][0])
			var from_node := int(steps[k][1])
			var e := MapPlan.edge(eid)
			var cls := String(e["cls"])
			var v := float(MapPlan.road_class(cls).get("speed", 12.0))
			if cls == "highway":
				v = float(MapPlan.road_class(cls).get("cruise", 24.0)) * 0.85
			elif cls == "lane":
				v = float(MapPlan.road_class(cls).get("cruise", 15.0))
			var first := pts.size()
			Tour._trav(eid, from_node, v, pts, spd, tags)
			# the bridge ends are named, so their jolt is reported apart
			for b: Dictionary in MapPlan.bridges():
				if int(b["edge"]) != eid:
					continue
				var r := Roads.rec(eid)
				for j in range(first, pts.size()):
					var near := MapPlan.nearest_road(pts[j].x, pts[j].y)
					if int(near.get("edge", -1)) != eid:
						continue
					var s := float(near["s"])
					for end_s: float in [float(b["s0"]), float(b["s1"])]:
						if absf(s - end_s) < 6.0:
							tags[j] = "bridge end (%s)" % String(e["name"])
			# a roundabout between this piece and the next: once round to the right exit
			if k + 1 < steps.size():
				var to_node := int(e["b"]) if int(e["a"]) == from_node else int(e["a"])
				var lay := Junctions.layout(to_node)
				if String(lay["type"]) == "roundabout":
					var a_in := float(Junctions.arm(to_node, eid)["ang"])
					var a_out := float(Junctions.arm(to_node, int(steps[k + 1][0]))["ang"])
					Tour._round(lay["c"], Roads.RB_MID + 1.8, a_in - 0.22, a_out + 0.22, 8.5, "roundabout", pts, spd, tags)
				else:
					var tag := "junction %s" % String(lay["type"])
					for j in range(maxi(first, pts.size() - 3), pts.size()):
						tags[j] = tag
		# junctions: smooth curves along the lanes at a sensible speed
		var jn: Array = Tour.joined(pts, spd, tags)
		pts = jn[0]
		spd = jn[1]
		tags = jn[2]
		for j in range(1, pts.size() - 1):
			if (pts[j] - pts[j - 1]).normalized().dot((pts[j + 1] - pts[j]).normalized()) < 0.9:
				spd[j] = minf(spd[j], 7.0)
		if pts.size() < 3:
			print("[mapc] ride %s: no path" % String(ride[0]))
			continue
		await _ride(String(ride[0]), pts, spd, tags)


## The ring from the piece before the Holly Street roundabout, through it, over the ring bridge and on.
static func _ring_steps() -> Array:
	var nid := Tour.N_RING()
	var bridge_edges: Array = []
	for b: Dictionary in MapPlan.bridges():
		bridge_edges.append(int(b["edge"]))
	var e_in := -1
	var e_out := -1
	for ev: Variant in MapPlan.node(nid)["arms"]:
		var e := MapPlan.edge(int(ev))
		if String(e["cls"]) != "highway":
			continue
		if bridge_edges.has(int(e["id"])):
			e_out = int(e["id"])
		else:
			e_in = int(e["id"])
	if e_in < 0 or e_out < 0:
		return []
	var ei := MapPlan.edge(e_in)
	var start := int(ei["a"]) if int(ei["b"]) == nid else int(ei["b"])
	var eo := MapPlan.edge(e_out)
	var far := int(eo["b"]) if int(eo["a"]) == nid else int(eo["a"])
	var steps: Array = [[e_in, start], [e_out, nid]]
	for ev: Variant in MapPlan.node(far)["arms"]:
		var e := MapPlan.edge(int(ev))
		if String(e["cls"]) == "highway" and int(e["id"]) != e_out:
			steps.append([int(e["id"]), far])
			break
	return steps


## Lakeshore Drive over its bridge to the foot of Castle Road, then up Castle Road to the castle.
static func _lane_steps() -> Array:
	var lake := -1
	for b: Dictionary in MapPlan.bridges():
		if String(b["road"]) == "Lakeshore Drive":
			lake = int(b["edge"])
	var castle := Tour._edge_named("Castle Road")
	if lake < 0 or castle < 0:
		return []
	var el := MapPlan.edge(lake)
	var ec := MapPlan.edge(castle)
	var foot := int(ec["a"])
	if foot != int(el["a"]) and foot != int(el["b"]):
		foot = int(ec["b"])
	var start := int(el["a"]) if int(el["b"]) == foot else int(el["b"])
	return [[lake, start], [castle, foot]]


static func _ride(label: String, pts: PackedVector2Array, spd: PackedFloat32Array, tags: Array) -> void:
	var world: Node3D = Tour._world
	var tree: SceneTree = Tour._tree
	var cam: Camera3D = Tour._cam
	var car := Vehicle.new()
	(world.get("vehicles_root") as Node3D).add_child(car)
	var d0 := (pts[1] - pts[0]).normalized()
	var start := Vector3(pts[0].x, Tour._floor(pts[0].x, pts[0].y) + 0.7, pts[0].y)
	car.setup("MapCRide" + label.replace(" ", ""), "bramble", Color("#3c6fb8"), Transform3D(Basis.looking_at(Vector3(d0.x, 0, d0.y), Vector3.UP), start), 1.0)
	await tree.create_timer(1.5).timeout
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 62.0
	var i := 0
	var prev_vy := 0.0
	var dist := 0.0
	var last := car.global_position
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var worst_tag := ""
	var top := 0.0
	var over := 0
	var frames := 0
	var t := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var settle := 60
	var stuck := 0.0
	var per_tag: Dictionary = {}
	var pics := 0
	var next_pic := 150.0
	var seg_from := 0.0
	var seg_worst := 0.0
	while i < pts.size() - 1 and t < 150.0:
		await tree.physics_frame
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
		var k := i
		var ahead := 0.0
		while k < pts.size() - 1 and ahead < 10.0 + v * v / 6.0:
			ahead += pts[k].distance_to(pts[k + 1])
			want = minf(want, sqrt(spd[k + 1] * spd[k + 1] + 2.0 * 3.0 * ahead))
			k += 1
		if absf(ang) > 0.3:
			want = minf(want, 7.0)
		var brake := clampf((v - want - 0.5) * 0.25, 0.0, 0.8)
		car.test_input = {"t": clampf((want - v) * 0.5, 0.0, 1.0), "b": brake, "s": clampf(ang * 2.0, -1.0, 1.0)}
		dist += pos.distance_to(last)
		last = pos
		top = maxf(top, v)
		var ay := (car.linear_velocity.y - prev_vy) / dt
		prev_vy = car.linear_velocity.y
		# the camera rides behind the car
		var back := -car.global_transform.basis.z
		cam.global_position = pos - back * 10.0 + Vector3(0, 4.0, 0)
		cam.look_at(pos + back * 8.0 + Vector3(0, 1.0, 0), Vector3.UP)
		if settle > 0:
			settle -= 1
			continue
		var tag := String(tags[i])
		per_tag[tag] = maxf(float(per_tag.get(tag, 0.0)), absf(ay))
		if absf(ay) > Tour.JOLT_LIMIT:
			over += 1
		if absf(ay) > worst:
			worst = absf(ay)
			worst_at = pos
			worst_tag = "%s, %.0f km/h, brake %.2f" % [tag, v * 3.6, brake]
		seg_worst = maxf(seg_worst, absf(ay))
		if dist - seg_from >= 60.0:
			print("[mapc] ride %-13s %4d m  %-30s %4.0f km/h  height %.2f  worst jolt here %.2f m/s2" % [label, int(dist), tag, v * 3.6, pos.y, seg_worst])
			seg_from = dist
			seg_worst = 0.0
		stuck = stuck + dt if v < 0.6 else 0.0
		if stuck > 6.0:
			print("[mapc] ride %s: the car is STUCK at %s (%s)" % [label, str(pos.snapped(Vector3.ONE * 0.1)), tag])
			break
		if dist > next_pic and pics < 4:
			pics += 1
			next_pic += 260.0
			await Tour._save("ride_%s_%d" % [label.replace(" ", "_"), pics])
	car.test_input = {"b": 1.0}
	var rows: Array = []
	for tag: String in per_tag:
		rows.append("%s %.2f" % [tag, float(per_tag[tag])])
	print("[mapc] ride %s DONE: %d m in %.0f s, top %.0f km/h, reached point %d of %d | worst jolt %.2f m/s2 at %s (%s) | frames over %.1f m/s2: %d of %d" % [
		label, int(dist), t, top * 3.6, i, pts.size() - 1, worst, str(worst_at.snapped(Vector3.ONE * 0.1)), worst_tag, Tour.JOLT_LIMIT, over, frames])
	print("[mapc] ride %s worst jolt per stretch (m/s2): %s" % [label, ", ".join(rows)])
	car.queue_free()
	await tree.create_timer(0.3).timeout
