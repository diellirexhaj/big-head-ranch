class_name MoneyShots
extends RefCounted
## Screenshots and in-game checks for the money seat (`--shot ext_money...`). Not used in normal play.


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	if mode == "money_probe":
		await _probe(main)
	elif mode == "money_panel":
		await _panel(main, player)
	elif mode == "money_stall" or mode == "money_stallpanel" or mode == "money_stallnight":
		await _stall(main, player, mode == "money_stallpanel", mode == "money_stallnight")
	elif mode == "money_mkthost":
		await _mkt_host(main, player)
	elif mode == "money_mktfriend":
		await _mkt_friend(main, player)
	elif mode == "money_stalltest":
		await _stall_test(main, player)
	elif mode == "money_test":
		await _test(main, player)
	elif mode == "money_mphost":
		await _mp_host(main, player)
	elif mode == "money_mpfriend":
		await _mp_friend(main, player)
	else:
		await _building(main, player, mode == "money_night")
	tree.quit()


static func _cam(main: Node, pos: Vector3, look: Vector3, fov: float = 55.0) -> Camera3D:
	# the player's own camera carries a watercolour quad (scenes/fx/post_fx.gd, visual layer 20); seen from a
	# second camera it shows up as a dark flat board in the world (the "blue board" at night), so hide it
	for fx in (main.world as Node).find_children("PostFX", "", true, false):
		(fx as Node3D).visible = false
	var cam := Camera3D.new()
	cam.fov = fov
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = pos
	cam.look_at(look)
	return cam


## Developer check: lists free building spots near the town centre (no collider, no visible thing, off roads).
static func _probe(main: Node) -> void:
	var tree := main.get_tree()
	await tree.create_timer(1.5).timeout
	var w: Node3D = main.world
	var space := w.get_world_3d().direct_space_state
	var boxes: Array = []
	for n in w.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		if g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
				var p := g.global_transform * mm.get_instance_transform(i).origin
				boxes.append(AABB(p - Vector3(1, 0, 1), Vector3(2, 4, 2)))
			continue
		var ab := g.global_transform * g.get_aabb()
		if ab.size.x > 70.0 or ab.size.z > 70.0:
			continue
		boxes.append(ab)
	print("[money] probe boxes: ", boxes.size())
	var sz := Vector2(MoneyExt.LOT.size.x, MoneyExt.LOT.size.y)
	var found := 0
	var cx := 60.0
	while cx <= 300.0:
		var cz := -90.0
		while cz <= 90.0:
			var r := Rect2(cx - sz.x * 0.5, cz - sz.y * 0.5, sz.x, sz.y)
			var ok := true
			var c := Vector2(cx, cz)
			var road := minf(MapBuilder._dist_loop(c), MapBuilder._dist_main(c))
			for sr in MapBuilder.side_roads():
				var pts: Array = sr[0]
				for i in pts.size() - 1:
					road = minf(road, MapBuilder._seg_dist(c, pts[i], pts[i + 1]) - float(sr[1]) * 0.5 + 5.0)
			if road < sz.length() * 0.5 + 4.0:
				ok = false
			if ok:
				for fr: Rect2 in Ext.flat_rects():
					if fr.intersects(r) and fr != MoneyExt.LOT:
						ok = false
						break
			var gy := MapBuilder.height(cx, cz)
			if ok:
				var test := AABB(Vector3(r.position.x, gy + 0.4, r.position.y), Vector3(sz.x, 7.0, sz.y))
				for b: AABB in boxes:
					if b.intersects(test):
						ok = false
						break
			if ok:
				var q := PhysicsShapeQueryParameters3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(sz.x, 6.0, sz.y)
				q.shape = bs
				q.transform = Transform3D(Basis(), Vector3(cx, gy + 3.6, cz))
				if space.intersect_shape(q, 4).size() > 0:
					ok = false
			if ok:
				var flat := absf(MapBuilder.height(r.position.x, r.position.y) - MapBuilder.height(r.end.x, r.end.y))
				print("[money] free spot (%.0f, %.0f) road %.1f m, slope %.2f, from plaza %.0f m" % [cx, cz, road, flat, c.distance_to(Vector2(176, 42))])
				found += 1
			cz += 6.0
		cx += 6.0
	print("[money] probe found ", found)
	var cam := _cam(main, Vector3(180, 150, 30), Vector3(180, 0, 29), 70.0)
	Game.minutes = 12.0 * 60.0
	await tree.create_timer(1.0).timeout
	main._save_shot("top")
	cam.queue_free()


static func _building(main: Node, player: Node3D, night: bool) -> void:
	var tree := main.get_tree()
	Game.minutes = (21.5 if night else 12.0) * 60.0
	var out := MoneyExt.out_dir()
	var side := Vector3(out.z, 0, -out.x)
	var d := MoneyExt.door()
	var gy := MapBuilder.height(d.x, d.y)
	player.global_position = Vector3(d.x, gy + 1.0, d.y) + out * 0.2
	# the same camera as the first pictures (it stood 17 m out from the old, smaller front)
	var old_door := Vector3(155.2, gy, 42.0)
	var cam := _cam(main, old_door + out * 17.0 + side * 7.0 + Vector3(0, 4.5, 0), _sw(MoneyExt.SPOT, gy + 3.0))
	await tree.create_timer(2.5).timeout
	main._save_shot("outside")
	_scan_front(main)
	# three-quarter view at eye height, a player at the door for scale
	cam.global_position = Vector3(d.x, gy + 1.7, d.y) + out * 12.0 - side * 9.0
	cam.look_at(Vector3(d.x, gy + 3.2, d.y) + side * 1.0)
	await tree.create_timer(0.8).timeout
	main._save_shot("threequarter")
	# wide view from across the plaza
	cam.global_position = Vector3(d.x, gy + 9.0, d.y) + out * 40.0 + side * 18.0
	cam.look_at(_sw(MoneyExt.SPOT, gy + 3.0))
	await tree.create_timer(0.8).timeout
	main._save_shot("wide")


static func _panel(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	Game.minutes = 12.0 * 60.0
	var d := MoneyExt.door()
	var gy := MapBuilder.height(d.x, d.y)
	player.global_position = Vector3(d.x, gy + 0.4, d.y) + MoneyExt.out_dir() * 1.5
	await tree.create_timer(2.0).timeout
	# a little history so the card shows every part
	Game.request("money_deposit", [120000])
	await tree.create_timer(0.3).timeout
	Game.request("money_borrow", [50000])
	await tree.create_timer(0.3).timeout
	main.ui.visible = true   # shot mode hides the interface; this picture is OF the interface
	for t: String in MoneyLedger.TABS:
		MoneyLedger.tab = t
		MoneyDesk.open_panel(tree)
		await tree.create_timer(1.0).timeout
		main._save_shot("panel_" + t.to_lower())


static func _line(tag: String) -> String:
	return "[money] %s wallet=%d savings=%d owed=%d daily=%d day=%d paid_day=%d" % [tag, Game.wallet, MoneyExt.savings, MoneyExt.owed, MoneyExt.daily, Game.day, MoneyExt.paid_day]


static func _to_teller(player: Node3D) -> void:
	var d := MoneyExt.door()
	player.global_position = Vector3(d.x, MapBuilder.height(d.x, d.y) + 0.5, d.y) + MoneyExt.out_dir() * 1.5


## In-game rule test on the host with the real wallet: good requests change the right numbers, bad ones
## (far away, wrong types, wrong amounts) change nothing, and a new morning pays interest and takes the loan.
static func _test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var fails: Array = MoneyExt.selftest()
	var settle := func() -> void: await tree.create_timer(0.2).timeout
	player.global_position = Vector3(0, MapBuilder.height(0, 60) + 0.5, 60)   # far from the bank
	await tree.create_timer(0.5).timeout
	Game.wallet = 500000
	var w0 := Game.wallet
	var s0 := MoneyExt.savings
	Game.request("money_deposit", [10000])
	await settle.call()
	if Game.wallet != w0 or MoneyExt.savings != s0:
		fails.append("banked from far away")
	_to_teller(player)
	await tree.create_timer(0.5).timeout
	for bad: Array in [[10000.5], ["10000"], [-100], [0], [MoneyExt.MAX_SAVINGS + 1], [], [Vector3.ONE]]:
		Game.request("money_deposit", bad)
		Game.request("money_withdraw", bad)
		Game.request("money_borrow", bad)
		Game.request("money_repay", bad)
	Game.request("money_borrow", [30000])
	Game.request("money_withdraw", [1])
	Game.request("money_deposit", [w0 + 1])
	await settle.call()
	if Game.wallet != w0 or MoneyExt.savings != s0 or MoneyExt.owed != 0:
		fails.append("a bad request changed money: " + _line("bad"))
	Game.request("money_deposit", [200000])
	await settle.call()
	if Game.wallet != w0 - 200000 or MoneyExt.savings != s0 + 200000:
		fails.append("deposit wrong: " + _line("dep"))
	Game.request("money_withdraw", [50000])
	Game.request("money_borrow", [100000])
	Game.request("money_borrow", [25000])   # second loan: refused
	await settle.call()
	if Game.wallet != w0 - 150000 + 100000 or MoneyExt.savings != s0 + 150000 or MoneyExt.owed != 110000 or MoneyExt.daily != 22000:
		fails.append("withdraw/borrow wrong: " + _line("loan"))
	print(_line("before morning"))
	var w1 := Game.wallet
	var s1 := MoneyExt.savings
	Game.day += 1
	Game.day_started.emit(Game.day)
	await settle.call()
	print(_line("after morning"))
	var gain := MoneyExt.interest_for(s1)
	if MoneyExt.savings != s1 + gain or Game.wallet != w1 - 22000 or MoneyExt.owed != 88000:
		fails.append("morning wrong: " + _line("morning"))
	MoneyExt.settle_mornings()   # same day again: nothing more
	if MoneyExt.owed != 88000:
		fails.append("a morning was paid twice")
	Game.request("money_repay", [88000])
	await settle.call()
	if MoneyExt.owed != 0 or MoneyExt.daily != 0:
		fails.append("repay wrong: " + _line("repay"))
	# the saved state comes back the same
	var st := MoneyExt.state()
	var back: Variant = JSON.parse_string(JSON.stringify(st))
	MoneyExt.apply_state(back if back is Dictionary else {})
	if MoneyExt.state() != st and str(MoneyExt.state()) != str(st):
		fails.append("save round trip changed the state")
	print(_line("end"))
	print("[money] TEST %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])


## Host side of a two-PC test: puts money in before the friend joins, then starts a new morning.
static func _mp_host(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	_to_teller(player)
	await tree.create_timer(0.6).timeout
	Game.request("money_deposit", [100000])
	await tree.create_timer(0.4).timeout
	print(_line("host before friend"))
	var t := 0.0
	while t < 60.0 and MoneyExt.owed <= 0:   # wait for the friend to bank and borrow
		await tree.create_timer(0.5).timeout
		t += 0.5
	await tree.create_timer(1.0).timeout
	print(_line("host before morning"))
	Game.day += 1
	Game.day_started.emit(Game.day)
	await tree.create_timer(0.5).timeout
	print(_line("host after morning"))
	await tree.create_timer(8.0).timeout
	print(_line("host end"))


## Friend side: sees the host's savings on joining, banks through the host, sees the morning arrive.
static func _mp_friend(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.create_timer(1.0).timeout
	print(_line("friend joined"))
	_to_teller(player)
	await tree.create_timer(1.5).timeout
	Game.request("money_deposit", [50000])
	await tree.create_timer(1.0).timeout
	print(_line("friend after deposit"))
	Game.request("money_borrow", [30000])   # not a loan size: refused
	Game.request("money_deposit", ["5"])     # wrong type: refused
	Game.request("money_borrow", [25000])
	await tree.create_timer(1.0).timeout
	print(_line("friend after borrow"))
	var t := 0.0
	while t < 30.0 and Game.day < 2:
		await tree.create_timer(0.5).timeout
		t += 0.5
	await tree.create_timer(1.0).timeout
	print(_line("friend after morning"))


static func _to_stall(player: Node3D) -> void:
	var sw := MoneyMarket.stall_world()   # --- rh1 seat --- the stall on either map
	var p := Vector2(sw.x, sw.z)
	player.global_position = Vector3(p.x, MapBuilder.height(p.x, p.y) + 0.5, p.y) + MoneyMarket.stall_out() * 2.6


static func _stock(tree: SceneTree) -> void:
	Game.inventory["egg"] = 14
	Game.inventory["milk"] = 6
	Game.inventory["carrot"] = 9
	Game.inventory["fish_trout"] = 3
	Game._mark("econ")
	var list := MoneyMarket.goods()
	Game.request("money_stall_put", [list.find("egg"), 12])
	Game.request("money_stall_put", [list.find("milk"), 4])
	Game.request("money_stall_put", [list.find("carrot"), 9])
	Game.request("money_stall_price", [list.find("milk"), 125])
	Game.request("money_stall_price", [list.find("carrot"), 85])
	await tree.create_timer(0.4).timeout


static func _stall(main: Node, player: Node3D, panel: bool, night: bool = false) -> void:
	var tree := main.get_tree()
	Game.minutes = (19.6 if night else 12.0) * 60.0
	MoneyMarket.last_min = -1   # the picture jumps the clock: no catch-up sales for the jump
	_to_stall(player)
	await tree.create_timer(0.8).timeout
	await _stock(tree)
	if panel:
		main.ui.visible = true
		MoneyDesk.open_stall(tree)
		await tree.create_timer(1.2).timeout
		main._save_shot("panel")
		return
	var o := MoneyMarket.stall_out()   # --- rh1 seat ---
	var side := Vector3(o.z, 0, -o.x)
	var c := MoneyMarket.stall_world()
	c.y = MapBuilder.height(c.x, c.z)
	player.global_position = c + o * 6.0 + side * 3.0 + Vector3(0, 0.5, 0)
	_cam(main, c + o * 9.0 - side * 4.0 + Vector3(0, 3.2, 0), c + Vector3(0, 1.4, 0))
	await tree.create_timer(2.0).timeout
	main._save_shot("outside")
	_cam(main, c + o * 22.0 - side * 14.0 + Vector3(0, 8.0, 0), c + side * 8.0 + Vector3(0, 2.0, 0))
	await tree.create_timer(1.0).timeout
	main._save_shot("wide")


## In-game market test on the host: goods move from storage to stall and back without being made or
## lost, sales pay the wallet, far / bad / closed-hours requests change nothing, closing returns the rest.
static func _stall_test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var fails: Array = []
	var list := MoneyMarket.goods()
	var egg := list.find("egg")
	Game.minutes = 9.0 * 60.0
	Game.inventory["egg"] = 20
	player.global_position = Vector3(0, MapBuilder.height(0, 60) + 0.5, 60)
	await tree.create_timer(0.4).timeout
	Game.request("money_stall_put", [egg, 5])   # far away
	await tree.create_timer(0.2).timeout
	if int(Game.inventory.get("egg", 0)) != 20 or not MoneyMarket.rows.is_empty():
		fails.append("put from far away")
	_to_stall(player)
	await tree.create_timer(0.4).timeout
	for bad: Array in [[egg, 21], [egg, 0], [egg, -1], [egg, 5.5], [999, 1], [-1, 1], ["egg", 1], [egg]]:
		Game.request("money_stall_put", bad)
	Game.request("money_stall_take", [egg])
	Game.request("money_stall_price", [egg, 100])
	await tree.create_timer(0.2).timeout
	if int(Game.inventory.get("egg", 0)) != 20 or not MoneyMarket.rows.is_empty():
		fails.append("a bad stall request changed goods: %s %s" % [Game.inventory.get("egg"), MoneyMarket.rows])
	Game.request("money_stall_put", [egg, 15])
	Game.request("money_stall_price", [egg, 150])
	Game.request("money_stall_price", [egg, 200])   # out of range: ignored
	Game.request("money_stall_price", [egg, 70])
	await tree.create_timer(0.2).timeout
	if int(Game.inventory.get("egg", 0)) != 5 or MoneyMarket.rows.size() != 1 or int(MoneyMarket.rows[0][1]) != 15 or int(MoneyMarket.rows[0][2]) != 70:
		fails.append("put / price wrong: %s" % str(MoneyMarket.rows))
	var w0 := Game.wallet
	# five open hours pass (the stall works through the minutes once a second)
	Game.minutes = 14.0 * 60.0
	await tree.create_timer(1.5).timeout
	var on_stall := int(MoneyMarket.rows[0][1]) if not MoneyMarket.rows.is_empty() else 0
	var sold := 15 - on_stall
	print("[money] stall after 5 h: sold %d, wallet +%d, today %d" % [sold, Game.wallet - w0, MoneyMarket.sold_today])
	if sold < 10 or Game.wallet - w0 != sold * MoneyMarket.unit_price("egg", 70) or MoneyMarket.sold_today != Game.wallet - w0:
		fails.append("sales wrong: sold %d, +%d" % [sold, Game.wallet - w0])
	# closing time: the rest goes home
	Game.minutes = 20.0 * 60.0 + 5.0
	await tree.create_timer(1.5).timeout
	var sold_all := (Game.wallet - w0) / MoneyMarket.unit_price("egg", 70)
	if not MoneyMarket.rows.is_empty() or int(Game.inventory.get("egg", 0)) + sold_all != 20:
		fails.append("closing wrong: %s eggs=%s" % [MoneyMarket.rows, Game.inventory.get("egg")])
	Game.request("money_stall_put", [egg, 1])   # closed: refused
	await tree.create_timer(0.2).timeout
	if not MoneyMarket.rows.is_empty():
		fails.append("put while closed")
	print("[money] STALL TEST %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])


## Developer check: every visible thing standing on the bank forecourt that is not part of the bank.
static func _scan_front(main: Node) -> void:
	var o := MoneyExt.out_dir()
	var c := _sw(MoneyExt.SPOT, 0.0) + o * 9.6   # --- rh1 seat ---
	c.y = MapBuilder.height(c.x, c.z)
	var box := AABB(c - Vector3(4, 0, 4) + Vector3(0, 0.3, 0), Vector3(8, 5, 8))
	for n in (main.world as Node).find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or String(g.get_path()).contains("SnowcapSavings"):
			continue
		var ab := g.global_transform * g.get_aabb()
		if ab.size.x > 60.0 or ab.size.z > 60.0:
			continue
		if ab.intersects(box):
			print("[money] on the forecourt: %s (%s) aabb=%s" % [g.get_path(), g.get_class(), ab])


static func _mkt_line(tag: String) -> String:
	return "[money] mkt %s rows=%s egg=%d milk=%d wallet=%d sold=%d" % [tag, str(MoneyMarket.rows.map(func(r: Array) -> String: return "%s:%d@%d" % [r[0], int(r[1]), int(r[2])])), int(Game.inventory.get("egg", 0)), int(Game.inventory.get("milk", 0)), Game.wallet, MoneyMarket.sold_today]


## Host side of the market test: lists eggs before the friend joins, waits for the friend's milk, lets
## three open hours pass, prints what it holds.
static func _mkt_host(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var list := MoneyMarket.goods()
	Game.minutes = 10.0 * 60.0
	_to_stall(player)
	Game.inventory["egg"] = 20
	Game.inventory["milk"] = 8
	Game._mark("econ")
	await tree.create_timer(0.6).timeout
	Game.request("money_stall_put", [list.find("egg"), 6])
	Game.request("money_stall_price", [list.find("egg"), 120])
	await tree.create_timer(0.5).timeout
	print(_mkt_line("host listed"))
	var t := 0.0
	while t < 300.0 and MoneyMarket.find_row("milk") < 0:   # the friend may wait a while for a free slot on this PC
		await tree.create_timer(0.5).timeout
		t += 0.5
	await tree.create_timer(2.0).timeout
	print(_mkt_line("host sees friend"))
	Game.minutes += 180.0
	await tree.create_timer(2.5).timeout
	print(_mkt_line("host after 3h"))
	await tree.create_timer(10.0).timeout
	print(_mkt_line("host end"))


## Friend side: joins after the host listed (late-join stock), lists milk twice at once (the second one
## must be refused: only 8 in storage), tries a bad amount, changes a price, then waits for the sales.
static func _mkt_friend(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var list := MoneyMarket.goods()
	await tree.create_timer(1.0).timeout
	print(_mkt_line("friend joined"))
	_to_stall(player)
	await tree.create_timer(1.5).timeout
	Game.request("money_stall_put", [list.find("milk"), 5])
	Game.request("money_stall_put", [list.find("milk"), 5])
	Game.request("money_stall_put", [list.find("egg"), 30])
	Game.request("money_stall_price", [list.find("milk"), 80])
	await tree.create_timer(2.0).timeout
	print(_mkt_line("friend listed"))
	main.ui.visible = true
	MoneyDesk.open_stall(tree)
	await tree.create_timer(1.0).timeout
	main._save_shot("friend_panel")
	var t := 0.0
	while t < 60.0 and MoneyMarket.sold_today <= 0:
		await tree.create_timer(0.5).timeout
		t += 0.5
	await tree.create_timer(4.0).timeout
	print(_mkt_line("friend end"))
	main._save_shot("friend_after")


## --- rh1 seat --- a point of the bank written in today's numbers (x, z), in the world (on its pad on the new map).
static func _sw(v: Vector2, y: float) -> Vector3:
	var w := MapPlan.from_today("bank_hq", Vector3(v.x, 0.0, v.y))
	return Vector3(w.x, y, w.z)


static func _s2(v: Vector2) -> Vector2:
	var w := MapPlan.from_today("bank_hq", Vector3(v.x, 0.0, v.y))
	return Vector2(w.x, w.z)
