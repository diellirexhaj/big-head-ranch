class_name StaticMerge
extends RefCounted
## Joins the many plain boxes, posts and panels of the buildings that are built from boxes in code (the cinema,
## the arcade, the gear shop ...) into a few meshes, built once when the world stands (one frame after
## MapBuilder.build). Parts are only joined with their brothers and sisters under the same parent, and the
## joined mesh stays under that parent, so anything a script shows, hides or moves as a whole still works.
## Each part keeps its exact look: its colour goes into the vertex colour (as typed, sRGB) and its snow amount
## into the vertex alpha, and the shared toon shader turns both back into the same look (vertex_color_srgb).
## Only buildings whose scripts were checked by hand are joined (TOPS: the scripts never touch these parts after
## building them); anything under another script, in a group, under a moving body or with a special look
## (glowing, textured screens ...) is left as it is. Only this PC's drawing changes (nothing goes over the network).

## Top parts of the world (World children) whose plain parts are joined.
## CinemaHall: its script only changes its lights, its marquee text and its screen node (all left apart).
## CombatShop: only its gear tags and its keeper (left apart). ArcadeHall: only its cabinets, boards, decor and
## snow switch (cabinets and decor run their own scripts and are left apart).
const TOPS := ["CinemaHall", "CombatShop", "ArcadeHall", "GunRange"]   # --- guns seat ---: GunRange only moves its target pivots, bottles and labels (left apart / joined under them)
## Parts bigger than this many triangles stay as they are.
const MAX_TRIS := 800
## The toon settings a part may have to be joined; anything else set (glow, special shading) keeps it apart.
const KEY_PARAMS := ["albedo", "albedo_tex", "snow_receive", "window_glow"]
## Draw-distance steps (metres) a joined mesh can have; a part goes to the first step not shorter than its own
## limit (parts drawn farther than the last step, or always, go together without a limit).
const RANGE_STEPS := [60.0, 160.0, 400.0]

static var last_stats: Dictionary = {}
static var why_not: Dictionary = {}   # reason -> count of parts left as they are (printed with the stats)
## Test tools only (env BHR_MERGE_KEEP=1): the joined parts are hidden instead of removed, so a timing test can
## switch between the old parts and the joined meshes.
static var kept_props: Array[MeshInstance3D] = []
static var joined_nodes: Array[MeshInstance3D] = []
static var _arrays_cache: Dictionary = {}
static var _mats: Dictionary = {}
static var _uniforms: Array = []
static var _look_cache: Dictionary = {}


static func apply(world: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	_arrays_cache.clear()
	why_not.clear()
	kept_props.clear()
	joined_nodes.clear()
	var groups: Dictionary = {}   # key -> {"parent", "items": [[mi, surface, xf, color]], "look", "shadow", "range"}
	var props: Array[MeshInstance3D] = []
	for top: Node in world.get_children():
		if String(top.name) in TOPS and top is Node3D:
			for c: Node in top.get_children():
				_collect(c, groups, props)
	var t1 := Time.get_ticks_usec()
	for key: String in groups:
		_build(groups[key])
	var t2 := Time.get_ticks_usec()
	var keep := OS.get_environment("BHR_MERGE_KEEP") == "1"
	for mi in props:
		if keep:
			mi.visible = false
			kept_props.append(mi)
		else:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
	_arrays_cache.clear()
	_look_cache.clear()
	last_stats = {"joined": props.size(), "meshes": groups.size()}
	print("[draw] joined %d building parts into %d meshes (%.0f ms: look %.0f, build %.0f, remove %.0f); left as they are: %s" % [props.size(), groups.size(), (Time.get_ticks_usec() - t0) / 1000.0, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (Time.get_ticks_usec() - t2) / 1000.0, why_not])


static func _collect(n: Node, groups: Dictionary, props: Array[MeshInstance3D]) -> void:
	if n.get_script() != null or n is CollisionObject3D and not (n is StaticBody3D) or n is Skeleton3D or n is AnimationMixer:
		_no("branch with a script or body")
		return
	for gname: StringName in n.get_groups():
		if not String(gname).begins_with("_"):
			_no("in a group")
			return
	for c: Node in n.get_children():
		if c is AnimationMixer:
			_no("animated branch")
			return
	for c: Node in n.get_children():
		_collect(c, groups, props)
	if n is MeshInstance3D and _consider(n as MeshInstance3D, groups):
		props.append(n as MeshInstance3D)


## Adds every surface of a plain still part to its group; false (and nothing added) when the part must stay.
static func _consider(mi: MeshInstance3D, groups: Dictionary) -> bool:
	var m := mi.mesh
	if m == null or not mi.visible or mi.skin != null or (m is ArrayMesh and (m as ArrayMesh).get_blend_shape_count() > 0):
		return _no("hidden or animated mesh")
	if mi.layers != 1 or mi.visibility_range_begin > 0.0 or not mi.visibility_parent.is_empty() or mi.material_overlay != null:
		return _no("special draw settings")
	if mi.transparency > 0.0 or mi.extra_cull_margin > 0.0 or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return _no("special draw settings")
	var looks: Array = []
	var tris := 0
	for s in m.get_surface_count():
		if m is ArrayMesh and (m as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return _no("not triangles")
		var mat: Material = mi.material_override
		if mat == null:
			mat = mi.get_surface_override_material(s)
		if mat == null:
			mat = m.surface_get_material(s)
		var look := _look_of(mat)
		if look.is_empty():
			return _no("special look")
		var arr := _arrays(m, s)
		if arr.is_empty() or arr[Mesh.ARRAY_NORMAL] == null:
			return _no("no normals")
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		tris += ((idx as PackedInt32Array).size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		looks.append(look)
	if tris > MAX_TRIS or looks.is_empty():
		return _no("big")
	var parent := mi.get_parent() as Node3D
	if parent == null:
		return _no("no 3D parent")
	var xf := mi.transform   # in the parent's own space: the joined mesh lives under the same parent
	var ga := mi.global_transform * m.get_aabb()
	# how far this part is drawn now (its own limit, or the size rule DrawLod would give it)
	var r := mi.visibility_range_end
	if r <= 0.0:
		r = maxf(maxf(ga.size.x, maxf(ga.size.y, ga.size.z)) * DrawLod.dist_per_metre(), DrawLod.MIN_DIST)
	var step := -1.0
	for sv: float in RANGE_STEPS:
		if r <= sv * Settings.view_scale():
			step = sv
			break
	var shadow := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in looks.size():
		var look: Dictionary = looks[s]
		var key := "%d|%s|%s|%s" % [parent.get_instance_id(), look.key, shadow, step]
		if not groups.has(key):
			groups[key] = {"parent": parent, "items": [], "look": look, "shadow": shadow, "range": step}
		(groups[key].items as Array).append([mi, s, xf, look.color])
	return true


static func _no(why: String) -> bool:
	why_not[why] = int(why_not.get(why, 0)) + 1
	return false


static func _look_of(mat: Material) -> Dictionary:
	if mat == null:
		return {}
	var mid := mat.get_instance_id()
	if _look_cache.has(mid):
		return _look_cache[mid]
	var look := _look_of_uncached(mat)
	_look_cache[mid] = look
	return look


## The parts of a plain toon look: {key, color (sRGB as typed, alpha = snow amount), tex, glow}, or {} when it
## is not plain (glowing, special shading, vertex colours of its own ...).
static func _look_of_uncached(mat: Material) -> Dictionary:
	if not (mat is ShaderMaterial):
		return {}
	var sm := mat as ShaderMaterial
	if sm.shader != Toon.shader() or sm.next_pass != null or sm.render_priority != 0:
		return {}
	if _uniforms.is_empty():
		for u: Dictionary in sm.shader.get_shader_uniform_list():
			_uniforms.append(String(u.name))
	for u: String in _uniforms:
		if u in KEY_PARAMS:
			continue
		var v: Variant = sm.get_shader_parameter(u)
		if v != null and not (v is bool and v == false) and not ((v is float or v is int) and float(v) == 0.0 and u in ["emission_strength", "paint_tol", "wiggle", "detail_mode"]):
			return {}
	var col: Variant = sm.get_shader_parameter("albedo")
	var tex: Variant = sm.get_shader_parameter("albedo_tex")
	var snow: Variant = sm.get_shader_parameter("snow_receive")
	var glow: Variant = sm.get_shader_parameter("window_glow")
	var c: Color = col if col is Color else Color.WHITE
	var s: float = float(snow) if snow != null else 1.0
	var g: float = float(glow) if glow != null else 0.0
	var tx: Texture2D = tex as Texture2D
	# the snow amount rides along in the vertex alpha, so parts with different snow share one mesh
	return {"key": "%s|%.2f" % [tx.resource_path if tx != null else "-", g], "color": Color(c.r, c.g, c.b, clampf(s, 0.0, 1.0)), "tex": tx, "glow": g}


static func _arrays(m: Mesh, s: int) -> Array:
	var key := "%d|%d" % [m.get_instance_id(), s]
	if _arrays_cache.has(key):
		return _arrays_cache[key]
	# boxes and cylinders make their arrays on the processor; asking the renderer would read them back from
	# the graphics card one by one (about a millisecond each)
	var arr := (m as PrimitiveMesh).get_mesh_arrays() if m is PrimitiveMesh else m.surface_get_arrays(s)
	_arrays_cache[key] = arr
	return arr


## The shared material for joined parts of one look (vertex colours in sRGB, snow in the vertex alpha).
static func _mat(look: Dictionary) -> Material:
	var k: String = look.key
	if _mats.has(k):
		return _mats[k]
	var sm := ShaderMaterial.new()
	sm.shader = Toon.shader()
	sm.set_shader_parameter("albedo", Color.WHITE)
	if look.tex != null:
		sm.set_shader_parameter("albedo_tex", look.tex)
	if float(look.glow) > 0.0:
		sm.set_shader_parameter("window_glow", look.glow)
	sm.set_shader_parameter("use_vertex_color", true)
	sm.set_shader_parameter("vertex_color_srgb", true)
	_mats[k] = sm
	return sm


static func _build(g: Dictionary) -> void:
	var parent: Node3D = g.parent
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ind := PackedInt32Array()
	for it: Array in g.items:
		var mi: MeshInstance3D = it[0]
		var xf: Transform3D = it[2]
		var c: Color = it[3]
		var arr := _arrays(mi.mesh, int(it[1]))
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var base := pos.size()
		# positions into the parent's space; normals with the inverse-transpose (the shader normalises them)
		pos.append_array(xf * v)
		nrm.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * n)
		if arr[Mesh.ARRAY_TEX_UV] != null and (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == v.size():
			uv.append_array(arr[Mesh.ARRAY_TEX_UV])
		else:
			var zu := PackedVector2Array()
			zu.resize(v.size())
			uv.append_array(zu)
		var cc := PackedColorArray()
		cc.resize(v.size())
		cc.fill(c)
		col.append_array(cc)
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ix.is_empty():
			ix.resize(v.size())
			for i in v.size():
				ix[i] = i
		var k := ind.size()
		ind.resize(k + ix.size())
		if xf.basis.determinant() < 0.0:   # a mirrored part: turn its triangles around
			for i in range(0, ix.size(), 3):
				ind[k + i] = base + ix[i]
				ind[k + i + 1] = base + ix[i + 2]
				ind[k + i + 2] = base + ix[i + 1]
		else:
			for i in ix.size():
				ind[k + i] = base + ix[i]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = ind
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, _mat(g.look))
	var out := MeshInstance3D.new()
	out.name = "Joined"
	out.mesh = am
	if not g.shadow:
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(out)
	var step: float = g.range
	if step > 0.0:
		# no part may vanish earlier than before: the limit counts from the joined mesh's middle, so add its size
		var a := out.global_transform * am.get_aabb()
		var d := step * Settings.view_scale() + maxf(a.size.x, a.size.z) * 0.5
		out.visibility_range_end = d
		out.visibility_range_end_margin = d * 0.08
	joined_nodes.append(out)
