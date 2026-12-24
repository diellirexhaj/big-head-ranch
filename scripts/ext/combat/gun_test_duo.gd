class_name GunTestDuo
extends RefCounted
## `--shot ext_combat_guns_duo` on a host AND a joined friend (combat seat). The host holds the revolver
## before the friend joins (the friend must see it: late join). The friend takes the pump, fires once to
## the side (the host must stay standing), once at the host (the host must tumble), and both see each
## other's shots. Then both ring the range bell and race a round on two lanes; both PCs print the board.
## Lines start with "[guns] DUO"; FAIL marks a failed check, "DUO <WHO> PASS" a clean run.


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func _other(tree: SceneTree, p: Player) -> Player:
	for n in tree.get_nodes_in_group("players"):
		var o := n as Player
		if o and o != p and Net.players.has(o.peer_id):
			return o
	return null


static func run(main: Node, p: Player, gn: GunNet) -> void:
	var tree: SceneTree = main.get_tree()
	var host := multiplayer_is_server(tree)
	var who := "HOST" if host else "FRIEND"
	var bad := 0
	var spot := GunRange.w(GunRange.ORIGIN.x, 0.3, GunRange.ORIGIN.z - 7.0)   # --- rh2 seat --- on either map
	if host:
		for id: String in ["g_revolver", "g_pump", "g_lever"]:
			Game.inventory[id] = 1
		for am: String in GunDefs.AMMO_LIST:
			Game.inventory[am] = 200
		Game._mark("econ")
		CombatExt.held["1"] = "g_revolver"
		Game.ext_sync("combat")
		p.global_position = spot
	var other: Player = null
	var t0 := _now()
	while other == null and _now() - t0 < 160.0:
		other = _other(tree, p)
		await tree.create_timer(0.25).timeout
	if other == null:
		print("[guns] DUO FAIL: nobody joined")
		return
	await tree.create_timer(2.0).timeout
	if not host:
		# late join: the host's revolver is in the host's hand on this PC too
		var seen := CombatExt.held_by(other.peer_id) == "g_revolver" and gn.model_of(other) != null
		print("[guns] DUO friend joined late and sees the host holding the revolver %s" % ("OK" if seen else "FAIL"))
		bad += 0 if seen else 1
		# take the pump and load it
		p.global_position = spot + Vector3(5.0, 0.0, 0.0)
		p.velocity = Vector3.ZERO
		Game.request("combat_hold", [CombatGear.index_of("g_pump")])
		for i in 40:
			await tree.create_timer(0.1).timeout
			if gn.gun_shown(p) == "g_pump":
				break
		gn.try_reload()
		await tree.create_timer(4.2).timeout
		print("[guns] DUO friend loaded the pump: %d shells %s" % [gn.shown_loaded("g_pump"), "OK" if gn.shown_loaded("g_pump") == 6 else "FAIL"])
		# 1) a shot past the host: must not knock it over
		gn.test_aim = 1
		gn.test_point = other.global_position + Vector3(0, 1.2, 4.5)
		_face(p, gn.test_point)
		await tree.create_timer(0.6).timeout
		var fired := gn.try_fire()
		print("[guns] DUO friend fired past the host %s" % ("OK" if fired else "FAIL"))
		await tree.create_timer(2.5).timeout
		print("[guns] DUO a miss leaves the host standing %s" % ("OK" if other.state == "walk" else "FAIL"))
		bad += 0 if other.state == "walk" else 1
		# 2) a shot at the host: it tumbles (seen here too)
		gn.test_point = other.global_position + Vector3(0, 1.1, 0)
		_face(p, gn.test_point)
		await tree.create_timer(0.6).timeout
		gn.try_fire()
		var down := false
		for i in 50:
			await tree.create_timer(0.1).timeout
			if other.state == "ragdoll":
				down = true
				break
		print("[guns] DUO friend saw the host tumble after the hit %s" % ("OK" if down else "FAIL"))
		bad += 0 if down else 1
		gn.test_aim = 0
	else:
		var shots0 := gn.stats_shots
		var waited := 0.0
		while gn.stats_shots == shots0 and waited < 60.0:
			await tree.create_timer(0.1).timeout
			waited += 0.1
		var seen_shot := gn.stats_shots > shots0
		await tree.create_timer(1.2).timeout
		var stood := p.state == "walk"
		print("[guns] DUO host checked the friend's first shot (%s) and stayed standing %s" % [seen_shot, "OK" if seen_shot and stood else "FAIL"])
		bad += 0 if seen_shot and stood else 1
		var down2 := false
		for i in 120:
			await tree.create_timer(0.1).timeout
			if p.state == "ragdoll":
				down2 = true
				break
		print("[guns] DUO host was knocked over by the friend's hit %s (shots checked %d, refused %d)" % ["OK" if down2 else "FAIL", gn.stats_shots, gn.stats_refused])
		bad += 0 if down2 else 1
		for i in 120:
			await tree.create_timer(0.1).timeout
			if p.state == "walk":
				break
	# 3) both race a range round (the friend rings while the host's countdown runs)
	await tree.create_timer(6.0 if host else 7.0).timeout
	var rg: GunRange = p.get_tree().get_first_node_in_group("world").get_node_or_null("GunRange")
	Game.request("combat_hold", [CombatGear.index_of("g_lever")])
	await tree.create_timer(0.6).timeout
	gn.try_reload()
	await tree.create_timer(4.0).timeout
	var lane_guess := 0 if host else 1
	p.global_position = GunRange.w(GunRange.lane_x(lane_guess), 0.3, GunRange.ORIGIN.z - 0.4)   # --- rh2 seat ---
	p.velocity = Vector3.ZERO
	await tree.create_timer(0.4).timeout
	if not host:
		await tree.create_timer(1.0).timeout
	Game.request("combat_range", [0])
	await tree.create_timer(0.6).timeout
	var r := rg.round_of(p.peer_id)
	print("[guns] DUO %s has a lane: %s" % [who, "OK lane %d" % int(r.lane) if not r.is_empty() else "FAIL"])
	if r.is_empty():
		bad += 1
	else:
		var lane := int(r.lane)
		gn.test_aim = 1
		while not rg.round_of(p.peer_id).is_empty():
			var aim := Vector3.INF
			for i in 3:
				var piv: Node3D = rg._pops[lane][i]
				if piv.rotation.x < 0.2 and float(rg.round_of(p.peer_id).get("t", -1.0)) > 0.0:
					aim = piv.global_position + Vector3(0, 1.05, 0)
					break
			if aim.is_finite():
				gn.test_point = aim
				_face(p, aim)
				await tree.create_timer(0.12).timeout
				if gn.shown_loaded("g_lever") <= 0:
					gn.try_reload()
					await tree.create_timer(3.6).timeout
				gn.try_fire()
			await tree.create_timer(0.8).timeout
		gn.test_aim = 0
	await tree.create_timer(3.0).timeout
	print("[guns] DUO %s sees the range board: %s" % [who, str(CombatExt.range_best)])
	print("[guns] DUO %s %s (shots seen from the other PC: %d)" % [who, "PASS" if bad == 0 else "FAIL", gn.stats_seen])
	await tree.create_timer(4.0).timeout


static func multiplayer_is_server(tree: SceneTree) -> bool:
	return tree.get_multiplayer().is_server()


static func _face(p: Player, at: Vector3) -> void:
	var d := at - p.global_position
	p._yaw = atan2(-d.x, -d.z)
	p._facing = p._yaw
	p.rotation.y = p._yaw
