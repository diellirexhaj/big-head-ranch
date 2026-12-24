class_name MoneyStallCard
extends RefCounted
## The Ranch Goods Stall card looks like the stall itself: a hand-painted crate board (warm planks), a green
## painted name board with a little crate drawn in code, and every good on the stall written on a chalk price
## tag (slate, chalk-white letters, a price slider). It sits on the game's own card underneath (dimmed world,
## Esc closes, mouse, gamepad focus); only the look is the stall's own. ONE accent: the painted green.

const PLANK := Color("#c08a55")
const PLANK_LINE := Color(0.33, 0.2, 0.1, 0.35)
const EDGE := Color("#5a3a22")
const GREEN := Color("#2f5446")
const CREAM := Color("#f6ecd2")
const SLATE := Color("#2e3532")
const CHALK := Color("#ece8dc")
const CHALK_DIM := Color("#b9b4a6")
const INK := Color("#3a2414")
const KRAFT := Color("#e6cf9f")


static func open(tree: SceneTree) -> void:
	var gui := tree.get_first_node_in_group("game_ui")
	if gui == null or not gui.has_method("_open"):
		return
	MoneyDesk.dragging = false
	var v: VBoxContainer = gui._open(MoneyDesk.STALL_PANEL, Vector2(660, 0))
	v.add_theme_constant_override("separation", 8)
	_restyle_card(v)
	v.add_child(_header())
	var figs := HBoxContainer.new()
	figs.add_theme_constant_override("separation", 8)
	figs.add_child(_tag_figure("Sold today", Defs.money(MoneyMarket.sold_today)))
	figs.add_child(_tag_figure("Ranch wallet", Defs.money(Game.wallet)))
	figs.add_child(_tag_figure("Stall", ("Open until %02d:00" % (MoneyMarket.CLOSE_MIN / 60)) if MoneyMarket.open_now() else ("Opens at %02d:00" % (MoneyMarket.OPEN_MIN / 60))))
	v.add_child(figs)
	var list := MoneyMarket.goods()
	if not MoneyMarket.rows.is_empty():
		v.add_child(_caption("On the stall"))
	for r: Array in MoneyMarket.rows:
		v.add_child(_price_tag(r, list.find(String(r[0]))))
	var any := false
	for item: String in list:
		var have := int(Game.inventory.get(item, 0))
		if have <= 0:
			continue
		if not any:
			v.add_child(_caption("In the ranch storage"))
			any = true
		v.add_child(_storage_row(item, have, list.find(item)))
	if not any:
		var l := _label("Nothing to sell in the ranch storage right now - harvest crops, collect eggs, milk and wool, or go fishing.", 17, INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		v.add_child(l)
	v.add_child(_btn("Close (Esc)", Callable(gui, "_close_panel")))


## The game's card frame becomes a crate board: warm planks with a dark wooden edge.
static func _restyle_card(v: Control) -> void:
	var n: Node = v
	for i in 6:
		n = n.get_parent()
		if n == null:
			return
		if n is PanelContainer:
			var pc := n as PanelContainer
			var sb := StyleBoxFlat.new()
			sb.bg_color = PLANK
			sb.border_color = EDGE
			sb.set_border_width_all(5)
			sb.set_corner_radius_all(6)
			sb.content_margin_left = 22
			sb.content_margin_right = 22
			sb.content_margin_top = 16
			sb.content_margin_bottom = 16
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 10
			pc.add_theme_stylebox_override("panel", sb)
			# plank seams drawn behind everything
			var planks := Control.new()
			planks.mouse_filter = Control.MOUSE_FILTER_IGNORE
			planks.draw.connect(func() -> void:
				var y := 34.0
				while y < planks.size.y:
					planks.draw_line(Vector2(-16, y), Vector2(planks.size.x + 16, y), PLANK_LINE, 2.0)
					var k := int(y / 34.0)
					var x := 90.0 + float((k * 173) % 420)
					planks.draw_line(Vector2(x, y - 34.0), Vector2(x, y), PLANK_LINE, 1.5)
					y += 34.0)
			planks.resized.connect(planks.queue_redraw)
			pc.add_child(planks)
			pc.move_child(planks, 0)
			return


## Green painted name board with cream hand lettering and a little crate emblem.
static func _header() -> Control:
	var band := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = GREEN
	sb.border_color = CREAM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	band.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	band.add_child(row)
	row.add_child(_crate_emblem())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -6)
	row.add_child(col)
	var t := _label(MoneyMarket.NAME, 40, CREAM)
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		t.add_theme_font_override("font", load(MapBuilder.SIGN_FONT))
	col.add_child(t)
	col.add_child(_label("Set your prices  ·  townsfolk buy %02d:00 - %02d:00  ·  leftovers go home at closing" % [MoneyMarket.OPEN_MIN / 60, MoneyMarket.CLOSE_MIN / 60], 15, Color(CREAM, 0.8)))
	return band


static func _crate_emblem() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(58, 58)
	c.draw.connect(func() -> void:
		var r := Rect2(6, 14, 46, 36)
		c.draw_rect(r, Color("#c99a5e"))
		for i in 3:
			c.draw_line(Vector2(6, 14 + 12 * i + 12), Vector2(52, 14 + 12 * i + 12), Color("#7a5236"), 2.0)
		c.draw_rect(r, Color("#5a3a22"), false, 2.5)
		c.draw_line(Vector2(6, 14), Vector2(52, 50), Color("#7a5236"), 2.0)
		# produce peeking out of the top
		c.draw_circle(Vector2(18, 12), 7.0, Color("#e07b39"))
		c.draw_circle(Vector2(30, 10), 8.0, Color("#7fc96b"))
		c.draw_circle(Vector2(42, 12), 6.5, Color("#f3ead6")))
	return c


## One good on the stall: a slate tag with chalk writing, a price slider and "Take back".
static func _price_tag(r: Array, gi: int) -> Control:
	var item := String(r[0])
	var pct := int(r[2])
	var tag := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLATE
	sb.border_color = EDGE
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	tag.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	tag.add_child(box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	var name_l := _label("%s  x%d" % [Defs.item_name(item), int(r[1])], 21, CHALK)
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		name_l.add_theme_font_override("font", load(MapBuilder.SIGN_FONT))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_l)
	var price_l := _label("", 24, Color("#f3d98a"))
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		price_l.add_theme_font_override("font", load(MapBuilder.SIGN_FONT))
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(price_l)
	line.add_child(_btn("Take back", func() -> void: Game.request("money_stall_take", [gi])))
	box.add_child(line)
	var sl := HSlider.new()
	sl.min_value = MoneyMarket.PCT_MIN
	sl.max_value = MoneyMarket.PCT_MAX
	sl.step = 5
	sl.value = pct
	sl.custom_minimum_size = Vector2(560, 26)
	sl.focus_mode = Control.FOCUS_ALL
	box.add_child(sl)
	var hint := _label("", 15, CHALK_DIM)
	box.add_child(hint)
	var show := func(val: float) -> void:
		var p := int(val)
		price_l.text = "%s each" % MoneyDesk._cents(MoneyMarket.unit_price(item, p))
		var mood := "fair price" if absi(p - 100) <= 10 else ("cheap - sells quickly" if p < 100 else "dear - sells slowly")
		hint.text = "%d%% of %s  ·  %s  ·  %s" % [p, MoneyDesk._cents(MoneyMarket.base_price(item)), mood, MoneyMarket.per_hour_text(p)]
	show.call(float(pct))
	sl.value_changed.connect(show)
	sl.drag_started.connect(func() -> void: MoneyDesk.dragging = true)
	sl.drag_ended.connect(func(_changed: bool) -> void:
		MoneyDesk.dragging = false
		if int(sl.value) != pct:
			Game.request("money_stall_price", [gi, int(sl.value)]))
	return tag


## One good in the storage: a kraft paper strip with "Put 1 / Put 5 / Put all".
static func _storage_row(item: String, have: int, gi: int) -> Control:
	var strip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = KRAFT
	sb.border_color = Color(EDGE, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	strip.add_theme_stylebox_override("panel", sb)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	strip.add_child(line)
	var l := _label(Defs.item_name(item), 19, INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(l)
	var n := _label("%d in storage" % have, 16, Color(INK, 0.7))
	line.add_child(n)
	for q: int in [1, 5]:
		var qq: int = q
		var b := _btn("Put %d" % qq, func() -> void: Game.request("money_stall_put", [gi, qq]))
		b.disabled = have < qq
		line.add_child(b)
	var all_q := mini(have, MoneyMarket.MAX_QTY)
	line.add_child(_btn("Put all", func() -> void: Game.request("money_stall_put", [gi, all_q])))
	return strip


static func _tag_figure(caption: String, value: String) -> Control:
	var tag := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLATE
	sb.border_color = EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 6
	tag.add_theme_stylebox_override("panel", sb)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	tag.add_child(col)
	col.add_child(_label(caption, 14, CHALK_DIM))
	var val := _label(value, 24, CHALK)
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		val.add_theme_font_override("font", load(MapBuilder.SIGN_FONT))
	col.add_child(val)
	return tag


static func _caption(text: String) -> Label:
	var l := _label(text.to_upper(), 15, Color("#3a2414"))
	return l


static func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## A painted wooden button: light wood, dark edge, sinks a little when pressed, green edge when focused.
static func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(96, 38)
	b.pressed.connect(cb)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color("#e2bd85"), "hover": Color("#ebca96"), "pressed": Color("#c9a26a"), "focus": Color("#e2bd85"), "disabled": Color("#e2bd85", 0.45)}[state]
		sb.border_color = Color(EDGE, 0.4) if state == "disabled" else EDGE
		sb.set_border_width_all(2)
		sb.border_width_bottom = 2 if state == "pressed" else 4
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		if state == "focus":
			sb.draw_center = false
			sb.border_color = GREEN
			sb.set_border_width_all(3)
		b.add_theme_stylebox_override(state, sb)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	b.add_theme_font_size_override("font_size", 18)
	return b
