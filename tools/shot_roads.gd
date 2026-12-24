class_name ShotRoads
extends RefCounted
## Road look picture tour: `--shot roads` (all views) - the same fixed cameras before and after a change.
## Saves shots/roads_<view>.png and prints "[roads] view <name> draw_calls=N" for every view.

const VIEWS: Array = [
	# [name, camera (x, height above ground, z), look at (x, y above ground, z), hour]
	["straight", Vector3(-121.0, 1.7, 2.6), Vector3(-80.0, 0.4, 0.0), 13.0],
	["junction", Vector3(-9.0, 4.2, 11.0), Vector3(0.0, 0.0, -6.0), 13.0],
	["crossroads", Vector3(11.0, 6.5, -166.0), Vector3(0.0, 0.0, -181.0), 13.0],
	["downtown", Vector3(272.0, 6.0, 322.5), Vector3(248.0, 0.0, 327.0), 13.0],
	["bend", Vector3(126.0, 3.0, 104.0), Vector3(168.0, 0.0, 78.0), 13.0],
	["dirt", Vector3(-148.2, 1.7, -36.0), Vector3(-150.0, 0.2, -80.0), 13.0],
	["night_wet", Vector3(150.0, 2.2, 3.2), Vector3(190.0, 0.3, 0.0), 22.0],
	["junction_night", Vector3(-9.0, 4.2, 11.0), Vector3(0.0, 0.0, -6.0), 22.0],
	["air", Vector3(60.0, 150.0, 150.0), Vector3(120.0, 0.0, 10.0), 13.0],
]


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	var fails: Array = RoadLook.selftest()
	for f in fails:
		print("[roads] SELFTEST FAIL ", f)
	print("[roads] selftest %s" % ("passed" if fails.is_empty() else "FAILED"))
	p.global_position = Vector3(-240, MapBuilder.height(-240, -10) + 1.0, -10)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 1500.0
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var only := Settings.cl_shot.trim_prefix("roads").trim_prefix("_")
	for v in VIEWS:
		if only != "" and not String(v[0]).begins_with(only):
			continue
		var c: Vector3 = v[1]
		var t: Vector3 = v[2]
		Game.minutes = float(v[3]) * 60.0
		cam.global_position = Vector3(c.x, MapBuilder.height(c.x, c.z) + c.y, c.z)
		cam.look_at(Vector3(t.x, MapBuilder.height(t.x, t.z) + t.y, t.z))
		await tree.create_timer(2.5).timeout
		var dc := 0
		for i in 6:
			await tree.process_frame
			dc = maxi(dc, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		print("[roads] view %s draw_calls=%d objects=%d" % [v[0], dc, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
		main.get_viewport().get_texture().get_image().save_png("res://shots/roads_%s.png" % v[0])
	tree.quit()
