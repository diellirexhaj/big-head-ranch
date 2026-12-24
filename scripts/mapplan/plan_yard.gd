extends RefCounted
## The small, fast test world on the new map: `-- --newmap --yard`. Builds only the ground of MapPlan.yard_rect()
## (the ranch plot with its wild belt, the corner with Bramble Livestock Market, about 300 m of Valley Road) and
## the roads inside it, plainly, in a second or two - so the ranch, item, animal, hauling and story builders can
## test on the new land without waiting for the whole valley. Today's ranch stands on it unchanged (the plan puts
## its gate at -168, 0 and its clearing at height 0). Prints one `[yard]` line with the build time.
## The full map does not use this file: there the ground, roads and lots come from the plan_* parts.

const GRID := 4.0
const ASPHALT := Color("#5d6470")
const DIRT := Color("#8a7a66")
const GRAVEL := Color("#c9bba6")
const BANK := Color("#f7f9fc")


static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var rect := MapPlan.yard_rect()
	var part := MapPlan.part_root(root, "PlanYard")
	var verts := _ground(part, rect)
	var t1 := Time.get_ticks_msec()
	var road_m := _roads(part, rect)
	_walls(part, rect)
	print("[yard] built in %d ms (ground %d ms): %d x %d m, %d ground vertices, %d m of road; the ranch gate is at %s" % [
		Time.get_ticks_msec() - t0, t1 - t0, int(rect.size.x), int(rect.size.y), verts, int(road_m), str(MapPlan.spot("gate"))])


static func _ground(part: Node3D, rect: Rect2, grid: float = GRID) -> int:
	var nx := int(rect.size.x / grid) + 1
	var nz := int(rect.size.y / grid) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for iz in nz:
		var z := rect.position.y + float(iz) * grid
		for ix in nx:
			hs[iz * nx + ix] = MapPlan.height(rect.position.x + float(ix) * grid, z)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(nx * nz)
	normals.resize(nx * nz)
	colors.resize(nx * nz)
	uvs.resize(nx * nz)
	for iz in nz:
		var z := rect.position.y + float(iz) * grid
		for ix in nx:
			var x := rect.position.x + float(ix) * grid
			var i := iz * nx + ix
			verts[i] = Vector3(x, hs[i], z)
			var hl := hs[iz * nx + maxi(ix - 1, 0)]
			var hr := hs[iz * nx + mini(ix + 1, nx - 1)]
			var hu := hs[maxi(iz - 1, 0) * nx + ix]
			var hd := hs[mini(iz + 1, nz - 1) * nx + ix]
			normals[i] = Vector3(hl - hr, 2.0 * grid, hu - hd).normalized()
			colors[i] = MapBuilder.ground_color(x, z)
			uvs[i] = Vector2(x, z) * 0.05
	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		for ix in nx - 1:
			var i := iz * nx + ix
			idx[k] = i
			idx[k + 1] = i + 1
			idx[k + 2] = i + nx
			idx[k + 3] = i + 1
			idx[k + 4] = i + nx + 1
			idx[k + 5] = i + nx
			k += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	var gm: Material = Toon.mat(Color("#dfe7f0"), 1.0)
	if Toon.shader():
		var sm := ShaderMaterial.new()
		sm.shader = Toon.shader()
		sm.set_shader_parameter("albedo", Color.WHITE)
		sm.set_shader_parameter("use_vertex_color", true)
		sm.set_shader_parameter("snow_receive", 0.55)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("detail_mode", 1)
		gm = sm
	mi.material_override = gm
	part.add_child(mi)
	var sb := StaticBody3D.new()
	sb.name = "GroundBody"
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	part.add_child(sb)
	return nx * nz


## The road pieces of the plan that lie in the rectangle, as plain ribbons on the graded ground.
static func _roads(part: Node3D, rect: Rect2) -> float:
	if RoadLook.enabled():
		RoadLook.reset()
	var inside := rect.grow(-2.0)
	var total := 0.0
	for e: Dictionary in MapPlan.edges():
		var c := MapPlan.road_class(String(e["cls"]))
		var runs: Array = []      # stretches of the centre line inside the rectangle
		var cur := PackedVector2Array()
		var pts: Array = e["pts"]
		for i in pts.size():
			var q := Vector2(float(pts[i][0]), float(pts[i][1]))
			if inside.has_point(q):
				if not cur.is_empty():
					# a point every 4 m, so the ribbon follows the graded ground
					var a := cur[cur.size() - 1]
					var n := maxi(1, int(a.distance_to(q) / 4.0))
					for s in range(1, n):
						cur.append(a.lerp(q, float(s) / float(n)))
				cur.append(q)
			elif cur.size() >= 2:
				runs.append(cur)
				cur = PackedVector2Array()
			else:
				cur = PackedVector2Array()
		if cur.size() >= 2:
			runs.append(cur)
		var w := float(c.get("w", 8.0))
		var surf := String(c.get("surface", "asphalt"))
		for run: PackedVector2Array in runs:
			for i in run.size() - 1:
				total += run[i].distance_to(run[i + 1])
			MapBuilder._ribbon(run, w + 2.5, 0.05, BANK, false, part, "snow", false)
			MapBuilder._ribbon(run, w, 0.085, ASPHALT if surf == "asphalt" else (GRAVEL if surf == "gravel" else DIRT), false, part, "asphalt" if surf == "asphalt" else "dirt", true)
	return total


## Stand-in for the whole region while the ground builder's and the road builder's parts are not in this
## checkout (plan_world.gd calls it): plain ground on an 8 m grid and plain roads, so the full new map can be walked,
## driven and tested (the flow test, the re-housing tours) before those parts land. Never used once they exist.
static func build_region(root: Node3D, ground: bool, roads: bool) -> void:
	var t0 := Time.get_ticks_msec()
	var part := MapPlan.part_root(root, "PlanYard")
	var b := MapPlan.bounds()
	var verts := _ground(part, b, 8.0) if ground else 0
	var road_m := _roads(part, b) if roads else 0.0
	print("[planworld] stand-in (no ground / road builder part here): %s%s in %d ms (%d ground vertices, %d m of road)" % [
		"plain ground" if ground else "", " + plain roads" if roads else "", Time.get_ticks_msec() - t0, verts, int(road_m)])


## Unseen walls round the test world, so nobody walks or drives off its edge.
static func _walls(part: Node3D, rect: Rect2) -> void:
	var c := rect.get_center()
	for row: Array in [[Vector3(c.x, 6.0, rect.position.y), Vector3(rect.size.x, 40.0, 2.0)], [Vector3(c.x, 6.0, rect.end.y), Vector3(rect.size.x, 40.0, 2.0)],
			[Vector3(rect.position.x, 6.0, c.y), Vector3(2.0, 40.0, rect.size.y)], [Vector3(rect.end.x, 6.0, c.y), Vector3(2.0, 40.0, rect.size.y)]]:
		Props.collider_box(row[1], Transform3D(Basis(), row[0]), part)
