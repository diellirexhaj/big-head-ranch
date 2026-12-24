class_name TuningScreen
extends CanvasLayer
## The tuning screen of Tinsel & Torque, in the calm ranch-journal look: parts on the left, choices with
## prices and a small bar chart on the right, one gold "Buy" button. Clicking a paint shows it on the car
## straight away; nothing is paid until Buy. The host sells - this screen only asks (Game.request).

const INK := Color("#3b2a20")
const PAPER2 := Color("#e9dabf")
const PINE := Color("#3e7a55")
const GOLD := Color("#d9962b")
const DIM := Color("#8a7360")
const BIZ_SKIN := preload("res://scripts/ui_skins.gd")
const BARS := [["power", "Power"], ["speed", "Top speed"], ["brake", "Braking"], ["grip", "Grip"], ["snow", "Snow grip"]]

var bay: TuningBay
var car: Node3D
var vname := ""
var cat := "paint"
var pick_paint := -1
var _gui: Node
var _cats: VBoxContainer
var _right: VBoxContainer
var _wallet: Label
var _note: Label
var _sig := ""
var _poll := 0.0


func _ready() -> void:
	layer = 20
	vname = String(car.name) if car else ""
	_gui = get_tree().get_first_node_in_group("game_ui")
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP   # clicks next to the panels never reach the game
	if _gui and _gui.get("theme_main") is Theme:
		root.theme = _gui.theme_main
	add_child(root)
	# left page: the shop, the car, the parts
	var left := _page(root, 0.0, 36.0, 372.0)
	left.add_child(_text(TuningExt.SHOP, 40, INK, "font_xmas"))
	var vtype := String(car.get("vtype")) if car else ""
	var type_name := String((Defs.VEHICLES.get(vtype, {}) as Dictionary).get("name", "Car"))
	left.add_child(_text("Tuning: %s" % type_name, 22, DIM, "font_hand"))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	_cats = VBoxContainer.new()
	_cats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cats.add_theme_constant_override("separation", 8)
	sc.add_child(_cats)
	for c in TuningExt.categories():
		var b := Button.new()
		b.text = String(c.name)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("cat", String(c.id))
		b.pressed.connect(show_cat.bind(String(c.id)))
		_cats.add_child(b)
	_wallet = _text("", 22, INK, "font_hand")
	left.add_child(_wallet)
	var done := Button.new()
	done.text = "Done - drive off  (Esc)"
	done.pressed.connect(func() -> void: bay.close())
	left.add_child(done)
	# right page: the choices of one part
	_right = _page(root, 1.0, -476.0, -36.0)
	Events.toast.connect(_on_toast)
	show_cat(cat)
	# the tuner's own look (shared business skins, scripts/ui_skins.gd)
	if _gui is GameUI:
		for pg: VBoxContainer in [left, _right]:
			BIZ_SKIN.finish(_gui as GameUI, "tuner", pg.get_parent() as PanelContainer, pg)


func _page(root: Control, anchor_x: float, x0: float, x1: float) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.anchor_left = anchor_x
	pc.anchor_right = anchor_x
	pc.anchor_top = 0.0
	pc.anchor_bottom = 1.0
	pc.offset_left = x0
	pc.offset_right = x1
	pc.offset_top = 36.0
	pc.offset_bottom = -36.0
	root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	return vb


func _text(t: String, size: int, col: Color, font_name: String = "") -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font_name != "" and _gui and _gui.get(font_name) is Font:
		l.add_theme_font_override("font", _gui.get(font_name))
	return l


func _box(bg: Color, border: Color = INK, width: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.border_width_bottom = width + 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = 0.2
	var s := "%d|%s|%s|%s" % [Game.wallet, str(TuningExt.row_of(vname).get("color", "")),
		str(Game.vehicle_upgrades(vname)), str(TuningExt.cars.get(vname, {}))]
	if s != _sig:
		_sig = s
		_fill()


func _on_toast(t: String) -> void:
	if _note and is_instance_valid(_note):
		_note.text = t


## Open one part on the right page.
func show_cat(id: String) -> void:
	cat = id
	if id != "paint" and pick_paint >= 0:
		pick_paint = -1
		TuningBay.show_paid_paint(car)
	for b in _cats.get_children():
		(b as Button).set_pressed_no_signal(String(b.get_meta("cat", "")) == id)
	_fill()


## Try a paint on the car (not paid yet).
func preview_paint(idx: int) -> void:
	if idx < 0 or idx >= TuningExt.PALETTE.size() or car == null or not is_instance_valid(car):
		return
	pick_paint = idx
	if car.has_method("set_paint"):
		car.set_paint(Color(TuningExt.PALETTE[idx]))
	_fill()


func _fill() -> void:
	if _right == null:
		return
	for c in _right.get_children():
		_right.remove_child(c)
		c.queue_free()
	_wallet.text = "Ranch wallet: %s" % Defs.money(Game.wallet)
	var up: Dictionary = Game.vehicle_upgrades(vname)
	var tune: Dictionary = TuningExt.cars.get(vname, {})
	var vtype := String(car.get("vtype")) if car and is_instance_valid(car) else ""
	var now := TuningExt.stats(TuningExt.tuned_def(vtype, up, tune))
	var then := now
	var price := 0
	var buy_text := ""
	var can_buy := false
	var hint := ""
	if cat == "paint":
		_right.add_child(_text("Paint", 34, INK, "font_xmas"))
		_right.add_child(_text("Click a colour to try it on. You only pay when you press Buy.", 18, DIM))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		_right.add_child(grid)
		var paid := String(TuningExt.row_of(vname).get("color", ""))
		var paid_idx := -1
		for i in TuningExt.PALETTE.size():
			var col := Color(TuningExt.PALETTE[i])
			if Color.html_is_valid(paid) and Color(paid).is_equal_approx(col):
				paid_idx = i
			var b := Button.new()
			b.custom_minimum_size = Vector2(92, 54)
			b.tooltip_text = TuningExt.PAINT_NAMES[i]
			var sb := _box(col, INK, 4 if i == pick_paint else 2)
			for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				b.add_theme_stylebox_override(k, sb)
			if i == 0:
				b.text = "Factory"
				for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					b.add_theme_color_override(k, INK)
			b.pressed.connect(preview_paint.bind(i))
			grid.add_child(b)
		price = TuningExt.PAINT_PRICE
		if pick_paint < 0:
			buy_text = "Pick a colour first"
			hint = "On the car now: %s" % (TuningExt.PAINT_NAMES[paid_idx] if paid_idx >= 0 else "its own colour")
		elif pick_paint == paid_idx:
			buy_text = "The car has this colour"
			hint = TuningExt.PAINT_NAMES[pick_paint]
		else:
			buy_text = "Buy %s  -  %s" % [TuningExt.PAINT_NAMES[pick_paint], Defs.money(price)]
			can_buy = true
			hint = "Trying on: %s" % TuningExt.PAINT_NAMES[pick_paint]
	else:
		var levels := TuningExt.levels_of(cat)
		var lvl := TuningExt.level(vname, cat)
		var title := cat.capitalize()
		for c in TuningExt.categories():
			if String(c.id) == cat:
				title = String(c.name)
		_right.add_child(_text(title, 34, INK, "font_xmas"))
		for i in levels.size():
			var pc := PanelContainer.new()
			pc.add_theme_stylebox_override("panel", _box(PAPER2, INK if i == lvl else Color(INK, 0.35)))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			pc.add_child(row)
			var name_l := _text("%d.  %s" % [i + 1, String(levels[i].label)], 18, INK)
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_l)
			var state_l := _text("Fitted" if i < lvl else Defs.money(int(levels[i].price)), 18, PINE if i < lvl else (INK if i == lvl else DIM))
			state_l.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(state_l)
			_right.add_child(pc)
		if lvl >= levels.size():
			buy_text = "Fully upgraded"
			hint = "Nothing left to buy here - this part is as good as it gets."
		else:
			price = int(levels[lvl].price)
			buy_text = "Buy step %d  -  %s" % [lvl + 1, Defs.money(price)]
			can_buy = true
			var up2 := up.duplicate()
			var tune2 := tune.duplicate()
			if Defs.UPGRADES.has(cat):
				up2[cat] = lvl + 1
			else:
				tune2[cat] = lvl + 1
			then = TuningExt.stats(TuningExt.tuned_def(vtype, up2, tune2))
			hint = "The green part of a bar is what this step adds."
	if can_buy and Game.wallet < price:
		can_buy = false
		buy_text = "Not enough money (%s)" % Defs.money(price)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(spacer)
	for b in BARS:
		var row2 := HBoxContainer.new()
		row2.add_theme_constant_override("separation", 10)
		var nl := _text(String(b[1]), 18, INK)
		nl.custom_minimum_size = Vector2(104, 0)
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		row2.add_child(nl)
		var bar := TuningBar.new()
		bar.now = float(now[b[0]])
		bar.then = float(then[b[0]])
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 18)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row2.add_child(bar)
		_right.add_child(row2)
	_note = _text(hint, 18, DIM)
	_note.custom_minimum_size = Vector2(0, 48)
	_right.add_child(_note)
	var buy := Button.new()
	buy.text = buy_text
	buy.disabled = not can_buy
	buy.custom_minimum_size = Vector2(0, 54)
	buy.add_theme_stylebox_override("normal", _box(GOLD))
	buy.add_theme_stylebox_override("hover", _box(GOLD.lightened(0.15)))
	buy.add_theme_stylebox_override("pressed", _box(GOLD.darkened(0.12)))
	buy.add_theme_stylebox_override("hover_pressed", _box(GOLD.darkened(0.12)))
	buy.add_theme_stylebox_override("disabled", _box(Color(PAPER2, 0.6), Color(INK, 0.35)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		buy.add_theme_color_override(k, INK)
	buy.pressed.connect(_buy)
	_right.add_child(buy)


func _buy() -> void:
	if cat == "paint":
		if pick_paint >= 0:
			Game.request("tuning_buy", [vname, "paint", pick_paint])
	else:
		Game.request("tuning_buy", [vname, cat, TuningExt.level(vname, cat) + 1])


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		bay.close()


## Keys the screen did not use must not reach the game behind it (E would climb out of the car).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


## One bar of the chart: brown = what the car has now, green = what the picked step adds.
class TuningBar extends Control:
	var now := 0.0
	var then := 0.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("#e9dabf"))
		if then > now:
			draw_rect(Rect2(0, 0, size.x * clampf(then, 0.0, 1.0), size.y), Color("#3e7a55"))
		draw_rect(Rect2(0, 0, size.x * clampf(now, 0.0, 1.0), size.y), Color("#6b5444"))
		draw_rect(r, Color("#3b2a20"), false, 2.0)
