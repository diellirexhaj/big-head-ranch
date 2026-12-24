extends Node3D
## Map package B's own picture tour and number check (ground, water, forest of the new map), without the rest
## of the game: the same sky, sun, fog and painted look as World, then plan_ground / plan_water / plan_forest.
## Test tool only. Run (through the queue):
##   bash /e/rg-wt/gslot.sh mapb "$G" --path . --resolution 1600x900 res://tools/mapb_tour.tscn -- --newmap --mapb first
## Sets: first (corner, river bank, lake, region, numbers) | region | corner | river | lake | numbers | all.
## Add --noforest to leave the trees out. Pictures: shots/full/mapb_*.png. Numbers: lines starting with [mapb].
## In the game itself (the whole new map, through plan_world.gd):  -- --host --new --nosave --newmap --shot mapb_first
## (main.gd calls run(); the set is what follows "mapb_").

const Ground := preload("res://scripts/mapplan/plan_ground.gd")
const Water := preload("res://scripts/mapplan/plan_water.gd")
const Forest := preload("res://scripts/mapplan/plan_forest.gd")

var cam: Camera3D
var env: Environment
var tour_set := "first"
var with_forest := true
var in_game := false


## The tour inside the running game (main.gd, --shot mapb_<set>): the world is already built by plan_world.gd.
static func run(main: Node, _p: Node3D) -> void:
	var t: Node3D = (load("res://tools/mapb_tour.gd") as GDScript).new()
	t.set("in_game", true)
	t.set("tour_set", Settings.cl_shot.trim_prefix("mapb").trim_prefix("_"))
	if String(t.get("tour_set")) == "":
		t.set("tour_set", "first")
	main.add_child(t)
	await t.tree_exited


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--mapb")
	if at >= 0 and at + 1 < args.size():
		tour_set = args[at + 1]
	with_forest = not args.has("--noforest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	cam = Camera3D.new()
	cam.far = 7000.0
	cam.fov = 75.0
	add_child(cam)
	cam.make_current()
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		cam.add_child((load("res://scenes/fx/post_fx.tscn") as PackedScene).instantiate())
	if in_game:
		for we: Node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			env = (we as WorldEnvironment).environment
		if env == null or Ground.streamer() == null:
			print("[mapb] the new map is not built (start with --newmap)")
		else:
			await get_tree().process_frame
			await _run()
		get_tree().quit()
		return
	MapPlan.force(true)
	_environment()
	var t0 := Time.get_ticks_msec()
	Ground.build(self)
	var t1 := Time.get_ticks_msec()
	Water.build(self)
	var t2 := Time.get_ticks_msec()
	if with_forest:
		Forest.build(self)
	var t3 := Time.get_ticks_msec()
	print("[mapb] build: ground %d ms, water %d ms, forest %d ms" % [t1 - t0, t2 - t1, t3 - t2])
	await get_tree().process_frame
	await get_tree().physics_frame
	await _run()
	get_tree().quit()


func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var elev := 0.866
	var day_t := 0.333
	var pitch := lerpf(0.08, 0.75, elev)
	var yaw := lerpf(-1.2, 1.2, day_t)
	if ResourceLoader.exists("res://shaders/sky/winter_sky.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/sky/winter_sky.gdshader")
		sm.set_shader_parameter("day_zenith", Color(0.22, 0.46, 0.86))
		sm.set_shader_parameter("day_horizon", Color(0.74, 0.85, 0.96))
		sm.set_shader_parameter("day_amount", 1.0)
		sm.set_shader_parameter("sunset_amount", 0.0)
		sm.set_shader_parameter("moon_vis", 0.0)
		sm.set_shader_parameter("aurora_amount", 0.0)
		sm.set_shader_parameter("fancy", true)
		sm.set_shader_parameter("sun_dir", Basis.from_euler(Vector3(-pitch, yaw, 0.0)).z)
		sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.85
	env.ambient_light_color = Color(0.40, 0.60, 1.0)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3.0
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.62, 0.75, 0.93)
	env.fog_density = 0.0013 * 0.75
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 80.0 if Settings.graphics_preset <= 1 else 160.0
	sun.shadow_blur = 2.0
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.rotation = Vector3(-pitch, yaw, 0.0)
	add_child(sun)
	RenderingServer.global_shader_parameter_set("g_night", 0.0)
	RenderingServer.global_shader_parameter_set("g_snow", 0.85)


func _g(x: float, z: float) -> float:
	return MapPlan.height(x, z)


func _tree_near(p: Vector3, r: float) -> bool:
	var wood := get_tree().root.find_child("Wood", true, false)
	if wood == null:
		return false
	var places: Dictionary = wood.get("places")
	for cz in range(floori((p.z - r) / Forest.CHUNK), floori((p.z + r) / Forest.CHUNK) + 1):
		for cx in range(floori((p.x - r) / Forest.CHUNK), floori((p.x + r) / Forest.CHUNK) + 1):
			for buf: PackedFloat32Array in places.get(Vector2i(cx, cz), []):
				for i in range(0, buf.size(), 12):
					if Vector2(buf[i + 3] - p.x, buf[i + 11] - p.z).length() < r:
						return true
	return false


## One picture: camera at `from` looking at `to` (both get the ground height added to their y).
func _shot(nm: String, from: Vector3, to: Vector3, ortho: float = 0.0, fog: bool = true) -> void:
	var f := Vector3(from.x, from.y + (0.0 if ortho > 0.0 else maxf(_g(from.x, from.z), MapPlan.surface_height(from.x, from.z))), from.z)
	var t := Vector3(to.x, to.y + (0.0 if ortho > 0.0 else _g(to.x, to.z)), to.z)
	if ortho > 0.0:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = ortho
		cam.global_position = f
		cam.global_basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))   # straight down, north (-z) up
		env.fog_enabled = false
	else:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		# never inside a tree: step towards the target until no trunk stands within 5 m
		for i in 12:
			if not _tree_near(f, 2.4):
				break
			var step := Vector3(t.x - f.x, 0.0, t.z - f.z).normalized() * 3.0
			f = Vector3(f.x + step.x, from.y + maxf(_g(f.x + step.x, f.z + step.z), MapPlan.surface_height(f.x + step.x, f.z + step.z)), f.z + step.z)
		cam.global_position = f
		cam.look_at(t, Vector3.UP)
		env.fog_enabled = fog
	if ortho <= 0.0 or ortho < 600.0:
		# what a player standing at the camera would have round him (exact near, mid further, far beyond)
		Ground.settle(Vector3(to.x, 0.0, to.z) if ortho > 0.0 else f, Ground.NEAR_R, Ground.EXACT_VIEW)
	for i in 14:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "res://shots/full/mapb_%s%s.png" % ["game_" if in_game else "", nm]
	get_viewport().get_texture().get_image().save_png(path)
	print("[mapb] picture %s" % path)


func _run() -> void:
	var o := MapPlan.origin()   # the proof corner's numbers below are in the town frame (MAP_PLAN 4 before plan v5)
	var water: Dictionary = MapPlan.data().get("water", {})
	var lake: Dictionary = water.get("lake", {})
	var lc := Vector2(float(lake["c"][0]), float(lake["c"][1]))
	# a stretch of the river north of the proof corner (the nearest bank to Maple Hill), away from the ring bridge
	var river: Array = (water["rivers"] as Array)[1]["pts"]
	var rp := Vector2(float(river[8][0]), float(river[8][1]))
	var rq := Vector2(float(river[12][0]), float(river[12][1]))
	var rdir := (rq - rp).normalized()
	var rn := Vector2(-rdir.y, rdir.x)
	if rn.y < 0.0:
		rn = -rn   # the bank on the town side (south)
	if tour_set in ["first", "region", "all"]:
		var bc := MapPlan.bounds().get_center()
		await _shot("region_top", Vector3(bc.x, 900.0, bc.y), Vector3(bc.x, 0.0, bc.y), 2150.0)
		cam.far = 7000.0
		await _shot("region_air", Vector3(bc.x, 1250.0, MapPlan.bounds().end.y + 750.0), Vector3(bc.x, 0.0, bc.y - 125.0), 0.0, false)
	if tour_set in ["first", "corner", "all"]:
		await _shot("corner_top", Vector3(o.x - 85.0, 400.0, o.y - 145.0), Vector3(o.x - 85.0, 0.0, o.y - 145.0), 190.0)
		# the same view with the plan drawn on it: carriageway edges (dark), corridor edges (orange), building boxes (blue)
		var lines := _plan_overlay(Rect2(o.x - 260.0, o.y - 260.0, 350.0, 240.0))
		await _shot("corner_top_plan", Vector3(o.x - 85.0, 400.0, o.y - 145.0), Vector3(o.x - 85.0, 0.0, o.y - 145.0), 190.0)
		lines.queue_free()
		await _shot("corner_junction", Vector3(o.x + 10.0, 1.7, o.y - 97.0), Vector3(o.x - 130.0, 1.0, o.y - 100.0))
		await _shot("corner_climb", Vector3(o.x - 130.0, 1.7, o.y - 88.0), Vector3(o.x - 130.0, 1.0, o.y - 190.0))
		await _shot("corner_side", Vector3(o.x - 100.0, 1.3, o.y - 128.0), Vector3(o.x - 150.0, 0.5, o.y - 175.0))
		await _shot("corner_air", Vector3(o.x + 40.0, 70.0, o.y - 20.0), Vector3(o.x - 110.0, 0.0, o.y - 150.0))
	if tour_set in ["first", "river", "all"]:
		var bank := rp + rn * 24.0
		await _shot("river_bank", Vector3(bank.x, 1.7, bank.y), Vector3(rq.x + rdir.x * 40.0, 0.0, rq.y + rdir.y * 40.0))
		var low := rp + rn * 15.5
		await _shot("river_edge", Vector3(low.x, 1.2, low.y), Vector3(rp.x + rdir.x * 14.0 - rn.x * 4.0, 0.0, rp.y + rdir.y * 14.0 - rn.y * 4.0))
		await _shot("river_air", Vector3(rp.x + rn.x * 70.0 - rdir.x * 40.0, 55.0, rp.y + rn.y * 70.0 - rdir.y * 40.0), Vector3(rq.x, 0.0, rq.y))
		await _shot("river_top", Vector3(rp.x, 300.0, rp.y), Vector3(rp.x, 0.0, rp.y), 120.0)
		var br: Dictionary = MapPlan.bridges()[0]
		await _shot("bridge_cut", Vector3(float(br["x"]) - 38.0, 5.0, float(br["z"]) + 26.0), Vector3(float(br["x"]), 0.0, float(br["z"])))
	if tour_set in ["first", "lake", "all"]:
		await _shot("lake_shore", Vector3(lc.x - 40.0, 1.7, lc.y + float(lake["rz"]) + 14.0), Vector3(lc.x + 30.0, 0.0, lc.y - 40.0))
		await _shot("lake_air", Vector3(lc.x - 140.0, 110.0, lc.y + 330.0), Vector3(lc.x, 0.0, lc.y))
		await _shot("lake_top", Vector3(lc.x, 500.0, lc.y), Vector3(lc.x, 0.0, lc.y), 300.0)
	if tour_set in ["first", "numbers", "all"]:
		await _numbers(rp, rn)
	if tour_set in ["districts", "all", "first", "numbers"]:
		await _districts()


## The whole region, district by district: one picture from the air (from the south-west, the district filling
## the frame), one from a player's eyes in its middle, and what package B costs to draw there (camera range as on
## Medium, everything of B drawn: ground, water, forest, hedges).
func _districts() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var only: String = ""
	var args := OS.get_cmdline_user_args()
	var at := args.find("--district")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	for ds: Dictionary in MapPlan.districts():
		var id := String(ds["id"])
		if only != "" and id != only:
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q: Array in ds.get("poly", []):
			lo = Vector2(minf(lo.x, float(q[0])), minf(lo.y, float(q[1])))
			hi = Vector2(maxf(hi.x, float(q[0])), maxf(hi.y, float(q[1])))
		var c := (lo + hi) * 0.5
		var sz := maxf(hi.x - lo.x, hi.y - lo.y)
		cam.far = 3000.0
		await _shot("d_%s_air" % id, Vector3(c.x - sz * 0.55, 60.0 + sz * 0.32, c.y + sz * 0.75), Vector3(c.x, 0.0, c.y))
		# from a player's eyes in the middle, looking along the district's long side
		var look := Vector3(c.x + (hi.x - lo.x) * 0.5, 0.0, c.y - (hi.y - lo.y) * 0.2)
		cam.far = 750.0
		await _shot("d_%s_eye" % id, Vector3(c.x, 1.7, c.y), look)
		var cpu := 0.0
		var gpu := 0.0
		for i in 12:
			await get_tree().process_frame
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var st := Ground.streamer()
		print("[mapb] district %s (%s, %d x %d m), standing in its middle: %d draw calls, %d triangles in the picture (shadows included), render %.2f ms cpu + %.2f ms gpu; ground round the player %d exact + %d mid tiles" % [
			id, String(ds.get("name", id)), int(hi.x - lo.x), int(hi.y - lo.y),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), cpu / 12.0, gpu / 12.0,
			st.near_nodes.size(), st.mid_nodes.size()])
	cam.far = 7000.0


## Test picture only: the plan's lines laid 15 cm over the ground inside `area`.
func _plan_overlay(area: Rect2) -> Node3D:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	var count := 0
	for e: Dictionary in MapPlan.edges():
		var c := MapPlan.road_class(String(e["cls"]))
		var hw := float(c.get("w", 8.0)) * 0.5
		var cor := hw + float(c.get("walk", 0.0)) + float(c.get("buffer", 0.0))
		var pts: Array = e["pts"]
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			if not area.has_point(a) and not area.has_point(b):
				continue
			var n := (b - a).normalized()
			n = Vector2(-n.y, n.x)
			for row: Array in [[hw, Color(0.15, 0.15, 0.2)], [-hw, Color(0.15, 0.15, 0.2)], [cor, Color(1.0, 0.5, 0.1)], [-cor, Color(1.0, 0.5, 0.1)]]:
				var o: Vector2 = n * float(row[0])
				for q: Vector2 in [a + o, b + o]:
					im.surface_set_color(row[1])
					im.surface_add_vertex(Vector3(q.x, MapPlan.height(q.x, q.y) + 0.15, q.y))
				count += 1
	for l: Dictionary in MapPlan.lots():
		if not area.has_point(Vector2(float(l["x"]), float(l["z"]))):
			continue
		var bx: Dictionary = l["bld"]
		var f := Vector2(float(l["face"][0]), float(l["face"][1]))
		var s := Vector2(f.y, -f.x)
		var c2 := Vector2(float(bx["x"]), float(bx["z"]))
		var corners: Array = []
		for sg: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			corners.append(c2 + s * float(bx["w"]) * 0.5 * float(sg[0]) + f * float(bx["d"]) * 0.5 * float(sg[1]))
		for i in 4:
			for q: Vector2 in [corners[i], corners[(i + 1) % 4]]:
				im.surface_set_color(Color(0.1, 0.3, 1.0) if bool(l.get("level", true)) else Color(0.2, 0.7, 0.3))
				im.surface_add_vertex(Vector3(q.x, MapPlan.height(q.x, q.y) + 0.15, q.y))
			count += 1
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	print("[mapb] plan overlay: %d lines" % count)
	return mi


# ============================================================================================ numbers
func _numbers(rp: Vector2, rn: Vector2) -> void:
	var st := Ground.streamer()
	var o := MapPlan.origin()
	# the four tiles that meet in the proof corner (at 600, -400 since plan v5), exact
	var seam := Vector2(roundf((o.x - 82.0) / Ground.TILE) * Ground.TILE, roundf((o.y - 150.0) / Ground.TILE) * Ground.TILE)
	Ground.settle(Vector3(seam.x, 0.0, seam.y), 20.0, 20.0)
	var tk := Vector2i(roundi(seam.x / Ground.TILE), roundi(seam.y / Ground.TILE))
	await get_tree().physics_frame
	await get_tree().physics_frame
	# 1. the four tiles of the proof corner: every triangle of the mesh against the plan's height
	var ev: Ground.Eval = Ground.Eval.new(Ground.shared())
	var worst := {"corridor": 0.0, "box": 0.0, "level": 0.0, "rest": 0.0, "vertex": 0.0}
	var count := {"corridor": 0, "box": 0, "level": 0, "rest": 0, "vertex": 0}
	var corner_tris := 0
	var bad: Array = []
	var kerb_n := 0
	var kerb_lift := 0.0
	for key: Vector2i in [tk + Vector2i(-1, -1), tk + Vector2i(0, -1), tk + Vector2i(-1, 0), tk]:
		if not st.near_nodes.has(key):
			continue
		var mi := (st.near_nodes[key] as Array)[0] as MeshInstance3D
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		corner_tris += int(idx.size() / 3.0)
		for t in range(0, idx.size(), 3):
			var a := v[idx[t]]
			var b := v[idx[t + 1]]
			var c := v[idx[t + 2]]
			if absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) < 0.001:
				continue   # the skirt
			@warning_ignore("integer_division")
			var tn := t / 3
			if tn % 4 == 0:
				var hp := MapPlan.height(a.x, a.z)
				ev.h(a.x, a.z)
				if ev.cor_d > 0.0 and ev.cor_d < Ground.KERB and ev.box_d > Ground.KERB and ev.wd > Ground.WBAND + Ground.KERB and absf(hp - ev.road_y) > 0.001:
					# held at the road's height beside the corridor (plan_ground _pt): compare with that
					kerb_n += 1
					kerb_lift = maxf(kerb_lift, absf(hp - ev.road_y))
					hp = ev.road_y
				worst["vertex"] = maxf(worst["vertex"], absf(hp - a.y))
				count["vertex"] += 1
			for p: Vector3 in [(a + b + c) / 3.0, (a + b) * 0.5 if tn % 2 == 0 else (b + c) * 0.5]:
				var hv := ev.h(p.x, p.z)
				var cls := "rest"
				if ev.cor_d <= 0.0 and ev.wd > 3.0:
					cls = "corridor"
				elif ev.box_d <= 0.0:
					cls = "box"
				worst[cls] = maxf(worst[cls], absf(hv - p.y))
				count[cls] += 1
				if cls == "corridor" and absf(hv - p.y) > 0.03:
					bad.append([absf(hv - p.y), p])
	print("[mapb] height match, the 4 tiles of the proof corner (%d triangles): vertices vs MapPlan.height worst %.6f m (%d checked); between vertices: inside road corridors worst %.5f m (%d samples), inside building boxes worst %.5f m (%d), everywhere else worst %.3f m (%d)" % [
		corner_tris, worst["vertex"], count["vertex"], worst["corridor"], count["corridor"], worst["box"], count["box"], worst["rest"], count["rest"]])
	print("[mapb]   of the vertices checked, %d lie in the 1.4 m strip beside a corridor where the plan's pad blend rises or falls faster than 1 m triangles can follow: they keep the road's height (largest difference to the plan there %.3f m); every other vertex is the plan's height" % [kerb_n, kerb_lift])
	_steps(ev, bad)
	# 2. solid ground: rays straight down across tile seams and down a river bank
	var space := get_world_3d().direct_space_state
	var misses := 0
	var rays := 0
	var worst_ray := 0.0
	var lines: Array = [[seam + Vector2(-14.0, 50.0), seam + Vector2(14.0, 50.0)], [seam + Vector2(-60.0, -12.0), seam + Vector2(-60.0, 12.0)], [seam + Vector2(0.0, 20.0), seam + Vector2(0.0, 80.0)],
		[seam + Vector2(-10.0, -10.0), seam + Vector2(10.0, 10.0)]]
	for ln: Array in lines:
		var a: Vector2 = ln[0]
		var b: Vector2 = ln[1]
		var steps := int(a.distance_to(b) / 0.25)
		for i in steps + 1:
			var p := a.lerp(b, float(i) / steps)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200.0, p.y), Vector3(p.x, -50.0, p.y), 1)
			var hit := space.intersect_ray(q)
			rays += 1
			if hit.is_empty():
				misses += 1
			else:
				worst_ray = maxf(worst_ray, absf((hit["position"] as Vector3).y - MapPlan.height(p.x, p.y)))
	print("[mapb] solid ground across tile seams (x = %d and z = %d, along and across): %d rays, %d without ground, worst difference to MapPlan.height %.4f m" % [int(seam.x), int(seam.y), rays, misses, worst_ray])
	Ground.settle(Vector3(rp.x, 0.0, rp.y), 60.0, 60.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var bank_miss := 0
	var bank_rays := 0
	var bank_worst := 0.0
	var steps2 := int(60.0 / 0.25)
	for i in steps2 + 1:
		var p := rp + rn * lerpf(30.0, -30.0, float(i) / steps2)
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200.0, p.y), Vector3(p.x, -50.0, p.y), 1)
		var hit := space.intersect_ray(q)
		bank_rays += 1
		if hit.is_empty():
			bank_miss += 1
		else:
			# what you stand on: the ground, or the ice where it lies over the ground (the ice sheet reaches under the bank)
			var want := MapPlan.height(p.x, p.y)
			if MapPlan.water_dist(p.x, p.y) < Water.TUCK:
				want = maxf(want, MapPlan.water_level(p.x, p.y) + Water.RIVER_LIFT)
			bank_worst = maxf(bank_worst, absf((hit["position"] as Vector3).y - want))
	print("[mapb] walk down the river bank and across the ice (60 m, a ray every 25 cm): %d rays, %d without ground, worst difference to the plan (ground, or ice where it covers the ground) %.4f m" % [
		bank_rays, bank_miss, bank_worst])
	# 3. what the ground costs
	var all_near := 0
	var cut_cells := 0
	for key: Vector2i in st.near_nodes:
		all_near += int((st.near_nodes[key] as Array)[2])
		cut_cells += int((st.near_nodes[key] as Array)[3])
	var ms: Array = st.tile_ms.duplicate()
	ms.sort()
	print("[mapb] tiles: %d far (always there, %d triangles together, built in %d ms on all threads); right now %d exact with collision (%d triangles, %d cells cut fine) and %d mid (%d triangles); one exact tile takes %.0f ms (middle), %.0f ms (slowest) on one thread" % [
		st.far_nodes.size(), st.far_tris, st.far_ms, st.near_nodes.size(), all_near, cut_cells, st.mid_nodes.size(), st.mid_tris(), float(ms[ms.size() / 2]) if not ms.is_empty() else 0.0, float(ms[-1]) if not ms.is_empty() else 0.0])
	# one district: Maple Hill, standing in its middle
	var dist: Dictionary = MapPlan.district("maple")
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q: Array in dist.get("poly", []):
		lo = Vector2(minf(lo.x, float(q[0])), minf(lo.y, float(q[1])))
		hi = Vector2(maxf(hi.x, float(q[0])), maxf(hi.y, float(q[1])))
	var mid := (lo + hi) * 0.5
	# everything away, then only what a player in the middle of the district has round him
	for key: Vector2i in st.near_nodes.keys():
		st._drop(key, 0)
	for key: Vector2i in st.mid_nodes.keys():
		st._drop(key, 1)
	Ground.settle(Vector3(mid.x, 0.0, mid.y), Ground.NEAR_R, Ground.EXACT_VIEW)
	var d_tris := st.near_tris() + st.mid_tris()
	var d_tiles := st.near_nodes.size() + st.mid_nodes.size()
	var d_exact := st.near_nodes.size()
	var world := Ground.streamer().get_parent().get_parent()
	var hidden: Array = []
	for c: Node in world.get_children():
		if c is Node3D and String(c.name) != "PlanGround" and (c as Node3D).visible and not (c is Camera3D) and not (c is Light3D) and c != self:
			(c as Node3D).visible = false
			hidden.append(c)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.far = 750.0   # the player's camera on Medium (player.gd)
	env.fog_enabled = true
	cam.global_position = Vector3(mid.x, _g(mid.x, mid.y) + 1.7, mid.y)
	cam.look_at(Vector3(mid.x + 100.0, _g(mid.x, mid.y), mid.y - 60.0), Vector3.UP)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 30:
		await get_tree().process_frame
	var cpu := 0.0
	var gpu := 0.0
	for i in 30:
		await get_tree().process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("[mapb] one district of ground (Maple Hill, %d x %d m), standing in its middle: %d tiles round the player (%d exact with collision, the rest mid), %d triangles in them; with only the ground drawn: %d draw calls, %d triangles in the picture (shadows included), render %.2f ms cpu + %.2f ms gpu per picture, %d pictures a second" % [
		int(hi.x - lo.x), int(hi.y - lo.y), d_tiles, d_exact, d_tris, draws, prims, cpu / 30.0, gpu / 30.0, int(Engine.get_frames_per_second())])
	await _shot_plain("district_eye")
	for c: Node3D in hidden:
		c.visible = true
	# the same place with everything of package B drawn: ground, water, forest, hedges
	for i in 30:
		await get_tree().process_frame
	cpu = 0.0
	gpu = 0.0
	for i in 30:
		await get_tree().process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	print("[mapb] the same view with ground, water, forest and hedges: %d draw calls, %d triangles in the picture (shadows included), render %.2f ms cpu + %.2f ms gpu per picture, %d pictures a second" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), cpu / 30.0, gpu / 30.0, int(Engine.get_frames_per_second())])
	await _shot_plain("district_eye_all")


## Where the mesh and the plan differ inside a road corridor: is it the mesh, or does MapPlan.height itself
## jump there (a step in the function: no mesh of triangles can follow it)? Prints the worst places with the
## plan's own jump within 10 cm, and scans the proof corner's corridors for steps of the plan (1 m grid).
func _steps(ev: Ground.Eval, bad: Array) -> void:
	bad.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var shown := 0
	var near_node := 0
	var with_jump := 0
	for row: Array in bad:
		var p: Vector3 = row[1]
		var jump := 0.0
		for k in 8:
			var a := k * TAU / 8.0
			jump = maxf(jump, absf(MapPlan.height(p.x + cos(a) * 0.1, p.z + sin(a) * 0.1) - MapPlan.height(p.x, p.z)))
		var nd := 1e9
		for n: Dictionary in MapPlan.nodes():
			nd = minf(nd, Vector2(float(n["x"]), float(n["z"])).distance_to(Vector2(p.x, p.z)))
		if jump > 0.02:
			with_jump += 1
		if nd < 30.0:
			near_node += 1
		if shown < 8:
			ev.h(p.x, p.z)
			print("[mapb]   corridor miss %.3f m at (%.1f, %.1f): the plan itself jumps %.3f m within 10 cm there; nearest junction %.0f m; road piece %d, %.1f m from its centre line" % [
				float(row[0]), p.x, p.z, jump, nd, ev.q_i, ev.q_d])
			shown += 1
	print("[mapb] corridor misses over 3 cm: %d samples; %d of them where MapPlan.height itself jumps more than 2 cm within 10 cm; %d within 30 m of a junction" % [bad.size(), with_jump, near_node])
	var steps := 0
	var worst := 0.0
	var at := Vector2.ZERO
	var pts := 0
	var pc := MapPlan.proof_corner()
	for zi in range(int(pc.position.y), int(pc.end.y)):
		for xi in range(int(pc.position.x), int(pc.end.x)):
			var x := float(xi) + 0.5
			var z := float(zi) + 0.5
			var h0 := ev.h(x, z)
			if ev.cor_d > 0.0 or ev.wd < 3.0:
				continue
			pts += 1
			var d := maxf(absf(ev.h(x + 0.05, z) - h0), absf(ev.h(x, z + 0.05) - h0))
			if d > 0.02:
				steps += 1
				if d > worst:
					worst = d
					at = Vector2(x, z)
	print("[mapb] steps of MapPlan.height inside the proof corner's road corridors (1 m grid, %d points): %d places where it jumps more than 2 cm in 5 cm, worst %.3f m at (%.1f, %.1f)" % [pts, steps, worst, at.x, at.y])


func _shot_plain(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/full/mapb_%s.png" % nm)
	print("[mapb] picture res://shots/full/mapb_%s.png" % nm)
