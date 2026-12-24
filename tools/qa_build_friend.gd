extends RefCounted
## (qa) Building as a FRIEND: the unpleasant moments, over the real network with real keys and clicks.
##   host:    -- --host --port P --new --nosave --name Host --shot qabuild_host
##   friend:  -- --join 127.0.0.1:P --nosave --name Pal  --shot qabuild_friend   (joins first)
##   late:    -- --join 127.0.0.1:P --nosave --name Late --shot qabuild_late     (joins when Pal has left)
##   count:   -- --host --port P --save-dir NAME --shot qabuild_count              (prints what a loaded ranch holds)
## Friend: T while aiming a gun, building with a gun in the hand (left click builds and does not fire, R turns
## and does not reload, right click takes down and does not aim), a wall through the spot where the host
## stands, T in a car, T in the middle of an axe swing, then marks out the workshop shed, brings the
## material, hammers a few blows and LEAVES. Host: the half-built shed is still there, the host finishes it.
## Late friend: sees the finished shed, opens the build menu - and the host quits with that menu open.
## Lines start with "[qabuild]"; a failed check prints FAIL, the last line is DONE ... fails=N.

static var fails := 0


static func _ok(cond: bool, what: String) -> void:
	print("[qabuild] %s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		fails += 1


## The first cell near the middle of the ranch that takes a floor (the same on every PC).
static func _free_cell() -> Vector2i:
	var c := RanchSpots.AREA.get_center()
	var o := BuildRules.cell_of(c.x, c.y)
	for r in 14:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				if BuildRules.can_place({}, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x + dx, o.y + dz) == "":
					return Vector2i(o.x + dx, o.y + dz)
	return o


static func _cell_mid(cell: Vector2i) -> Vector3:
	var c := BuildDefs.CELL
	return Vector3((float(cell.x) + 0.5) * c, BuildRules.base_y(), (float(cell.y) + 0.5) * c)


static func _site_packed() -> String:
	return "%d pieces, sites %s" % [BuildExt.pieces.size(), JSON.stringify(BuildExt._sites_packed())]


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var hub := (main.world as Node3D).get_node_or_null("BuildHub") as BuildHub
	var gui: Node = main.ui
	if hub == null or p == null:
		print("[qabuild] FAIL set-up: no BuildHub or no player")
		tree.quit()
		return
	var mode := Settings.cl_shot
	if mode.begins_with("qabuild_count"):
		# what is built on this ranch right now (after loading a save: compare with the run that saved it)
		await BuildShots._wait(main, 3.0)
		print("[qabuild] COUNT %s, open doors %d, drawn pieces %d, drawn sites %d, parcels claimed %s, wood %d, stone %d" % [_site_packed(), BuildExt.open.size(), hub._shown.size(), hub._site_nodes.size(),
			str(LandExt.claimed()), int(Game.inventory.get("wood", 0)), int(Game.inventory.get("stone", 0))])
		var ks: Array = BuildExt.pieces.keys()
		ks.sort()
		var flat: Array = []
		for k: Variant in ks:
			flat.append([int(k), int(BuildExt.pieces[k])])
		print("[qabuild] COUNT pieces fingerprint %s" % str(flat).sha1_text().substr(0, 10))
	elif mode.begins_with("qabuild_host"):
		await _host(main, p, hub)
	elif mode.begins_with("qabuild_late"):
		await _late(main, p, hub, gui)
	else:
		await _friend(main, p, hub, gui)
	tree.quit()


# ---------------------------------------------------------------------------------------- host
static func _host(main: Node, p: Player, hub: BuildHub) -> void:
	var tree := main.get_tree()
	Game.wallet = 5000000
	for id: String in ["wood", "stone"]:
		Game.inventory[id] = 600
	Game.inventory["g_pistol"] = 1
	Game.inventory["am_pistol"] = 300
	Game._mark("econ")
	var t := 0.0
	while Net.players.size() < 2 and t < 150.0:
		await BuildShots._wait(main, 0.5)
		t += 0.5
	var cell := _free_cell()
	# the host stands where the friend will try to put a wall
	p.global_position = BuildRules.slot_pos(BuildRules.key(BuildDefs.EDGE_X, 0, cell.x, cell.y + 1)) + Vector3(0.0, 0.2, 0.0)
	p.velocity = Vector3.ZERO
	print("[qabuild] host ready, stands on the edge of cell %s, players=%d" % [str(cell), Net.players.size()])
	t = 0.0
	while Net.players.size() >= 2 and t < 240.0:
		await BuildShots._wait(main, 0.5)
		t += 0.5
	await BuildShots._wait(main, 1.5)
	var s: Dictionary = BuildExt.sites[0] if BuildExt.sites.size() > 0 else {}
	_ok(Net.players.size() == 1 and not s.is_empty() and int(s.w) > 0 and not BuildExt.site_done(s), "the friend left with the shed half built: it is still there (%s)" % _site_packed())
	if not s.is_empty():
		var id := int(s.id)
		var sp := hub.site_pos(s)
		p.global_position = sp + Vector3(-1.2, 0.2, 2.9)
		p.velocity = Vector3.ZERO
		await BuildShots._wait(main, 0.6)
		var guard := 0
		while not BuildExt.site_done(BuildExt.site_by_id(id)) and guard < 150:
			guard += 1
			hub.swing_hammer(p, id)
			await BuildShots._wait(main, 0.6)
		_ok(BuildExt.site_done(BuildExt.site_by_id(id)) and BuildExt.count_done("shed") == 1, "the host finished the shed alone after %d more blows" % guard)
	_ok(LandExt.hits.size() == 1 and int(LandExt.hits.values()[0]) == 1, "the host counted the friend's one axe blow that landed while his build menu was open (%s)" % str(LandExt.hits))
	print("[qabuild] HOST state: ", _site_packed())
	t = 0.0
	while Net.players.size() < 2 and t < 150.0:
		await BuildShots._wait(main, 0.5)
		t += 0.5
	await BuildShots._wait(main, 22.0)
	print("[qabuild] DONE host fails=%d - the host quits now (a friend has the build menu open)" % fails)


# ---------------------------------------------------------------------------------------- friend
static func _friend(main: Node, p: Player, hub: BuildHub, gui: Node) -> void:
	var tree := main.get_tree()
	var gn := GunNet.inst
	var bm := p.build
	gui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var t := 0.0
	while int(Game.inventory.get("g_pistol", 0)) < 1 and t < 30.0:
		await BuildShots._wait(main, 0.5)
		t += 0.5
	var cell := _free_cell()
	var mid := _cell_mid(cell)
	await BuildShots._stand(main, p, mid + Vector3(0.5, 0.3, 6.0), 0.0)
	# ---- a gun in the hand, aiming, then T
	Game.request("combat_hold", [CombatGear.index_of("g_pistol")])
	t = 0.0
	while gn.gun_shown(p) != "g_pistol" and t < 6.0:
		await BuildShots._wait(main, 0.2)
		t += 0.2
	Input.action_press("shove")
	await BuildShots._wait(main, 0.5)
	var aimed: bool = gn._aiming
	await BuildShots._key(main, KEY_T)
	await BuildShots._wait(main, 0.5)
	_ok(gn.gun_shown(p) == "g_pistol" and aimed and gui.get("open_panel") == BuildMenu.PANEL and not gn._aiming, "T while aiming a gun: the build menu opens and the aim is dropped (aimed before: %s, panel '%s', aiming now: %s)" % [aimed, str(gui.get("open_panel")), gn._aiming])
	Input.action_release("shove")
	# ---- building with the gun still in the hand
	bm.pick("piece", BuildDefs.FLOOR)
	await BuildShots._wait(main, 0.4)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await BuildShots._aim(main, p, mid)
	await BuildShots._wait(main, 0.4)
	var n0 := BuildExt.pieces.size()
	var seq0: int = gn._seq
	await BuildShots._mouse(main, MOUSE_BUTTON_LEFT)
	await BuildShots._wait(main, 1.0)
	_ok(BuildExt.pieces.size() == n0 + 1 and gn._seq == seq0, "left click with a gun in the hand while building: a floor is built, no shot is fired (pieces %d -> %d, shots %d)" % [n0, BuildExt.pieces.size(), gn._seq - seq0])
	var turn0: int = bm.turn
	await BuildShots._key(main, KEY_R)
	await BuildShots._wait(main, 0.3)
	_ok(bm.turn != turn0 and gn._reload_gun == "", "R while building with a gun: the piece turns, the gun does not reload")
	Input.action_press("shove")
	await BuildShots._wait(main, 0.5)
	_ok(not gn._aiming, "right mouse held while building with a gun: no aiming (the button takes pieces down here)")
	Input.action_release("shove")
	await BuildShots._aim(main, p, mid)
	await BuildShots._mouse(main, MOUSE_BUTTON_RIGHT)
	await BuildShots._wait(main, 1.0)
	_ok(BuildExt.pieces.size() == n0, "right click takes the floor down again (pieces %d)" % BuildExt.pieces.size())
	await BuildShots._key(main, KEY_ESCAPE)
	await BuildShots._wait(main, 0.4)
	_ok(not bm.active and gui.get("open_panel") == "", "Esc ends building (active %s, panel '%s')" % [bm.active, str(gui.get("open_panel"))])
	Game.request("combat_hold", [0])
	await BuildShots._wait(main, 0.6)
	# ---- a wall through the spot where the host stands
	var last := [""]
	Events.toast.connect(func(tx: String) -> void: last[0] = tx)
	Game.request("build_put", [BuildDefs.FLOOR, BuildDefs.DECK, 0, cell.x, cell.y, 0, BuildDefs.LOOK_PLANK, 0])
	await BuildShots._wait(main, 0.8)
	last[0] = ""
	Game.request("build_put", [BuildDefs.WALL, BuildDefs.EDGE_X, 0, cell.x, cell.y + 1, 0, 1, 0])
	await BuildShots._wait(main, 1.0)
	_ok(BuildExt.pieces.size() == n0 + 1 and String(last[0]).contains("standing"), "no wall is built through the HOST who stands there: '%s'" % last[0])
	Game.request("build_take", [BuildRules.key(BuildDefs.DECK, 0, cell.x, cell.y)])
	await BuildShots._wait(main, 0.8)
	# ---- T in a car
	var car: Vehicle = null
	for v: Node in tree.get_nodes_in_group("vehicles"):
		var vv := v as Vehicle
		if vv != null and (car == null or vv.global_position.distance_to(p.global_position) < car.global_position.distance_to(p.global_position)):
			car = vv
	if car != null:
		for side: float in [2.6, -2.6, 2.6, -2.6]:
			p.global_position = car.global_position + car.global_transform.basis.x * side + Vector3(0, 0.3, 0)
			p.velocity = Vector3.ZERO
			await BuildShots._wait(main, 0.5)
			p.do_interact_bot()
			await BuildShots._wait(main, 1.0)
			if p.seat_vehicle != null:
				break
		var seated: bool = p.seat_vehicle != null
		await BuildShots._key(main, KEY_T)
		await BuildShots._wait(main, 0.4)
		_ok(seated and not bm.active and gui.get("open_panel") != BuildMenu.PANEL, "T in a car does nothing (seated %s, building %s)" % [seated, bm.active])
		p.do_interact_bot()
		await BuildShots._wait(main, 1.2)
		_ok(p.seat_vehicle == null and p.state == "walk", "out of the car again")
	# ---- T in the middle of an axe swing
	var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
	var it: Dictionary = LandShots._pick_tree(1)
	if ctl != null and not it.is_empty():
		var uid := int(it.uid)
		var tp: Vector2 = it.pos
		var lean: Vector2 = it.lean
		var stand := tp + (Vector2(-lean.y, lean.x) + lean * 0.4).normalized() * (LandFx.trunk_r(it) + 0.95)
		LandShots._stand(p, stand, tp)
		await BuildShots._wait(main, 0.6)
		# (a friend's PC keeps the blows of a tree in ctl._blows, as the host reports them; the host prints its own count)
		var h0 := int(ctl._blows.get(uid, 0))
		ctl.use(p, uid, "trunk")
		await BuildShots._wait(main, 0.12)
		await BuildShots._key(main, KEY_T)
		await BuildShots._wait(main, 1.6)
		_ok(gui.get("open_panel") == BuildMenu.PANEL and int(ctl._blows.get(uid, 0)) == h0 + 1, "T in the middle of an axe swing: the menu opens and the blow still lands (blows on tree %d: %d -> %d)" % [uid, h0, int(ctl._blows.get(uid, 0))])
		await BuildShots._key(main, KEY_T)
		await BuildShots._wait(main, 0.5)
		_ok(not bm.active and gui.get("open_panel") == "" and p.state == "walk" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "T again closes it: walking, mouse caught (building %s, panel '%s')" % [bm.active, str(gui.get("open_panel"))])
	# ---- mark out the shed, bring the material, hammer a few blows, then leave
	var ti := BuildDefs.STRUCT_ORDER.find("shed")
	var got := false
	for off: Vector2i in [Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8), Vector2i(0, -8), Vector2i(10, 10), Vector2i(-10, -10)]:
		var gx := int(round(mid.x / 1.5)) + off.x
		var gz := int(round(mid.z / 1.5)) + off.y
		if BuildRules.can_place_site(BuildExt.pieces, BuildExt.sites, "shed", gx, gz, 0) != "":
			continue
		p.global_position = Vector3(float(gx) * 1.5, MapBuilder.height(float(gx) * 1.5, float(gz) * 1.5) + 0.3, float(gz) * 1.5 + 5.0)
		p.velocity = Vector3.ZERO
		await BuildShots._wait(main, 1.0)
		Game.request("build_site", [ti, gx, gz, 0])
		await BuildShots._wait(main, 1.0)
		if BuildExt.sites.size() == 1:
			got = true
			break
	_ok(got, "the friend marked out the workshop shed (%s)" % String(last[0]))
	if got:
		var s: Dictionary = BuildExt.sites[0]
		var id := int(s.id)
		await BuildShots._stand(main, p, hub.site_pos(s) + Vector3(1.2, 0.2, 2.9), 0.0)
		await BuildShots._wait(main, 0.6)
		p._update_interact_target()
		var prompt := String(p.interact_target.call("get_prompt", p)) if p.interact_target != null and p.interact_target.has_method("get_prompt") else ""
		await BuildShots._key(main, KEY_E)
		await BuildShots._wait(main, 1.0)
		s = BuildExt.site_by_id(id)
		_ok(int(s.wood) == int(BuildExt.site_def(s).wood), "E at the site brings the material [%s]" % prompt)
		for i in 4:
			await BuildShots._key(main, KEY_E)
			await BuildShots._wait(main, 0.7)
		s = BuildExt.site_by_id(id)
		_ok(int(s.w) >= 2 and not BuildExt.site_done(s), "four more E presses: %d hammer blows counted, the shed is not finished" % int(s.w))
	print("[qabuild] DONE friend fails=%d - the friend leaves now with the shed half built" % fails)
	await BuildShots._wait(main, 0.5)


# ---------------------------------------------------------------------------------------- late friend
static func _late(main: Node, p: Player, hub: BuildHub, gui: Node) -> void:
	gui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await BuildShots._wait(main, 5.0)
	_ok(BuildExt.sites.size() == 1 and BuildExt.count_done("shed") == 1 and hub._site_nodes.size() == 1, "late joiner sees the shed the two built (%s)" % _site_packed())
	print("[qabuild] LATE state: ", _site_packed())
	await BuildShots._key(main, KEY_T)
	await BuildShots._wait(main, 0.6)
	_ok(gui.get("open_panel") == BuildMenu.PANEL, "late joiner opens the build menu with T")
	var t := 0.0
	while Net.is_online() and t < 90.0:
		await BuildShots._wait(main, 0.25)
		t += 0.25
	await BuildShots._wait(main, 3.0)
	_ok(not Net.is_online() and main.get("world") == null and gui.get("open_panel") != BuildMenu.PANEL and not bool(gui.get("in_game")) and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"the host quit while the build menu was open: back at the main menu (online %s, world gone %s, panel '%s', in game %s, mouse free %s)" % [Net.is_online(), main.get("world") == null, str(gui.get("open_panel")), str(gui.get("in_game")), Input.mouse_mode == Input.MOUSE_MODE_VISIBLE])
	print("[qabuild] DONE late fails=%d" % fails)
