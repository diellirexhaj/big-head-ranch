extends RefCounted
## Draw census (`--shot census`): WHAT the renderer has to draw, per place. Test tool only.
## For every place it stands the player on the ground, turns four ways and reads the renderer's own counts
## (objects / draw calls / triangles, split into the normal picture and the sun-shadow pass), then for the
## busiest heading it lists the meshes inside the camera view and the shadow casters near the camera,
## grouped by the part of the world that made them and by mesh + material, biggest first.
## Env: BHR_CENSUS_PLACES="ranch,downtown,oldtown,castle" (default all), BHR_CENSUS_TOP=25 (rows per table).
## Prints `[census] ...` lines and quits.

static var _main: Node
static var _p: Player
static var _tri_cache: Dictionary = {}


static func run(main: Node, p: Node3D) -> void:
	_main = main
	_p = p as Player
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world := main.get("world") as Node3D
	# the map picture (World.render_map) lifts every draw distance for two frames a moment after the start:
	# wait until that is over, or the A/B tests would read the lifted (zero) limits
	for i in 40:
		if not DrawLod.touched.is_empty() and is_instance_valid(DrawLod.touched[0]) and DrawLod.touched[0].visibility_range_end > 0.0 and i > 4:
			break
		await _wait(0.25)
	await _wait(1.0)
	var top := int(OS.get_environment("BHR_CENSUS_TOP")) if OS.get_environment("BHR_CENSUS_TOP") != "" else 25
	_world_totals(world)
	var places: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	var only := OS.get_environment("BHR_CENSUS_PLACES").split(",", false)
	Game.minutes = 13.0 * 60.0
	if OS.get_environment("BHR_CENSUS_DRIVE") != "":
		await _lod_pics(world)
		print("[census] DONE")
		await _wait(0.3)
		main.get_tree().quit()
		return
	if OS.get_environment("BHR_CENSUS_PICS") != "":
		await _merge_pics(world)
		print("[census] DONE")
		await _wait(0.3)
		main.get_tree().quit()
		return
	for pl: Array in places:
		if not only.is_empty() and not only.has(String(pl[0])):
			continue
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(3.0)
		var best_turn := 0
		var best_draws := -1
		var sums := {}
		for turn in 4:
			_face(turn * PI * 0.5)
			await _wait(1.2)
			var r := await _render_info(20)
			print("[census] %s heading %d: picture %d objects %d draws %d tris | shadows %d objects %d draws %d tris | total %d draws" % [
				pl[0], turn, r.vis_obj, r.vis_draw, r.vis_prim, r.sh_obj, r.sh_draw, r.sh_prim, r.vis_draw + r.sh_draw])
			for k: String in r:
				sums[k] = float(sums.get(k, 0.0)) + float(r[k]) / 4.0
			if int(r.vis_draw + r.sh_draw) > best_draws:
				best_draws = int(r.vis_draw + r.sh_draw)
				best_turn = turn
		print("[census] %s average of 4 headings: picture %d objects %d draws %d tris | shadows %d objects %d draws %d tris" % [
			pl[0], sums.vis_obj, sums.vis_draw, sums.vis_prim, sums.sh_obj, sums.sh_draw, sums.sh_prim])
		_face(best_turn * PI * 0.5)
		await _wait(1.2)
		_view_census(String(pl[0]) + " h%d" % best_turn, world, top)
		if OS.get_environment("BHR_CENSUS_AB") != "":
			await _ab(String(pl[0]) + " h%d" % best_turn, world)
	print("[census] DONE")
	await _wait(0.3)
	main.get_tree().quit()


## A/B in one run, B = the old way, in turns; renderer time per picture. BHR_CENSUS_AB = "lod" (the draw
## distances DrawLod gave switched off), "shader" (the toon shader with its old vertex code put back) or "occ"
## (hiding things behind buildings switched off) or "merge" (the parts StaticMerge joined shown one by one again;
## needs BHR_MERGE_KEEP=1).
static func _ab(tag: String, world: Node3D) -> void:
	var what := OS.get_environment("BHR_CENSUS_AB")
	var vp := _main.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ranges: Array = []
	var mats: Array[ShaderMaterial] = []
	var old_sh: Shader = null
	var new_sh := Toon.shader()
	var vpn := _main.get_viewport()
	var occ_was := vpn.use_occlusion_culling
	if what == "lod":
		for g in DrawLod.touched:
			if is_instance_valid(g):
				ranges.append([g, g.visibility_range_end])
	elif what == "shader":
		old_sh = Shader.new()
		old_sh.code = new_sh.code.replace("uniform float wiggle = 0.0;", "uniform float wiggle = 0.0;
void vertex() {
	if (wiggle > 0.0) {
		VERTEX.x += sin(TIME) * wiggle;
	}
}
")
		var seen := {}
		for g in _all_geo(world):
			var m := _mesh_of(g)
			var n := m.get_surface_count() if m != null else 1
			for s in n:
				var mt := _mat_of(g, m, s)
				if mt is ShaderMaterial and (mt as ShaderMaterial).shader == new_sh and not seen.has(mt):
					seen[mt] = true
					mats.append(mt as ShaderMaterial)
	var sums := {"new": [0.0, 0.0, 0.0, 0.0, 0], "old": [0.0, 0.0, 0.0, 0.0, 0]}
	for rep in 6:
		for on: bool in [true, false]:
			for r: Array in ranges:
				(r[0] as GeometryInstance3D).visibility_range_end = float(r[1]) if on else 0.0
			for mt in mats:
				mt.shader = new_sh if on else old_sh
			if what == "occ":
				vpn.use_occlusion_culling = on
			if what == "merge":
				_merge_show(on)
			await _wait(0.5 if rep > 0 else 2.0)
			var acc: Array = sums["new" if on else "old"]
			for i in 40:
				await _main.get_tree().process_frame
				acc[0] += _main.get_process_delta_time() * 1000.0
				acc[1] += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
				acc[2] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				acc[3] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				acc[4] += 1
	for r: Array in ranges:
		(r[0] as GeometryInstance3D).visibility_range_end = float(r[1])
	for mt in mats:
		mt.shader = new_sh
	vpn.use_occlusion_culling = occ_was
	if what == "merge":
		_merge_show(true)
	var parts: PackedStringArray = []
	for k: String in ["new", "old"]:
		var a: Array = sums[k]
		var n := maxf(float(a[4]), 1.0)
		parts.append("%s: frame %.2f ms, renderer cpu %.2f ms, gpu %.2f ms, %d draw calls" % [k, a[0] / n, a[1] / n, a[2] / n, int(a[3] / n)])
	print("[census] %s A/B %s (%d things, %d materials, 6 x 2 x 40 pictures) | %s" % [tag, what, ranges.size(), mats.size(), " | ".join(parts)])


## Pop-in check: a drive along the whole main road and a walk across Old Town plaza, by day and at night. At every
## step the same moment is drawn twice: with the draw distances DrawLod gave (new) and without them (old). Any
## difference is exactly what can pop in at that distance. Saved to shots/opt/popin/<path>_<step>_new/old.png.
static func _lod_pics(world: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots/opt/popin")
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 900.0
	world.add_child(cam)
	if _main.has_method("_attach_fx"):
		_main.call("_attach_fx", cam)
	cam.current = true
	var ranges: Array = []
	for g in DrawLod.touched:
		if is_instance_valid(g):
			ranges.append([g, g.visibility_range_end])
	var paths: Array = []
	var drive: Array = []
	for i in 14:
		var x := lerpf(-150.0, 310.0, float(i) / 13.0)
		drive.append([Vector3(x, MapBuilder.height(x, -2.5) + 2.2, -2.5), Vector3(x + 40.0, MapBuilder.height(x + 40.0, -2.5) + 1.8, -2.5)])
	paths.append(["drive", drive])
	var walk: Array = []
	for i in 6:
		var t := float(i) / 5.0
		var at := MapBuilder.PLAZA + Vector3(lerpf(-18.0, 18.0, t), 0.0, lerpf(-14.0, 26.0, t))
		at.y = MapBuilder.height(at.x, at.z) + 1.7
		walk.append([at, at + Vector3(sin(t * TAU) * 20.0, 0.0, cos(t * TAU) * 20.0)])
	paths.append(["plaza", walk])
	for night: bool in [false, true]:
		Game.minutes = (21.5 if night else 13.0) * 60.0
		for pa: Array in paths:
			var steps: Array = pa[1]
			for i in steps.size():
				var st: Array = steps[i]
				cam.global_position = st[0]
				cam.look_at(st[1], Vector3.UP)
				_p.global_position = (st[0] as Vector3) + Vector3(0, 40, 0)
				await _wait(0.5 if i > 0 else 1.5)
				# anything DrawLod hides although part of it is close to the camera (should never happen)
				var cp := cam.global_position
				for r: Array in ranges:
					var g := r[0] as GeometryInstance3D
					if not g.is_visible_in_tree():
						continue
					var ga := g.global_transform * g.get_aabb()
					var near := ga.grow(0.0).has_point(cp) or ga.get_center().distance_to(cp) - ga.size.length() * 0.5 < 25.0
					if near and ga.get_center().distance_to(cp) > float(r[1]):
						print("[census] POP %s step %d: %s hidden at %.0f m (limit %.0f m, size %s)" % [pa[0], i, g.get_path(), ga.get_center().distance_to(cp), float(r[1]), ga.size])
				for on: bool in [true, false]:
					for r: Array in ranges:
						(r[0] as GeometryInstance3D).visibility_range_end = float(r[1]) if on else 0.0
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					_main.get_viewport().get_texture().get_image().save_png("res://shots/opt/popin/%s%s_%02d_%s.png" % [pa[0], "_night" if night else "", i, "new" if on else "old"])
	for r: Array in ranges:
		(r[0] as GeometryInstance3D).visibility_range_end = float(r[1])
	print("[census] pop-in pairs saved")
	cam.queue_free()


## Joined meshes on (true) or the old single parts on (false); test runs with BHR_MERGE_KEEP=1 only.
static func _merge_show(joined: bool) -> void:
	for j in StaticMerge.joined_nodes:
		if is_instance_valid(j):
			j.visible = joined
	for mi in StaticMerge.kept_props:
		if is_instance_valid(mi):
			mi.visible = not joined


## Close-up picture pairs of the buildings StaticMerge joined, taken in the same moment: the old single parts,
## then the joined meshes (needs BHR_MERGE_KEEP=1). Saved to shots/opt/merge/ab_<spot>_old/new.png, day and night.
static func _merge_pics(world: Node3D) -> void:
	if StaticMerge.kept_props.is_empty():
		print("[census] no kept parts: run with BHR_MERGE_KEEP=1")
		return
	DirAccess.make_dir_recursive_absolute("res://shots/opt/merge")
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	world.add_child(cam)
	if _main.has_method("_attach_fx"):
		_main.call("_attach_fx", cam)
	cam.current = true
	var spots: Array = []
	for top: String in StaticMerge.TOPS:
		var n := world.get_node_or_null(top) as Node3D
		if n == null:
			continue
		var box := AABB()
		var first := true
		for mi in StaticMerge.kept_props:
			if is_instance_valid(mi) and n.is_ancestor_of(mi):
				var a := mi.global_transform * mi.get_aabb()
				box = a if first else box.merge(a)
				first = false
		if first:
			continue
		var c := box.get_center()
		var r := maxf(box.size.x, box.size.z) * 0.5
		spots.append([top + "_out1", c + Vector3(r * 1.3, r * 0.5, r * 1.1), c])
		spots.append([top + "_out2", c + Vector3(-r * 1.2, r * 0.4, -r * 1.3), c])
		spots.append([top + "_in", Vector3(c.x, box.position.y + 1.7, c.z) + Vector3(r * 0.35, 0, r * 0.2), Vector3(c.x - r * 0.4, box.position.y + 1.4, c.z - r * 0.3)])
	# inside the cinema (seats, screen) and the gear shop
	var gy := MapBuilder.height(252.0, 236.0)
	spots.append(["CinemaHall_seats", Vector3(252.0, gy + 3.2, 240.0), Vector3(252.0, gy + 2.0, 222.0)])
	spots.append(["CinemaHall_lobby", Vector3(244.0, gy + 2.0, 251.0), Vector3(260.0, gy + 1.5, 245.0)])
	var sp0 := CombatExt.SHOP_POS
	var sy := MapBuilder.height(sp0.x, sp0.z)
	spots.append(["CombatShop_inside", Vector3(sp0.x + 0.5, sy + 1.7, sp0.z - 2.5), Vector3(sp0.x - 1.0, sy + 1.3, sp0.z + 3.5)])
	for night: bool in [false, true]:
		Game.minutes = (21.5 if night else 13.0) * 60.0
		for sp: Array in spots:
			cam.global_position = sp[1]
			cam.look_at(sp[2], Vector3.UP)
			_p.global_position = (sp[1] as Vector3) + Vector3(0, 40, 0)   # the player out of the picture
			await _wait(1.2)
			for on: bool in [false, true]:
				_merge_show(on)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				_main.get_viewport().get_texture().get_image().save_png("res://shots/opt/merge/ab_%s%s_%s.png" % [sp[0], "_night" if night else "", "new" if on else "old"])
	print("[census] merge picture pairs: %d spots x day/night" % spots.size())
	cam.queue_free()


static func _wait(t: float) -> void:
	await _main.get_tree().create_timer(t).timeout


static func _face(yaw: float) -> void:
	_p.rotation.y = yaw
	_p._facing = yaw
	_p.set("_yaw", yaw)


static func _put_ground(x: float, z: float) -> void:
	var at := Vector3(x, MapBuilder.height(x, z) + 30.0, z)
	var q := PhysicsRayQueryParameters3D.create(at, at - Vector3(0, 70, 0))
	q.exclude = [_p.get_rid()]
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at.y = (hit.position as Vector3).y + 0.1
	_p.global_position = at
	_p.velocity = Vector3.ZERO
	await _wait(0.4)


## The renderer's own counts, averaged over n frames.
static func _render_info(n: int) -> Dictionary:
	var vp := _main.get_viewport().get_viewport_rid()
	var out := {"vis_obj": 0.0, "vis_draw": 0.0, "vis_prim": 0.0, "sh_obj": 0.0, "sh_draw": 0.0, "sh_prim": 0.0}
	for i in n:
		await RenderingServer.frame_post_draw
		out.vis_obj += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		out.vis_draw += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		out.vis_prim += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		out.sh_obj += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		out.sh_draw += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		out.sh_prim += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	for k: String in out:
		out[k] = int(out[k] / n)
	return out


static func _all_geo(root: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if n is GeometryInstance3D:
			out.append(n as GeometryInstance3D)
	return out


static func _mesh_of(g: GeometryInstance3D) -> Mesh:
	if g is MeshInstance3D:
		return (g as MeshInstance3D).mesh
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		return (g as MultiMeshInstance3D).multimesh.mesh
	return null


static func _instances(g: GeometryInstance3D) -> int:
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var mm := (g as MultiMeshInstance3D).multimesh
		return mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	return 1


static func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var id := m.get_instance_id()
	if _tri_cache.has(id):
		return _tri_cache[id]
	var t := 0
	if m is ArrayMesh:
		var am := m as ArrayMesh
		for s in am.get_surface_count():
			var il := am.surface_get_array_index_len(s)
			t += (il if il > 0 else am.surface_get_array_len(s)) / 3
	elif m is PrimitiveMesh:
		var arr := (m as PrimitiveMesh).get_mesh_arrays()
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			t = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
			t = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	_tri_cache[id] = t
	return t


static func _mat_of(g: GeometryInstance3D, m: Mesh, s: int) -> Material:
	if g.material_override != null:
		return g.material_override
	if g is MeshInstance3D:
		var o := (g as MeshInstance3D).get_surface_override_material(s)
		if o != null:
			return o
	if m != null and s < m.get_surface_count():
		return m.surface_get_material(s)
	return null


## Which part of the world made this node: the first two named levels under the world.
static func _owner_key(g: Node, world: Node) -> String:
	var parts: PackedStringArray = []
	var cur: Node = g
	var chain: Array[Node] = []
	while cur != null and cur != world:
		chain.push_front(cur)
		cur = cur.get_parent()
	if cur == null:
		return "(outside world) " + g.get_path().get_concatenated_names().left(60)
	for n: Node in chain:
		var nm := String(n.name)
		if nm.begins_with("@"):
			continue
		parts.append(nm)
		if parts.size() >= 2:
			break
	if parts.is_empty():
		var sc := chain[0].get_script() as Script if not chain.is_empty() else null
		return "(unnamed %s%s) %s" % [chain[0].get_class() if not chain.is_empty() else "?", (" " + sc.resource_path.get_file()) if sc != null else "", _mesh_key(_mesh_of(g as GeometryInstance3D)).left(40)]
	# names with running numbers (House_12, Lamp37) are folded together
	for i in parts.size():
		var p := parts[i]
		var j := p.length()
		while j > 0 and (p[j - 1] >= "0" and p[j - 1] <= "9" or p[j - 1] == "_"):
			j -= 1
		parts[i] = p.left(j) + ("#" if j < p.length() else "")
	return "/".join(parts)


static func _mesh_key(m: Mesh) -> String:
	if m == null:
		return "(no mesh)"
	if m.resource_path != "":
		return m.resource_path.get_file()
	if m is BoxMesh:
		return "BoxMesh %s" % (m as BoxMesh).size
	if m is PrimitiveMesh:
		return m.get_class()
	if m.resource_name != "":
		return m.resource_name
	return "%s#%d" % [m.get_class(), m.get_instance_id() % 100000]


static func _bump(d: Dictionary, k: String, idx: int, v: int) -> void:
	if not d.has(k):
		d[k] = [0, 0, 0, 0, 0]
	(d[k] as Array)[idx] += v


static func _print_table(title: String, d: Dictionary, sort_idx: int, top: int, heads: String) -> void:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(d[a][sort_idx]) > int(d[b][sort_idx]))
	print("[census] --- %s (%d groups) %s" % [title, keys.size(), heads])
	for i in mini(top, keys.size()):
		var r: Array = d[keys[i]]
		print("[census]   %6d %6d %6d %8d %5d  %s" % [r[0], r[1], r[2], r[3], r[4], keys[i]])


## Meshes inside the camera view (and shadow casters near the camera), grouped.
static func _view_census(tag: String, world: Node3D, top: int) -> void:
	var cam := _main.get_viewport().get_camera_3d()
	if cam == null:
		return
	var planes: Array[Plane] = cam.get_frustum()
	var cp := cam.global_position
	var sun := world.get("sun") as DirectionalLight3D
	var sh_dist := sun.directional_shadow_max_distance if sun != null and sun.shadow_enabled else 0.0
	var by_owner: Dictionary = {}    # key -> [in view, view tris/1000, shadow casters near, draw-surfaces in view, multimesh instances]
	var by_mesh: Dictionary = {}
	var by_owner_mesh: Dictionary = {}
	var no_range: Dictionary = {}   # in view, no draw distance: builder + why
	var size_hist := {"<0.5m": [0, 0], "0.5-1m": [0, 0], "1-2m": [0, 0], "2-4m": [0, 0], "4-8m": [0, 0], ">=8m": [0, 0]}
	var in_view := 0
	var surf_view := 0
	var casters := 0
	var tris_view := 0
	var mats_view := {}
	var meshes_view := {}
	for g in _all_geo(world):
		if not g.is_visible_in_tree() or (g.layers & cam.cull_mask) == 0:
			continue
		if g is MeshInstance3D and (g as MeshInstance3D).mesh == null:
			continue
		var la := g.get_aabb()
		if la.size == Vector3.ZERO and not (g is Label3D or g is Sprite3D):
			continue
		var ga := g.global_transform * la
		var c := ga.get_center()
		var ext := ga.size * 0.5
		var dist := cp.distance_to(c)
		if g.visibility_range_end > 0.0 and dist > g.visibility_range_end + g.visibility_range_end_margin:
			continue
		if g.visibility_range_begin > 0.0 and dist < g.visibility_range_begin - g.visibility_range_begin_margin:
			continue
		var inside := true
		for pl: Plane in planes:
			var r := ext.x * absf(pl.normal.x) + ext.y * absf(pl.normal.y) + ext.z * absf(pl.normal.z)
			if pl.distance_to(c) - r > 0.0:
				inside = false
				break
		var casts := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not (g is Label3D) and dist - ext.length() < sh_dist
		if not inside and not casts:
			continue
		var m := _mesh_of(g)
		var nsurf := m.get_surface_count() if m != null else 1
		var inst := _instances(g)
		var tri := _tris(m) * inst
		var ok := _owner_key(g, world)
		var mk := _mesh_key(m)
		var mat0 := _mat_of(g, m, 0)
		var matk := "%s|%s" % [mk, (mat0.resource_path.get_file() if mat0 != null and mat0.resource_path != "" else ("mat#%d" % (mat0.get_instance_id() % 100000) if mat0 != null else "-"))]
		if g is Label3D:
			mk = "Label3D"
			matk = "Label3D"
		var longest := maxf(ga.size.x, maxf(ga.size.y, ga.size.z)) if inst == 1 else maxf(la.size.x, maxf(la.size.y, la.size.z))
		if inside:
			in_view += 1
			surf_view += nsurf
			tris_view += tri
			_bump(by_owner, ok, 0, 1)
			_bump(by_owner, ok, 1, tri / 1000)
			_bump(by_owner, ok, 3, nsurf)
			_bump(by_owner, ok, 4, inst if inst > 1 else 0)
			_bump(by_mesh, matk, 0, 1)
			_bump(by_owner_mesh, ok + " :: " + mk, 0, 1)
			_bump(by_owner_mesh, ok + " :: " + mk, 1, tri / 1000)
			_bump(by_owner_mesh, ok + " :: " + mk, 3, nsurf)
			if g.visibility_range_end <= 0.0:
				var why: String = "label" if g is Label3D else ["special material", "big", "glows"][DrawLod._materials_ok(g)]
				_bump(no_range, ok + " :: " + why, 0, 1)
				_bump(no_range, ok + " :: " + why, 1, tri / 1000)
				_bump(no_range, ok + " :: " + why, 3, nsurf)
			_bump(by_mesh, matk, 1, tri / 1000)
			_bump(by_mesh, matk, 3, nsurf)
			for s in nsurf:
				var ms := _mat_of(g, m, s)
				if ms != null:
					mats_view[ms.get_instance_id()] = true
			if m != null:
				meshes_view[m.get_instance_id()] = true
		if casts:
			casters += 1
			_bump(by_owner, ok, 2, 1)
			_bump(by_mesh, matk, 2, 1)
			var hk := "<0.5m" if longest < 0.5 else ("0.5-1m" if longest < 1.0 else ("1-2m" if longest < 2.0 else ("2-4m" if longest < 4.0 else ("4-8m" if longest < 8.0 else ">=8m"))))
			(size_hist[hk] as Array)[0] += 1
			(size_hist[hk] as Array)[1] += tri / 1000
	print("[census] %s VIEW: %d instances in view (%d surfaces, %d k tris, %d meshes, %d materials) | %d shadow casters within %.0f m" % [
		tag, in_view, surf_view, tris_view / 1000, meshes_view.size(), mats_view.size(), casters, sh_dist])
	var hs: PackedStringArray = []
	for k: String in size_hist:
		hs.append("%s %d (%dk tris)" % [k, size_hist[k][0], size_hist[k][1]])
	print("[census] %s shadow casters by size: %s" % [tag, ", ".join(hs)])
	_print_table(tag + " BY BUILDER", by_owner, 0, top, "cols: in-view, k-tris, casters, surfaces, mm-instances")
	_print_table(tag + " BY BUILDER (casters)", by_owner, 2, mini(top, 15), "cols: in-view, k-tris, casters, surfaces, mm-instances")
	_print_table(tag + " BY MESH|MATERIAL", by_mesh, 0, top, "cols: in-view, k-tris, casters, surfaces, -")
	_print_table(tag + " BY MESH|MATERIAL (casters)", by_mesh, 2, mini(top, 15), "cols: in-view, k-tris, casters, surfaces, -")
	_print_table(tag + " BY BUILDER :: MESH", by_owner_mesh, 0, top, "cols: in-view, k-tris, -, surfaces, -")
	_print_table(tag + " IN VIEW WITHOUT DRAW DISTANCE", no_range, 0, top, "cols: in-view, k-tris, -, surfaces, -")


## The whole world once: how many drawable things, materials and meshes exist.
static func _world_totals(world: Node3D) -> void:
	var cls := {}
	var n_vis := 0
	var n_cast := 0
	var n_range := 0
	var mats := {}
	var mat_sig := {}
	var meshes := {}
	var mesh_sig := {}
	var mm_inst := 0
	var top_children := {}
	for g in _all_geo(world):
		cls[g.get_class()] = int(cls.get(g.get_class(), 0)) + 1
		if not g.is_visible_in_tree():
			continue
		n_vis += 1
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not (g is Label3D):
			n_cast += 1
		if g.visibility_range_end > 0.0:
			n_range += 1
		mm_inst += _instances(g) if g is MultiMeshInstance3D else 0
		var m := _mesh_of(g)
		if m != null:
			meshes[m.get_instance_id()] = true
			mesh_sig[_mesh_key(m) + "|%s" % m.get_aabb()] = true
			for s in m.get_surface_count():
				var mt := _mat_of(g, m, s)
				if mt != null:
					mats[mt.get_instance_id()] = true
					var sig := mt.get_class()
					if mt is ShaderMaterial:
						var sm := mt as ShaderMaterial
						sig = "%s" % (sm.shader.resource_path if sm.shader else "-")
						for pr: Dictionary in RenderingServer.get_shader_parameter_list(sm.shader.get_rid()) if sm.shader else []:
							sig += "|%s" % [sm.get_shader_parameter(pr.name)]
					mat_sig[sig] = true
		var k := _owner_key(g, world).get_slice("/", 0)
		top_children[k] = int(top_children.get(k, 0)) + 1
	var parts: PackedStringArray = []
	for k: String in cls:
		parts.append("%s %d" % [k, cls[k]])
	print("[census] WORLD drawables: %s | visible %d, casting shadow %d, with draw distance %d, multimesh instances %d" % [", ".join(parts), n_vis, n_cast, n_range, mm_inst])
	print("[census] WORLD %d different materials in use (%d really different by settings), %d different meshes (%d different by kind+size)" % [mats.size(), mat_sig.size(), meshes.size(), mesh_sig.size()])
	var keys: Array = top_children.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(top_children[a]) > int(top_children[b]))
	var tp: PackedStringArray = []
	for i in mini(30, keys.size()):
		tp.append("%s %d" % [keys[i], top_children[keys[i]]])
	print("[census] WORLD visible drawables per top part: %s" % ", ".join(tp))
