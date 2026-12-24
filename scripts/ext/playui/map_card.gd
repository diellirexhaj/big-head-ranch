extends RefCounted
## The card on the right of the map screen (ui1 seat, docs/full/ART_UI_PLAN.md 6.7): a place, a story target,
## a pin or a friend - head, at most two lines, name / value rows, then the one gold button.
## build(view, marker) returns the filled PanelContainer; the view places it and calls back for the buttons.

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const MapData := preload("res://scripts/ext/playui/map_data.gd")
const MapPins := preload("res://scripts/ext/playui/map_pins.gd")

const W := 360.0


class _Disc extends Control:
	var glyph := ""
	var col := Color.WHITE        # friend: their colour dot instead of the glyph disc
	var friend := false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		if friend:
			draw_circle(c, r * 0.45, UiKit.PAPER)
			draw_circle(c, r * 0.42 - 2.0, col)
			draw_arc(c, r * 0.45, 0.0, TAU, 32, UiKit.INK, 2.0, true)
			return
		draw_circle(c, r, col)
		draw_arc(c, r - 1.0, 0.0, TAU, 48, UiKit.INK, 2.0, true)
		var g := r * 1.17
		UiGlyph.draw(self, glyph, Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), UiKit.INK)


## m: the marker the view picked: {type: "place" / "story" / "pin" / "friend", ...}. view gives: tracked_id(),
## route_to(marker), track_only(marker), stop_route(), close_card(), remove_pin(slot), me().
static func build(view: Control, m: Dictionary) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := UiKit.box(UiKit.PAPER, UiKit.INK, 2, UiKit.px(10), UiKit.px(20), UiKit.px(18))
	sb.shadow_color = Color(UiKit.INK, 0.25)
	sb.shadow_size = UiKit.px(14)
	sb.shadow_offset = Vector2(0, UiKit.px(6))
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(UiKit.px(W), 0)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(10))
	pc.add_child(v)
	var type := String(m.get("type", ""))
	var name := ""
	var sub := ""
	var what := ""
	var glyph := "pin"
	var disc_col := UiKit.CREAM
	var friend := false
	var pos: Vector2 = m.get("pos", Vector2.ZERO)
	var area := MapData.area_at(pos)
	var primary := "Set route"
	match type:
		"place":
			var p: Dictionary = m.place
			name = String(p.name)
			sub = "%s - %s" % [MapData.KIND_WORD.get(String(p.chip), "Place"), String(p.area)]
			what = String(p.what)
			glyph = String(p.glyph)
		"story":
			name = String(m.get("title", "Story"))
			sub = "Story - %s" % area
			what = String(m.get("line", ""))
			glyph = "story"
			disc_col = UiKit.GOLD
			primary = "Track story"
		"pin":
			name = MapPins.title(int(m.slot)) if bool(m.get("mine", false)) else "%s's pin %d" % [String(m.owner), int(m.slot) + 1]
			sub = "Your pin - %s" % area if bool(m.get("mine", false)) else "Pin - %s" % area
			glyph = "pin"
		"friend":
			name = String(m.get("name", "Friend"))
			sub = String(m.get("doing", "On foot"))
			friend = true
			disc_col = m.get("col", UiKit.INK2)
			primary = "Route to friend"
	# head: the disc with its glyph, the name and the kind - area line
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiKit.px(12))
	v.add_child(head)
	var d := _Disc.new()
	d.glyph = glyph
	d.col = disc_col
	d.friend = friend
	d.custom_minimum_size = Vector2(UiKit.px(48), UiKit.px(48))
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(d)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	var nl := UiKit.label(name, 26, UiKit.INK, "head")
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.custom_minimum_size.x = UiKit.px(W - 40 - 48 - 12)
	names.add_child(nl)
	names.add_child(UiKit.label(sub, UiKit.T_TINY, UiKit.INK2))
	if what != "":
		var wl := UiKit.label(what, UiKit.T_SMALL, UiKit.INK)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.max_lines_visible = 2
		wl.custom_minimum_size.x = UiKit.px(W - 40)
		v.add_child(wl)
	# distance along the roads and the drive time
	var me: Vector2 = view.call("me")
	var r := MapData.route(me, pos)
	var metres := MapData.length(r)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UiKit.px(2))
	v.add_child(rows)
	if type == "place" and String(m.place.chip) in ["shops", "food"]:
		rows.add_child(UiKit.pair("Open", "day and night", UiKit.GOOD))
	rows.add_child(UiKit.pair("Distance", "%s - %s" % [MapData.dist_text(metres), MapData.time_text(metres).split(" - ")[0]]))
	var walk := UiKit.label(MapData.time_text(metres).split(" - ")[1], UiKit.T_TINY, UiKit.INK2)
	walk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rows.add_child(walk)
	v.add_child(UiKit.gap(2))
	# the one gold button, then Track and Close (or Remove pin)
	var tracked := String(view.call("tracked_id")) == String(m.get("track_id", "~"))
	var b1: Button
	if tracked and MapPins.line_on:
		b1 = UiKit.button("Stop route", func() -> void: view.call("stop_route"), "primary")
	else:
		b1 = UiKit.button(primary, func() -> void: view.call("route_to", m), "primary")
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(b1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(8))
	v.add_child(row)
	if type == "pin" and bool(m.get("mine", false)):
		var rb := UiKit.button("Remove pin", func() -> void: view.call("remove_pin", int(m.slot)), "secondary")
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rb)
	else:
		var tb: Button
		if tracked and not MapPins.line_on:
			tb = UiKit.button("Stop", func() -> void: view.call("stop_route"), "secondary")
		else:
			tb = UiKit.button("Track", func() -> void: view.call("track_only", m), "secondary")
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tb)
	var cb := UiKit.button("Close", func() -> void: view.call("close_card"), "quiet")
	cb.alignment = HORIZONTAL_ALIGNMENT_CENTER
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cb)
	pc.set_meta("first", b1)
	return pc
