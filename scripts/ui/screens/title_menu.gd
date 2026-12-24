extends RefCounted
## The title screen on the UI kit (art seat; docs/full/ART_UI_PLAN.md 5.3 item 4).
## Left: a paper page with the logo and the menu as plain left-aligned words (a gold bar marks the one you
## point at); your name and the Steam line at its foot. Right: the Host or Join card. Behind: the snowy
## diorama without its signpost, its camera moved so the ranchers stand in the free half of the screen.
## Builds the same members game_ui.gd uses (name_edit, status_label, error_label, host_box, join_box,
## new_ranch_check, sandbox_check, lobby_list, code_edit, ip_edit, menu_panel, menu_rows, menu_side), so
## every old function (_menu_show, _host, _join_code, _on_lobbies, show_error ...) works unchanged.

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const ROWS := [["host", "Host a game"], ["join", "Join a friend"], ["creator", "Character"],
	["settings", "Settings"], ["help", "How to play"], ["credits", "Credits"], ["quit", "Quit"]]

static var _rows: Dictionary = {}     # id -> the Button's instance id (no node kept in a static: it leaked at exit)


static func build(ui, root: Control) -> void:
	var menu := Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	ui.menu = menu
	var bg := ColorRect.new()
	bg.color = Color("#2a2420")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	if DisplayServer.get_name() != "headless":
		var d := MenuDiorama.new()
		d.signpost = false
		d.set_anchors_preset(Control.PRESET_FULL_RECT)
		menu.add_child(d)
		ui.diorama = d
	# ---- the page on the left
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", UiKit.panel_box())
	page.anchor_top = 0.0
	page.anchor_bottom = 1.0
	page.offset_left = UiKit.px(48)
	page.offset_top = UiKit.px(40)
	page.offset_bottom = -UiKit.px(40)
	page.offset_right = UiKit.px(48 + 440)
	menu.add_child(page)
	ui.menu_panel = page
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	page.add_child(col)
	ui.menu_rows = col
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(0, UiKit.px(124))
		col.add_child(logo)
	else:
		col.add_child(UiKit.label("Big Head Ranch", 44, UiKit.INK, "head"))
	var tag := UiKit.label("A cozy co-op ranch for up to ten friends", UiKit.T_SMALL, UiKit.INK2)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tag)
	col.add_child(UiKit.gap(18))
	var rule := UiKit.rule()
	col.add_child(rule)
	col.add_child(UiKit.gap(12))
	_rows.clear()
	var first: Button = null
	for r: Array in ROWS:
		var id: String = r[0]
		var b := _row(String(r[1]), id == "quit")
		b.pressed.connect(func() -> void: _pick(ui, id))
		col.add_child(b)
		_rows[id] = b.get_instance_id()
		if first == null:
			first = b
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(fill)
	col.add_child(_ranch_card())
	col.add_child(UiKit.gap(14))
	col.add_child(UiKit.rule())
	col.add_child(UiKit.gap(12))
	col.add_child(UiKit.label("Your name", UiKit.T_SMALL, UiKit.INK2))
	col.add_child(UiKit.gap(4))
	var ne := _field("type a name", 20)
	ne.text = Settings.player_name
	ne.text_changed.connect(func(t: String) -> void: Settings.player_name = t.strip_edges().substr(0, 20); Settings.save_settings())
	ne.text_submitted.connect(func(_t: String) -> void: ne.release_focus())
	col.add_child(ne)
	ui.name_edit = ne
	col.add_child(UiKit.gap(8))
	var st := UiKit.label(ui._plain_status(Steamworks.init_message), UiKit.T_TINY, UiKit.INK2)
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(st)
	ui.status_label = st
	var er := UiKit.label("", UiKit.T_SMALL, UiKit.WARN, "bold")
	er.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	er.visible = false
	col.add_child(er)
	ui.error_label = er
	# ---- the cards on the right
	var side := VBoxContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.offset_right = -UiKit.px(48)
	side.offset_left = -UiKit.px(48 + 540)
	side.offset_top = UiKit.px(40)
	menu.add_child(side)
	ui.menu_side = side
	ui.host_box = _host_card(ui)
	side.add_child(ui.host_box)
	ui.join_box = _join_card(ui)
	side.add_child(ui.join_box)
	ui.host_box.visible = false
	ui.join_box.visible = false
	if first:
		first.call_deferred("grab_focus")


## "Your ranch": what the saved ranch on this PC holds (read once, quietly), so a player knows what Host loads.
static func _ranch_card() -> PanelContainer:
	var c := UiKit.card(14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(2))
	c.add_child(v)
	v.add_child(UiKit.label("YOUR RANCH", UiKit.T_TINY, UiKit.GOLD_DARK, "bold"))
	var path := "%s/ranch.json" % Game.save_dir
	var d: Variant = null
	if FileAccess.file_exists(path):
		d = Game._read_save_quiet(path)
	if typeof(d) == TYPE_DICTIONARY and Game.save_version_of(d) >= Game.SAVE_VERSION:
		var dd: Dictionary = d
		var day := int(dd.get("day", 1))
		var m := int(float(dd.get("minutes", 480.0)))
		v.add_child(UiKit.label("Winter %d  -  %d:%02d" % [day, m / 60, m % 60], UiKit.T_BODY, UiKit.INK, "bold"))
		v.add_child(UiKit.pair("Ranch wallet", Defs.money(int(dd.get("wallet", 0)))))
		var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var when := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path) + bias, true)
		var today := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + bias, true)
		var said := ("today at " + when.substr(11, 5)) if when.substr(0, 10) == today.substr(0, 10) else when.substr(0, 16)
		v.add_child(UiKit.label("Saved %s. Host a game to carry on." % said, UiKit.T_TINY, UiKit.INK2))
	else:
		v.add_child(UiKit.label("No ranch saved on this PC yet.", UiKit.T_BODY, UiKit.INK, "bold"))
		v.add_child(UiKit.label("Host a game to start one, or join a friend.", UiKit.T_TINY, UiKit.INK2))
	return c


## A menu word: Patrick Hand, left-aligned, no box; pointing at it (mouse or keys) lays a paper band
## under it with a gold bar on its left.
static func _row(text: String, quiet: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, UiKit.px(50))
	var f := UiKit.font("head")
	if f:
		b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", UiKit.px(30))
	var pad := UiKit.px(18)
	var normal := UiKit.box(Color(UiKit.PAPER2, 0.0), Color(0, 0, 0, 0), 0, UiKit.px(8), pad)
	var lit := _lit()
	var press := lit.duplicate() as StyleBoxFlat
	press.bg_color = UiKit.PAPER3
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("focus", lit)
	var col := UiKit.INK2 if quiet else UiKit.INK
	for c in ["font_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, col)
	b.add_theme_color_override("font_hover_color", UiKit.INK)
	b.mouse_entered.connect(func() -> void:
		if UIJuice.inst:
			UIJuice.inst.play(UIJuice.HOVER, -22.0, randf_range(0.95, 1.05)))
	return b


static func _lit() -> StyleBoxFlat:
	var sb := UiKit.box(UiKit.PAPER2, UiKit.GOLD, 0, UiKit.px(8), UiKit.px(18))
	sb.border_width_left = UiKit.px(5)
	sb.content_margin_left = UiKit.px(22)
	return sb


static func _pick(ui, id: String) -> void:
	if UIJuice.inst:
		UIJuice.inst.play_click()
	if id == "credits":
		ui._menu_show("")
		ui.open_credits()
		return
	ui._on_plank(id)


## The row of the open card keeps its band (called from game_ui._menu_show).
static func mark(which: String) -> void:
	for id: String in _rows:
		var b := instance_from_id(int(_rows[id])) as Button
		if b == null:
			continue
		if id == which:
			b.add_theme_stylebox_override("normal", _lit())
		else:
			b.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.PAPER2, 0.0), Color(0, 0, 0, 0), 0, UiKit.px(8), UiKit.px(18)))


static func focus_row(id: String) -> void:
	if not _rows.has(id):
		return
	var b := instance_from_id(int(_rows[id])) as Button
	if b != null:
		b.grab_focus()


static func _field(placeholder: String, max_len: int, big: bool = false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.max_length = max_len
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.custom_minimum_size = Vector2(0, UiKit.px(52 if big else 42))
	var f := UiKit.font("bold" if big else "body")
	if f:
		e.add_theme_font_override("font", f)
	e.add_theme_font_size_override("font_size", UiKit.px(26 if big else UiKit.T_BODY))
	var n := UiKit.box(UiKit.CREAM, UiKit.LINE, 2, UiKit.px(8), UiKit.px(12), UiKit.px(4))
	var fo := UiKit.box(UiKit.CREAM, UiKit.INK, 2, UiKit.px(8), UiKit.px(12), UiKit.px(4))
	e.add_theme_stylebox_override("normal", n)
	e.add_theme_stylebox_override("focus", fo)
	e.add_theme_stylebox_override("read_only", n)
	e.add_theme_color_override("font_color", UiKit.INK)
	e.add_theme_color_override("font_placeholder_color", Color(UiKit.INK2, 0.7))
	e.add_theme_color_override("caret_color", UiKit.INK)
	e.add_theme_color_override("selection_color", Color(UiKit.GOLD, 0.35))
	return e


static func _check(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_ALL
	var f := UiKit.font("body")
	if f:
		c.add_theme_font_override("font", f)
	c.add_theme_font_size_override("font_size", UiKit.px(UiKit.T_SMALL))
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		c.add_theme_color_override(s, UiKit.INK)
	var foc := UiKit.box(Color(0, 0, 0, 0), UiKit.GOLD, 3, UiKit.px(8))
	foc.draw_center = false
	c.add_theme_stylebox_override("focus", foc)
	return c


static func _head(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var t := UiKit.title(text)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var esc := HBoxContainer.new()
	esc.add_theme_constant_override("separation", UiKit.px(8))
	esc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	esc.add_child(UiKit.key("Esc"))
	esc.add_child(UiKit.label("close", UiKit.T_SMALL, UiKit.INK2))
	h.add_child(esc)
	return h


static func _card() -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.panel_box())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(10))
	p.add_child(v)
	return [p, v]


static func _host_card(ui) -> PanelContainer:
	var pv := _card()
	var v: VBoxContainer = pv[1]
	v.add_child(_head("Host a game"))
	var l := UiKit.label("Your friends join your ranch. It is saved on this PC.", UiKit.T_SMALL, UiKit.INK2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(UiKit.gap(4))
	var hb := UiKit.button("Host with Steam friends", func() -> void: ui._host(true), "primary")
	hb.custom_minimum_size.y = UiKit.px(52)
	v.add_child(hb)
	v.add_child(UiKit.button("Host without Steam  (same Wi-Fi or IP address)", func() -> void: ui._host(false)))
	v.add_child(UiKit.gap(2))
	v.add_child(UiKit.rule())
	var nr := _check("Start a brand-new ranch (replaces your saved one)")
	v.add_child(nr)
	ui.new_ranch_check = nr
	var old_note: String = Game.old_save_text(false)
	if old_note != "":
		nr.text = "Start a brand-new ranch"
		nr.button_pressed = true
		var ol := UiKit.label(old_note, UiKit.T_TINY, UiKit.INK2)
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(ol)
	var sb := _check("Sandbox: lots of money, no loan")
	v.add_child(sb)
	ui.sandbox_check = sb
	return pv[0]


static func _join_card(ui) -> PanelContainer:
	var pv := _card()
	var v: VBoxContainer = pv[1]
	v.add_child(_head("Join a friend"))
	# friends' games (Steam)
	var fh := HBoxContainer.new()
	var fl := UiKit.section("Friends' games")
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.add_child(fl)
	fh.add_child(UiKit.button("Find games", func() -> void:
		ui.status_label.text = "Looking for games..."
		Steamworks.request_lobby_list()))
	v.add_child(fh)
	var ll := VBoxContainer.new()
	ll.add_theme_constant_override("separation", UiKit.px(6))
	v.add_child(ll)
	ui.lobby_list = ll
	v.add_child(UiKit.rule())
	# a code
	v.add_child(UiKit.section("Join with a code"))
	var ch := UiKit.label("Your friend sees the code in their pause menu (Esc).", UiKit.T_SMALL, UiKit.INK2)
	ch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(ch)
	var jh := HBoxContainer.new()
	jh.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(jh)
	var ce := _field("ABC123", 12, true)
	ce.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ce.text_changed.connect(func(t: String) -> void:
		var up := t.to_upper()
		if up != t:
			var c := ce.caret_column
			ce.text = up
			ce.caret_column = c)
	ce.text_submitted.connect(func(_t: String) -> void: ui._join_code())
	jh.add_child(ce)
	ui.code_edit = ce
	var jb := UiKit.button("Join", func() -> void: ui._join_code(), "primary")
	jb.custom_minimum_size = Vector2(UiKit.px(130), UiKit.px(52))
	jh.add_child(jb)
	v.add_child(UiKit.rule())
	# an IP address
	v.add_child(UiKit.section("No Steam? Join by IP address"))
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(ih)
	var ie := _field("e.g. 192.168.1.20", 64)
	ie.text_submitted.connect(func(_t: String) -> void: ui._join_ip())
	ih.add_child(ie)
	ui.ip_edit = ie
	var ib := UiKit.button("Join by IP", func() -> void: ui._join_ip())
	ib.custom_minimum_size.x = UiKit.px(130)
	ih.add_child(ib)
	return pv[0]
