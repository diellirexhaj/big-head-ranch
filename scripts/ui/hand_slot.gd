class_name HandSlot
extends Control
## The hand slot at the bottom middle of the play screen (ART_UI_PLAN 7.6): one cream slot with the thing in
## your hands, its count, its name above it and the "Q" key chip at its left. Nothing held: the hands glyph.
## It replaces the old numbered backpack strip. Redrawn only when the held thing changes (signals).

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const WGlyph := preload("res://scripts/ui/wheel_glyphs.gd")

var _key := ""
var _e: Dictionary = {}
var pop := 1.0:
	set(v):
		pop = v
		queue_redraw()
var _f_body: Font
var _f_bold: Font
var _slot: StyleBoxFlat
var _chip: StyleBoxFlat
var _pill: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # fills the parent (set_anchors_preset alone kept the zero size)
	_f_body = UiKit.font("body")
	_f_bold = UiKit.font("bold")
	_slot = UiKit.box(UiKit.CREAM, UiKit.LINE, 1, 8)
	_slot.shadow_color = Color(UiKit.INK, 0.18)
	_slot.shadow_size = 6
	_slot.shadow_offset = Vector2(0, 2)
	_chip = UiKit.box(UiKit.CREAM, UiKit.INK, 2, 6)
	_pill = UiKit.box(UiKit.CREAM, UiKit.LINE, 1, 9)
	Game.carry_changed_for.connect(func(peer: int, _i: String) -> void:
		if peer == Net.my_id():
			_update())
	Game.ext_changed.connect(func(seat: String) -> void:
		if seat == "combat":
			_update())
	Events.local_player_vehicle_changed.connect(func(_v: Node) -> void: _update())
	get_viewport().size_changed.connect(queue_redraw)
	_update()


func _update() -> void:
	var me := Net.my_id()
	var k := WheelItems.held_key(me)
	var p := WheelKeys.local_player()
	visible = p == null or p.seat_vehicle == null
	if k == _key:
		return
	var first := _key == ""
	_key = k
	_e = {}
	if k.begins_with("bp:"):
		_e = WheelItems._word_entry(k.substr(3), true)
	elif k != "hands":
		_e = WheelItems.entry_for(k, me)
	if not first:
		pop = 1.08
		create_tween().tween_property(self, "pop", 1.0, 0.12)
	queue_redraw()


func _draw() -> void:
	var k := UiKit.k()
	var s := k * pop
	var side := 64.0 * s
	var c := Vector2(size.x * 0.5, size.y - (24.0 + 32.0) * k)
	var r := Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
	draw_style_box(_slot, r)
	if _e.is_empty():
		var g := 30.0 * s
		UiGlyph.draw(self, "hands", Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), UiKit.INK2)
	else:
		var pic := String(_e.get("pic", ""))
		var tex: Texture2D = ItemIcon.picture(pic, 64.0) if pic != "" else null
		var ip := side * 0.84
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(ip, ip) * 0.5, Vector2(ip, ip)), false)
		else:
			var g2 := side * 0.5
			WGlyph.draw(self, String(_e.get("glyph", "")), Rect2(c - Vector2(g2, g2) * 0.5, Vector2(g2, g2)), UiKit.INK)
		var cnt := String(_e.get("count", ""))
		if cnt != "" and _f_bold:
			var fs := int(round(14.0 * k))
			var w := _f_bold.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var h := fs * 1.35
			var pr := Rect2(r.end - Vector2(w + 12.0 * k, h) + Vector2(6.0, 4.0) * k, Vector2(w + 12.0 * k, h))
			_pill.set_corner_radius_all(int(h * 0.5))
			draw_style_box(_pill, pr)
			draw_string(_f_bold, Vector2(pr.position.x + 6.0 * k, pr.position.y + h * 0.5 + fs * 0.36), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)
		# the name above the slot, 14 bold ink with a paper halo
		var nm := String(_e.get("name", ""))
		if nm != "" and _f_bold:
			var fs2 := int(round(14.0 * k))
			var w2 := _f_bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
			var at := Vector2(c.x - w2 * 0.5, r.position.y - 8.0 * k)
			for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
				draw_string(_f_bold, at + o * 2.0, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(UiKit.PAPER, 0.9))
			draw_string(_f_bold, at, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UiKit.INK)
	# the key chip "Q" at its left
	if _f_bold:
		var fs3 := int(round(16.0 * k))
		var kw := _f_bold.get_string_size("Q", HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x + 16.0 * k
		var kh := fs3 * 1.5
		var kr := Rect2(Vector2(r.position.x - 12.0 * k - kw, c.y - kh * 0.5), Vector2(kw, kh))
		draw_style_box(_chip, kr)
		draw_string(_f_bold, Vector2(kr.position.x + 8.0 * k, kr.position.y + kh * 0.5 + fs3 * 0.36), "Q", HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, UiKit.INK)
