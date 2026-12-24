class_name SocialShots
extends RefCounted
## ui2 seat: picture tours and rule checks (pictures to shots/full/ui2_*.png).
##   --shot ext_social_test    rule checks only, prints [ui2] SELFTEST PASS / FAIL
##   --shot ext_social_wheel   host alone (--yard): the radial wheel by real key, mouse and pad events, at
##                             1600x900 and 1280x720; checks what ends up in the hands
##   --shot ext_social_bag     host alone: the backpack screen (I), drag to move, Use / Drop
##   --shot ext_social_host / ext_social_friend   two PCs: a trade (both hold G, put things up, shake on it)

static var _fails := 0
static var _p: Player = null


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "social_test":
		var f := selftest()
		if f.is_empty():
			print("[ui2] SELFTEST PASS")
		else:
			for x: String in f:
				print("[ui2] SELFTEST FAIL: ", x)
		tree.quit()
		return
	_p = player as Player
	if _p == null:
		print("[ui2] SHOT FAIL: no player")
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	main.ui.visible = true   # picture tours hide the play screen; this tour is about it
	_fails = 0
	Events.toast.connect(func(t: String) -> void: print("[ui2] toast: ", t))
	match mode:
		"social_wheel":
			await _wheel_tour(main)
		"social_bag":
			await _bag_tour(main)
		"social_ui":   # both tours in one start (the queue is long)
			await _wheel_tour(main)
			await _bag_tour(main)
		"social_host":
			await _trade_host(main)
		"social_friend":
			await _trade_friend(main)
		_:
			print("[ui2] unknown tour ", mode)
	print("[ui2] DONE fails=", _fails)
	tree.quit()


# ------------------------------------------------------------------ helpers
static func check(ok: bool, what: String) -> void:
	if ok:
		print("[ui2] PASS ", what)
	else:
		_fails += 1
		print("[ui2] FAIL ", what)


static func wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(main, 3)
	var sz := DisplayServer.window_get_size()
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/ui2_%s_%d.png" % [n, sz.x])
	print("[ui2] saved ui2_%s_%d" % [n, sz.x])


static func key(main: Node, code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	await frames(main, 2)


static func tap(main: Node, code: Key) -> void:
	await key(main, code, true)
	await key(main, code, false)


static func mouse_move(main: Node, rel: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	ev.position = main.get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(ev)
	await frames(main, 2)


static func mouse_button(main: Node, b: MouseButton) -> void:
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = b
		ev.pressed = down
		ev.position = main.get_viewport().get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		await frames(main, 2)


static func pad_button(main: Node, b: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.pressed = down
	Input.parse_input_event(ev)
	await frames(main, 2)


static func pad_axis(main: Node, axis: JoyAxis, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	Input.parse_input_event(ev)
	await frames(main, 2)


static func keys_node(main: Node) -> WheelKeys:
	return main.get_tree().root.find_child("WheelKeys", true, false) as WheelKeys


static func me() -> int:
	return Net.my_id()


static func carry() -> String:
	return String(Game.carry.get(me(), ""))


## Host only: a backpack, toy gear, a gun, seeds - the things the wheel shows.
static func stock_up(items: Array) -> void:
	var m := me()
	Game.backpacks[m] = {"cap": 6, "items": items.duplicate()}
	Game._send_backpack(m)
	for g: String in ["w_noodle", "w_pan", "w_blaster", "g_revolver"]:
		Game.inventory[g] = 1
	Game.inventory["am_pistol"] = 24
	Game.inventory["seed_carrot"] = 20
	Game.inventory["seed_potato"] = 12
	Game.inventory["seed_wheat"] = 30
	Events.inventory_changed.emit()


## Opens the wheel by holding Q (real key events) and points the mouse to a slice (0 = up, then clockwise).
static func open_at(main: Node, slice: int, far: float = 110.0) -> void:
	await key(main, KEY_Q, true)
	await wait(main, 0.3)
	if slice >= 0:
		var a := deg_to_rad(slice * 45.0)
		await mouse_move(main, Vector2(sin(a), -cos(a)) * far)


static func _size(main: Node, w: int, h: int) -> void:
	DisplayServer.window_set_size(Vector2i(w, h))
	await wait(main, 0.5)


static func _place_view(main: Node) -> void:
	# a calm view: the player in the yard, the camera behind
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await wait(main, 0.6)


# ------------------------------------------------------------------ the wheel
static func _wheel_tour(main: Node) -> void:
	var wk := keys_node(main)
	check(wk != null, "the wheel's key node sits under the play screen")
	if wk == null:
		return
	stock_up(["food:cocoa:3", "food:pie:2", "item:scrap:10", "goods:feed:3"])
	await _place_view(main)
	for sz: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _size(main, sz.x, sz.y)
		await snap(main, "hud")
		# Food & drink (slice 4, down right): the cocoa
		await open_at(main, 3)
		check(wk.wheel != null, "holding Q 180 ms opens the wheel (%dx%d)" % [sz.x, sz.y])
		await wait(main, 0.3)
		await snap(main, "wheel_food")
		await key(main, KEY_Q, false)
		await wait(main, 0.2)
		check(wk.wheel == null and carry() == "food:cocoa:3", "letting go of Q takes the cocoa into the hands (%s)" % carry())
		await snap(main, "hand_cocoa")
		# Weapons (slice 3, right): wait for the sub-ring, step with the mouse wheel, picture
		await open_at(main, 2)
		await wait(main, 0.3)
		await mouse_button(main, MOUSE_BUTTON_WHEEL_DOWN)
		await wait(main, 0.15)
		await snap(main, "wheel_weapons_sub")
		# move out to the second cell of the sub-ring and let go
		var e := wk.wheel.picked_entry() if wk.wheel else {}
		await key(main, KEY_Q, false)
		await wait(main, 0.25)
		var want := String(e.get("key", ""))
		check(want.begins_with("gear:") and WheelItems.held_key(me()) == want and carry() == "", "the wheel step picks a piece of gear; the cocoa went into the backpack (%s, holding %s)" % [want, WheelItems.held_key(me())])
		# tap Q: back to the cocoa
		await tap(main, KEY_Q)
		await wait(main, 0.25)
		check(carry() == "food:cocoa:3" and WheelItems.held_key(me()) == "bp:food:cocoa:3", "a tap on Q swaps back to the last thing held (%s)" % carry())
		# number key 6 = Seeds, release: the planting seed changes
		var w := main.get_tree().get_first_node_in_group("world")
		await open_at(main, -1)
		await tap(main, KEY_6)
		await wait(main, 0.25)
		await snap(main, "wheel_seeds")
		var pick := String(wk.wheel.picked_entry().get("key", "")) if wk.wheel else ""
		await key(main, KEY_Q, false)
		await wait(main, 0.1)
		check(pick.begins_with("seed:") and w != null and "seed:" + String(w.selected_seed()) == pick, "key 6 jumps to Seeds and letting go picks the seed (%s)" % pick)
		# Esc and right click close without a change; letting go in the middle changes nothing
		var before := WheelItems.held_key(me())
		await open_at(main, 0)
		await tap(main, KEY_ESCAPE)
		check(wk.wheel == null and WheelItems.held_key(me()) == before, "Esc closes the wheel without a change")
		await key(main, KEY_Q, false)
		await open_at(main, 6)
		await mouse_button(main, MOUSE_BUTTON_RIGHT)
		check(wk.wheel == null and WheelItems.held_key(me()) == before, "right click closes the wheel without a change")
		await key(main, KEY_Q, false)
		await open_at(main, -1)
		await wait(main, 0.1)
		await snap(main, "wheel_none")
		await key(main, KEY_Q, false)
		await wait(main, 0.2)
		check(WheelItems.held_key(me()) == before, "letting go with nothing picked changes nothing")
		# Carry & place (slice 7) and Hands (slice 1) - the pictures of the other side
		await open_at(main, 6)
		await wait(main, 0.3)
		await snap(main, "wheel_carry")
		await key(main, KEY_Q, false)
		await wait(main, 0.2)
		check(carry() == "item:scrap:10" or carry() == "goods:feed:3", "Carry & place takes a pocket's thing (%s)" % carry())
		await open_at(main, 0)
		await key(main, KEY_Q, false)
		await wait(main, 0.2)
		check(carry() == "" and WheelItems.held_key(me()) == "hands", "Hands puts it away (%s)" % carry())
		# pad: D-pad right held, right stick to the right (Weapons), let go
		await pad_button(main, JOY_BUTTON_DPAD_RIGHT, true)
		await wait(main, 0.3)
		await pad_axis(main, JOY_AXIS_RIGHT_X, 1.0)
		await wait(main, 0.2)
		await pad_axis(main, JOY_AXIS_RIGHT_X, 0.0)
		await wait(main, 0.1)
		var pe := String(wk.wheel.picked_entry().get("key", "")) if wk.wheel else ""
		await pad_button(main, JOY_BUTTON_DPAD_RIGHT, false)
		await wait(main, 0.2)
		check(pe.begins_with("gear:") and WheelItems.held_key(me()) == pe, "pad: D-pad right + right stick picks Weapons, the stick let go keeps the pick (%s)" % pe)
		await open_at(main, 0)
		await key(main, KEY_Q, false)
		await wait(main, 0.2)
	await _size(main, 1600, 900)


# ------------------------------------------------------------------ backpack screen
static func _ui(main: Node) -> Node:
	var wk := keys_node(main)
	return wk.ui if wk else null


static func _panel(main: Node) -> String:
	var u := _ui(main)
	return String(u.get("open_panel")) if u else ""


static func _find_button(root: Node, text: String) -> Button:
	for n: Node in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b and b.text == text and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null


static func _slots(main: Node) -> Array:
	var out: Array = []
	for n: Node in main.get_tree().root.find_children("*", "BagSlot", true, false):
		if (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion():
			out.append(n)
	return out


## A pocket slot of the open screen (draggable ones only: not the trade table, not the card's big picture).
static func _slot(main: Node, idx: int) -> BagSlot:
	for s: BagSlot in _slots(main):
		if s.index == idx and s.draggable:
			return s
	return null


static func _slot_any(main: Node, idx: int) -> BagSlot:
	for s: BagSlot in _slots(main):
		if s.index == idx:
			return s
	return null


static func _bag_tour(main: Node) -> void:
	stock_up(["food:cocoa:3", "food:pie:2", "item:scrap:10", "goods:feed:3"])
	Game._set_carry(me(), "")
	await _place_view(main)
	for sz: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _size(main, sz.x, sz.y)
		BackpackScreen.tab = 0
		BackpackScreen.picked = "hands"
		await tap(main, KEY_I)
		await wait(main, 0.3)
		check(_panel(main) == "inventory", "I opens the backpack screen (%dx%d)" % [sz.x, sz.y])
		await snap(main, "bag")
		# pick pocket 2 (the pie): its card
		var s1 := _slot(main, 1)
		if s1:
			s1.chosen.emit(1)
		await wait(main, 0.2)
		await snap(main, "bag_card")
		# drag pocket 1 (cocoa) onto pocket 3 (scrap): they swap
		var s3 := _slot(main, 2)
		if s3:
			s3._drop_data(Vector2.ZERO, {"bag_from": 0})
		await wait(main, 0.3)
		var bp := Game.backpack_items(me())
		check(bp.size() == 4 and String(bp[0]) == "item:scrap:10" and String(bp[2]) == "food:cocoa:3", "dragging pocket 1 onto pocket 3 swaps them (%s)" % str(bp))
		s3 = _slot(main, 2)
		if s3:
			s3._drop_data(Vector2.ZERO, {"bag_from": 0})   # and back, so both sizes start the same
		await wait(main, 0.3)
		# Eat on the pie: it is in the hands
		var s2 := _slot(main, 1)
		if s2:
			s2.chosen.emit(1)
		await wait(main, 0.2)
		var eat := _find_button(main.get_tree().root, "Eat")
		check(eat != null, "the pie's card has Eat")
		if eat:
			eat.pressed.emit()
		await wait(main, 0.3)
		check(carry() == "food:pie:2", "Eat takes the pie into the hands (%s)" % carry())
		await snap(main, "bag_hands")
		# drag the hands onto a pocket: put away
		var s5 := _slot(main, 4)
		if s5:
			s5._drop_data(Vector2.ZERO, {"bag_from": -1})
		await wait(main, 0.3)
		check(carry() == "" and Game.backpack_items(me()).has("food:pie:2"), "dragging the hands onto a pocket puts the pie away")
		# Drop the scrap: it lies at your feet
		var si := Game.backpack_items(me()).find("item:scrap:10")
		var s6 := _slot(main, si)
		if s6:
			s6.chosen.emit(si)
		await wait(main, 0.2)
		var drop := _find_button(main.get_tree().root, "Drop at your feet")
		if drop:
			drop.pressed.emit()
		await wait(main, 0.4)
		var near := ItemsExt.count_near(_p.global_position, "scrap", 6.0)
		check(not Game.backpack_items(me()).has("item:scrap:10") and near >= 10, "Drop sets the scrap down at your feet (%d near)" % near)
		await snap(main, "bag_dropped")
		# the other tabs
		BackpackScreen.tab = 1
		BackpackScreen.picked = ""
		BackpackScreen.open(_ui(main))
		await wait(main, 0.2)
		await snap(main, "bag_storage")
		BackpackScreen.tab = 2
		BackpackScreen.picked = "gear:gear:w_pan"
		BackpackScreen.open(_ui(main))
		await wait(main, 0.2)
		await snap(main, "bag_gear")
		await tap(main, KEY_I)
		await wait(main, 0.3)
		check(_panel(main) == "", "I closes it again")
		Game.backpacks[me()] = {"cap": 6, "items": ["food:cocoa:3", "food:pie:2", "item:scrap:10", "goods:feed:3"]}
		Game._send_backpack(me())
	await _size(main, 1600, 900)


# ------------------------------------------------------------------ the trade (two PCs)
static func _until(main: Node, cond: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if cond.call():
			return true
		await wait(main, 0.2)
		t += 0.2
	return bool(cond.call())


static func _other() -> int:
	for k: Variant in Net.players:
		if int(k) != me():
			return int(k)
	return 0


static func _hold_g(main: Node) -> void:
	await key(main, KEY_G, true)
	await wait(main, 0.6)
	await key(main, KEY_G, false)


## How many things each side of my trade has up: [mine, theirs] ([-1, -1] = no trade).
static func _ups() -> Array:
	var t := SocialTrade.of(me())
	if t.is_empty():
		return [-1, -1]
	var a := int(t.a) == me()
	return [(t.pa as Array).size() if a else (t.pb as Array).size(), (t.pb as Array).size() if a else (t.pa as Array).size()]


static func _their_ok() -> bool:
	var t := SocialTrade.of(me())
	return not t.is_empty() and (bool(t.kb) if int(t.a) == me() else bool(t.ka))


## Host: gives both players their things, waits for the friend's ask, asks back (G held), then shakes.
static func _trade_host(main: Node) -> void:
	await _place_view(main)
	var ok: bool = await _until(main, func() -> bool: return _other() != 0, 300.0)
	check(ok, "a friend joined")
	if not ok:
		return
	var f := _other()
	await wait(main, 3.0)
	Game.backpacks[me()] = {"cap": 6, "items": ["food:pie:2", "item:scrap:10"]}
	Game._send_backpack(me())
	Game.backpacks[f] = {"cap": 6, "items": ["food:cocoa:3", "goods:feed:3"]}
	Game._send_backpack(f)
	ok = await _until(main, func() -> bool: return SocialTrade.asks.has(f), 120.0)
	check(ok, "the friend's G held on the host asked to trade")
	var fp := Game._player_node(f) as Node3D
	if fp:
		_p.global_position = fp.global_position + Vector3(0, 0, 1.6)
		_p._yaw = 0.0
	await wait(main, 0.4)
	await _hold_g(main)
	ok = await _until(main, func() -> bool: return not SocialTrade.of(me()).is_empty(), 5.0)
	check(ok and _panel(main) == "trade", "both held G: the trade paper is open on the host")
	await wait(main, 0.4)
	await snap(main, "trade_host_open")
	Game.request("social_trade_put", [0])   # the pie
	ok = await _until(main, func() -> bool: return _ups()[1] == 1, 40.0)
	check(ok, "the friend put the cocoa up")
	await wait(main, 0.5)
	await snap(main, "trade_host_both")
	ok = await _until(main, func() -> bool: return _their_ok(), 40.0)
	check(ok, "the friend shook on it")
	await wait(main, 0.3)
	await snap(main, "trade_host_waiting")
	var shake := _find_button(main.get_tree().root, "Shake on it")
	if shake:
		shake.pressed.emit()
	await wait(main, 0.5)
	var mine := Game.backpack_items(me())
	var theirs := Game.backpack_items(f)
	check(SocialTrade.of(me()).is_empty() and mine.has("food:cocoa:3") and not mine.has("food:pie:2") and theirs.has("food:pie:2") and not theirs.has("food:cocoa:3"), "the host swapped pie and cocoa in one step (host %s, friend %s)" % [str(mine), str(theirs)])
	check(_panel(main) == "", "the paper closed after the trade")
	await wait(main, 8.0)   # the friend checks and takes its pictures


## Friend (joins the host): walks to the host, holds G, puts the cocoa up, shakes.
static func _trade_friend(main: Node) -> void:
	await _place_view(main)
	var ok: bool = await _until(main, func() -> bool: return Game.backpack_items(me()).size() == 2, 90.0)
	check(ok, "the host gave me two pockets of things")
	var hp := Game._player_node(1) as Node3D
	if hp:
		_p.global_position = hp.global_position + Vector3(0, 0, -1.6)
		_p._yaw = PI
	await wait(main, 0.8)
	await _hold_g(main)
	ok = await _until(main, func() -> bool: return not SocialTrade.of(me()).is_empty(), 60.0)
	check(ok and _panel(main) == "trade", "the host held G too: the trade paper is open on the friend")
	await wait(main, 0.4)
	await snap(main, "trade_friend_open")
	var s := _slot_any(main, 0)   # my first pocket on the paper: the cocoa
	if s:
		s.chosen.emit(0)
	ok = await _until(main, func() -> bool: return _ups()[0] == 1, 10.0)
	check(ok, "clicking my pocket puts the cocoa on the table")
	await _until(main, func() -> bool: return _ups()[1] == 1, 20.0)
	await wait(main, 0.4)
	await snap(main, "trade_friend_both")
	var shake := _find_button(main.get_tree().root, "Shake on it")
	check(shake != null, "the paper has Shake on it")
	if shake:
		shake.pressed.emit()
	ok = await _until(main, func() -> bool: return Game.backpack_items(me()).has("food:pie:2"), 40.0)
	check(ok and not Game.backpack_items(me()).has("food:cocoa:3"), "after both shook the pie is mine and the cocoa is gone (%s)" % str(Game.backpack_items(me())))
	await wait(main, 0.5)
	await snap(main, "trade_friend_done")


# ------------------------------------------------------------------ rules (unit tests)
static func selftest() -> Array:
	var f: Array = []
	# the slice order never changes (muscle memory)
	var ids := WheelItems.SLICES.map(func(s: Array) -> String: return String(s[0]))
	if ids != ["hands", "tools", "weapons", "food", "last", "seeds", "carry", "actions"]:
		f.append("wheel slice order changed: %s" % str(ids))
	# picking by angle: 0 = up, clockwise
	if absf(RadialWheel._angle_of(Vector2(1, 0)) - 90.0) > 0.01 or absf(RadialWheel._angle_of(Vector2(0, 1)) - 180.0) > 0.01:
		f.append("wheel angle: right should be 90, down 180")
	# a small thing's name has no count in it (the count is in its pill)
	var se := WheelItems._word_entry("item:scrap:10", false)
	if String(se.name).begins_with("1 ") or String(se.count) != "x 10":
		f.append("wheel name of 10 scrap: '%s' / '%s'" % [String(se.name), String(se.count)])
	# food is told from other things
	if not WheelItems.is_food("food:pie:3") or WheelItems.is_food("goods:feed:3"):
		f.append("food / carry split is wrong")
	# a trade from a save file never comes back on the host; a client keeps only clean rows
	SocialTrade.trades = {}
	SocialTrade.apply_state({"trades": [[1, 2, 3, [[0, "food:pie:3"], ["x"]], [], true, false]]})
	var t: Dictionary = SocialTrade.trades.get(1, {})
	if SocialTrade._is_host():
		if not SocialTrade.trades.is_empty():
			f.append("the host took a trade from a state")
	elif t.is_empty() or (t.pa as Array).size() != 1:
		f.append("a client did not clean a trade row: %s" % str(t))
	SocialTrade.trades = {}
	# the swap on the host: both backpacks change in one step, or nothing changes
	if SocialTrade._is_host():
		var keep: Dictionary = Game.backpacks.duplicate(true)
		SocialTrade.test_apart = 1.0
		Game.backpacks[901] = {"cap": 6, "items": ["food:pie:2", "item:scrap:10"]}
		Game.backpacks[902] = {"cap": 6, "items": ["food:cocoa:3"]}
		SocialTrade.trades = {7: {"a": 901, "b": 902, "pa": [[0, "food:pie:2"]], "pb": [[0, "food:cocoa:3"]], "ka": true, "kb": true}}
		SocialTrade._swap(7)
		if Game.backpack_items(901) != ["item:scrap:10", "food:cocoa:3"] or Game.backpack_items(902) != ["food:pie:2"] or not SocialTrade.trades.is_empty():
			f.append("trade swap wrong: %s / %s" % [str(Game.backpack_items(901)), str(Game.backpack_items(902))])
		# a pocket changed after it was put up: nothing moves, both ticks are cleared
		SocialTrade.trades = {8: {"a": 901, "b": 902, "pa": [[1, "food:pie:2"]], "pb": [], "ka": true, "kb": true}}
		SocialTrade._swap(8)
		var t8: Dictionary = SocialTrade.trades.get(8, {})
		if t8.is_empty() or bool(t8.ka) or bool(t8.kb) or Game.backpack_items(902) != ["food:pie:2"]:
			f.append("trade with a changed pocket went through or kept its ticks")
		# no room on one side: nothing moves
		Game.backpacks[902] = {"cap": 6, "items": ["a1", "a2", "a3", "a4", "a5", "a6"]}
		SocialTrade.trades = {9: {"a": 901, "b": 902, "pa": [[0, "item:scrap:10"]], "pb": [], "ka": true, "kb": true}}
		SocialTrade._swap(9)
		if Game.backpack_items(901).size() != 2 or Game.backpack_items(902).size() != 6:
			f.append("trade into a full backpack went through")
		SocialTrade.trades = {}
		SocialTrade.test_apart = -1.0
		Game.backpacks = keep
	if SocialTrade._without(["a", "b", "c", "d"], [1, 3]) != ["a", "c"]:
		f.append("trade: removing the offered pockets is wrong")
	return f
