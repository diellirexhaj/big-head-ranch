extends RefCounted
## Picture tour of the remodelled goat in the real game: `--shot ext_art_goat` (host, --new --nosave).
## Buys two goats and a cow through the normal requests, stands a goat next to the pack cow and the
## player, photographs it from four sides and close up, then eating (the clip, six pictures) and an
## 8-frame walk strip. Pictures: shots/full/art_goat_game_*.png. Prints "[goat] ..." lines.

const OUT := "res://shots/full/art_goat_game_%s.png"


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[goat] saved ", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


static func run(_mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	Game.wallet = 10000000
	Game.inventory["feed"] = 2
	var pen_id := Game.pen_of("goat")
	var pen: Rect2 = MapBuilder.PENS[pen_id]
	var c := Vector3(pen.get_center().x, 0.0, pen.get_center().y)
	Game.request("feed", [pen_id])
	Game.request("buy_animal", ["goat"])
	Game.request("buy_animal", ["goat"])
	Game.request("buy_animal", ["cow"])
	await tree.create_timer(1.2).timeout
	var goats: Array = []
	var cow: Animal = null
	for a in Game.animals:
		var n: Animal = world.animal_nodes.get(int(a.id))
		if n == null:
			continue
		if String(a.type) == "goat" and goats.size() < 2:
			goats.append(n)
		elif String(a.type) == "cow" and cow == null:
			cow = n
		else:
			n.position = Vector3(pen.end.x - 1.5, 0, pen.end.y - 1.5)
			n.target = n.position
			n.idle_t = 999.0
	if goats.size() < 2 or cow == null:
		print("[goat] FAIL could not buy two goats and a cow")
		tree.quit()
		return
	var g: Animal = goats[0]
	var g2: Animal = goats[1]
	print("[goat] animated body: %s, clips: %s" % [str(g.toon != null), str(g.toon.anim.get_animation_list() if g.toon and g.toon.anim else [])])
	if g.toon:
		print("[goat] stride speed walk %.2f m/s, trot %.2f m/s, height %.2f m, length %.2f m" % [g.toon.stride_speed("Walk"), g.toon.stride_speed("Gallop"), g.toon.height, g.toon.length])
	var spots := {g: [Vector3(0.9, 0, 0.4), -PI * 0.5], g2: [Vector3(2.6, 0, -1.6), -PI * 0.5 + 0.7], cow: [Vector3(-1.5, 0, -0.5), -PI * 0.5]}
	for n in spots:
		(n as Animal).position = c + spots[n][0]
		(n as Animal).target = (n as Animal).position
		(n as Animal).idle_t = 999.0
		(n as Animal).rotation.y = spots[n][1]
		(n as Animal).net_yaw = spots[n][1]
	p.global_position = c + Vector3(2.3, 0.3, 0.2)
	p.rotation.y = PI * 0.5
	p.set("_facing", p.rotation.y)
	if main.get("ui") != null:
		main.ui.visible = false
	var cam := Camera3D.new()
	cam.fov = 34
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var gp := g.position
	# the goat between the pack cow and the player
	cam.global_position = c + Vector3(0.4, 1.5, 8.2)
	cam.look_at(c + Vector3(0.3, 0.8, 0))
	await tree.create_timer(1.5).timeout
	_save(main, "0_with_cow_and_player")
	cam.fov = 26
	for v in [["1_side", Vector3(0, 0.75, 4.6)], ["2_front", Vector3(4.6, 0.75, 0.0)], ["3_other_side", Vector3(0, 0.75, -4.6)],
			["4_back", Vector3(-4.6, 0.9, 0.3)], ["5_quarter", Vector3(3.2, 1.3, 3.4)], ["6_from_above", Vector3(1.6, 3.6, 2.6)]]:
		cam.global_position = gp + v[1]
		cam.look_at(gp + Vector3(0, 0.6, 0))
		await tree.create_timer(0.35).timeout
		_save(main, v[0])
	cam.fov = 20
	cam.global_position = gp + Vector3(2.4, 1.05, 1.5)
	cam.look_at(gp + Vector3(0.55, 0.95, 0))
	await tree.create_timer(0.35).timeout
	_save(main, "7_face")
	# eating: the clip runs six seconds (head down, grazing, up again)
	cam.fov = 26
	cam.global_position = gp + Vector3(0.6, 0.8, 4.8)
	cam.look_at(gp + Vector3(0.3, 0.5, 0))
	if g.toon:
		g.toon.set("_cur", "")
		for k in 6:
			for i in 10:
				g.toon.play_emote("eat")
				await tree.create_timer(0.1).timeout
			_save(main, "eat_%d" % k)
	# walk strip: the camera stands still, a planted hoof must stay on its spot of the picture
	for n in [g2, cow]:
		(n as Animal).position = Vector3(pen.end.x - 2.0, 0, pen.end.y - 2.0)
		(n as Animal).target = (n as Animal).position
	p.global_position = Vector3(pen.end.x - 1.5, 0.3, pen.end.y - 4.5)
	g.position = Vector3(pen.position.x + 2.0, 0, c.z)
	g.rotation.y = -PI * 0.5
	g.net_yaw = g.rotation.y
	g.target = Vector3(pen.end.x - 1.5, 0, c.z)
	g.idle_t = 0.0
	await tree.create_timer(1.6).timeout
	var x0 := g.position.x
	var t0 := Time.get_ticks_msec()
	cam.global_position = g.global_position + Vector3(0.7, 0.6, 4.4)
	cam.look_at(g.global_position + Vector3(0.7, 0.55, 0))
	for k in 8:
		await tree.process_frame
		_save(main, "walk_%d" % k)
		await tree.create_timer(0.11).timeout
	print("[goat] walk strip: %.2f m in %.2f s" % [g.position.x - x0, (Time.get_ticks_msec() - t0) / 1000.0])
	print("[goat] DONE")
	if _mode.begins_with("art_all"):
		# one start of the game for both tours: hand the screen back for the UI pictures
		cam.queue_free()
		if main.get("ui") != null:
			main.ui.visible = true
		return
	tree.quit()
