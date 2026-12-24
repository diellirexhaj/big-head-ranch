class_name CombatPanel
extends CanvasLayer
## The Bonk & Bramble Outfitters panel: its own look (a wooden rack board with kraft-paper hang tags and
## stamped prices, every tool drawn in code), not the standard cream box. Calm colours, ONE muted brass
## accent, Esc closes, gamepad / keyboard focus moves between the tags.

const WOOD := Color("#6b4a2f")
const WOOD_DARK := Color("#3f2a1a")
const WOOD_LINE := Color("#5a3d26")
const KRAFT := Color("#cfae7f")
const KRAFT_DARK := Color("#b8956a")
const INK := Color("#2e2118")
const BRASS := Color("#c9a24a")     # the one accent
const STAMP := Color("#8c3b2a")
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"

var _grid: GridContainer
var _wallet: Label
var _tags: Array[Button] = []
var _font: Font
var _was_captured := false
var _focus_id := ""
var _tab := "gear"            # gear (toy gear) / guns (the gun rack) / ammo
var _tabs: Dictionary = {}
var _foot_hint: Label


## tab: "gear", "guns" or "ammo" ("" = the tab of focus_id).
static func open(tree: SceneTree, focus_id: String = "", tab: String = "") -> CombatPanel:
	if tree.root.has_node("CombatPanel"):
		var cur := tree.root.get_node("CombatPanel") as CombatPanel
		if tab != "":
			cur._show_tab(tab)
		return cur
	var o := CombatPanel.new()
	o.name = "CombatPanel"
	o._focus_id = focus_id
	o._tab = tab if tab != "" else ("guns" if GunDefs.is_gun(focus_id) else "gear")
	if not CombatExt.GUNS:
		o._tab = "gear"
	tree.root.add_child(o)
	return o


func _ready() -> void:
	layer = 80
	_font = load(FONT)
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var board := _Board.new()
	board.custom_minimum_size = Vector2(940, 600)
	center.add_child(board)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 34)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 16)
	board.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	# header plank: emblem + name in tall stencil-like lettering + the bear job button
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var em := _Emblem.new()
	em.custom_minimum_size = Vector2(58, 58)
	head.add_child(em)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tv)
	tv.add_child(_lbl("BONK & BRAMBLE", 34, Color("#f3e3bf")))
	tv.add_child(_lbl("OUTFITTERS  ·  toy gear, the gun rack and ammo for bear woods and friendly bops", 15, Color("#e2cfa6")))
	var job := _btn("Bear job: chase the bear out", func() -> void:
		CombatExt.start_bear_job()
		close())
	head.add_child(job)
	# tabs: toy gear / the gun rack / ammo (calm wooden buttons, the open one with the brass edge)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	for t2: Array in [["gear", "Toy gear"], ["guns", "Gun rack"], ["ammo", "Ammo"]]:
		if not CombatExt.GUNS and String(t2[0]) != "gear":
			continue
		var tb := _btn(String(t2[1]), _show_tab.bind(String(t2[0])))
		tb.custom_minimum_size.x = 130
		tabs.add_child(tb)
		_tabs[String(t2[0])] = tb
	# the rack: kraft tags on a grid
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_grid)
	# footer
	var foot := HBoxContainer.new()
	v.add_child(foot)
	_wallet = _lbl("", 18, Color("#f3e3bf"))
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_wallet)
	_foot_hint = _lbl("", 15, Color("#e2cfa6"))
	foot.add_child(_foot_hint)
	foot.add_child(_btn("Close (Esc)", close))
	_fill()
	Game.ext_changed.connect(_on_ext)
	Events.inventory_changed.connect(_refresh)
	Events.wallet_changed.connect(_on_wallet)
	_refresh()


## Show one tab: toy gear (4 x 2), the gun rack (5 x 2) or the ammo shelf (3 x 2).
func _show_tab(tab: String) -> void:
	if tab == _tab and not _tags.is_empty():
		return
	_tab = tab
	_fill()
	_refresh()


func _fill() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_tags.clear()
	var ids: Array = CombatGear.LIST
	var kind := "gear"
	var sz := Vector2(206, 222)
	_grid.columns = 4
	if _tab == "guns":
		ids = GunDefs.LIST
		kind = "gun"
		sz = Vector2(164, 214)
		_grid.columns = 5
	elif _tab == "ammo":
		ids = GunDefs.AMMO_LIST
		kind = "ammo"
		sz = Vector2(206, 214)
		_grid.columns = 3
	for id: String in ids:
		var t := _Tag.new()
		t.gear = id
		t.kind = kind
		t.font = _font
		t.custom_minimum_size = sz
		t.focus_mode = Control.FOCUS_ALL
		t.pressed.connect(_pick.bind(id))
		_grid.add_child(t)
		_tags.append(t)
	for k: String in _tabs:
		var b: Button = _tabs[k]
		var sb := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		sb.border_color = BRASS if k == _tab else Color("#8a6a3a")
		sb.bg_color = Color("#2c1d12") if k == _tab else WOOD_DARK
		b.add_theme_stylebox_override("normal", sb)
	var at_range := _at_range()
	match _tab:
		"guns":
			_foot_hint.text = ("Click: borrow it to try (free range rounds)   " if at_range else "Click: buy, take or put back  ·  try any gun free at Bramble's Range, just south   ")
		"ammo":
			_foot_hint.text = "Click: buy a box for the ranch storage  ·  R reloads   "
		_:
			_foot_hint.text = "Enter / click: buy, take or put back   ·   Y in the field: switch gear   "
	if _tags.is_empty():
		return
	var first: Button = _tags[0]
	for t in _tags:
		if (t as _Tag).gear == _focus_id:
			first = t
	first.grab_focus.call_deferred()


func _at_range() -> bool:
	var p := get_tree().get_first_node_in_group("local_player") as Node3D if is_inside_tree() else null
	return p != null and CombatExt.GUNS and GunRange.near_counter(p.global_position)


func _lbl(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 16)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = WOOD_DARK if st == "normal" else Color("#2c1d12")
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(2)
		sb.border_color = BRASS if st != "normal" else Color("#8a6a3a")
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color("#f3e3bf"))
	b.add_theme_color_override("font_hover_color", Color("#fff6d6"))
	b.add_theme_color_override("font_focus_color", Color("#fff6d6"))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _on_ext(seat: String) -> void:
	if seat == "combat":
		_refresh()


func _on_wallet(_w: int) -> void:
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_wallet):
		return
	_wallet.text = "Ranch wallet  %s" % CombatGear.money(Game.wallet)
	for t in _tags:
		t.queue_redraw()


func _pick(id: String) -> void:
	if GunDefs.AMMO.has(id):
		Game.request("combat_ammo", [GunDefs.ammo_index(id)])
		return
	if GunDefs.is_gun(id) and _at_range() and not CombatGear.owned(id):
		Game.request("combat_try", [GunDefs.index_of(id)])
		return
	if not CombatGear.owned(id):
		Game.request("combat_buy", [CombatGear.index_of(id)])
	elif CombatExt.held_by(Net.my_id()) == id:
		Game.request("combat_hold", [0])
	else:
		Game.request("combat_hold", [CombatGear.index_of(id)])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if _was_captured and not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


## The board: dark frame, planks with grain lines, a brass rail with pegs under the header.
class _Board extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, WOOD_DARK)
		var inner := r.grow(-10)
		draw_rect(inner, WOOD)
		var plank_h := 46.0
		var y := inner.position.y
		var i := 0
		while y < inner.end.y:
			draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), WOOD_LINE, 2.0)
			# a few soft grain strokes per plank (fixed pattern, no randomness)
			for k in 3:
				var gx := inner.position.x + fmod(97.0 * float(i * 3 + k) + 41.0, inner.size.x - 120.0)
				draw_line(Vector2(gx, y + 14 + k * 9), Vector2(gx + 90 + k * 20, y + 15 + k * 9), Color(WOOD_LINE, 0.55), 1.0)
			y += plank_h
			i += 1
		# brass rail with pegs under the header
		draw_rect(Rect2(inner.position.x + 14, 92, inner.size.x - 28, 6), Color(BRASS, 0.85))
		for k in 4:
			var px := inner.position.x + 34 + (inner.size.x - 68) * (float(k) + 0.5) / 4.0
			draw_circle(Vector2(px, 95), 6.0, BRASS)
			draw_circle(Vector2(px, 95), 2.5, WOOD_DARK)
		# corner nails
		for c: Vector2 in [inner.position + Vector2(10, 10), Vector2(inner.end.x - 10, inner.position.y + 10),
				Vector2(inner.position.x + 10, inner.end.y - 10), inner.end - Vector2(10, 10)]:
			draw_circle(c, 4.0, Color("#2a1c12"))


## Emblem: a round brass badge with a crossed bat and frying pan.
class _Emblem extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 28.0, BRASS)
		draw_circle(c, 24.0, WOOD_DARK)
		draw_line(c + Vector2(-15, 15), c + Vector2(13, -13), Color("#d8b07a"), 6.0)
		draw_circle(c + Vector2(14, -14), 4.5, Color("#d8b07a"))
		draw_line(c + Vector2(15, 15), c + Vector2(2, 2), Color("#cfc6b8"), 4.0)
		draw_circle(c + Vector2(-6, -6), 10.0, Color("#cfc6b8"))
		draw_circle(c + Vector2(-6, -6), 7.0, Color("#3a3330"))


## One kraft-paper hang tag (a focusable button): string + punched hole, the tool drawn in ink and
## colour, name, three small stat rows, and a stamped price (or OWNED / IN HAND).
class _Tag extends Button:
	var gear := ""
	var kind := "gear"     # gear / gun / ammo
	var font: Font

	func _ready() -> void:
		flat = true
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		if kind != "gear":
			_draw_gun_or_ammo()
			return
		var s := CombatGear.stats(gear)
		var hot := has_focus() or is_hovered()
		var tag := Rect2(Vector2(8, 22), size - Vector2(16, 26))
		# string up to the peg rail
		draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, tag.position.y + 12), Color("#e8dcc4"), 2.0)
		# tag body with clipped top corners
		var p := PackedVector2Array([tag.position + Vector2(22, 0), Vector2(tag.end.x - 22, tag.position.y),
			Vector2(tag.end.x, tag.position.y + 22), tag.end, Vector2(tag.position.x, tag.end.y), tag.position + Vector2(0, 22)])
		draw_colored_polygon(p, KRAFT if not hot else Color("#dcbd8e"))
		var outline := p.duplicate()
		outline.append(p[0])
		draw_polyline(outline, BRASS if hot else KRAFT_DARK, 3.0 if hot else 2.0)
		draw_circle(Vector2(size.x * 0.5, tag.position.y + 12), 6.0, WOOD)
		draw_arc(Vector2(size.x * 0.5, tag.position.y + 12), 7.0, 0, TAU, 16, KRAFT_DARK, 1.5)
		# the tool: its own picture when it has one (art seat icons), else drawn
		if not _pic(Vector2(size.x * 0.5, tag.position.y + 54), 70.0):
			_icon(Vector2(size.x * 0.5, tag.position.y + 62))
		# name and stats
		var f := font
		var nm := String(s.name)
		var y := tag.position.y + 104
		draw_string(f, Vector2(tag.position.x, y), nm, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 19, INK)
		var rows := [["Reach", clampf(float(s.reach) / 14.0, 0.12, 1.0)], ["Knock", clampf(float(s.push) / 4.4, 0.1, 1.0)],
			["Speed", clampf(0.3 / float(s.cd), 0.1, 1.0)]]
		for i in rows.size():
			var ry := y + 10 + i * 15
			draw_string(f, Vector2(tag.position.x + 14, ry + 9), String(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 60, 13, Color(INK, 0.8))
			var bx := tag.position.x + 70
			var bw := tag.size.x - 88
			draw_rect(Rect2(bx, ry, bw, 7), Color(INK, 0.15))
			draw_rect(Rect2(bx, ry, bw * float(rows[i][1]), 7), Color(INK, 0.7))
		# stamp
		var owned := CombatGear.owned(gear)
		var held := CombatExt.held_by(Net.my_id()) == gear
		var word := "IN HAND" if held else ("OWNED" if owned else CombatGear.money(int(s.price)))
		var col := BRASS.darkened(0.25) if owned else STAMP
		var sc := Vector2(size.x * 0.5, tag.end.y - 20)
		draw_set_transform(sc, -0.08, Vector2.ONE)
		draw_rect(Rect2(-56, -15, 112, 28), col, false, 2.5)
		draw_string(f, Vector2(-56, 7), word, HORIZONTAL_ALIGNMENT_CENTER, 112, 19, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# --- art seat --- the item's own picture icon (assets/ui/icons/items/<id>.png), centred on c
	func _pic(c: Vector2, px: float) -> bool:
		var t := ItemIcon.picture(gear, px)
		if t == null:
			return false
		draw_texture_rect(t, Rect2(c - Vector2(px, px) * 0.5, Vector2(px, px)), false)
		return true

	func _icon(c: Vector2) -> void:
		var wood := Color("#b07a45")
		var dark := Color("#3b3330")
		var steel := Color("#9aa3a8")
		match gear:
			"w_bat":
				draw_line(c + Vector2(-48, 22), c + Vector2(40, -18), wood, 11.0)
				draw_line(c + Vector2(-58, 27), c + Vector2(-40, 18), Color("#6e4a2b"), 7.0)
				draw_circle(c + Vector2(42, -19), 7.0, wood)
			"w_pan":
				draw_line(c + Vector2(-56, 14), c + Vector2(-14, 2), dark, 7.0)
				draw_circle(c + Vector2(14, -6), 26.0, Color("#2f2b2a"))
				draw_circle(c + Vector2(14, -6), 20.0, steel)
			"w_noodle":
				draw_line(c + Vector2(-64, 16), c + Vector2(64, -16), Color("#e2b33c"), 14.0)
				draw_circle(c + Vector2(64, -16), 7.0, Color("#f4e6c4"))
			"w_gloves":
				for k: float in [-1.0, 1.0]:
					draw_circle(c + Vector2(k * 24, -6), 20.0, Color("#b03a2e"))
					draw_rect(Rect2(c + Vector2(k * 24 - 13, 10), Vector2(26, 14)), Color("#f2ead8"))
			"w_lid":
				draw_circle(c, 30.0, steel)
				draw_arc(c, 24.0, 0, TAU, 32, Color("#7d878c"), 2.0)
				draw_circle(c, 6.0, dark)
			"w_sling":
				draw_line(c + Vector2(0, 30), c + Vector2(0, 2), wood, 7.0)
				draw_line(c + Vector2(0, 4), c + Vector2(-18, -24), wood, 6.0)
				draw_line(c + Vector2(0, 4), c + Vector2(18, -24), wood, 6.0)
				draw_line(c + Vector2(-18, -22), c + Vector2(18, -22), Color("#c0392b"), 3.0)
			"w_blaster":
				draw_rect(Rect2(c + Vector2(-40, -14), Vector2(64, 22)), Color("#e8dcc4"))
				draw_rect(Rect2(c + Vector2(24, -9), Vector2(30, 12)), Color("#5b7d91"))
				draw_rect(Rect2(c + Vector2(-34, 8), Vector2(14, 24)), Color("#5b7d91"))
				draw_circle(c + Vector2(-10, -22), 11.0, Color("#f7f7f7"))
			"w_horn":
				draw_rect(Rect2(c + Vector2(-40, -10), Vector2(30, 24)), Color("#c0392b"))
				draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -4), c + Vector2(40, -26), c + Vector2(40, 30), c + Vector2(-12, 8)]), Color("#e8dcc4"))

	## The gun rack and ammo tags: the same kraft tag, the gun drawn side-on, maker, four short bars
	## (power, range, rate, magazine) and the stamp; an ammo tag shows the box and what is in storage.
	func _draw_gun_or_ammo() -> void:
		var hot := has_focus() or is_hovered()
		var tag := Rect2(Vector2(6, 22), size - Vector2(12, 26))
		draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, tag.position.y + 12), Color("#e8dcc4"), 2.0)
		var p := PackedVector2Array([tag.position + Vector2(18, 0), Vector2(tag.end.x - 18, tag.position.y),
			Vector2(tag.end.x, tag.position.y + 18), tag.end, Vector2(tag.position.x, tag.end.y), tag.position + Vector2(0, 18)])
		draw_colored_polygon(p, KRAFT if not hot else Color("#dcbd8e"))
		var outline := p.duplicate()
		outline.append(p[0])
		draw_polyline(outline, BRASS if hot else KRAFT_DARK, 3.0 if hot else 2.0)
		draw_circle(Vector2(size.x * 0.5, tag.position.y + 11), 5.0, WOOD)
		var f := font
		var cx := size.x * 0.5
		if kind == "ammo":
			var a: Dictionary = GunDefs.AMMO[gear]
			if not _pic(Vector2(cx, tag.position.y + 49), 62.0):
				_box_icon(Vector2(cx, tag.position.y + 54))
			draw_string(f, Vector2(tag.position.x, tag.position.y + 98), String(a.name), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 18, INK)
			draw_string(f, Vector2(tag.position.x, tag.position.y + 116), "box of %d" % int(a.box), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 14, Color(INK, 0.8))
			draw_string(f, Vector2(tag.position.x + 6, tag.position.y + 132), String(a.desc), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x - 12, 11, Color(INK, 0.7))
			draw_string(f, Vector2(tag.position.x, tag.position.y + 150), "in storage: %d" % GunDefs.stock(gear), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 13, Color(INK, 0.85))
			_stamp(CombatGear.money(int(a.price)), STAMP, tag)
			return
		var s := GunDefs.stats(gear)
		if not _pic(Vector2(cx, tag.position.y + 47), 62.0):
			_gun_icon(Vector2(cx, tag.position.y + 52), tag.size.x - 20.0)
		var nm := String(s.name)
		draw_string(f, Vector2(tag.position.x, tag.position.y + 92), nm, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 15 if nm.length() <= 20 else 13, INK)
		draw_string(f, Vector2(tag.position.x, tag.position.y + 107), String(s.maker), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 11, Color(INK, 0.65))
		var rows := [["Power", clampf(float(s.bear) / 14.0, 0.1, 1.0)], ["Range", clampf(float(s.range) / 170.0, 0.08, 1.0)],
			["Rate", clampf(0.2 / float(s.cd), 0.08, 1.0)], ["Rounds", clampf(float(s.mag) / 10.0, 0.08, 1.0)]]
		for i in rows.size():
			var ry := tag.position.y + 113 + i * 12
			draw_string(f, Vector2(tag.position.x + 8, ry + 8), String(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 50, 11, Color(INK, 0.8))
			var bx := tag.position.x + 54
			var bw := tag.size.x - 64
			draw_rect(Rect2(bx, ry + 1, bw, 6), Color(INK, 0.15))
			draw_rect(Rect2(bx, ry + 1, bw * float(rows[i][1]), 6), Color(INK, 0.7))
		var owned := CombatGear.owned(gear)
		var held := CombatExt.held_by(Net.my_id()) == gear
		var at_range := false
		var me := get_tree().get_first_node_in_group("local_player") as Node3D if is_inside_tree() else null
		if me and GunRange.near_counter(me.global_position):
			at_range = true
		var word := "IN HAND" if held else ("OWNED" if owned else ("TRY FREE" if at_range else CombatGear.money(int(s.price))))
		_stamp(word, BRASS.darkened(0.25) if (owned or held or at_range) else STAMP, tag)

	func _stamp(word: String, col: Color, tag: Rect2) -> void:
		var sc := Vector2(size.x * 0.5, tag.end.y - 17)
		draw_set_transform(sc, -0.08, Vector2.ONE)
		draw_rect(Rect2(-52, -13, 104, 25), col, false, 2.5)
		draw_string(font, Vector2(-52, 6), word, HORIZONTAL_ALIGNMENT_CENTER, 104, 17, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _box_icon(c: Vector2) -> void:
		var r := Rect2(c + Vector2(-34, -20), Vector2(68, 40))
		draw_rect(r, Color("#b8322a") if gear in ["am_shell", "am_rocket"] else Color("#5b7d91"))
		draw_rect(Rect2(r.position + Vector2(0, 12), Vector2(68, 14)), Color("#f3e3bf"))
		draw_rect(r, INK, false, 2.0)
		for k in 4:
			draw_rect(Rect2(c + Vector2(-26 + k * 15, -32), Vector2(8, 13)), Color("#d4a94a"))
			draw_circle(c + Vector2(-22 + k * 15, -32), 4.0, Color("#d4a94a"))

	## A side-on silhouette of the gun, scaled to the tag (muzzle to the right).
	func _gun_icon(c: Vector2, w: float) -> void:
		var wood := Color("#9b6a43")
		var steel := Color("#3b4148")
		var s := w / 150.0
		match gear:
			"g_pistol", "g_revolver", "g_flare":
				var body := Color("#e2702c") if gear == "g_flare" else steel
				var bl := 44.0 if gear == "g_revolver" else 34.0
				draw_rect(Rect2(c + Vector2(-26, -14) * s, Vector2(bl + 26, 12) * s), body)
				var grip := PackedVector2Array([c + Vector2(-26, -2) * s, c + Vector2(-12, -2) * s, c + Vector2(-8, 22) * s, c + Vector2(-24, 22) * s])
				var gcol := Color("#efe6d2") if gear == "g_pistol" else (Color("#e2702c") if gear == "g_flare" else wood)
				draw_colored_polygon(grip, gcol)
				if gear == "g_revolver":
					draw_circle(c + Vector2(-6, -8) * s, 9.0 * s, Color("#8f989e"))
				if gear == "g_flare":
					draw_circle(c + Vector2(bl - 2, -8) * s, 7.0 * s, Color("#24221f"))
				draw_arc(c + Vector2(-6, 2) * s, 6.0 * s, 0.0, PI, 8, steel, 2.0)
			_:
				var tube := steel
				if gear == "g_spud":
					tube = Color("#efe6d2")
				elif gear == "g_rocket":
					tube = Color("#b8322a")
				var thick := 14.0 if gear in ["g_spud", "g_rocket"] else 6.0
				draw_line(c + Vector2(-20, -6) * s, c + Vector2(66, -6) * s, tube, thick * s)
				if gear == "g_double":
					draw_line(c + Vector2(-10, -1) * s, c + Vector2(60, -1) * s, steel, 5.0 * s)
				if gear in ["g_lever", "g_pump", "g_scoped", "g_double"]:
					var sc := Color("#c79a66") if gear == "g_lever" else wood
					var stock := PackedVector2Array([c + Vector2(-18, -9) * s, c + Vector2(-70, -4) * s, c + Vector2(-72, 12) * s, c + Vector2(-26, 4) * s])
					draw_colored_polygon(stock, sc)
					draw_rect(Rect2(c + Vector2(4, -4) * s, Vector2(34, 7) * s), sc)
				if gear == "g_lever":
					draw_rect(Rect2(c + Vector2(-20, -11) * s, Vector2(18, 12) * s), Color("#c9a24a"))
					draw_arc(c + Vector2(-12, 8) * s, 7.0 * s, 0.0, TAU, 12, steel, 2.0)
				if gear == "g_scoped":
					draw_line(c + Vector2(-16, -17) * s, c + Vector2(24, -17) * s, Color("#24221f"), 8.0 * s)
				if gear == "g_pump":
					for k in 4:
						draw_line(c + Vector2(12 + k * 6, -8) * s, c + Vector2(12 + k * 6, 2) * s, Color("#5a3420"), 2.0 * s)
				if gear == "g_rocket":
					for k in 5:
						draw_line(c + Vector2(-12 + k * 16, -13) * s, c + Vector2(-8 + k * 16, 1) * s, Color("#f3e3bf"), 3.0 * s)
					draw_circle(c + Vector2(10, -18) * s, 4.0 * s, Color("#e0b341"))
				if gear == "g_spud":
					draw_line(c + Vector2(-60, -6) * s, c + Vector2(-18, -6) * s, Color("#efe6d2"), 24.0 * s)
					draw_rect(Rect2(c + Vector2(-44, -20) * s, Vector2(7, 6) * s), Color("#c0392b"))
				if gear in ["g_spud", "g_rocket"]:
					var g2 := PackedVector2Array([c + Vector2(-26, -1) * s, c + Vector2(-16, -1) * s, c + Vector2(-14, 16) * s, c + Vector2(-24, 16) * s])
					draw_colored_polygon(g2, Color("#24221f"))
