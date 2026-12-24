class_name ShotRanch
extends RefCounted
## Before/after pictures of the player's ranch from FIXED cameras: `--shot ranchshot_<tag>` (tag = before / after).
## Saves shots/ranchshot_<tag>_<view>.png and prints "[ranch] view=<v> draw_calls=N objects=M" per view.

const VIEWS := [
	# [name, hour, orthographic size (0 = perspective), camera position, look at]
	["air_top", 12.0, 170.0, Vector3(-218, 260, 0.01), Vector3(-218, 0, 0)],
	["air_angle", 12.0, 0.0, Vector3(-138, 78, 96), Vector3(-220, 0, -4)],
	["gate", 12.0, 0.0, Vector3(-146, 2.6, 6), Vector3(-190, 3.0, -1)],
	["yard", 12.0, 0.0, Vector3(-190, 2.2, 3), Vector3(-240, 3.0, -15)],
	["plots", 12.0, 0.0, Vector3(-198, 6.5, -16), Vector3(-218, 0.0, -42)],
	["pens", 12.0, 0.0, Vector3(-192, 6.0, 6), Vector3(-222, 0.0, 32)],
	["belt", 12.0, 0.0, Vector3(-214, 2.0, 4), Vector3(-290, 8.0, 12)],
	["yard_night", 21.5, 0.0, Vector3(-190, 2.2, 3), Vector3(-240, 3.0, -15)],
	["arch_in", 12.0, 0.0, Vector3(-168.5, 1.8, 0.5), Vector3(-225, 2.5, 0)],
	["arch_in_night", 21.5, 0.0, Vector3(-168.5, 1.8, 0.5), Vector3(-225, 2.5, 0)],
]


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var tag := Settings.cl_shot.trim_prefix("ranchshot_")
	var fails := RanchSpots.selftest()
	print("[ranch] selftest %s %s" % ["PASS" if fails.is_empty() else "FAIL", "; ".join(PackedStringArray(fails))])
	if p:
		p.global_position = Vector3(-200, 0.3, -6)
	var cam := Camera3D.new()
	cam.far = 1200
	(main.world as Node3D).add_child(cam)
	if main.has_method("_attach_fx"):
		main._attach_fx(cam)
	cam.current = true
	for v in VIEWS:
		Game.minutes = float(v[1]) * 60.0
		if float(v[2]) > 0.0:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = float(v[2])
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 62
		cam.global_position = v[3]
		if absf((v[3] as Vector3).x - (v[4] as Vector3).x) < 0.1 and absf((v[3] as Vector3).z - (v[4] as Vector3).z) < 0.1:
			cam.rotation = Vector3(-PI * 0.5, 0, 0)
		else:
			cam.look_at(v[4], Vector3.UP)
		await tree.create_timer(1.4).timeout
		await RenderingServer.frame_post_draw
		print("[ranch] view=%s draw_calls=%d objects=%d" % [v[0], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
		main.get_viewport().get_texture().get_image().save_png("res://shots/ranchshot_%s_%s.png" % [tag, v[0]])
	tree.quit()
