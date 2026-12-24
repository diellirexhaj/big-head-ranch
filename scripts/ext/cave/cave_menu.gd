class_name CaveMenu
extends CanvasLayer
## The Hollow Note's drinks panel: a chalkboard menu in a wooden frame with a soft candle glow round the
## edge, chalk lettering, a drawn candle + note emblem, dotted price lines. Order = Game.request (the host
## sells); Esc closes; buttons work with keyboard / gamepad focus. Only the player on this PC sees it.

const CHALK := Color("#efe9dc")
const CHALK_DIM := Color("#b9b3a3")
const SLATE := Color("#1e2925")
const FRAME := Color("#5a3a26")
const GLOW := Color(1.0, 0.64, 0.25, 0.38)
const ACCENT := Color("#e2b25c")   # the one muted accent: candle gold

static var current: CaveMenu = null

var _gui: Node
var _wallet: Label
var _first: Button
var _poll := 0.0


static func open(tree: SceneTree) -> void:
	if current != null and is_instance_valid(current):
		return
	var m := CaveMenu.new()
	current = m
	tree.root.add_child(m)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if current == self:
		current = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


func _ready() -> void:
	layer = 20
	_gui = get_tree().get_first_node_in_group("game_ui")
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.05, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var board := PanelContainer.new()
	board.anchor_left = 0.5
	board.anchor_right = 0.5
	board.anchor_top = 0.5
	board.anchor_bottom = 0.5
	board.offset_left = -290.0
	board.offset_right = 290.0
	board.offset_top = -232.0
	board.offset_bottom = 232.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLATE
	sb.border_color = FRAME
	sb.set_border_width_all(12)
	sb.set_corner_radius_all(6)
	sb.shadow_color = GLOW
	sb.shadow_size = 28
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	board.add_theme_stylebox_override("panel", sb)
	root.add_child(board)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	board.add_child(vb)
	# header: emblem + name in its own lettering
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	var em := Emblem.new()
	em.custom_minimum_size = Vector2(58, 64)
	head.add_child(em)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	hv.add_child(_text(CaveBuild.NAME, 42, CHALK, "font_xmas"))
	hv.add_child(_text("warm drinks  ~  live jazz every night", 20, CHALK_DIM, "font_hand"))
	vb.add_child(ChalkLine.new())
	# the drinks: name ..... price  [Order]
	for i in CaveBuild.DRINKS.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vb.add_child(row)
		var nm := _text(str(CaveBuild.DRINKS[i][0]), 30, CHALK, "font_hand")
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(nm)
		var dots := Dots.new()
		dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dots.custom_minimum_size = Vector2(30, 30)
		row.add_child(dots)
		var pr := _text(Defs.money(int(CaveBuild.DRINKS[i][1])), 30, ACCENT, "font_hand")
		pr.autowrap_mode = TextServer.AUTOWRAP_OFF
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pr.custom_minimum_size = Vector2(70, 0)
		row.add_child(pr)
		var b := _button("Order")
		b.custom_minimum_size = Vector2(96, 40)
		b.pressed.connect(_order.bind(i))
		row.add_child(b)
		if _first == null:
			_first = b
	var note := _text("Every drink comes in a warm mug - take it to a candle-lit table.", 19, CHALK_DIM, "font_hand")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(500, 0)
	vb.add_child(note)
	vb.add_child(ChalkLine.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	vb.add_child(foot)
	_wallet = _text("", 22, CHALK, "font_hand")
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wallet.autowrap_mode = TextServer.AUTOWRAP_OFF
	foot.add_child(_wallet)
	var close_b := _button("Back to the music  (Esc)")
	close_b.custom_minimum_size = Vector2(0, 40)
	close_b.pressed.connect(close)
	foot.add_child(close_b)
	_refresh()
	if _first:
		_first.call_deferred("grab_focus")


func _order(i: int) -> void:
	Game.request("cave_drink", [i])
	SoundDirector.ui("mug_clink")
	close()


func _refresh() -> void:
	if _wallet:
		_wallet.text = "Ranch wallet: %s" % Defs.money(Game.wallet)


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.25
		_refresh()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Keys the menu did not use must not reach the game behind it.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _text(t: String, size: int, col: Color, font_name: String = "") -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	if font_name != "" and _gui and _gui.get(font_name) is Font:
		l.add_theme_font_override("font", _gui.get(font_name))
	return l


## Chalk-outlined button; the focused / hovered one glows candle gold.
func _button(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_ALL
	if _gui and _gui.get("font_hand") is Font:
		b.add_theme_font_override("font", _gui.get("font_hand"))
	b.add_theme_font_size_override("font_size", 24)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(1, 1, 1, 0.0) if st == "normal" else Color(1.0, 0.75, 0.35, 0.16)
		if st == "focus":
			s.bg_color = Color(0, 0, 0, 0)
		s.border_color = CHALK if st == "normal" else ACCENT
		s.set_border_width_all(2)
		s.set_corner_radius_all(9)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		b.add_theme_stylebox_override(st, s)
	b.add_theme_color_override("font_color", CHALK)
	b.add_theme_color_override("font_hover_color", ACCENT)
	b.add_theme_color_override("font_focus_color", ACCENT)
	b.add_theme_color_override("font_pressed_color", ACCENT)
	return b


## A candle with a flame and a little eighth note beside it, drawn in chalk and candle gold.
class Emblem extends Control:
	func _draw() -> void:
		var c := Vector2(20, 0)
		var chalk := Color("#efe9dc")
		var gold := Color("#e2b25c")
		draw_circle(c + Vector2(0, 22), 13.0, Color(1.0, 0.65, 0.25, 0.18))
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 10), c + Vector2(5, 22), c + Vector2(0, 30), c + Vector2(-5, 22)]), gold)
		draw_line(c + Vector2(0, 30), c + Vector2(0, 33), chalk, 1.5)
		draw_rect(Rect2(c + Vector2(-6, 33), Vector2(12, 24)), chalk, false, 2.0)
		draw_line(c + Vector2(-12, 58), c + Vector2(12, 58), chalk, 2.0)
		# eighth note
		var n := Vector2(44, 46)
		draw_circle(n, 5.0, chalk)
		draw_line(n + Vector2(4.5, 0), n + Vector2(4.5, -26), chalk, 2.0)
		draw_line(n + Vector2(4.5, -26), n + Vector2(12, -18), chalk, 2.0)


## A slightly wobbly chalk line across the board.
class ChalkLine extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 10)

	func _draw() -> void:
		var pts := PackedVector2Array()
		var n := 24
		for i in n + 1:
			var x := size.x * float(i) / float(n)
			pts.append(Vector2(x, 5.0 + sin(float(i) * 1.7) * 0.9))
		draw_polyline(pts, Color(0.94, 0.91, 0.86, 0.55), 2.0)


## Dotted leader between a drink's name and its price.
class Dots extends Control:
	func _draw() -> void:
		var x := 4.0
		while x < size.x - 4.0:
			draw_circle(Vector2(x, size.y * 0.62), 1.4, Color(0.94, 0.91, 0.86, 0.45))
			x += 9.0
