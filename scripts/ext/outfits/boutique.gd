class_name Boutique
extends RefCounted
## The Cozy Threads look for the outfit picker: a boutique hang tag (blush card, plum edge with a
## stitched line, a punched hole with a ribbon and bow), thin serif lettering, a coat-hanger emblem,
## tabs like tag dividers. All drawn in code; one muted accent (plum) on the calm journal base.

const CARD := Color("#f7efe9")       # blush tag card
const CARD2 := Color("#efe2da")      # buttons / chips on the card
const PLUM := Color("#7d4a5c")       # the one accent (the shop's own trim colour)
const INKC := Color("#3b2a20")
const DIMC := Color("#8a7068")
const UiKit := preload("res://scripts/ui/ui_kit.gd")   # --- art seat ---
static var kit := true   # --- art seat --- true: the character screen uses the UI kit (one paper, ink, one gold)

static var _serif: Font = null
static var _serif_it: Font = null


static func serif(italic: bool = false) -> Font:
	if _serif == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Georgia", "Cambria", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"])
		f.font_weight = 400
		_serif = f
		var fi := SystemFont.new()
		fi.font_names = f.font_names
		fi.font_italic = true
		_serif_it = fi
	return _serif_it if italic else _serif


static func _box(bg: Color, border: Color, bw: int, radius: int, pad: Vector2 = Vector2(10, 6)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	return sb


## The card itself: blush paper, plum edge, soft shadow, plus the hole, ribbon and stitching.
static func style_panel(pc: PanelContainer) -> void:
	if kit:   # --- art seat ---
		pc.add_theme_stylebox_override("panel", UiKit.panel_box())
		return
	var sb := _box(CARD, PLUM, 2, 16, Vector2(30, 22))
	sb.content_margin_left = 46
	sb.shadow_color = Color(0.15, 0.07, 0.08, 0.35)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 6)
	pc.add_theme_stylebox_override("panel", sb)
	var deco := TagDeco.new()
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(deco)


## Header: coat-hanger emblem, the shop name in serif, a small italic line under it.
static func header(parent: Control, title: String, sub: String) -> void:
	if kit:   # --- art seat --- the kit's title with its gold rule and a quiet line
		parent.add_child(UiKit.title(title))
		parent.add_child(UiKit.label(sub, UiKit.T_SMALL, UiKit.INK2))
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	parent.add_child(h)
	var em := Hanger.new()
	em.custom_minimum_size = Vector2(58, 46)
	em.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(em)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	h.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", serif())
	t.add_theme_font_size_override("font_size", 36)
	t.add_theme_color_override("font_color", PLUM)
	v.add_child(t)
	var s := Label.new()
	s.text = sub
	s.add_theme_font_override("font", serif(true))
	s.add_theme_font_size_override("font_size", 16)
	s.add_theme_color_override("font_color", DIMC)
	v.add_child(s)
	var rule := Rule.new()
	rule.custom_minimum_size = Vector2(0, 10)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)


## A tab like a divider on a tag: serif, plum underline when it is the open one.
static func tab(b: Button, active: bool) -> void:
	if kit:   # --- art seat --- the kit's tab: ink words, a gold underline under the open one
		var sb := UiKit.box(Color(0, 0, 0, 0), UiKit.GOLD, 0, 0, UiKit.px(6), UiKit.px(4))
		sb.draw_center = false
		if active:
			sb.border_width_bottom = UiKit.px(3)
		var hv := sb.duplicate() as StyleBoxFlat
		if not active:
			hv.border_width_bottom = 1
			hv.border_color = UiKit.LINE
		for st in ["normal", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("hover", hv)
		var fo := sb.duplicate() as StyleBoxFlat
		fo.border_width_bottom = UiKit.px(3)
		b.add_theme_stylebox_override("focus", fo)
		var f := UiKit.font("head")
		if f:
			b.add_theme_font_override("font", f)
		b.add_theme_font_size_override("font_size", UiKit.px(21))
		for k in ["font_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, UiKit.INK if active else UiKit.INK2)
		b.add_theme_color_override("font_hover_color", UiKit.INK)
		b.modulate = Color.WHITE
		return
	var clear := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, Vector2(6, 4))
	var on := _box(Color(PLUM, 0.08), PLUM, 0, 4, Vector2(6, 4))
	on.border_width_bottom = 2
	on.corner_radius_bottom_left = 0
	on.corner_radius_bottom_right = 0
	var hover := _box(Color(PLUM, 0.06), Color(0, 0, 0, 0), 0, 4, Vector2(6, 4))
	var focus := _box(Color(0, 0, 0, 0), Color(PLUM, 0.6), 1, 4, Vector2(6, 4))
	focus.draw_center = false
	b.add_theme_stylebox_override("normal", on if active else clear)
	b.add_theme_stylebox_override("hover", on if active else hover)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_font_override("font", serif())
	b.add_theme_font_size_override("font_size", 17)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, PLUM if active else DIMC)
	b.modulate = Color.WHITE


## A small kraft-free paper tag button (outfits, Random, Reset, Cancel); `main` = the plum Done.
static func tag_button(b: Button, selected: bool = false, main: bool = false) -> void:
	if kit:   # --- art seat --- kit chips: paper; the worn one ink with paper words; Done is the gold primary
		var r := UiKit.px(8)
		var ph := UiKit.px(12)
		var pv := UiKit.px(7)
		var n: StyleBoxFlat
		var hv: StyleBoxFlat
		var fc := UiKit.INK
		if main:
			n = UiKit.box(UiKit.GOLD, UiKit.INK, 2, r, ph, pv)
			hv = UiKit.box(UiKit.GOLD.lightened(0.12), UiKit.INK, 2, r, ph, pv)
		elif selected:
			n = UiKit.box(UiKit.INK, UiKit.INK, 2, r, ph, pv)
			hv = UiKit.box(UiKit.INK.lightened(0.12), UiKit.INK, 2, r, ph, pv)
			fc = UiKit.PAPER
		else:
			n = UiKit.box(UiKit.PAPER2, Color(UiKit.INK, 0.45), 1, r, ph, pv)
			hv = UiKit.box(UiKit.PAPER2.lightened(0.25), UiKit.INK, 1, r, ph, pv)
		var pr := n.duplicate() as StyleBoxFlat
		pr.bg_color = n.bg_color.darkened(0.1)
		var fo := UiKit.box(Color(0, 0, 0, 0), UiKit.GOLD, 3, r + 2)
		fo.draw_center = false
		fo.set_expand_margin_all(3)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("pressed", pr)
		b.add_theme_stylebox_override("focus", fo)
		var f := UiKit.font("bold" if main else "body")
		if f:
			b.add_theme_font_override("font", f)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, fc)
		b.modulate = Color.WHITE
		return
	var bg := PLUM if main else (Color(PLUM, 0.22) if selected else CARD2)
	var n := _box(bg, PLUM if (selected or main) else Color(PLUM, 0.45), 2 if selected else 1, 5, Vector2(12, 6))
	var hv := _box(bg.lightened(0.06) if main else Color(PLUM, 0.1), PLUM, 1, 5, Vector2(12, 6))
	var pr := _box(bg.darkened(0.1), PLUM, 1, 5, Vector2(12, 6))
	var fo := _box(bg, PLUM, 2, 5, Vector2(12, 6))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", fo)
	b.add_theme_font_override("font", serif())
	var fc := Color("#fbf3ee") if main else (PLUM if selected else INKC)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.modulate = Color.WHITE


## Punched hole with a ribbon and a bow at the top-left, and a stitched line round the card.
class TagDeco extends Control:
	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)

	func _draw() -> void:
		# the container puts this inside the card's margins: draw in the whole card's space
		var o := Vector2(-46, -22)
		var full := size + Vector2(76, 44)
		draw_set_transform(o)
		# stitching just inside the edge
		var inset := 7.0
		var pts := PackedVector2Array([Vector2(inset, inset), Vector2(full.x - inset, inset), Vector2(full.x - inset, full.y - inset), Vector2(inset, full.y - inset), Vector2(inset, inset)])
		for i in 4:
			draw_dashed_line(pts[i], pts[i + 1], Color(Boutique.PLUM, 0.35), 1.2, 7.0)
		# the punched hole (eyelet)
		var hole := Vector2(24, 30)
		draw_circle(hole, 9.0, Color(Boutique.PLUM, 0.9))
		draw_circle(hole, 6.0, Color("#d9cfc8"))
		draw_arc(hole, 6.0, 0, TAU, 24, Color(0, 0, 0, 0.18), 1.0)
		# ribbon loop through the hole, out over the top edge, with a small bow
		var rc := Color("#a8687a")
		var a := hole + Vector2(-2, -4)
		var c1 := Vector2(-18, -10)
		var c2 := Vector2(6, -34)
		var e := Vector2(30, -22)
		var prev := a
		for i in range(1, 17):
			var t := i / 16.0
			var p := a.lerp(c1, t).lerp(c1.lerp(c2, t), t).lerp(c1.lerp(c2, t).lerp(c2.lerp(e, t), t), t)
			draw_line(prev, p, rc, 4.0, true)
			prev = p
		# bow
		draw_colored_polygon(PackedVector2Array([e, e + Vector2(-14, -10), e + Vector2(-12, 8)]), rc)
		draw_colored_polygon(PackedVector2Array([e, e + Vector2(14, -10), e + Vector2(12, 8)]), rc)
		draw_circle(e, 4.0, rc.darkened(0.2))
		draw_line(e, e + Vector2(-6, 18), rc, 3.0, true)
		draw_line(e, e + Vector2(8, 17), rc, 3.0, true)
		draw_set_transform(Vector2.ZERO)


## A thin plum rule with a small diamond in the middle.
class Rule extends Control:
	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var y := size.y * 0.5
		var c := Color(Boutique.PLUM, 0.5)
		draw_line(Vector2(0, y), Vector2(size.x * 0.5 - 8, y), c, 1.0)
		draw_line(Vector2(size.x * 0.5 + 8, y), Vector2(size.x, y), c, 1.0)
		var m := Vector2(size.x * 0.5, y)
		draw_colored_polygon(PackedVector2Array([m + Vector2(0, -4), m + Vector2(4, 0), m + Vector2(0, 4), m + Vector2(-4, 0)]), Boutique.PLUM)


## Coat-hanger emblem.
class Hanger extends Control:
	func _draw() -> void:
		var c := Boutique.PLUM
		var w := size.x
		var h := size.y
		var top := Vector2(w * 0.5, h * 0.3)
		# hook
		draw_arc(Vector2(w * 0.5, h * 0.17), h * 0.11, PI * 1.0, PI * 2.6, 16, c, 2.2, true)
		# shoulders and bar
		var l := Vector2(w * 0.06, h * 0.82)
		var rr := Vector2(w * 0.94, h * 0.82)
		draw_line(top, l, c, 2.4, true)
		draw_line(top, rr, c, 2.4, true)
		draw_line(l, rr, c, 2.0, true)
		# a little tag hanging from the bar
		var tg := Vector2(w * 0.68, h * 0.82)
		draw_line(tg, tg + Vector2(0, 5), c, 1.2)
		draw_rect(Rect2(tg + Vector2(-5, 5), Vector2(10, 8)), Color("#a8687a"))
