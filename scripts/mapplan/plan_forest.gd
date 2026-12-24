extends RefCounted
## Map package B - the FOREST of Evergreen Valley: snowy pines everywhere outside lots, road corridors, water and
## reserved ground (the one question every tree asks is MapPlan.free_ground, answered here by the ground's own
## fast copy of it), thick and dark in the predator woods and round the ruined town, open with a few clumps on
## the farms and in the towns, a wall of trees on the rim.
## Cheap by construction: the wood is cut into chunks of 50 m. Each chunk is ONE MultiMesh of the real pine
## model that is only drawn near the camera; beyond, a 15-triangle pine at the same places, sizes and colours is
## drawn from ONE MultiMesh per 400 m block (shaders/toon/toon_far_trees.gdshader leaves out the trees of every
## chunk that shows its real model), so the whole valley's wood costs a few dozen draws.
## Where every tree stands comes from whole-number arithmetic on its grid cell: the same wood on every PC.
## No class_name (parts are loaded by path, see plan_world.gd).

const Ground := preload("res://scripts/mapplan/plan_ground.gd")
const CHUNK := 50.0            # the real model is drawn per chunk of this size (small: few real trees at once)
const GRID := 6.5             # one tree at most per cell of this size
const KEEP_OFF := 2.6         # trunk to the nearest corridor, lot or water
const NEAR_END := 35.0        # the real model is drawn up to this far from the middle of its chunk (+ half a chunk)
const BLOCK := 200.0          # far trees: one MultiMesh per block of this size and kind (plain, dark) ...
const THIN_AT := 220.0        # ... all its trees while the block's middle is nearer than this, every THIN-th tree beyond
const THIN := 5
const RING_GROUPS := 48        # the woods on the mountains beyond the map: this many MultiMeshes round the ring (culled apart)
const FAR_SHADER := "res://shaders/toon/toon_far_trees.gdshader"
const PINE := "res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb"
const DARK := Color(0.6, 0.7, 0.74)
const MAX_SLOPE := 0.6        # no tree on ground steeper than this (rise over run)
const TREE_TOP_BEYOND := 135.0  # ... and beyond the region's edge (the mountains' lower slopes are wooded)
const TREE_TOP := 62.0        # no trees above this height (bare rock on the mountain tops)
const SOLID_R := 45.0         # trunks are solid this near a player, a vehicle or a "ground_focus" node
const TRUNK_R := [0.26, 0.31, 0.36]   # solid trunk radius by tree size (height scale under 2.2, under 2.64, more)


## Will: plant the forest under root (one node "PlanForest"). Same on every PC.
static func build(root: Node3D) -> void:
	var part := MapPlan.part_root(root, "PlanForest")
	var f := Wood.new()
	f.name = "Wood"
	part.add_child(f)
	f.start(Ground.shared())
	_farm_lines(part)


# ============================================================================================ farms: hedges and snow fences
## The farms stay open fields. Along the back and one side of every farm lot runs a snowy hedge, along the other
## side a wooden snow fence - both just OUTSIDE the lot line (the lot builder owns the line itself), every piece
## only where MapPlan.free_ground allows it, every post on the ground and its rails running post to post.
static func _farm_lines(part: Node3D) -> void:
	var ev: Ground.Eval = Ground.Eval.new(Ground.shared())
	var hedge: Array = []
	var fence: Array = []
	for l: Dictionary in MapPlan.lots("", "rural"):
		var c := Vector2(float(l["x"]), float(l["z"]))
		var f := Vector2(float(l["face"][0]), float(l["face"][1]))
		var p := Vector2(f.y, -f.x)
		var hw := float(l["w"]) * 0.5
		var hd := float(l["d"]) * 0.5
		var back_l := c - f * (hd + 1.3) - p * (hw + 1.3)
		var back_r := c - f * (hd + 1.3) + p * hw
		var front_l := c + f * (hd - 3.0) - p * (hw + 1.3)
		var front_r := c + f * (hd - 3.0) + p * (hw + 2.5)
		var far_r := c - f * hd + p * (hw + 2.5)
		_line(ev, back_l, back_r, 2.0, 0.9, hedge)
		_line(ev, front_l, back_l, 2.0, 0.9, hedge)
		_line(ev, front_r, far_r, 2.4, 0.6, fence)
	if not hedge.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _hedge_mesh()
		mm.instance_count = hedge.size()
		for i in hedge.size():
			var row: Array = hedge[i]
			var a: Vector3 = row[0]
			var b: Vector3 = row[1]
			var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			var k := 0.85 + 0.3 * fposmod(a.x * 0.37 + a.z * 0.61, 1.0)
			var basis := Basis(dir, Vector3.UP * k, dir.cross(Vector3.UP) * (0.9 + 0.2 * fposmod(a.x * 0.73, 1.0)))
			mm.set_instance_transform(i, Transform3D(basis, Vector3((a.x + b.x) * 0.5, minf(a.y, b.y) - 0.12, (a.z + b.z) * 0.5)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "FarmHedges"
		mmi.multimesh = mm
		mmi.visibility_range_end = 420.0 * Settings.view_scale()
		mmi.visibility_range_end_margin = 20.0
		mmi.add_to_group("no_draw_lod")
		part.add_child(mmi)
	if not fence.is_empty():
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.mesh = _snow_fence_mesh()
		mm2.instance_count = fence.size()
		for i in fence.size():
			var row: Array = fence[i]
			var a: Vector3 = row[0]
			var b: Vector3 = row[1]
			# posts stay upright, the rails run from post foot to post foot (the panel is sheared, not tipped)
			var along := (b - a) / 2.4
			var side := Vector3(along.x, 0.0, along.z).normalized().cross(Vector3.UP)
			mm2.set_instance_transform(i, Transform3D(Basis(along, Vector3.UP, side), a))
		var mmi2 := MultiMeshInstance3D.new()
		mmi2.name = "SnowFences"
		mmi2.multimesh = mm2
		mmi2.visibility_range_end = 260.0 * Settings.view_scale()
		mmi2.visibility_range_end_margin = 20.0
		mmi2.add_to_group("no_draw_lod")
		part.add_child(mmi2)
	print("[forest] farms: %d hedge pieces, %d snow fence panels (2 draws)" % [hedge.size(), fence.size()])


## Pieces of `step` metres from a to b, each [foot a, foot b] on the ground, only where the ground is free.
static func _line(ev: Ground.Eval, a: Vector2, b: Vector2, step: float, keep: float, into: Array) -> void:
	var n := int(a.distance_to(b) / step)
	var dir := (b - a).normalized()
	for i in n:
		var p0 := a + dir * (i * step)
		var p1 := a + dir * ((i + 1) * step)
		var mid := (p0 + p1) * 0.5
		if not (ev.free_at(p0.x, p0.y, keep) and ev.free_at(p1.x, p1.y, keep) and ev.free_at(mid.x, mid.y, keep)):
			continue
		into.append([Vector3(p0.x, ev.h(p0.x, p0.y), p0.y), Vector3(p1.x, ev.h(p1.x, p1.y), p1.y)])


## One piece of hedge, 2 m long along x: a lumpy bank of dark twigs, wider at the foot; snow settles on its top.
static func _hedge_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs := [-1.05, -0.4, 0.35, 1.05]
	var tops := [1.15, 1.35, 1.2, 1.3]
	var half := [0.62, 0.7, 0.66, 0.6]
	for i in xs.size() - 1:
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		var a0 := Vector3(x0, 0.0, -float(half[i]))
		var a1 := Vector3(x1, 0.0, -float(half[i + 1]))
		var b0 := Vector3(x0, float(tops[i]), -float(half[i]) * 0.55)
		var b1 := Vector3(x1, float(tops[i + 1]), -float(half[i + 1]) * 0.55)
		var c0 := Vector3(x0, float(tops[i]), float(half[i]) * 0.55)
		var c1 := Vector3(x1, float(tops[i + 1]), float(half[i + 1]) * 0.55)
		var d0 := Vector3(x0, 0.0, float(half[i]))
		var d1 := Vector3(x1, 0.0, float(half[i + 1]))
		_quad(st, a0, a1, b1, b0, Vector3(0, 0.35, -1).normalized())
		_quad(st, b0, b1, c1, c0, Vector3.UP)
		_quad(st, c0, c1, d1, d0, Vector3(0, 0.35, 1).normalized())
	_quad(st, Vector3(-1.05, 0, 0.62), Vector3(-1.05, 0, -0.62), Vector3(-1.05, 1.15, -0.34), Vector3(-1.05, 1.15, 0.34), Vector3.LEFT)
	_quad(st, Vector3(1.05, 0, -0.6), Vector3(1.05, 0, 0.6), Vector3(1.05, 1.3, 0.33), Vector3(1.05, 1.3, -0.33), Vector3.RIGHT)
	var mesh := st.commit()
	mesh.surface_set_material(0, Toon.mat(Color("#4a5a3c"), 1.0))
	return mesh


## One panel of snow fence, 2.4 m along x from post to post: two posts, two rails, upright laths with gaps.
static func _snow_fence_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for px: float in [0.0, 2.4]:
		_box(st, Vector3(px, 0.6, 0.0), Vector3(0.09, 1.5, 0.09))
	for ry: float in [0.42, 1.02]:
		_box(st, Vector3(1.2, ry, 0.05), Vector3(2.4, 0.07, 0.03))
	for i in 9:
		_box(st, Vector3(0.18 + i * 0.255, 0.72, 0.0), Vector3(0.11, 1.12, 0.025))
	var mesh := st.commit()
	mesh.surface_set_material(0, Toon.mat(Color("#8a5136"), 0.35))
	return mesh


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	# Godot draws the side on which the corners run clockwise: turn the quad so that side is the one n points out of
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	var order: Array = [a, c, b, a, d, c] if flip else [a, b, c, a, c, d]
	for p: Vector3 in order:
		st.set_normal(n)
		st.add_vertex(p)


static func _box(st: SurfaceTool, c: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := Vector3.ZERO
			w[(axis + 2) % 3] = 1.0
			var o := c + n * h[axis]
			var du := u * h[(axis + 1) % 3]
			var dw := w * h[(axis + 2) % 3]
			_quad(st, o - du - dw, o + du - dw, o + du + dw, o - du + dw, n)


class Wood extends Node3D:
	var shared: Dictionary
	var kinds: Dictionary = {}       # district id -> kind
	var keys: Array = []
	var out: Array = []
	var trees := 0
	var draws := 0
	var mutex := Mutex.new()
	var places: Dictionary = {}      # chunk -> [plain trees, dark trees] (12 numbers a tree: its transform)
	var solid: Dictionary = {}       # chunk -> StaticBody3D with the trunks, only near somebody
	var trunk_shapes: Array = []
	var last_sig := -1
	var keep_lines: Array = []       # [a, b, radius]: the race circuit, the railway, fence lines (no tree on them)
	var keep_areas: Array = []       # PackedVector2Array: inside the race circuit

	func start(s: Dictionary) -> void:
		var t0 := Time.get_ticks_msec()
		shared = s
		add_to_group("no_draw_lod")
		for ds: Dictionary in MapPlan.districts():
			kinds[String(ds["id"])] = String(ds["kind"])
		_keep_outs()
		var b: Rect2 = MapPlan.bounds()
		# out to the edge of the ground tiles: the wood goes on up the hills beyond the region
		var tx0 := floorf(b.position.x / Ground.TILE) * Ground.TILE
		var tz0 := floorf(b.position.y / Ground.TILE) * Ground.TILE
		var tx1 := ceilf(b.end.x / Ground.TILE) * Ground.TILE
		var tz1 := ceilf(b.end.y / Ground.TILE) * Ground.TILE
		for cz in range(floori(tz0 / CHUNK), ceili(tz1 / CHUNK)):
			for cx in range(floori(tx0 / CHUNK), ceili(tx1 / CHUNK)):
				keys.append(Vector2i(cx, cz))
		out.resize(keys.size())
		if bool(shared["exact"]):
			var gid := WorkerThreadPool.add_group_task(_job, keys.size(), -1, true, "forest chunks")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			for q in keys.size():
				_job(q)
		var t1 := Time.get_ticks_msec()
		var near_mesh := _pine(Color.WHITE)
		var near_dark := _pine(DARK)
		var far_mesh := _far_pine()
		var far_mat := _far_mat()
		var k := Settings.view_scale()
		var near_end := (NEAR_END + CHUNK * 0.5) * k
		var far_bufs: Dictionary = {}    # Vector3i(block x, block z, kind) -> 16 numbers a tree: its transform + its chunk's middle
		for q in keys.size():
			var res: Array = out[q]
			if not ((res[0] as PackedFloat32Array).is_empty() and (res[1] as PackedFloat32Array).is_empty()):
				places[keys[q]] = res
			for variant in 2:
				var buf: PackedFloat32Array = res[variant]
				if buf.is_empty():
					continue
				@warning_ignore("integer_division")
				var count := buf.size() / 12
				trees += count
				var key: Vector2i = keys[q]
				var near := _mmi(near_mesh if variant == 0 else near_dark, buf, count)
				near.name = "T_%d_%d_%d" % [key.x, key.y, variant]
				# the box the engine measures the visibility range from: the chunk (trees reach a cell past its edge),
				# from the lowest foot to the highest top. The far shader measures from the same middle.
				var y0 := INF
				var y1 := -INF
				for i in range(7, buf.size(), 12):
					y0 = minf(y0, buf[i])
					y1 = maxf(y1, buf[i])
				var box := AABB(Vector3(key.x * CHUNK - 10.0, y0 - 1.0, key.y * CHUNK - 10.0), Vector3(CHUNK + 20.0, y1 - y0 + 17.0, CHUNK + 20.0))
				near.custom_aabb = box
				near.visibility_range_end = near_end
				near.visibility_range_end_margin = 0.0
				# the real model casts no shadow: the far pine at the same places does (13 triangles, not 228)
				near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(near)
				var shade := _mmi(far_mesh, buf, count)
				shade.name = "S_%d_%d_%d" % [key.x, key.y, variant]
				shade.material_override = far_mat[variant]
				shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				shade.custom_aabb = box
				shade.visibility_range_end = near_end
				shade.visibility_range_end_margin = 0.0
				add_child(shade)
				draws += 1
				var mid := box.get_center()
				var bk := Vector3i(floori(key.x * CHUNK / BLOCK), floori(key.y * CHUNK / BLOCK), variant)
				var fb: PackedFloat32Array = far_bufs.get(bk, PackedFloat32Array())
				var tail := PackedFloat32Array([mid.x, mid.y, mid.z, 0.0])
				for i in range(0, buf.size(), 12):
					fb.append_array(buf.slice(i, i + 12))
					fb.append_array(tail)
				far_bufs[bk] = fb
		out.clear()
		var far_block_mats := _far_block_mats(near_end - 1.0)
		for bk: Vector3i in far_bufs:
			var fb: PackedFloat32Array = far_bufs[bk]
			# every THIN-th tree, a little wider, for the blocks far away (fog hides the rest)
			var thin := PackedFloat32Array()
			@warning_ignore("integer_division")
			var n_all := fb.size() / 16
			for i in range(0, n_all, THIN):
				var row := fb.slice(i * 16, i * 16 + 16)
				row[0] *= 1.35
				row[2] *= 1.35
				row[8] *= 1.35
				row[10] *= 1.35
				thin.append_array(row)
			for version in 2:
				var buf2: PackedFloat32Array = fb if version == 0 else thin
				if buf2.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				mm.mesh = far_mesh
				@warning_ignore("integer_division")
				mm.instance_count = buf2.size() / 16
				mm.buffer = buf2
				var far := MultiMeshInstance3D.new()
				far.multimesh = mm
				far.name = "FarBlock_%d_%d_%d_%d" % [bk.x, bk.y, bk.z, version]
				far.material_override = far_block_mats[bk.z]
				far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# the switch is measured from the block's middle (a fixed box, the same for both versions)
				far.custom_aabb = AABB(Vector3(bk.x * BLOCK, -20.0, bk.y * BLOCK), Vector3(BLOCK, 200.0, BLOCK))
				if version == 0:
					far.visibility_range_end = THIN_AT * k
				else:
					far.visibility_range_begin = THIN_AT * k
				far.add_to_group("no_draw_lod")
				add_child(far)
				draws += 1
		var beyond := _outer_wood(far_mesh, far_mat[0])
		for r: float in TRUNK_R:
			var cyl := CylinderShape3D.new()
			cyl.radius = r
			cyl.height = 5.0
			trunk_shapes.append(cyl)
		var tm := Timer.new()
		tm.wait_time = 0.25
		tm.autostart = true
		tm.timeout.connect(_tick)
		add_child(tm)
		print("[forest] %d pines in %d chunks of %d m and %d far blocks of %d m (%d MultiMeshes: the real model near, a 15-triangle pine far), %d more on the mountains beyond the map; places %d ms, meshes %d ms" % [
			trees, places.size(), int(CHUNK), far_bufs.size(), int(BLOCK), draws, beyond, t1 - t0, Time.get_ticks_msec() - t1])

	## Woods on the lower slopes of the mountains beyond the map (the ground's ring mesh): far pines only, big and
	## thin on the ground, in 16 MultiMeshes round the ring. They stand exactly on the ring's triangles.
	func _outer_wood(far_mesh: Mesh, mat: Material) -> int:
		var st: Ground.Streamer = Ground.streamer()
		if st == null or st.outer_v.is_empty():
			return 0
		var nc := st.outer_cols
		var nrw := st.outer_rows
		var bufs: Array = []
		for g in RING_GROUPS:
			bufs.append(PackedFloat32Array())
		var total := 0
		for c in nc:
			var cn := (c + 1) % nc
			@warning_ignore("integer_division")
			var buf: PackedFloat32Array = bufs[mini(c * RING_GROUPS / nc, RING_GROUPS - 1)]
			var foot := st.outer_v[c * nrw].y
			for r in mini(nrw - 1, 6):
				var a := st.outer_v[c * nrw + r]
				var b := st.outer_v[c * nrw + r + 1]
				var e := st.outer_v[cn * nrw + r]
				var d := st.outer_v[cn * nrw + r + 1]
				var count := int(((e - a).length() + (d - b).length()) * 0.5 * (b - a).length() / 900.0)
				for i in count:
					var u := _hash(c * 97 + i, r, 11)
					var v := _hash(c * 97 + i, r, 12)
					var p := a + (e - a) * u + (b - a) * v if u + v <= 1.0 else d + (b - d) * (1.0 - u) + (e - d) * (1.0 - v)
					# thinner with height, none above the tree line
					if _hash(c * 97 + i, r, 13) > 1.0 - smoothstep(55.0, 105.0, p.y - foot):
						continue
					var s := lerpf(2.6, 4.0, _hash(c * 97 + i, r, 14))
					var yaw := _hash(c * 97 + i, r, 15) * TAU
					var cs := cos(yaw) * s
					var sn := sin(yaw) * s
					buf.append_array(PackedFloat32Array([cs, 0.0, sn, p.x, 0.0, s, 0.0, p.y - 0.3, -sn, 0.0, cs, p.z]))
					total += 1
			@warning_ignore("integer_division")
			bufs[mini(c * RING_GROUPS / nc, RING_GROUPS - 1)] = buf
		for g in RING_GROUPS:
			var buf: PackedFloat32Array = bufs[g]
			if buf.is_empty():
				continue
			@warning_ignore("integer_division")
			var mmi := _mmi(far_mesh, buf, buf.size() / 12)
			mmi.name = "Beyond_%d" % g
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
		return total

	## Ground features MapPlan.free_ground does not know yet: the race circuit (and the field inside it), the
	## two railway lines, fence lines, ponds. No tree stands on them.
	func _keep_outs() -> void:
		for f: Dictionary in MapPlan.features():
			var raw: Variant = f.get("pts")
			var kind := String(f.get("kind", ""))
			if kind == "pond" and f.get("rect") is Array:
				var r: Array = f["rect"]
				var c := Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5)
				keep_lines.append([c, c, maxf(float(r[2]), float(r[3])) * 0.5 + 3.0])
				continue
			if not (raw is Array) or (raw as Array).size() < 2 or not (kind in ["track", "fence"]):
				continue
			var pts := PackedVector2Array()
			for q: Array in raw:
				pts.append(Vector2(float(q[0]), float(q[1])))
			var rad := float(f.get("w", 0.0)) * 0.5 + 5.0 if kind == "track" else 2.2
			var closed := bool(f.get("closed", false))
			for i in pts.size() - (0 if closed else 1):
				keep_lines.append([pts[i], pts[(i + 1) % pts.size()], rad])
			if kind == "track" and closed:
				keep_areas.append(pts)
		var rail: Dictionary = MapPlan.data().get("rail", {})
		for id: String in rail:
			var line: Array = rail[id]
			for i in line.size() - 1:
				keep_lines.append([Vector2(float(line[i][0]), float(line[i][1])), Vector2(float(line[i + 1][0]), float(line[i + 1][1])), 6.0])

	## Solid trunks only where somebody is: one body per chunk near a player, a vehicle or a "ground_focus"
	## node, made when they come near and freed when they have gone. Nothing happens while nobody changes chunk.
	func _tick() -> void:
		var sig := 17
		var pts: Array = []
		for g: String in ["players", "vehicles", "ground_focus"]:
			for nd: Node in get_tree().get_nodes_in_group(g):
				if nd is Node3D and (nd as Node3D).is_inside_tree():
					var p := (nd as Node3D).global_position
					pts.append(p)
					sig = hash([sig, floori(p.x / 10.0), floori(p.z / 10.0)])
		if sig == last_sig:
			return
		last_sig = sig
		var want := {}
		for p: Vector3 in pts:
			for cz in range(floori((p.z - SOLID_R) / CHUNK), floori((p.z + SOLID_R) / CHUNK) + 1):
				for cx in range(floori((p.x - SOLID_R) / CHUNK), floori((p.x + SOLID_R) / CHUNK) + 1):
					want[Vector2i(cx, cz)] = true
		for key: Vector2i in want:
			if not solid.has(key) and places.has(key):
				solid[key] = _trunks(key)
		for key: Vector2i in solid.keys():
			if not want.has(key):
				(solid[key] as Node).queue_free()
				solid.erase(key)

	func _trunks(key: Vector2i) -> StaticBody3D:
		var sb := StaticBody3D.new()
		sb.name = "Trunks_%d_%d" % [key.x, key.y]
		sb.collision_layer = 1
		sb.collision_mask = 0
		for buf: PackedFloat32Array in places[key]:
			for i in range(0, buf.size(), 12):
				var s := buf[i + 5]
				var owner_id := sb.create_shape_owner(sb)
				sb.shape_owner_add_shape(owner_id, trunk_shapes[0 if s < 2.2 else (1 if s < 2.64 else 2)])
				sb.shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, Vector3(buf[i + 3], buf[i + 7] + 2.4, buf[i + 11])))
		add_child(sb)
		return sb

	func _mmi(mesh: Mesh, buf: PackedFloat32Array, count: int) -> MultiMeshInstance3D:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = count
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.add_to_group("no_draw_lod")
		return mmi

	## The snowy pine of the wild land (the model joined into one mesh, toon materials), optionally darker.
	func _pine(tint: Color) -> Mesh:
		var parts := MapDressing.parts(PINE, 1.0)
		if parts.is_empty():
			return _far_pine()
		var m := parts[0][0] as Mesh
		if tint == Color.WHITE:
			return m
		var copy := m.duplicate() as Mesh
		for si in copy.get_surface_count():
			var sm := copy.surface_get_material(si) as ShaderMaterial
			if sm == null:
				continue
			var c: Variant = sm.get_shader_parameter("albedo")
			if c is Color and (c as Color).g > (c as Color).r * 1.1:
				copy.surface_set_material(si, Toon.mat((c as Color) * tint, 1.0))
		return copy

	## The far pine: two five-sided tiers, white at each tip and green at each hem, on a three-sided trunk (13
	## triangles), at the real model's size so the swap between the two does not show.
	func _far_pine() -> Mesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var green := Color(0.04, 0.6, 0.54).srgb_to_linear()   # the real model's teal, a little deeper
		# the tips a little green: from far away and from the air a wood reads as wood, not as a field of snow
		var snow := Color(0.93, 0.96, 1.0).lerp(Color(0.04, 0.6, 0.54), 0.15).srgb_to_linear()
		# a short three-sided trunk from under the ground to the lowest bough: the tree stands on the ground (seen
		# from the side and by the map audit), also on a steep rim slope
		var bark := Color(0.36, 0.25, 0.19).srgb_to_linear()
		for i in 3:
			var a0 := float(i) / 3.0 * TAU
			var a1 := float(i + 1) / 3.0 * TAU
			var nrm := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
			var q0 := Vector3(cos(a0) * 0.17, -0.7, sin(a0) * 0.17)
			var q1 := Vector3(cos(a1) * 0.17, -0.7, sin(a1) * 0.17)
			var top := Vector3(0.0, 1.1, 0.0)   # one triangle a side, closing inside the lowest boughs
			for q: Vector3 in [q0, top, q1]:
				st.set_color(bark)
				st.set_normal(nrm)
				st.add_vertex(q)
		var tiers := [[0.75, 3.2, 1.22], [2.3, 4.55, 0.85]]   # hem height, tip height, hem radius (two tiers: 13 triangles a tree)
		for t: Array in tiers:
			var y0: float = t[0]
			var y1: float = t[1]
			var r: float = t[2]
			for i in 5:
				var a0 := float(i) / 5.0 * TAU
				var a1 := float(i + 1) / 5.0 * TAU
				var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
				var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
				var tip := Vector3(0, y1, 0)
				var slope := r / (y1 - y0)
				st.set_color(snow)
				st.set_normal(Vector3(cos((a0 + a1) * 0.5), slope, sin((a0 + a1) * 0.5)).normalized())
				st.add_vertex(tip)
				st.set_color(green)
				st.set_normal(Vector3(cos(a1), slope, sin(a1)).normalized())
				st.add_vertex(p1)
				st.set_color(green)
				st.set_normal(Vector3(cos(a0), slope, sin(a0)).normalized())
				st.add_vertex(p0)
		return st.commit()

	## The far trees' materials (plain, dark): the toon light of every other material, and the rule that a tree
	## is left out while its chunk is nearer than hide_r (its real model is drawn then).
	func _far_block_mats(hide_r: float) -> Array:
		var mats: Array = []
		var sh := load(FAR_SHADER) as Shader
		for tint: Color in [Color.WHITE, DARK]:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("albedo", tint)
			sm.set_shader_parameter("use_vertex_color", true)
			sm.set_shader_parameter("rim_strength", 0.0)
			sm.set_shader_parameter("hide_r", hide_r)
			mats.append(sm)
		return mats

	func _far_mat() -> Array:
		var mats: Array = []
		for tint: Color in [Color.WHITE, DARK]:
			var m: Material = Toon.mat(Color(0.0, 0.5, 0.46) * tint, 0.0)
			if Toon.shader():
				var sm := ShaderMaterial.new()
				sm.shader = Toon.shader()
				sm.set_shader_parameter("albedo", tint)
				sm.set_shader_parameter("use_vertex_color", true)
				sm.set_shader_parameter("snow_receive", 0.0)
				sm.set_shader_parameter("rim_strength", 0.0)
				m = sm
			mats.append(m)
		return mats

	# ------------------------------------------------------------------------------------ where the trees stand
	func _hash(ix: int, iz: int, salt: int) -> float:
		var n := (ix * 73856093) ^ (iz * 19349663) ^ (salt * 83492791)
		n = (n ^ (n >> 13)) * 1274126177
		n = n ^ (n >> 16)
		return float(n & 0xFFFFFF) / 16777216.0

	## Soft patches about 80 m across, 0..1 (clearings and clumps).
	func _patch(x: float, z: float) -> float:
		var fx := x / 80.0
		var fz := z / 80.0
		var ix := floori(fx)
		var iz := floori(fz)
		var tx := fx - ix
		var tz := fz - iz
		tx = tx * tx * (3.0 - 2.0 * tx)
		tz = tz * tz * (3.0 - 2.0 * tz)
		return lerpf(lerpf(_hash(ix, iz, 7), _hash(ix + 1, iz, 7), tx), lerpf(_hash(ix, iz + 1, 7), _hash(ix + 1, iz + 1, 7), tx), tz)

	## How thick the wood is at a point (0..1) and whether it is the dark wood: [density, dark].
	func _zone(x: float, z: float, rim_d: float, rim: float) -> Array:
		var wild := MapPlan.wild_at(x, z)
		if wild != "" and wild != "whitetail_meadows":
			return [0.58, true]            # Bear Woods, Wolf Ridge, Hollowbrook: thick and dark
		if rim_d < rim:
			# the rim and the hills beyond: wood in clumps and tongues with open snow between (no straight band)
			# (beyond the region's edge thinner: seen only from afar)
			return [(0.9 if rim_d > 0.0 else 0.55) * smoothstep(0.22, 0.5, _patch(x * 0.7, z * 0.7)), false]
		var p := _patch(x, z)
		if wild == "whitetail_meadows":
			return [0.45 * smoothstep(0.35, 0.65, p), false]   # open meadows with groves
		match String(kinds.get(MapPlan.district_at(x, z), "")):
			"town", "city", "homes", "industry", "airport", "station":
				return [0.1 * smoothstep(0.45, 0.7, p), false]
			"farms", "ranch":
				return [0.07 * smoothstep(0.55, 0.8, p), false]
			"ruins", "secret":
				return [0.95, true]
			"park", "fun":
				return [0.5 * smoothstep(0.3, 0.6, p), false]
			"landmark":
				return [0.6 * smoothstep(0.2, 0.55, p), false]
			"wild":
				return [0.9, true]             # the rest of a wild district (beside its roads)
		return [0.25 + 0.5 * smoothstep(0.3, 0.7, p), false]       # the country between the places

	func _job(q: int) -> void:
		var key: Vector2i = keys[q]
		var ev: Ground.Eval = Ground.Eval.new(shared)
		var rim := float(shared["rim"])
		var plain := PackedFloat32Array()
		var dark_buf := PackedFloat32Array()
		var x0 := key.x * CHUNK
		var z0 := key.y * CHUNK
		var lines: Array = []
		for ln: Array in keep_lines:
			var a: Vector2 = ln[0]
			var e: Vector2 = ln[1]
			var rad := float(ln[2])
			if maxf(a.x, e.x) + rad > x0 and minf(a.x, e.x) - rad < x0 + CHUNK and maxf(a.y, e.y) + rad > z0 and minf(a.y, e.y) - rad < z0 + CHUNK:
				lines.append(ln)
		var i0 := ceili(x0 / GRID)
		var j0 := ceili(z0 / GRID)
		var i1 := ceili((x0 + CHUNK) / GRID)
		var j1 := ceili((z0 + CHUNK) / GRID)
		for j in range(j0, j1):
			for i in range(i0, i1):
				var x := (i + 0.5 + (_hash(i, j, 1) - 0.5) * 0.8) * GRID
				var z := (j + 0.5 + (_hash(i, j, 2) - 0.5) * 0.8) * GRID
				var rim_d := ev.rim_dist(x, z)   # the rim (and its wood) starts beyond a pad + ramp near the edge (the airfield)
				var zn := _zone(x, z, rim_d, rim)
				if _hash(i, j, 3) >= float(zn[0]):
					continue
				if rim_d < rim:
					# the rim is no building ground, but trees stand on it: keep off roads and water only
					if ev.near(x, z) and ev.q_d - ev.scor[ev.q_i] < KEEP_OFF:
						continue
					ev.water(x, z)
					if ev.wd < KEEP_OFF + 1.0:
						continue
				elif not ev.free_at(x, z, KEEP_OFF):
					continue
				var blocked := false
				for ln: Array in lines:
					if Geometry2D.get_closest_point_to_segment(Vector2(x, z), ln[0], ln[1]).distance_to(Vector2(x, z)) < float(ln[2]):
						blocked = true
						break
				if blocked:
					continue
				for area: PackedVector2Array in keep_areas:
					if Geometry2D.is_point_in_polygon(Vector2(x, z), area):
						blocked = true
						break
				if blocked:
					continue
				var y := ev.h(x, z)
				if y > (TREE_TOP if rim_d > 0.0 else TREE_TOP_BEYOND):
					continue
				# the slope under the trunk: none on ground steeper than MAX_SLOPE (bare rim rock), and every tree
				# set into its slope by its foot's half width, so no side of its foot hangs in the air
				var gx := absf(ev.h(x + 1.0, z) - ev.h(x - 1.0, z)) * 0.5
				var gz := absf(ev.h(x, z + 1.0) - ev.h(x, z - 1.0)) * 0.5
				var slope := sqrt(gx * gx + gz * gz)
				if slope > MAX_SLOPE:
					continue
				y -= slope
				var dark := bool(zn[1])
				var s := lerpf(1.7, 2.7, _hash(i, j, 4)) * (1.12 if dark else 1.0)
				var yaw := _hash(i, j, 5) * TAU
				# slimmer and taller than the model's own shape: a trunk you can see under the boughs, not a mushroom
				var cs := cos(yaw) * s * 0.78
				var sn := sin(yaw) * s * 0.78
				var row := PackedFloat32Array([cs, 0.0, sn, x, 0.0, s * 1.1, 0.0, y - 0.12, -sn, 0.0, cs, z])
				if dark:
					dark_buf.append_array(row)
				else:
					plain.append_array(row)
		mutex.lock()
		out[q] = [plain, dark_buf]
		mutex.unlock()
