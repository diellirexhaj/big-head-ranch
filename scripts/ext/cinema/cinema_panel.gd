class_name CinemaPanel
extends CanvasLayer
## The Snow Globe Picture House panels, in the cinema's OWN look: a marquee strip with a row of warm bulbs on
## top, under it a cream ticket with a perforated tear-off stub. The film list reads like a printed programme.
## mode "projector" (host only): pick a film, play / pause / stop / jump. Every button only ASKS
## (Game.request "cinema_*"); the host's handler checks it and tells everyone.
## mode "concessions": the popcorn counter's menu (treats are on the house - no money changes hands).
## Esc closes. Drawn in code (StyleBoxFlat + draw calls + the game's fonts).

const INK := Color("#2e2224")
const IVORY := Color("#f4ead2")
const IVORY2 := Color("#eadcbc")
const RED := Color("#8f2a32")      # the cinema's one muted accent
const NAVY := Color("#1d2440")
const BULB := Color("#ffd98a")
const DIM := Color("#7d6656")
const W := 780.0
const H := 520.0
const STRIP := 78.0
const PERF := 548.0                 # x of the perforation (ticket | stub)
const TREATS := [["Popcorn", "warm, salted, in a striped tub"], ["Hot cocoa", "with a marshmallow on top"],
	["Candy cane", "peppermint, the long kind"], ["Peppermint fizz", "cold and sparkly"], ["Nachos", "cheese on the side"]]

var mode := "projector"
var projector: CinemaProjector
var _gui: Node
var _status: Label
var _clock_l: Label
var _first: Button
var _rows: Array[Button] = []


func _ready() -> void:
	layer = 20
	_gui = get_tree().get_first_node_in_group("game_ui")
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	if _gui and _gui.get("theme_main") is Theme:
		root.theme = _gui.theme_main
	add_child(root)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.03, 0.05, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var card := Control.new()
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -W * 0.5
	card.offset_right = W * 0.5
	card.offset_top = -H * 0.5
	card.offset_bottom = H * 0.5
	card.draw.connect(_draw_card.bind(card))
	root.add_child(card)
	# marquee strip: emblem + the house name
	var title := _text(CinemaHall.NAME, 34, BULB, "font_xmas")
	title.position = Vector2(92, 14)
	title.size = Vector2(W - 120, 48)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	card.add_child(title)
	# left: the programme
	var left := VBoxContainer.new()
	left.position = Vector2(34, STRIP + 26)
	left.size = Vector2(PERF - 64, H - STRIP - 50)
	left.add_theme_constant_override("separation", 6)
	card.add_child(left)
	if mode == "projector":
		_projector_page(left, card)
	else:
		_counter_page(left, card)
	if _first:
		_first.grab_focus.call_deferred()


func _projector_page(left: VBoxContainer, card: Control) -> void:
	left.add_child(_text("TONIGHT'S PROGRAMME", 18, RED))
	left.add_child(_text("Pick a film from the movies folder. Friends with the same file watch in step with you.", 17, DIM, "font_hand"))
	left.add_child(_rule())
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	var i := 0
	for f: String in CinemaSync.list_films():
		i += 1
		var b := _row_button("No. %d     %s" % [i, CinemaSync.title(f)])
		b.tooltip_text = f
		b.set_meta("film", f)
		b.pressed.connect(func() -> void: Game.request("cinema_load", [f]))
		list.add_child(b)
		_rows.append(b)
		if _first == null:
			_first = b
	left.add_child(_rule())
	_status = _text("", 18, INK, "font_hand")
	left.add_child(_status)
	left.add_child(_text("Your own films: docs/MOVIES.md - .ogv files in the folder \"movies\" next to the game.", 15, DIM, "font_hand"))
	# right: the stub with the controls
	var right := _stub(card, "ADMIT ALL")
	_clock_l = _text("0:00", 40, INK)
	_clock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_clock_l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	right.add_child(row)
	var back := _stub_button(row, "<< 10 s", func() -> void: Game.request("cinema_jump", [-CinemaSync.JUMP]))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fwd := _stub_button(row, "10 s >>", func() -> void: Game.request("cinema_jump", [CinemaSync.JUMP]))
	fwd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stub_button(right, "Play", func() -> void: Game.request("cinema_play", []), true)
	_stub_button(right, "Pause", func() -> void: Game.request("cinema_pause", []))
	_stub_button(right, "Stop", func() -> void: Game.request("cinema_stop", []))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sp)
	_stub_button(right, "Close  (Esc)", close)


func _counter_page(left: VBoxContainer, card: Control) -> void:
	left.add_child(_text("CONCESSIONS", 18, RED))
	left.add_child(_text("Everything is on the house on movie night. Pick a treat.", 17, DIM, "font_hand"))
	left.add_child(_rule())
	for t: Array in TREATS:
		var b := _row_button("%s     -  %s" % [String(t[0]), String(t[1])])
		var nm := String(t[0])
		b.pressed.connect(func() -> void:
			Events.toast.emit("%s - enjoy the film!" % nm)
			close())
		left.add_child(b)
		if _first == null:
			_first = b
	var right := _stub(card, "ON THE HOUSE")
	var pc := Control.new()
	pc.custom_minimum_size = Vector2(0, 150)
	pc.draw.connect(_draw_tub.bind(pc))
	right.add_child(pc)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sp)
	_stub_button(right, "Close  (Esc)", close)


func _stub(card: Control, head: String) -> VBoxContainer:
	var right := VBoxContainer.new()
	right.position = Vector2(PERF + 22, STRIP + 26)
	right.size = Vector2(W - PERF - 44, H - STRIP - 50)
	right.add_theme_constant_override("separation", 8)
	card.add_child(right)
	var h := _text(head, 20, RED)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(h)
	right.add_child(_rule())
	return right


func close() -> void:
	if projector:
		projector.close()
	else:
		queue_free()


func _process(_delta: float) -> void:
	if mode != "projector" or _status == null:
		return
	var t := CinemaSync.now_pos()
	var txt := "The projector is resting."
	if CinemaSync.film != "":
		var ln := CinemaSync.length
		txt = "%s:  %s%s" % ["Now playing" if CinemaSync.playing else "Paused", CinemaSync.title(CinemaSync.film), ("   (" + _clock(ln) + ")") if ln > 0.0 else ""]
	if _status.text != txt:
		_status.text = txt
		for b: Button in _rows:
			var on := String(b.get_meta("film", "")) == CinemaSync.film
			b.add_theme_color_override("font_color", RED if on else INK)
	var ct := _clock(t) if CinemaSync.film != "" else "--:--"
	if _clock_l.text != ct:
		_clock_l.text = ct


static func _clock(s: float) -> String:
	var n := int(s)
	return "%d:%02d:%02d" % [int(s / 3600.0), int(s / 60.0) % 60, n % 60] if n >= 3600 else "%d:%02d" % [int(s / 60.0), n % 60]


# ======================================================================== drawing
func _draw_card(c: Control) -> void:
	# soft shadow
	c.draw_rect(Rect2(6, 10, W, H), Color(0, 0, 0, 0.28))
	# ticket body: ivory with a thin red inset line, notches at the perforation
	var body := Rect2(0, STRIP - 6, W, H - STRIP + 6)
	c.draw_rect(body, IVORY)
	c.draw_rect(Rect2(PERF, STRIP - 6, W - PERF, H - STRIP + 6), IVORY2)
	c.draw_rect(body.grow(-10), RED, false, 2.0)
	c.draw_rect(body.grow(-15), RED.lerp(IVORY, 0.6), false, 1.0)
	for y: float in [STRIP - 6.0, H]:
		c.draw_circle(Vector2(PERF, y), 14.0, Color("#3a2a2c"))
	var y0 := STRIP + 16.0
	while y0 < H - 14.0:
		c.draw_circle(Vector2(PERF, y0), 3.2, Color("#cdbb98"))
		y0 += 13.0
	# marquee strip with two rows of bulbs
	c.draw_rect(Rect2(-8, 0, W + 16, STRIP), NAVY)
	c.draw_rect(Rect2(-8, STRIP - 5, W + 16, 5), Color("#c99a3c"))
	var x := 6.0
	var k := 0
	while x < W:
		var lit := BULB if k % 2 == 0 else BULB.darkened(0.25)
		c.draw_circle(Vector2(x, 7), 3.6, lit)
		c.draw_circle(Vector2(x + 9.0, STRIP - 13.0), 3.6, lit.darkened(0.1))
		x += 18.0
		k += 1
	# emblem: a little snow globe
	var gc := Vector2(52, 40)
	c.draw_rect(Rect2(gc.x - 17, gc.y + 12, 34, 10), RED)
	c.draw_rect(Rect2(gc.x - 20, gc.y + 20, 40, 4), Color("#c99a3c"))
	c.draw_circle(gc, 18.0, Color("#bfe3f2"))
	c.draw_circle(gc + Vector2(-6, -6), 5.0, Color(1, 1, 1, 0.55))
	c.draw_colored_polygon(PackedVector2Array([gc + Vector2(-2, -10), gc + Vector2(-10, 9), gc + Vector2(6, 9)]), Color("#2f7f52"))
	c.draw_rect(Rect2(gc.x + 4, gc.y + 1, 9, 8), RED)
	for p: Vector2 in [Vector2(-9, -2), Vector2(8, -9), Vector2(11, 2), Vector2(-3, 4)]:
		c.draw_circle(gc + p, 1.4, Color.WHITE)


func _draw_tub(c: Control) -> void:
	var m := Vector2(c.size.x * 0.5, 20)
	for i in 9:
		var a := float(i) * 0.7
		c.draw_circle(m + Vector2(cos(a) * 26.0, 18.0 + sin(a * 1.7) * 8.0), 12.0, Color("#fff1c4"))
	var tub := PackedVector2Array([m + Vector2(-38, 30), m + Vector2(38, 30), m + Vector2(28, 120), m + Vector2(-28, 120)])
	c.draw_colored_polygon(tub, IVORY)
	for s in 4:
		var x0 := -38.0 + s * 19.0 + 4.0
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(x0, 30), m + Vector2(x0 + 9, 30), m + Vector2(x0 * 0.74 + 9 * 0.74, 120), m + Vector2(x0 * 0.74, 120)]), RED)
	c.draw_polyline(PackedVector2Array([tub[0], tub[1], tub[2], tub[3], tub[0]]), INK, 2.0)


# ======================================================================== widgets
func _row_button(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 38)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.border_color = IVORY2.darkened(0.12)
	n.border_width_bottom = 1
	n.content_margin_left = 10
	n.content_margin_right = 10
	var hv := n.duplicate() as StyleBoxFlat
	hv.bg_color = Color(RED, 0.1)
	hv.border_color = RED
	var fc := hv.duplicate() as StyleBoxFlat
	fc.border_width_left = 3
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", fc)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", RED)
	b.add_theme_color_override("font_focus_color", RED)
	b.add_theme_font_size_override("font_size", 19)
	b.clip_text = true
	return b


func _stub_button(parent: Control, t: String, cb: Callable, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 40)
	var n := StyleBoxFlat.new()
	n.bg_color = RED if accent else IVORY
	n.border_color = RED
	n.set_border_width_all(2)
	n.set_corner_radius_all(4)
	n.content_margin_left = 8
	n.content_margin_right = 8
	var hv := n.duplicate() as StyleBoxFlat
	hv.bg_color = RED.lightened(0.12) if accent else Color("#f9f1df")
	var fc := hv.duplicate() as StyleBoxFlat
	fc.border_color = INK
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", fc)
	var fcol := IVORY if accent else INK
	b.add_theme_color_override("font_color", fcol)
	b.add_theme_color_override("font_hover_color", fcol)
	b.add_theme_color_override("font_focus_color", fcol)
	b.add_theme_color_override("font_pressed_color", fcol)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _rule() -> Control:
	var r := ColorRect.new()
	r.color = RED.lerp(IVORY, 0.45)
	r.custom_minimum_size = Vector2(0, 2)
	return r


func _text(t: String, size: int, col: Color, font_name: String = "") -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font_name != "" and _gui and _gui.get(font_name) is Font:
		l.add_theme_font_override("font", _gui.get(font_name))
	return l


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
