class_name CinemaShots
extends RefCounted
## The Snow Globe Picture House (cinema seat): pictures and the host + friend test.
##   --shot ext_cinema            pictures: front at night, lobby, hall with the test reel playing, missing card
##   --shot ext_cinema_test       rule checks + sit in a hall seat and stand up again (prints SELFTEST PASS/FAIL)
##   --shot ext_cinema_duo_host   host: waits for a friend, both sit, plays the test reel, then a film only the
##                                host has; logs the film clock + picture second every 2 s (add -- --cinema-log)
##   --shot ext_cinema_duo_friend friend: sits in the next seat, pictures of the screen and of the missing card

const HOST_ONLY := "Holiday Home Video.ogv"


static func _cam(main: Node) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 62.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	return cam


static func _hall(tree: SceneTree) -> CinemaHall:
	for n in tree.root.find_children("CinemaHall", "CinemaHall", true, false):
		return n as CinemaHall
	return null


static func _snap(main: Node, cam: Camera3D, nm: String, pos: Vector3, at: Vector3, wait: float = 0.6) -> void:
	cam.global_position = _w(pos)   # --- map seat --- today's numbers carried onto the pad on the new map
	cam.look_at(_w(at))
	await main.get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	main._save_shot(nm)


## Sit `player` on the seat nearest to `p` (a hall seat).
## --- map seat --- a point written in today's numbers (y from the hall floor when re-housed), in the world.
static func _w(v: Vector3) -> Vector3:
	return MapPlan.from_today("cinema", v)


static func _sit(tree: SceneTree, player: Node3D, p: Vector3) -> bool:
	var s := CitySeat.nearest(tree, _w(p))
	if s == null or player == null:
		return false
	player.set("state", "walk")
	player.global_position = s.global_position + Vector3(0, 0.2, 0.7)
	await tree.physics_frame
	s.interact(player)
	for i in 10:
		await tree.physics_frame
	return player.get("state") == "sit" and player.global_position.distance_to(s.global_position) < 0.1


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	var hall := _hall(tree)
	if hall == null:
		print("[cinema] SELFTEST FAIL: no cinema in the world")
		tree.quit()
		return
	var g := 0.0 if MapPlan.rehoused("cinema") else hall.position.y   # --- map seat ---
	var cx := hall.center.x
	if mode == "cinema_test":
		var fails := CinemaExt.selftest()
		if not await _sit(tree, player, Vector3(cx + 1.6, g + 0.56, CinemaHall.ROW_Z0 + 2.0 * CinemaHall.ROW_STEP)):
			fails.append("could not sit in a hall seat")
		player.set("state", "walk")
		for i in 3:
			await tree.physics_frame
		if player.get("state") != "walk":
			fails.append("could not stand up from a hall seat")
		print("[cinema] SELFTEST %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
		tree.quit()
		return
	if mode == "cinema_duo_host":
		await _duo_host(main, tree, hall, player)
		tree.quit()
		return
	if mode == "cinema_duo_friend":
		await _duo_friend(main, tree, hall, player)
		tree.quit()
		return
	# the picture tour (host alone)
	var cam := _cam(main)
	Game.minutes = 21.5 * 60.0
	if player != null:
		player.global_position = _w(Vector3(cx + 3.0, g + 0.5, CinemaHall.ZF + 4.0))
	await tree.create_timer(2.0).timeout
	await _snap(main, cam, "front_night", Vector3(cx - 9.0, g + 3.2, CinemaHall.LANE_Z + 13.0), Vector3(cx, g + 5.0, CinemaHall.ZF))
	await _snap(main, cam, "front_night_close", Vector3(cx + 3.5, g + 1.8, CinemaHall.ZF + 7.5), Vector3(cx, g + 4.6, CinemaHall.ZF))
	await _snap(main, cam, "lobby", Vector3(cx - 7.5, g + 2.3, CinemaHall.ZF - 1.0), Vector3(cx + 9.0, g + 1.4, CinemaHall.ZM + 1.0))
	Game.request("cinema_load", [CinemaSync.BUILTIN])
	await _sit(tree, player, Vector3(cx + 1.6, g + 0.56, CinemaHall.ROW_Z0 + 3.0 * CinemaHall.ROW_STEP))
	await tree.create_timer(3.5).timeout
	await _snap(main, cam, "hall_playing", Vector3(cx + 5.5, g + 3.4, CinemaHall.ZM - 1.2), Vector3(cx - 0.5, g + 3.2, CinemaHall.ZB))
	await _snap(main, cam, "hall_screen", Vector3(cx, g + 1.9, CinemaHall.ROW_Z0 + 4.0 * CinemaHall.ROW_STEP), Vector3(cx, g + 4.3, CinemaHall.ZB), 0.3)
	# the projector panel and the concessions menu (their own cinema look)
	for c: Node in hall.get_children():
		var pj := c as CinemaProjector
		if pj == null:
			continue
		pj.open()
		await tree.create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("panel_cinema" if pj.kind == "projector" else "panel_concessions")
		pj.close()
	# what a friend without the file sees (shown here by naming a film this PC does not have)
	CinemaSync.film = "Our Ranch Christmas 2026.ogv"
	CinemaSync.set_clock(12.0, true)
	await _snap(main, cam, "missing_card_local", Vector3(cx, g + 1.9, CinemaHall.ROW_Z0 + 4.0 * CinemaHall.ROW_STEP), Vector3(cx, g + 4.3, CinemaHall.ZB), 0.8)
	var back_y := g + 0.06 + CinemaHall.ROW_RISE * (CinemaHall.ROWS - 1) + 1.25
	await _snap(main, cam, "hall_card_r2", Vector3(cx + 2.2, back_y, CinemaHall.ROW_Z0 + (CinemaHall.ROWS - 1) * CinemaHall.ROW_STEP), Vector3(cx, g + 4.4, CinemaHall.ZB), 0.5)
	Game.minutes = 12.5 * 60.0
	Game.request("cinema_stop", [])
	await tree.create_timer(1.6).timeout
	await _snap(main, cam, "front_day", Vector3(cx - 9.0, g + 3.2, CinemaHall.LANE_Z + 13.0), Vector3(cx, g + 5.0, CinemaHall.ZF))
	await _snap(main, cam, "from_air", Vector3(cx + 40.0, g + 45.0, CinemaHall.LANE_Z + 55.0), Vector3(cx + 10.0, g, CinemaHall.LANE_Z))
	tree.quit()


static func _log(who: String, hall: CinemaHall) -> void:
	print("[cinema] %s t=%.2f film=%s clock=%.2f video=%.2f playing=%s missing=%s" % [who, Time.get_unix_time_from_system(), CinemaSync.film,
		CinemaSync.now_pos(), hall.screen.video_pos(), CinemaSync.playing, hall.screen.is_missing()])


static func _duo_host(main: Node, tree: SceneTree, hall: CinemaHall, player: Node3D) -> void:
	var cx := hall.center.x
	var g := 0.0 if MapPlan.rehoused("cinema") else hall.position.y   # --- map seat ---
	var waited := 0.0
	while tree.get_nodes_in_group("players").size() < 2 and waited < 170.0:
		await tree.create_timer(0.5).timeout
		waited += 0.5
	print("[cinema] host: players here: ", tree.get_nodes_in_group("players").size())
	await tree.create_timer(3.0).timeout
	var sat := await _sit(tree, player, Vector3(cx + 1.6, g + 0.56, CinemaHall.ROW_Z0 + 3.0 * CinemaHall.ROW_STEP))
	print("[cinema] host sits: ", sat)
	await tree.create_timer(4.0).timeout    # the friend sits down too
	Game.request("cinema_load", [CinemaSync.BUILTIN])
	for i in 7:
		await tree.create_timer(1.0).timeout
		_log("HOST", hall)
	Game.request("cinema_jump", [-CinemaSync.JUMP])
	await tree.create_timer(1.0).timeout
	_log("HOST after jump back", hall)
	Game.request("cinema_pause", [])
	await tree.create_timer(1.5).timeout
	_log("HOST paused", hall)
	Game.request("cinema_play", [])
	await tree.create_timer(2.0).timeout
	_log("HOST", hall)
	# a film only the host has
	Game.request("cinema_load", [HOST_ONLY])
	await tree.create_timer(2.0).timeout
	_log("HOST own film", hall)
	await tree.create_timer(6.0).timeout
	print("[cinema] host: friend still sitting: ", _friend_sits(tree, player))


static func _friend_sits(tree: SceneTree, me: Node3D) -> bool:
	for o in tree.get_nodes_in_group("players"):
		if o != me and o.get("state") == "sit":
			return true
	return false


static func _duo_friend(main: Node, tree: SceneTree, hall: CinemaHall, player: Node3D) -> void:
	var cx := hall.center.x
	var g := 0.0 if MapPlan.rehoused("cinema") else hall.position.y   # --- map seat ---
	var sat := await _sit(tree, player, Vector3(cx + 2.26, g + 0.56, CinemaHall.ROW_Z0 + 3.0 * CinemaHall.ROW_STEP))
	print("[cinema] friend sits: ", sat)
	var cam := _cam(main)
	cam.global_position = _w(Vector3(cx + 3.2, g + 0.06 + CinemaHall.ROW_RISE * 4.6 + 2.0, CinemaHall.ROW_Z0 + 4.6 * CinemaHall.ROW_STEP))
	cam.look_at(_w(Vector3(cx, g + 4.0, CinemaHall.ZB)))
	var waited := 0.0
	while CinemaSync.film == "" and waited < 40.0:
		await tree.create_timer(0.25).timeout
		waited += 0.25
	var shot_done := false
	var t := 0.0
	while t < 26.0:
		await tree.create_timer(1.0).timeout
		t += 1.0
		_log("FRIEND", hall)
		if not shot_done and t >= 4.0 and CinemaSync.film == CinemaSync.BUILTIN:
			shot_done = true
			await RenderingServer.frame_post_draw
			main._save_shot("friend_view")
		if CinemaSync.film == HOST_ONLY:
			await tree.create_timer(1.0).timeout
			_log("FRIEND", hall)
			await RenderingServer.frame_post_draw
			main._save_shot("missing_file_card")
			print("[cinema] friend still sitting: ", player.get("state") == "sit")
			return
