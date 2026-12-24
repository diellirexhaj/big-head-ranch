class_name StartShots
extends RefCounted
## Start seat: the picture tour and the two-player check. Every step is played the way a player plays it: the
## player is put in front of the thing and a real E key press (or a held E at the saw bench) does the work.
##   --shot ext_start        one player, a new run-down ranch (-- --rundown --new --yard): arrival to the first
##                           night in the repaired cabin, pictures in shots/full/start_*.png
##   --shot ext_start_host   host of the two-player check; ext_start_friend = the friend (joins late)
##   --shot ext_start_test   the rule checks only

static var _fails := 0
static var _prompt := ""
static var _toast := ""
static var _main: Node = null


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	_main = main
	await tree.process_frame
	if mode == "start_test":
		var f := StartExt.selftest()
		print("[start] SELFTEST ", "PASS" if f.is_empty() else "FAIL: " + "; ".join(f))
		tree.quit()
		return
	var p := player as Player
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_fails = 0
	Events.interact_prompt.connect(func(t: String) -> void: _prompt = t)
	Events.toast.connect(func(t: String) -> void: _toast = t)
	match mode:
		"start_host":
			await _host(main, p)
		"start_friend":
			await _friend(main, p)
		"start_looks":
			await _looks(main, p)
		"start_eggs":
			await _eggs(main, p)
		"start_more":
			await _more(main, p)
		"start_save":
			await _save(main, p)
		"start_load":
			await _load(main, p)
		"start_guest":
			await _guest(main, p)
		"start_duo":
			var joined := await _until(func() -> bool: return Net.is_online() and main.multiplayer.get_peers().size() > 0, 240.0)
			_check(joined, "duo: a friend joined")
			await _wait(4.0)
			await _tour(main, p)
			# the friend still collects the morning's eggs: stay until he has gone (or a minute)
			await _until(func() -> bool: return main.multiplayer.get_peers().is_empty(), 60.0)
		_:
			await _tour(main, p)
	print("[start] DONE fails=", _fails)
	tree.quit()


# ------------------------------------------------------------------ helpers
static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[start] PASS ", what)
	else:
		_fails += 1
		print("[start] FAIL ", what)


static func _wait(sec: float) -> void:
	await _main.get_tree().create_timer(sec).timeout


static func _frames(n: int) -> void:
	for i in n:
		await _main.get_tree().process_frame


static func _snap(n: String, ui: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_main.ui.visible = ui
	await _frames(4)
	_main.get_viewport().get_texture().get_image().save_png(("res://shots/full/start_nm_%s.png" if MapPlan.on() else "res://shots/full/start_%s.png") % n)
	print("[start] saved start_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_main.ui.visible = false


static func _ground(v: Vector3) -> Vector3:
	return Vector3(v.x, StartExt.ground(v.x, v.z), v.z)


## Stand at `at` (on the ground or a floor at its height) and look at `look`.
static func _go(p: Player, at: Vector3, look: Vector3) -> void:
	var y := maxf(at.y, StartExt.ground(at.x, at.z))
	p.global_position = Vector3(at.x, y + 0.3, at.z)
	p.velocity = Vector3.ZERO
	var yaw := atan2(-(look.x - at.x), -(look.z - at.z))
	p.rotation.y = yaw
	p.set("_facing", yaw)
	p._yaw = yaw
	await _wait(0.45)
	p._update_interact_target()


## A real E: wait until the prompt starts with `want`, press E (hold it `hold` seconds), let go.
static func _press(p: Player, want: String, hold: float = 0.0) -> bool:
	var t := 0.0
	while not _prompt.begins_with(want) and t < 2.0:
		p._update_interact_target()
		await _wait(0.1)
		t += 0.1
	if not _prompt.begins_with(want):
		_check(false, "the prompt says '%s' (it says '%s')" % [want, _prompt])
		return false
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(2)
	if hold > 0.0:
		await _wait(hold)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_E
	up.keycode = KEY_E
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.35)
	return true


static func _held(p: Player) -> Array:
	return ItemsExt.held(p.peer_id) if p != null and is_instance_valid(p) else []


static func _until(ok: Callable, sec: float) -> bool:
	var t := 0.0
	while not ok.call() and t < sec:
		await _wait(0.1)
		t += 0.1
	return ok.call()


## One short tap of a key.
static func _key_tap(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _wait(0.15)


## Walk in through the cabin door from the porch with a real W key (the way a player comes home).
static func _walk_in(p: Player) -> void:
	var cx := StartExt.xform("cabin")
	var door: Vector3 = StartDefs.CABIN.cabin_door
	await _go(p, cx * Vector3(door.x, StartDefs.CABIN_FLOOR, 4.2), cx * Vector3(door.x, StartDefs.CABIN_FLOOR, 0.0))
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(1.1)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_W
	up.keycode = KEY_W
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.6)
	var loc := cx.affine_inverse() * p.global_position
	_check(loc.z < 2.3 and absf(loc.x) < 3.4 and loc.y > 0.2, "W through the door: the player walked into the cabin (cabin metres %s)" % str(loc.snapped(Vector3(0.1, 0.1, 0.1))))


## The room seen from the open door: the three beds, table, rug, lamp, stove.
static func _snap_inside(n: String) -> void:
	var cx := StartExt.xform("cabin")
	var door: Vector3 = StartDefs.CABIN.cabin_door
	BuildShots._cam(_main, cx * Vector3(door.x + 0.1, 1.85, 2.45), cx * Vector3(0.2, 0.7, -1.6), 72.0)
	await _snap(n)
	BuildShots._own_view(_main.get_tree().get_first_node_in_group("local_player") as Player)


## In front of a thing of the cabin (model metres), looking at it.
static func _cabin_go(p: Player, local: Vector3, toward: Vector3) -> void:
	var cx := StartExt.xform("cabin")
	await _go(p, cx * (local + toward), cx * local)


static func _rubble() -> Vector3:
	return StartExt.point("barn", StartDefs.BARN.rubble_planks)


## Fetch planks from the barn rubble (E takes up to three).
static func _planks(p: Player) -> void:
	var at := _rubble()
	await _go(p, at + StartExt.xform("barn").basis * Vector3(0, 0, 1.6), at)
	await _press(p, "E: Take")


## Walk up to a repair, bring what is in the hands, hammer until it is done (or `blows` times).
static func _repair(p: Player, id: String, blows: int = 99) -> void:
	var at := StartExt.repair_pos(id)
	var cx := StartExt.xform("cabin")
	var stand := at + (cx.basis * (Vector3(-1.3, 0, 0) if id == "cabin_roof" else Vector3(0, 0, 1.4)) if id.begins_with("cabin") else Vector3(0, 0, 1.4))
	if id.begins_with("coop"):
		stand = at + (at - StartExt.xform("coop").origin).normalized() * 1.2
	elif id == "mailbox":
		stand = at + Vector3(-1.4, 0, 0)
	await _go(p, stand, at)
	if not _held(p).is_empty() and String(_held(p)[0]) in ["wood", "stone"] and StartExt.missing(id) != [0, 0]:
		await _press(p, "E: Bring")
	var n := 0
	while not StartExt.is_done(id) and n < blows and n < 40:
		var pressed: bool = await _press(p, "E: Hammer")
		if not pressed:
			break
		await _wait(0.3)
		n += 1


# ------------------------------------------------------------------ one player: arrival to the first night
static func _tour(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "a new ranch begins run-down (start with -- --rundown --new)")
	if not ok:
		return
	if main.multiplayer.get_peers().is_empty():   # (the rule checks change the world for a moment: alone only)
		var tests := StartExt.selftest()
		_check(tests.is_empty(), "the rule checks: " + ("all pass" if tests.is_empty() else "; ".join(tests)))
	_check(Game.wallet == Defs.FULL_START_WALLET and Game.loan == Defs.FULL_START_DEBT, "arrival: $250 in the wallet, $10,000 debt")
	_check(Game.day == 1 and Game.minutes >= Defs.FULL_START_HOUR * 60.0 - 1.0 and Game.minutes < 9.0 * 60.0, "arrival in the morning of day 1, from 07:00 (now %02d:%02d)" % [int(Game.minutes) / 60, int(Game.minutes) % 60])
	Game.minutes = 9.0 * 60.0
	await _wait(1.5)
	var cx := StartExt.xform("cabin")
	var gate := _ground(RanchSpots.GATE)
	# --- what you see on arrival
	BuildShots._cam(main, gate + Vector3(4.0, 9.0, 14.0), cx.origin + Vector3(0, 1.0, 0), 60.0)
	await _snap("01_arrival")
	BuildShots._cam(main, cx * Vector3(5.5, 3.2, 12.5), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("02_cabin_broken")
	var bx := StartExt.xform("barn")
	BuildShots._cam(main, bx * Vector3(9.0, 6.0, 16.0), bx * Vector3(0, 1.0, 0), 55.0)
	await _snap("03_barn_rubble")
	var ox := StartExt.xform("coop")
	BuildShots._cam(main, ox * Vector3(4.5, 3.5, 7.5), ox.origin + Vector3(0, 0.8, 0), 55.0)
	await _snap("04_coop_broken")
	var mb := StartExt.xform("mailbox")
	BuildShots._cam(main, mb * Vector3(-2.5, 1.6, 3.5), mb.origin + Vector3(0, 0.5, 0), 55.0)
	await _snap("05_mailbox_fallen")
	var sx := StartExt.xform("saw")
	BuildShots._cam(main, sx * Vector3(-3.0, 2.2, -2.2), sx.origin + Vector3(0, 0.7, 0), 55.0)
	await _snap("06_saw_bench")
	BuildShots._own_view(p)
	# --- Grandpa's cabin is furnished from the first minute: three beds, table and chairs, rug, lamp
	_check(StartExt.cabin_beds() == 3, "three beds in Grandpa's cabin (%d): his own and two single beds" % StartExt.cabin_beds())
	await _walk_in(p)
	await _snap_inside("07a_inside_from_door_day")
	# --- inside: the coffee tin and the toolbox (E)
	await _cabin_go(p, StartDefs.CABIN.cabin_shelf, Vector3(0.0, 0.0, 1.0))
	await _snap("07_inside_tin_prompt", true)
	BuildShots._cam(main, cx * Vector3(1.4, 1.9, 1.6), StartExt.tin_pos() + Vector3(0, StartDefs.SHELF_TOP, 0), 50.0)
	await _snap("07b_tin_on_shelf")
	BuildShots._own_view(p)
	await _press(p, "E: Take Grandpa's coffee tin")
	await _until(func() -> bool: return StartExt.took.has("coffee_tin"), 2.0)
	_check(Game.wallet == Defs.FULL_START_WALLET + Defs.FULL_COFFEE_TIN, "E at the shelf: the coffee tin gives $350 (wallet %s)" % Defs.money(Game.wallet))
	await _cabin_go(p, StartDefs.CABIN.toolbox, Vector3(-1.0, 0.0, 0.0))
	await _press(p, "E: Open Grandpa's toolbox")
	await _until(func() -> bool: return StartExt.took.has("toolbox"), 2.0)
	await _wait(0.6)
	var tb := StartExt.point("cabin", StartDefs.CABIN.toolbox)
	_check(ItemsExt.count_near(StartExt.point("cabin", StartDefs.CABIN.cabin_stove), "bucket", 2.6) == 2 and ItemsExt.count_near(tb, "bedroll", 5.0) == 4, "E at the toolbox: 2 buckets by the stove, 4 bedrolls by the front wall")
	# at every bedroll E reads "Sleep on the bedroll" (nothing else lies on top of them)
	var rolls_ok := 0
	for rid: int in (ItemsExt.by_kind.get("bedroll", {}) as Dictionary):
		var rr: Array = ItemsExt.rows[rid]
		var rp := Vector3(float(rr[ItemsExt.I_X]), float(rr[ItemsExt.I_Y]), float(rr[ItemsExt.I_Z]))
		await _go(p, rp + cx.basis * Vector3(0, 0, -0.5), rp)
		p._update_interact_target()
		await _wait(0.2)
		if _prompt.begins_with("E: Sleep on the bedroll"):
			rolls_ok += 1
		else:
			print("[start] at a bedroll E says '%s'" % _prompt)
	_check(rolls_ok == 4, "E at each of the four bedrolls reads 'Sleep on the bedroll' (%d of 4)" % rolls_ok)
	BuildShots._cam(main, cx * Vector3(-0.6, 2.0, 2.4), tb + Vector3(-0.6, 0.3, -0.4), 62.0)
	await _snap("08_toolbox_open")
	BuildShots._own_view(p)
	# --- the roof: planks from the rubble, two loads of three, then twelve blows
	for load in 2:
		await _planks(p)
		_check(not _held(p).is_empty() and String(_held(p)[0]) == "wood" and int(_held(p)[1]) == 3, "E at the barn rubble: 3 planks in the hands")
		if load == 0:
			BuildShots._cam(main, p.global_position + Vector3(2.5, 2.0, 3.0), p.global_position + Vector3(0, 1.0, 0), 55.0)
			await _snap("09_planks_from_rubble")
			BuildShots._own_view(p)
		var at := StartExt.repair_pos("cabin_roof")
		await _go(p, at + cx.basis * Vector3(-1.3, 0, 0), at)
		if load == 0:
			await _snap("10_roof_prompt", true)
		await _press(p, "E: Bring 3 planks to the cabin roof")
		await _wait(0.3)
	_check(StartExt.missing("cabin_roof") == [0, 0], "six planks are at the roof")
	await _repair(p, "cabin_roof")
	_check(StartExt.is_done("cabin_roof"), "twelve E presses hammered the roof shut")
	BuildShots._cam(main, cx * Vector3(5.5, 6.5, 9.0), cx * Vector3(0, 3.5, 0), 55.0)
	await _snap("11_roof_patched")
	BuildShots._own_view(p)
	# --- door (2), mailbox (1), three coop gaps (1 each)
	await _planks(p)
	await _repair(p, "cabin_door")
	_check(StartExt.is_done("cabin_door"), "the cabin door hangs (2 planks, 4 blows)")
	await _repair(p, "mailbox")
	_check(StartExt.is_done("mailbox"), "the mailbox stands (1 plank, 2 blows)")
	await _planks(p)
	for g: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3"]:
		await _repair(p, g)
	_check(StartExt.is_done("coop_gap_1") and StartExt.is_done("coop_gap_2") and StartExt.is_done("coop_gap_3"), "the coop fence is whole (3 gaps)")
	BuildShots._cam(main, ox * Vector3(4.5, 3.5, 7.5), ox.origin + Vector3(0, 0.8, 0), 55.0)
	await _snap("12_coop_mended")
	BuildShots._cam(main, mb * Vector3(-2.5, 1.6, 3.5), mb.origin + Vector3(0, 0.6, 0), 55.0)
	await _snap("13_mailbox_standing")
	BuildShots._own_view(p)
	# --- a log from the woodpile into the stove
	var wp := StartExt.woodpile_pos()
	await _go(p, wp + Vector3(1.6, 0, 0), wp)
	await _press(p, "E: Take")
	_check(not _held(p).is_empty() and String(_held(p)[0]) == "log", "E at the woodpile: a log on the shoulder")
	await _cabin_go(p, StartDefs.CABIN.cabin_stove, Vector3(-1.1, 0.0, 0.0))
	await _press(p, "E: Light the stove")
	await _until(func() -> bool: return StartExt.stove, 2.0)
	_check(StartExt.stove, "E at the stove with a log: it burns")
	# --- the fuel can from the shed into the pickup
	var sh := StartExt.xform("shed").origin + Vector3(0, 0, 1.2)
	await _go(p, sh + Vector3(-1.4, 0, 0), sh)
	await _press(p, "E: Pick up")
	_check(not _held(p).is_empty() and String(_held(p)[0]) == "jerry_can", "E in front of the shed: the fuel can in the hands")
	var car := (main.world as Node).call("get_vehicle", StartExt.truck) as Node3D
	if car:
		await _go(p, car.global_position + car.global_transform.basis.x * 2.2, car.global_position)
		await _press(p, "E: Pour the fuel can")
		var fuel_ok := await _until(func() -> bool: return float(car.get("fuel")) > 0.7, 3.0)
		_check(fuel_ok, "E at the pickup: three quarters of a tank")
	# --- the saw bench: a log from the woodpile, held E saws it into four planks
	await _go(p, wp + Vector3(1.6, 0, 0), wp)
	await _press(p, "E: Take")
	await _go(p, sx * (StartDefs.SAW.saw_use * 1.6), sx.origin)
	await _press(p, "E: Put the log on the saw bench")
	await _until(func() -> bool: return StartExt.saw_log, 2.0)
	var out := sx * StartDefs.SAW.plank_out
	var before := ItemsExt.count_near(out, "wood", 2.5)
	BuildShots._cam(main, sx * Vector3(-3.0, 2.2, -2.2), sx.origin + Vector3(0, 0.8, 0), 55.0)
	await _press(p, "Hold E: Saw the log", 4.6)
	await _until(func() -> bool: return ItemsExt.count_near(out, "wood", 2.5) >= before + 4, 3.0)
	_check(ItemsExt.count_near(out, "wood", 2.5) == before + StartDefs.PLANKS_PER_LOG, "holding E 4 s at the saw bench: 1 log made 4 planks")
	await _snap("14_sawn_planks")
	BuildShots._own_view(p)
	# --- evening: the cabin from outside, the stove light inside, then bed
	Game.minutes = 21.0 * 60.0 + 40.0
	await _wait(1.5)
	BuildShots._cam(main, cx * Vector3(6.0, 3.0, 11.0), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("15_cabin_night")
	BuildShots._cam(main, cx * Vector3(-0.5, 2.2, 2.4), cx * Vector3(1.5, 0.8, -0.5), 65.0)
	await _snap("16_inside_night_stove")
	await _snap_inside("16b_inside_from_door_night")
	BuildShots._own_view(p)
	var day := Game.day
	await _cabin_go(p, StartDefs.CABIN.cabin_bed, Vector3(1.2, 0.0, 0.0))
	await _snap("17_bed_prompt", true)
	await _press(p, "E: Sleep in Grandpa's bed")
	var slept := await _until(func() -> bool: return Game.day > day, 25.0)
	_check(slept, "E at Grandpa's bed: the night was slept through (day %d)" % Game.day)
	await _wait(2.0)
	BuildShots._cam(main, gate + Vector3(4.0, 9.0, 14.0), cx.origin + Vector3(0, 1.0, 0), 60.0)
	await _snap("18_morning_after")
	BuildShots._cam(main, cx * Vector3(5.5, 3.2, 12.5), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("19_cabin_mended")


# ------------------------------------------------------------------ two players (the friend joins late)
## Host: the tin and the roof alone, then waits for the friend to hang the door; at night both sleep.
static func _host(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "host: a new ranch begins run-down")
	if not ok:
		return
	Game.minutes = 9.0 * 60.0
	await _cabin_go(p, StartDefs.CABIN.cabin_shelf, Vector3(0.0, 0.0, 1.0))
	await _press(p, "E: Take Grandpa's coffee tin")
	var cx := StartExt.xform("cabin")
	for load in 2:
		await _planks(p)
		var at := StartExt.repair_pos("cabin_roof")
		await _go(p, at + cx.basis * Vector3(-1.3, 0, 0), at)
		await _press(p, "E: Bring 3 planks to the cabin roof")
	await _repair(p, "cabin_roof")
	_check(StartExt.is_done("cabin_roof"), "host: the roof is patched")
	print("[start] host: roof done, waiting for a friend")
	var friend := await _until(func() -> bool: return Net.is_online() and main.multiplayer.get_peers().size() > 0, 200.0)
	_check(friend, "host: a friend joined")
	var door := await _until(func() -> bool: return StartExt.is_done("cabin_door"), 120.0)
	_check(door, "host: the friend's door is hung on the host too")
	var gate := await _until(func() -> bool: return StartExt.is_done("mailbox"), 30.0)
	_check(gate, "host: the friend's mailbox stands on the host too")
	Game.minutes = 21.0 * 60.0 + 40.0
	await _wait(1.0)
	BuildShots._cam(main, cx * Vector3(5.5, 3.2, 12.5), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("2p_host_cabin")
	BuildShots._own_view(p)
	var day := Game.day
	await _cabin_go(p, StartDefs.CABIN.cabin_bed, Vector3(1.2, 0.0, 0.0))
	await _press(p, "E: Sleep in Grandpa's bed")
	var slept := await _until(func() -> bool: return Game.day > day, 60.0)
	_check(slept, "host: both slept (the host in the bed, the friend on a bedroll): day %d" % Game.day)
	await _wait(4.0)


## Friend: joins late, sees what the host did, hangs the door and mends the mailbox, sleeps on a bedroll.
static func _friend(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null and StartExt.is_done("cabin_roof"), 90.0)
	_check(ok, "friend (late join): the host's run-down ranch with the patched roof arrived")
	if not ok:
		return
	_check(StartExt.took.has("coffee_tin") and Game.wallet == Defs.FULL_START_WALLET + Defs.FULL_COFFEE_TIN, "friend: the tin is gone and the wallet shows $600 (%s)" % Defs.money(Game.wallet))
	var w := StartExt.world as StartWorld
	_check(w != null and String(w._shown.get("patch2", "")) == "cabin_patch_roof_2" and String(w._shown.get("barn", "")) == "barn_stage0_rubble", "friend: the patched roof and the barn rubble are drawn")
	_check(main.world.get_node_or_null("Ranch/FinishedRanch") == null, "friend: today's finished house and barn are gone")
	var cx := StartExt.xform("cabin")
	BuildShots._cam(main, cx * Vector3(5.5, 3.2, 12.5), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("2p_friend_sees_roof")
	BuildShots._own_view(p)
	await _planks(p)
	_check(not _held(p).is_empty() and String(_held(p)[0]) == "wood", "friend: E at the rubble gives planks")
	await _repair(p, "cabin_door")
	var door := await _until(func() -> bool: return StartExt.is_done("cabin_door"), 5.0)
	_check(door, "friend: the door hangs (brought and hammered by the friend)")
	await _repair(p, "mailbox")
	var mb := await _until(func() -> bool: return StartExt.is_done("mailbox"), 5.0)
	_check(mb, "friend: the mailbox stands")
	await _cabin_go(p, StartDefs.CABIN.toolbox, Vector3(-1.0, 0.0, 0.0))
	await _press(p, "E: Open Grandpa's toolbox")
	var tb := await _until(func() -> bool: return StartExt.took.has("toolbox"), 5.0)
	_check(tb, "friend: E opened the toolbox for the whole ranch")
	await _wait(1.0)
	# night: lie down on one of Grandpa's bedrolls by the toolbox
	var night := await _until(func() -> bool: return Game.minutes > 21.0 * 60.0 or Game.minutes < 5.0 * 60.0, 60.0)
	_check(night, "friend: the host made it night")
	var day := Game.day
	var bid := ItemsExt.nearest(StartExt.point("cabin", StartDefs.CABIN.toolbox), "bedroll", 4.0)
	if bid == 0:
		_check(false, "friend: no bedroll by the toolbox (the host opened it?)")
		await _cabin_go(p, StartDefs.CABIN.cabin_bed, Vector3(1.2, 0.0, 0.0))
		await _press(p, "E: Sleep")
	else:
		var r := ItemsExt.row_of(bid)
		var at := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		await _go(p, at + (cx.basis * Vector3(0.9, 0, 0)), at)
		await _press(p, "E: Sleep on the bedroll")
	var slept := await _until(func() -> bool: return Game.day > day, 60.0)
	_check(slept, "friend: the night was slept through (day %d)" % Game.day)


# ------------------------------------------------------------------ the looks: every stage, by day and by night
## Not played: the host's state is set stage by stage (the tour plays the real thing), so the lead can see
## every model of the start broken and mended, in daylight and at night.
static func _looks(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "looks: a run-down ranch")
	if not ok:
		return
	var cx := StartExt.xform("cabin")
	var bx := StartExt.xform("barn")
	var gx := StartExt.xform("gate")
	var views := [
		["cabin", cx * Vector3(6.0, 3.4, 12.0), cx * Vector3(0, 2.0, 0)],
		["barn", bx * Vector3(10.0, 7.0, 18.0), bx * Vector3(0, 2.0, 0)],
		["gate", gx * Vector3(-3.0, 3.0, 10.0), gx * Vector3(0, 2.5, 0)],
		["yard", _ground(RanchSpots.GATE) + Vector3(-12.0, 22.0, 30.0), _ground(Vector3(RanchSpots.YARD_C.x, 0, RanchSpots.YARD_C.y)) + Vector3(-12, 0, 0)],
	]
	var stages := [[], ["cabin_roof", "cabin_door", "gate", "mailbox", "coop_gap_1", "coop_gap_2", "coop_gap_3", "barn_frame", "well_winch"], ["barn_walls"], ["barn_roof"]]
	for si in stages.size():
		for id: String in stages[si]:
			StartExt.done[id] = true
		StartExt.stove = si > 0
		Game.ext_sync("start")
		await _wait(0.8)
		for night: bool in [false, true]:
			Game.minutes = (22.0 if night else 11.0) * 60.0
			await _wait(1.2)
			for v: Array in views:
				if si >= 2 and String(v[0]) != "barn":
					continue
				BuildShots._cam(main, v[1], v[2], 55.0)
				await _snap("look_%d_%s_%s" % [si, v[0], "night" if night else "day"])
			if si < 2:
				await _snap_inside("look_%d_inside_%s" % [si, "night" if night else "day"])
	BuildShots._own_view(p)


# ------------------------------------------------------------------ a friend in the one-player tour (late join)
## Joins while the host plays the tour: sees the host's ranch as it is, clears a bramble plot with three real E
## presses, and at night lies down on one of Grandpa's bedrolls so the night is slept through by both.
static func _guest(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 60.0)
	_check(ok, "guest (late join): the host's run-down ranch arrived")
	if not ok:
		return
	await _wait(2.0)
	_check(main.world.get_node_or_null("Ranch/FinishedRanch") == null, "guest: today's finished house, barn and arch are gone")
	var w := StartExt.world as StartWorld
	var want := "cabin_mended" if StartExt.is_done("cabin_roof") and StartExt.is_done("cabin_door") else "cabin_broken"
	_check(w != null and String(w._shown.get("cabin", "")) == want, "guest: the cabin is drawn as the host's state says (%s)" % want)
	print("[start] guest sees: wallet %s, repairs done %s, tin %s" % [Defs.money(Game.wallet), str(StartExt.done.keys()), str(StartExt.took.has("coffee_tin"))])
	# three spade presses clear the first plot of the field block
	var plot := -1
	for i in StartDefs.BRAMBLE_PLOTS:
		if StartExt.overgrown(i):
			plot = i
			break
	if plot >= 0:
		var pp := RanchSpots.plot(plot)
		await _go(p, pp + Vector3(0, 0, 0.7), pp)
		for k in StartDefs.CLEAR_PRESSES:
			await _press(p, "E: Clear the bramble")
			await _wait(0.4)
		var cl := await _until(func() -> bool: return StartExt.cleared != 0, 3.0)
		for i in StartDefs.BRAMBLE_PLOTS:
			if not StartExt.overgrown(i):
				plot = i
		_check(cl, "guest: three E presses cleared plot %d of bramble (the host agrees)" % plot)
		pp = RanchSpots.plot(plot)
		await _go(p, pp + Vector3(0, 0, 0.7), pp)
		await _press(p, "E: Till soil")
		var tilled := await _until(func() -> bool: return bool(Game.plots[plot].t), 3.0)
		_check(tilled, "guest: the cleared plot can be tilled")
		BuildShots._cam(main, pp + Vector3(3.0, 3.5, 6.0), pp, 55.0)
		await _snap("guest_cleared_plot")
		BuildShots._own_view(p)
	_check(StartExt.cabin_beds() == 3, "guest: the same three beds stand in Grandpa's cabin (%d)" % StartExt.cabin_beds())
	await _hens(main, p)
	# night: one of the single beds (the host takes Grandpa's) - two players in two beds at once
	var night := await _until(func() -> bool: return Game.minutes > 21.0 * 60.0 or Game.minutes < 5.0 * 60.0, 300.0)
	_check(night, "guest: the host's evening came")
	var day := Game.day
	var cx := StartExt.xform("cabin")
	var bid := ItemsExt.nearest(StartExt.point("cabin", Vector3(0.15, 0.0, -1.95)), "f_bed", 1.5)
	_check(bid != 0, "guest: the single bed by the back wall is there")
	if bid != 0:
		var r := ItemsExt.row_of(bid)
		var at := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		await _go(p, at + (cx.basis * Vector3(0, 0, 1.1)), at)
		await _press(p, "E: Sleep in the bed")
	var slept := await _until(func() -> bool: return Game.day > day, 60.0)
	_check(slept, "guest: the night was slept through by both (day %d)" % Game.day)
	# morning 2: eggs in the nest box of Grandpa's coop
	await _wait(2.0)
	await _key_tap(KEY_W)          # (get up: a step)
	var nest := StartExt.coop_spot("nest")
	await _go(p, StartExt.point("coop", StartDefs.COOP.coop_eggs + Vector3(-1.2, 0, 0)), nest)
	await _wait(1.0)               # (the host sees where the friend stands now)
	var ready_n := FarmCare.nest_count("chicken")
	print("[start] guest: morning %d %02d:%02d, nest box says '%s', hens %s" % [Game.day, int(Game.minutes) / 60, int(Game.minutes) % 60, _prompt, _hen_rows()])
	_check(ready_n >= 2, "guest: morning %d - Pepper and Biscuit laid overnight (%d eggs in the nest box)" % [Game.day, ready_n])
	var got := false
	for k in 3:
		await _press(p, "E: Collect")
		got = await _until(func() -> bool: return FarmCare.nest_count("chicken") == 0, 2.5)
		if got:
			break
	_check(got, "guest: morning %d - E at the nest box collected the eggs (%s)" % [Game.day, _toast])


# ------------------------------------------------------------------ more of the start (-- --yard-land): gate, trees, nap
static func _more(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "more: a run-down ranch")
	if not ok:
		return
	Game.minutes = 10.0 * 60.0
	await _wait(1.0)
	var cx := StartExt.xform("cabin")
	# the cabin front: no camp beds, no porch roof any more
	BuildShots._cam(main, cx * Vector3(5.5, 3.2, 12.5), cx * Vector3(0, 2.0, 0), 55.0)
	await _snap("20_cabin_front_clear")
	_check(main.world.get_node_or_null("PorchBed") == null and main.world.get_node_or_null("Ranch/ArchUpgrade") == null and main.world.get_node_or_null("Ranch/FinishedPens") == null, "the porch bed, the old arch's posts and today's pens are gone")
	# the gate arch: four planks in two loads, eight blows
	var gx := StartExt.xform("gate")
	BuildShots._cam(main, gx * Vector3(-4.0, 3.0, 9.0), gx * Vector3(0, 2.4, 0), 55.0)
	await _snap("21_gate_leaning")
	BuildShots._own_view(p)
	for load in 2:
		await _planks(p)
		var at := StartExt.repair_pos("gate")
		await _go(p, at + Vector3(-1.4, 0, 0), at)
		await _press(p, "E: Bring")
	_check(StartExt.missing("gate") == [0, 0], "four planks are at the gate arch")
	await _repair(p, "gate")
	_check(StartExt.is_done("gate"), "the gate arch is mended (4 planks, 8 blows)")
	Game.request("drop_carry")
	await _wait(0.5)
	BuildShots._cam(main, gx * Vector3(-4.0, 3.0, 9.0), gx * Vector3(0, 2.4, 0), 55.0)
	await _snap("22_gate_straight")
	BuildShots._own_view(p)
	# a tree of the wild land: chopped with E held, it leaves 2 to 4 logs on the snow
	var best := -1
	var bd := 1e9
	var home := Vector2(RanchSpots.BACK_GATE.x, RanchSpots.BACK_GATE.z)
	for i in LandPlan.count():
		if not LandExt.workable(i):
			continue
		for it: Dictionary in LandPlan.items(i):
			if String(it.kind) == "tree" and LandExt.phase(int(it.uid)) == LandExt.STANDING:
				var d := (it.pos as Vector2).distance_to(home)
				if d < bd:
					bd = d
					best = int(it.uid)
	_check(best >= 0, "a standing tree on workable wild land (start with -- --yard-land)")
	if best >= 0:
		var tp: Vector2 = LandPlan.item(best).pos
		var tree3 := _ground(Vector3(tp.x, 0, tp.y))
		await _go(p, tree3 + Vector3(0, 0, 1.6), tree3)
		var logs0 := ItemsExt.world_count()
		for k in 4:
			if LandExt.phase(best) != LandExt.STANDING:
				break
			await _press(p, "E: Chop", 5.0)
		var fell := await _until(func() -> bool: return LandExt.phase(best) != LandExt.STANDING, 4.0)
		_check(fell, "holding E with the axe felled the tree")
		await _wait(2.5)
		var lp := LandExt.logs_spot(best)
		var n := ItemsExt.count_near(Vector3(lp.x, MapBuilder.height(lp.x, lp.y), lp.y), "log", 5.0)
		_check(n >= 2 and n <= 4 and ItemsExt.world_count() > logs0, "the felled tree left %d logs on the snow (2 to 4)" % n)
		BuildShots._cam(main, Vector3(lp.x + 2.6, tree3.y + 2.4, lp.y + 3.4), Vector3(lp.x, tree3.y + 0.3, lp.y), 55.0)
		await _snap("23_felled_tree_logs")
		BuildShots._own_view(p)
		await _go(p, Vector3(lp.x, tree3.y, lp.y) + Vector3(0, 0, 1.4), Vector3(lp.x, tree3.y, lp.y))
		await _press(p, "E: Take")
		_check(not _held(p).is_empty() and String(_held(p)[0]) == "log", "E: a log of the felled tree on the shoulder")
		Game.request("drop_carry")
		await _wait(0.5)
	# night with no repaired roof needed: a nap in the back of Grandpa's pickup
	Game.minutes = 21.0 * 60.0 + 30.0
	await _wait(1.5)
	var car := (main.world as Node).call("get_vehicle", StartExt.truck) as Node3D
	_check(car != null, "Grandpa's pickup is there")
	if car:
		var day := Game.day
		var side := car.global_transform * (StartDefs.FUEL_LOCAL + Vector3(1.0, 0, 0))
		await _go(p, side, car.global_transform * StartDefs.FUEL_LOCAL)
		await _press(p, "E: Nap in the pickup's cab")
		await _wait(2.0)
		BuildShots._cam(main, car.global_transform * Vector3(3.5, 3.0, -4.5), car.global_position + Vector3(0, 1.0, 0), 55.0)
		await _snap("24_nap_in_pickup")
		var slept := await _until(func() -> bool: return Game.day > day, 25.0)
		_check(slept, "a nap in the pickup's bed slept the night through (day %d)" % Game.day)


# ------------------------------------------------------------------ save and load (-- --save-dir <throwaway>)
## start_save: a new run-down ranch, the tin and toolbox taken with E, the roof done and two planks at the door;
## the game is saved. start_load (the same --save-dir, no --new): all of it comes back and is drawn.
const MOVED_BED := Vector3(1.5, 0.0, 7.6)   # in front of the porch (cabin metres)


static func _save(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "save: a run-down ranch")
	if not ok:
		return
	await _cabin_go(p, StartDefs.CABIN.cabin_shelf, Vector3(0.0, 0.0, 1.0))
	await _press(p, "E: Take Grandpa's coffee tin")
	await _cabin_go(p, StartDefs.CABIN.toolbox, Vector3(-1.0, 0.0, 0.0))
	await _press(p, "E: Open Grandpa's toolbox")
	# one of the single beds is moved out in front of the porch (as a player would carry it)
	var bid := ItemsExt.nearest(StartExt.point("cabin", Vector3(-2.81, 0.0, 1.30)), "f_bed", 1.0)
	_check(bid != 0, "save: the single bed by the left wall is there")
	if bid != 0:
		var r := ItemsExt.row_of(bid)
		ItemsExt.remove(bid)
		var to := StartExt.point("cabin", MOVED_BED)
		ItemsExt._send(ItemsExt._lay_down("f_bed", 1, to, float(r[ItemsExt.I_YAW]), 0, false, false))
	StartExt.done["cabin_roof"] = true
	StartExt.mats["cabin_door"] = [2, 0]
	StartExt.work["cabin_door"] = 1
	StartExt.cleared |= 1 << 5
	StartExt.stove = true
	Game.ext_sync("start")
	await _wait(1.0)
	# (--new means "do not save"; this check saves into its own throwaway folder only, never the real ranch)
	_check(String(Game.save_dir).ends_with("saves_startst"), "save: the throwaway save folder is in use (%s)" % Game.save_dir)
	if not String(Game.save_dir).ends_with("saves_startst"):
		return
	Settings.cl_nosave = false
	_check(Game.save_game(), "save: the game was saved")
	await _wait(1.0)
	print("[start] saved: ", JSON.stringify(StartExt.state()))
	_check(StartExt.took.has("coffee_tin") and StartExt.took.has("toolbox"), "save: tin and toolbox taken before saving")


static func _load(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.world != null, 10.0)
	await _wait(1.5)
	print("[start] loaded: ", JSON.stringify(StartExt.state()))
	_check(StartExt.on, "load: the ranch is still the run-down one")
	_check(StartExt.took.has("coffee_tin") and StartExt.took.has("toolbox") and Game.wallet == Defs.FULL_START_WALLET + Defs.FULL_COFFEE_TIN, "load: tin and toolbox stay taken, wallet %s" % Defs.money(Game.wallet))
	_check(StartExt.is_done("cabin_roof") and StartExt.missing("cabin_door") == [0, 0] and int(StartExt.work.get("cabin_door", 0)) == 1, "load: the roof stays patched, the door keeps its planks and its blow")
	_check(not StartExt.overgrown(5) and StartExt.overgrown(4) and StartExt.stove, "load: the cleared plot and the stove stay")
	var w := StartExt.world as StartWorld
	_check(w != null and String(w._shown.get("patch2", "")) == "cabin_patch_roof_2" and main.world.get_node_or_null("Ranch/FinishedRanch") == null, "load: the patched roof is drawn, today's house is gone")
	_check(ItemsExt.count_near(StartExt.point("cabin", StartDefs.CABIN.toolbox), "bedroll", 5.0) == 4, "load: the four bedrolls lie by the toolbox")
	_check(ItemsExt.nearest(StartExt.point("cabin", MOVED_BED), "f_bed", 0.4) != 0 and StartExt.cabin_beds() == 2, "load: the single bed stands where it was moved to (in front of the porch); two beds stay inside")
	var cx := StartExt.xform("cabin")
	BuildShots._cam(main, cx * Vector3(5.5, 6.5, 9.0), cx * Vector3(0, 3.5, 0), 55.0)
	await _snap("25_after_load")


## Grandpa's two loose hens caught with E and let go in the coop, the shed's sack into the feed trough and a
## bucket from the well into the water trough - every step a real E, as a friend does it.
static func _hens(main: Node, p: Player) -> void:
	var w: Node = main.world
	for a: Dictionary in Game.animals.duplicate():
		if String(a.get("at", "")) != "loose":
			continue
		var at := Vector3(Game._num(a.get("lx"), 0.0), 0.0, Game._num(a.get("lz"), 0.0))
		var node: Variant = (w.get("animal_nodes") as Dictionary).get(int(a.id))
		if is_instance_valid(node) and node is Node3D:
			at = (node as Node3D).global_position
			(node as Node3D).set("idle_t", 30.0)
		await _go(p, at + Vector3(0, 0, -1.3), at)
		await _press(p, "E: Catch")
		var arms := await _until(func() -> bool: return FarmHands.holds_bird(Net.my_id()), 3.0)
		_check(arms, "guest: E caught %s" % String(a.get("name", "a hen")))
		if not arms:
			continue
		var n0 := FarmHouses.count_in("chicken")
		await _go(p, StartExt.point("coop", Vector3(0, 0, 4.0)), StartExt.xform("coop").origin)
		await _press(p, "E: Let")
		var home := await _until(func() -> bool: return FarmHouses.count_in("chicken") > n0, 3.0)
		_check(home, "guest: E let %s go in Grandpa's coop" % String(a.get("name", "a hen")))
	# feed: the half sack in front of the shed
	var sid := ItemsExt.nearest(StartExt.xform("shed").origin, "feed", 2.5)
	_check(sid != 0, "guest: the sack of feed lies in front of the shed")
	if sid != 0:
		var r := ItemsExt.row_of(sid)
		var sp := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		await _go(p, sp + Vector3(-1.3, 0, 0), sp)
		await _press(p, "E: Pick up")
		await _go(p, StartExt.point("coop", StartDefs.COOP.feed_trough + Vector3(0, 0, 2.0)), StartExt.coop_spot("feed"))
		await _press(p, "E: Fill the feed trough")
		Game.request("drop_carry")
	# water: a bucket from the well
	var wl := Spots.at("well")
	await _go(p, wl + Vector3(0, 0, 1.8), wl)
	await _press(p, "E: Take a bucket of water")
	await _go(p, StartExt.point("coop", StartDefs.COOP.water_trough + Vector3(0, 0, 2.3)), StartExt.coop_spot("water"))
	await _press(p, "E: Fill the water trough")
	Game.request("drop_carry")      # (the empty bucket down: hands free for the bed tonight)
	await _wait(0.5)
	var ok := await _until(func() -> bool: return FarmHouses.content_house("chicken", Game.abs_hours()), 3.0)
	_check(ok, "guest: Grandpa's coop is fed and watered (%d hens): %s" % [FarmHouses.count_in("chicken"), _hen_rows()])
	BuildShots._cam(main, StartExt.point("coop", Vector3(3.5, 3.0, 6.5)), StartExt.xform("coop").origin + Vector3(0, 0.6, 0), 55.0)
	await _snap("guest_hens_home")
	BuildShots._own_view(p)


static func _hen_rows() -> String:
	var out: Array = []
	for a: Dictionary in Game.animals:
		out.append("%s:%s/%s ready=%s next=%.1f" % [String(a.get("name", "")), String(a.get("at", "")), String(a.get("house", "")), str(a.get("ready")), Game._num(a.get("next"), 0.0)])
	return ", ".join(out) + " | feed until %.1f water until %.1f now %.1f" % [FarmHouses.feed_until("chicken"), minf(FarmHouses.water_until("chicken"), 9999.0), Game.abs_hours()]


# ------------------------------------------------------------------ eggs in Grandpa's coop (diagnosis, headless)
static func _eggs(main: Node, p: Player) -> void:
	var ok := await _until(func() -> bool: return StartExt.on and StartExt.world != null, 10.0)
	_check(ok, "eggs: a run-down ranch")
	var now := Game.abs_hours()
	var hens: Array = []
	for a: Dictionary in Game.animals:
		print("[start] eggs: hen at start ", JSON.stringify(a))
		a["at"] = "house"
		a["house"] = "chicken"
		a["next"] = now + 1.0
		hens.append(a)
	print("[start] eggs: pens ", JSON.stringify(RanchSpots.PENS.keys()), " ids ", JSON.stringify(FarmHouses.ids()), " exists ", FarmHouses.exists("chicken"))
	print("[start] eggs: feed until %.2f water until %s now %.2f" % [FarmHouses.feed_until("chicken"), str(FarmHouses.water_until("chicken")), now])
	print("[start] eggs: fill feed ", FarmHouses.add_fill("chicken", true, now), " water ", FarmHouses.add_fill("chicken", false, now))
	print("[start] eggs: feed until %.2f water until %s content %s" % [FarmHouses.feed_until("chicken"), str(FarmHouses.water_until("chicken")), str(FarmHouses.content_house("chicken", now))])
	for k in 4:
		Game.minutes += 120.0
		Game._host_tick(2.0)
		await _wait(0.5)
		for a: Dictionary in hens:
			print("[start] eggs: +%dh hen %d at=%s house=%s house_of=%s ready=%s next=%.1f now=%.1f age=%s content=%s" % [(k + 1) * 2, int(a.id), str(a.get("at")), str(a.get("house")), FarmHouses.house_of(a), str(a.get("ready")), float(a.get("next", 0.0)), Game.abs_hours(), str(a.get("age")), str(FarmHouses.content(a, Game.abs_hours()))])
	_check(FarmCare.nest_count("chicken") > 0, "eggs: the nest box has eggs (%d)" % FarmCare.nest_count("chicken"))
