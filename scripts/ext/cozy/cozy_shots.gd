class_name CozyShots
extends RefCounted
## Cozy seat picture tours and checks (`--shot ext_cozy...`, pictures in shots/full/cozy_*.png):
##   ext_cozy         (yard) Hearth & Home: front, showroom, buying; a gallery of every room family through real
##                    door code; the ranch cabin furnished, sitting, the lamp, cooking, comfort
##   ext_cozy_duo     (yard, host) furnishes the cabin, waits for the friend to sit and switch the lamp, pictures
##   ext_cozy_friend  (yard, friend) sits on the sofa, switches the lamp, buys an armchair, walks into the store
##   ext_cozy_map     (--newmap) one door of each family on the real map: outside, inside, back out
##   ext_cozy_test    the rule checks

static var _main: Node
static var _fails := 0
static var _prompt := ""
static var _toast := ""


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	_main = main
	await tree.process_frame
	if mode == "cozy_test":
		var f := CozyExt.selftest()
		print("[cozy] SELFTEST ", "PASS" if f.is_empty() else "FAIL: " + "; ".join(f))
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_fails = 0
	Events.interact_prompt.connect(CozyShots._on_prompt)
	Events.toast.connect(CozyShots._on_toast)
	var p := player as Player
	var ok := await _until(func() -> bool: return CozyWorld.inst != null and CozyWorld.inst._indexed, 60.0)
	_check(ok, "the cozy world is up and its doors are indexed")
	if ok:
		match mode:
			"cozy_duo":
				await _duo_host(p)
			"cozy_friend":
				await _duo_friend(p)
			"cozy_map":
				await _map(p)
			"cozy_late":
				await _late_host(p)
			"cozy_beds":
				await _beds_host(p)
			"cozy_beds_friend":
				await _beds_friend(p)
			_:
				await _store(p)
				await _gallery(p)
				await _cabin(p, true)
	print("[cozy] DONE fails=", _fails)
	tree.quit()


# ------------------------------------------------------------------ helpers
static func _on_prompt(t: String) -> void:
	_prompt = t


static func _on_toast(t: String) -> void:
	_toast = t



static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[cozy] PASS ", what)
	else:
		_fails += 1
		print("[cozy] FAIL ", what)


static func _wait(sec: float) -> void:
	await _main.get_tree().create_timer(sec).timeout


static func _until(f: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if f.call():
			return true
		await _wait(0.25)
		t += 0.25
	return bool(f.call())


static func _snap(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_main.ui.visible = false
	for i in 5:
		await _main.get_tree().process_frame
	_main.get_viewport().get_texture().get_image().save_png("res://shots/full/cozy_%s.png" % n)
	print("[cozy] saved cozy_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), " fps=", Engine.get_frames_per_second())


static func _cam(pos: Vector3, look: Vector3, fov: float = 62.0) -> void:
	BuildShots._cam(_main, pos, look, fov)


## Two views of the room the local player is in (from the door, from the back corner).
static func _room_views(w: CozyWorld, tag: String, only: Node3D = null) -> void:
	var room: Node3D = w._rooms.get(w.current) if only == null else only
	if room == null:
		_check(false, "%s: a room stands for %s" % [tag, w.current])
		return
	var c := room.global_position
	var s: Vector3 = room.get_meta("size")
	_cam(c + Vector3(-s.x * 0.1, s.y * 0.72, s.z * 0.5 - 0.3), c + Vector3(0, 0.8, -s.z * 0.3), 66.0)
	await _snap(tag + "_a")
	_cam(c + Vector3(s.x * 0.42, s.y * 0.75, -s.z * 0.42), c + Vector3(-s.x * 0.1, 0.7, s.z * 0.2), 66.0)
	await _snap(tag + "_b")


# ------------------------------------------------------------------ Hearth & Home
static func _store(p: Player) -> void:
	var w := CozyWorld.inst
	var dr := CozyStore.door()
	var dp: Vector3 = dr[0]
	var b := Basis(Vector3.UP, float(dr[1]))
	_cam(dp + b * Vector3(-3.0, 2.2, 6.5), dp + Vector3(0, 1.3, -1.0), 58.0)
	await _snap("store_front")
	# walk up: the door's E shows
	p.global_position = dp + b * Vector3(0, 0.3, 0.8)
	await _wait(0.8)
	p.call("_update_interact_target")
	_check(_prompt.contains("Hearth & Home"), "the store door shows its E line (%s)" % _prompt)
	var i := int(w._by_key.get(CozyWorld.STORE_KEY, -1))
	await w.enter(p, i)
	await _wait(1.0)
	_check(w.current == CozyWorld.STORE_KEY and CozyWorld.slot_of(p.global_position) == i, "into the showroom through the door")
	var room: Node3D = w._rooms.get(CozyWorld.STORE_KEY)
	if room != null:
		var c := room.global_position
		_cam(c + Vector3(0.5, 2.9, 6.2), c + Vector3(0.0, 0.5, -3.5), 72.0)
		await _snap("showroom_a")
		_cam(c + Vector3(-1.5, 2.2, -1.0), c + Vector3(-6.0, 0.6, -5.0), 70.0)
		await _snap("showroom_b")
		_cam(c + Vector3(2.0, 2.2, -0.5), c + Vector3(7.0, 0.6, -5.0), 70.0)
		await _snap("showroom_c")
	# buy an armchair: it lands in the hands, money goes
	var before := Game.wallet
	Game.wallet = maxi(Game.wallet, 100000)
	before = Game.wallet
	Game.request("cozy_buy", ["f_armchair", 0])
	var got := await _until(func() -> bool: return not ItemsExt.held(1).is_empty(), 5.0)
	_check(got and String(ItemsExt.held(1)[0]) == "f_armchair" and Game.wallet == before - CozyFurn.price("f_armchair"), "bought an armchair: in the hands, %s paid" % Defs.money(CozyFurn.price("f_armchair")))
	Game.request("cozy_buy", ["f_sofa", 0])
	await _wait(0.5)
	_check(String(ItemsExt.held(1)[0]) == "f_armchair" and Game.wallet == before - CozyFurn.price("f_armchair"), "a second piece is refused while the hands are full")
	Game._set_carry(1, "")
	await w.leave(p)
	await _wait(0.6)
	_check(w.current == "" and not CozyWorld.inside(p.global_position) and p.global_position.distance_to(dp) < 2.5, "back out on the step of the store")


# ------------------------------------------------------------------ every family, through the real door code
static func _gallery(p: Player) -> void:
	var w := CozyWorld.inst
	var base := p.global_position
	var list := [["small house", {}], ["big house", {}], ["flat", {}], ["office", {}],
		["shop", {"shop_kind": "bakery", "shop_name": "Marlow's Bakery"}], ["shop", {"shop_kind": "bookshop", "shop_name": "Quill Books"}],
		["shop", {"shop_kind": "tailor", "shop_name": "Finch & Son Tailors"}], ["shop", {"shop_kind": "antiques", "shop_name": "Rook Antiques"}],
		["workshop", {"shop_kind": "garage", "shop_name": "Ironbark Motors"}], ["workshop", {"shop_kind": "timber yard", "shop_name": "Tamarack Timber"}],
		["small house", {}], ["big house", {}]]
	var k := 0
	for e: Array in list:
		var fam := String(e[0])
		var info: Dictionary = e[1]
		var key := "test_%d" % k
		w._add_door({"key": key, "pos": base + Vector3(float(k) * 3.0, 0, 6.0), "yaw": 0.0, "family": fam, "info": info, "label": String(info.get("shop_name", "Test %d" % k))})
		var i := int(w._by_key[key])
		p.global_position = base + Vector3(float(k) * 3.0, 0.3, 6.8)
		await _wait(0.3)
		var t0 := Time.get_ticks_msec()
		await w.enter(p, i)
		var ms := Time.get_ticks_msec() - t0
		await _wait(0.5)
		var room: Node3D = w._rooms.get(key)
		_check(room != null and w.current == key and CozyWorld.slot_of(p.global_position) == i and p.is_on_floor(), "%s %d: inside, standing on the floor (%d ms with the fade, %d pieces)" % [fam, k, ms, int(room.get_meta("models", 0)) if room else 0])
		await _room_views(w, "room_%02d_%s" % [k, fam.replace(" ", "_")])
		if fam == "flat":
			await w.enter_unit(p, i, 0)
			await _wait(0.6)
			_check(w._sub != null and p.is_on_floor(), "flat %d: into a flat from the stairwell" % k)
			if w._sub != null:
				await _room_views(w, "room_%02d_flat_unit" % k, w._sub)
		await w.leave(p)
		await _wait(0.3)
		_check(w.current == "" and not w._rooms.has(key) and not CozyWorld.inside(p.global_position), "%s %d: out again, the room is freed" % [fam, k])
		k += 1
	p.global_position = base
	BuildShots._own_view(p)


# ------------------------------------------------------------------ the ranch cabin, furnished
const CABIN_SET := [
	["f_rug", 1.3, -0.2, PI * 0.5, 0], ["f_armchair", 1.6, 0.55, PI * 0.5, 0], ["f_rocking_chair", 1.6, -0.95, PI * 0.5, 0],
	["f_floor_lamp", 2.95, -1.55, 0.0, 0], ["f_sofa", 0.9, 2.25, PI, 0], ["f_christmas_tree", 2.85, 2.2, 0.0, 0],
	["f_table", -0.9, -1.35, 0.0, 0], ["f_chair", -1.3, -0.65, PI, 0], ["f_chair", -0.5, -0.65, PI, 0],
	["f_cook_stove", 1.4, -2.3, 0.0, 0], ["f_chest", -2.8, 0.75, PI * 0.5, 0], ["f_potted_fir", -2.9, 2.3, 0.0, 0],
]


static func _furnish() -> void:
	StartExt.done["cabin_roof"] = true
	StartExt.done["cabin_door"] = true
	var sw := _main.get_tree().root.find_child("StartWorld", true, false)
	if sw != null and sw.has_method("refresh"):
		sw.call("refresh")
	await _wait(0.5)
	var cx := StartExt.xform("cabin")
	var yaw0 := cx.basis.get_euler().y
	# the four bedrolls from the toolbox were carried out already (they lie in the middle of the floor)
	for id: int in (ItemsExt.by_kind.get("bedroll", {}) as Dictionary).keys():
		ItemsExt.remove(id)
	for e: Array in CABIN_SET:
		var pos := cx * Vector3(float(e[1]), 1.2, float(e[2]))
		ItemsExt.spawn(String(e[0]), 1, pos, yaw0 + float(e[3]), int(e[4]))
	await _wait(1.0)


static func _row(kind: String) -> Array:
	for id: int in ItemsExt.by_kind.get(kind, {}):
		return ItemsExt.rows[id]
	return []


static func _cabin(p: Player, alone: bool) -> void:
	await _furnish()
	var cx := StartExt.xform("cabin")
	var n := 0
	for e: Array in CABIN_SET:
		if not _row(String(e[0])).is_empty():
			n += 1
	_check(n == CABIN_SET.size(), "the cabin holds %d of %d placed pieces" % [n, CABIN_SET.size()])
	var floor_y := cx.origin.y + StartDefs.CABIN_FLOOR
	var low := 0
	for e: Array in CABIN_SET:
		var r := _row(String(e[0]))
		if not r.is_empty() and absf(float(r[ItemsExt.I_Y]) - floor_y) > 0.25 and not String(e[0]) in ["f_wall_clock"]:
			low += 1
			print("[cozy] piece off the floor: ", e[0], " y=", r[ItemsExt.I_Y], " floor=", floor_y)
	_check(low == 0 or not StartExt.on, "every piece stands on the cabin floor")
	# light the lamp (host request), check the light
	var lamp := _row("f_floor_lamp")
	p.global_position = Vector3(float(lamp[ItemsExt.I_X]), float(lamp[ItemsExt.I_Y]) + 0.2, float(lamp[ItemsExt.I_Z])) + cx.basis * Vector3(0.9, 0, -0.6)
	await _wait(0.5)
	Game.request("cozy_toggle", [int(lamp[ItemsExt.I_ID])])
	await _wait(1.2)
	lamp = ItemsExt.rows[int(lamp[ItemsExt.I_ID])]
	_check(int(lamp[ItemsExt.I_DATA]) == 1 and CozyWorld.inst._lights.has(int(lamp[ItemsExt.I_ID])), "the floor lamp switched on (light shown)")
	# cook a meal from the ranch storage
	Game.inventory["carrot"] = int(Game.inventory.get("carrot", 0)) + 2
	var stove := _row("f_cook_stove")
	p.global_position = Vector3(float(stove[ItemsExt.I_X]), float(stove[ItemsExt.I_Y]) + 0.2, float(stove[ItemsExt.I_Z])) + cx.basis * Vector3(0, 0, 0.9).rotated(Vector3.UP, 0.0)
	var had := int(Game.inventory.get("carrot", 0))
	p.hunger = 40.0
	Game.request("cozy_cook", [int(stove[ItemsExt.I_ID])])
	await _wait(0.6)
	_check(int(Game.inventory.get("carrot", 0)) == had - 2 and p.hunger > 40.0, "cooked a hot meal from two carrots (hunger %.0f)" % p.hunger)
	# sit in the armchair through the item's own E
	var arm := _row("f_armchair")
	p.global_position = Vector3(float(arm[ItemsExt.I_X]), float(arm[ItemsExt.I_Y]) + 0.2, float(arm[ItemsExt.I_Z])) + Basis(Vector3.UP, float(arm[ItemsExt.I_YAW])) * Vector3(0, 0, 1.0)
	await _wait(0.4)
	_check(CozyFurn.prompt(p, "f_armchair", arm) == "E: Sit down", "the armchair offers a seat")
	CozyFurn.use_it(p, "f_armchair", arm)
	await _wait(0.6)
	_check(p.state == "sit" and CozyWorld.inst.sitting(), "sitting in the armchair")
	var pts := CozyFurn.cozy_points(cx.origin)
	_check(pts >= CozyFurn.WELL_RESTED, "the cabin is cozy: %d comfort points (Well rested from %d)" % [pts, CozyFurn.WELL_RESTED])
	# pictures: from the door, from the hearth
	_cam(cx * Vector3(-1.0, 2.3, 2.05), cx * Vector3(0.6, 0.8, -1.0), 68.0)
	await _snap("cabin_a")
	_cam(cx * Vector3(2.5, 2.4, -2.0), cx * Vector3(-1.5, 0.6, 1.2), 72.0)
	await _snap("cabin_b")
	if alone:
		p.state = "walk"
		await _wait(0.3)
		_check(not CozyWorld.inst.sitting(), "stood up again")
		BuildShots._own_view(p)


# ------------------------------------------------------------------ two players
static func _peer_node(id: int) -> Node3D:
	for o in _main.get_tree().get_nodes_in_group("players"):
		if o is Player and (o as Player).peer_id == id:
			return o
	return null


static func _duo_host(p: Player) -> void:
	await _cabin(p, false)
	var joined := await _until(func() -> bool: return _main.multiplayer.get_peers().size() > 0, 300.0)
	_check(joined, "a friend joined")
	if not joined:
		return
	var fid := int(_main.multiplayer.get_peers()[0])
	# the friend sits on the sofa and switches the lamp off again
	var lamp := _row("f_floor_lamp")
	var sat := await _until(func() -> bool:
		var f := _peer_node(fid)
		return f != null and String(f.get("state")) == "sit" and f.global_position.distance_to(StartExt.xform("cabin").origin) < 5.0, 150.0)
	_check(sat, "the host sees the friend sit on the cabin sofa")
	var off := await _until(func() -> bool: return int((ItemsExt.rows.get(int(lamp[ItemsExt.I_ID]), lamp) as Array)[ItemsExt.I_DATA]) == 0, 60.0)
	_check(off, "the friend switched the floor lamp (host's row changed)")
	var cx := StartExt.xform("cabin")
	_cam(cx * Vector3(-1.0, 2.3, 2.2), cx * Vector3(0.0, 0.7, 0.0), 68.0)
	await _snap("duo_host_a")
	_cam(cx * Vector3(2.4, 2.3, -1.6), cx * Vector3(-1.0, 0.7, 1.6), 68.0)
	await _snap("duo_host_b")
	var bought := await _until(func() -> bool: return String(Game.carry.get(fid, "")).contains("f_bench"), 90.0)
	_check(bought, "the friend bought a bench at Hearth & Home (in his hands on the host)")
	var placed := await _until(func() -> bool:
		var r := _row("f_bench")
		return not r.is_empty() and Vector3(float(r[ItemsExt.I_X]), 0, float(r[ItemsExt.I_Z])).distance_to(Vector3(cx.origin.x, 0, cx.origin.z)) < 4.5, 90.0)
	_check(placed, "the host sees the bench the friend placed in the cabin")
	_cam(cx * Vector3(0.8, 2.3, -0.4), cx * Vector3(-2.0, 0.5, 1.6), 66.0)
	await _snap("duo_host_bench")
	await _wait(6.0)


static func _duo_friend(p: Player) -> void:
	var have := await _until(func() -> bool: return not _row("f_sofa").is_empty() and not _row("f_floor_lamp").is_empty(), 150.0)
	_check(have, "the friend sees the furniture rows from the host")
	if not have:
		return
	await _wait(2.0)
	var sofa := _row("f_sofa")
	var b := Basis(Vector3.UP, float(sofa[ItemsExt.I_YAW]))
	p.global_position = Vector3(float(sofa[ItemsExt.I_X]), float(sofa[ItemsExt.I_Y]) + 0.3, float(sofa[ItemsExt.I_Z])) + b * Vector3(0.3, 0, 1.0)
	await _wait(0.8)
	_check(CozyFurn.prompt(p, "f_sofa", sofa) == "E: Sit down", "the friend gets the sofa's E line")
	CozyFurn.use_it(p, "f_sofa", sofa)
	await _wait(1.0)
	_check(p.state == "sit", "the friend sits on the sofa")
	await _wait(2.0)
	_cam(p.global_position + Basis(Vector3.UP, float(sofa[ItemsExt.I_YAW])) * Vector3(0.4, 1.6, 2.6), p.global_position + Vector3(0, 0.6, 0), 70.0)
	await _snap("duo_friend_sofa")
	BuildShots._own_view(p)
	await _wait(6.0)
	p.state = "walk"
	await _wait(0.5)
	var lamp := _row("f_floor_lamp")
	p.global_position = Vector3(float(lamp[ItemsExt.I_X]), float(lamp[ItemsExt.I_Y]) + 0.3, float(lamp[ItemsExt.I_Z])) + StartExt.xform("cabin").basis * Vector3(-0.9, 0, 0.3)
	await _wait(0.8)
	_check(CozyFurn.prompt(p, "f_floor_lamp", lamp).begins_with("E: Switch the lamp"), "the friend gets the lamp's E line (%s)" % CozyFurn.prompt(p, "f_floor_lamp", lamp))
	Game.request("cozy_toggle", [int(lamp[ItemsExt.I_ID])])
	var off := await _until(func() -> bool: return int(_row("f_floor_lamp")[ItemsExt.I_DATA]) == 0, 10.0)
	_check(off, "the lamp went off for the friend too (row from the host)")
	# into Hearth & Home, buy a bench
	var w := CozyWorld.inst
	var i := int(w._by_key.get(CozyWorld.STORE_KEY, -1))
	var dr := CozyStore.door()
	p.global_position = (dr[0] as Vector3) + Vector3(0, 0.3, 0.9)
	await _wait(0.6)
	await w.enter(p, i)
	await _wait(1.0)
	_check(w.current == CozyWorld.STORE_KEY, "the friend walked into Hearth & Home")
	Game.request("cozy_buy", ["f_bench", 0])
	var got := await _until(func() -> bool: return String(Game.carry.get(Net.my_id(), "")).contains("f_bench"), 8.0)
	_check(got, "the friend holds the bench he bought")
	var sr: Node3D = w._rooms.get(CozyWorld.STORE_KEY)
	if sr != null:
		_cam(sr.global_position + Vector3(-3.0, 2.6, 5.6), p.global_position + Vector3(0, 0.9, 0), 64.0)
	await _snap("duo_friend_bought")
	await w.leave(p)
	await _wait(1.0)
	_check(w.current == "", "the friend is back outside")
	# carry it home and place it in the cabin (the items seat's own put request, as the right mouse button does)
	var cx := StartExt.xform("cabin")
	p.global_position = cx * Vector3(-1.6, 0.8, 1.6)
	await _wait(1.5)
	var spot := cx * Vector3(-2.3, 0.6, 1.95)
	spot.y = ItemsExt.ground_y(spot.x, spot.z, spot.y)
	Game.request("items_put", [spot, cx.basis.get_euler().y + PI])
	var placed := await _until(func() -> bool:
		var r := _row("f_bench")
		return not r.is_empty() and Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z])).distance_to(spot) < 1.2, 8.0)
	_check(placed and String(Game.carry.get(Net.my_id(), "")) == "", "the friend placed the bench in the cabin")
	_cam(cx * Vector3(0.6, 2.2, 0.2), cx * Vector3(-2.2, 0.4, 1.9), 64.0)
	await _snap("duo_friend_placed")
	BuildShots._own_view(p)
	await _wait(10.0)


# ------------------------------------------------------------------ beds bought and placed anywhere, the night skipped
## Host: buys a single and a double bed at Hearth & Home, places them where a player stands (inside the cabin,
## out on open ground, at the barn), checks they are saved, sleeps in the cabin bed while the friend sleeps in
## the double bed outside: the night is skipped for both.
static func _buy_and_put(p: Player, kind: String, at: Vector3, yaw: float) -> int:
	var w := CozyWorld.inst
	var dr := CozyStore.door()
	p.global_position = (dr[0] as Vector3) + Vector3(0, 0.3, 1.0)
	await _wait(0.6)
	await w.enter(p, int(w._by_key.get(CozyWorld.STORE_KEY, -1)))
	await _wait(0.6)
	Game.request("cozy_buy", [kind, 0])
	await _wait(0.5)
	var got := String(Game.carry.get(1, "")).contains(kind)
	await w.leave(p)
	await _wait(0.5)
	p.global_position = at + Basis(Vector3.UP, yaw) * Vector3(1.6, 0.4, 1.6)
	await _wait(1.0)
	var before: Dictionary = (ItemsExt.by_kind.get(kind, {}) as Dictionary).duplicate()
	var spot := at
	spot.y = ItemsExt.ground_y(at.x, at.z, at.y + 0.6)
	Game.request("items_put", [spot, yaw])
	await _wait(0.6)
	for id: int in (ItemsExt.by_kind.get(kind, {}) as Dictionary):
		if not before.has(id):
			var r: Array = ItemsExt.rows[id]
			var rp := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
			_check(got and rp.distance_to(spot) < 0.8, "%s bought and placed at %s (lies at %s, %.2f m off)" % [kind, str(spot.snapped(Vector3.ONE * 0.01)), str(rp.snapped(Vector3.ONE * 0.01)), rp.distance_to(spot)])
			return id
	_check(false, "%s bought (%s) and placed at %s (%s)" % [kind, got, str(spot), _toast])
	return 0


static func _beds_host(p: Player) -> void:
	Game.wallet = maxi(Game.wallet, 200000)
	for id: int in (ItemsExt.by_kind.get("bedroll", {}) as Dictionary).keys():
		ItemsExt.remove(id)
	var cx := StartExt.xform("cabin")
	var y0 := cx.basis.get_euler().y
	var in_cabin := await _buy_and_put(p, "f_bed", cx * Vector3(1.3, 0.6, 0.4), y0 + PI * 0.5)
	var outside := await _buy_and_put(p, "f_bed_double", cx * Vector3(0.0, 0.0, 9.0), y0)
	var bx := StartExt.xform("barn")
	var at_barn := await _buy_and_put(p, "f_bed", bx * Vector3(2.0, 0.0, 9.0), bx.basis.get_euler().y)
	var floor_y := cx.origin.y + StartDefs.CABIN_FLOOR
	if in_cabin > 0:
		_check(absf(float(ItemsExt.rows[in_cabin][ItemsExt.I_Y]) - floor_y) < 0.2 or not StartExt.on, "the cabin bed stands on the cabin floor")
	# saved: the rows go through the save state and come back the same
	var st := ItemsExt.state()
	var n0 := (ItemsExt.by_kind.get("f_bed", {}) as Dictionary).size() + (ItemsExt.by_kind.get("f_bed_double", {}) as Dictionary).size()
	ItemsExt.apply_state(JSON.parse_string(JSON.stringify(st)))
	await _wait(0.5)
	var n1 := (ItemsExt.by_kind.get("f_bed", {}) as Dictionary).size() + (ItemsExt.by_kind.get("f_bed_double", {}) as Dictionary).size()
	_check(n0 >= 3 and n0 == n1 and ItemsExt.rows.has(outside) and ItemsExt.rows.has(at_barn), "the beds are saved and load back (%d beds)" % n1)
	_cam(cx * Vector3(-1.0, 2.3, 2.05), cx * Vector3(1.3, 0.5, 0.4), 68.0)
	await _snap("beds_cabin")
	_cam(cx * Vector3(4.0, 3.0, 13.0), cx * Vector3(0.0, 0.5, 9.0), 60.0)
	await _snap("beds_outside")
	# the night: the host in the cabin bed, the friend in the double bed outside
	var joined := await _until(func() -> bool: return _main.multiplayer.get_peers().size() > 0, 240.0)
	_check(joined, "beds: a friend joined")
	if not joined or in_cabin <= 0:
		return
	var day0 := Game.day
	var r: Array = ItemsExt.rows[in_cabin]
	p.global_position = Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]) + 0.3, float(r[ItemsExt.I_Z])) + Basis(Vector3.UP, float(r[ItemsExt.I_YAW])) * Vector3(1.4, 0, 0)
	await _wait(0.6)
	_check(CozyFurn.prompt(p, "f_bed", r) == "E: Sleep in the bed", "the cabin bed offers sleep")
	CozyFurn.use_it(p, "f_bed", r)
	var asleep := await _until(func() -> bool: return Game.sleeping.has(1), 15.0)
	_check(asleep and p.state == "sleep", "the host lies in the bought bed and counts for the night")
	var morning := await _until(func() -> bool: return Game.day > day0, 150.0)
	_check(morning, "both in bought beds: the night is skipped (day %d -> %d)" % [day0, Game.day])
	_cam(cx * Vector3(-1.0, 2.3, 2.05), cx * Vector3(1.3, 0.5, 0.4), 68.0)
	await _snap("beds_host_asleep")
	await _wait(8.0)


static func _beds_friend(p: Player) -> void:
	var ok := await _until(func() -> bool: return not _row("f_bed_double").is_empty() and (ItemsExt.by_kind.get("f_bed", {}) as Dictionary).size() >= 2, 200.0)
	_check(ok, "the friend sees the bought beds")
	if not ok:
		return
	await _wait(3.0)
	var day0 := Game.day
	var r := _row("f_bed_double")
	p.global_position = Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]) + 0.3, float(r[ItemsExt.I_Z])) + Basis(Vector3.UP, float(r[ItemsExt.I_YAW])) * Vector3(1.6, 0, 0)
	await _wait(0.8)
	_check(CozyFurn.prompt(p, "f_bed_double", r) == "E: Sleep in the bed", "the double bed offers the friend sleep")
	CozyFurn.use_it(p, "f_bed_double", r)
	var asleep := await _until(func() -> bool: return p.state == "sleep", 10.0)
	_check(asleep, "the friend lies down in the double bed")
	_cam(p.global_position + Vector3(2.5, 2.2, 2.5), p.global_position, 60.0)
	await _snap("beds_friend_asleep")
	BuildShots._own_view(p)
	var morning := await _until(func() -> bool: return Game.day > day0, 150.0)
	_check(morning, "the friend wakes to the next morning (day %d -> %d)" % [day0, Game.day])
	await _wait(6.0)


# ------------------------------------------------------------------ nothing stays in a town room
## In a visitor-only room: placing is refused (the host checks), dropping puts the thing on the doorstep.
static func _no_leaving(p: Player, w: CozyWorld, i: int) -> void:
	ItemsExt.give(1, "f_chair", 1)
	await _wait(0.4)
	_check(String(Game.carry.get(1, "")).contains("f_chair"), "inside: holding a chair to try")
	Game.request("items_put", [p.global_position + Vector3(0, 0, -1.2), 0.0])
	await _wait(0.5)
	_check(String(Game.carry.get(1, "")).contains("f_chair") and _toast.begins_with("Nothing can be left here"), "inside: placing is refused (%s)" % _toast)
	var before := (ItemsExt.by_kind.get("f_chair", {}) as Dictionary).size()
	Game.request("items_drop")
	await _wait(0.6)
	var ok := false
	var d: Dictionary = w.doors[i]
	for id: int in (ItemsExt.by_kind.get("f_chair", {}) as Dictionary):
		var r: Array = ItemsExt.rows[id]
		var rp := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		if not CozyWorld.inside(rp) and rp.distance_to(d.pos) < 3.5:
			ok = true
	_check(ok and String(Game.carry.get(1, "")) == "" and (ItemsExt.by_kind.get("f_chair", {}) as Dictionary).size() > before, "inside: a dropped chair lands on the doorstep outside")
	var in_room := 0
	for id2: int in ItemsExt.rows:
		var r2: Array = ItemsExt.rows[id2]
		if CozyWorld.inside(Vector3(float(r2[ItemsExt.I_X]), float(r2[ItemsExt.I_Y]), float(r2[ItemsExt.I_Z]))):
			in_room += 1
	_check(in_room == 0, "no item row lies in a town room (%d)" % in_room)


# ------------------------------------------------------------------ a friend joins while the host is in a room
## Host side of the late-joiner check (with the standard --flow-test friend): the host walks into a house and
## stays there while the friend joins and runs his flow; then comes out. tools/dev/cozy_late.sh starts the friend
## when the line "[cozy] LATE inside" appears.
static func _late_host(p: Player) -> void:
	var w := CozyWorld.inst
	var pick := -1
	for i in w.doors.size():
		if String(w.doors[i].family) == "small house":
			pick = i
			break
	if pick < 0:
		_check(false, "late: a house to wait in")
		return
	var d: Dictionary = w.doors[pick]
	CozyWorld.settle_ground(d.pos)
	p.global_position = (d.pos as Vector3) + Basis(Vector3.UP, float(d.yaw)) * Vector3(0, 0.4, 1.2)
	await _wait(2.0)
	await w.enter(p, pick)
	await _wait(1.0)
	_check(w.current == String(d.key), "late: the host is inside %s" % String(d.label))
	print("[cozy] LATE inside")
	var joined := await _until(func() -> bool: return _main.multiplayer.get_peers().size() > 0, 300.0)
	_check(joined, "late: a friend joined while the host was inside")
	if not joined:
		return
	var fid := int(_main.multiplayer.get_peers()[0])
	var seen := await _until(func() -> bool: return _peer_node(fid) != null, 60.0)
	_check(seen, "late: the friend's player stands in the host's world")
	await _wait(5.0)
	var f := _peer_node(fid)
	_check(f != null and not f.visible and w.current == String(d.key), "late: the friend (outside) is not drawn in the host's room")
	_cam(w._rooms[w.current].global_position + Vector3(2.0, 2.2, 2.0), p.global_position + Vector3(0, 1.0, 0), 66.0)
	await _snap("late_host_inside")
	BuildShots._own_view(p)
	await _wait(150.0)
	_check(CozyWorld.inside(p.global_position) or p.state == "sleep", "late: the host was left alone in the room by the friend's flow")
	if w.current != "":
		await w.leave(p)
		await _wait(1.5)
		_check(w.current == "" and p.is_on_floor(), "late: the host stepped out onto solid ground")
		var f2 := _peer_node(fid)
		_check(f2 == null or not f2.has_meta("cozy_hid"), "late: outside again, the friend is drawn")
	await _wait(60.0)


# ------------------------------------------------------------------ the new map: real doors
static func _map(p: Player) -> void:
	var w := CozyWorld.inst
	var count: Dictionary = {}
	for d: Dictionary in w.doors:
		count[d.family] = int(count.get(d.family, 0)) + 1
	print("[cozy] doors by family: ", count)
	_check(w.doors.size() > 300, "the new map has %d doors" % w.doors.size())
	var dr := CozyStore.door()
	var sb := Basis(Vector3.UP, float(dr[1]))
	p.global_position = (dr[0] as Vector3) + sb * Vector3(0, 0.3, 2.0)
	await _wait(3.0)
	_cam((dr[0] as Vector3) + sb * Vector3(6.0, 4.0, 16.0), (dr[0] as Vector3) + Vector3(0, 3.0, 0), 60.0)
	await _snap("map_store_front")
	var want := [["small house", ""], ["big house", ""], ["flat", ""], ["office", ""], ["shop", "bread"], ["shop", "books"], ["shop", ""], ["workshop", ""]]
	var used: Dictionary = {}
	var k := 0
	for wnt: Array in want:
		var pick := -1
		for i in w.doors.size():
			var d: Dictionary = w.doors[i]
			if String(d.family) != String(wnt[0]) or used.has(i):
				continue
			if String(wnt[1]) != "" and CozyRooms.shop_theme(String((d.info as Dictionary).get("shop_kind", ""))) != String(wnt[1]):
				continue
			if (i * 7 + k * 13) % 5 != 0 and String(wnt[1]) == "" and i < w.doors.size() - 10:
				continue
			pick = i
			break
		if pick < 0:
			print("[cozy] no door for ", wnt)
			continue
		used[pick] = true
		var d2: Dictionary = w.doors[pick]
		var dp: Vector3 = d2.pos
		var b := Basis(Vector3.UP, float(d2.yaw))
		CozyWorld.settle_ground(dp)
		p.global_position = dp + b * Vector3(0, 0.4, 1.2)
		p.rotation.y = float(d2.yaw) + PI
		await _wait(2.5)
		p.call("_update_interact_target")
		var tag := "map_%d_%s" % [k, String(d2.family).replace(" ", "_")]
		_check(_prompt.begins_with("E: Go inside"), "%s %s: the door's E line '%s'" % [d2.key, d2.family, _prompt])
		_cam(dp + b * Vector3(2.5, 2.6, 7.5), dp + Vector3(0, 1.6, 0), 60.0)
		await _snap(tag + "_door")
		await w.enter(p, pick)
		await _wait(0.8)
		_check(w.current == String(d2.key) and p.is_on_floor(), "%s: inside %s (%s)" % [tag, String(d2.label), String((d2.info as Dictionary).get("shop_kind", ""))])
		await _room_views(w, tag)
		if k == 0:
			await _no_leaving(p, w, pick)
		if String(d2.family) == "flat":
			await w.enter_unit(p, pick, 1)
			await _wait(0.8)
			_check(w._sub != null and CozyWorld.slot_of(p.global_position) == pick and p.is_on_floor(), "%s: up the stairs into a flat" % tag)
			if w._sub != null:
				await _room_views(w, tag + "_unit", w._sub)
			var lobby: Node3D = w._rooms.get(w.current)
			await w.leave_unit(p, lobby.global_position + ((lobby.get_meta("units") as Array)[1][0] as Vector3) if lobby else p.global_position)
			await _wait(0.6)
			_check(w._sub == null and w.current == String(d2.key), "%s: back in the stairwell" % tag)
		await w.leave(p)
		await _wait(0.8)
		_check(w.current == "" and p.global_position.distance_to(dp) < 2.5, "%s: back on the step outside" % tag)
		k += 1
	BuildShots._own_view(p)
