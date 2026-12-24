class_name LifeShots
extends RefCounted
## Life seat pictures: `--shot ext_life_bed` / `ext_life_bedbefore` (getting into bed, 4 frames + getting up),
## `ext_life_pick` / `ext_life_pickbefore` (snowball scoop, crate lift), `ext_life_bodies` (every body lying).


static func _cam(main: Node, pos: Vector3, at: Vector3, fov := 45.0) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = pos
	cam.look_at(at)
	return cam


static func _wait(main: Node, secs: float) -> void:
	await main.get_tree().create_timer(secs).timeout


static func run(mode: String, main: Node, player: Node3D) -> void:
	var p := player as Player
	print("[life] selftest: ", LifeExt.selftest())
	if mode.begins_with("life_netfriend"):
		await _net_friend(mode, main, p)
		main.get_tree().quit()
		return
	Game.minutes = 15.0 * 60.0
	await _wait(main, 1.0)
	if mode.begins_with("life_nethost"):
		await _net_host(mode, main, p)
	elif mode.begins_with("life_bed"):
		await _bed(mode, main, p)
	elif mode.begins_with("life_pick"):
		await _pick(mode, main, p)
	elif mode.begins_with("life_bodies"):
		await _bodies(main, p)
	elif mode.begins_with("life_brush"):
		await _brush(mode, main, p)
	elif mode.begins_with("life_shower"):
		await _shower(mode, main, p)
	elif mode.begins_with("life_place"):
		await _place(main, p)
	main.get_tree().quit()


## Another body for this picture: mode ends with _king, _beach, _hoodie, _worker or _husky.
static func _body(mode: String, main: Node, p: Player) -> void:
	for id in ["king", "beach", "hoodie", "worker", "husky", "swat"]:
		if mode.ends_with(id):
			var app: Dictionary = p.rig.appearance.duplicate()
			app["char"] = id
			p.set_appearance(app)
			await _wait(main, 0.5)


static func _brush(mode: String, main: Node, p: Player) -> void:
	await _body(mode, main, p)
	var w: Vector3 = LifeWash.spots()[0][1]
	p.global_position = w + Vector3(0.9, 0.05, -1.6)
	p.set("_facing", p.rotation.y)
	_cam(main, w + Vector3(1.25, 1.55, 0.35), w + Vector3(-0.05, 1.3, -0.62), 42.0)
	await _wait(main, 0.8)
	var lm: LifeMoves = p.get("_life")
	lm.go_wash(0)
	for i in 300:
		if lm._wash != "":
			break
		await main.get_tree().process_frame
	print("[life] brushing started: ", lm._wash)
	for f in [[0.35, "1_reach"], [1.0, "2_to_mouth"], [1.9, "3_brush"], [2.6, "4_brush"], [4.1, "5_rinse"], [4.6, "6_put_back"]]:
		while lm._wash_t < float(f[0]) and lm._wash != "":
			await main.get_tree().process_frame
		_snap(main, String(f[1]))
	await _wait(main, 1.2)
	_snap(main, "7_done")


static func _shower(mode: String, main: Node, p: Player) -> void:
	await _body(mode, main, p)
	var c: Vector3 = LifeWash.spots()[1][1]
	p.global_position = c + Vector3(-0.8, 0.05, -2.4)
	p.set("_facing", p.rotation.y)
	_cam(main, c + Vector3(2.1, 1.9, -2.9), c + Vector3(0.0, 1.15, 0.0), 45.0)
	await _wait(main, 0.8)
	var lm: LifeMoves = p.get("_life")
	lm.go_wash(1)
	for i in 300:
		if lm._wash != "":
			break
		await main.get_tree().process_frame
	print("[life] shower started: ", lm._wash)
	for f in [[0.5, "1_step_in"], [1.2, "2_turn"], [1.75, "3_curtain"], [3.0, "4_water"], [5.0, "5_scrub"], [7.1, "6_step_out"]]:
		while lm._wash_t < float(f[0]) and lm._wash != "":
			await main.get_tree().process_frame
		_snap(main, String(f[1]))


## The wash corner by day and at night (a wide view and a three-quarter view at eye height).
static func _place(main: Node, p: Player) -> void:
	var a: Vector3 = LifeWash.spots()[0][1]
	var b: Vector3 = LifeWash.spots()[1][1]
	var mid := (a + b) * 0.5
	p.global_position = LifeWash.stand_point(0) + Vector3(0.0, 0.05, -0.3)
	p.rotation.y = PI
	p.set("_facing", p.rotation.y)
	var cam := _cam(main, mid + Vector3(3.2, 2.1, -3.4), mid + Vector3(0, 0.9, 0.3), 48.0)
	for h in [[13.0, "day"], [22.5, "night"]]:
		Game.minutes = float(h[0]) * 60.0
		cam.global_position = mid + Vector3(3.2, 2.1, -3.4)
		cam.look_at(mid + Vector3(0, 0.9, 0.3))
		await _wait(main, 1.5)
		_snap(main, "wide_" + String(h[1]))
		cam.global_position = mid + Vector3(-2.2, 1.6, -3.0)
		cam.look_at(mid + Vector3(0.4, 1.1, 0.4))
		await _wait(main, 0.8)
		_snap(main, "eye_" + String(h[1]))
	# the camp beds and the porch from above
	Game.minutes = 13.0 * 60.0
	cam.global_position = RanchSpots.BED + Vector3(4.0, 9.0, 12.0)
	cam.look_at(RanchSpots.BED + Vector3(3.0, 0.0, 2.5))
	await _wait(main, 1.2)
	_snap(main, "overview")


static func _bed(mode: String, main: Node, p: Player) -> void:
	await _body(mode, main, p)
	var before := mode.ends_with("before")
	if before:
		p.set("_life", null)
	var bed: Vector3 = LifeMoves.beds()[4]
	p.global_position = bed + Vector3(1.7, 0.05, 0.8)
	p.rotation.y = PI * 0.8
	p.set("_facing", p.rotation.y)
	_cam(main, bed + Vector3(3.7, 1.6, 0.2), bed + Vector3(0.1, 0.5, 0.0), 50.0)
	await _wait(main, 1.0)
	p.go_to_sleep(bed + Vector3(2, 0.2, 0))
	await _wait(main, 0.3)
	_snap(main, "1_walk")
	if not before:
		for i in 60:
			if p.state == "sleep":
				break
			await main.get_tree().process_frame
	await _wait(main, 1.05)
	_snap(main, "2_sit")
	await _wait(main, 0.75)
	_snap(main, "3_swing")
	await _wait(main, 1.9)
	_snap(main, "4_lying")
	var hb: HumanBody = p.rig.human
	print("[life] lying: state=", p.state, " overlay=", hb._overlay, " pose=", hb._pose, " arm_w=", hb._arm_w, " leg_w=", hb._leg_w, " poser=", hb.poser.active, " cur=", hb._cur, " upper=", hb._upper)
	# morning: the same moves backwards
	p.wake_up()
	await _wait(main, 0.75)
	_snap(main, "5_getup")
	await _wait(main, 1.0)
	_snap(main, "6_sitting_up")
	await _wait(main, 1.2)
	_snap(main, "7_standing")


static func _pick(mode: String, main: Node, p: Player) -> void:
	var before := mode.ends_with("before")
	if before:
		p.set("_life", null)
	for id in ["king", "beach", "hoodie", "worker"]:
		if mode.ends_with(id):                 # another body: life_pick_king, life_pick_beach...
			var app: Dictionary = p.rig.appearance.duplicate()
			app["char"] = id
			p.set_appearance(app)
			await _wait(main, 0.5)
	var spot := MapBuilder.BED_POS + Vector3(9.0, 0.0, 6.0)
	spot.y = MapBuilder.height(spot.x, spot.z)
	p.global_position = spot + Vector3(0, 0.1, 0)
	p.rotation.y = PI * 0.5
	p.set("_facing", p.rotation.y)
	p.set("_yaw", p.rotation.y)
	p.velocity = Vector3.ZERO
	_cam(main, spot + Vector3(-0.6, 1.5, 3.2), spot + Vector3(-0.4, 0.75, 0.0), 50.0)
	await _wait(main, 1.2)
	# snowball: scoop, then throw
	var life: LifeMoves = p.get("_life")
	if life:
		life.start_scoop()
	await _wait(main, 0.1)
	_snap(main, "1_scoop_down")
	await _wait(main, 0.13)
	_snap(main, "2_scoop_grab")
	await _wait(main, 0.15)
	_snap(main, "3_scoop_up")
	p._throw_snowball(false)
	await _wait(main, 0.32)
	_snap(main, "4_throw")
	await _wait(main, 1.2)
	# a crate from the ground
	Game.carry[p.peer_id] = "goods:cabbage:6"
	p._on_carry_changed(p.peer_id, "goods:cabbage:6")
	await _wait(main, 0.12)
	_snap(main, "5_crate_reach")
	await _wait(main, 0.2)
	_snap(main, "6_crate_grab")
	await _wait(main, 0.22)
	_snap(main, "7_crate_lift")
	await _wait(main, 0.5)
	_snap(main, "8_crate_carry")
	await _wait(main, 0.6)
	Game.carry.erase(p.peer_id)
	p._on_carry_changed(p.peer_id, "")
	await _wait(main, 0.6)
	# a crop from the field
	p._show_tool("")
	await _wait(main, 0.32)
	_snap(main, "9_harvest")


static func _bodies(main: Node, p: Player) -> void:
	var bed := MapBuilder.BED_POS
	_cam(main, bed + Vector3(2.4, 2.6, 2.2), bed + Vector3(-0.6, 0.5, 0.0), 42.0)
	var app: Dictionary = p.rig.appearance.duplicate()
	for id in ["farmer", "king", "swat", "adventurer", "beach", "hoodie", "husky"]:
		app["char"] = id
		p.set_appearance(app)
		p.global_position = bed + Vector3(0.4, 0.15, 1.3)
		await _wait(main, 0.5)
		p.go_to_sleep(bed + Vector3(2, 0.2, 0))
		await _wait(main, 4.6)
		_snap(main, "lying_" + id)
		p.wake_up()
		await _wait(main, 2.6)


# ======================================================================== host + friend test
## Host: wait for a friend, walk to bed 4 and lie down, get up, scoop and throw a snowball, lift a crate.
## "life_nethost_late": lie down at once and stay in bed (a friend joins late and must see a sleeper lying).
static func _net_host(mode: String, main: Node, p: Player) -> void:
	var late := mode.ends_with("late")
	var bed: Vector3 = LifeMoves.beds()[4]
	p.global_position = bed + Vector3(1.7, 0.05, 0.8)
	var life: LifeMoves = p.get("_life")
	if late:
		await _wait(main, 0.5)
		p.go_to_sleep(bed)
		for i in 600:                          # stay in bed: alone, the night would be skipped at once
			if p.state == "sleep":
				break
			await main.get_tree().process_frame
		await main.get_tree().physics_frame
		life.set("_asked", true)
		print("[life-host] lying down, waiting in bed")
		await _wait(main, 240.0)
		return
	for i in 400:
		if Net.players.size() >= 2:
			break
		await _wait(main, 0.5)
	print("[life-host] friend here: ", Net.players.size())
	await _wait(main, 18.0)                   # the friend builds the world and points a camera
	p.go_to_sleep(bed)
	print("[life-host] go to bed")
	await _wait(main, 7.0)
	p.state = "walk"
	Game.request("sleep", [false])
	print("[life-host] get up")
	await _wait(main, 4.0)
	life.start_scoop()
	print("[life-host] scoop")
	await _wait(main, 0.6)
	p._throw_snowball(false)
	await _wait(main, 2.0)
	Game._set_carry(p.peer_id, "goods:cabbage:6")
	print("[life-host] crate lifted")
	await _wait(main, 3.0)
	Game._set_carry(p.peer_id, "")
	await _wait(main, 2.0)
	var lm: LifeMoves = p.get("_life")
	p.global_position = LifeWash.stand_point(0) + Vector3(0.8, 0.05, -1.2)
	await _wait(main, 0.5)
	lm.go_wash(0)
	print("[life-host] brush")
	await _wait(main, 8.0)
	lm.go_wash(1)
	print("[life-host] shower")
	await _wait(main, 11.0)


## Friend: watch the host (peer 1) and take the pictures from this screen.
static func _net_friend(mode: String, main: Node, me: Player) -> void:
	var late := mode.ends_with("late")
	var host: Player = null
	for i in 400:
		host = main.world.players_root.get_node_or_null("1") as Player if main.world else null
		if host:
			break
		await main.get_tree().process_frame
	if host == null:
		print("[life-friend] FAIL: no host player")
		return
	var bed: Vector3 = LifeMoves.beds()[4]
	me.global_position = bed + Vector3(4.0, 0.2, 4.0)
	var cam := _cam(main, bed + Vector3(3.7, 1.6, 0.2), bed + Vector3(0.1, 0.5, 0.0), 50.0)
	var hl: LifeMoves = host.get("_life")
	if late:
		for i in 60:
			if not (host.get("_snaps") as Array).is_empty():
				break
			await _wait(main, 0.5)
		await _wait(main, 1.5)
		print("[life-friend] late join: host state=", host.state, " u=", hl.u if hl else -1.0, " rig_tilted=", host.rig.transform.basis.y.dot(Vector3.UP) < 0.3)
		_snap(main, "late_lying")
		return
	var t0 := 0.0
	for i in 2400:
		if host.state == "sleep":
			break
		await main.get_tree().process_frame
	print("[life-friend] host went to bed: state=", host.state)
	_snap(main, "1_arrive")
	await _wait(main, 1.1)
	_snap(main, "2_sit")
	await _wait(main, 0.8)
	_snap(main, "3_swing")
	await _wait(main, 2.4)
	print("[life-friend] host lying: u=", hl.u if hl else -1.0, " rig_tilted=", host.rig.transform.basis.y.dot(Vector3.UP) < 0.3)
	_snap(main, "4_lying")
	for i in 2400:
		if host.state == "walk":
			break
		await main.get_tree().process_frame
	await _wait(main, 1.0)
	_snap(main, "5_getup")
	await _wait(main, 3.0)
	print("[life-friend] host up: u=", hl.u if hl else -1.0)
	# the pick-ups: watch from the side
	cam.global_position = host.global_position + Vector3(0.2, 1.4, 3.2)
	cam.look_at(host.global_position + Vector3(0, 0.7, 0))
	var seen_pick := false
	for i in 1200:
		var h: HumanBody = host.rig.human
		if h and h._pick_b > 0.6:
			seen_pick = true
			_snap(main, "6_scoop")
			break
		await main.get_tree().process_frame
	print("[life-friend] saw the scoop: ", seen_pick)
	var seen_crate := false
	for i in 1200:
		var h: HumanBody = host.rig.human
		if host.carrying != "" and h and h._pick_b > 0.6:
			seen_crate = true
			_snap(main, "7_crate")
			break
		await main.get_tree().process_frame
	print("[life-friend] saw the crate lift: ", seen_crate)
	await _wait(main, 0.6)
	_snap(main, "8_crate_held")
	# tooth-brushing and the shower, seen from this screen
	var w: Vector3 = LifeWash.spots()[0][1]
	cam.global_position = w + Vector3(1.25, 1.55, 0.35)
	cam.look_at(w + Vector3(-0.05, 1.3, -0.62))
	var seen_brush := false
	for i in 2400:
		if hl and hl._wash == "brush" and hl._wash_t > 2.0:
			seen_brush = true
			_snap(main, "9_brush")
			break
		await main.get_tree().process_frame
	print("[life-friend] saw the brushing: ", seen_brush)
	var c: Vector3 = LifeWash.spots()[1][1]
	cam.global_position = c + Vector3(2.1, 1.9, -2.9)
	cam.look_at(c + Vector3(0.0, 1.15, 0.0))
	var seen_shower := false
	for i in 2400:
		if hl and hl._wash == "shower" and hl._wash_t > 3.2:
			seen_shower = true
			_snap(main, "10_shower")
			break
		await main.get_tree().process_frame
	print("[life-friend] saw the shower: ", seen_shower, " busy rows: ", LifeExt.rows().size())


## Save a picture (skipped on a screen without a window, e.g. a headless friend in the network test).
static func _snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() != "headless":
		main._save_shot(n)
