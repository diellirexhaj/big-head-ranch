extends RefCounted
## Map package B - the WATER of Evergreen Valley: Glimmerfrost Lake and the Silverrun, from MapPlan.data()["water"].
## The lake is one sheet of ice at the plan's height: solid, slippery (surface "ice"), big enough to walk, skate,
## drive and land a bush plane on. The river is drawn as dark running-water colours between two ragged ice
## shelves (the shared river look, Toon.water_mat), frozen in place: it is solid from bank to bank at the plan's
## ice height (MapPlan.surface_height answers the same), so nobody sinks and no car gets stuck in the bed.
## Both sheets reach 2 m under the banks, which the ground (plan_ground.gd) shapes: the shore line you see is
## where the bank meets the ice. The bed under the ice and the cuts under the seven bridges are ground.
## No class_name (parts are loaded by path, see plan_world.gd).

const TUCK := 2.0            # the ice reaches this far under the bank
const RIVER_LIFT := 0.015    # the river sheet lies this much over the lake sheet where they meet (no flicker)
const LAKE_SEGS := 128
const RIVER_ICE_EDGE := 0.2  # share of the width frozen white along each bank


## Will: build the lake and the rivers under root (one node "PlanWater"). Same on every PC.
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var part := MapPlan.part_root(root, "PlanWater")
	var water: Dictionary = MapPlan.data().get("water", {})
	var tris := 0
	var lake: Dictionary = water.get("lake", {})
	if not lake.is_empty():
		tris += _lake(part, lake)
	var k := 0
	for rv: Dictionary in water.get("rivers", []):
		tris += _river(part, rv, k)
		k += 1
	var ponds := 0
	for f: Dictionary in MapPlan.features():
		if String(f.get("kind", "")) == "pond" and f.get("rect") is Array:
			tris += _pond(part, f)
			ponds += 1
	print("[water] lake, %d rivers, %d ponds: %d triangles, %d ms" % [k, ponds, tris, Time.get_ticks_msec() - t0])


static func _body(parent: Node3D, nm: String, faces: PackedVector3Array) -> void:
	var sb := StaticBody3D.new()
	sb.name = nm
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "ice")
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)


## The lake: a fan of rings (so light and fog shade it evenly), ice from shore to shore.
static func _lake(part: Node3D, lake: Dictionary) -> int:
	var cx := float(lake["c"][0])
	var cz := float(lake["c"][1])
	var rx := float(lake["rx"])
	var rz := float(lake["rz"])
	var y := float(lake.get("y", 0.0))
	var grow := 1.0 + TUCK / minf(rx, rz)
	var rings := [0.0, 0.35, 0.7, 0.92, grow]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for r in rings.size() - 1:
		var f0: float = rings[r]
		var f1: float = rings[r + 1]
		for i in LAKE_SEGS:
			var a0 := float(i) / LAKE_SEGS * TAU
			var a1 := float(i + 1) / LAKE_SEGS * TAU
			var p00 := Vector3(cx + cos(a0) * rx * f0, y, cz + sin(a0) * rz * f0)
			var p01 := Vector3(cx + cos(a1) * rx * f0, y, cz + sin(a1) * rz * f0)
			var p10 := Vector3(cx + cos(a0) * rx * f1, y, cz + sin(a0) * rz * f1)
			var p11 := Vector3(cx + cos(a1) * rx * f1, y, cz + sin(a1) * rz * f1)
			var quad: Array = [p00, p10, p11] if r == 0 else [p00, p10, p11, p00, p11, p01]
			for p: Vector3 in quad:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(p.x, p.z) * 0.05)
				st.add_vertex(p)
				faces.append(p)
	var mi := MeshInstance3D.new()
	mi.name = "LakeIce"
	mi.mesh = st.commit()
	mi.material_override = Toon.ice_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("no_draw_lod")
	part.add_child(mi)
	_body(part, "LakeIceBody", faces)
	return int(faces.size() / 3.0)


## A small pond from the plan's features (the ranch pond): a round sheet of ice lying on the level meadow, its
## rim dusted with snow, slippery to walk on. The plan cuts no basin for it, so it is the ice alone.
static func _pond(part: Node3D, f: Dictionary) -> int:
	var r: Array = f["rect"]
	var cx := float(r[0]) + float(r[2]) * 0.5
	var cz := float(r[1]) + float(r[3]) * 0.5
	var rad := minf(float(r[2]), float(r[3])) * 0.5
	var y := MapPlan.height(cx, cz) + 0.04
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var segs := 40
	for i in segs:
		var a0 := float(i) / segs * TAU
		var a1 := float(i + 1) / segs * TAU
		# a slightly wobbly outline so it does not look drawn with a compass
		var r0 := rad * (1.0 + 0.07 * sin(a0 * 3.0 + 0.6) + 0.04 * sin(a0 * 5.0))
		var r1 := rad * (1.0 + 0.07 * sin(a1 * 3.0 + 0.6) + 0.04 * sin(a1 * 5.0))
		for p: Vector3 in [Vector3(cx, y, cz), Vector3(cx + cos(a0) * r0, y, cz + sin(a0) * r0), Vector3(cx + cos(a1) * r1, y, cz + sin(a1) * r1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z) * 0.05)
			st.add_vertex(p)
			faces.append(p)
	var mi := MeshInstance3D.new()
	mi.name = "Pond_" + String(f.get("id", "pond"))
	mi.mesh = st.commit()
	mi.material_override = Toon.ice_mat(Vector4(cx, cz, rad * 0.98, 2.6))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.add_child(mi)
	_body(part, mi.name + "Body", faces)
	return segs


## One river: a ribbon along its centre line at the plan's ice heights, bank to bank plus the tuck.
static func _river(part: Node3D, rv: Dictionary, k: int) -> int:
	var pts: Array = (rv["pts"] as Array).duplicate()
	if pts.size() < 2:
		return 0
	# an end on the region's edge runs on outwards in its valley (plan_ground.gd carves it): no river stops dead
	var rb: Rect2 = MapPlan.bounds()
	for end in 2:
		var i0 := 0 if end == 0 else pts.size() - 1
		var i1 := 1 if end == 0 else pts.size() - 2
		var p := Vector2(float(pts[i0][0]), float(pts[i0][1]))
		var q := Vector2(float(pts[i1][0]), float(pts[i1][1]))
		if minf(minf(p.x - rb.position.x, rb.end.x - p.x), minf(p.y - rb.position.y, rb.end.y - p.y)) > 1.0:
			continue
		var dir := (p - q).normalized()
		var y := float(pts[i0][2]) if (pts[i0] as Array).size() > 2 else 0.0
		for i in range(1, 19):
			var e := p + dir * (50.0 * i)
			if end == 0:
				pts.push_front([e.x, e.y, y])
			else:
				pts.push_back([e.x, e.y, y])
	var half := float(rv["w"]) * 0.5 + TUCK
	var lefts := PackedVector3Array()
	var rights := PackedVector3Array()
	var along := PackedFloat32Array()
	var acc := 0.0
	for i in pts.size():
		var p := Vector2(float(pts[i][0]), float(pts[i][1]))
		var prev := Vector2(float(pts[maxi(i - 1, 0)][0]), float(pts[maxi(i - 1, 0)][1]))
		var nxt := Vector2(float(pts[mini(i + 1, pts.size() - 1)][0]), float(pts[mini(i + 1, pts.size() - 1)][1]))
		if i > 0:
			acc += p.distance_to(prev)
		along.append(acc)
		var dir := (nxt - prev).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		# a mitred corner keeps the width through a bend (never more than 1.6 times: sharp bends stay tame)
		var seg_a := (p - prev).normalized() if i > 0 else dir
		var seg_b := (nxt - p).normalized() if i < pts.size() - 1 else dir
		var wide := half / maxf(sqrt(maxf((1.0 + seg_a.dot(seg_b)) * 0.5, 0.0)), 0.62)
		var y := (float(pts[i][2]) if (pts[i] as Array).size() > 2 else 0.0) + RIVER_LIFT
		lefts.append(Vector3(p.x + nrm.x * wide, y, p.y + nrm.y * wide))
		rights.append(Vector3(p.x - nrm.x * wide, y, p.y - nrm.y * wide))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for i in pts.size() - 1:
		var a := lefts[i]
		var b := rights[i]
		var c := lefts[i + 1]
		var d := rights[i + 1]
		var corners: Array = [[a, 0.0, along[i]], [b, 1.0, along[i]], [c, 0.0, along[i + 1]], [b, 1.0, along[i]], [d, 1.0, along[i + 1]], [c, 0.0, along[i + 1]]]
		# which way is up for this quad (the ribbon may run any way): Godot shows the side its corners turn clockwise on
		var flip := (b - a).cross(c - a).y > 0.0
		if flip:
			corners = [corners[0], corners[2], corners[1], corners[3], corners[5], corners[4]]
		for row: Array in corners:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(row[1]), float(row[2])))
			st.add_vertex(row[0])
			faces.append(row[0])
	var mi := MeshInstance3D.new()
	mi.name = "River%d" % k
	mi.mesh = st.commit()
	# frozen in place (flow speed 0): the colours of running water between two ice shelves, and solid to stand on
	mi.material_override = Toon.water_mat(half * 2.0, Vector2(1, 0), 0.0, RIVER_ICE_EDGE)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("no_draw_lod")
	part.add_child(mi)
	_body(part, "River%dBody" % k, faces)
	return int(faces.size() / 3.0)
