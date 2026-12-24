class_name SocialBoxShots
extends RefCounted
## Picture tours and the two-PC check of the boxing ring (social seat).
##   --shot ext_social_box_host    host: red corner, boxes by itself, pictures from ringside into shots/full/
##   --shot ext_social_box_friend  friend: blue corner, boxes by itself, checks what it saw
##   --shot ext_social_gym         the gym from the street, the door, inside, the ring
## Each prints "[box] DONE fails=N" at the end.

const OUT := "res://shots/full/social_%s.png"


static func run(mode: String, main: Node, player: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var tree := main.get_tree()
	while SocialBox.inst == null:
		await tree.process_frame
	if mode.begins_with("social_box_host"):
		await _host(main, player as Player)
	elif mode.begins_with("social_box_friend"):
		await _friend(main, player as Player)
	elif mode.begins_with("social_gym"):
		await _gym(main, player as Player)
	elif mode.begins_with("social_box3") or mode.begins_with("social_cut"):
		await SocialBoxShots3.run(mode, main, player)
	else:
		print("[shot] social: unknown tour ", mode)
	tree.quit()


static func _snap(main: Node, n: String) -> void:
	await main.get_tree().process_frame
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[shot] social_%s" % n)


static func _cam(main: Node, at: Vector3, look: Vector3, fov: float = 60.0) -> Camera3D:
	var cam := main.get_viewport().get_camera_3d()
	var c := main.get_node_or_null("SocialShotCam") as Camera3D
	if c == null:
		c = Camera3D.new()
		c.name = "SocialShotCam"
		main.add_child(c)
	c.fov = fov
	c.global_position = at
	c.look_at(look, Vector3.UP)
	c.current = true
	if cam and cam != c:
		cam.current = false
	return c


static func _wait(main: Node, secs: float) -> void:
	await main.get_tree().create_timer(secs).timeout


## true when the view line from `at` to `to` passes clear of the four corner posts (and their pads).
static func _clear_of_posts(b: SocialBox, at: Vector3, to: Vector3) -> bool:
	var a2 := b.to_ring(at)
	var t2 := b.to_ring(to)
	for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var post := c * SocialBoxBuild.ROPE_HALF
		var seg := t2 - a2
		var k := clampf((post - a2).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
		if (a2 + seg * k).distance_to(post) < 0.75:
			return false
	return true


## A ringside camera from the side of the two boxers, above the top rope, never looking through a post:
## it starts square to the line between them (on the benches' side when it can) and turns round the ring
## in small steps until the view is clear.
static func side_cam(main: Node, dist: float = 5.4, fov: float = 50.0) -> void:
	var b := SocialBox.inst
	var pa := Game._player_node(int(SocialBox.m.get("a", 0)))
	var pb := Game._player_node(int(SocialBox.m.get("b", 0)))
	var mid := b.ring_mid()
	var axis := b.xf.basis.x
	if pa and pb:
		mid = (pa.global_position + pb.global_position) * 0.5
		axis = pb.global_position - pa.global_position
		axis.y = 0.0
		if axis.length() < 0.2:
			axis = b.xf.basis.x
		axis = axis.normalized()
	var look := Vector3(mid.x, b.ring_mid().y + 1.15, mid.z)
	var side := axis.cross(Vector3.UP).normalized()
	if side.dot(b.xf.basis.z) < 0.0:
		side = -side   # the door's side of the ring: the benches and the light are there
	var h := b.ring_mid().y + 2.15   # top rope is 1.25 m over the deck
	for i in 24:
		var turn := (0.13 * float((i + 1) / 2)) * (1.0 if i % 2 == 0 else -1.0)
		var dir := side.rotated(Vector3.UP, turn)
		var at := Vector3(look.x, h, look.z) + dir * dist
		var hall := b.xf.affine_inverse() * at
		if absf(hall.x) > SocialBoxBuild.HALL.x * 0.5 - 1.0 or absf(hall.z) > SocialBoxBuild.HALL.z * 0.5 - 1.0:
			continue   # inside the hall's walls
		if _clear_of_posts(b, at, look):
			_cam(main, at, look, fov)
			return
	_cam(main, Vector3(look.x, h + 1.5, look.z) + side * dist, look, fov)


static func side_snap(main: Node, n: String) -> void:
	side_cam(main)
	await _wait(main, 0.1)
	await _snap(main, n)


## The winner, belt and all: from in front of him, a little above, clear of the posts.
static func winner_snap(main: Node, n: String) -> void:
	var b := SocialBox.inst
	var w := Game._player_node(int(SocialBox.m.get("win", 0))) as Player
	if w == null:
		await side_snap(main, n)
		return
	# the loser stands in front of the winner: look from the winner's side, a little to the front, so nobody
	# (and no post) is between the camera and the winner with his belt
	var look := w.global_position + Vector3(0, 1.05, 0)
	var loser := Game._player_node(int(SocialBox.m.get("a", 0)) if int(SocialBox.m.get("win", 0)) != int(SocialBox.m.get("a", 0)) else int(SocialBox.m.get("b", 0)))
	var away := b.xf.basis.z
	if loser:
		away = w.global_position - loser.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else b.xf.basis.z
	var best := Vector3.INF
	for i in 36:
		var turn := deg_to_rad(70.0 + 10.0 * float(i / 2)) * (1.0 if i % 2 == 0 else -1.0)
		var at := look + away.rotated(Vector3.UP, turn) * 3.1 + Vector3(0, 0.6, 0)
		var hall := b.xf.affine_inverse() * at
		if absf(hall.x) > SocialBoxBuild.HALL.x * 0.5 - 1.0 or absf(hall.z) > SocialBoxBuild.HALL.z * 0.5 - 1.0:
			continue
		if not _clear_of_posts(b, at, look):
			continue
		if loser:
			var seg := look - at
			var k := clampf((loser.global_position + Vector3(0, 1.0, 0) - at).dot(seg) / seg.length_squared(), 0.0, 1.0)
			if (at + seg * k).distance_to(loser.global_position + Vector3(0, 1.0, 0)) < 0.8:
				continue
		best = at
		break
	if best.is_finite():
		_cam(main, best, look, 42.0)
	else:
		side_cam(main)
	await _wait(main, 0.1)
	await _snap(main, n)


static func _state() -> String:
	return String(SocialBox.m.get("st", "idle"))


static func _corner_spot(b: SocialBox, side: int) -> Vector3:
	var d := SocialBoxBuild.DECK_HALF + 1.0
	var h := Vector3(-d, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z + d) if side == 0 else Vector3(d, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z - d)
	return b.hall_pt(h)


static func _gym_pics(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var hz := SocialBoxBuild.HALL.z * 0.5
	p.global_position = b.hall_pt(Vector3(-9.0, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z + 2.0))
	await _wait(main, 1.5)
	_cam(main, b.hall_pt(Vector3(9.0, 4.0, hz + 22.0)), b.hall_pt(Vector3(0, 3.0, 0)), 60.0)
	await _snap(main, "gym_01_street")
	_cam(main, b.hall_pt(Vector3(0.0, 1.8, hz + 6.0)), b.hall_pt(Vector3(0, 1.6, 0)), 60.0)
	await _snap(main, "gym_02_door")
	_cam(main, b.hall_pt(Vector3(-11.5, 3.6, hz - 1.2)), b.ring_mid() + Vector3(0, 0.6, 0), 66.0)
	await _snap(main, "gym_03_inside")
	_cam(main, b.hall_pt(Vector3(8.0, 2.6, SocialBoxBuild.RING_Z - 6.4)), b.ring_mid() + Vector3(0, 0.6, 0), 62.0)
	await _snap(main, "gym_04_back")


## Host: wait for the friend, both glove up, the fight runs by itself; pictures from ringside.
static func _host(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var fails := 0
	await _gym_pics(main, p)
	p.global_position = _corner_spot(b, 0)
	await _wait(main, 1.0)
	Game.request("social_box", ["join", 0])
	await _wait(main, 0.5)
	if _state() != "wait":
		print("[box] FAIL host could not glove up: ", _state())
		fails += 1
	var hall := func(h: Vector3) -> Vector3: return b.hall_pt(h)
	var look: Vector3 = b.ring_mid() + Vector3(0, 1.2, 0)
	_cam(main, hall.call(Vector3(-7.4, 2.4, SocialBoxBuild.RING_Z + 5.4)), look, 55.0)
	await _snap(main, "box_01_wait")
	var t0 := Time.get_ticks_msec()
	while _state() == "wait" and Time.get_ticks_msec() - t0 < 900000:
		await _wait(main, 0.5)
	if _state() != "bets":
		print("[box] FAIL the friend never gloved up (state %s)" % _state())
		fails += 1
		print("[box] DONE fails=%d" % fails)
		return
	SocialBox.auto = true
	await _wait(main, 1.0)
	await _snap(main, "box_02_bets")
	var shots := 0
	var seen := {}
	var down_shot := false
	var t1 := Time.get_ticks_msec()
	var next_pic := 3.0
	while _state() != "idle" and Time.get_ticks_msec() - t1 < 260000:
		var st := _state()
		if not seen.has(st + str(SocialBox.m.get("rnd", 1))):
			seen[st + str(SocialBox.m.get("rnd", 1))] = true
			print("[box] host sees %s round %d  stars %d-%d  points %d-%d" % [st, int(SocialBox.m.get("rnd", 1)), int(SocialBox.m.get("ka", 0)), int(SocialBox.m.get("kb", 0)), int(SocialBox.m.get("pa", 0)), int(SocialBox.m.get("pb", 0))])
			if st == "over":
				await _wait(main, 2.2)
				await winner_snap(main, "box_09_winner")
				await _wait(main, 2.0)
				_cam(main, hall.call(Vector3(0.0, 3.0, SocialBoxBuild.RING_Z + 7.0)), look, 58.0)
				await _snap(main, "box_10_ceremony")
			elif st == "break":
				await _snap(main, "box_07_break_r%d" % int(SocialBox.m.get("rnd", 1)))
		if st == "down" and not down_shot:
			down_shot = true
			await _wait(main, 1.0)
			await side_snap(main, "box_08_down_count")
		if st == "fight":
			next_pic -= 0.25
			if next_pic <= 0.0 and shots < 8:
				next_pic = 6.0
				await side_snap(main, "box_%02d_fight_%d" % [3 + mini(shots, 3), shots])
				shots += 1
		await _wait(main, 0.25)
	var win := int(SocialBox.m.get("win", 0)) if _state() == "over" else -2
	if not seen.has("fight1"):
		print("[box] FAIL round 1 never started")
		fails += 1
	if not (seen.has("over3") or seen.has("over2") or seen.has("over1")):
		print("[box] FAIL the fight never ended")
		fails += 1
	print("[box] host: champion '%s' win %d wallet %s" % [SocialBox.champ, win, Defs.money(Game.wallet)])
	await _wait(main, 8.0)
	if _state() != "idle":
		print("[box] FAIL the ring did not empty after the ceremony")
		fails += 1
	# then the friend sells a crate of eggs at the buying door (the friend's tour walks there)
	var friend := 0
	for id: int in Net.players:
		if id != Net.my_id():
			friend = id
	if friend != 0 and ItemsExt.give(friend, "c:egg", 6):
		print("[orders] host gave the friend a crate of 6 eggs")
	var w0 := Game.wallet
	var t2 := Time.get_ticks_msec()
	while Game.wallet == w0 and Time.get_ticks_msec() - t2 < 40000:
		await _wait(main, 0.5)
	if Game.wallet - w0 != 6 * OrdersData.price("egg", "market", Game.day):
		print("[orders] FAIL the friend's sale paid %d" % (Game.wallet - w0))
		fails += 1
	else:
		print("[orders] the friend's eggs sold for %s" % Defs.money(Game.wallet - w0))
	await _wait(main, 3.0)
	# and the host sells a pickup load at the door, gets the receipt, looks at the order board (pictures)
	await OrdersShots._sell(main, p)
	print("[box] DONE fails=%d" % fails)


## Friend: glove up in the blue corner and box; count what arrives from the host.
static func _friend(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var fails := 0
	var t0 := Time.get_ticks_msec()
	while _state() != "wait" and Time.get_ticks_msec() - t0 < 120000:
		await _wait(main, 0.5)
	p.global_position = _corner_spot(b, 1)
	await _wait(main, 1.0)
	Game.request("social_box", ["join", 1])
	t0 = Time.get_ticks_msec()
	while _state() != "bets" and Time.get_ticks_msec() - t0 < 10000:
		await _wait(main, 0.25)
	if _state() != "bets":
		print("[box] FAIL friend could not glove up (state %s)" % _state())
		print("[box] DONE fails=%d" % (fails + 1))
		return
	SocialBox.auto = true
	var in_ring := b.to_ring(p.global_position)
	if absf(in_ring.x) > SocialBoxRules.RING_HALF or absf(in_ring.y) > SocialBoxRules.RING_HALF:
		print("[box] FAIL friend was not put in the ring: ", in_ring)
		fails += 1
	var seen := {}
	var min_stam := 100.0
	var t1 := Time.get_ticks_msec()
	while _state() != "idle" and Time.get_ticks_msec() - t1 < 270000:
		var st := _state()
		var key := st + str(SocialBox.m.get("rnd", 1))
		if not seen.has(key):
			seen[key] = true
			print("[box] friend sees %s round %d  stars %d-%d  points %d-%d" % [st, int(SocialBox.m.get("rnd", 1)), int(SocialBox.m.get("ka", 0)), int(SocialBox.m.get("kb", 0)), int(SocialBox.m.get("pa", 0)), int(SocialBox.m.get("pb", 0))])
		min_stam = minf(min_stam, float(SocialBox.m.get("sb", 100.0)))
		var r := b.to_ring(p.global_position)
		if st == "fight" and (absf(r.x) > SocialBoxRules.RING_HALF + 0.4 or absf(r.y) > SocialBoxRules.RING_HALF + 0.4):
			print("[box] FAIL friend outside the ropes: ", r)
			fails += 1
		await _wait(main, 0.25)
	if not seen.has("fight1"):
		print("[box] FAIL friend never saw round 1")
		fails += 1
	if min_stam >= 99.0:
		print("[box] FAIL friend's stamina never moved")
		fails += 1
	var r2 := b.to_ring(p.global_position)
	if absf(r2.x) < SocialBoxRules.RING_HALF and absf(r2.y) < SocialBoxRules.RING_HALF:
		print("[box] FAIL friend still in the ring after the fight")
		fails += 1
	print("[box] friend: champion '%s', lowest stamina %d" % [SocialBox.champ, int(min_stam)])
	# sell the crate the host hands over, at the stand-in buying door
	var net := OrdersNet.inst
	if net and not net.doors.is_empty():
		var t3 := Time.get_ticks_msec()
		while ItemsExt.held(Net.my_id()).is_empty() and Time.get_ticks_msec() - t3 < 20000:
			await _wait(main, 0.3)
		var d: Vector3 = net.doors[0][1]
		p.global_position = d + Vector3(sin(float(net.doors[0][2])), 0, cos(float(net.doors[0][2]))) * 1.2 + Vector3(0, 0.3, 0)
		await _wait(main, 1.0)
		print("[orders] friend at the door: ", net._door_prompt(p, 0))
		Game.request("orders_sell", [0])
		await _wait(main, 2.0)
		if net._ui._slip == null or not ItemsExt.held(Net.my_id()).is_empty():
			print("[orders] FAIL the friend got no receipt (or still holds the crate)")
			fails += 1
		else:
			print("[orders] the friend got the receipt")
	print("[box] DONE fails=%d" % fails)


## The gym: from the street, at the door, inside, the ring.
static func _gym(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	await _gym_pics(main, p)
	var fails := 0
	# on the new map: the Honest Cut's shopfront, the buying doors, the order board
	if MapPlan.on() and not Settings.cl_yard:
		var bt := MapPlan.anchor("butcher")
		p.global_position = bt * Vector3(-6.0, 0.3, 12.0)
		await _wait(main, 1.0)
		_cam(main, bt * Vector3(-7.0, 3.5, 22.0), bt * Vector3(0, 3.0, 4.0), 62.0)
		await _snap(main, "place_01_honest_cut")
		var net := OrdersNet.inst
		var shown := 0
		for d: Variant in net.doors:
			var at: Vector3 = (d as Array)[1]
			var yaw: float = (d as Array)[2]
			var fwd := Vector3(sin(yaw), 0, cos(yaw))
			if shown >= 3 or not (String((d as Array)[0]) in ["market", "diner", "general", "mill"]):
				continue
			p.global_position = at + fwd * 2.0 + Vector3(0, 0.3, 0)
			await _wait(main, 0.8)
			_cam(main, at + fwd * 8.0 + Vector3(fwd.z * 4.0, 3.0, -fwd.x * 4.0), at + Vector3(0, 1.2, 0), 60.0)
			await _snap(main, "place_%02d_door_%s" % [2 + shown, String((d as Array)[0])])
			shown += 1
		if net.board_pos.is_finite():
			var bp := net.board_pos
			p.global_position = bp + Vector3(0, 0.3, 2.5)
			await _wait(main, 0.8)
			_cam(main, bp + Vector3(3.0, 2.4, 6.0), bp + Vector3(0, 1.3, 0), 60.0)
			await _snap(main, "place_05_order_board")
		else:
			print("[box] FAIL no order board on the new map")
			fails += 1
		print("[box] places: %d buying doors, gym at %s" % [net.doors.size(), str(b.ring_mid())])
	print("[box] DONE fails=%d" % fails)
