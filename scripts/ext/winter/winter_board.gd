extends CanvasLayer
## Winter seat: the menu board that opens at the hot-chocolate stand and the skate racks. Its own look:
## a dark wooden cabin board with plank lines and nail heads, cream chalky lettering, ONE muted gold accent,
## and a steaming mug (or a pair of skates) drawn in code. Esc / the pause key closes it; gamepad focus works.

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const WOOD := Color("#5e3f27")
const WOOD_DARK := Color("#3b2616")
const CREAM := Color("#f3ead6")
const INK := Color("#2b2620")
const GOLD := Color("#d9a441")
const COCOA := Color("#6b3f24")

var kind := "cocoa"            # "cocoa" or "skates"
var ctrl: Node                 # WinterCtrl (skates)
var _art: Control
var _t := 0.0
var _first: Button


static func open(parent: Node, what: String, controller: Node) -> Node:
	if parent.get_node_or_null("WinterBoard") != null:
		return null
	var b: CanvasLayer = load("res://scripts/ext/winter/winter_board.gd").new()
	b.name = "WinterBoard"
	b.kind = what
	b.ctrl = controller
	parent.add_child(b)
	return b


func _ready() -> void:
	layer = 30
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.03, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var board := Panel.new()
	board.custom_minimum_size = Vector2(500, 330)
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.position = Vector2(-250, -165)
	board.size = Vector2(500, 330)
	var sb := StyleBoxFlat.new()
	sb.bg_color = WOOD
	sb.border_color = WOOD_DARK
	sb.set_border_width_all(8)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 6)
	board.add_theme_stylebox_override("panel", sb)
	root.add_child(board)
	_art = Control.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_board.bind(_art))
	board.add_child(_art)
	var font: Font = load(MapBuilder.SIGN_FONT) if ResourceLoader.exists(MapBuilder.SIGN_FONT) else null
	var title := Label.new()
	title.text = "Cocoa Cabins" if kind == "cocoa" else "Skate Rack"
	title.position = Vector2(150, 26)
	title.size = Vector2(320, 44)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", CREAM)
	if font:
		title.add_theme_font_override("font", font)
	board.add_child(title)
	var sub := Label.new()
	sub.text = "hot drinks by the big rink" if kind == "cocoa" else "free skates - push, glide, carve"
	sub.position = Vector2(152, 70)
	sub.size = Vector2(320, 24)
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(CREAM, 0.75))
	board.add_child(sub)
	var rows: Array = []
	if kind == "cocoa":
		rows = [["Hot chocolate", Geo.price_text(Geo.COCOA_PRICE), "Buy one", _buy_cocoa],
			["Warm your hands by the fire pit", "free", "", Callable()]]
	else:
		var on: bool = ctrl != null and bool(ctrl.get("skates"))
		rows = [["Skates (borrow a pair)", "free", "Hand them back" if on else "Put them on", _skates],
			["Skate the rink or the whole lake", "", "", Callable()]]
	var y := 140.0
	for r: Array in rows:
		var nm := Label.new()
		nm.text = str(r[0])
		nm.position = Vector2(34, y + 6)
		nm.size = Vector2(250, 30)
		nm.add_theme_font_size_override("font_size", 21 if (r[3] as Callable).is_valid() else 16)
		nm.add_theme_color_override("font_color", CREAM if (r[3] as Callable).is_valid() else Color(CREAM, 0.7))
		if font and (r[3] as Callable).is_valid():
			nm.add_theme_font_override("font", font)
		board.add_child(nm)
		var pr := Label.new()
		pr.text = str(r[1])
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pr.position = Vector2(250, y + 8)
		pr.size = Vector2(80, 30)
		pr.add_theme_font_size_override("font_size", 20)
		pr.add_theme_color_override("font_color", GOLD)
		board.add_child(pr)
		if (r[3] as Callable).is_valid():
			var b := _tag_button(str(r[2]))
			b.position = Vector2(344, y)
			b.pressed.connect(r[3] as Callable)
			board.add_child(b)
			if _first == null:
				_first = b
		y += 58.0
	var close := _tag_button("Close")
	close.position = Vector2(344, 268)
	close.pressed.connect(_close)
	board.add_child(close)
	if _first == null:
		_first = close
	var hint := Label.new()
	hint.text = "Esc closes"
	hint.position = Vector2(34, 276)
	hint.size = Vector2(200, 24)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(CREAM, 0.55))
	board.add_child(hint)
	_first.focus_neighbor_top = close.get_path()
	_first.grab_focus.call_deferred()


func _tag_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(124, 38)
	b.size = Vector2(124, 38)
	for st_name in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = CREAM if st_name == "normal" else (GOLD if st_name != "focus" else CREAM)
		s.border_color = GOLD if st_name == "focus" else WOOD_DARK
		s.set_border_width_all(3 if st_name == "focus" else 2)
		s.set_corner_radius_all(5)
		s.content_margin_left = 8
		s.content_margin_right = 8
		b.add_theme_stylebox_override(st_name, s)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_font_size_override("font_size", 16)
	return b


func _process(delta: float) -> void:
	_t += delta
	if _art:
		_art.queue_redraw()


## Plank seams, nail heads, a gold rule under the title and the emblem (a steaming mug or a pair of skates).
func _draw_board(c: Control) -> void:
	var w := c.size.x
	var h := c.size.y
	for i in 8:
		var yy := 14.0 + i * 41.0
		c.draw_line(Vector2(10, yy), Vector2(w - 10, yy), Color(WOOD_DARK, 0.45), 2.0)
		c.draw_line(Vector2(10, yy + 2), Vector2(w - 10, yy + 2), Color(1, 1, 1, 0.04), 1.0)
	for p in [Vector2(20, 20), Vector2(w - 20, 20), Vector2(20, h - 20), Vector2(w - 20, h - 20)]:
		c.draw_circle(p, 4.0, Color("#8c8a86"))
		c.draw_circle(p + Vector2(-1, -1), 1.6, Color("#c9c6bf"))
	c.draw_line(Vector2(150, 102), Vector2(w - 34, 102), GOLD, 2.0)
	c.draw_line(Vector2(34, 254), Vector2(w - 34, 254), Color(CREAM, 0.25), 1.0)
	var o := Vector2(84, 66)
	if kind == "cocoa":
		# mug: body, cocoa top, handle, a marshmallow, three rising wisps of steam
		c.draw_rect(Rect2(o + Vector2(-30, -12), Vector2(60, 58)), CREAM)
		c.draw_rect(Rect2(o + Vector2(-30, 10), Vector2(60, 8)), Color("#c8402f"))
		c.draw_arc(o + Vector2(32, 16), 13.0, -PI * 0.5, PI * 0.5, 16, CREAM, 6.0)
		c.draw_rect(Rect2(o + Vector2(-26, -12), Vector2(52, 6)), COCOA)
		c.draw_rect(Rect2(o + Vector2(-8, -17), Vector2(12, 8)), Color("#fff8ee"))
		for k in 3:
			var pts := PackedVector2Array()
			var ph := fmod(_t * 0.6 + k * 0.33, 1.0)
			for j in 9:
				var f := float(j) / 8.0
				var yy2 := -20.0 - f * 44.0 - ph * 10.0
				pts.append(o + Vector2(-16 + k * 16 + sin(f * 5.0 + _t * 2.2 + k) * 5.0, yy2))
			c.draw_polyline(pts, Color(CREAM, 0.55 * (1.0 - ph * 0.6)), 3.0, true)
	else:
		# two skates: boot, lace marks, a silver blade
		for k in 2:
			var b := o + Vector2(-26 + k * 30, -8 + k * 6)
			c.draw_rect(Rect2(b + Vector2(-4, -26), Vector2(26, 38)), CREAM if k == 0 else Color("#3d6fb0"))
			c.draw_rect(Rect2(b + Vector2(-4, 4), Vector2(42, 12)), CREAM if k == 0 else Color("#3d6fb0"))
			for l in 3:
				c.draw_line(b + Vector2(4, -20 + l * 8), b + Vector2(16, -20 + l * 8), INK, 2.0)
			c.draw_line(b + Vector2(-6, 22), b + Vector2(42, 22), Color("#c9d2dc"), 4.0)
			c.draw_line(b + Vector2(0, 16), b + Vector2(0, 22), Color("#c9d2dc"), 3.0)
			c.draw_line(b + Vector2(34, 16), b + Vector2(34, 22), Color("#c9d2dc"), 3.0)


func _buy_cocoa() -> void:
	Game.request("winter_cocoa", [])
	_close()


func _skates() -> void:
	if ctrl and ctrl.has_method("toggle_skates"):
		ctrl.toggle_skates(null)
	_close()


func _close() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


## Keys the board did not use must not reach the game behind it.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
