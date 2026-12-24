class_name Toon
extends RefCounted
## Shared-look material factory. Everything visible goes through here so the whole game shares one shader.

const SHADER_PATH := "res://shaders/toon/toon.gdshader"
static var _shader: Shader = null
static var _shader_checked := false
static var _cache: Dictionary = {}


static func shader() -> Shader:
	if not _shader_checked:
		_shader_checked = true
		if ResourceLoader.exists(SHADER_PATH):
			_shader = load(SHADER_PATH)
	return _shader


## Solid color material (cached). snow: 1 = receives snow on top faces, 0 = never (characters, cars).
static func mat(color: Color, snow: float = 1.0, emission: float = 0.0) -> Material:
	var key := "%s|%.2f|%.2f" % [color.to_html(), snow, emission]
	if _cache.has(key):
		return _cache[key]
	var m: Material
	var sh := shader()
	if sh:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("albedo", color)
		sm.set_shader_parameter("snow_receive", snow)
		if emission > 0.0:
			sm.set_shader_parameter("emission_color", color)
			sm.set_shader_parameter("emission_strength", emission)
		m = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = color
		std.roughness = 0.9
		if emission > 0.0:
			std.emission_enabled = true
			std.emission = color
			std.emission_energy_multiplier = emission
		m = std
	_cache[key] = m
	return m


## Character material: soft plush shading (wide wrap, soft bands, warm rim) + a gentle squiggle.
static func char_mat(color: Color) -> Material:
	var key := "char|%s" % color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := mat(color, 0.0)
	if m is ShaderMaterial:
		m = (m as ShaderMaterial).duplicate()
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("wiggle", 0.0)  # (squiggle removed: playtester wants smooth, flowing characters)
		sm.set_shader_parameter("wrap_amount", 0.78)
		sm.set_shader_parameter("band_softness", 0.42)
		sm.set_shader_parameter("band_mix", 0.45)
		sm.set_shader_parameter("rim_strength", 0.45)
		sm.set_shader_parameter("shadow_lift", 0.13)
	_cache[key] = m
	return m


## Textured material (e.g. Kenney colormap), cached per texture.
static func tex_mat(tex: Texture2D, tint: Color = Color.WHITE, snow: float = 1.0) -> Material:
	var key := "tex|%s|%s|%.2f" % [tex.resource_path if tex.resource_path != "" else str(tex.get_instance_id()), tint.to_html(), snow]
	if _cache.has(key):
		return _cache[key]
	var m: Material
	var sh := shader()
	if sh:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("albedo", tint)
		sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("snow_receive", snow)
		sm.set_shader_parameter("window_glow", 1.0 if (snow > 0.5 and tex.resource_path.contains("city-kit")) else 0.0)
		m = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_texture = tex
		std.albedo_color = tint
		std.roughness = 0.9
		m = std
	_cache[key] = m
	return m


## Convert every surface of every MeshInstance3D under `root` to the toon look, keeping base colors/textures.
## `overrides` maps lowercase material names to colors (e.g. {"shirt": Color.RED}).
static func apply(root: Node, snow: float = 1.0, overrides: Dictionary = {}, tint: Color = Color.WHITE) -> void:
	for n in _all_meshes(root):
		var mi: MeshInstance3D = n
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var mname := src.resource_name.to_lower() if src else ""
			var newm: Material = null
			if overrides.has(mname):
				newm = mat(overrides[mname], snow)
			elif src is BaseMaterial3D:
				var b: BaseMaterial3D = src
				if b.albedo_texture:
					newm = tex_mat(b.albedo_texture, b.albedo_color * tint, snow)
				else:
					var em := 0.0
					if b.emission_enabled:
						em = 1.5
					newm = mat(b.albedo_color * tint, snow, em)
			elif src == null:
				newm = mat(Color(0.8, 0.8, 0.8), snow)
			if newm:
				mi.set_surface_override_material(s, newm)


static func _all_meshes(root: Node) -> Array:
	var out: Array = []
	if root is MeshInstance3D:
		out.append(root)
	for c in root.get_children():
		out.append_array(_all_meshes(c))
	return out


## Load a model scene (glb) and return an instance, or null if missing.
static func model(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var ps: Variant = load(path)
	if ps is PackedScene:
		return (ps as PackedScene).instantiate() as Node3D
	return null


## First mesh found in a model file (for single-part GLBs).
static func first_mesh(path: String) -> Mesh:
	var inst := model(path)
	if inst == null:
		return null
	var meshes := _all_meshes(inst)
	var m: Mesh = null
	if meshes.size() > 0:
		m = (meshes[0] as MeshInstance3D).mesh
	inst.free()
	return m


const GLASS_SHADER_PATH := "res://shaders/toon/car_glass.gdshader"


## Car window glass for every vehicle (one shared material): dark blue-grey tint, sky sheen, a soft
## reflection line, nearly clear from the seat. Call fit_glass() on each window mesh so it knows its cabin.
static func glass_mat() -> Material:
	if _cache.has("glass"):
		return _cache["glass"]
	var m: Material
	if ResourceLoader.exists(GLASS_SHADER_PATH):
		var sm := ShaderMaterial.new()
		sm.shader = load(GLASS_SHADER_PATH)
		sm.resource_name = "glass"
		m = sm
	else:
		var std := StandardMaterial3D.new()
		std.resource_name = "glass"
		std.albedo_color = Color(0.16, 0.21, 0.28, 0.62)
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		std.cull_mode = BaseMaterial3D.CULL_DISABLED
		std.roughness = 0.16
		m = std
	_cache["glass"] = m
	return m


## Tell the glass of one vehicle where its cabin is (`box` in the mesh's own space, e.g. the AABB of the
## window triangles): a camera inside it looks OUT of the car and gets clear glass. `grow` = extra room
## around the windows in mesh units (more for open vehicles such as a snowmobile windscreen).
static func fit_glass(mi: GeometryInstance3D, box: AABB, grow: float = 0.12) -> void:
	if mi == null or box.size == Vector3.ZERO:
		return
	var b := box.grow(grow)
	mi.set_instance_shader_parameter("cab_min", b.position)
	mi.set_instance_shader_parameter("cab_max", b.end)


const ICE_SHADER_PATH := "res://shaders/water/toon_ice.gdshader"
const WATER_SHADER_PATH := "res://shaders/water/toon_water.gdshader"


## Ice for ponds, lakes, rinks and frozen rivers: cracks, cloudy patches, soft sky reflection.
## The pattern comes from the world position, so every ice surface can share this one material.
## shore = (centre x, centre z, radius, rim width) dusts the edge of a ROUND pond with snow; leave empty otherwise.
static func ice_mat(shore: Vector4 = Vector4.ZERO) -> Material:
	var key := "ice|%s" % shore
	if _cache.has(key):
		return _cache[key]
	var m: Material
	if ResourceLoader.exists(ICE_SHADER_PATH):
		var sm := ShaderMaterial.new()
		sm.shader = load(ICE_SHADER_PATH)
		sm.set_shader_parameter("specular_strength", 0.4)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("round_shore", shore)
		m = sm
	else:
		m = mat(Color("#a9d6f0"), 0.15)
	_cache[key] = m
	return m


## Running water. river_width 0 = any flat mesh, the water runs along flow_dir (world x,z).
## river_width > 0 = a river ribbon mesh (UV.x 0..1 bank to bank, UV.y = metres along, runs toward +UV.y)
## with a frozen shelf and foam along both banks (ice_edge = frozen share of the width per bank).
static func water_mat(river_width: float = 0.0, flow_dir: Vector2 = Vector2(1, 0), flow_speed: float = 1.4, ice_edge: float = 0.16) -> Material:
	var key := "water|%.1f|%s|%.2f|%.2f" % [river_width, flow_dir, flow_speed, ice_edge]
	if _cache.has(key):
		return _cache[key]
	var m: Material
	if ResourceLoader.exists(WATER_SHADER_PATH):
		var sm := ShaderMaterial.new()
		sm.shader = load(WATER_SHADER_PATH)
		sm.set_shader_parameter("specular_strength", 0.3)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("uv_river", river_width > 0.0)
		sm.set_shader_parameter("width_m", maxf(river_width, 0.1))
		sm.set_shader_parameter("flow_dir", flow_dir)
		sm.set_shader_parameter("flow_speed", flow_speed)
		sm.set_shader_parameter("ice_edge", ice_edge)
		m = sm
	else:
		m = mat(Color("#2f6f95"), 0.0)
	_cache[key] = m
	return m
