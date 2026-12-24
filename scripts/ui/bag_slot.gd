class_name BagSlot
extends Control
## One kit slot (ART_UI_PLAN 5.2): cream square, hairline edge, radius 8, the thing's picture, its count bottom
## right in a pill; picked or focused = a gold ring. Pockets can be dragged onto each other (and onto the hands).
## index: pocket number (0..11), -1 = the hands, -2 = a slot that only shows something.

signal chosen(index: int)
signal dropped(from: int, to: int)

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const WGlyph := preload("res://scripts/ui/wheel_glyphs.gd")

var index := -2
var e: Dictionary = {}
var on := false
var locked := false
var draggable := true
var empty_glyph := ""
var side := 64.0:
	set(v):
		side = v
		custom_minimum_size = Vector2(UiKit.px(v), UiKit.px(v))
var _hover := false


func setup(i: int, entry: Dictionary, picked: bool) -> void:
	index = i
	e = entry
	on = picked
	custom_minimum_size = Vector2(UiKit.px(side), UiKit.px(side))
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tooltip_text = String(e.get("name", ""))
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _gui_input(ev: InputEvent) -> void:
	if locked:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(index)
		accept_event()
	elif ev.is_action_pressed("ui_accept"):
		chosen.emit(index)
		accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	if not draggable or locked or e.is_empty() or index < -1:
		return null
	var prev := BagSlot.new()
	prev.setup(-2, e, true)
	prev.modulate.a = 0.85
	var holder := Control.new()
	holder.add_child(prev)
	prev.position = -prev.custom_minimum_size * 0.5
	set_drag_preview(holder)
	return {"bag_from": index}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return draggable and not locked and index >= -1 and data is Dictionary and (data as Dictionary).has("bag_from") and int(data.bag_from) != index


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(int(data.bag_from), index)


func _draw() -> void:
	var k := UiKit.k()
	var r := Rect2(Vector2.ZERO, size)
	var sb := UiKit.box(Color(UiKit.CREAM, 0.45) if locked else UiKit.CREAM, UiKit.LINE, 1, int(8 * k))
	draw_style_box(sb, r)
	if on or has_focus() or (_hover and not locked):
		var ring := UiKit.box(Color(0, 0, 0, 0), UiKit.GOLD if (on or has_focus()) else UiKit.INK2, 3 if (on or has_focus()) else 1, int(9 * k))
		ring.draw_center = false
		draw_style_box(ring, r.grow(1.0))
	var c := size * 0.5
	if locked:
		var g := size.x * 0.34
		UiGlyph.draw(self, "locked", Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), Color(UiKit.INK2, 0.45))
		return
	if e.is_empty():
		if empty_glyph != "":
			var g2 := size.x * 0.44
			UiGlyph.draw(self, empty_glyph, Rect2(c - Vector2(g2, g2) * 0.5, Vector2(g2, g2)), Color(UiKit.INK2, 0.6))
		elif index >= 0:
			var f0 := UiKit.font("body")
			if f0:
				var fs0 := int(round(14.0 * k))
				var t := str(index + 1)
				var w0 := f0.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs0).x
				draw_string(f0, Vector2(c.x - w0 * 0.5, c.y + fs0 * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs0, Color(UiKit.INK2, 0.5))
		return
	var pic := String(e.get("pic", ""))
	var tex: Texture2D = ItemIcon.picture(pic, 64.0) if pic != "" else null
	var ip := size.x * 0.82
	if tex:
		draw_texture_rect(tex, Rect2(c - Vector2(ip, ip) * 0.5, Vector2(ip, ip)), false)
	else:
		var g3 := size.x * 0.5
		WGlyph.draw(self, String(e.get("glyph", "")), Rect2(c - Vector2(g3, g3) * 0.5, Vector2(g3, g3)), UiKit.INK)
	var cnt := String(e.get("count", ""))
	var f := UiKit.font("bold")
	if cnt != "" and f:
		var fs := int(round(13.0 * k))
		var w := f.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var h := fs * 1.35
		var pr := Rect2(Vector2(size.x - w - 10.0 * k - 2.0, size.y - h - 2.0), Vector2(w + 10.0 * k, h))
		draw_style_box(UiKit.box(UiKit.CREAM, UiKit.LINE, 1, int(h * 0.5)), pr)
		draw_string(f, Vector2(pr.position.x + 5.0 * k, pr.position.y + h * 0.5 + fs * 0.36), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)
