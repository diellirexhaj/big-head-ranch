class_name DrawLod
extends RefCounted
## Draw distance by size for the still parts of the world (runs once, one frame after the world is built).
## A thing that would be smaller than a few pixels on screen is not drawn and casts no shadow: the renderer
## then skips it in the picture AND in the sun-shadow map. Big things (houses, trees, hills) stay drawn as far
## as before. Things that already have a draw distance keep theirs; glowing things (bulbs, lamps, signs that
## light up at night) and anything with a special shader are left alone, because they must read from afar.
## Only the look on this PC changes (nothing is sent over the network).

## How tall (in picture pixels, 900 px picture, 75 degree view) a thing may still be when it stops being drawn.
const PIXELS := 4.0
## Never closer than this, never farther (beyond MAX_DIST a thing simply stays drawn).
const MIN_DIST := 45.0
const MAX_DIST := 560.0
## Top-level parts of the world with moving or player-made things: never touched.
const SKIP_TOP := ["Players", "Vehicles", "Animals", "Traffic", "Townsfolk", "Plots", "Builds", "Heist", "Sprint"]
const TOON_SHADERS := ["res://shaders/toon/toon.gdshader", "res://shaders/toon/toon_foliage.gdshader", "res://shaders/toon/toon_cloth.gdshader"]

static var last_stats: Dictionary = {}
## Every thing that got a draw distance here (test tools switch them off and on for A/B timing).
static var touched: Array[GeometryInstance3D] = []


## Metres of distance per metre of size at which a thing shrinks to PIXELS (scaled by the graphics preset).
static func dist_per_metre() -> float:
	return 900.0 / deg_to_rad(75.0) / PIXELS * Settings.view_scale()


## Called by MapBuilder.build(): waits one frame so everything World._ready builds is there too. First the small
## still props of the towns are joined into a few meshes per map cell (StaticMerge), then the rest gets its limit.
static func apply_next_frame(world: Node3D) -> void:
	var tree := world.get_tree()
	if tree == null:
		return
	var wr: WeakRef = weakref(world)
	var run := func() -> void:
		var w := wr.get_ref() as Node3D
		if w != null and w.is_inside_tree():
			StaticMerge.apply(w)
			apply(w)
	tree.process_frame.connect(run, CONNECT_ONE_SHOT)


static func apply(world: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	var st := {"set": 0, "had": 0, "big": 0, "glow": 0, "skip": 0}
	var k := dist_per_metre()
	touched.clear()
	for top: Node in world.get_children():
		if String(top.name) in SKIP_TOP:
			continue
		_walk(top, k, st)
	last_stats = st
	print("[draw] draw distance by size: %d things got one, %d had one, %d big enough to stay, %d glow, %d left alone (%.0f ms)" % [
		st.set, st.had, st.big, st.glow, st.skip, (Time.get_ticks_usec() - t0) / 1000.0])


static func _walk(n: Node, k: float, st: Dictionary) -> void:
	if n is CharacterBody3D or n is RigidBody3D or n is Skeleton3D or n is Camera3D or n.is_in_group("no_draw_lod"):
		return
	if n is GeometryInstance3D:
		_one(n as GeometryInstance3D, k, st)
	for c: Node in n.get_children():
		_walk(c, k, st)


static func _one(g: GeometryInstance3D, k: float, st: Dictionary) -> void:
	if g.visibility_range_end > 0.0:
		st.had += 1
		return
	if g.visibility_range_begin > 0.0 or not g.visibility_parent.is_empty():
		st.skip += 1
		return
	var ok := false
	if g is Label3D:
		var l := g as Label3D
		ok = not l.fixed_size and not l.no_depth_test
	elif g is MeshInstance3D or g is MultiMeshInstance3D:
		var r := _materials_ok(g)
		if r == 2:
			st.glow += 1
			return
		ok = r == 1
	if not ok:
		st.skip += 1
		return
	var la := g.get_aabb()
	if la.size == Vector3.ZERO or not g.is_inside_tree():
		st.skip += 1
		return
	var ga := g.global_transform * la
	# the longest side decides: nothing that is still longer than PIXELS on screen ever disappears
	# (a thin rail or pole stays drawn as long as its length still shows)
	var size := maxf(ga.size.x, maxf(ga.size.y, ga.size.z))
	var d := maxf(size * k, MIN_DIST)
	if d >= MAX_DIST:
		st.big += 1
		return
	g.visibility_range_end = d
	g.visibility_range_end_margin = d * 0.08
	touched.append(g)
	st.set += 1


## 1 = every surface uses a plain (non-glowing) toon or standard material, 2 = something glows, 0 = other.
static func _materials_ok(g: GeometryInstance3D) -> int:
	var mats: Array[Material] = []
	if g.material_override != null:
		mats.append(g.material_override)
	else:
		var m: Mesh = null
		if g is MeshInstance3D:
			m = (g as MeshInstance3D).mesh
		elif (g as MultiMeshInstance3D).multimesh != null:
			m = (g as MultiMeshInstance3D).multimesh.mesh
		if m == null:
			return 0
		for s in m.get_surface_count():
			var mt: Material = null
			if g is MeshInstance3D:
				mt = (g as MeshInstance3D).get_surface_override_material(s)
			if mt == null:
				mt = m.surface_get_material(s)
			if mt == null:
				return 0
			mats.append(mt)
	if g.material_overlay != null:
		return 0
	for mt in mats:
		if mt.next_pass != null:
			return 0
		if mt is ShaderMaterial:
			var sm := mt as ShaderMaterial
			if sm.shader == null or not (sm.shader.resource_path in TOON_SHADERS):
				return 0
			var es: Variant = sm.get_shader_parameter("emission_strength")
			var wg: Variant = sm.get_shader_parameter("window_glow")
			if (es != null and float(es) > 0.0) or (wg != null and float(wg) > 0.0):
				return 2
		elif mt is BaseMaterial3D:
			var b := mt as BaseMaterial3D
			if b.emission_enabled:
				return 2
			if b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				return 0
		else:
			return 0
	return 1
