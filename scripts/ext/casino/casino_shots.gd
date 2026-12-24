class_name CasinoShots
extends RefCounted
## Pictures and the two-PC check for The Lucky Reindeer (`--shot ext_casino_<mode>`).
##   casino_test    rule checks only            casino_top     the zone from above
##   casino_all     front_night, room, slots_win, table_game, wheel, odds_card
##   casino_host    host: stays up and prints its view of chips + wallet
##   casino_friend  joined friend: walks in, buys chips, spins, cashes out, prints its view


static func _line(tag: String) -> String:
	var me := Net.player_name(Net.my_id())
	return "[casino] %s: me=%s chips=%d wallet=%d players=%s machines=%s" % [tag, me, CasinoExt.chips_of(me), Game.wallet, JSON.stringify(CasinoExt.players), JSON.stringify(CasinoExt.machines)]


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "casino_test":
		var fails := CasinoExt.selftest()
		if fails.is_empty():
			print("[casino] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[casino] SELFTEST FAIL: ", f)
		tree.quit()
		return
	var hall := main.world.get_node_or_null("CasinoHall") as CasinoHall
	if hall == null:
		print("[casino] ERROR no CasinoHall in the world")
		tree.quit()
		return
	var gy := hall.gy
	var inside := Vector3(326, gy + 0.3, 281)
	if mode == "casino_host":
		# stay up until a friend has joined and left again (at most 5 minutes)
		var last := ""
		var seen_friend := false
		for i in 600:
			var l := _line("host view")
			if l != last:
				print(l)
				last = l
			if Net.players.size() > 1:
				seen_friend = true
			elif seen_friend:
				break
			await tree.create_timer(0.5).timeout
		print(_line("host final"))
		tree.quit()
		return
	if mode == "casino_friend":
		player.global_position = _w(inside)
		await tree.create_timer(2.5).timeout
		print(_line("friend start"))
		Game.request("casino_buy", [10])
		await tree.create_timer(1.5).timeout
		print(_line("friend bought"))
		Game.request("casino_spin", [0, 2])
		await tree.create_timer(3.6).timeout
		print(_line("friend spun"))
		Game.request("casino_spin", [CasinoRules.WHEEL_ID, 1])
		await tree.create_timer(5.8).timeout
		print(_line("friend wheel"))
		var c := CasinoExt.chips_of(Net.player_name(Net.my_id()))
		if c > 0:
			Game.request("casino_cash", [c])
		await tree.create_timer(1.5).timeout
		print(_line("friend final"))
		tree.quit()
		return
	var cam := Camera3D.new()
	cam.fov = 60
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	if mode == "casino_top":
		Game.minutes = 12.0 * 60.0
		player.global_position = _w(inside)
		cam.global_position = _w(Vector3(320, 120, 280))
		cam.look_at(_w(Vector3(320, 0, 279.9)), MapPlan.dir_from_today("casino", Vector3(0, 0, -1)))
		await tree.create_timer(3.0).timeout
		main._save_shot("top")
		tree.quit()
		return
	# casino_all
	Game.minutes = 21.0 * 60.0
	player.global_position = _w(inside + Vector3(0, 0, 8))
	cam.global_position = _w(Vector3(319.5, gy + 1.9, 299.0))
	cam.look_at(_w(Vector3(326, gy + 3.3, 286)))
	await tree.create_timer(3.5).timeout
	main._save_shot("front_night")
	print("[perf] casino front: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	player.global_position = _w(inside)
	cam.global_position = _w(Vector3(317.6, gy + 2.7, 285.3))
	cam.look_at(_w(Vector3(330.5, gy + 1.3, 273.0)))
	await tree.create_timer(2.5).timeout
	main._save_shot("room")
	print("[perf] casino room: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	# slot win, seen over the player's shoulder with the panel open
	player.global_position = _w(Vector3(CasinoHall.SLOT_POS[0].x - 1.2, gy + 0.3, CasinoHall.SLOT_POS[0].y))
	cam.global_position = _w(Vector3(CasinoHall.SLOT_POS[0].x - 3.4, gy + 2.0, CasinoHall.SLOT_POS[0].y + 1.2))
	cam.look_at(_w(Vector3(CasinoHall.SLOT_POS[0].x, gy + 1.5, CasinoHall.SLOT_POS[0].y)))
	await tree.create_timer(0.6).timeout
	Game.request("casino_buy", [25])
	await tree.create_timer(0.3).timeout
	var o := CasinoPanel.open(hall, 0)
	await tree.create_timer(0.5).timeout
	o.bet = 2
	CasinoExt.force = [9, 2, 7]
	o.spin()
	await tree.create_timer(1.4).timeout
	main._save_shot("slots_spinning")
	await tree.create_timer(1.8).timeout
	main._save_shot("slots_win")
	print(_line("after slot win"))
	o._shut()
	await tree.create_timer(0.3).timeout
	# the wheel
	player.global_position = _w(Vector3(CasinoHall.WHEEL_POS.x, gy + 0.3, 273.6))
	cam.global_position = _w(Vector3(CasinoHall.WHEEL_POS.x - 1.4, gy + 2.1, 278.6))
	cam.look_at(_w(Vector3(CasinoHall.WHEEL_POS.x, gy + 2.0, CasinoHall.WHEEL_POS.y)))
	o = CasinoPanel.open(hall, CasinoRules.WHEEL_ID)
	await tree.create_timer(0.4).timeout
	o.bet = 1
	CasinoExt.force = [12]
	o.spin()
	await tree.create_timer(2.0).timeout
	main._save_shot("wheel_spinning")
	await tree.create_timer(3.4).timeout
	main._save_shot("table_game")
	print(_line("after wheel"))
	o._shut()
	await tree.create_timer(0.4).timeout
	main._save_shot("wheel")
	# the odds card at the counter
	player.global_position = _w(Vector3(CasinoHall.COUNTER_POS.x, gy + 0.3, 274.2))
	cam.global_position = _w(Vector3(CasinoHall.COUNTER_POS.x + 1.5, gy + 2.0, 278.0))
	cam.look_at(_w(Vector3(CasinoHall.COUNTER_POS.x - 0.5, gy + 1.4, 271.5)))
	o = CasinoPanel.open(hall, -1)
	await tree.create_timer(0.5).timeout
	o.toggle_odds()
	await tree.create_timer(0.6).timeout
	main._save_shot("odds_card")
	o.cash_all()
	await tree.create_timer(0.6).timeout
	print(_line("after cash out"))
	o._shut()
	await tree.create_timer(0.3).timeout
	main._save_shot("counter")
	tree.quit()


## --- rh1 seat --- a point written in today's numbers (y from the hall floor when re-housed), in the world.
static func _w(v: Vector3) -> Vector3:
	return MapPlan.from_today("casino", v)
