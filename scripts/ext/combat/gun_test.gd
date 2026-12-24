class_name GunTest
extends RefCounted
## `--shot ext_combat_guns...` (combat seat): the gun tour with pictures in shots/feat/guns_*.png.
##   ext_combat_guns        on one PC (host): the rack and the shop tabs, every gun held by three bodies
##                          (idle, aiming, firing, reloading), real shots with the HUD (host checks,
##                          ammo, reload), a range round, the bear with a rifle, a shot in town, night
##   ext_combat_guns_hold   only the "every gun in three pairs of hands" pictures
##   ext_combat_guns_duo    host + a joined friend (run both): shots, hits and knock-overs, range
##                          scores and the held gun seen from the other PC (late join)
## Lines start with "[guns]"; a failed check prints FAIL.

const BODIES := [
	{"char": "farmer", "body": 0, "frame": "m", "skin": "#e0ac8a", "shirt": "#c0392b", "pants": "#3d6fb6", "hat": "cap"},
	{"char": "king", "body": 2, "frame": "m", "skin": "#8d5a3b", "shirt": "#3f6b4a", "pants": "#5d4037", "hat": "none", "facial": "beard_full"},
	{"char": "punk", "body": 1, "frame": "f", "skin": "#f1c6a5", "shirt": "#2b3a8c", "pants": "#2e2118", "hat": "beanie", "hair": "long"},
]

static var fails := 0


static func _ok(cond: bool, what: String) -> void:
	print("[guns] %s %s" % [what, "OK" if cond else "FAIL"])
	if not cond:
		fails += 1


static func _shot(main: Node, n: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots/feat")
	var img: Image = main.get_viewport().get_texture().get_image()
	img.save_png("res://shots/feat/guns_%s.png" % n)
	print("[shot] saved guns_", n)


static func _wait(tree: SceneTree, s: float) -> void:
	await tree.create_timer(s).timeout


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	await tree.process_frame
	fails = 0
	var p := player as Player
	var w: Node3D = tree.get_first_node_in_group("world")
	var gn: GunNet = w.get_node_or_null("GunNet") if w else null
	if gn == null or p == null:
		print("[guns] FAIL: no GunNet / player")
		tree.quit()
		return
	if mode.begins_with("combat_guns_duo"):
		await GunTestDuo.run(main, p, gn)
		tree.quit()
		return
	# the ranch owns every gun and plenty of ammo
	for id: String in GunDefs.LIST:
		Game.inventory[id] = 1
	for am: String in GunDefs.AMMO_LIST:
		Game.inventory[am] = 200
	Game.wallet = 500000
	Game._mark("econ")
	Game.minutes = 12.0 * 60.0
	if mode == "combat_guns_lane":
		# one picture down lane 2 (before/after pairs), then the range's draw calls seen from the ranch yard
		var tag := OS.get_environment("BHR_TAG")
		var rg0: Node3D = w.get_node_or_null("GunRange")
		var cam1 := Camera3D.new()
		w.add_child(cam1)
		main._attach_fx(cam1)
		cam1.fov = 60
		cam1.global_position = GunRange.w(GunRange.lane_x(1) + 1.0, 1.65, GunRange.ORIGIN.z - 1.2)   # --- rh2 seat --- on either map
		cam1.look_at(GunRange.w(GunRange.lane_x(1), 1.0, GunRange.ORIGIN.z + 16.0))
		cam1.current = true
		Game.minutes = 13.0 * 60.0
		await _wait(tree, 1.5)
		_shot(main, "lane_view_" + (tag if tag != "" else "now"))
		cam1.current = false
		p.global_position = Vector3(RanchSpots.SPAWN.x, MapBuilder.height(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z) + 0.3, RanchSpots.SPAWN.z)
		var shop0: Node3D = w.get_node_or_null("CombatShop")
		var sums := [0, 0]
		for h in 4:
			p._yaw = float(h) * PI * 0.5
			p._pitch = -0.1
			var counts := []
			for hide in [false, true]:
				rg0.visible = not hide
				await _wait(tree, 0.6)
				var n := 0
				for f in 10:
					await tree.process_frame
					n += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				counts.append(n / 10)
			rg0.visible = true
			sums[0] += int(counts[0]) - int(counts[1])
			print("[guns] ranch heading %d: %d draw calls, %d without the range -> the range adds %d" % [h, counts[0], counts[1], int(counts[0]) - int(counts[1])])
		# the shop with its rack (the whole building, for comparison)
		p._yaw = 0.0
		for h in 4:
			p._yaw = float(h) * PI * 0.5
			var c2 := []
			for hide in [false, true]:
				shop0.visible = not hide
				await _wait(tree, 0.6)
				var n2 := 0
				for f in 10:
					await tree.process_frame
					n2 += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				c2.append(n2 / 10)
			shop0.visible = true
			sums[1] += int(c2[0]) - int(c2[1])
		print("[guns] %s: from the ranch yard the range adds %.1f draw calls on average over 4 headings, the shop (with the rack) %.1f" % [tag, sums[0] / 4.0, sums[1] / 4.0])
		tree.quit()
		return
	if mode == "combat_guns_idle":
		# nobody holds a gun: nothing of the gun seat may run per picture or per physics tick
		await _wait(tree, 3.0)
		var busy: Array = []
		for n in [w.get_node_or_null("GunNet"), w.get_node_or_null("GunFx"), w.get_node_or_null("GunRange")] + (gn.get_children() as Array):
			if n and ((n as Node).is_processing() or (n as Node).is_physics_processing()):
				busy.append(String((n as Node).name))
		var poses := 0
		for pl in tree.get_nodes_in_group("players"):
			var pp := pl as Player
			if pp and pp.rig and pp.rig.human and pp.rig.human.hold_pose != null:
				poses += 1
		_ok(busy.is_empty() and poses == 0 and not GunNet.in_hand(p), "with no gun held nothing of the gun seat runs per picture or tick (busy: %s, hold poses: %d)" % [str(busy), poses])
		# one gun out and back: it wakes up, then sleeps again
		await _hold(tree, p, "g_pistol")
		await _wait(tree, 0.5)
		var woke := gn.is_processing()
		CombatExt.held.erase(str(p.peer_id))
		Game.ext_sync("combat")
		await _wait(tree, 1.5)
		_ok(woke and not gn.is_processing() and not w.get_node("GunFx").is_processing(), "a gun taken out wakes the gun node (%s), put away it sleeps again (%s)" % [woke, not gn.is_processing()])
		print("[guns] DONE fails=%d" % fails)
		tree.quit()
		return
	if mode == "combat_guns_bear" or mode == "combat_guns_rack" or mode == "combat_guns_range":
		if mode == "combat_guns_range":
			await _range_test(tree, main, w, gn, p)
		elif mode == "combat_guns_bear":
			await _bear_test(tree, main, w, gn, p)
		else:
			var cam0 := Camera3D.new()
			w.add_child(cam0)
			main._attach_fx(cam0)
			cam0.current = true
			await _shop_pictures(tree, main, w, cam0, p)
		print("[guns] DONE fails=%d" % fails)
		tree.quit()
		return
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	await _hold_pictures(tree, main, w, cam, mode == "combat_guns_hold")
	if mode == "combat_guns_hold":
		print("[guns] DONE fails=%d" % fails)
		tree.quit()
		return
	await _shop_pictures(tree, main, w, cam, p)
	cam.current = false
	await _shoot_tests(tree, main, w, gn, p)
	await _range_test(tree, main, w, gn, p)
	await _bear_test(tree, main, w, gn, p)
	await _town_test(tree, main, w, gn, p)
	print("[guns] DONE fails=%d shots=%d refused=%d" % [fails, gn.stats_shots, gn.stats_refused])
	tree.quit()


# ======================================================================== every gun, three bodies
## Three standing people (not players: just bodies with the same pose code) hold each gun: lowered,
## aiming, firing (kick + flash) and in the middle of a reload.
static func _hold_pictures(tree: SceneTree, main: Node, w: Node3D, cam: Camera3D, all_states: bool) -> void:
	var base := GunRange.w(GunRange.ORIGIN.x, 0.0, GunRange.ORIGIN.z + 6.5)   # --- rh2 seat ---
	var holders: Array[Node3D] = []
	var rigs: Array[CharacterRig] = []
	for i in BODIES.size():
		var h := Node3D.new()
		w.add_child(h)
		h.global_position = base + Vector3((float(i) - 1.0) * 1.35, 0.0, 0.0)
		h.rotation.y = 0.55      # three-quarter view: they look a little right of the camera
		var r := CharacterRig.new()
		r.rotation.y = PI
		h.add_child(r)
		r.build(BODIES[i])
		holders.append(h)
		rigs.append(r)
	var fx: GunFx = w.get_node_or_null("GunFx")
	var vel := [Vector3.ZERO]      # how fast they walk on the spot (forward = +Z of the model)
	var animate := func(dt: float) -> void:
		for r: CharacterRig in rigs:
			r.animate(dt, vel[0], true, "walk")
	var done := false
	var pump := func() -> void:
		while not done:
			animate.call(tree.root.get_process_delta_time())
			await tree.process_frame
			if done or not is_instance_valid(rigs[0]):
				return
	pump.call()
	cam.global_position = base + Vector3(2.7, 1.55, -3.6)
	cam.look_at(base + Vector3(0.0, 1.05, 0.0))
	for gun: String in GunDefs.LIST:
		var poses: Array[GunPose] = []
		var models: Array[Node3D] = []
		for r: CharacterRig in rigs:
			var m := GunModels.model(gun)
			r.wrists[1].add_child(m)
			var pose := GunPose.make(r.human, m, gun)
			m.transform = pose.seat_transform()
			r.human.set_grip(1, 1.0, m.transform)
			r.human.hold_pose = pose
			poses.append(pose)
			models.append(m)
		await _wait(tree, 0.7)
		var ok := true
		for i in rigs.size():
			ok = _hands_on(rigs[i], poses[i], models[i], false) and ok
		_ok(ok, "%s lowered: the right fist is on the grip%s for all three bodies" % [gun, " and the left on the fore-end" if GunDefs.long_gun(gun) else ""])
		_shot(main, "hold_%s_1_idle" % gun.substr(2))
		for pose in poses:
			pose.aiming = true
			pose.pitch = 0.05
		await _wait(tree, 0.6)
		ok = true
		for i in rigs.size():
			ok = _hands_on(rigs[i], poses[i], models[i], true) and ok
		_ok(ok, "%s aimed: both fists on the gun for all three bodies" % gun)
		_shot(main, "hold_%s_2_aim" % gun.substr(2))
		# a close look at the hands: the middle one, and for the pistols every body
		var keep := cam.global_transform
		var who: Array = [1, 0, 2] if not GunDefs.long_gun(gun) else [1]
		for wi: int in who:
			var mid: Node3D = holders[wi]
			cam.global_position = mid.global_position + mid.global_basis * Vector3(0.75, 1.5, -1.05)
			cam.look_at(mid.global_position + mid.global_basis * Vector3(0.0, 1.3, -0.4))
			await tree.process_frame
			await tree.process_frame
			_shot(main, "hold_%s_2_aim_close%s" % [gun.substr(2), "" if wi == 1 else "_" + String(BODIES[wi].char)])
		cam.global_transform = keep
		# walking and running with it (lowered)
		if gun in ["g_lever", "g_revolver", "g_pump"]:
			for pose in poses:
				pose.aiming = false
			for pace: Array in [["walk", 4.2], ["run", 7.2]]:
				vel[0] = Vector3(0, 0, float(pace[1]))
				await _wait(tree, 1.1)
				ok = true
				for i in rigs.size():
					ok = _hands_on(rigs[i], poses[i], models[i], false) and ok
				_ok(ok, "%s while %sning: the hands stay on the gun for all three bodies" % [gun, String(pace[0]).trim_suffix("n") if pace[0] == "run" else String(pace[0])])
				_shot(main, "hold_%s_5_%s" % [gun.substr(2), pace[0]])
				await _wait(tree, 0.21)
				_shot(main, "hold_%s_5_%s_b" % [gun.substr(2), pace[0]])
			vel[0] = Vector3.ZERO
			await _wait(tree, 0.5)
			for pose in poses:
				pose.aiming = true
		if all_states or gun in ["g_revolver", "g_lever", "g_pump", "g_scoped"]:
			for i in poses.size():
				poses[i].kick()
				if fx:
					var mz := GunModels.muzzle(models[i])
					fx.flash(mz.global_position, -mz.global_basis.z, GunDefs.stats(gun).pellets > 1)
			await tree.process_frame
			await tree.process_frame
			_shot(main, "hold_%s_3_fire" % gun.substr(2))
			await _wait(tree, 0.5)
			for pose in poses:
				pose.aiming = false
				pose.start_reload(1.6, 3 if bool(GunDefs.stats(gun).per_round) else 1)
			await _wait(tree, 0.62)
			_shot(main, "hold_%s_4_reload" % gun.substr(2))
			await _wait(tree, 1.2)
		for i in rigs.size():
			rigs[i].human.hold_pose = null
			models[i].queue_free()
		await _wait(tree, 0.15)
	# night: the revolver and the flare pistol by lamp light
	Game.minutes = 21.5 * 60.0
	await _wait(tree, 0.4)
	for r: CharacterRig in rigs:
		var m2 := GunModels.model("g_revolver")
		r.wrists[1].add_child(m2)
		var pose2 := GunPose.make(r.human, m2, "g_revolver")
		m2.transform = pose2.seat_transform()
		r.human.set_grip(1, 1.0, m2.transform)
		r.human.hold_pose = pose2
		pose2.aiming = true
		pose2.pitch = 0.1
	await _wait(tree, 0.7)
	for r: CharacterRig in rigs:
		var pz: GunPose = r.human.hold_pose
		pz.kick()
		if fx:
			var mz2 := GunModels.muzzle(pz.gun)
			fx.flash(mz2.global_position, -mz2.global_basis.z, true)
	await tree.process_frame
	await tree.process_frame
	_shot(main, "hold_night_revolver_fire")
	Game.minutes = 12.0 * 60.0
	done = true
	for h in holders:
		h.queue_free()
	await _wait(tree, 0.2)


## Is the right fist round the grip (and the left round the fore-end when both hands should hold it)?
static func _hands_on(r: CharacterRig, pose: GunPose, m: Node3D, aimed: bool) -> bool:
	if r.human == null or r.human.skel == null:
		return false
	var two := pose.long or aimed
	var grip := m.global_position
	var lh := (r.human.attach["hand_l"] as Node3D).global_position
	var fore := m.global_transform * pose._fore
	# the left wrist sits a palm's length from the fist centre
	var ok := two == false or lh.distance_to(fore) < 0.16
	var sk := r.human.skel
	var want_l := sk.global_transform * pose._hl.origin
	var want_r := sk.global_transform * pose._hr.origin
	print("[guns]   %s: L hand %.2f from fore (wanted %.2f from fore), R hand %.2f from grip (wanted %.2f from it) two=%s" % [r.human.model_id, lh.distance_to(fore), want_l.distance_to(fore), (r.human.attach["hand_r"] as Node3D).global_position.distance_to(grip), want_r.distance_to(grip), pose._two])
	var rh := (r.human.attach["hand_r"] as Node3D).global_position
	if rh.distance_to(grip) > 0.16:
		print("[guns]   %s: the right wrist is %.2f m from the grip" % [r.human.model_id, rh.distance_to(grip)])
		ok = false
	return ok


# ======================================================================== the shop
static func _shop_pictures(tree: SceneTree, main: Node, w: Node3D, cam: Camera3D, p: Player) -> void:
	var shop: Node3D = w.get_node_or_null("CombatShop")
	if shop == null:
		_ok(false, "the shop is there")
		return
	p.global_position = shop.to_global(Vector3(-2.0, 0.3, 2.5))
	cam.fov = 58
	cam.global_position = shop.to_global(Vector3(1.85, 1.62, -0.35))
	cam.look_at(shop.to_global(Vector3(CombatShop.W * 0.5, 1.4, -0.45)))
	await _wait(tree, 0.8)
	_shot(main, "rack")
	cam.fov = 45
	cam.global_position = shop.to_global(Vector3(2.9, 1.6, -0.7))
	cam.look_at(shop.to_global(Vector3(CombatShop.W * 0.5, 1.75, -0.9)))
	await _wait(tree, 0.4)
	_shot(main, "rack_close")
	cam.fov = 55
	cam.global_position = shop.to_global(Vector3(-1.5, 1.8, 2.8))
	cam.look_at(shop.to_global(Vector3(CombatShop.W * 0.5, 1.3, -0.6)))
	await _wait(tree, 0.4)
	_shot(main, "rack_wide")
	Game.inventory.erase("g_scoped")
	Game.inventory.erase("g_rocket")
	Game._mark("econ")
	for tab: String in ["guns", "ammo"]:
		var pn := CombatPanel.open(tree, "g_lever" if tab == "guns" else "", tab)
		await _wait(tree, 0.5)
		_shot(main, "panel_" + tab)
		pn.close()
		await _wait(tree, 0.2)
	# buying through the panel's request: the scoped rifle and a box of rifle rounds
	var w0 := Game.wallet
	Game.request("combat_buy", [CombatGear.index_of("g_scoped")])
	var r0 := GunDefs.stock("am_rifle")
	Game.request("combat_ammo", [GunDefs.ammo_index("am_rifle")])
	await _wait(tree, 0.2)
	_ok(GunDefs.owned("g_scoped") and Game.wallet == w0 - int(GunDefs.stats("g_scoped").price) - int(GunDefs.AMMO.am_rifle.price), "buying a gun and a box of rounds at the shop")
	_ok(GunDefs.stock("am_rifle") == r0 + int(GunDefs.AMMO.am_rifle.box), "the box went into the ranch storage")
	Game.inventory["g_rocket"] = 1


# ======================================================================== real shots
static func _hold(tree: SceneTree, p: Player, gun: String) -> void:
	CombatExt.held[str(p.peer_id)] = gun
	Game.ext_sync("combat")
	for i in 30:
		await tree.create_timer(0.1).timeout
		if GunNet.inst and GunNet.inst.model_of(p) != null and GunNet.inst.gun_shown(p) == gun:
			break


static func _face(p: Player, at: Vector3) -> void:
	var d := at - p.global_position
	p._yaw = atan2(-d.x, -d.z)
	p._facing = p._yaw
	p.rotation.y = p._yaw
	var h := Vector2(d.x, d.z).length()
	p._pitch = clampf(atan2(at.y - (p.global_position.y + 1.55), h) - 0.12, -1.0, 1.0)


static func _shoot_tests(tree: SceneTree, main: Node, w: Node3D, gn: GunNet, p: Player) -> void:
	var stand := GunRange.w(GunRange.lane_x(1), 0.2, GunRange.ORIGIN.z - 1.0)   # --- rh2 seat ---
	p.global_position = stand
	p.velocity = Vector3.ZERO
	await _hold(tree, p, "g_revolver")
	_ok(gn.gun_shown(p) == "g_revolver" and gn.model_of(p) != null, "the revolver is in the hand")
	var tgt := GunRange.w(GunRange.lane_x(1), 1.5, GunRange.ORIGIN.z + 16.0)
	_face(p, tgt)
	gn.test_point = tgt
	gn.test_aim = 1
	await _wait(tree, 0.6)
	_ok(gn.shown_loaded("g_revolver") == 0, "a new gun starts empty")
	gn.try_reload()
	await _wait(tree, float(GunDefs.stats("g_revolver").reload) + 0.6)
	_ok(gn.shown_loaded("g_revolver") == 6, "R loads six rounds (%d)" % gn.shown_loaded("g_revolver"))
	var stock0 := GunDefs.stock("am_pistol")
	var shots0 := gn.stats_shots
	_shot(main, "aim_revolver_hud")
	gn.try_fire()
	await tree.process_frame
	await tree.process_frame
	_shot(main, "fire_revolver_hud")
	await _wait(tree, 0.1)
	_ok(not gn.try_fire(), "a second shot straight away is too fast for the revolver (the click is kept and fires when the hammer is back)")
	await _wait(tree, 0.5)
	gn.try_fire()
	await _wait(tree, 0.5)
	_ok(gn.stats_shots == shots0 + 3 and GunDefs.stock("am_pistol") == stock0 - 3 and gn.shown_loaded("g_revolver") == 3, "three shots (one of them the kept click): the host took three rounds from the storage, three left in the gun")
	# the scoped rifle: the scope picture
	await _hold(tree, p, "g_scoped")
	gn.try_reload()
	await _wait(tree, float(GunDefs.stats("g_scoped").reload) + 0.6)
	gn.test_point = GunRange.w(GunRange.lane_x(1), 1.0, GunRange.ORIGIN.z + 28.0)
	_face(p, gn.test_point)
	await _wait(tree, 0.6)
	_shot(main, "aim_scoped_scope")
	gn.test_aim = 0
	# the pump: hip fire, lots of pellets
	await _hold(tree, p, "g_pump")
	gn.try_reload()
	await _wait(tree, 1.0)
	_shot(main, "pump_reloading")
	await _wait(tree, 3.0)
	gn.test_aim = 1
	gn.test_point = GunRange.w(GunRange.lane_x(1) - 0.6, 1.0, GunRange.ORIGIN.z + 12.5)
	_face(p, gn.test_point)
	await _wait(tree, 0.5)
	gn.try_fire()
	await tree.process_frame
	_shot(main, "fire_pump_pellets")
	await _wait(tree, 1.0)
	_shot(main, "fire_pump_after")
	gn.test_aim = 0
	# third person with the gun lowered, walking cam
	await _hold(tree, p, "g_lever")
	await _wait(tree, 0.6)
	_shot(main, "lever_out_tp")


# ======================================================================== the range
static func _range_test(tree: SceneTree, main: Node, w: Node3D, gn: GunNet, p: Player) -> void:
	var rg: GunRange = w.get_node_or_null("GunRange")
	if rg == null:
		_ok(false, "the range is there")
		return
	await _hold(tree, p, "g_lever")
	gn.try_reload()
	await _wait(tree, 4.0)
	p.global_position = GunRange.w(GunRange.lane_x(0) + 0.6, 0.3, GunRange.ORIGIN.z - 0.2)   # --- rh2 seat ---
	await _wait(tree, 0.3)
	Game.request("combat_range", [0])
	await _wait(tree, 0.3)
	var r := rg.round_of(p.peer_id)
	_ok(not r.is_empty(), "ringing the bell starts a round")
	if r.is_empty():
		return
	var lane := int(r.lane)
	await _wait(tree, GunRange.COUNTDOWN + 0.2)
	gn.test_aim = 1
	var pic := false
	var t0 := Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - t0 < 22.0:
		var rr := rg.round_of(p.peer_id)
		if rr.is_empty():
			break
		# aim at a board that is up, else a bottle
		var aim := Vector3.INF
		for i in 3:
			var piv: Node3D = rg._pops[lane][i]
			if piv.rotation.x < 0.2:
				aim = piv.global_position + Vector3(0, 1.05, 0)
				break
		if not aim.is_finite():
			for b: Node3D in rg._bottles[lane]:
				if b.visible:
					aim = b.global_position + Vector3(0, 0.12, 0)
					break
		if aim.is_finite():
			gn.test_point = aim
			_face(p, aim)
			await _wait(tree, 0.12)
			if gn.shown_loaded("g_lever") <= 0:
				gn.try_reload()
				await _wait(tree, 2.5)
			gn.try_fire()
			if not pic and int(rr.score) > 0:
				pic = true
				await tree.process_frame
				_shot(main, "range_in_play")
		await _wait(tree, 0.8)
	var rr2 := rg.round_of(p.peer_id)
	_ok(not rr2.is_empty() and int(rr2.score) > 0, "the range round scores (%d)" % int(rr2.get("score", 0)))
	gn.test_aim = 0
	# a wide picture of the lanes
	var cam := Camera3D.new()
	w.add_child(cam)
	main._attach_fx(cam)
	cam.fov = 50
	cam.global_position = GunRange.w(GunRange.ORIGIN.x + 13.0, 3.6, GunRange.ORIGIN.z + 21.0)   # --- rh2 seat ---
	cam.look_at(GunRange.w(GunRange.ORIGIN.x - 1.5, 1.0, GunRange.ORIGIN.z + 7.0))
	gn.hide_hud = true
	cam.current = true
	await _wait(tree, 0.4)
	_shot(main, "range_wide")
	gn.hide_hud = false
	var w0 := Game.wallet
	var best0 := CombatExt.range_best.size()
	while not rg.round_of(p.peer_id).is_empty():
		await _wait(tree, 0.5)
	await _wait(tree, 0.5)
	_ok(Game.wallet > w0 and CombatExt.range_best.size() > best0, "the round ends with a prize and a line on the board")
	cam.global_position = GunRange.w(GunRange.ORIGIN.x - GunRange.LANES * GunRange.LANE_W * 0.5 - 1.6, 1.7, GunRange.ORIGIN.z - 3.2)   # --- rh2 seat ---
	cam.look_at(GunRange.w(GunRange.ORIGIN.x - GunRange.LANES * GunRange.LANE_W * 0.5 - 1.6, 1.5, GunRange.ORIGIN.z - 0.2))
	gn.hide_hud = true
	await _wait(tree, 0.4)
	_shot(main, "range_board")
	gn.hide_hud = false
	cam.queue_free()


# ======================================================================== the bear
static func _bear_test(tree: SceneTree, main: Node, w: Node3D, gn: GunNet, p: Player) -> void:
	var bear: Node3D = w.get_node_or_null("CombatBear")
	if bear == null:
		_ok(false, "the bear is there")
		return
	await _hold(tree, p, "g_lever")
	gn.try_reload()
	await _wait(tree, 4.0)
	var hp0 := CombatExt.bear_hp
	var cam := Camera3D.new()
	w.add_child(cam)
	main._attach_fx(cam)
	cam.fov = 55
	# out on the open strip between the woods and the ranch fence, east of the den
	var home: Vector3 = CombatExt.BEAR_HOME
	# just inside the ranch's back gate, facing the woods: the tree belt outside the fence has no gaps a
	# camera can see through, but the gate path is clear, and the yard behind the shooter is open
	var spot := Vector3(-265.5, 0.0, 0.0)
	spot.y = MapBuilder.height(spot.x, spot.z) + 0.3
	p.global_position = spot
	p.velocity = Vector3.ZERO
	gn.test_aim = 1
	var pics := {}
	var t0 := Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - t0 < 70.0:
		var st := String(bear.get("st"))
		if st == "flee" or st == "away":
			if not pics.has("flee"):
				pics["flee"] = true
				await _wait(tree, 0.45)
				_shoulder_cam(cam, p, bear.global_position, 3.0, 2.1)
				gn.hide_hud = true
				await tree.process_frame
				await tree.process_frame
				_shot(main, "bear_4_runs_off")
			break
		if st == "swipe" and not pics.has("swat"):
			pics["swat"] = true
			await _wait(tree, 0.25)
			_side_view(cam, p.global_position, bear.global_position)
			gn.hide_hud = true
			await tree.process_frame
			await tree.process_frame
			_shot(main, "bear_3_swat")
		if p.state != "walk":
			await _wait(tree, 0.3)
			continue
		var at := bear.global_position + Vector3(0, 1.0, 0)
		gn.test_point = at
		_face(p, at)
		var d := bear.global_position.distance_to(p.global_position)
		if st == "charge" and d > 4.5 and d < 10.0 and not pics.has("aim"):
			pics["aim"] = true
			await _wait(tree, 0.2)
			_shoulder_cam(cam, p, bear.global_position, 2.3, 1.85)
			gn.hide_hud = true
			await tree.process_frame
			await tree.process_frame
			_shot(main, "bear_1_aim_charge")
		await _wait(tree, 0.1)
		if gn.shown_loaded("g_lever") <= 0:
			gn.try_reload()
			await _wait(tree, 3.6)
			continue
		var fired := gn.try_fire()
		if fired and not pics.has("hit") and d < 9.0:
			pics["hit"] = true
			_shoulder_cam(cam, p, bear.global_position, 2.3, 1.85)
			gn.hide_hud = true
			await tree.process_frame
			_shot(main, "bear_2_hit")
		if not pics.is_empty():
			cam.current = true
		await _wait(tree, 0.7)
	_ok(CombatExt.bear_hp < hp0, "rifle shots hurt the bear (%d -> %d of %d)" % [hp0, CombatExt.bear_hp, CombatExt.BEAR_HP])
	_ok(pics.has("aim") and pics.has("hit") and pics.has("swat") and pics.has("flee"), "bear pictures: aim %s, hit %s, swat %s, runs off %s" % [pics.has("aim"), pics.has("hit"), pics.has("swat"), pics.has("flee")])
	gn.test_aim = 0
	gn.hide_hud = false
	cam.queue_free()
	p.global_position = GunRange.w(GunRange.ORIGIN.x, 1.0, GunRange.ORIGIN.z - 6.0)   # --- rh2 seat ---


## Behind the shooter's right shoulder, looking past them at `at` (the bear).
static func _shoulder_cam(cam: Camera3D, p: Player, at: Vector3, back: float, up: float) -> void:
	var f := at - p.global_position
	f.y = 0.0
	f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
	var right := f.cross(Vector3.UP).normalized()
	var space := p.get_world_3d().direct_space_state
	var look := at + Vector3(0, 0.9, 0) - f * 1.5
	var best := p.global_position - f * back + right * 0.85 + Vector3(0, up, 0)
	for o: Vector3 in [Vector3(0.85, up, back), Vector3(-0.85, up, back), Vector3(0.85, up + 0.6, back + 0.8), Vector3(1.6, up, back * 0.6), Vector3(-1.6, up, back * 0.6)]:
		var c := p.global_position - f * o.z + right * o.x + Vector3(0, o.y, 0)
		if _clear(space, c, at + Vector3(0, 1.0, 0)) and _clear(space, c, p.global_position + Vector3(0, 1.2, 0)):
			best = c
			break
	cam.global_position = best
	cam.look_at(look)
	cam.current = true


## Nothing solid (a trunk, a wall, a fence post) between two points; players do not count.
static func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 0xFFFFFFFF & ~(2 | 16 | 128))
	return space.intersect_ray(q).is_empty()


## From the side of the two, a little way off, at eye height.
static func _side_view(cam: Camera3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	d.y = 0.0
	var side := d.normalized().cross(Vector3.UP) if d.length() > 0.1 else Vector3.RIGHT
	var mid := (a + b) * 0.5
	var space := cam.get_world_3d().direct_space_state
	var best := mid + side * 6.0 + Vector3(0, 1.7, 0)
	var best_x := -INF
	# open ground is inside the ranch fence (east): of the clear spots take the one furthest east
	for dist: float in [5.5, 4.0, 7.0]:
		for sd: float in [1.0, -1.0]:
			for k: float in [0.0, 0.5, -0.5, 0.9, -0.9]:
				var dir := (side * sd + d.normalized() * k).normalized()
				var c := mid + dir * dist + Vector3(0, 1.6, 0)
				if c.x > best_x and _clear(space, c, a + Vector3(0, 1.0, 0)) and _clear(space, c, b + Vector3(0, 1.0, 0)):
					best = c
					best_x = c.x
	cam.global_position = best
	cam.look_at(mid + Vector3(0, 1.0, 0))
	cam.current = true


## Out in the open east of Bear Woods: a camera up and behind the player's right shoulder, over the trees' trunks.
static func _high_cam(tree: SceneTree, gn: GunNet, cam: Camera3D, p: Player, at: Vector3) -> void:
	var d := at - p.global_position
	d.y = 0.0
	var back := -d.normalized() if d.length() > 0.1 else Vector3.RIGHT
	cam.global_position = p.global_position + back * 4.5 + back.cross(Vector3.UP) * -2.2 + Vector3(0, 3.2, 0)
	cam.look_at((p.global_position + at) * 0.5 + Vector3(0, 0.9, 0))
	cam.current = true
	gn.hide_hud = true
	await tree.process_frame
	await tree.process_frame


## A camera off to the side of two points, on the side with nothing in the way.
static func _side_cam(tree: SceneTree, w: Node3D, gn: GunNet, cam: Camera3D, a: Vector3, b: Vector3) -> void:
	var mid := (a + b) * 0.5 + Vector3(0, 1.0, 0)
	var d := b - a
	d.y = 0.0
	var side := d.normalized().cross(Vector3.UP) if d.length() > 0.1 else Vector3.RIGHT
	var space := w.get_world_3d().direct_space_state
	var best := mid + side * 8.0 + Vector3(0, 2.0, 0)
	for k: float in [1.0, -1.0, 0.6, -0.6]:
		var c := mid + (side * k + d.normalized() * (1.0 - absf(k)) * -1.0).normalized() * (d.length() * 0.5 + 6.0) + Vector3(0, 2.2, 0)
		var q := PhysicsRayQueryParameters3D.create(c, mid, 1)
		if space.intersect_ray(q).is_empty():
			best = c
			break
	cam.global_position = best
	cam.look_at(mid)
	cam.current = true
	gn.hide_hud = true
	await tree.process_frame
	await tree.process_frame


# ======================================================================== town: nobody gets hurt
static func _town_test(tree: SceneTree, main: Node, w: Node3D, gn: GunNet, p: Player) -> void:
	var folk: Townsfolk = null
	var n := 0
	for t in tree.get_nodes_in_group("interactable"):
		if t is Townsfolk:
			n += 1
			if n == 7:
				folk = t
				break
	if folk == null:
		_ok(false, "townsfolk to scare")
		return
	await _hold(tree, p, "g_revolver")
	p.global_position = folk.global_position + Vector3(4.0, 0.5, 4.0)
	p.velocity = Vector3.ZERO
	await _wait(tree, 1.0)
	gn.try_reload()
	await _wait(tree, 2.6)
	var at := folk.global_position + Vector3(2.0, 0.0, 1.0)
	gn.test_point = at
	gn.test_aim = 1
	_face(p, at)
	await _wait(tree, 0.5)
	var spot0 := folk.global_position
	gn.try_fire()
	var cam := Camera3D.new()
	w.add_child(cam)
	main._attach_fx(cam)
	cam.fov = 50
	await _side_cam(tree, w, gn, cam, p.global_position, folk.global_position)
	await _wait(tree, 0.2)
	_shot(main, "town_flinch")
	await _wait(tree, 1.6)
	_shot(main, "town_flinch_after")
	_ok(is_instance_valid(folk) and folk.global_position.distance_to(spot0) > 0.5, "a townsperson near the shot hurried away (%.1f m)" % folk.global_position.distance_to(spot0))
	gn.test_aim = 0
	gn.hide_hud = false
	# night: a flare over the town
	Game.minutes = 21.5 * 60.0
	await _hold(tree, p, "g_flare")
	gn.try_reload()
	await _wait(tree, 1.8)
	gn.test_aim = 1
	gn.test_point = p.global_position + CombatExt.forward(p._yaw) * 25.0 + Vector3(0, 6.0, 0)
	await _wait(tree, 0.4)
	gn.try_fire()
	await _wait(tree, 0.9)
	await _side_cam(tree, w, gn, cam, p.global_position, gn.test_point - Vector3(0, 6.0, 0))
	_shot(main, "night_flare")
	gn.test_aim = 0
	gn.hide_hud = false
	Game.minutes = 12.0 * 60.0
	cam.queue_free()
