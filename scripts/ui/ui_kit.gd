extends RefCounted
## Use it with:  const UiKit := preload("res://scripts/ui/ui_kit.gd")   (no class_name on purpose: a
## screen that uses the kit then works without waiting for an editor import to learn a new class).
## The one kit every panel is built from ("calm ranch journal", docs/full/ART_UI_PLAN.md section 5):
## paper, brown ink, ONE gold accent; one panel, three buttons, one key chip, one card, one slot.
## The colours are the ones scenes/ui/game_ui.gd already names, so old and new screens sit together.
## Sizes are given for a 900-high window and scale with the window (px()).

const PAPER := Color("#f6ecda")
const PAPER2 := Color("#e9dabf")
const PAPER3 := Color("#dccaa8")
const CREAM := Color("#fff7e8")
const LINE := Color("#cdbb98")
const INK := Color("#3b2a20")
const INK2 := Color("#8a7360")
const GOLD := Color("#d9962b")
const GOLD_DARK := Color("#a86d12")
const GOOD := Color("#2f7a4f")
const WARN := Color("#c4513a")

const T_TITLE := 32      # panel title (Patrick Hand)
const T_SECTION := 24    # section heading (Patrick Hand)
const T_BODY := 19
const T_SMALL := 16
const T_TINY := 14



## Window scale: 1 at 900 high, 0.8 at 720.
static func k() -> float:
	return clampf(float(DisplayServer.window_get_size().y) / 900.0, 0.8, 1.25)


static func px(v: float) -> int:
	return int(round(v * k()))


## "head" = Patrick Hand, "body" = Nunito Medium, "bold" = Nunito ExtraBold (null if a file is missing).
## No static cache: load() returns the loaded font while anything uses it, and nothing keeps it alive at exit.
static func font(kind: String) -> Font:
	var p: String = {"head": "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf",
		"body": "res://assets/fonts/nunito/Nunito-Medium-Static.ttf",
		"bold": "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"}.get(kind, "")
	return load(p) as Font if p != "" and ResourceLoader.exists(p) else null


## Words floating in the world (people's names, price tags): ink letters on a cream edge in Nunito, small, turned
## to the camera, fading out beyond `near` metres - one look for every 3D label, like a paper tag. `size` is the
## letter height in metres. The caller places it and adds it to the tree.
static func label3d(text: String, size: float = 0.16, near: float = 14.0, bold: bool = true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font("bold" if bold else "body")
	l.font_size = 48
	l.pixel_size = size / 48.0
	l.outline_size = 12
	l.modulate = INK
	l.outline_modulate = CREAM
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.visibility_range_end = near
	l.visibility_range_end_margin = near * 0.15
	l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return l


static func box(fill: Color, border: Color, width: int, radius: int, pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


## The one panel: paper, 2 px ink edge, a soft shadow.
static func panel_box() -> StyleBoxFlat:
	var sb := box(PAPER, Color(INK, 0.9), 2, px(10), px(26), px(22))
	sb.shadow_color = Color(INK, 0.28)
	sb.shadow_size = px(16)
	sb.shadow_offset = Vector2(0, px(6))
	return sb


static func label(text: String, size: int = T_BODY, col: Color = INK, kind: String = "body") -> Label:
	var l := Label.new()
	l.text = text
	var f := font(kind)
	if f:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px(size))
	l.add_theme_color_override("font_color", col)
	return l


## Panel title: the words, and under them the short gold rule (the accent).
static func title(text: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", px(2))
	v.add_child(label(text, T_TITLE, INK, "head"))
	var r := ColorRect.new()
	r.color = GOLD
	r.custom_minimum_size = Vector2(px(48), px(3))
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(r)
	return v


static func section(text: String) -> Label:
	return label(text, T_SECTION, INK, "head")


static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = LINE
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


static func gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px(h))
	return c


## kind: "primary" (gold, at most one per panel), "secondary" (paper), "quiet" (words only).
static func button(text: String, cb: Callable, kind: String = "secondary") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(px(120), px(44 if kind != "quiet" else 34))
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER if kind != "quiet" else HORIZONTAL_ALIGNMENT_LEFT
	var f := font("bold" if kind == "primary" else "body")
	if f:
		b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", px(T_BODY if kind != "quiet" else T_SMALL))
	var r := px(8)
	var ph := px(18 if kind != "quiet" else 6)
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var text_col := INK
	match kind:
		"primary":
			normal = box(GOLD, INK, 2, r, ph)
			hover = box(GOLD.lightened(0.12), INK, 2, r, ph)
			pressed = box(GOLD_DARK, INK, 2, r, ph)
		"quiet":
			normal = box(Color(PAPER2, 0.0), Color(INK, 0.0), 0, r, ph)
			hover = box(Color(PAPER2, 0.8), Color(INK, 0.0), 0, r, ph)
			pressed = box(PAPER3, Color(INK, 0.0), 0, r, ph)
			text_col = INK2
		_:
			normal = box(PAPER2, Color(INK, 0.55), 2, r, ph)
			hover = box(PAPER2.lightened(0.25), INK, 2, r, ph)
			pressed = box(PAPER3, INK, 2, r, ph)
	var focus := box(Color(0, 0, 0, 0), GOLD, 3, r + 2)
	focus.draw_center = false
	focus.set_expand_margin_all(3)
	var off := normal.duplicate() as StyleBoxFlat
	off.bg_color = Color(off.bg_color, off.bg_color.a * 0.4)
	off.border_color = Color(off.border_color, off.border_color.a * 0.4)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", off)
	for c in ["font_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, text_col)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## A key cap for hints: the same chip everywhere ("Esc", "E", "M").
static func key(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(CREAM, INK, 2, px(6), px(8), px(1)))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(label(text, T_SMALL, INK, "bold"))
	return p


## A cream card inside a panel (the ranch card, a place card, an animal's status).
static func card(pad: float = 18.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(CREAM, LINE, 1, px(8), px(pad), px(pad - 2.0)))
	return p


## "Money ............ $1,250": a quiet name left, the value right.
static func pair(name: String, value: String, value_col: Color = INK) -> HBoxContainer:
	var h := HBoxContainer.new()
	var a := label(name, T_SMALL, INK2)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(label(value, T_BODY, value_col, "bold"))
	return h


## Button with its key chip at the right ("Map" + [M]).
static func button_key(text: String, key_text: String, cb: Callable, kind: String = "secondary") -> Button:
	var b := button(text, cb, kind)
	var chip := key(key_text)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(chip)
	chip.anchor_left = 1.0
	chip.anchor_right = 1.0
	chip.anchor_top = 0.5
	chip.anchor_bottom = 0.5
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.grow_vertical = Control.GROW_DIRECTION_BOTH
	chip.offset_left = -px(10)
	chip.offset_right = -px(10)
	chip.offset_top = 0
	chip.offset_bottom = 0
	return b


## Tabs: words in a row; the picked one is ink with a 3 px gold underline, the others ink 2. cb(i) on a click.
## Returns the row; call tabs_pick(row, i) to move the underline without a click (keys, pad LB / RB).
static func tabs(names: Array, picked: int, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", px(26))
	for i in names.size():
		var b := Button.new()
		b.text = String(names[i])
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, px(40))
		var f := font("head")
		if f:
			b.add_theme_font_override("font", f)
		b.add_theme_font_size_override("font_size", px(T_SECTION))
		var idx := i
		b.pressed.connect(func() -> void:
			tabs_pick(h, idx)
			if cb.is_valid():
				cb.call(idx))
		h.add_child(b)
	tabs_pick(h, picked)
	return h


static func tabs_pick(row: HBoxContainer, picked: int) -> void:
	for i in row.get_child_count():
		var b := row.get_child(i) as Button
		if b == null:
			continue
		var on := i == picked
		var sb := box(Color(0, 0, 0, 0), GOLD, 0, 0, px(2), px(2))
		sb.draw_center = false
		if on:
			sb.border_width_bottom = px(3)
		var hov := sb.duplicate() as StyleBoxFlat
		if not on:
			hov.border_width_bottom = px(1)
			hov.border_color = LINE
		var foc := sb.duplicate() as StyleBoxFlat
		foc.border_width_bottom = px(3)
		for s in ["normal", "pressed"]:
			b.add_theme_stylebox_override(s, sb)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("focus", foc)
		var col := INK if on else INK2
		for c in ["font_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, col)
		b.add_theme_color_override("font_hover_color", INK)


## A row of a key list: key chips (several for "W / S") and what they do.
static func key_row(keys: Array, what: String, size: int = T_SMALL) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", px(10))
	var ks := HBoxContainer.new()
	ks.add_theme_constant_override("separation", px(4))
	ks.custom_minimum_size.x = px(100)
	for kk in keys:
		ks.add_child(key(String(kk)))
	h.add_child(ks)
	var l := label(what, size, INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return h
