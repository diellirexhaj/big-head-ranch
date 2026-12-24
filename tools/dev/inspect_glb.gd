extends SceneTree
## Dev helper: prints the node tree + mesh AABBs of a model. Usage:
## godot --headless --path . --script res://tools/dev/inspect_glb.gd -- res://path/model.glb


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for p in args:
		var ps: PackedScene = load(p)
		if ps == null:
			print("cannot load ", p)
			continue
		var n := ps.instantiate()
		_dump(n, 0)
		n.free()
	quit()


func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra = " aabb=%s surfaces=%d mat0=%s" % [mi.get_aabb(), mi.mesh.get_surface_count() if mi.mesh else 0, mi.mesh.surface_get_material(0) if mi.mesh else null]
	if n is Node3D:
		extra += " pos=%s scale=%s" % [(n as Node3D).position, (n as Node3D).scale]
	print("  ".repeat(d), n.name, " <", n.get_class(), ">", extra)
	for c in n.get_children():
		_dump(c, d + 1)
