extends RefCounted
## The kit's world labels on the town's people (art seat): `--shot ext_art_labels` (host, --new --nosave).
## Five labelled people in town (NPC_* nodes), each from 4.5 m by day and by night, and one from 24 m (the label
## has faded out there). Saves shots/full/art_lbl_<day|night>_<n>_<name>.png, prints "[artlbl] ...".


static func _save(main: Node, name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://shots/full/art_lbl_%s.png" % name)
	main.get_viewport().get_texture().get_image().save_png(path)
	print("[artlbl] saved ", name)


static func run(_mode: String, main: Node, _pl: Node3D) -> void:
	var tree := main.get_tree()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	await tree.create_timer(2.0).timeout
	var people: Array[Node3D] = []
	for n in (main.world as Node).get_children():
		if n is Node3D and String(n.name).begins_with("NPC_"):
			people.append(n as Node3D)
	print("[artlbl] %d labelled people in the world" % people.size())
	# the story's people first (they are the ones a player looks for), then any others, five in all
	var pick: Array[Node3D] = []
	for want: String in ["Postmaster", "Mayor", "Chef", "Coach", "Santa"]:
		for n: Node3D in people:
			if want in String(n.name) and not pick.has(n):
				pick.append(n)
				break
	for n: Node3D in people:
		if pick.size() >= 5:
			break
		if not pick.has(n):
			pick.append(n)
	var cam := Camera3D.new()
	cam.fov = 55
	(main.world as Node).add_child(cam)
	if main.has_method("_attach_fx"):
		main._attach_fx(cam)
	cam.current = true
	main.ui.visible = false
	for night: bool in [false, true]:
		Game.minutes = (21.0 if night else 11.0) * 60.0
		await tree.create_timer(2.0).timeout
		var k := 0
		for n: Node3D in pick:
			k += 1
			var f := n.global_transform.basis.z
			f.y = 0.0
			f = f.normalized() if f.length() > 0.1 else Vector3(0, 0, 1)
			var head := n.global_position + Vector3(0, 1.75, 0)
			cam.global_position = head + f * 4.5 + f.cross(Vector3.UP) * 1.2 + Vector3(0, -0.1, 0)
			cam.look_at(head, Vector3.UP)
			await tree.create_timer(0.8).timeout
			await _save(main, "%s_%d_%s" % ["night" if night else "day", k, String(n.name).trim_prefix("NPC_")])
			if k == 1 and not night:   # from across the square: the name has faded away
				cam.global_position = head + f * 24.0 + Vector3(0, 0.6, 0)
				cam.look_at(head, Vector3.UP)
				await tree.create_timer(0.8).timeout
				await _save(main, "day_far_%s" % String(n.name).trim_prefix("NPC_"))
	print("[artlbl] DONE")
	tree.quit()
