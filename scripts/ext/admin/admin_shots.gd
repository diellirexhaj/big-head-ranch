class_name AdminShots
extends RefCounted
## `--shot ext_admin` : picture tour of the owner's panel with real key presses and mouse clicks
##                      (pictures: shots/feat/admin_<tab>.png; add `_small` to the mode for the 1280x720 names).
## `--shot ext_admin_net` (host, with --admin-test): waits for a friend, then does one of each action on a clock.
## `--shot ext_admin_client` (friend, no flag): tries F10 and made-up admin requests, then logs what arrives.
## Every check prints "[admincheck] PASS ..." or "[admincheck] FAIL ...".

const OUT := "res://shots/feat/"

static var _fails := 0


static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("[admincheck] %s %s" % ["PASS" if ok else "FAIL", what])


static func _pic(main: Node, n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	main.get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("[shot] saved ", OUT + n + ".png")


static func _key(main: Node, keycode: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(main, 2)


static func _click(main: Node, c: Control) -> void:
	if c == null:
		_check(false, "button to click exists")
		return
	await _frames(main, 2)
	var at := c.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	main.get_viewport().push_input(mv, true)
	await _frames(main, 1)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		main.get_viewport().push_input(ev, true)
		await _frames(main, 2)


static func _find(root: Node, text: String) -> Button:
	if root == null:
		return null
	for b: Node in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b as Button
	return null


static func _panel(main: Node) -> AdminPanel:
	var w := main.get_tree().get_first_node_in_group("world")
	return w.get_node_or_null("AdminPanel") as AdminPanel if w else null


static func run(mode: String, main: Node, player: Node3D) -> void:
	if mode.begins_with("admin_net"):
		await _host_net(main, player)
	elif mode.begins_with("admin_client"):
		await _client_net(main, player)
	else:
		await _tour(mode, main, player)
	print("[admincheck] DONE fails=%d" % _fails)
	main.get_tree().quit()


# ---------------------------------------------------------------- picture tour (host with the test flag)
static func _tour(mode: String, main: Node, player: Node3D) -> void:
	var tag := "_small" if mode.contains("small") else ""
	Game.minutes = 11.0 * 60.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(main, 10)
	var p := _panel(main)
	_check(p != null, "the panel node exists on the admin host")
	if p == null:
		return
	await _key(main, KEY_F10)
	_check(p.is_open(), "F10 opens the panel")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the mouse is free while it is open")
	_check((player as Player).ui_blocked(), "the player does not walk or shoot while it is open")
	# Money: +$1,000 by a real click
	var w0 := Game.wallet
	await _click(main, p._tab_btns["Money"] as Button)
	await _click(main, _find(p.content, "+ %s" % Defs.money(100000)))
	await _frames(main, 3)
	_check(Game.wallet == w0 + 100000, "+$1,000 button adds exactly $1,000 (%s -> %s)" % [Defs.money(w0), Defs.money(Game.wallet)])
	await _pic(main, "admin_money" + tag)
	# Items: search "wood" and give x10
	await _click(main, p._tab_btns["Items"] as Button)
	var se := p.content.find_child("ItemSearch", true, false) as LineEdit
	if se:
		se.text = "wood"
		se.text_changed.emit("wood")
		await _frames(main, 3)
	var wood0 := int(Game.inventory.get("wood", 0))
	await _click(main, _find(p.content, "x10"))
	_check(int(Game.inventory.get("wood", 0)) == wood0 + 10, "x10 gives 10 wood")
	await _pic(main, "admin_items_search" + tag)
	if se:
		se.text = ""
		se.text_changed.emit("")
		await _frames(main, 3)
	await _pic(main, "admin_items" + tag)
	# Time: Noon
	await _click(main, p._tab_btns["Time"] as Button)
	await _click(main, _find(p.content, "Noon 12:00"))
	_check(absf(Game.hour() - 12.0) < 0.2, "Noon sets the clock to 12:00 (%s)" % Game.clock_text())
	await _pic(main, "admin_time" + tag)
	var boxes := p.content.find_children("*", "CheckBox", true, false)
	if boxes.size() > 0:
		await _click(main, boxes[0] as Control)
		var m0 := Game.minutes
		await main.get_tree().create_timer(2.0).timeout
		_check(absf(Game.minutes - m0) < 0.05, "Pause the clock holds the time (%.2f -> %.2f)" % [m0, Game.minutes])
		boxes = p.content.find_children("*", "CheckBox", true, false)
		await _click(main, boxes[0] as Control)
		await main.get_tree().create_timer(1.0).timeout
		_check(Game.minutes > m0 + 0.3, "Resume lets the clock run again")
	else:
		_check(false, "pause tick box exists")
	# Players
	await _click(main, p._tab_btns["Players"] as Button)
	await _pic(main, "admin_players" + tag)
	# Travel: Old Town, then back to the ranch yard
	await _click(main, p._tab_btns["Travel"] as Button)
	await _pic(main, "admin_travel" + tag)
	await _click(main, _find(p.content, "Old Town"))
	await _frames(main, 5)
	var d := Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(170, -30))
	_check(d < 3.0, "Travel puts me at Old Town (%.1f m away, y=%.1f)" % [d, player.global_position.y])
	await _click(main, _find(p.content, "Ranch (yard)"))
	await _frames(main, 5)
	# Cars: spawn the first type
	await _click(main, p._tab_btns["Cars"] as Button)
	var n0 := Game.vehicles.size()
	var first: String = Defs.VEHICLES.keys()[0]
	await _click(main, _find(p.content, String(Defs.VEHICLES[first].name)))
	await _frames(main, 10)
	_check(Game.vehicles.size() == n0 + 1, "spawning a %s adds one car" % first)
	var w := main.get_tree().get_first_node_in_group("world")
	var vn := String(Game.vehicles[Game.vehicles.size() - 1].name) if Game.vehicles.size() > 0 else ""
	_check(w != null and w.get_vehicle(vn) != null, "the new car is in the world")
	await _pic(main, "admin_cars" + tag)
	# World: feed everyone, type a banner
	await _click(main, p._tab_btns["World"] as Button)
	await _click(main, _find(p.content, "Feed and water every animal"))
	var fed := true
	for pen: String in Game.pen_ids():
		fed = fed and float(Game.troughs.get(pen, 0.0)) > Game.abs_hours() + 20.0
	_check(fed, "every trough is full")
	var say := p.content.find_child("SayEdit", true, false) as LineEdit
	if say:
		say.text = "Dinner at the ranch in five minutes!"
	await _pic(main, "admin_world" + tag)
	# Esc closes, the mouse goes back to the game
	await _key(main, KEY_ESCAPE)
	_check(not p.is_open(), "Esc closes the panel")
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "the mouse goes back to the game")
	await _key(main, KEY_F10)
	_check(p.is_open(), "F10 opens it again")
	await _key(main, KEY_F10)
	_check(not p.is_open(), "F10 closes it")


# ---------------------------------------------------------------- two PCs: host side
static func _host_net(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var t0 := Time.get_ticks_msec()
	while Game.multiplayer.get_peers().is_empty() and Time.get_ticks_msec() - t0 < 120000:
		await tree.create_timer(0.5).timeout
	if Game.multiplayer.get_peers().is_empty():
		_check(false, "a friend joined")
		return
	var peer: int = Game.multiplayer.get_peers()[0]
	print("[admincheck] friend joined: %d" % peer)
	_check(_panel(main) != null, "host with the flag has the panel")
	# wait for the friend's player in my world, then give them time to send their made-up requests first
	while AdminDo.player_node(peer) == null and Time.get_ticks_msec() - t0 < 150000:
		await tree.create_timer(0.5).timeout
	await tree.create_timer(12.0).timeout
	var p := _panel(main)
	await _key(main, KEY_F10)
	_check(p != null and p.is_open(), "host F10 opens the panel")
	print("[admincheck] host wallet before=%d wood=%d" % [Game.wallet, int(Game.inventory.get("wood", 0))])
	print("[admincheck] act ", AdminDo.money_add(100000))
	await tree.create_timer(1.0).timeout
	print("[admincheck] act ", AdminDo.give("wood", 100))
	await tree.create_timer(1.0).timeout
	print("[admincheck] act ", AdminDo.set_hour(13.0))
	await tree.create_timer(1.0).timeout
	print("[admincheck] act ", AdminDo.bring(peer))
	await tree.create_timer(2.0).timeout
	print("[admincheck] act ", AdminDo.spawn_car(String(Defs.VEHICLES.keys()[0])))
	await tree.create_timer(1.0).timeout
	print("[admincheck] act ", AdminDo.announce("Admin banner test", true))
	await tree.create_timer(1.0).timeout
	print("[admincheck] act ", AdminDo.knock(peer))
	await tree.create_timer(5.0).timeout
	var pn := AdminDo.player_node(peer)
	if pn:
		var dd := pn.global_position.distance_to(player.global_position)
		_check(dd < 6.0, "the friend now stands next to me (%.1f m)" % dd)
	print("[admincheck] act ", AdminDo.kick(peer))
	await tree.create_timer(4.0).timeout
	_check(Game.multiplayer.get_peers().is_empty(), "the kicked friend is gone")


# ---------------------------------------------------------------- two PCs: friend side
static func _client_net(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	_check(not AdminExt.is_admin(), "a friend is not admin")
	if not AdminExt.key_present():
		_check(_panel(main) == null, "a friend's PC (no key file) has no panel node")
	else:
		print("[admincheck] note: this PC has the owner's key file, so the (idle) panel node exists; F10 must still do nothing as a guest")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _key(main, KEY_F10)
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "F10 on a friend's PC does nothing")
	await tree.create_timer(1.0).timeout
	var w0 := Game.wallet
	var inv0 := Game.inventory.duplicate()
	var h0 := Game.hour()
	var v0 := Game.vehicles.size()
	# made-up requests named like admin actions
	for a: Array in [["admin_money", [10000000]], ["admin_money_add", [10000000]], ["admin_set_money", [99999999]],
			["admin_give", ["wood", 100]], ["admin_give_guns", []], ["admin_set_hour", [3.0]], ["admin_spawn_car", ["zephyr"]],
			["admin_kick", [1]], ["admin_announce", ["hacked"]], ["admin", ["money", 1000000]], ["admin_tp", [1, 0, 0, 0]]]:
		Game.request(String(a[0]), a[1])
	await tree.create_timer(4.0).timeout
	_check(Game.wallet == w0, "made-up admin requests did not change money (%d -> %d)" % [w0, Game.wallet])
	_check(Game.inventory == inv0, "made-up admin requests did not change items")
	_check(Game.vehicles.size() == v0, "made-up admin requests did not add a car")
	_check(absf(Game.hour() - h0) < 0.5, "made-up admin requests did not change the clock")
	# now the host acts (about 10 s from now): log what arrives
	var got := {"big": ""}
	Events.big_message.connect(func(t: String, s: String) -> void: got.big = t + " / " + s)
	var p0 := player.global_position
	var t0 := Time.get_ticks_msec()
	var seen := {}
	while Time.get_ticks_msec() - t0 < 40000:
		await tree.create_timer(0.25).timeout
		if not is_instance_valid(player) or not player.is_inside_tree():
			break
		if not seen.has("money") and Game.wallet == w0 + 100000:
			seen.money = true
			_check(true, "money from the host arrived (+$1,000)")
		if not seen.has("wood") and int(Game.inventory.get("wood", 0)) == int(inv0.get("wood", 0)) + 100:
			seen.wood = true
			_check(true, "100 wood from the host arrived")
		if not seen.has("time") and absf(Game.hour() - 13.0) < 0.3:
			seen.time = true
			_check(true, "the clock from the host arrived (%s)" % Game.clock_text())
		if not seen.has("tp") and player.global_position.distance_to(p0) > 4.0:
			seen.tp = true
			_check(true, "the host moved me (%.1f m)" % player.global_position.distance_to(p0))
		if not seen.has("car") and Game.vehicles.size() == v0 + 1:
			seen.car = true
			_check(true, "the host's new car arrived")
		if not seen.has("big") and String(got.big).contains("Admin banner test"):
			seen.big = true
			_check(true, "the host's banner arrived: %s" % got.big)
		if not seen.has("knock") and "state" in player and String(player.state) == "ragdoll":
			seen.knock = true
			_check(true, "the host knocked me over")
	for k: String in ["money", "wood", "time", "tp", "car", "big", "knock"]:
		if not seen.has(k):
			_check(false, "%s from the host arrived" % k)
	_check(not Net.is_online(), "the host kicked me (offline now)")
