extends RefCounted
## Final playability check "newplayer" (--shot checknp_<part>): drives the real local player like a
## brand-new player would - real E presses, real keys, real panels, real buttons - and prints one
## `[check] PASS/FAIL/NOTE ...` line per step. Parts: tut, biz, tasks, perf, bed.
## Never saves (run with --nosave); pictures go to the notes folder of the check session.

const OUT := "C:/Users/Admin/AppData/Local/Claude-Data/claude_pzs8sxrjxfjjc/side-session-notes/local_2bdadb1d-8794-4264-a314-b89f06d141be/shots_check1/"
const RICH := 80000

static var _main: Node
static var _p: Player
static var _ui: GameUI
static var _toasts: Array[String] = []
static var _pass := 0
static var _fail := 0


static func run(main: Node, player: Node3D) -> void:
	_main = main
	_p = player as Player
	_ui = main.get("ui") as GameUI
	_ui.visible = true
	DirAccess.make_dir_recursive_absolute(OUT)
	Events.toast.connect(func(t: String) -> void: _toasts.append(t))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mode := Settings.cl_shot
	Settings.cl_shot = "ext_nav_" + mode   # the minimap and the arrows hide in other screenshot runs
	print("[check] START ", mode, " wallet=", Game.wallet, " pos=", _p.global_position, " tutorial_step=", Settings.tutorial_step)
	if mode.contains("help"):
		var hb := _visible_controls()
		await _key(KEY_F1)
		await _wait(0.5)
		await _report_panel("04_help_fixed", hb, true)
		await _close("help card", hb)
	if mode.contains("tut"):
		await _first_minutes()
		await _tutorial()
		await _ranch_loop()
	if mode.contains("tasks"):
		await _tasks()
	if mode.contains("stores") or mode.contains("biz"):
		await _walk_in_stores()
	if mode.contains("sweep") or mode.contains("biz"):
		await _sweep(mode)
	if mode.contains("play"):
		await _casino()
		await _bank()
	if mode.contains("drive"):
		await _drive_quick()
	if mode.contains("loan"):
		await _bank_loan()
	if mode.contains("perf"):
		await _perf()
	if mode.contains("prof"):
		await _prof()
	if mode.contains("hitch"):   # the hitch hunt (tools/hitch_tour.gd)
		await _reset("hitch")
		await (load("res://tools/hitch_tour.gd") as GDScript).call("run", _main, _p)
	if mode.contains("look"):
		await _look(mode)
	if mode.contains("bed") or mode.contains("tut"):
		await _bed()
	print("[check] DONE %s pass=%d fail=%d" % [mode, _pass, _fail])
	await _wait(0.5)
	_main.get_tree().quit()


# ------------------------------------------------------------------------------------ helpers
static func _say(ok: bool, what: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
	print("[check] %s %s" % ["PASS" if ok else "FAIL", what])


static func _note(what: String) -> void:
	print("[check] NOTE ", what)


static func _wait(t: float) -> void:
	await _main.get_tree().create_timer(t).timeout


static func _pic(n: String) -> void:
	await RenderingServer.frame_post_draw
	_main.get_viewport().get_texture().get_image().save_png(OUT + n.validate_filename() + ".png")


static func _floor(at: Vector3, up: float = 1.2, down: float = 8.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, up, 0), at - Vector3(0, down, 0))
	q.exclude = [_p.get_rid()]
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return at.y
	return (hit.position as Vector3).y


static func _put(pos: Vector3, face: Vector3) -> void:
	_p.global_position = pos
	_p.velocity = Vector3.ZERO
	var to := face - pos
	if to.length() > 0.05:
		_p.rotation.y = atan2(-to.x, -to.z)
		_p._facing = _p.rotation.y
	await _wait(0.4)


static func _put_ground(x: float, z: float, face: Vector3 = Vector3.INF) -> void:
	var at := Vector3(x, MapBuilder.height(x, z) + 3.0, z)
	at.y = _floor(at, 30.0, 40.0) + 0.1
	await _put(at, at + Vector3(0, 0, -1) if face == Vector3.INF else face)


static func _prompt() -> String:
	_p._update_interact_target()
	return String(_p.interact_target.get_prompt(_p)) if _p.interact_target else ""


static func _target_name() -> String:
	_p._update_interact_target()
	return String(_p.interact_target.name) if _p.interact_target else ""


static func _find(n: String) -> Interactable:
	for it: Node in _main.get_tree().get_nodes_in_group("interactable"):
		if String(it.name) == n:
			return it as Interactable
	return null


static func _find_prefix(pre: String) -> Interactable:
	for it: Node in _main.get_tree().get_nodes_in_group("interactable"):
		if String(it.name).begins_with(pre):
			return it as Interactable
	return null


static func _key(code: Key) -> void:
	await _main.call("_ui_key", code)


static func _click(c: Control) -> void:
	await _main.call("_ui_click", c)


static func _set_wallet(c: int) -> void:
	Game.wallet = c
	Events.wallet_changed.emit(c)


static func _visible_controls() -> Dictionary:
	var out := {}
	var stack: Array[Node] = [_main.get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is SubViewport:
			continue
		if n is Control:
			if not (n as Control).visible:
				continue
			if (n as Control).is_visible_in_tree():
				out[n.get_instance_id()] = n
		elif n is CanvasLayer and not (n as CanvasLayer).visible:
			continue
		for ch: Node in n.get_children():
			stack.append(ch)
	return out


static func _new_controls(before: Dictionary) -> Array[Control]:
	var out: Array[Control] = []
	var now := _visible_controls()
	for id: int in now:
		if not before.has(id):
			out.append(now[id] as Control)
	return out


static func _buttons(cs: Array[Control]) -> Array[BaseButton]:
	var out: Array[BaseButton] = []
	for c: Control in cs:
		if c is BaseButton:
			out.append(c as BaseButton)
	return out


static func _btn_text(b: BaseButton) -> String:
	if b is Button:
		return String((b as Button).text).replace("\n", " / ")
	return "<%s>" % b.name


static func _in_scroll(c: Control) -> bool:
	var n: Node = c.get_parent()
	while n:
		if n is ScrollContainer:
			return true
		n = n.get_parent()
	return false


## Looks for text that is cut off or controls that hang off the screen. Returns the problems.
static func _layout(cs: Array[Control]) -> Array[String]:
	var bad: Array[String] = []
	var view := _main.get_viewport().get_visible_rect().grow(2.0)
	for c: Control in cs:
		if not is_instance_valid(c) or c.get_viewport() != _main.get_viewport():
			continue
		var r := c.get_global_rect()
		var texty := c is Label or c is Button or c is LineEdit or c is RichTextLabel
		if texty and r.size.x > 1.0 and not _in_scroll(c) and not view.encloses(r):
			bad.append("off screen: %s '%s' rect=%s" % [c.get_class(), _ctext(c).left(40), str(Rect2i(r))])
		if c is Label:
			var l := c as Label
			if l.text != "" and l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.get_minimum_size().x > l.size.x + 3.0 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				bad.append("label cut: '%s'" % l.text.left(50))
			elif l.text != "" and l.get_line_count() > l.get_visible_line_count() and l.get_visible_line_count() > 0:
				bad.append("label lines cut (%d of %d shown): '%s'" % [l.get_visible_line_count(), l.get_line_count(), l.text.left(50)])
		elif c is Button:
			var b := c as Button
			if b.text != "" and (b.clip_text or b.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				var w := 0.0
				for line: String in b.text.split("\n"):
					w = maxf(w, b.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x)
				if w > b.size.x - 4.0:
					bad.append("button text cut: '%s'" % b.text.left(50))
	return bad


static func _ctext(c: Control) -> String:
	if c is Label:
		return (c as Label).text
	if c is Button:
		return (c as Button).text
	if c is RichTextLabel:
		return (c as RichTextLabel).text
	return String(c.name)


static func _all_text(cs: Array[Control]) -> String:
	var out := ""
	for c: Control in cs:
		if c is Label or c is RichTextLabel:
			out += _ctext(c) + "\n"
	return out


static func _price(t: String) -> int:
	var re := RegEx.create_from_string("\\$([0-9][0-9,]*)(\\.[0-9]+)?")
	var m := re.search(t)
	if m == null:
		return -1
	var whole := int(m.get_string(1).replace(",", ""))
	var cents := 0
	if m.get_string(2) != "":
		cents = int(m.get_string(2).substr(1).rpad(2, "0").left(2))
	return whole * 100 + cents


static func _is_buy(t: String) -> bool:
	var low := t.to_lower()
	if low.begins_with("sell") or low.begins_with("pay") or low.contains("close") or low.contains("cash out") or low.contains("withdraw"):
		return false
	return t.contains("$") or low.begins_with("buy")


static func _panel_open(before: Dictionary) -> bool:
	return _ui.open_panel != "" or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not _buttons(_new_controls(before)).is_empty()


## Back to a clean walking player with nothing open. Says what it had to force.
static func _reset(tag: String) -> void:
	if _ui.open_panel != "":
		_ui.call("_close_panel")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _p.carrying != "":
		Game.request("drop_carry")
		await _wait(0.3)
	if _p.seat_vehicle != null:
		Game.request("exit_vehicle", [String(_p.seat_vehicle.name)])
		await _wait(0.8)
	if _p.state != "walk":
		_note("%s: had to force the player out of state '%s'" % [tag, _p.state])
		if _p.state == "sleep":
			_p.wake_up()
		elif _p.state == "fish":
			_p.stop_fishing()
		else:
			_p.state = "walk"
	if Game.wallet < RICH / 2:
		_set_wallet(RICH)


## Esc like a player; checks that whatever was opened is gone and the player can walk again.
static func _close(tag: String, before: Dictionary) -> void:
	if not _panel_open(before):
		return
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	if _ui.open_panel == "pause":
		_say(false, "%s: Esc opened the pause menu instead of closing what was open" % tag)
		await _key(KEY_ESCAPE)
		await _wait(0.3)
	if _ui.open_panel != "" or not _buttons(_new_controls(before)).is_empty():
		await _key(KEY_ESCAPE)
		await _wait(0.3)
	var left := _buttons(_new_controls(before))
	if _ui.open_panel != "" or not left.is_empty():
		var names: Array[String] = []
		for b: BaseButton in left.slice(0, 5):
			names.append(_btn_text(b))
		_say(false, "%s: Esc does not close it (panel='%s' mouse_free=%s buttons_left=%s)" % [tag, _ui.open_panel, str(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED), str(names)])
	else:
		_say(true, "%s: Esc closes it" % tag)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


static func _report_panel(tag: String, before: Dictionary, shot: bool) -> void:
	var cs := _new_controls(before)
	var bs := _buttons(cs)
	var names: Array[String] = []
	for b: BaseButton in bs.slice(0, 40):
		names.append(_btn_text(b))
	print("[check] PANEL %s panel='%s' buttons(%d)=%s" % [tag, _ui.open_panel, bs.size(), str(names)])
	var bad := _layout(cs)
	for c: Control in cs:
		if c is ScrollContainer and c.get_child_count() > 0 and c.get_child(0) is Control:
			var inner := c.get_child(0) as Control
			if inner.size.y > c.size.y + 2.0:
				print("[check] SCROLL %s: the content is %.0f px tall in a %.0f px window (the rest needs the mouse wheel)" % [tag, inner.size.y, c.size.y])
	if bad.is_empty():
		_say(true, "%s: nothing cut off or off screen" % tag)
	else:
		_say(false, "%s: layout: %s" % [tag, " | ".join(bad.slice(0, 5))])
	if shot:
		await _pic(tag)


## Rows of plain buttons (tabs): click each one, check the panel stays sane.
static func _tabs(tag: String, before: Dictionary) -> void:
	for i in 9:
		var row := _tab_row(before)
		if i >= row.size():
			break
		var b := row[i]
		var t := _btn_text(b)
		if b.disabled:
			continue
		await _click(b)
		await _wait(0.35)
		if not _panel_open(before):
			_say(false, "%s: tab '%s' closed the panel" % [tag, t])
			return
		var bad := _layout(_new_controls(before))
		_say(bad.is_empty(), "%s tab '%s': %s" % [tag, t, "fits" if bad.is_empty() else " | ".join(bad.slice(0, 4))])
		if i < 6:
			await _pic("%s_tab%d" % [tag, i])


static func _tab_row(before: Dictionary) -> Array[BaseButton]:
	for c: Control in _new_controls(before):
		if not (c is HBoxContainer or c is HFlowContainer):
			continue
		var row: Array[BaseButton] = []
		var ok := true
		for ch: Node in c.get_children():
			if ch is Button and (ch as Button).visible:
				var low := String((ch as Button).text).to_lower()
				if low.contains("$") or low.begins_with("buy") or low.begins_with("sell") or low.begins_with("pay") or low.contains("close") or low.contains("leave") or low.contains("back") or low.contains("quit") or low.length() > 22 or low.length() < 2 or low.is_valid_int() or low.begins_with("+") or low.begins_with("-") or low.contains("bet") or low.contains("spin") or low.contains("play") or low.contains("start") or low.contains("deposit") or low.contains("borrow") or low.contains("all") or low.contains("cancel") or low.contains("done") or low.contains("random") or low.contains("save") or low.contains("reset") or low.contains("ok") or low.contains("remove") or low.contains("clear") or low.contains("stop") or low.contains("yes") or low.contains("no"):
					ok = false
				row.append(ch as Button)
			elif ch is Control and (ch as Control).visible and not (ch is Label):
				ok = false
		if ok and row.size() >= 2 and row.size() <= 9:
			return row
	return []


## The cheapest thing: with money the wallet must move, without money it must stay >= 0 and say why.
static func _buy(tag: String, before: Dictionary) -> void:
	var best: BaseButton = null
	var best_price := 1 << 60
	for b: BaseButton in _buttons(_new_controls(before)):
		var t := _btn_text(b)
		if b.disabled or not _is_buy(t):
			continue
		var pr := _price(t)
		if pr < 0:
			pr = 1 << 40
		if pr < best_price:
			best_price = pr
			best = b
	if best == null:
		return
	var text := _btn_text(best)
	_set_wallet(RICH)
	var w0 := Game.wallet
	var t0 := _toasts.size()
	await _click(best)
	await _wait(0.6)
	if Game.wallet == w0 and _toasts.size() == t0 and not text.to_lower().begins_with("buy"):
		for b2: BaseButton in _buttons(_new_controls(before)):
			if _btn_text(b2).to_lower().begins_with("buy") and not b2.disabled:
				_note("%s: '%s' only picks the thing, buying with '%s'" % [tag, text, _btn_text(b2)])
				text = _btn_text(b2)
				best_price = _price(text) if _price(text) >= 0 else (1 << 40)
				if best_price < (1 << 40):
					_set_wallet(maxi(RICH, best_price))
				w0 = Game.wallet
				await _click(b2)
				await _wait(0.8)
				break
	var d := Game.wallet - w0
	var msg := str(_toasts.slice(t0))
	var priced := best_price < (1 << 40)
	if priced:
		_say(d == -best_price or (d == 0 and _toasts.size() > t0), "%s buy '%s' with money: wallet %+d cents, says %s" % [tag, text, d, msg])
	else:
		_say(d < 0 or _toasts.size() > t0, "%s buy '%s' with money: wallet %+d cents, says %s" % [tag, text, d, msg])
	if not _panel_open(before):
		_note("%s: panel closed after buying" % tag)
		return
	# now broke: find the same button again (panels rebuild)
	_set_wallet(0)
	await _wait(0.3)
	var again: BaseButton = null
	for b: BaseButton in _buttons(_new_controls(before)):
		if _btn_text(b) == text:
			again = b
			break
	if again == null:
		_note("%s: buy button '%s' is gone when broke" % [tag, text])
	elif again.disabled:
		_say(true, "%s buy '%s' without money: button is greyed out" % [tag, text])
	else:
		t0 = _toasts.size()
		await _click(again)
		await _wait(0.6)
		_say(Game.wallet == 0 and _toasts.size() > t0, "%s buy '%s' without money: wallet=%d, says %s" % [tag, text, Game.wallet, str(_toasts.slice(t0))])
	_set_wallet(RICH)


# ------------------------------------------------------------------------------------ part 1
static func _first_minutes() -> void:
	# loading card
	_ui.show_loading("Opening the ranch...", "Big Head Ranch")
	await _wait(0.5)
	var before := {}
	_say(_ui.loading != null and _ui.loading.visible, "loading card shows")
	if _ui.loading_tip:
		print("[check] INFO loading tip: ", _ui.loading_tip.text)
	await _pic("01_loading")
	_ui.loading.visible = false
	# Grandpa's letter
	before = _visible_controls()
	_ui.call("_show_intro")
	await _wait(0.6)
	_say(_ui.open_panel != "", "intro letter opens (panel='%s')" % _ui.open_panel)
	print("[check] TEXT intro: ", _all_text(_new_controls(before)).replace("\n", " // "))
	await _report_panel("02_intro", before, true)
	await _close("intro letter", before)
	await _reset("intro")
	# character + outfit picker
	before = _visible_controls()
	_ui.open_creator(true)
	await _wait(0.8)
	_say(_ui.open_panel != "", "character picker opens (panel='%s')" % _ui.open_panel)
	await _report_panel("03_creator", before, true)
	await _tabs("03_creator", before)
	await _close("character picker", before)
	await _reset("creator")
	# help card with the real F1 key
	before = _visible_controls()
	await _key(KEY_F1)
	await _wait(0.4)
	_say(_ui.open_panel == "help", "F1 opens the help card (panel='%s')" % _ui.open_panel)
	var help := _all_text(_new_controls(before)).replace("[b]", "").replace("[/b]", "")
	print("[check] TEXT help: ", help.replace("\n", " // "))
	for need: Array in [["J", "task"], ["I", "inventory"], ["1-6", "backpack"], ["R", "punch"], ["Y", "switch"], ["Z", "backpack"], ["E", "use"], ["M", "map"], ["F1", "this page"]]:
		var has_key := help.contains(String(need[0]) + " ") or help.contains(String(need[0]) + ":") or help.contains(String(need[0]) + ",") or help.contains(String(need[0]) + "\n")
		_say(has_key and help.to_lower().contains(String(need[1])), "help card names %s (%s)" % [need[0], need[1]])
	await _report_panel("04_help", before, true)
	await _close("help card", before)
	await _reset("help")
	if _ui.keys_hint:
		_say(_ui.keys_hint.visible and _ui.keys_hint.text.contains("J") and _ui.keys_hint.text.contains("F1"), "key hint line on screen: '%s'" % _ui.keys_hint.text)
	# inventory with the real I key, map with the real M key
	before = _visible_controls()
	await _key(KEY_I)
	await _wait(0.4)
	_say(_ui.open_panel == "inventory", "I opens the inventory (panel='%s')" % _ui.open_panel)
	await _report_panel("05_inventory", before, true)
	await _close("inventory", before)
	await _reset("inventory")
	before = _visible_controls()
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	_say(_ui.open_panel == "pause", "Esc opens the pause menu (panel='%s')" % _ui.open_panel)
	await _report_panel("06_pause", before, true)
	await _close("pause menu", before)
	await _reset("pause")


static func _tutorial() -> void:
	var hud: Node = NavExt.hud
	Settings.tutorial_step = 0
	await _wait(1.2)
	_say(_ui.tut_box.visible, "tutorial box shows at step 1: '%s'" % _ui.tut_label.text)
	if not _ui.tut_box.is_visible_in_tree():
		var hn: Node = _ui.tut_box
		while hn and hn is CanvasItem and (hn as CanvasItem).visible:
			hn = hn.get_parent()
		_note("the tutorial box is not on screen: '%s' above it is hidden" % (String(hn.name) if hn else "?"))
	await _put(RanchSpots.SPAWN + Vector3(0, 0.3, 0), RanchSpots.SPAWN + Vector3(-5, 0, 0))
	await _wait(1.0)
	await _pic("10_tutorial_start")
	var world: Node = _main.get("world")
	for i in Settings.TUTORIAL.size():
		if Settings.tutorial_step > i:
			continue
		var id := String(Settings.TUTORIAL[i][0])
		Settings.tutorial_step = i
		await _wait(1.3)
		var spot: Vector2 = NavTutorial.spot(id)
		var dest: Vector2 = hud.get("dest")
		var shown := _ui.tut_label.text
		print("[check] INFO tutorial step %d '%s' text='%s' arrow=%s wanted=%s tracking=%s" % [i + 1, id, shown, str(dest), str(spot), str(hud.call("tracking"))])
		if id == "map" or id == "snowball":
			_say(true, "step %d (%s) needs no arrow" % [i + 1, id])
		elif id == "drive":
			pass
		else:
			var here := Vector2(_p.global_position.x, _p.global_position.z)
			var there := dest == Vector2.INF and here.distance_to(spot) < 30.0
			_say(there or (dest != Vector2.INF and dest.distance_to(spot) < 3.0), "step %d (%s): arrow + minimap line point at %s%s" % [i + 1, id, str(dest), " (already standing there, arrow rests)" if there else ""])
		match id:
			"till", "plant", "water":
				# stand where the arrow points, then use the nearest plot from there
				await _put_ground(spot.x, spot.y)
				var near: Vector3 = _nearest_plot(world, Vector3(spot.x, 0, spot.y)) if i == 0 else world.call("plot_position", _tut_plot)
				var d: float = Vector2(near.x, near.z).distance_to(spot)
				_say(d < 12.0, "step %d (%s): the arrow lands %.1f m from a field plot" % [i + 1, id, d])
				await _put(near + Vector3(0.6, 0.3, 0.6), near)
				var pr := _prompt()
				_p.do_interact_bot()
				await _wait(0.9)
				_say(Settings.tutorial_step > i, "step %d (%s): prompt '%s' -> E completes it" % [i + 1, id, pr])
				if i == 0:
					await _pic("11_tutorial_field")
			"feed":
				await _put_ground(spot.x, spot.y)
				await _wait(0.3)
				var pr2 := _prompt()
				var tn := _target_name()
				_say(tn.begins_with("Trough"), "step %d (feed): standing on the arrow gives the trough prompt (got '%s' from '%s')" % [i + 1, pr2, tn])
				await _pic("12_tutorial_feed")
				if not tn.begins_with("Trough"):
					var tr := _find_prefix("Trough_cow")
					if tr:
						await _put(Vector3(tr.global_position.x, _floor(tr.global_position) + 0.1, tr.global_position.z - 0.8), tr.global_position)
						pr2 = _prompt()
				print("[check] INFO feed in bag: ", int(Game.inventory.get("feed", 0)), " prompt: ", pr2)
				_p.do_interact_bot()
				await _wait(0.9)
				_say(Settings.tutorial_step > i, "step %d (feed): E at the trough completes it (prompt '%s')" % [i + 1, pr2])
			"map":
				var before := _visible_controls()
				await _key(KEY_M)
				await _wait(0.5)
				_say(_ui.open_panel == "map" and Settings.tutorial_step > i, "step %d (map): M opens the map and completes it" % (i + 1))
				await _report_panel("13_map", before, true)
				await _close("map", before)
				await _reset("map")
			"drive":
				await _put(RanchSpots.SPAWN + Vector3(0, 0.3, 0), RanchSpots.SPAWN + Vector3(5, 0, 0))
				await _wait(1.6)
				spot = hud.get("dest")
				_say(spot != Vector2.INF and spot.distance_to(Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)) < 80.0, "step %d (drive): on foot the arrow points at a car on the ranch (%s, '%s')" % [i + 1, str(spot), str(hud.get("dest_title"))])
				if spot == Vector2.INF:
					spot = Vector2(-186, 17)
				await _put_ground(spot.x + 2.3, spot.y, Vector3(spot.x, 0, spot.y))
				await _wait(0.5)
				var vp := String(world.call("vehicle_zone_prompt", _p)) if world.has_method("vehicle_zone_prompt") else ""
				print("[check] INFO drive: on-foot arrow=%s prompt there='%s' interact='%s'" % [str(spot), vp, _prompt()])
				await _pic("14_tutorial_car")
				_p.do_interact_bot()
				await _wait(1.2)
				_say(_p.seat_vehicle != null, "step %d (drive): E next to the arrow's car gets you in (state=%s)" % [i + 1, _p.state])
				if _p.seat_vehicle != null:
					var v := _p.seat_vehicle as Node3D
					var spot2: Vector2 = NavTutorial.spot(id)
					print("[check] INFO drive: arrow once seated=%s (step text '%s')" % [str(spot2), shown])
					var road := Vector3(spot2.x, MapBuilder.height(spot2.x, spot2.y) + 1.2, spot2.y)
					if road.x <= 96.0:
						road.x = 100.0
					v.global_position = road
					if v is RigidBody3D:
						(v as RigidBody3D).linear_velocity = Vector3.ZERO
					await _wait(1.5)
					_say(Settings.tutorial_step > i, "step %d (drive): arriving in town completes it (car at %s)" % [i + 1, str(v.global_position)])
					await _pic("15_tutorial_town")
					Game.request("exit_vehicle", [String(_p.seat_vehicle.name)])
					await _wait(1.0)
					if _p.seat_vehicle != null:
						_p.do_interact_bot()
						await _wait(1.0)
					_say(_p.seat_vehicle == null, "getting out of the car works (state=%s)" % _p.state)
				await _reset("drive")
			"snowball":
				for down: bool in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					Input.parse_input_event(ev)
					await _wait(0.25)
				await _wait(0.6)
				_say(Settings.tutorial_step > i, "step %d (snowball): left mouse throws and completes it" % (i + 1))
			"sell":
				await _put_ground(spot.x + 2.0, spot.y)
				var pr3 := _prompt()
				var tn3 := _target_name()
				_say(tn3 == "Stand", "step %d (sell): standing on the arrow gives the stand prompt ('%s' from '%s')" % [i + 1, pr3, tn3])
				await _pic("16_tutorial_stand")
				_p.do_interact_bot()
				await _wait(0.9)
				_say(Settings.tutorial_step > i, "step %d (sell): E at the stand completes it" % (i + 1))
	await _wait(1.0)
	_say(Settings.tutorial_step >= Settings.TUTORIAL.size(), "tutorial reaches its end (step %d of %d)" % [Settings.tutorial_step, Settings.TUTORIAL.size()])
	_say(not _ui.tut_box.visible, "tutorial box goes away at the end")
	print("[check] TOASTS tutorial: ", str(_toasts))
	_toasts.clear()


static var _tut_plot := 0


static func _nearest_plot(world: Node, from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := 1e9
	for i in mini(Game.plots.size(), Game.TREE_LOT_FIRST):
		var pp: Vector3 = world.call("plot_position", i)
		var d := Vector2(pp.x - from.x, pp.z - from.z).length()
		if d < bd and not bool(Game.plots[i].t):
			bd = d
			best = pp
			_tut_plot = i
	if bd > 1e8:
		best = world.call("plot_position", 0)
	return best


static func _ranch_loop() -> void:
	var world: Node = _main.get("world")
	await _reset("ranch")
	# find the plot the tutorial planted
	var idx := -1
	for i in mini(Game.plots.size(), Game.TREE_LOT_FIRST):
		if String(Game.plots[i].c) != "":
			idx = i
			break
	_say(idx >= 0, "a planted plot exists after the tutorial")
	if idx >= 0:
		var pp: Vector3 = world.call("plot_position", idx)
		await _put(pp + Vector3(0.6, 0.3, 0.6), pp)
		print("[check] INFO plot prompt while growing: '%s'" % _prompt())
		Game.plots[idx].s = 3
		await _wait(0.5)
		var pr := _prompt()
		var inv0 := str(Game.inventory)
		_p.do_interact_bot()
		await _wait(0.9)
		_say(pr.begins_with("E: Harvest") and str(Game.inventory) != inv0, "harvest: prompt '%s' -> the crop lands in the ranch stock" % pr)
		await _pic("20_harvest")
	var stand := _find("Stand")
	if stand:
		await _put(Vector3(stand.global_position.x, _floor(stand.global_position) + 0.1, stand.global_position.z), MapBuilder.STAND_POS)
		var w0 := Game.wallet
		var pr2 := _prompt()
		_p.do_interact_bot()
		await _wait(0.9)
		_say(Game.wallet > w0, "sell at the ranch stand: '%s' -> wallet %+d cents" % [pr2, Game.wallet - w0])
	var fridge := _find("Fridge")
	if fridge:
		await _put(Vector3(fridge.global_position.x, _floor(fridge.global_position) + 0.1, fridge.global_position.z), MapBuilder.BED_POS)
		var h0: float = _p.hunger
		var pr3 := _prompt()
		var t0 := _toasts.size()
		_p.do_interact_bot()
		await _wait(0.9)
		_say(pr3 != "" and (_p.hunger != h0 or _toasts.size() > t0), "eat a snack at the house: '%s' -> hunger %.0f -> %.0f, says %s" % [pr3, h0, _p.hunger, str(_toasts.slice(t0))])
		await _pic("21_house")
	print("[check] TOASTS ranch: ", str(_toasts))
	_toasts.clear()


static func _bed() -> void:
	await _reset("bed")
	var bed := _find("Bed")
	if bed == null:
		_say(false, "no bed interactable on the ranch")
		return
	Game.minutes = 21.5 * 60.0
	var day0 := Game.day
	await _put(Vector3(MapBuilder.BED_POS.x, _floor(MapBuilder.BED_POS + Vector3(0, 0.5, 1.8)) + 0.1, MapBuilder.BED_POS.z + 1.8), MapBuilder.BED_POS)
	await _wait(0.4)
	var pr := _prompt()
	var tn := _target_name()
	await _pic("30_bed_before")
	_p.do_interact_bot()
	var t := 0.0
	var slept := false
	while t < 14.0:
		await _wait(0.5)
		t += 0.5
		if _p.state == "sleep":
			slept = true
		if Game.day > day0:
			break
		if t == 3.0:
			await _pic("31_bed_in")
	_say(slept, "bed: prompt '%s' (from '%s') -> E puts you to sleep" % [pr, tn])
	_say(Game.day == day0 + 1, "sleeping skips to the next morning (day %d -> %d, clock %02d:%02d)" % [day0, Game.day, int(Game.minutes / 60.0), int(Game.minutes) % 60])
	await _wait(4.0)
	if _p.state != "walk":
		_p.do_interact_bot()
		await _wait(2.5)
	_say(_p.state == "walk", "after waking up the player can walk again (state=%s)" % _p.state)
	var fy := _floor(_p.global_position, 1.0, 6.0)
	_say(absf(_p.global_position.y - fy) < 1.2, "woke up standing on a floor (feet %.2f, floor %.2f, at %s)" % [_p.global_position.y, fy, str(_p.global_position)])
	await _pic("32_bed_after")
	print("[check] TOASTS bed: ", str(_toasts))
	_toasts.clear()


# ------------------------------------------------------------------------------------ tasks (J)
static func _tasks() -> void:
	var hud: Node = NavExt.hud
	var world: Node = _main.get("world")
	await _reset("tasks")
	await _put(RanchSpots.SPAWN + Vector3(0, 0.3, 0), RanchSpots.SPAWN + Vector3(5, 0, 0))
	Settings.tutorial_step = Settings.TUTORIAL.size()
	var before := _visible_controls()
	await _key(KEY_J)
	await _wait(0.6)
	var opened := _panel_open(before)
	_say(opened, "J opens the task list")
	await _report_panel("40_tasks", before, true)
	# pick the first real task row with a real click
	var picked := false
	var first_row: BaseButton = null
	for b: BaseButton in _buttons(_new_controls(before)):
		if b.disabled or not _in_scroll(b):
			continue
		if first_row == null or b.global_position.y < first_row.global_position.y:
			first_row = b
	if first_row:
		await _click(first_row)
		await _wait(0.6)
		picked = bool(hud.call("tracking"))
		_say(picked, "clicking the first task row starts the arrow (dest=%s)" % str(hud.get("dest")))
	if not picked:
		_note("no task row could be clicked")
	await _close("task list", before)
	await _reset("tasks")
	await _pic("41_task_arrow")
	# every task: is there something to use where the arrow lands, and does a route exist
	var its: Array[Node] = _main.get_tree().get_nodes_in_group("interactable")
	for row: Dictionary in NavTasks.list(world):
		var pos: Vector2 = row.pos
		var best := ""
		var bd := 1e9
		for it: Node in its:
			var ip: Vector3 = (it as Node3D).global_position
			var d := Vector2(ip.x, ip.z).distance_to(pos)
			if d < bd:
				bd = d
				best = String(it.name)
		var route: PackedVector2Array = NavGraph.route(Vector2(_p.global_position.x, _p.global_position.z), pos)
		var ok := (bd < 14.0 or String(row.id).begins_with("place_")) and route.size() >= 2
		_say(ok, "task '%s' (%s) -> %s: nearest thing to use '%s' at %.1f m, route points %d" % [row.title, row.id, str(pos), best, bd, route.size()])
	# one task start to finish: arrow there, walk in, it completes
	var rows: Array = NavTasks.list(world)
	if not rows.is_empty():
		var row0: Dictionary = rows[rows.size() / 2]
		var got: Array = [false]
		var cb := func(_id: String, _t: String, _pos: Vector2) -> void: got[0] = true
		hud.connect("arrived", cb)
		hud.call("track", String(row0.id), String(row0.title), row0.pos as Vector2)
		await _wait(0.5)
		var rp: Vector2 = row0.pos
		await _put_ground(rp.x + 1.5, rp.y + 1.5)
		await _wait(2.0)
		_say(bool(got[0]) or not bool(hud.call("tracking")), "task '%s': walking onto the spot completes it and clears the arrow" % row0.title)
		await _pic("42_task_arrived")
		hud.disconnect("arrived", cb)
	print("[check] TOASTS tasks: ", str(_toasts))
	_toasts.clear()


# ------------------------------------------------------------------------------------ every E in the world
static func _sweep_key(it: Node) -> String:
	var n := String(it.name)
	if n.begins_with("@") or n.begins_with("_"):
		return "?" + String(it.call("get_prompt", _p)).left(26)
	if n.begins_with("Shelf_") or n.begins_with("Till_") or n.begins_with("Exit_") or n.begins_with("Folk_") or n.begins_with("WinterFolk_") or n.begins_with("CaveFolk_guest"):
		return n.get_slice("_", 0) + "_*"
	var out := ""
	for ch in n:
		if not ch.is_valid_int():
			out += ch
	return out


static func _sweep(mode: String) -> void:
	var counts := {}
	var firsts: Array[Node3D] = []
	var kinds: Array[String] = []
	for it: Node in _main.get_tree().get_nodes_in_group("interactable"):
		var k := _sweep_key(it)
		counts[k] = int(counts.get(k, 0)) + 1
		var cap := 12 if (k.to_lower().contains("cab") or k.to_lower().contains("arcade") or k.to_lower().contains("machine")) else 1
		if int(counts[k]) <= cap:
			firsts.append(it as Node3D)
			kinds.append(k.to_lower())
	print("[check] LIST %d kinds of things to use: %s" % [counts.size(), str(counts)])
	var only := ""
	if mode.contains(":"):
		only = mode.get_slice(":", 1).to_lower()
	var n := 0
	for i in firsts.size():
		var it := firsts[i]
		if not is_instance_valid(it):
			continue
		var nm := String(it.name)
		if nm == "Bed" or nm.begins_with("Shelf_") or nm.begins_with("Till_") or nm.begins_with("Exit_"):
			continue
		if only != "":
			var hit := false
			for term: String in only.split("+", false):
				if (term.begins_with("=") and kinds[i] == term.substr(1)) or (not term.begins_with("=") and (kinds[i].contains(term) or nm.to_lower().contains(term))):
					hit = true
			if not hit:
				continue
		n += 1
		await _use_one(it, "s%03d_%s" % [n, nm.left(24)])
	print("[check] TOASTS sweep tail: ", str(_toasts))
	_toasts.clear()


static func _use_one(it: Node3D, tag: String) -> void:
	await _reset(tag)
	var nm := String(it.name)
	var ip := it.global_position
	var fy := _floor(ip, 0.6, 6.0)
	var spots: Array[Vector3] = [Vector3(ip.x, fy + 0.1, ip.z)]
	var rad: float = float(it.get("interact_radius")) if it.get("interact_radius") != null else 2.5
	var r := minf(rad * 0.55, 1.6)
	for o: Vector3 in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		spots.append(Vector3(ip.x + o.x, _floor(ip + o, 0.6, 6.0) + 0.1, ip.z + o.z))
	var got := false
	var placed := Vector3.ZERO
	for s: Vector3 in spots:
		await _put(s, ip)
		placed = s
		_p._update_interact_target()
		if _p.interact_target == it:
			got = true
			break
	var pr := String(it.call("get_prompt", _p))
	if _p.global_position.y < placed.y - 3.0:
		_say(false, "%s: the player fell %.1f m after standing at it (%s)" % [tag, placed.y - _p.global_position.y, str(ip)])
	if pr == "":
		print("[check] SKIP %s at %s: no prompt for an empty-handed player" % [nm, str(Vector3i(ip))])
		return
	if not got:
		_note("%s: prompt '%s' is hidden behind '%s' when standing at it (%s)" % [tag, pr.left(50), _target_name(), str(Vector3i(ip))])
	var before := _visible_controls()
	var pos0 := _p.global_position
	var st0 := _p.state
	var w0 := Game.wallet
	var t0 := _toasts.size()
	var inv0 := str(Game.inventory)
	var carry0: String = _p.carrying
	if got:
		_p.do_interact_bot()
	else:
		it.call("interact", _p)
	await _wait(1.1)
	var what: Array[String] = []
	if _ui.open_panel != "":
		what.append("panel '%s'" % _ui.open_panel)
	var newb := _buttons(_new_controls(before))
	if _ui.open_panel == "" and not newb.is_empty():
		what.append("own panel (%d buttons)" % newb.size())
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _ui.open_panel == "" and newb.is_empty():
		what.append("mouse freed, no buttons")
	if _p.global_position.distance_to(pos0) > 4.0:
		what.append("moved to %s" % str(Vector3i(_p.global_position)))
	if _p.state != st0:
		what.append("state %s" % _p.state)
	if _p.seat_vehicle != null:
		what.append("in a vehicle")
	if Game.wallet != w0:
		what.append("wallet %+d" % (Game.wallet - w0))
	if str(Game.inventory) != inv0:
		what.append("stock changed")
	if String(_p.carrying) != carry0:
		what.append("carrying '%s'" % _p.carrying)
	if _toasts.size() > t0:
		what.append("says %s" % str(_toasts.slice(t0)))
	if what.is_empty():
		print("[check] QUIET %s at %s: prompt '%s' -> nothing a player can see changed" % [tag, str(Vector3i(ip)), pr.left(70)])
		return
	print("[check] USED %s at %s: prompt '%s' -> %s" % [tag, str(Vector3i(ip)), pr.left(70), ", ".join(what)])
	if _panel_open(before):
		await _report_panel(tag, before, true)
		await _tabs(tag, before)
		await _buy(tag, before)
		await _close(tag, before)
	elif _p.global_position.distance_to(pos0) > 4.0 or _p.state != st0:
		await _wait(0.6)
		var f2 := _floor(_p.global_position, 1.0, 6.0)
		if _p.state == "walk":
			_say(absf(_p.global_position.y - f2) < 1.3, "%s: lands on a floor (feet %.2f, floor %.2f)" % [tag, _p.global_position.y, f2])
		await _pic(tag)
		if _p.state != "walk" and _p.state != st0:
			# a seat or the like: E again should let you go
			_p.do_interact_bot()
			await _wait(1.2)
			if _p.state != "walk":
				await _key(KEY_E)
				await _wait(1.0)
			var how := "E"
			if _p.state != "walk":
				how = "a step forward (W)"
				await _key(KEY_W)
				await _wait(1.0)
			if _p.state != "walk":
				how = "X"
				await _key(KEY_X)
				await _wait(1.0)
			_say(_p.state == "walk", "%s: %s lets you up again (state=%s)" % [tag, how, _p.state])


static func _walk_in_stores() -> void:
	for shop: String in StoreInteriors.WALK_IN:
		await _reset("store " + shop)
		var door := _find("Shop_" + shop)
		if door == null:
			_note("walk-in store '%s' has no Shop_%s door" % [shop, shop])
			continue
		var dp := door.global_position
		await _put(Vector3(dp.x, _floor(dp, 0.6, 6.0) + 0.1, dp.z), dp + Vector3(0, 0, -1))
		var pr := _prompt()
		var got := _target_name() == "Shop_" + shop
		if got:
			_p.do_interact_bot()
		else:
			door.interact(_p)
		await _wait(1.3)
		var inside := String(StoreInteriors.room_of(_p.global_position)) == shop
		_say(inside and got, "%s: door prompt '%s' -> E takes you inside (prompt owner ok=%s)" % [shop, pr.left(50), str(got)])
		if not inside:
			continue
		await _pic("w_%s_inside" % shop)
		var shelf := _find_prefix("Shelf_%s_" % shop)
		var till := _find("Till_" + shop)
		var exit := _find("Exit_" + shop)
		if shelf and till:
			var sp := shelf.global_position
			var rc: Vector3 = StoreInteriors.room_center(shop)
			var stand_at := sp + (Vector3(rc.x, sp.y, rc.z) - sp).normalized() * 0.9
			await _put(Vector3(stand_at.x, _floor(stand_at, 0.6, 4.0) + 0.1, stand_at.z), sp)
			var spr := _prompt()
			var sgot := _target_name().begins_with("Shelf_" + shop)
			if sgot:
				_p.do_interact_bot()
			else:
				shelf.interact(_p)
			await _wait(0.8)
			var owed: int = Game.unpaid_total(Net.my_id(), shop)
			_say(owed > 0 and sgot, "%s: shelf prompt '%s' -> owes %d cents" % [shop, spr.left(60), owed])
			var tp := till.global_position
			var tat := tp + (Vector3(rc.x, tp.y, rc.z) - tp).normalized() * 0.9
			# broke first
			_set_wallet(0)
			await _put(Vector3(tat.x, _floor(tat, 0.6, 4.0) + 0.1, tat.z), tp)
			var tpr := _prompt()
			var tgot := _target_name() == "Till_" + shop
			var t0 := _toasts.size()
			if tgot:
				_p.do_interact_bot()
			else:
				till.interact(_p)
			await _wait(0.8)
			_say(Game.wallet == 0 and Game.unpaid_total(Net.my_id(), shop) == owed and _toasts.size() > t0, "%s: paying with an empty wallet is refused with a message: %s (till prompt '%s', owner ok=%s)" % [shop, str(_toasts.slice(t0)), tpr.left(40), str(tgot)])
			_set_wallet(RICH)
			await _wait(0.3)
			t0 = _toasts.size()
			if tgot:
				_p.do_interact_bot()
			else:
				till.interact(_p)
			await _wait(0.8)
			_say(Game.wallet == RICH - owed and Game.unpaid_total(Net.my_id(), shop) == 0, "%s: paying %d cents at the till takes exactly that (wallet %+d), says %s" % [shop, owed, Game.wallet - RICH, str(_toasts.slice(t0))])
		else:
			_note("%s: no shelf or no till inside (shelf=%s till=%s)" % [shop, str(shelf != null), str(till != null)])
		if exit:
			var ep := exit.global_position
			var rc2: Vector3 = StoreInteriors.room_center(shop)
			var eat := ep + (Vector3(rc2.x, ep.y, rc2.z) - ep).normalized() * 0.8
			await _put(Vector3(eat.x, _floor(eat, 0.6, 4.0) + 0.1, eat.z), ep)
			var epr := _prompt()
			var egot := _target_name() == "Exit_" + shop
			if egot:
				_p.do_interact_bot()
			else:
				exit.interact(_p)
			await _wait(1.3)
			var back := Vector2(_p.global_position.x - dp.x, _p.global_position.z - dp.z).length()
			var f2 := _floor(_p.global_position, 1.0, 6.0)
			_say(back < 9.0 and absf(_p.global_position.y - f2) < 1.3 and egot, "%s: exit prompt '%s' -> back outside %.1f m from the door, on the ground (owner ok=%s)" % [shop, epr.left(40), back, str(egot)])
			await _pic("w_%s_outside" % shop)
		else:
			_say(false, "%s: no exit door inside" % shop)
	print("[check] TOASTS stores: ", str(_toasts))
	_toasts.clear()


# ------------------------------------------------------------------------------------ frame rate
static func _perf() -> void:
	await _reset("perf")
	_ui.visible = true
	var places: Array = [
		["ranch yard", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["New Evergreen downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["Old Town plaza", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	for pl: Array in places:
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(3.0)
		var fmin := 1e9
		var fsum := 0.0
		var n := 0
		var draws := 0
		var objs := 0
		var t_proc := 0.0
		var t_phys := 0.0
		var f_last := 0.0
		for turn in 4:
			_p.rotation.y = turn * PI * 0.5
			_p._facing = _p.rotation.y
			_p.set("_yaw", turn * PI * 0.5)
			for k in 5:
				await _wait(0.5)
				var f: float = Performance.get_monitor(Performance.TIME_FPS)
				fmin = minf(fmin, f)
				fsum += f
				n += 1
				f_last = f
				t_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				t_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
				draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				objs = maxi(objs, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
			if turn == 0:
				await _pic("p_%s" % String(pl[0]).replace(" ", "_"))
		_say(fmin >= 40.0, "frame rate at %s: lowest %.0f, average %.0f fps, up to %d draw calls, %d objects" % [pl[0], fmin, fsum / maxf(n, 1), draws, objs])
		# where the time goes, and the same view without the painted camera pass
		var f_off := -1.0
		var cam := _main.get_viewport().get_camera_3d()
		if cam != null:
			for c: Node in cam.get_children():
				if c is PostFX and (c as PostFX).visible:
					(c as PostFX).visible = false
					await _wait(2.6)
					f_off = Performance.get_monitor(Performance.TIME_FPS)
					(c as PostFX).visible = true
		print("[perf] %s: one picture %.1f ms of game code + drawing calls, one physics step %.2f ms x %d a second, %d nodes, %d moving bodies; last view %.0f fps, without the painted pass %.0f fps" % [pl[0], t_proc / maxf(n, 1), t_phys / maxf(n, 1), Engine.physics_ticks_per_second, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), f_last, f_off])


# ------------------------------------------------------------------------------------ deep profile
## `--shot checknp_prof`: where does a frame go? Per place: the split between node work and engine work, a count
## of what the world holds, then every script is switched off for a moment, one after another, to see what it
## costs, and a few drawing features likewise. Env BHR_PROF_PLACES="ranch,downtown,oldtown,castle" picks places
## (default ranch and oldtown). Numbers are averages; small differences are noise.
static func _prof() -> void:
	await _reset("prof")
	_ui.visible = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var probe := PerfProbe.new()
	_main.add_child(probe)
	var root: Node = _main.get_tree().root
	var places: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z)],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y)],
	]
	var only := OS.get_environment("BHR_PROF_PLACES").split(",", false)
	if only.is_empty():
		only = PackedStringArray(["ranch", "oldtown"])
	for pl: Array in places:
		if not only.has(String(pl[0])):
			continue
		var at: Vector2 = pl[1]
		await _put_ground(at.x, at.y)
		await _wait(4.0)
		print("[prof] %s holds %s" % [pl[0], PerfProbe.census(root)])
		probe.reset()
		await _wait(4.0)
		var b := probe.read()
		print("[prof] %s: %.1f fps, %.1f physics ticks per picture (%.0f a second) | per picture: node physics %.1f ms, physics engine %.1f ms, node frame work %.1f ms, drawing %.1f ms (renderer: cpu %.1f, gpu %.1f) | per tick: nodes %.2f ms, engine %.2f ms | %d draw calls, %d objects, %d triangles" % [
			pl[0], b.fps, b.ticks_per_frame, b.ticks_per_s, b.node_phys, b.engine_phys, b.node_proc, b.draw, b.render_cpu, b.render_gpu,
			b.node_phys_tick, b.engine_phys_tick, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
		# every script off for a moment: what does it cost?
		for physics: bool in [true, false]:
			var gr := PerfProbe.groups(root, physics)
			var rows: Array = []
			for key: String in gr:
				var nodes: Array = gr[key]
				probe.reset()
				await _wait(0.5)
				var r0 := probe.read()
				PerfProbe.set_group(nodes, physics, false)
				await _wait(0.1)
				probe.reset()
				await _wait(0.5)
				var r1 := probe.read()
				PerfProbe.set_group(nodes, physics, true)
				var d: float = (float(r0.node_phys_tick) - float(r1.node_phys_tick)) if physics else (float(r0.node_proc) - float(r1.node_proc))
				rows.append([d, key, nodes.size()])
			rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			for i in mini(16, rows.size()):
				print("[prof] %s %s  %6.2f ms per %s  x%-5d %s" % [pl[0], "tick " if physics else "frame", rows[i][0], "tick" if physics else "picture", rows[i][2], rows[i][1]])
		# engine-side and drawing switches
		var tests: Array = ["areas", "bodies", "sun shadow", "small lights", "painted pass", "screen writing", "particles", "labels", "smoothing (MSAA)", "all animation"]
		for t: String in tests:
			probe.reset()
			await _wait(0.6)
			var r0 := probe.read()
			var undo: Array = []
			var stack: Array[Node] = [root]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				for c: Node in n.get_children():
					stack.append(c)
				match t:
					"areas":
						if n is Area3D and (n as Area3D).monitoring:
							(n as Area3D).monitoring = false
							undo.append(func() -> void: (n as Area3D).monitoring = true)
					"bodies":
						if n is RigidBody3D and not (n as RigidBody3D).freeze:
							(n as RigidBody3D).freeze = true
							undo.append(func() -> void: (n as RigidBody3D).freeze = false)
					"sun shadow":
						if n is DirectionalLight3D and (n as Light3D).shadow_enabled:
							(n as Light3D).shadow_enabled = false
							undo.append(func() -> void: (n as Light3D).shadow_enabled = true)
					"small lights":
						if (n is OmniLight3D or n is SpotLight3D) and (n as Light3D).visible:
							(n as Light3D).visible = false
							undo.append(func() -> void: (n as Light3D).visible = true)
					"painted pass":
						if n is PostFX and (n as PostFX).visible:
							(n as PostFX).visible = false
							undo.append(func() -> void: (n as PostFX).visible = true)
					"particles":
						if (n is GPUParticles3D or n is CPUParticles3D) and (n as Node3D).visible:
							(n as Node3D).visible = false
							undo.append(func() -> void: (n as Node3D).visible = true)
					"labels":
						if n is Label3D and (n as Node3D).visible:
							(n as Node3D).visible = false
							undo.append(func() -> void: (n as Node3D).visible = true)
					"all animation":
						if n is AnimationMixer and (n as AnimationMixer).active:
							(n as AnimationMixer).active = false
							undo.append(func() -> void: (n as AnimationMixer).active = true)
			if t == "screen writing":
				_ui.visible = false
				undo.append(func() -> void: _ui.visible = true)
			elif t == "smoothing (MSAA)":
				var vp := _main.get_viewport()
				var was := vp.msaa_3d
				vp.msaa_3d = Viewport.MSAA_DISABLED
				undo.append(func() -> void: vp.msaa_3d = was)
			await _wait(0.2)
			probe.reset()
			await _wait(0.6)
			var r1 := probe.read()
			for u: Callable in undo:
				u.call()
			print("[prof] %s without %-17s (%4d switched): fps %.1f -> %.1f | per picture: drawing %.1f -> %.1f ms, node frame work %.1f -> %.1f ms | per tick: engine %.2f -> %.2f ms, nodes %.2f -> %.2f ms" % [
				pl[0], t, undo.size(), r0.fps, r1.fps, r0.draw, r1.draw, r0.node_proc, r1.node_proc, r0.engine_phys_tick, r1.engine_phys_tick, r0.node_phys_tick, r1.node_phys_tick])
	probe.queue_free()


# ------------------------------------------------------------------------------------ look tour
## Same camera spots every time, day and night, HUD hidden: before/after pictures of the screen look.
## `--shot checknp_look_<tag>`; the env variable BHR_FX="name:param=value,param=value;name2:..." takes one picture
## per named variant at every spot (watercolour shader settings on top of the current graphics preset).
static func _look(mode: String) -> void:
	await _reset("look")
	_ui.visible = false
	Settings.cl_shot = "look"   # no minimap, no task arrow
	var tag := mode.get_slice("look", 1).trim_prefix("_")
	if tag == "":
		tag = "x"
	var variants: Array = []
	for part: String in OS.get_environment("BHR_FX").split(";", false):
		var vname := part.get_slice(":", 0).strip_edges()
		var sets: Dictionary = {}
		for kv: String in part.get_slice(":", 1).split(",", false):
			if kv.contains("="):
				var val := kv.get_slice("=", 1).strip_edges()
				var key := kv.get_slice("=", 0).strip_edges()
				if val.contains("/"):   # a colour: r/g/b
					sets[key] = Vector3(val.get_slice("/", 0).to_float(), val.get_slice("/", 1).to_float(), val.get_slice("/", 2).to_float())
				else:
					sets[key] = val.to_float()
		variants.append([vname, sets])
	if variants.is_empty():
		variants.append(["", {}])
	var spots: Array = [
		["ranch", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z), PI, 13.0],
		["downtown", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z), PI * 0.5, 13.0],
		["oldtown", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z), 0.0, 15.5],
		["castle", Vector2(PoiCastle.KEEP_C.x - 22.0, PoiCastle.KEEP_C.y), -PI * 0.5, 15.5],
		["downtown_night", Vector2(CasinoExt.CENTER.x - 14.0, CasinoExt.CENTER.z), PI * 0.5, 21.5],
		["oldtown_night", Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z), PI * 0.5, 21.5],
		["ranch_night", Vector2(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z), 0.0, 21.5],
	]
	var only := OS.get_environment("BHR_SPOTS").split(",", false)   # e.g. "oldtown,castle"; empty = all
	for sp: Array in spots:
		if not only.is_empty() and not only.has(String(sp[0])):
			continue
		var at: Vector2 = sp[1]
		Game.minutes = float(sp[3]) * 60.0
		await _put_ground(at.x, at.y)
		_p.rotation.y = float(sp[2])
		_p._facing = _p.rotation.y
		_p.set("_yaw", float(sp[2]))
		await _wait(3.0)
		for v: Array in variants:
			var cam := _main.get_viewport().get_camera_3d()
			var fx: PostFX = null
			if cam != null:
				for c: Node in cam.get_children():
					if c is PostFX:
						fx = c as PostFX
			if fx != null:
				fx.apply_preset(Settings.graphics_preset)
				var sets: Dictionary = v[1]
				for k: String in sets:
					fx.set_param(StringName(k), sets[k])
			await _wait(0.3)
			var vn := String(v[0])
			await _pic("lk_%s_%s%s" % [tag, sp[0], ("_" + vn) if vn != "" else ""])
	# the play screen by day with everything on it (is the writing readable over the paper edge?)
	Game.minutes = 13.0 * 60.0
	await _put_ground(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)
	Settings.cl_shot = ""
	_ui.visible = true
	await _wait(2.0)
	await _pic("lk_%s_hud" % tag)
	# the settings page with the look controls
	_ui.open_settings()
	await _wait(0.6)
	await _pic("lk_%s_settings" % tag)
	_say(true, "look tour '%s': %d spots x %d variants" % [tag, spots.size(), variants.size()])


## Stand at a thing and press the real E. Gives back what was on screen before.
static func _open_at(it: Node3D) -> Dictionary:
	var ip := it.global_position
	await _put(Vector3(ip.x, _floor(ip, 0.6, 6.0) + 0.1, ip.z), ip)
	_p._update_interact_target()
	var before := _visible_controls()
	if _p.interact_target == it:
		_p.do_interact_bot()
	else:
		it.call("interact", _p)
	await _wait(1.0)
	return before


static func _click_text(before: Dictionary, prefix: String) -> bool:
	for b: BaseButton in _buttons(_new_controls(before)):
		if _btn_text(b).begins_with(prefix) and not b.disabled:
			await _click(b)
			await _wait(0.5)
			return true
	return false


## The Lucky Reindeer like a player: buy chips, play each kind of machine, cash out, try with no chips.
static func _casino() -> void:
	await _reset("casino")
	var me: String = Net.player_name(Net.my_id())
	var counter := _find("CasinoCounter")
	if counter == null:
		_say(false, "casino: no chips counter found")
		return
	_set_wallet(RICH)
	var before: Dictionary = await _open_at(counter)
	var w0 := Game.wallet
	var c0 := CasinoExt.chips_of(me)
	var ok: bool = await _click_text(before, "Buy 5")
	_say(ok and CasinoExt.chips_of(me) == c0 + 5 and Game.wallet == w0 - 500, "casino counter: 'Buy 5' gives 5 chips for $5 (chips %d -> %d, wallet %+d cents)" % [c0, CasinoExt.chips_of(me), Game.wallet - w0])
	await _key(KEY_ESCAPE)
	await _wait(0.5)
	_say(not _main.get_tree().root.has_node("CasinoPanel") and _ui.open_panel == "", "casino counter: one Esc closes it and does not open the pause menu (panel='%s')" % _ui.open_panel)
	await _reset("casino")
	for nm: String in ["CasinoSlot0", "CasinoWheel"]:
		var it := _find(nm)
		if it == null:
			_say(false, "casino: %s not found" % nm)
			continue
		before = await _open_at(it)
		var spins := 0
		var wins := 0
		var losses := 0
		var low := CasinoExt.chips_of(me)
		var start := low
		for i in 4:
			var c1 := CasinoExt.chips_of(me)
			if c1 <= 0:
				break
			var did: bool = await _click_text(before, "Spin")
			if not did:
				break
			await _wait(4.0)
			var c2 := CasinoExt.chips_of(me)
			if c2 == c1:
				continue
			spins += 1
			if c2 > c1 - 1:
				wins += 1
			else:
				losses += 1
			low = mini(low, c2)
		await _pic("c_" + nm)
		_say(spins > 0 and low >= 0, "casino %s: %d spins that counted, %d won, %d lost, chips %d -> %d (never below zero: lowest %d)" % [nm, spins, wins, losses, start, CasinoExt.chips_of(me), low])
		await _key(KEY_ESCAPE)
		await _wait(0.5)
		_say(not _main.get_tree().root.has_node("CasinoPanel") and _ui.open_panel == "", "casino %s: one Esc closes it (panel='%s')" % [nm, _ui.open_panel])
		await _reset("casino")
	# cash out everything, then try to spin with nothing
	before = await _open_at(counter)
	w0 = Game.wallet
	c0 = CasinoExt.chips_of(me)
	if c0 > 0:
		ok = await _click_text(before, "Cash out")
		_say(ok and CasinoExt.chips_of(me) == 0 and Game.wallet == w0 + c0 * 100, "casino counter: cashing out %d chips pays %d cents (wallet %+d)" % [c0, c0 * 100, Game.wallet - w0])
	else:
		_note("casino: no chips left to cash out (all lost)")
	await _key(KEY_ESCAPE)
	await _wait(0.5)
	await _reset("casino")
	var slot := _find("CasinoSlot0")
	if slot:
		before = await _open_at(slot)
		w0 = Game.wallet
		await _click_text(before, "Spin")
		await _wait(1.5)
		var txt := _all_text(_new_controls(before))
		_say(CasinoExt.chips_of(me) == 0 and Game.wallet == w0 and txt.to_lower().contains("not enough chips"), "casino: spinning with no chips is refused with a message, chips stay 0, wallet untouched")
		await _key(KEY_ESCAPE)
		await _wait(0.5)
	await _reset("casino")


## Snowcap Savings: put $100 in, take $100 out, look at the loan page.
static func _bank() -> void:
	await _reset("bank")
	var teller := _find("SnowcapTeller")
	if teller == null:
		_say(false, "bank: no teller found")
		return
	_set_wallet(RICH)
	var before: Dictionary = await _open_at(teller)
	print("[check] TEXT bank: ", _all_text(_new_controls(before)).replace("\n", " // ").left(900))
	var deltas: Array[int] = []
	for step in 2:
		var hundreds: Array[BaseButton] = []
		for b: BaseButton in _buttons(_new_controls(before)):
			if _btn_text(b) == "$100":
				hundreds.append(b)
		if hundreds.size() < 2:
			break
		# newest first in the list: the last one is the top row of the card (put money in)
		var w1 := Game.wallet
		await _click(hundreds[hundreds.size() - 1] if step == 0 else hundreds[0])
		await _wait(0.7)
		deltas.append(Game.wallet - w1)
	_say(deltas.size() == 2 and deltas[0] == -10000 and deltas[1] == 10000, "bank: put $100 in, then take $100 out (wallet changes %s cents), says %s" % [str(deltas), str(_toasts.slice(maxi(0, _toasts.size() - 2)))])
	var on_loan: bool = await _click_text(before, "Loan")
	await _wait(0.5)
	if on_loan:
		print("[check] TEXT bank loan: ", _all_text(_new_controls(before)).replace("\n", " // ").left(900))
		await _report_panel("b_bank_loan", before, true)
		for word: String in ["Borrow", "Take", "Pay", "Repay"]:
			var w2 := Game.wallet
			var t2 := _toasts.size()
			for b: BaseButton in _buttons(_new_controls(before)):
				if _btn_text(b).begins_with(word) and not b.disabled:
					var bt := _btn_text(b)
					await _click(b)
					await _wait(0.7)
					print("[check] INFO bank loan button '%s': wallet %+d cents, says %s" % [bt, Game.wallet - w2, str(_toasts.slice(t2))])
					break
	await _close("bank", before)
	await _reset("bank")


## Get into the ranch pickup with the real E, hold the gas, steer, brake, get out again with E.
static func _drive_quick() -> void:
	await _reset("drive")
	var v: Node3D = null
	for n: Node in _main.get_tree().get_nodes_in_group("interactable"):
		if String(n.name) == "V100":
			v = n as Node3D
	if v == null:
		_say(false, "drive: the ranch pickup (V100) was not found")
		return
	var side := v.global_position + v.global_transform.basis.x * 2.3
	await _put(Vector3(side.x, _floor(side, 1.2, 6.0) + 0.1, side.z), v.global_position)
	await _wait(0.4)
	_p._update_interact_target()
	var pr := String(v.call("get_prompt", _p))
	if _p.interact_target == v:
		_p.do_interact_bot()
	else:
		_note("drive: the pickup was not the thing in reach from its side (target=%s), using it directly" % str(_p.interact_target))
		v.call("interact", _p)
	await _wait(1.2)
	_say(_p.seat_vehicle == v, "drive: '%s' puts you in the pickup (state=%s)" % [pr, _p.state])
	if _p.seat_vehicle != v:
		return
	var a := v.global_position
	Input.action_press("accelerate")
	await _wait(4.0)
	var b := v.global_position
	var top: float = (v.get("linear_velocity") as Vector3).length() * 3.6
	Input.action_press("steer_left")
	await _wait(1.5)
	Input.action_release("steer_left")
	Input.action_release("accelerate")
	Input.action_press("brake")
	await _wait(2.5)
	Input.action_release("brake")
	await _wait(0.5)
	var c := v.global_position
	_say(a.distance_to(b) > 6.0 and c.y > -1.5, "drive: 4 s of gas moves the pickup %.0f m (about %.0f km/h), steering turns it, it stays on the ground (y=%.1f)" % [a.distance_to(b), top, c.y])
	await _pic("d_pickup")
	await _key(KEY_E)
	await _wait(1.2)
	_say(_p.seat_vehicle == null and _p.state == "walk" and _p.global_position.y > -1.5, "drive: E gets you out again, standing on the ground (state=%s, y=%.1f, %.1f m from the pickup)" % [_p.state, _p.global_position.y, _p.global_position.distance_to(v.global_position)])
	await _reset("drive")


## Snowcap Savings: save $1,000, borrow $250, sleep, and read the next morning's sums.
static func _bank_loan() -> void:
	await _reset("loan")
	var teller := _find("SnowcapTeller")
	if teller == null:
		_say(false, "loan: no teller found")
		return
	_set_wallet(200000)
	var before: Dictionary = await _open_at(teller)
	var big: Array[BaseButton] = []
	for b: BaseButton in _buttons(_new_controls(before)):
		if _btn_text(b) == "$1,000":
			big.append(b)
	if big.is_empty():
		_say(false, "loan: no '$1,000' button on the savings page")
		return
	await _click(big[big.size() - 1])
	await _wait(0.7)
	_say(MoneyExt.savings == 100000 and Game.wallet == 100000, "loan: $1,000 into savings (savings %d, wallet %d cents)" % [MoneyExt.savings, Game.wallet])
	await _click_text(before, "Loan")
	await _wait(0.5)
	var w0 := Game.wallet
	var ok: bool = await _click_text(before, "$250")
	await _wait(0.7)
	_say(ok and Game.wallet == w0 + 25000 and MoneyExt.owed == 27500 and MoneyExt.daily == 5500, "loan: borrowing $250 pays $250 now, owes $275, $55 each morning (wallet %+d, owed %d, each morning %d cents), says %s" % [Game.wallet - w0, MoneyExt.owed, MoneyExt.daily, str(_toasts.slice(maxi(0, _toasts.size() - 1)))])
	var w1 := Game.wallet
	await _click_text(before, "$500")
	await _wait(0.7)
	_say(Game.wallet == w1 and MoneyExt.owed == 27500, "loan: a second loan while one runs is refused (wallet %+d), says %s" % [Game.wallet - w1, str(_toasts.slice(maxi(0, _toasts.size() - 1)))])
	await _pic("b_bank_loan_owed")
	await _close("loan", before)
	await _reset("loan")
	var s0 := MoneyExt.savings
	var o0 := MoneyExt.owed
	w1 = Game.wallet
	await _bed()
	_say(MoneyExt.savings == s0 + 500 and MoneyExt.owed == o0 - 5500, "loan: the next morning pays 0.5 %% interest and takes one payment (savings %+d, owed %+d, wallet %+d cents)" % [MoneyExt.savings - s0, MoneyExt.owed - o0, Game.wallet - w1])
	print("[check] INFO interest on odd balances stays whole cents: $123.45 -> %d, $0.99 -> %d, $1,000,000 -> %d" % [MoneyExt.interest_for(12345), MoneyExt.interest_for(99), MoneyExt.interest_for(100000000)])
