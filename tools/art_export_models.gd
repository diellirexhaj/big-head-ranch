extends Node
## Exports models that the game builds in code (guns, toy gear) as .glb files for the icon pipeline (art seat).
##   bash /e/rg-wt/gslot.sh art "$G" --headless --path . res://tools/art_export_models.tscn < /dev/null
## Writes art_src/icon_models/<id>.glb (art_src is not imported by Godot). Toon shader colours become plain
## materials so Blender sees them. Then: tools/make_icons.sh g_pistol w_bat ... (rows in icons.json).

const OUT := "res://art_src/icon_models/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var n_ok := 0
	for id: String in GunDefs.LIST:
		n_ok += _export(id, GunModels.model(id))
	for id: String in CombatGear.LIST:
		n_ok += _export(id, CombatGear.model(id))
	print("[export] done: %d models" % n_ok)
	get_tree().quit()


func _export(id: String, node: Node3D) -> int:
	if node == null:
		print("[export] no model for ", id)
		return 0
	add_child(node)
	_plain(node)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(node, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(OUT + id + ".glb"))
	print("[export] %s -> %s" % [id, "ok" if err == OK else "failed %d" % err])
	node.queue_free()
	return 1 if err == OK else 0


## Toon ShaderMaterials -> StandardMaterial3D with the same colour (glTF keeps only standard materials).
func _plain(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var src: Material = mi.material_override
		if src == null and mi.mesh and mi.mesh.get_surface_count() > 0:
			src = mi.mesh.surface_get_material(0)
		var col := Color(0.7, 0.7, 0.7)
		if src is ShaderMaterial:
			var v: Variant = (src as ShaderMaterial).get_shader_parameter("albedo")
			if v is Color:
				col = v
		elif src is StandardMaterial3D:
			col = (src as StandardMaterial3D).albedo_color
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.vertex_color_use_as_albedo = mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 0 \
				and ((mi.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0
		m.roughness = 0.8
		mi.material_override = null
		if mi.mesh:
			var mesh: Mesh = mi.mesh.duplicate()
			if mesh is PrimitiveMesh:
				(mesh as PrimitiveMesh).material = m
			elif mesh is ArrayMesh:
				for s in mesh.get_surface_count():
					(mesh as ArrayMesh).surface_set_material(s, m)
			mi.mesh = mesh
			for s in mesh.get_surface_count():
				mi.set_surface_override_material(s, m)
	for c in n.get_children():
		_plain(c)
