class_name AdminPanel
extends CanvasLayer
## The owner's panel (F10), in the ranch-journal look: cream paper, ink, one gold accent, tabs down the left.
## This node only exists on the admin's PC (AdminExt.build). It does no per-frame work: it reacts to keys and
## buttons only (the one exception: while the clock is paused it holds the clock, once a second).

const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const PAPER2 := Color("#e9dabf")
const GOLD := Color("#d9962b")
const UiKit := preload("res://scripts/ui/ui_kit.gd")   # --- art seat --- sizes with the window
const TABS := ["Money", "Items", "Time", "Players", "Travel", "Cars", "World"]
const HELP := "F10, the ` key or Esc closes.  Works when you HOST the game on this PC (not as a guest in a friend's game)."

var root: Control
var box: PanelContainer
var tab_col: VBoxContainer
var content: VBoxContainer
var scroll: ScrollContainer
var status: Label
var tab := "Money"
var _tab_btns: Dictionary = {}
var _font: Font
var _bold: Font
var _was_captured := false
var _confirm_key := ""
var _confirm_until := 0
var _paused := false
var _pause_min := 0.0
var _pause_t := 0.0
var _search := ""


func _ready() -> void:
	layer = 60
	set_process(false)
	visible = false


func is_open() -> bool:
	return root != null and root.visible


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("admin_panel"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open() and (event.is_action_pressed("pause") or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE)):
		close()
		get_viewport().set_input_as_handled()


## While open, keys that the text boxes did not use go nowhere else (no emotes, no other panels).
func _unhandled_key_input(event: InputEvent) -> void:
	if is_open():
		get_viewport().set_input_as_handled()


func open() -> void:
	if not AdminExt.is_admin():
		print("[admin] key pressed but this PC is not the admin host")
		return
	if root == null:
		_build()
	_layout()
	visible = true
	root.visible = true
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_tab(tab)
	print("[admin] panel opened")


func close() -> void:
	if root == null:
		return
	root.visible = false
	visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("[admin] panel closed")


# ---------------------------------------------------------------- building the panel
func _build() -> void:
	_font = load("res://assets/fonts/nunito/Nunito-Medium-Static.ttf") as Font
	_bold = load("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf") as Font
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var th := Theme.new()
	if _font:
		th.default_font = _font
	th.default_font_size = UiKit.px(17)   # --- art seat --- sized with the window like the kit
	root.theme = th
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.04, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.shadow_color = Color(0.16, 0.09, 0.04, 0.32)
	sb.shadow_size = 12
	box.add_theme_stylebox_override("panel", sb)
	box.clip_contents = true
	root.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var title := _lbl("Ranch Office  -  owner's panel", 26)
	if _bold:
		title.add_theme_font_override("font", _bold)
	v.add_child(title)
	var line := ColorRect.new()
	line.color = GOLD
	line.custom_minimum_size = Vector2(0, 3)
	v.add_child(line)
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	tab_col = VBoxContainer.new()
	tab_col.custom_minimum_size = Vector2(150, 0)
	tab_col.add_theme_constant_override("separation", 6)
	h.add_child(tab_col)
	for t: String in TABS:
		var b := _btn(t, show_tab.bind(t))
		b.custom_minimum_size = Vector2(150, 40)
		b.name = "Tab" + t
		tab_col.add_child(b)
		_tab_btns[t] = b
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	var line2 := ColorRect.new()
	line2.color = Color(INK, 0.35)
	line2.custom_minimum_size = Vector2(0, 2)
	v.add_child(line2)
	status = _lbl("Pick a tab on the left.", 18)
	status.name = "Status"
	if _bold:
		status.add_theme_font_override("font", _bold)
	v.add_child(status)
	v.add_child(_lbl(HELP, 14))


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var w := minf(float(UiKit.px(1120)), vp.x - 60.0)   # --- art seat --- sized with the window like the kit
	var hh := minf(float(UiKit.px(740)), vp.y - 50.0)
	box.position = Vector2((vp.x - w) * 0.5, (vp.y - hh) * 0.5)
	box.size = Vector2(w, hh)
	box.custom_minimum_size = Vector2(w, hh)


func _lbl(t: String, size: int = 17) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", UiKit.px(size))   # --- art seat --- sized with the window
	l.add_theme_color_override("font_color", INK)
	l.clip_text = true   # one line each: a wrapping label in a fresh container can claim a huge height
	return l


func _head(t: String) -> Label:
	var l := _lbl(t, 20)
	if _bold:
		l.add_theme_font_override("font", _bold)
	return l


func _btn(t: String, cb: Callable, gold: bool = false) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(0, UiKit.px(36))   # --- art seat --- sized with the window
	b.add_theme_font_size_override("font_size", UiKit.px(16))
	var base := StyleBoxFlat.new()
	base.bg_color = GOLD if gold else PAPER2
	base.border_color = INK
	base.set_border_width_all(2)
	base.border_width_bottom = 3
	base.set_corner_radius_all(9)
	base.content_margin_left = 12
	base.content_margin_right = 12
	base.content_margin_top = 4
	base.content_margin_bottom = 4
	var hov := base.duplicate() as StyleBoxFlat
	hov.bg_color = GOLD.lightened(0.25) if not gold else GOLD.lightened(0.15)
	var prs := base.duplicate() as StyleBoxFlat
	prs.bg_color = GOLD
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, INK)
	return b


func _row(sep: int = 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	content.add_child(r)
	return r


func _grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	content.add_child(g)
	return g


func _edit(hint: String, w: float = 260.0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(w, 38)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("font_placeholder_color", Color(INK, 0.45))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE.lerp(PAPER, 0.5)
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	e.add_theme_stylebox_override("normal", sb)
	e.add_theme_stylebox_override("focus", sb)
	return e


func _check(t: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = t
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(k, INK)
	c.toggled.connect(cb)
	content.add_child(c)
	return c


func say(t: String) -> void:
	if status:
		status.text = t


## Run one action and show its line at the bottom.
func run(cb: Callable) -> void:
	var t: Variant = cb.call()
	say(String(t) if t is String else "Done.")
	if tab in ["Money", "Time", "Cars"]:
		show_tab.call_deferred(tab)   # not inside the button's own press


## Dangerous buttons ask once: the first press only asks, a second press within 5 s does it.
func ask_then(key: String, question: String, cb: Callable) -> void:
	var now := Time.get_ticks_msec()
	if _confirm_key == key and now < _confirm_until:
		_confirm_key = ""
		run(cb)
	else:
		_confirm_key = key
		_confirm_until = now + 5000
		say(question + "  Press the same button again to confirm.")


# ---------------------------------------------------------------- tabs
func show_tab(t: String) -> void:
	tab = t
	for k: String in _tab_btns:
		var b: Button = _tab_btns[k]
		var sb := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.bg_color = GOLD if k == t else PAPER2
		b.add_theme_stylebox_override("normal", sb)
	if not is_open():
		return
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	match t:
		"Money": _tab_money()
		"Items": _tab_items()
		"Time": _tab_time()
		"Players": _tab_players()
		"Travel": _tab_travel()
		"Cars": _tab_cars()
		"World": _tab_world()


func _tab_money() -> void:
	content.add_child(_head("Ranch money: %s" % Defs.money(Game.wallet)))
	var r := _row()
	for d: int in [100, 1000, 10000, 100000]:
		r.add_child(_btn("+ %s" % Defs.money(d * 100), run.bind(AdminDo.money_add.bind(d * 100))))   # --- art seat --- one gold at most
	var r2 := _row()
	for d: int in [100, 1000, 10000, 100000]:
		r2.add_child(_btn("- %s" % Defs.money(d * 100), run.bind(AdminDo.money_add.bind(-d * 100))))
	content.add_child(_lbl("Set an exact amount (dollars):"))
	var r3 := _row()
	var e := _edit("for example 5000", 220)
	e.name = "MoneyEdit"
	r3.add_child(e)
	r3.add_child(_btn("Set money", func() -> void:
		var s := e.text.strip_edges().replace(",", "").replace("$", "")
		if not s.is_valid_float() or float(s) < 0.0:
			say("Type a number of dollars first.")
			return
		var cents := int(round(float(s) * 100.0))
		ask_then("money_set", "Set ranch money to %s?" % Defs.money(cents), AdminDo.money_set.bind(cents))))


func _tab_items() -> void:
	var r := _row()
	r.add_child(_btn("Give every gun + full ammo", run.bind(AdminDo.give_guns), true))
	r.add_child(_btn("Give every toy gear", run.bind(AdminDo.give_toys), true))
	var e := _edit("Search items (wood, seed, ammo...)", 360)
	e.name = "ItemSearch"
	e.text = _search
	content.add_child(e)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	content.add_child(list)
	var fill := func() -> void:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		var q := _search.to_lower()
		var shown := 0
		for k: String in Defs.ITEMS:
			var nm := String(Defs.ITEMS[k].get("name", k))
			if q != "" and not nm.to_lower().contains(q) and not k.contains(q):
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var l := _lbl("%s   (have %d)" % [nm, int(Game.inventory.get(k, 0))], 16)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.clip_text = true
			row.add_child(l)
			for n: int in [1, 10, 100]:
				row.add_child(_btn("x%d" % n, func() -> void:
					say(AdminDo.give(k, n))
					l.text = "%s   (have %d)" % [nm, int(Game.inventory.get(k, 0))]))
			list.add_child(row)
			shown += 1
		if shown == 0:
			list.add_child(_lbl("Nothing matches."))
	e.text_changed.connect(func(s: String) -> void:
		_search = s
		fill.call())
	fill.call()


func _tab_time() -> void:
	content.add_child(_head("Now: %s%s" % [Game.clock_text(), "   (clock paused)" if _paused else ""]))
	var r := _row()
	for p: Array in [["Morning 7:00", 7.0], ["Noon 12:00", 12.0], ["Evening 18:00", 18.0], ["Night 22:00", 22.0]]:
		r.add_child(_btn(String(p[0]), run.bind(_set_hour.bind(float(p[1])))))
	content.add_child(_lbl("Pick any hour:"))
	var r2 := _row()
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 23.5
	s.step = 0.5
	s.value = snappedf(Game.hour(), 0.5)
	s.custom_minimum_size = Vector2(360, 30)
	var lab := _lbl("%05.1f h" % s.value, 16)
	lab.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(func(x: float) -> void: lab.text = "%02d:%02d" % [int(x), int(fmod(x, 1.0) * 60.0)])
	lab.text = "%02d:%02d" % [int(s.value), int(fmod(s.value, 1.0) * 60.0)]
	r2.add_child(s)
	r2.add_child(lab)
	r2.add_child(_btn("Set this hour", func() -> void: run(_set_hour.bind(s.value)), true))
	var r3 := _row()
	r3.add_child(_btn("Skip to next morning", run.bind(func() -> String:
		var t := AdminDo.next_morning()
		_pause_min = Game.minutes
		return t), true))
	r3.add_child(_btn("Day - 1", run.bind(AdminDo.add_day.bind(-1))))
	r3.add_child(_btn("Day + 1", run.bind(AdminDo.add_day.bind(1))))
	_check("Pause the clock (time stands still for everyone)", _paused, func(on: bool) -> void:
		_paused = on
		_pause_min = Game.minutes
		set_process(on)
		say(AdminDo._say("Clock %s" % ("paused at " + Game.clock_text() if on else "running again"))))


func _set_hour(h: float) -> String:
	var t := AdminDo.set_hour(h)
	_pause_min = Game.minutes
	return t


## Only runs while the clock is paused: hold the time and tell everyone once a second.
func _process(delta: float) -> void:
	if not _paused or not Net.hosting:
		set_process(false)
		return
	Game.minutes = _pause_min
	_pause_t += delta
	if _pause_t >= 1.0:
		_pause_t = 0.0
		AdminDo._send_clock()


func _tab_players() -> void:
	content.add_child(_head("Everyone in the game"))
	var ids := AdminDo.players()
	for id: int in ids:
		var r := _row(6)
		var me := id == Net.my_id()
		var l := _lbl("%s%s" % [Net.player_name(id), "  (you)" if me else ""], 17)
		l.custom_minimum_size = Vector2(170, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		r.add_child(l)
		if not me:
			r.add_child(_btn("Bring to me", run.bind(AdminDo.bring.bind(id))))
			r.add_child(_btn("Go to them", run.bind(AdminDo.go_to.bind(id))))
		r.add_child(_btn("Knock over", run.bind(AdminDo.knock.bind(id))))
		if not me:
			r.add_child(_btn("Kick", func() -> void:
				ask_then("kick%d" % id, "Kick %s from the game?" % Net.player_name(id), AdminDo.kick.bind(id))
				if _confirm_key == "":
					get_tree().create_timer(0.8).timeout.connect(func() -> void:
						if is_open() and tab == "Players":
							show_tab("Players"))))
	if ids.size() <= 1:
		content.add_child(_lbl("Nobody else is here yet."))
	var rb := _btn("Refresh the list", show_tab.bind("Players"))
	rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(rb)
	if CombatExt.ON:
		_check("Friendly knock-overs (R punches a friend over)", CombatExt.pvp, func(on: bool) -> void: say(AdminDo.set_knockovers(on)))


func _tab_travel() -> void:
	content.add_child(_head("Take me to..."))
	var g := _grid(3)
	for p: Array in AdminDo.places():
		var b := _btn(String(p[0]), run.bind(AdminDo.travel.bind(String(p[0]), p[1] as Vector2)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size = Vector2(150, 36)
		g.add_child(b)


func _tab_cars() -> void:
	content.add_child(_head("Spawn a car next to me"))
	var g := _grid(3)
	for k: String in Defs.VEHICLES:
		var b := _btn(String(Defs.VEHICLES[k].get("name", k)), run.bind(AdminDo.spawn_car.bind(k)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size = Vector2(150, 36)
		g.add_child(b)
	content.add_child(_head("Fuel"))
	var r := _row()
	r.add_child(_btn("Refuel the car I'm in / next to", run.bind(AdminDo.refuel_near), true))
	r.add_child(_btn("Refuel every car", run.bind(AdminDo.refuel_all)))
	content.add_child(_lbl("Cars on the map: %d" % Game.vehicles.size(), 15))


func _tab_world() -> void:
	content.add_child(_head("Ranch"))
	var r := _row()
	r.add_child(_btn("Feed and water every animal", run.bind(AdminDo.feed_all), true))
	r.add_child(_btn("Save the game now", run.bind(AdminDo.save_now)))
	# --- story seat --- the story can be walked without the other packages: skip a step, jump to a chapter
	if StoryExt.ON:
		content.add_child(_head("Story"))
		var sl := _lbl("Now: %s" % StoryState.now_text(), 16)
		sl.name = "StoryNow"
		content.add_child(sl)
		var rs := _row()
		var skip := _btn("Skip step", func() -> void:
			say(AdminDo.story_skip())
			sl.text = "Now: %s" % StoryState.now_text(), true)
		skip.name = "StorySkip"
		rs.add_child(skip)
		rs.add_child(_lbl("Go to chapter:", 16))
		for ci in StoryDefs.count() + 1:
			var cb := _btn(str(ci) if ci < StoryDefs.count() else "End", func() -> void:
				say(AdminDo.story_goto(ci))
				sl.text = "Now: %s" % StoryState.now_text())
			cb.name = "StoryGo%d" % ci
			cb.custom_minimum_size = Vector2(40, 36)
			rs.add_child(cb)
	# --- end story seat ---
	content.add_child(_head("Tell everyone"))
	var e := _edit("Type a line for everyone...", 520)
	e.name = "SayEdit"
	content.add_child(e)
	var r2 := _row()
	r2.add_child(_btn("Big banner", func() -> void: run(AdminDo.announce.bind(e.text, true)), true))
	r2.add_child(_btn("Small note", func() -> void: run(AdminDo.announce.bind(e.text, false))))
